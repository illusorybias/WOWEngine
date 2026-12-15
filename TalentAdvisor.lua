local addonName, NS = ...
NS.TalentAdvisor = {}
local TA = NS.TalentAdvisor
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068 / OPT-5)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

TA.bar = nil
TA.glowFrame = nil
TA.standaloneFrame = nil
TA.currentNextPick = nil
TA.hookedFrames = {}
TA.hookedFuncs = {}
TA.refreshPending = false

-- WoW Forever Class & Spec Pre-Loads (PvE Leveling, PvE Raid, PvP)
-- Each order entry: { tabIndex, talentNameSubstring, targetRank }
TA.BUILDS = {
    PALADIN = {
        {
            id = "prot_pve", label = "Protection PvE (0/39/12)", role = "Tank",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-02",
            mechanicNote = "WoW Forever (16001, Dec 2 2026): Judgement uses Ranged Hit (Precision 3/3); JoC does not proc weapon enchants/chance-on-hit; Libram of Law grants +4% JoC; 15 HP/Stamina (>20).",
            weapon = "1H Fast Weapon + Shield (Spell Power / Tanking)",
            priority = "Defense Cap (440) > Hit (Judgement = Ranged Hit) > Stamina > Intellect/Spell Power > Block",
            caps = { defense = 440, meleeHit = 9, spellHit = 16, critTarget = 10 },
            order = {
                -- Tab 2 Protection (39 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (10 pts)
                { 2, "Redoubt", 5 }, { 2, "Divine Intellect", 5 },
                -- Row 2 (5 pts -> 15 total)
                { 2, "Precision", 3 }, { 2, "Sacred Duty", 2 },
                -- Row 3 (8 pts -> 23 total)
                { 2, "Toughness", 5 }, { 2, "Shield Specialization", 2 }, { 2, "Templar's Bulwark", 1 },
                -- Row 4 (8 pts -> 31 total)
                { 2, "Improved Righteous Fury", 3 }, { 2, "Anticipation", 5 },
                -- Row 5 (4 pts -> 35 total)
                { 2, "Holy Shield", 1 }, { 2, "Reckoning", 3 },
                -- Row 6 (3 pts -> 38 total) & Row 7 (1 pt -> 39 total)
                { 2, "Iron Creed", 3 }, { 2, "Shieldsworn", 1 },
                -- Tab 3 Retribution (12 pts): Row 1 -> Row 2
                { 3, "Benediction", 5 }, { 3, "Deflection", 5 }, { 3, "Improved Judgement", 2 },
            },
        },
        {
            id = "ret_lvl", label = "Retribution Leveling (12/8/31)", role = "Melee DPS",
            sourceName = "MAXROLL.GG", sourceUrl = "https://maxroll.gg/wow", updated = "2026-12-02",
            mechanicNote = "WoW Forever (16001, Dec 2 2026): Judgement uses Ranged Hit; Judgement of Command does NOT proc weapon enchants or chance-on-hit effects; Libram of Law grants +4% JoC damage.",
            weapon = "Slow 2H Sword / Mace / Axe",
            priority = "Hit Cap (9% Raid / 6% Dung / 5% PvP; Judgement = Ranged Hit) > 6.5% Expertise > Strength > Crit > AP",
            caps = { meleeHit = 9, spellHit = 0, critTarget = 20 },
            order = {
                -- Tab 3 Retribution (31 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (10 pts)
                { 3, "Benediction", 5 }, { 3, "Deflection", 5 },
                -- Row 2 (5 pts -> 15 total)
                { 3, "Improved Judgement", 2 }, { 3, "Conviction", 3 },
                -- Row 3 (3 pts -> 18 total)
                { 3, "Seal of Command", 1 }, { 3, "Pursuit of Justice", 2 },
                -- Row 4 (4 pts -> 22 total)
                { 3, "Two-Handed Weapon Specialization", 3 }, { 3, "Sacred Arbiter", 1 },
                -- Row 5 (4 pts -> 26 total)
                { 3, "Vengeance", 3 }, { 3, "Repentance", 1 },
                -- Row 6 (4 pts -> 30 total) & Row 7 (1 pt -> 31 total)
                { 3, "Champion of the Light", 4 }, { 3, "Unsealed Wrath", 1 },
                -- Tab 1 Holy (12 pts): Row 1 -> Row 2
                { 1, "Divine Strength", 5 }, { 1, "Spiritual Focus", 5 }, { 1, "Improved Seals", 2 },
                -- Tab 2 Protection (8 pts): Row 1 -> Row 2
                { 2, "Redoubt", 5 }, { 2, "Precision", 3 },
            },
        },
        {
            id = "pal_holy_pve", label = "Holy Raid Healer (31/20/0)", role = "Healer",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Holy Raid Healer (Reverence 2 -> Illumination 5 + Holy Shock + Light's Vigil); Judgement rolls on Ranged Hit.",
            weapon = "1H Healing Mace / Sword + Healing Shield (Intellect / Crit / +Healing)",
            priority = "Bonus Healing > Spell Crit (Illumination Mana Return) > Intellect > MP5 > Stamina",
            caps = { spellHit = 0, critTarget = 18 },
            order = {
                -- Tab 1 Holy (31 pts): WoW Forever 16001 legal tier & prereq progression
                -- Row 1 (10 pts)
                { 1, "Spiritual Focus", 5 }, { 1, "Divine Strength", 5 },
                -- Row 2 (5 pts -> 15 total)
                { 1, "Healing Light", 3 }, { 1, "Reverence", 2 },
                -- Row 3 (6 pts -> 21 total)
                { 1, "Divine Favor", 1 }, { 1, "Illumination", 5 },
                -- Row 4 (3 pts -> 24 total)
                { 1, "Infusion of Light", 2 }, { 1, "Oath of Light", 1 },
                -- Row 5 (1 pt -> 25 total), Row 6 (5 pts -> 30 total), Row 7 (1 pt -> 31 total)
                { 1, "Holy Shock", 1 }, { 1, "Holy Power", 5 }, { 1, "Light's Vigil", 1 },
                -- Tab 2 Protection (20 pts): Row 1 -> Row 3
                { 2, "Divine Intellect", 5 }, { 2, "Redoubt", 5 },
                { 2, "Precision", 3 }, { 2, "Guardian's Favor", 2 },
                { 2, "Toughness", 5 },
            },
        },
        {
            id = "pal_holy_pvp", label = "Holy Shock Arena PvP (31/14/6)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Holy Shock (+20% buff) Arena Healer pairing Light's Vigil + Divine Favor with Guardian's Favor 2/2 & Improved Hammer of Justice 3/3.",
            weapon = "1H Healing/Spell Mace + Shield (High Stamina / Intellect / +Healing)",
            priority = "Stamina (15 HP/Stam >20) > Bonus Healing > Spell Crit (Illumination) > Intellect > Armor",
            caps = { spellHit = 3, critTarget = 18 },
            order = {
                -- Tab 1 Holy (31 pts)
                { 1, "Spiritual Focus", 5 }, { 1, "Divine Strength", 5 },
                { 1, "Healing Light", 3 }, { 1, "Reverence", 2 },
                { 1, "Divine Favor", 1 }, { 1, "Illumination", 5 },
                { 1, "Infusion of Light", 2 }, { 1, "Oath of Light", 1 },
                { 1, "Holy Shock", 1 }, { 1, "Holy Power", 5 }, { 1, "Light's Vigil", 1 },
                -- Tab 2 Protection (14 pts)
                { 2, "Divine Intellect", 5 }, { 2, "Redoubt", 4 },
                { 2, "Guardian's Favor", 2 }, { 2, "Improved Hammer of Justice", 3 },
                -- Tab 3 Retribution (6 pts)
                { 3, "Benediction", 5 }, { 3, "Deflection", 1 },
            },
        },
        {
            id = "pal_shock_pvp", label = "Shockadin Burst PvP (21/0/30)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): #1 Offensive Paladin PvP Champion -- pairs Holy Shock (+20% buff) + Divine Favor guaranteed crit with Repentance, Seal of Command & Vengeance 3/3.",
            weapon = "Spellblade / 1H Mace + Shield (or Slow 2H swap; Spell Power + Stamina + Crit)",
            priority = "PvP Hit (5% Melee / 3% Spell) > Stamina (15 HP/Stam >20) > Spell Power > Crit > Intellect",
            caps = { meleeHit = 5, spellHit = 3, critTarget = 20 },
            order = {
                -- Tab 1 Holy (21 pts)
                { 1, "Spiritual Focus", 5 }, { 1, "Divine Strength", 5 },
                { 1, "Healing Light", 3 }, { 1, "Reverence", 2 },
                { 1, "Divine Favor", 1 }, { 1, "Illumination", 4 },
                { 1, "Holy Shock", 1 },
                -- Tab 3 Retribution (30 pts)
                { 3, "Deflection", 5 }, { 3, "Benediction", 5 },
                { 3, "Improved Judgement", 2 }, { 3, "Conviction", 3 },
                { 3, "Seal of Command", 1 }, { 3, "Pursuit of Justice", 2 }, { 3, "Vindication", 2 },
                { 3, "Eye for an Eye", 2 }, { 3, "Two-Handed Weapon Specialization", 3 },
                { 3, "Repentance", 1 }, { 3, "Vengeance", 3 },
                { 3, "Champion of the Light", 1 },
            },
        },
        {
            id = "pal_pvp", label = "Retribution PvP Lv 60 (0/25/26)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-02",
            mechanicNote = "Dec 2, 2026 Ret PvP Lv 60: 5% PvP Hit cap; Judgement uses Ranged Hit; JoC does NOT proc weapon enchants/on-hit; Libram of Law +4% JoC.",
            weapon = "Slow 2H Weapon (or 1H + Shield swap vs Melee)",
            priority = "PvP Hit (5% Melee / Judgement = Ranged Hit) > Stamina > Strength > Crit > Intellect",
            caps = { meleeHit = 5, spellHit = 3, critTarget = 20 },
            order = {
                -- Tab 3 Retribution (26 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (10 pts)
                { 3, "Benediction", 5 }, { 3, "Deflection", 5 },
                -- Row 2 (5 pts -> 15 total)
                { 3, "Improved Judgement", 2 }, { 3, "Conviction", 3 },
                -- Row 3 (5 pts -> 20 total)
                { 3, "Seal of Command", 1 }, { 3, "Pursuit of Justice", 2 }, { 3, "Vindication", 2 },
                -- Row 4 (5 pts -> 25 total) & Row 5 (1 pt -> 26 total)
                { 3, "Eye for an Eye", 2 }, { 3, "Two-Handed Weapon Specialization", 3 },
                { 3, "Repentance", 1 },
                -- Tab 2 Protection (25 pts): Row 1 -> Row 5
                -- Row 1 (10 pts)
                { 2, "Redoubt", 5 }, { 2, "Divine Intellect", 5 },
                -- Row 2 (5 pts -> 15 total)
                { 2, "Precision", 3 }, { 2, "Guardian's Favor", 2 },
                -- Row 3 (5 pts -> 20 total) & Row 5 (5 pts -> 25 total)
                { 2, "Improved Hammer of Justice", 3 }, { 2, "Toughness", 2 },
                { 2, "Reckoning", 5 },
            },
        },
    },
    WARLOCK = {
        {
            id = "aff_lvl", label = "Affliction Leveling (40/11/0)", role = "Caster DPS",
            sourceName = "MAXROLL.GG", sourceUrl = "https://maxroll.gg/wow", updated = "2026-11-23",
            weapon = "2H Staff or 1H Dagger/Sword + Off-Hand (+ Wand)",
            priority = "Spell Hit Cap (16% Raid / 3% PvP) > Shadow Spell Power > Stamina > Intellect > Spirit",
            caps = { spellHit = 16, critTarget = 12 },
            order = {
                -- Tab 1 Affliction (40 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (12 pts)
                { 1, "Improved Corruption", 5 }, { 1, "Suppression", 5 }, { 1, "Improved Life Tap", 2 },
                -- Row 2 (7 pts -> 19 total)
                { 1, "Improved Drains", 3 }, { 1, "Grim Reach", 2 }, { 1, "Soul Harvest", 2 },
                -- Row 3 (9 pts -> 28 total)
                { 1, "Improved Bane of Agony", 2 }, { 1, "Fel Concentration", 3 },
                { 1, "Amplify Curse", 1 }, { 1, "Pandemic", 3 },
                -- Row 4 (2 pts -> 30 total)
                { 1, "Nightfall", 2 },
                -- Row 5 (4 pts -> 34 total)
                { 1, "Siphon Life", 1 }, { 1, "Soul Siphon", 3 },
                -- Row 6 (5 pts -> 39 total) & Row 7 (1 pt -> 40 total)
                { 1, "Shadow Mastery", 5 }, { 1, "Wrack", 1 },
                -- Tab 2 Demonology (11 pts): Row 1 -> Row 2
                { 2, "Demonic Embrace", 5 }, { 2, "Improved Voidwalker", 3 }, { 2, "Fel Vitality", 3 },
            },
        },
        {
            id = "aff_raid", label = "Affliction DS + Wrack Raid (36/15/0)", role = "Caster DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Premier Affliction Raid DPS pairing Demonic Sacrifice (+15% Shadow) with Wrack, Pandemic 3/3 (2.0x DoTs), and Suppression 5/5 (+5% ALL Spell Hit).",
            weapon = "2H Staff or 1H Dagger/Sword + Shadow Off-Hand (+ Wand)",
            priority = "Spell Hit Cap (16% Raid -- 11% Gear w/ Suppression 5/5) > Shadow Spell Power > Spell Crit (Pandemic 2.0x) > Intellect",
            caps = { spellHit = 16, critTarget = 16 },
            order = {
                -- Tab 1 Affliction (36 pts)
                { 1, "Improved Life Tap", 2 }, { 1, "Suppression", 5 }, { 1, "Improved Corruption", 5 },
                { 1, "Grim Reach", 2 }, { 1, "Improved Drains", 1 },
                { 1, "Improved Bane of Agony", 2 }, { 1, "Amplify Curse", 1 }, { 1, "Pandemic", 3 },
                { 1, "Malevolence", 3 }, { 1, "Nightfall", 2 },
                { 1, "Siphon Life", 1 }, { 1, "Soul Siphon", 3 },
                { 1, "Shadow Mastery", 5 }, { 1, "Wrack", 1 },
                -- Tab 2 Demonology (15 pts)
                { 2, "Demonic Embrace", 5 }, { 2, "Unholy Power", 5 },
                { 2, "Demonic Aegis", 2 }, { 2, "Fel Vitality", 2 },
                { 2, "Demonic Sacrifice", 1 },
            },
        },
        {
            id = "aff_44_7_lvl", label = "Affliction Deep Leveling (44/7/0)", role = "Caster DPS",
            sourceName = "WOWFOREVERMETA.IO", sourceUrl = "https://wowforevermeta.io/", updated = "2026-12-15",
            weapon = "2H Staff or 1H Dagger/Sword + Shadow Off-Hand (+ Wand)",
            priority = "Spell Hit Cap (16% Raid / 11% Gear w/ Suppression 5/5) > Shadow Spell Power > Stamina > Intellect",
            caps = { spellHit = 16, critTarget = 12 },
            order = {
                -- Tab 1 Affliction (44 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (12 pts)
                { 1, "Improved Corruption", 5 }, { 1, "Suppression", 5 }, { 1, "Improved Life Tap", 2 },
                -- Row 2 (7 pts -> 19 total)
                { 1, "Improved Drains", 3 }, { 1, "Grim Reach", 2 }, { 1, "Soul Harvest", 2 },
                -- Row 3 (9 pts -> 28 total)
                { 1, "Improved Bane of Agony", 2 }, { 1, "Fel Concentration", 3 },
                { 1, "Amplify Curse", 1 }, { 1, "Pandemic", 3 },
                -- Row 4 (6 pts -> 34 total)
                { 1, "Nightfall", 2 }, { 1, "Malevolence", 3 }, { 1, "Curse of Exhaustion", 1 },
                -- Row 5 (4 pts -> 38 total)
                { 1, "Siphon Life", 1 }, { 1, "Soul Siphon", 3 },
                -- Row 6 (5 pts -> 43 total) & Row 7 (1 pt -> 44 total)
                { 1, "Shadow Mastery", 5 }, { 1, "Wrack", 1 },
                -- Tab 2 Demonology (7 pts): Row 1 -> Row 2
                { 2, "Demonic Embrace", 5 }, { 2, "Fel Vitality", 2 },
            },
        },
        {
            id = "demo_pve", label = "Demonology Pact + Ruin Raid (5/31/15)", role = "Caster DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Upgraded Raid Demonology pairing Suppression 5/5 (+5% ALL Spell Hit) + Demonic Pact raid SP buff + Ruin 5/5 (+100% crit dmg).",
            weapon = "2H Staff or 1H + Off-Hand (Spell Power / Crit / Stamina)",
            priority = "Spell Hit Cap (16% Raid -- 11% Gear w/ Suppression 5/5) > Spell Power > Spell Crit (Ruin) > Stamina > Intellect",
            caps = { spellHit = 16, critTarget = 16 },
            order = {
                -- Tab 1 Affliction (5 pts)
                { 1, "Suppression", 5 },
                -- Tab 2 Demonology (31 pts)
                { 2, "Demonic Embrace", 5 }, { 2, "Unholy Power", 5 },
                { 2, "Fel Vitality", 3 }, { 2, "Improved Voidwalker", 2 },
                { 2, "Demonic Sacrifice", 1 }, { 2, "Master Summoner", 2 },
                { 2, "Fel Domination", 1 }, { 2, "Demonic Brand", 3 },
                { 2, "Soul Link", 1 }, { 2, "Demonic Knowledge", 3 },
                { 2, "Master Demonologist", 4 }, { 2, "Demonic Pact", 1 },
                -- Tab 3 Destruction (15 pts)
                { 3, "Improved Shadow Bolt", 5 }, { 3, "Bane", 5 },
                { 3, "Ruin", 5 },
            },
        },
        {
            id = "aff_pvp", label = "Affliction PvP (31/9/11)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            weapon = "2H Staff or 1H + Tome of Shadow Force (High Stamina + Spell Power + Crit)",
            priority = "Spell Hit (3% PvP -- Suppression 3/5 covers Affliction!) > Stamina (15 HP/Stam >20; 19.17 EHP w/ Molten Skin!) > Spell Crit (Pandemic 2.0x DoTs = ~12.5 SP) > Shadow Spell Power > Intellect",
            caps = { spellHit = 3, critTarget = 14 },
            order = {
                -- Tab 1 Affliction (31 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (10 pts)
                { 1, "Improved Life Tap", 2 }, { 1, "Suppression", 3 }, { 1, "Improved Corruption", 5 },
                -- Row 2 (2 pts -> 12 total)
                { 1, "Grim Reach", 2 },
                -- Row 3 (7 pts -> 19 total)
                { 1, "Fel Concentration", 3 }, { 1, "Amplify Curse", 1 }, { 1, "Pandemic", 3 },
                -- Row 4 (3 pts -> 22 total)
                { 1, "Nightfall", 2 }, { 1, "Curse of Exhaustion", 1 },
                -- Row 5 (3 pts -> 25 total)
                { 1, "Siphon Life", 1 }, { 1, "Soul Siphon", 2 },
                -- Row 6 (5 pts -> 30 total)
                { 1, "Shadow Mastery", 5 },
                -- Row 7 (1 pt -> 31 total)
                { 1, "Wrack", 1 },
                -- Tab 2 Demonology (9 pts)
                -- Row 1 (5 pts)
                { 2, "Demonic Embrace", 5 },
                -- Row 2 (4 pts -> 9 total)
                { 2, "Demonic Aegis", 2 }, { 2, "Fel Vitality", 2 },
                -- Tab 3 Destruction (11 pts)
                -- Row 1 (5 pts)
                { 3, "Destructive Reach", 2 }, { 3, "Bane", 3 },
                -- Row 2 (5 pts -> 10 total)
                { 3, "Molten Skin", 5 },
                -- Row 3 (1 pt -> 11 total)
                { 3, "Shadowburn", 1 },
            },
        },
        {
            id = "lock_pvp", label = "Warlock PvP -- SM / Soul Link (30/21/0)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            weapon = "2H Staff or 1H + Tome of Shadow Force (High Stamina + Spell Power + Crit)",
            priority = "Spell Hit (3% PvP -- Suppression 3/5 covers Affliction!) > Stamina (15 HP/Stam >20; 21.56 EHP w/ Soul Link!) > Spell Crit (Pandemic 2.0x DoTs) > Shadow Spell Power > Intellect",
            caps = { spellHit = 3, critTarget = 14 },
            order = {
                -- Tab 1 Affliction (30 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (10 pts)
                { 1, "Improved Life Tap", 2 }, { 1, "Suppression", 3 }, { 1, "Improved Corruption", 5 },
                -- Row 2 (2 pts -> 12 total)
                { 1, "Grim Reach", 2 },
                -- Row 3 (7 pts -> 19 total)
                { 1, "Fel Concentration", 3 }, { 1, "Amplify Curse", 1 }, { 1, "Pandemic", 3 },
                -- Row 4 (3 pts -> 22 total)
                { 1, "Nightfall", 2 }, { 1, "Curse of Exhaustion", 1 },
                -- Row 5 (3 pts -> 25 total)
                { 1, "Siphon Life", 1 }, { 1, "Soul Siphon", 2 },
                -- Row 6 (5 pts -> 30 total)
                { 1, "Shadow Mastery", 5 },
                -- Tab 2 Demonology (21 pts)
                -- Row 1 (10 pts)
                { 2, "Demonic Embrace", 5 }, { 2, "Unholy Power", 5 },
                -- Row 2 (5 pts -> 15 total)
                { 2, "Demonic Aegis", 2 }, { 2, "Fel Vitality", 3 },
                -- Row 3 (3 pts -> 18 total)
                { 2, "Demonic Sacrifice", 1 }, { 2, "Master Summoner", 2 },
                -- Row 4 (2 pts -> 20 total)
                { 2, "Fel Domination", 1 }, { 2, "Demonic Brand", 1 },
                -- Row 5 (1 pt -> 21 total)
                { 2, "Soul Link", 1 },
            },
        },
        {
            id = "destro_pve", label = "Destruction DS + Incinerate Raid (5/15/31)", role = "Caster DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Flagship Destruction Raid DPS pairing Suppression 5/5 (+5% ALL Spell Hit) + Demonic Sacrifice (+15% Shadow/Fire) + Ruin + Shadow and Flame + Incinerate.",
            weapon = "2H Staff or 1H + Off-Hand (Spell Power + Spell Crit + Hit)",
            priority = "Spell Hit Cap (16% Raid -- 11% Gear w/ Suppression 5/5) > Spell Power > Spell Crit (Ruin / Shadow and Flame) > Intellect",
            caps = { spellHit = 16, critTarget = 20 },
            order = {
                -- Tab 1 Affliction (5 pts)
                { 1, "Suppression", 5 },
                -- Tab 2 Demonology (15 pts)
                { 2, "Demonic Embrace", 5 }, { 2, "Unholy Power", 5 },
                { 2, "Demonic Aegis", 2 }, { 2, "Fel Vitality", 2 },
                { 2, "Demonic Sacrifice", 1 },
                -- Tab 3 Destruction (31 pts)
                { 3, "Destructive Reach", 2 }, { 3, "Improved Shadow Bolt", 5 }, { 3, "Bane", 5 },
                { 3, "Cataclysm", 3 },
                { 3, "Ruin", 5 }, { 3, "Shadowburn", 1 },
                { 3, "Intensity", 2 }, { 3, "Conflagrate", 1 },
                { 3, "Bane of Havoc", 1 },
                { 3, "Shadow and Flame", 5 },
                { 3, "Incinerate", 1 },
            },
        },
        {
            id = "destro_pvp", label = "Destruction Molten Skin PvP (3/12/36)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Recalculated Destruction PvP Champion -- Suppression 3/5 (3% ALL PvP Hit) + Molten Skin 5/5 (+1,157 EHP!) + Conflagrate + Shadowburn + Incinerate.",
            weapon = "2H Staff or 1H + Off-Hand (High Stamina + Spell Crit + Fire/Shadow Spell Power)",
            priority = "Spell Hit (3% PvP -- covered by Suppression 3/5!) > Stamina (15 HP/Stam >20) > Spell Crit (Ruin / Shadow and Flame) > Spell Power > Intellect",
            caps = { spellHit = 3, critTarget = 18 },
            order = {
                -- Tab 1 Affliction (3 pts)
                { 1, "Suppression", 3 },
                -- Tab 2 Demonology (12 pts)
                { 2, "Demonic Embrace", 5 }, { 2, "Unholy Power", 5 },
                { 2, "Demonic Aegis", 2 },
                -- Tab 3 Destruction (36 pts)
                { 3, "Destructive Reach", 2 }, { 3, "Improved Shadow Bolt", 5 }, { 3, "Bane", 5 },
                { 3, "Molten Skin", 5 }, { 3, "Cataclysm", 1 },
                { 3, "Ruin", 5 }, { 3, "Shadowburn", 1 },
                { 3, "Intensity", 2 }, { 3, "Conflagrate", 1 },
                { 3, "Bane of Havoc", 1 }, { 3, "Fire and Brimstone", 2 },
                { 3, "Shadow and Flame", 5 },
                { 3, "Incinerate", 1 },
            },
        },
    },
    DRUID = {
        {
            id = "feral_lvl", label = "Feral Druid Leveling / Tank (0/39/12)", role = "Feral DPS / Tank",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Swapped Nature's Focus 5 -> Naturalist 5/5 (+10% physical damage = +11.7% Cat DPS & Bear TPS!); Rend and Tear triggers on Pounce bleed in Cat Form.",
            weapon = "2H Staff / Polearm / 2H Mace (High Feral AP / Agility / Stamina -- NO Shield, Idol of Brutality)",
            priority = "Melee Hit Cap (9% Raid / 6% Dung / 5% PvP) > 6.5% Expertise > 440 Defense (Bear) > Agility > Strength > Stamina",
            caps = { meleeHit = 9, defense = 440, critTarget = 25 },
            order = {
                -- Tab 2 Feral (39 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (10 pts)
                { 2, "Ferocity", 5 }, { 2, "Furor", 5 },
                -- Row 2 (8 pts -> 18 total)
                { 2, "Feral Swiftness", 2 }, { 2, "Thick Hide", 3 }, { 2, "Feral Instinct", 3 },
                -- Row 3 (5 pts -> 23 total)
                { 2, "Sharpened Claws", 2 }, { 2, "Feral Charge", 1 }, { 2, "Savage Fury", 2 },
                -- Row 4 (6 pts -> 29 total)
                { 2, "Predatory Strikes", 3 }, { 2, "Blood Frenzy", 2 }, { 2, "Lacerate", 1 },
                -- Row 5 (3 pts -> 32 total)
                { 2, "Leader of the Pack", 1 }, { 2, "Natural Instinct", 2 },
                -- Row 6 (6 pts -> 38 total) & Row 7 (1 pt -> 39 total)
                { 2, "Rend and Tear", 5 }, { 2, "Natural Reaction", 1 }, { 2, "Primal Bite", 1 },
                -- Tab 3 Restoration (12 pts): Row 1 -> Row 2 (Naturalist 5/5 = +10% physical dmg!)
                { 3, "Heart of the Wild", 5 },
                { 3, "Naturalist", 5 }, { 3, "Natural Shapeshifter", 2 },
            },
        },
        {
            id = "feral_pvp", label = "Feral / NS Bruiser PvP (0/30/21)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Feral/NS Bruiser pairing Leader of the Pack + Predatory Strikes + Feral Charge with Naturalist 5/5 (+10% dmg) and legal Nature's Swiftness!",
            weapon = "2H Mace / Staff (Warden Staff / Feral AP + Stamina + Idol of Brutality)",
            priority = "PvP Melee Hit (5%) > Stamina (15 HP/Stam >20) > Agility > Strength > Armor > Intellect",
            caps = { meleeHit = 5, spellHit = 3, critTarget = 22 },
            order = {
                -- Tab 2 Feral (30 pts)
                { 2, "Ferocity", 5 }, { 2, "Furor", 5 },
                { 2, "Feral Swiftness", 2 }, { 2, "Brutal Impact", 2 }, { 2, "Thick Hide", 3 },
                { 2, "Feral Charge", 1 }, { 2, "Sharpened Claws", 2 }, { 2, "Savage Fury", 2 },
                { 2, "Predatory Strikes", 3 }, { 2, "Blood Frenzy", 2 },
                { 2, "Leader of the Pack", 1 }, { 2, "Natural Instinct", 2 },
                -- Tab 3 Restoration (21 pts): legal Naturalist 5/5 -> Nature's Swiftness 1/1
                { 3, "Heart of the Wild", 5 }, { 3, "Nature's Focus", 5 },
                { 3, "Naturalist", 5 }, { 3, "Reflection", 3 }, { 3, "Natural Shapeshifter", 2 },
                { 3, "Nature's Swiftness", 1 },
            },
        },
        {
            id = "bal_pve", label = "Balance PvE (31/0/20)", role = "Caster DPS",
            sourceName = "WOWFOREVERMETA.IO", sourceUrl = "https://wowforevermeta.io/", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Balance 7-tier tree -- Starlight Wrath 5/5, Genesis 3/5, Moon and Stars 2/2 (Row 2), Imp. Starfire 2/2, passive Eclipse 3/3, Dreamstate 2/5, Moonkin Form (+10% Arcane & Nature); zero hit talents (full 16% Raid Hit from gear).",
            weapon = "2H Staff or 1H Mace/Dagger + Off-Hand (Spell Power + Hit + Idol)",
            priority = "Spell Hit Cap (16% Raid -- zero Balance hit talents!) > Spell Crit > Spell Power > Intellect",
            caps = { spellHit = 16, critTarget = 20 },
            order = {
                -- Tab 1 Balance (31 pts): WoW Forever 16001 legal tier & prereq progression
                -- Row 1 (8 pts)
                { 1, "Starlight Wrath", 5 }, { 1, "Genesis", 3 },
                -- Row 2 (7 pts -> 15 total)
                { 1, "Moonglow", 3 }, { 1, "Moon and Stars", 2 }, { 1, "Nature's Majesty", 2 },
                -- Row 3 (1 pt -> 16 total)
                { 1, "Nature's Splendor", 1 },
                -- Row 4 (8 pts -> 24 total)
                { 1, "Vengeance", 5 }, { 1, "Improved Starfire", 2 }, { 1, "Insect Swarm", 1 },
                -- Row 5 (4 pts -> 28 total)
                { 1, "Nature's Grace", 1 }, { 1, "Eclipse", 3 },
                -- Row 6 (2 pts -> 30 total) & Row 7 (1 pt -> 31 total)
                { 1, "Dreamstate", 2 }, { 1, "Moonkin Form", 1 },
                -- Tab 3 Restoration (20 pts): Row 1 -> Row 2 -> Row 3
                { 3, "Heart of the Wild", 5 }, { 3, "Nature's Focus", 5 },
                { 3, "Reflection", 3 }, { 3, "Naturalist", 5 },
                { 3, "Subtlety", 2 },
            },
        },
        {
            id = "bal_pvp", label = "Balance / NS Burst PvP (30/0/21)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Balance/NS PvP hybrid pairing Eclipse 3/3 + Vengeance 5/5 + Insect Swarm + Nature's Reach 2/2 with Naturalist 5/5 & instant Nature's Swiftness.",
            weapon = "2H Staff or 1H Spell Mace + Off-Hand (High Stamina / Spell Crit / Spell Power + Idol)",
            priority = "PvP Spell Hit (3% -- zero Druid hit talents!) > Stamina (15 HP/Stam >20) > Spell Crit > Spell Power > Intellect",
            caps = { spellHit = 3, critTarget = 18 },
            order = {
                -- Tab 1 Balance (30 pts)
                { 1, "Starlight Wrath", 5 }, { 1, "Genesis", 2 },
                { 1, "Moonglow", 3 }, { 1, "Moon and Stars", 2 }, { 1, "Nature's Majesty", 2 }, { 1, "Nature's Reach", 2 },
                { 1, "Nature's Splendor", 1 },
                { 1, "Vengeance", 5 }, { 1, "Improved Starfire", 2 }, { 1, "Insect Swarm", 1 },
                { 1, "Nature's Grace", 1 }, { 1, "Eclipse", 3 },
                { 1, "Dreamstate", 1 },
                -- Tab 3 Restoration (21 pts): legal Naturalist 5/5 -> Nature's Swiftness 1/1
                { 3, "Heart of the Wild", 5 }, { 3, "Nature's Focus", 5 },
                { 3, "Naturalist", 5 }, { 3, "Reflection", 3 }, { 3, "Natural Shapeshifter", 2 },
                { 3, "Nature's Swiftness", 1 },
            },
        },
        {
            id = "druid_resto_pve", label = "Restoration PvE (11/0/40)", role = "Healer",
            sourceName = "MOBALYTICS.GG", sourceUrl = "https://mobalytics.gg/wow", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Deep Restoration Raid Healer with Bloom 1/1, Swiftmend 1/1, Nature's Swiftness 1/1, Living Spirit 3/3, and Wild Growth 1/1 capstone + 11-pt Balance dip (Starlight Wrath 5, Genesis 1, Moon and Stars 2, Moonglow 3).",
            weapon = "2H Healing Staff or 1H Mace + Spirit Off-Hand (+ Idol)",
            priority = "Bonus Healing > Spirit / MP5 > Intellect > Stamina",
            caps = { spellHit = 0, critTarget = 12 },
            order = {
                -- Tab 3 Restoration (40 pts): WoW Forever 16001 legal tier & prereq progression
                -- Row 1 (10 pts)
                { 3, "Heart of the Wild", 5 }, { 3, "Nature's Focus", 5 },
                -- Row 2 (10 pts -> 20 total)
                { 3, "Reflection", 3 }, { 3, "Naturalist", 5 }, { 3, "Natural Shapeshifter", 2 },
                -- Row 3 (9 pts -> 29 total)
                { 3, "Gift of Nature", 5 }, { 3, "Bloom", 1 }, { 3, "Subtlety", 3 },
                -- Row 4 (6 pts -> 35 total)
                { 3, "Improved Rejuvenation", 3 }, { 3, "Swiftmend", 1 }, { 3, "Tranquil Spirit", 2 },
                -- Row 5 (4 pts -> 39 total) & Row 7 (1 pt -> 40 total)
                { 3, "Nature's Swiftness", 1 }, { 3, "Living Spirit", 3 },
                { 3, "Wild Growth", 1 },
                -- Tab 1 Balance (11 pts): legal Row 1-2 dip (Moon and Stars max 2!)
                { 1, "Starlight Wrath", 5 }, { 1, "Genesis", 1 },
                { 1, "Moon and Stars", 2 }, { 1, "Moonglow", 3 },
            },
        },
        {
            id = "druid_pvp", label = "Druid PvP (Hybrid Flag Carrier 0/20/31)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Legal Hybrid Flag Carrier pairing Feral Charge + Feral Swiftness + Thick Hide with Naturalist 5/5 -> Nature's Swiftness, Bloom 1/1, Swiftmend 1/1 & Wild Growth 1/1!",
            weapon = "Warden Staff (943) / 1H + Skull of Impending Doom (4984) + Idol of Brutality (23198)",
            priority = "Stamina (15 HP/Stam >20) > Bonus Armor > Intellect > Healing Power > 3% PvP Spell Hit",
            caps = { meleeHit = 5, spellHit = 3, critTarget = 15 },
            order = {
                -- Tab 2 Feral (20 pts): WoW Forever 16001 legal tier progression
                -- Row 1 (10 pts)
                { 2, "Ferocity", 5 }, { 2, "Furor", 5 },
                -- Row 2 (7 pts -> 17 total)
                { 2, "Feral Swiftness", 2 }, { 2, "Brutal Impact", 2 }, { 2, "Thick Hide", 3 },
                -- Row 3 (3 pts -> 20 total)
                { 2, "Feral Charge", 1 }, { 2, "Savage Fury", 2 },
                -- Tab 3 Restoration (31 pts): legal Naturalist 5/5 -> NS + Living Spirit 3/3 -> Wild Growth 1/1
                -- Row 1 (10 pts)
                { 3, "Heart of the Wild", 5 }, { 3, "Nature's Focus", 5 },
                -- Row 2 (10 pts -> 20 total)
                { 3, "Naturalist", 5 }, { 3, "Reflection", 3 }, { 3, "Natural Shapeshifter", 2 },
                -- Row 3 (3 pts -> 23 total)
                { 3, "Gift of Nature", 2 }, { 3, "Bloom", 1 },
                -- Row 4 (3 pts -> 26 total)
                { 3, "Improved Rejuvenation", 2 }, { 3, "Swiftmend", 1 },
                -- Row 5 (4 pts -> 30 total) & Row 7 (1 pt -> 31 total)
                { 3, "Nature's Swiftness", 1 }, { 3, "Living Spirit", 3 },
                { 3, "Wild Growth", 1 },
            },
        },
    },
    HUNTER = {
        {
            id = "bm_lvl", label = "Beast Mastery Leveling (31/20/0)", role = "Ranged DPS",
            sourceName = "MAXROLL.GG", sourceUrl = "https://maxroll.gg/wow", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Deadly Aspects 5/5 + Bestial Wrath; Pet Hit scales directly from Ranged Hit (+25% Pet HP & Mend Pet).",
            weapon = "Slow Bow / Gun / Crossbow + 2H Stat Stick (Agility/AP) + Quiver",
            priority = "Ranged Hit Cap (9% Raid / 6% Dung / 5% PvP) > Agility > Attack Power > Crit > Intellect",
            caps = { meleeHit = 9, critTarget = 22 },
            order = {
                -- Tab 1 Beast Mastery (31 pts): Deadly Aspects 5/5 + Endurance Training 5/5
                -- Row 1 (10 pts)
                { 1, "Deadly Aspects", 5 }, { 1, "Endurance Training", 5 },
                -- Row 3+ (unlocked at 10+ pts in BM)
                { 1, "Pathfinding", 2 }, { 1, "Bestial Swiftness", 1 }, { 1, "Unleashed Fury", 5 },
                { 1, "Ferocity", 5 },
                { 1, "Intimidation", 1 }, { 1, "Bestial Discipline", 2 },
                { 1, "Frenzy", 4 }, { 1, "Bestial Wrath", 1 },
                -- Tab 2 Marksmanship (20 pts): Row 1 Lethal Attacks (5/5) before Row 2 Efficiency & Careful Aim
                { 2, "Lethal Attacks", 5 }, { 2, "Efficiency", 5 }, { 2, "Careful Aim", 5 },
                { 2, "Trueshot Aura", 1 }, { 2, "Mortal Shots", 4 },
            },
        },
        {
            id = "mm_pve", label = "Marksmanship Raid (5/31/15)", role = "Ranged DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Upgraded MM Raid pairing Deadly Aspects 5/5 + Sniper Shot + Surefooted 3/3 (+3% unified & Pet Hit) + Entrapment 3/5.",
            weapon = "Slow High-Damage Bow / Crossbow + Agility Stat Stick + Quiver",
            priority = "Ranged Hit Cap (9% Raid -- 6% Gear w/ Surefooted 3/3) > Agility > Crit > Attack Power",
            caps = { meleeHit = 9, critTarget = 25 },
            order = {
                -- Tab 1 Beast Mastery (5 pts)
                { 1, "Deadly Aspects", 5 },
                -- Tab 2 Marksmanship (31 pts)
                { 2, "Lethal Attacks", 5 }, { 2, "Efficiency", 5 }, { 2, "Careful Aim", 5 },
                { 2, "Trueshot Aura", 1 }, { 2, "Mortal Shots", 5 },
                { 2, "Barrage", 3 }, { 2, "Scatter Shot", 1 },
                { 2, "Ranged Weapon Specialization", 5 }, { 2, "Sniper Shot", 1 },
                -- Tab 3 Survival (15 pts)
                { 3, "Improved Tracking", 5 }, { 3, "Entrapment", 3 },
                { 3, "Survivalist", 4 }, { 3, "Surefooted", 3 },
            },
        },
        {
            id = "surv_pve", label = "Survival Pet-Weave Raid (0/20/31)", role = "Ranged DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): #1 Phase 1 Raid DPS Hunter (1,028.3 sim DPS) pairing Lacerating Strikes + Expose Prey + Predator's Edge 5/5 + Surefooted 3/3 (+3% Hit) + Mortal Shots 5/5; Pet Hit scales from Ranged Hit.",
            weapon = "Slow Bow / Crossbow + High-Agility 2H Polearm/Staff + Quiver",
            priority = "Ranged Hit Cap (9% Raid -- 6% Gear w/ Surefooted 3/3) > Agility (scales Lightning Reflexes!) > Crit > Attack Power",
            caps = { meleeHit = 9, critTarget = 25 },
            order = {
                -- Tab 2 Marksmanship (20 pts)
                { 2, "Lethal Attacks", 5 }, { 2, "Efficiency", 5 }, { 2, "Careful Aim", 5 },
                { 2, "Mortal Shots", 5 },
                -- Tab 3 Survival (31 pts): legal Expose Prey 2/2 -> Lacerating Strikes 1/1
                { 3, "Improved Tracking", 5 },
                { 3, "Savage Strikes", 2 }, { 3, "Survivalist", 5 },
                { 3, "Surefooted", 3 },
                { 3, "Predator's Edge", 5 },
                { 3, "Expose Prey", 2 }, { 3, "Resourcefulness", 2 }, { 3, "Strider Kick", 1 },
                { 3, "Lightning Reflexes", 5 }, { 3, "Lacerating Strikes", 1 },
            },
        },
        {
            id = "hunt_pvp", label = "Hunter MM / Surv Heavy Burst PvP (0/27/24)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Recalculated PvP Champion (95.01 vs 87.30) -- Hawk Eye 3/3 + Barrage 3/3 + Scatter Shot + Surefooted 3/3 (+3% Ranged/Pet Hit) + Strider Kick + Deterrence/Counterattack; Explosive Trap triggers Entrapment.",
            weapon = "Slow Bow / Crossbow (Bloodseeker 19107 / R14) + Stamina/Agility 2H + Quiver",
            priority = "PvP Ranged Hit (5% -- only 2% Gear needed w/ Surefooted 3/3!) > Stamina (15 HP/Stam >20) > Agility > Ranged Crit",
            caps = { meleeHit = 5, critTarget = 24 },
            order = {
                -- Tab 2 Marksmanship (27 pts)
                { 2, "Hawk Eye", 3 }, { 2, "Lethal Attacks", 5 },
                { 2, "Efficiency", 5 }, { 2, "Careful Aim", 5 },
                { 2, "Trueshot Aura", 1 }, { 2, "Mortal Shots", 4 },
                { 2, "Barrage", 3 }, { 2, "Scatter Shot", 1 },
                -- Tab 3 Survival (24 pts): legal 1.60.1 tree (zero removed Killer Instinct!)
                { 3, "Deflection", 5 },
                { 3, "Entrapment", 3 }, { 3, "Improved Wing Clip", 3 }, { 3, "Survivalist", 4 },
                { 3, "Surefooted", 3 }, { 3, "Deterrence", 1 }, { 3, "Clever Traps", 2 },
                { 3, "Counterattack", 1 }, { 3, "Survival Tactics", 1 },
                { 3, "Strider Kick", 1 },
            },
        },
    },
    MAGE = {
        {
            id = "frost_lvl", label = "Frost Raid / Leveling (12/5/34)", role = "Caster DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Legal Frost Raid/Leveling replacing impossible 0/0/51 -- Precision 3/3 (+6% ALL Spell Hit), Arcane Concentration 5/5, Incineration 5/5, Fingers of Frost 2/2, Winter's Chill 5/5 & Ice Barrier.",
            weapon = "2H Staff or 1H Sword/Dagger + Off-Hand (+ Wand)",
            priority = "Spell Hit Cap (16% Raid -- 10% Gear w/ Precision 3/3!) > Frost Spell Power > Spell Crit > Intellect",
            caps = { spellHit = 16, critTarget = 18 },
            order = {
                -- Tab 3 Frost (34 pts): WoW Forever 16001 legal 7-tier progression
                { 3, "Improved Frostbolt", 5 }, { 3, "Precision", 3 },
                { 3, "Ice Shards", 5 }, { 3, "Improved Frost Nova", 2 },
                { 3, "Frost Channeling", 3 }, { 3, "Ice Lance", 1 }, { 3, "Improved Blizzard", 1 },
                { 3, "Ice Block", 1 }, { 3, "Shatter", 3 }, { 3, "Arctic Reach", 1 },
                { 3, "Cold Snap", 1 }, { 3, "Fingers of Frost", 2 },
                { 3, "Winter's Chill", 5 }, { 3, "Ice Barrier", 1 },
                -- Tab 1 Arcane (12 pts)
                { 1, "Improved Channeling", 5 },
                { 1, "Arcane Subtlety", 2 }, { 1, "Arcane Concentration", 5 },
                -- Tab 2 Fire (5 pts)
                { 2, "Incineration", 5 },
            },
        },
        {
            id = "frost_32_16_3", label = "Frost Leveling Hybrid (16/3/32)", role = "Caster DPS",
            sourceName = "MAXROLL.GG", sourceUrl = "https://maxroll.gg/wow", updated = "2026-12-15",
            weapon = "2H Staff or 1H Sword/Dagger + Off-Hand (+ High-DPS Wand)",
            priority = "Spell Hit Cap (16% Raid -- 10% Gear w/ Precision 3/3!) > Frost Spell Power > Intellect > Spell Crit",
            caps = { spellHit = 16, critTarget = 18 },
            order = {
                -- Tab 3 Frost (32 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (8 pts)
                { 3, "Improved Frostbolt", 5 }, { 3, "Precision", 3 },
                -- Row 2 (7 pts -> 15 total)
                { 3, "Ice Shards", 5 }, { 3, "Improved Frost Nova", 2 },
                -- Row 3 (5 pts -> 20 total)
                { 3, "Improved Blizzard", 3 }, { 3, "Frost Channeling", 1 }, { 3, "Ice Lance", 1 },
                -- Row 4 (5 pts -> 25 total)
                { 3, "Ice Block", 1 }, { 3, "Shatter", 3 }, { 3, "Arctic Reach", 1 },
                -- Row 5 (1 pt -> 26 total)
                { 3, "Cold Snap", 1 },
                -- Row 6 (5 pts -> 31 total) & Row 7 (1 pt -> 32 total)
                { 3, "Winter's Chill", 5 }, { 3, "Ice Barrier", 1 },
                -- Tab 1 Arcane (16 pts): Row 1 -> Row 2 -> Row 3
                { 1, "Improved Channeling", 5 },
                { 1, "Arcane Subtlety", 2 }, { 1, "Arcane Concentration", 5 }, { 1, "Missile Barrage", 2 },
                { 1, "Arcane Impact", 2 },
                -- Tab 2 Fire (3 pts): Row 1
                { 2, "Incineration", 3 },
            },
        },
        {
            id = "arc_pve", label = "Arcane / Fire Raid (31/17/3)", role = "Caster DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Upgraded Arcane Raid adding Frost Precision 3/3 (+6% ALL Spell Hit = +37.7 DPS!) alongside Arcane Power, Arcane Wrath & Ignite 5/5.",
            weapon = "2H Staff or 1H + Off-Hand (Spell Power / Crit)",
            priority = "Spell Hit Cap (16% Raid -- 10% Gear w/ Precision 3/3!) > Spell Power > Spell Crit > Intellect",
            caps = { spellHit = 16, critTarget = 22 },
            order = {
                -- Tab 1 Arcane (31 pts)
                { 1, "Improved Channeling", 5 },
                { 1, "Arcane Subtlety", 2 }, { 1, "Arcane Concentration", 5 }, { 1, "Missile Barrage", 2 },
                { 1, "Arcane Impact", 3 }, { 1, "Arcane Blast", 1 },
                { 1, "Arcane Meditation", 3 }, { 1, "Arcane Wrath", 1 },
                { 1, "Presence of Mind", 1 }, { 1, "Arcane Mind", 4 },
                { 1, "Arcane Instability", 3 }, { 1, "Arcane Power", 1 },
                -- Tab 2 Fire (17 pts)
                { 2, "Incineration", 5 }, { 2, "Accelerant", 5 },
                { 2, "Ignite", 5 }, { 2, "Flame Throwing", 2 },
                -- Tab 3 Frost (3 pts): +6% ALL Spell Hit!
                { 3, "Precision", 3 },
            },
        },
        {
            id = "arc_pvp", label = "Arcane / Frost Burst PvP (31/0/20)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): #1 BG Burst Mage (104.54 score) pairing Arcane Power + PoM + Improved Counterspell 2/2 (4s Silence) with Shatter 3/3, Ice Block & Precision 2/3 (4% ALL Hit)!",
            weapon = "1H Spellblade + Tome of the Ice Lord (19310) / 2H Staff (Stamina + Spell Power + Crit)",
            priority = "PvP Spell Hit (3% -- covered by Precision 2/3 = 4%!) > Stamina (15 HP/Stam >20) > Spell Power > Spell Crit > Intellect",
            caps = { spellHit = 3, critTarget = 20 },
            order = {
                -- Tab 1 Arcane (31 pts)
                { 1, "Improved Channeling", 5 },
                { 1, "Arcane Subtlety", 2 }, { 1, "Arcane Concentration", 5 }, { 1, "Missile Barrage", 2 },
                { 1, "Arcane Impact", 3 }, { 1, "Arcane Blast", 1 },
                { 1, "Improved Counterspell", 2 }, { 1, "Arcane Wrath", 1 }, { 1, "Arcane Meditation", 1 },
                { 1, "Presence of Mind", 1 }, { 1, "Arcane Mind", 4 },
                { 1, "Arcane Instability", 3 }, { 1, "Arcane Power", 1 },
                -- Tab 3 Frost (20 pts)
                { 3, "Improved Frostbolt", 5 }, { 3, "Precision", 2 },
                { 3, "Ice Shards", 5 }, { 3, "Improved Frost Nova", 2 }, { 3, "Frostbite", 1 },
                { 3, "Ice Lance", 1 },
                { 3, "Ice Block", 1 }, { 3, "Shatter", 3 },
            },
        },
        {
            id = "fire_pve", label = "Fire Raid DPS (15/33/3)", role = "Caster DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): #1 Mage Raid DPS (786.3 sim DPS) pairing Combustion + Heating Up + Ignite 5/5 + Improved Scorch 3/3 with Frost Precision 3/3 (+6% ALL Spell Hit) & Clearcasting!",
            weapon = "2H Staff or 1H Spellblade + Off-Hand (+ Wand)",
            priority = "Spell Hit Cap (16% Raid -- 10% Gear w/ Precision 3/3!) > Spell Crit (Ignite/Heating Up) > Fire Spell Power > Intellect",
            caps = { spellHit = 16, critTarget = 24 },
            order = {
                -- Tab 2 Fire (33 pts)
                { 2, "Incineration", 5 }, { 2, "Accelerant", 5 },
                { 2, "Ignite", 5 }, { 2, "Flame Throwing", 2 },
                { 2, "Pyroblast", 1 }, { 2, "Improved Fire Blast", 2 },
                { 2, "Improved Scorch", 3 }, { 2, "Heating Up", 1 }, { 2, "Master of Elements", 2 },
                { 2, "Critical Mass", 3 },
                { 2, "Fire Power", 3 }, { 2, "Combustion", 1 },
                -- Tab 1 Arcane (15 pts)
                { 1, "Improved Channeling", 5 },
                { 1, "Arcane Subtlety", 2 }, { 1, "Arcane Concentration", 5 }, { 1, "Missile Barrage", 2 },
                { 1, "Arcane Impact", 1 },
                -- Tab 3 Frost (3 pts): +6% ALL Spell Hit!
                { 3, "Precision", 3 },
            },
        },
        {
            id = "fire_pvp", label = "Fire Burst PvP (15/34/2)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Fire PvP Burst pairing Impact 3/3 Stun + Blast Wave + Heating Up + Combustion with Precision 2/3 (4% ALL PvP Hit) & Clearcasting.",
            weapon = "1H Spellblade + Tome of Fiery Arcana (19311) / Staff (Stamina + Spell Crit + Fire SP)",
            priority = "PvP Spell Hit (3% -- covered by Precision 2/3 = 4%!) > Stamina (15 HP/Stam >20) > Spell Crit > Fire Spell Power",
            caps = { spellHit = 3, critTarget = 22 },
            order = {
                -- Tab 2 Fire (34 pts)
                { 2, "Incineration", 5 }, { 2, "Accelerant", 5 },
                { 2, "Ignite", 5 }, { 2, "Flame Throwing", 2 }, { 2, "Impact", 3 },
                { 2, "Pyroblast", 1 }, { 2, "Improved Fire Blast", 2 },
                { 2, "Heating Up", 1 }, { 2, "Improved Scorch", 2 },
                { 2, "Critical Mass", 3 }, { 2, "Blast Wave", 1 },
                { 2, "Fire Power", 3 }, { 2, "Combustion", 1 },
                -- Tab 1 Arcane (15 pts)
                { 1, "Improved Channeling", 5 }, { 1, "Arcane Resilience", 3 },
                { 1, "Arcane Subtlety", 2 }, { 1, "Arcane Concentration", 5 },
                -- Tab 3 Frost (2 pts): +4% ALL Spell Hit!
                { 3, "Precision", 2 },
            },
        },
        {
            id = "mage_pvp", label = "Mage PvP (17/0/34 Deep Frost + Imp CS)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): #1 Deep Frost PvP Champion (103.89 vs 101.81) -- adds Improved Counterspell 2/2 (4s Silence) + Precision 2/3 (4% ALL PvP Hit) alongside Ice Block, Cold Snap, Shatter & Ice Barrier!",
            weapon = "1H Spellblade + Tome of the Ice Lord (19310) / Staff (Stamina / Intellect / Spell Power)",
            priority = "PvP Spell Hit (3% -- covered by Precision 2/3 = 4%!) > Stamina (15 HP/Stam >20) > Spell Power > Spell Crit > Intellect",
            caps = { spellHit = 3, critTarget = 18 },
            order = {
                -- Tab 3 Frost (34 pts)
                { 3, "Improved Frostbolt", 5 }, { 3, "Precision", 2 },
                { 3, "Ice Shards", 5 }, { 3, "Frostbite", 3 }, { 3, "Improved Frost Nova", 2 },
                { 3, "Ice Lance", 1 }, { 3, "Frost Channeling", 2 },
                { 3, "Ice Block", 1 }, { 3, "Shatter", 3 }, { 3, "Arctic Reach", 2 },
                { 3, "Cold Snap", 1 }, { 3, "Fingers of Frost", 2 }, { 3, "Improved Cone of Cold", 2 },
                { 3, "Winter's Chill", 2 }, { 3, "Ice Barrier", 1 },
                -- Tab 1 Arcane (17 pts): unlocks Row 4 Improved Counterspell 2/2 (4s Silence!)
                { 1, "Improved Channeling", 5 }, { 1, "Arcane Resilience", 3 },
                { 1, "Arcane Subtlety", 2 }, { 1, "Arcane Concentration", 5 },
                { 1, "Improved Counterspell", 2 },
            },
        },
    },
    PRIEST = {
        {
            id = "shadow_lvl", label = "Shadow Raid / Leveling (14/0/37)", role = "Caster DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Shadow Focus 5/5 (+5% Shadow Hit at 1%/rank) + Silent Resolve 3/3 + Meditation 3/3 + Shadow Weaving 3/3 + Darkness 5/5 + Shadowform.",
            weapon = "High-DPS Wand + 2H Staff (Spirit / Shadow Power)",
            priority = "Spell Hit Cap (16% Raid -- 11% Gear w/ Shadow Focus 5/5!) > Shadow Power > Spirit > Intellect",
            caps = { spellHit = 16, critTarget = 12 },
            order = {
                -- Tab 3 Shadow (37 pts)
                { 3, "Spirit Tap", 5 }, { 3, "Shadow Focus", 5 },
                { 3, "Improved Shadow Word: Pain", 2 }, { 3, "Improved Mind Blast", 5 }, { 3, "Shadow Reach", 2 },
                { 3, "Mind Flay", 1 }, { 3, "Improved Mind Flay", 2 },
                { 3, "Vampiric Embrace", 1 }, { 3, "Shadow Weaving", 3 }, { 3, "Dark Inspiration", 3 },
                { 3, "Devouring Contagion", 2 },
                { 3, "Darkness", 5 }, { 3, "Shadowform", 1 },
                -- Tab 1 Discipline (14 pts)
                { 1, "Wand Specialization", 2 }, { 1, "Twin Disciplines", 5 },
                { 1, "Silent Resolve", 3 }, { 1, "Mental Strength", 1 },
                { 1, "Meditation", 3 },
            },
        },
        {
            id = "disc_pve", label = "Discipline Raid -- PI + Penance (31/20/0)", role = "Healer",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Flagship Discipline Raid Healer with Power Infusion, Penance, Divine Aegis 3/3, Renewed Hope 5/5 & Soul Warding (enhanced lower-rank PW:S scaling).",
            weapon = "1H Mace/Dagger + Off-Hand or 2H Staff (+Healing / MP5)",
            priority = "Bonus Healing > MP5 / Spirit > Intellect > Stamina",
            caps = { spellHit = 0, critTarget = 14 },
            order = {
                -- Tab 1 Discipline (31 pts): legal Soul Warding -> Renewed Hope & Penance -> Power Infusion
                { 1, "Twin Disciplines", 5 },
                { 1, "Silent Resolve", 3 }, { 1, "Mental Strength", 5 },
                { 1, "Improved Power Word: Shield", 3 }, { 1, "Inner Focus", 1 }, { 1, "Meditation", 3 },
                { 1, "Soul Warding", 1 },
                { 1, "Penance", 1 }, { 1, "Renewed Hope", 5 },
                { 1, "Divine Aegis", 3 }, { 1, "Power Infusion", 1 },
                -- Tab 2 Holy (20 pts)
                { 2, "Improved Renew", 3 }, { 2, "Holy Specialization", 5 },
                { 2, "Divine Fury", 5 },
                { 2, "Inspiration", 3 },
                { 2, "Improved Healing", 3 }, { 2, "Holy Binding", 1 },
            },
        },
        {
            id = "disc_pvp", label = "Discipline / Holy Arena PvP (26/25/0)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Premier Healing PvP Priest pairing Soul Warding + Penance + Improved Mana Burn 2/2 + Martyrdom 2/2 with Spell Warding 5/5, Blessed Recovery 3/3 & Spirit of Redemption.",
            weapon = "1H Spellblade/Mace + Lei of the Lifegiver (19312) / Staff (High Stamina + Healing)",
            priority = "Stamina (15 HP/Stam >20) > Bonus Healing > Intellect > MP5 > 3% PvP Spell Hit",
            caps = { spellHit = 3, critTarget = 12 },
            order = {
                -- Tab 1 Discipline (26 pts)
                { 1, "Twin Disciplines", 5 },
                { 1, "Silent Resolve", 3 }, { 1, "Martyrdom", 2 }, { 1, "Mental Strength", 2 },
                { 1, "Improved Power Word: Shield", 3 }, { 1, "Inner Focus", 1 }, { 1, "Meditation", 3 },
                { 1, "Soul Warding", 1 }, { 1, "Improved Mana Burn", 2 },
                { 1, "Penance", 1 }, { 1, "Renewed Hope", 2 },
                { 1, "Divine Aegis", 1 },
                -- Tab 2 Holy (25 pts)
                { 2, "Improved Renew", 3 }, { 2, "Holy Specialization", 5 },
                { 2, "Spell Warding", 5 }, { 2, "Divine Fury", 2 },
                { 2, "Holy Nova", 1 }, { 2, "Blessed Recovery", 3 }, { 2, "Inspiration", 3 },
                { 2, "Holy Reach", 2 },
                { 2, "Spirit of Redemption", 1 },
            },
        },
        {
            id = "holy_pve", label = "Holy Raid -- Prayer of Mending (20/31/0)", role = "Healer",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Deep Holy Raid Healer featuring Prayer of Mending + Spirit of Redemption + Spiritual Healing 3/3 + Soul Warding (zero cooldown PW:S).",
            weapon = "1H Mace/Dagger + Off-Hand or 2H Staff (+Healing / MP5)",
            priority = "Bonus Healing > MP5 / Spirit > Intellect > Stamina",
            caps = { spellHit = 0, critTarget = 12 },
            order = {
                -- Tab 2 Holy (31 pts): legal Spirit of Redemption -> Prayer of Mending
                { 2, "Improved Renew", 3 }, { 2, "Holy Specialization", 5 },
                { 2, "Divine Fury", 5 },
                { 2, "Inspiration", 3 }, { 2, "Blessed Recovery", 2 },
                { 2, "Improved Healing", 3 }, { 2, "Holy Reach", 2 },
                { 2, "Spirit of Redemption", 1 }, { 2, "Spiritual Guidance", 3 },
                { 2, "Spiritual Healing", 3 }, { 2, "Prayer of Mending", 1 },
                -- Tab 1 Discipline (20 pts): unlocks Soul Warding!
                { 1, "Twin Disciplines", 5 },
                { 1, "Silent Resolve", 3 }, { 1, "Mental Strength", 2 },
                { 1, "Improved Power Word: Shield", 3 }, { 1, "Inner Focus", 1 }, { 1, "Meditation", 3 }, { 1, "Mental Agility", 2 },
                { 1, "Soul Warding", 1 },
            },
        },
        {
            id = "priest_pvp", label = "Priest PvP (16/0/35 Shadow / Soul Warding)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Recalculated Shadow PvP Champion (97.65 vs 90.24) -- Soul Warding + Silent Resolve 3/3 + Imp. Mind Flay 2/2 + Shadow Focus 3/5 (3% PvP Hit) + Silence + Shadowform; Chastise usable in Shadowform!",
            weapon = "1H Spellblade + Tome of Shadow Force (19309) / Staff (High Stamina + Shadow Power)",
            priority = "PvP Spell Hit (3% -- covered by Shadow Focus 3/5!) > Stamina (15 HP/Stam >20) > Shadow Power > Intellect",
            caps = { spellHit = 3, critTarget = 12 },
            order = {
                -- Tab 3 Shadow (35 pts)
                { 3, "Blackout", 5 }, { 3, "Shadow Focus", 3 },
                { 3, "Improved Shadow Word: Pain", 2 }, { 3, "Improved Mind Blast", 5 }, { 3, "Shadow Reach", 2 },
                { 3, "Improved Psychic Scream", 2 }, { 3, "Mind Flay", 1 }, { 3, "Improved Mind Flay", 2 },
                { 3, "Vampiric Embrace", 1 }, { 3, "Shadow Weaving", 3 },
                { 3, "Silence", 1 }, { 3, "Devouring Contagion", 2 },
                { 3, "Darkness", 5 }, { 3, "Shadowform", 1 },
                -- Tab 1 Discipline (16 pts): unlocks Soul Warding!
                { 1, "Twin Disciplines", 5 },
                { 1, "Silent Resolve", 3 }, { 1, "Martyrdom", 2 },
                { 1, "Improved Power Word: Shield", 3 }, { 1, "Inner Focus", 1 }, { 1, "Meditation", 1 },
                { 1, "Soul Warding", 1 },
            },
        },
    },
    ROGUE = {
        {
            id = "assa_pve", label = "Assassination Mutilate Raid (31/20/0)", role = "Melee DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): S-Tier Phase 1 Raid Assassination pairing Mutilate + Seal Fate 3/3 + Venom + Vile Poisons 5/5 with Combat Precision 3/3 (+3% Hit) & Weapon Expertise 2/2.",
            weapon = "Dual Daggers (Fast/Slow Deadly + Instant Poison; Agility / AP / Hit)",
            priority = "Melee Hit Cap (9% Raid -- 6% Gear w/ Precision 3/3!) > 6.5% Expertise > Agility > Crit > Attack Power",
            caps = { meleeHit = 9, critTarget = 26 },
            order = {
                -- Tab 1 Assassination (31 pts): legal Malice -> Lethality 2/2 & Venom -> Mutilate
                { 1, "Improved Gouge", 2 }, { 1, "Malice", 5 },
                { 1, "Ruthlessness", 3 }, { 1, "Improved Slice and Dice", 3 },
                { 1, "Lethality", 2 }, { 1, "Blood Splatter", 1 },
                { 1, "Vile Poisons", 5 }, { 1, "Cold Blood", 1 }, { 1, "Improved Poisons", 3 },
                { 1, "Relentless Strikes", 1 }, { 1, "Venom", 1 },
                { 1, "Seal Fate", 3 }, { 1, "Mutilate", 1 },
                -- Tab 2 Combat (20 pts): Precision 3/3 -> Weapon Expertise 2/2
                { 2, "Coup de Grace", 3 }, { 2, "Efficient Strikes", 2 },
                { 2, "Puncturing Wounds", 3 }, { 2, "Precision", 3 }, { 2, "Deflection", 1 },
                { 2, "Endurance", 2 }, { 2, "Composure", 1 },
                { 2, "Weapon Expertise", 2 }, { 2, "Aggression", 3 },
            },
        },
        {
            id = "assa_pvp", label = "Assassination Mutilate PvP (31/0/20)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): BG Burst Assassination pairing Mutilate + Cold Blood + Vigor 2/2 + Imp. Kidney Shot 2/2 with Dirty Deeds 2/2, Dirty Tricks 2/2 & Premeditation.",
            weapon = "Dual High-Top-End Daggers (Stamina + Agility + Crit; Grimstitch 3pc = -3s Kidney Shot!)",
            priority = "PvP Melee Hit (5%) > Stamina (15 HP/Stam >20) > Agility > Crit > Attack Power",
            caps = { meleeHit = 5, critTarget = 25 },
            order = {
                -- Tab 1 Assassination (31 pts)
                { 1, "Improved Gouge", 3 }, { 1, "Malice", 5 },
                { 1, "Ruthlessness", 3 }, { 1, "Improved Slice and Dice", 2 },
                { 1, "Vigor", 2 }, { 1, "Lethality", 2 },
                { 1, "Cold Blood", 1 }, { 1, "Improved Poisons", 4 }, { 1, "Vile Poisons", 2 },
                { 1, "Venom", 1 }, { 1, "Improved Kidney Shot", 2 },
                { 1, "Seal Fate", 3 }, { 1, "Mutilate", 1 },
                -- Tab 3 Subtlety (20 pts)
                { 3, "Master of Deception", 3 }, { 3, "Opportunity", 5 },
                { 3, "Dirty Deeds", 2 }, { 3, "Camouflage", 3 }, { 3, "Dirty Tricks", 2 },
                { 3, "Initiative", 3 }, { 3, "Premeditation", 1 },
                { 3, "Elusiveness", 1 },
            },
        },
        {
            id = "combat_lvl", label = "Combat Swords Leveling (16/35/0)", role = "Melee DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Legal 16/35/0 Combat Swords (Precision 3/3 + Weapon Expertise 2/2 + Blade Flurry + Adrenaline Rush + Lethality 2/2).",
            weapon = "Slow Main-Hand Sword + Fast Off-Hand Sword/Dagger",
            priority = "Melee Hit Cap (9% Raid -- 6% Gear w/ Precision 3/3!) > 6.5% Expertise > Agility > Crit > Attack Power",
            caps = { meleeHit = 9, critTarget = 24 },
            order = {
                -- Tab 2 Combat (35 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                { 2, "Efficient Strikes", 2 }, { 2, "Coup de Grace", 3 },
                { 2, "Deflection", 3 }, { 2, "Precision", 3 },
                { 2, "Riposte", 1 }, { 2, "Endurance", 2 }, { 2, "Composure", 1 },
                { 2, "Weapon Expertise", 2 }, { 2, "Aggression", 3 }, { 2, "Flawless Execution", 1 },
                { 2, "Dual Wield Specialization", 2 }, { 2, "Blade Flurry", 1 }, { 2, "Hack and Slash", 5 },
                { 2, "Flash of Steel", 5 }, { 2, "Adrenaline Rush", 1 },
                -- Tab 1 Assassination (16 pts): legal 1.60.1 tree (Malice 5 -> Lethality 2!)
                { 1, "Improved Gouge", 3 }, { 1, "Malice", 5 },
                { 1, "Ruthlessness", 3 }, { 1, "Improved Slice and Dice", 3 },
                { 1, "Lethality", 2 },
            },
        },
        {
            id = "rogue_pvp", label = "Subtlety / Hemo (21/0/30 PvP & S-Tier P1 Raid DPS)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): S-Tier Phase 1 Raid & Premier PvP Hemorrhage / Preparation / Boot Knife 5/5 + Cold Blood / Vigor 2/2 / Lethality 2/2.",
            weapon = "Slow Main-Hand Sword/Mace (Vis'kag / R14) + Fast Off-Hand (Grimstitch 3pc = -3s KS!)",
            priority = "PvP Hit (5%) > Stamina (15 HP/Stam >20) > Agility > Crit > Attack Power",
            caps = { meleeHit = 5, critTarget = 22 },
            order = {
                -- Tab 3 Subtlety (30 pts): legal 1.60.1 tree (Boot Knife 5/5 in Row 6!)
                { 3, "Master of Deception", 3 }, { 3, "Opportunity", 3 }, { 3, "Setup", 2 },
                { 3, "Camouflage", 3 }, { 3, "Dirty Deeds", 2 },
                { 3, "Initiative", 3 }, { 3, "Serrated Blades", 3 }, { 3, "Premeditation", 1 },
                { 3, "Elusiveness", 2 }, { 3, "Ghostly Strike", 1 },
                { 3, "Preparation", 1 }, { 3, "Hemorrhage", 1 },
                { 3, "Boot Knife", 5 },
                -- Tab 1 Assassination (21 pts): legal 1.60.1 tree (Lethality 2/2 + Cold Blood!)
                { 1, "Improved Gouge", 3 }, { 1, "Malice", 5 },
                { 1, "Ruthlessness", 3 }, { 1, "Improved Slice and Dice", 3 },
                { 1, "Vigor", 2 }, { 1, "Blood Splatter", 1 }, { 1, "Lethality", 2 },
                { 1, "Cold Blood", 1 }, { 1, "Improved Poisons", 1 },
            },
        },
    },
    SHAMAN = {
        {
            id = "enh_lvl", label = "Enhancement Leveling / Raid (0/39/12)", role = "Melee DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-11-26",
            mechanicNote = "WoW Forever (16001): Normalized Maelstrom Weapon (+1/3/5/7/9% Spell Hit) scales with main-hand weapon speed and Windfury procs — favor slow MH weapons.",
            weapon = "Slow Main-Hand 2H or Slow Matched Dual-Wield (Maximizes Maelstrom + Windfury)",
            priority = "Melee Hit Cap (9% Raid / 6% Dung / 5% PvP) > 6.5% Expertise > Strength > Agility > Crit > Intellect",
            caps = { meleeHit = 9, spellHit = 0, critTarget = 20 },
            order = {
                -- Tab 2 Enhancement (39 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (10 pts -> unlocks Row 2 & Row 3)
                { 2, "Thundering Strikes", 5 }, { 2, "Ancestral Knowledge", 5 },
                -- Row 2 (6 pts -> 16 total)
                { 2, "Mental Dexterity", 3 }, { 2, "Improved Lightning Shield", 3 },
                -- Row 3 (4 pts -> 20 total)
                { 2, "Elemental Weapons", 3 }, { 2, "Shamanistic Focus", 1 },
                -- Row 4 (8 pts -> 28 total)
                { 2, "Flurry", 5 }, { 2, "Stormstrike", 1 }, { 2, "Improved Ghost Wolf", 2 },
                -- Row 5 (5 pts -> 33 total)
                { 2, "Spirit Weapons", 1 }, { 2, "Mental Quickness", 2 }, { 2, "Improved Stormstrike", 2 },
                -- Row 6 (5 pts -> 38 total) & Row 7 (1 pt -> 39 total)
                { 2, "Maelstrom Weapon", 5 }, { 2, "Rage of the Farseer", 1 },
                -- Tab 3 Restoration (12 pts): Row 1 -> Row 2 -> Row 3
                { 3, "Tidal Focus", 5 }, { 3, "Mindfulness", 3 }, { 3, "Natural Grace", 3 },
                { 3, "Water Shield", 1 },
            },
        },
        {
            id = "enh_4_36_11", label = "Enhancement Leveling (4/36/11)", role = "Melee DPS",
            sourceName = "WOWFOREVERMETA.IO", sourceUrl = "https://wowforevermeta.io/", updated = "2026-11-26",
            mechanicNote = "WoW Forever (16001): Normalized Maelstrom Weapon (+1/3/5/7/9% Spell Hit) scales with main-hand weapon speed and Windfury procs — favor slow MH weapons.",
            weapon = "Slow 2H Axe/Mace or Slow Main-Hand Dual-Wield (Maelstrom + Windfury scaling)",
            priority = "Melee Hit Cap (9% Raid / 6% Dung / 5% PvP) > 6.5% Expertise > Strength > Agility > Crit > Intellect",
            caps = { meleeHit = 9, spellHit = 0, critTarget = 20 },
            order = {
                -- Tab 2 Enhancement (36 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (10 pts)
                { 2, "Thundering Strikes", 5 }, { 2, "Ancestral Knowledge", 5 },
                -- Row 2 (5 pts -> 15 total)
                { 2, "Mental Dexterity", 3 }, { 2, "Improved Lightning Shield", 2 },
                -- Row 3 (4 pts -> 19 total)
                { 2, "Elemental Weapons", 3 }, { 2, "Shamanistic Focus", 1 },
                -- Row 4 (6 pts -> 25 total)
                { 2, "Flurry", 5 }, { 2, "Stormstrike", 1 },
                -- Row 5 (5 pts -> 30 total)
                { 2, "Spirit Weapons", 1 }, { 2, "Mental Quickness", 2 }, { 2, "Improved Stormstrike", 2 },
                -- Row 6 (5 pts -> 35 total) & Row 7 (1 pt -> 36 total)
                { 2, "Maelstrom Weapon", 5 }, { 2, "Rage of the Farseer", 1 },
                -- Tab 3 Restoration (11 pts): Row 1 -> Row 2 -> Row 3
                { 3, "Tidal Focus", 5 }, { 3, "Mindfulness", 3 }, { 3, "Natural Grace", 2 },
                { 3, "Water Shield", 1 },
                -- Tab 1 Elemental (4 pts): Row 1
                { 1, "Concussion", 4 },
            },
        },
        {
            id = "enh_7_33_11", label = "Enhancement Leveling (7/33/11)", role = "Melee DPS",
            sourceName = "MOBALYTICS.GG", sourceUrl = "https://mobalytics.gg/wow", updated = "2026-11-26",
            mechanicNote = "WoW Forever (16001): Normalized Maelstrom Weapon (+1/3/5/7/9% Spell Hit) scales with main-hand weapon speed and Windfury procs — favor slow MH weapons.",
            weapon = "Slow 2H Axe/Mace or Slow Main-Hand Dual-Wield (Maelstrom + Windfury scaling)",
            priority = "Melee Hit Cap (9% Raid / 6% Dung / 5% PvP) > 6.5% Expertise > Strength > Agility > Crit > Intellect",
            caps = { meleeHit = 9, spellHit = 0, critTarget = 20 },
            order = {
                -- Tab 2 Enhancement (33 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (10 pts)
                { 2, "Thundering Strikes", 5 }, { 2, "Ancestral Knowledge", 5 },
                -- Row 2 (5 pts -> 15 total)
                { 2, "Mental Dexterity", 3 }, { 2, "Improved Lightning Shield", 2 },
                -- Row 3 (4 pts -> 19 total)
                { 2, "Elemental Weapons", 3 }, { 2, "Shamanistic Focus", 1 },
                -- Row 4 (6 pts -> 25 total)
                { 2, "Flurry", 5 }, { 2, "Stormstrike", 1 },
                -- Row 5 (5 pts -> 30 total)
                { 2, "Spirit Weapons", 1 }, { 2, "Mental Quickness", 2 }, { 2, "Improved Stormstrike", 2 },
                -- Row 6 (3 pts -> 33 total)
                { 2, "Maelstrom Weapon", 3 },
                -- Tab 3 Restoration (11 pts): Row 1 -> Row 2 -> Row 3
                { 3, "Tidal Focus", 5 }, { 3, "Mindfulness", 3 }, { 3, "Natural Grace", 2 },
                { 3, "Water Shield", 1 },
                -- Tab 1 Elemental (7 pts): Row 1
                { 1, "Concussion", 5 }, { 1, "Convection", 2 },
            },
        },
        {
            id = "ele_pve", label = "Elemental Raid DPS (31/0/20)", role = "Caster DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Fixed Tidal Mastery 5/5 (+5% Lightning Crit = +22.9 FREE Raid DPS!) + Lightning Mastery capstone; Elemental has zero hit talents (full 16% Raid Hit from gear).",
            weapon = "1H Spell Mace/Dagger + Shield (The Immovable Object / R14) + Totem of Urgency (279249)",
            priority = "Spell Hit Cap (16% Raid -- zero Ele hit talents!) > Spell Crit > Spell Power > Intellect",
            caps = { spellHit = 16, critTarget = 22 },
            order = {
                -- Tab 1 Elemental (31 pts)
                { 1, "Concussion", 5 }, { 1, "Convection", 5 },
                { 1, "Elemental Alacrity", 3 }, { 1, "Call of Flame", 3 },
                { 1, "Elemental Focus", 1 },
                { 1, "Trial by Fire", 2 }, { 1, "Eye of the Storm", 2 },
                { 1, "Call of Thunder", 1 }, { 1, "Lightning Overload", 3 },
                { 1, "Elemental Fury", 5 }, { 1, "Lightning Mastery", 1 },
                -- Tab 3 Restoration (20 pts): full Tidal Mastery 5/5!
                { 3, "Tidal Focus", 5 }, { 3, "Improved Healing Wave", 5 },
                { 3, "Totemic Focus", 4 }, { 3, "Water Shield", 1 },
                { 3, "Tidal Mastery", 5 },
            },
        },
        {
            id = "ele_pvp", label = "Elemental / NS Burst PvP (30/0/21)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): #1 Elemental PvP Champion (+31.1% score over ele_pve!) -- TRUE Nature's Swiftness instant Chain Lightning + Earthbound root + Tidal Mastery 5/5 + Elemental Fury 5/5!",
            weapon = "1H Spellblade/Mace + The Immovable Object (19321) / R14 Shield + Totem of Urgency (279249)",
            priority = "PvP Spell Hit (3% -- zero Ele hit talents!) > Stamina (15 HP/Stam >20) > Spell Crit > Spell Power > Armor",
            caps = { spellHit = 3, critTarget = 22 },
            order = {
                -- Tab 1 Elemental (30 pts): Earthbound + Lightning Overload 3/3 + Elemental Fury 5/5
                { 1, "Concussion", 5 }, { 1, "Convection", 5 },
                { 1, "Elemental Alacrity", 3 }, { 1, "Call of Flame", 2 },
                { 1, "Elemental Focus", 1 }, { 1, "Elemental Warding", 2 },
                { 1, "Earthbound", 1 }, { 1, "Eye of the Storm", 2 },
                { 1, "Elemental Reach", 1 }, { 1, "Lightning Overload", 3 },
                { 1, "Elemental Fury", 5 },
                -- Tab 3 Restoration (21 pts): full Tidal Mastery 5/5 + Nature's Swiftness 1/1!
                { 3, "Tidal Focus", 5 }, { 3, "Improved Healing Wave", 5 },
                { 3, "Natural Grace", 2 }, { 3, "Totemic Focus", 2 },
                { 3, "Water Shield", 1 },
                { 3, "Tidal Mastery", 5 },
                { 3, "Nature's Swiftness", 1 },
            },
        },
        {
            id = "resto_pve", label = "Restoration Raid Healer (0/5/46)", role = "Healer",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Legal 0/5/46 Chain Heal / Riptide Raid Healer (Healing Way 3/3 prerequisite satisfied for Riptide!).",
            weapon = "1H Healing Mace + Shield (+Healing / MP5 + Totem)",
            priority = "Bonus Healing > MP5 > Intellect > Spell Crit",
            caps = { spellHit = 0, critTarget = 12 },
            order = {
                -- Tab 3 Restoration (46 pts): Healing Way 3/3 unlocks Riptide!
                { 3, "Improved Healing Wave", 5 }, { 3, "Tidal Focus", 5 },
                { 3, "Totemic Focus", 2 }, { 3, "Mindfulness", 3 }, { 3, "Natural Grace", 3 },
                { 3, "Ancestral Healing", 3 }, { 3, "Healing Focus", 3 }, { 3, "Water Shield", 1 },
                { 3, "Tidal Mastery", 5 }, { 3, "Restorative Totems", 5 }, { 3, "Mana Tide Totem", 1 },
                { 3, "Healing Way", 3 }, { 3, "Nature's Swiftness", 1 },
                { 3, "Purification", 5 }, { 3, "Riptide", 1 },
                -- Tab 2 Enhancement (5 pts): Row 1
                { 2, "Ancestral Knowledge", 5 },
            },
        },
    },
    WARRIOR = {
        {
            id = "arms_lvl", label = "Arms Leveling / PvE (31/20/0)", role = "Melee DPS",
            sourceName = "ILLUSORYBIAS PVE RAID", updated = "2026-12-15",
            weapon = "Slow 2H Axe / Sword / Polearm (Highest Top-End Damage)",
            priority = "Melee Hit Cap (9% Raid / 6% Dung / 5% PvP) > 6.5% Expertise > Strength > Crit > Stamina",
            caps = { meleeHit = 9, critTarget = 22 },
            order = {
                -- Tab 1 Arms (31 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                { 1, "Deflection", 5 }, { 1, "Improved Rend", 3 },
                { 1, "Improved Tactical Mastery", 3 }, { 1, "Improved Overpower", 2 },
                { 1, "Anger Management", 1 }, { 1, "Deep Wounds", 3 },
                { 1, "Impale", 2 }, { 1, "Two-Handed Weapon Specialization", 3 },
                { 1, "Sweeping Strikes", 1 }, { 1, "Weaponmaster", 5 },
                { 1, "Improved Hamstring", 2 }, { 1, "Mortal Strike", 1 },
                -- Tab 2 Fury (20 pts)
                { 2, "Cruelty", 5 }, { 2, "Booming Voice", 5 },
                { 2, "Unbridled Wrath", 5 },
                { 2, "Piercing Howl", 1 }, { 2, "Enrage", 4 },
            },
        },
        {
            id = "arms_pvp", label = "Arms Mortal Strike PvP (31/20/0)", role = "PvP",
            sourceName = "ILLUSORYBIAS PVP", updated = "2026-12-15",
            mechanicNote = "WoW Forever (16001): Dedicated Arms PvP Champion -- Improved Charge 2/2 + Improved Hamstring 3/3 + Mortal Strike + Piercing Howl + Improved Execute 2/2 (Note: Furious Precision is Off-Hand Hit only; full 5% PvP Hit from gear).",
            weapon = "Slow 2H Axe / Sword / Mace (The Unstoppable Force 19323 -> R14 2H; Minor Speed boots)",
            priority = "PvP Melee Hit (5% from gear!) > Stamina (15 HP/Stam >20) > Strength > Crit > Armor",
            caps = { meleeHit = 5, critTarget = 24 },
            order = {
                -- Tab 1 Arms (31 pts): max PvP control (Improved Charge 2/2 + Improved Hamstring 3/3 + Mortal Strike)
                { 1, "Deflection", 5 }, { 1, "Improved Rend", 3 },
                { 1, "Improved Tactical Mastery", 3 }, { 1, "Improved Charge", 2 }, { 1, "Improved Overpower", 2 },
                { 1, "Anger Management", 1 }, { 1, "Deep Wounds", 3 },
                { 1, "Two-Handed Weapon Specialization", 3 }, { 1, "Impale", 2 },
                { 1, "Sweeping Strikes", 1 }, { 1, "Weaponmaster", 2 },
                { 1, "Improved Hamstring", 3 }, { 1, "Mortal Strike", 1 },
                -- Tab 2 Fury (20 pts): Cruelty 5 + Piercing Howl + Enrage 2 + Improved Execute 2
                { 2, "Cruelty", 5 }, { 2, "Booming Voice", 5 },
                { 2, "Unbridled Wrath", 5 },
                { 2, "Piercing Howl", 1 }, { 2, "Enrage", 2 },
                { 2, "Improved Execute", 2 },
            },
        },
        {
            id = "fury_pve", label = "Fury Raid DPS (17/34/0)", role = "Melee DPS",
            weapon = "Slow Main-Hand + Fast Off-Hand (Swords / Axes / Daggers)",
            priority = "Melee Hit Cap (9% Raid / 6% Dung / 5% PvP) > 6.5% Expertise > Crit > Strength / AP",
            caps = { meleeHit = 9, critTarget = 26 },
            order = {
                -- Tab 2 Fury (34 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (10 pts)
                { 2, "Cruelty", 5 }, { 2, "Booming Voice", 5 },
                -- Row 2 (5 pts -> 15 total)
                { 2, "Unbridled Wrath", 5 },
                -- Row 3 (5 pts -> 20 total)
                { 2, "Furious Precision", 3 }, { 2, "Enrage", 2 },
                -- Row 4 (7 pts -> 27 total)
                { 2, "Dual Wield Specialization", 5 }, { 2, "Improved Execute", 2 },
                -- Row 5 (1 pt -> 28 total)
                { 2, "Death Wish", 1 },
                -- Row 6 (5 pts -> 33 total) & Row 7 (1 pt -> 34 total)
                { 2, "Flurry", 3 }, { 2, "Improved Whirlwind", 2 }, { 2, "Bloodthirst", 1 },
                -- Tab 1 Arms (17 pts): Row 1 -> Row 2 -> Row 3 -> Row 4
                { 1, "Improved Heroic Strike", 3 }, { 1, "Improved Rend", 3 },
                { 1, "Improved Tactical Mastery", 3 }, { 1, "Improved Charge", 2 },
                { 1, "Anger Management", 1 }, { 1, "Deep Wounds", 3 },
                { 1, "Impale", 2 },
            },
        },
        {
            id = "prot_warr", label = "Protection Raid Tank (11/5/35)", role = "Tank",
            weapon = "Fast 1H Sword/Dagger + High-Armor Shield",
            priority = "Defense Cap (440) > Melee Hit Cap (9% Raid / 6% Dung) > 6.5% Expertise > Stamina > Dodge/Parry/Block",
            caps = { defense = 440, meleeHit = 9, critTarget = 12 },
            order = {
                -- Tab 3 Protection (35 pts): WoW Forever 16001 legal tier progression (5 pts/row)
                -- Row 1 (10 pts)
                { 3, "Shield Specialization", 5 }, { 3, "Improved Bloodrage", 2 }, { 3, "Iron Will", 3 },
                -- Row 2 (5 pts -> 15 total)
                { 3, "Anticipation", 5 },
                -- Row 3 (6 pts -> 21 total)
                { 3, "Last Stand", 1 }, { 3, "Defiance", 3 }, { 3, "Master of Defense", 2 },
                -- Row 4 (4 pts -> 25 total)
                { 3, "Improved Sunder Armor", 3 }, { 3, "Vanguard", 1 },
                -- Row 5 (4 pts -> 29 total)
                { 3, "Concussion Blow", 1 }, { 3, "Focused Rage", 3 },
                -- Row 6 (5 pts -> 34 total) & Row 7 (1 pt -> 35 total)
                { 3, "Bastion", 5 }, { 3, "Shield Slam", 1 },
                -- Tab 1 Arms (11 pts): Row 1 -> Row 2
                { 1, "Deflection", 5 }, { 1, "Improved Heroic Strike", 3 },
                { 1, "Improved Tactical Mastery", 3 },
                -- Tab 2 Fury (5 pts): Row 1
                { 2, "Cruelty", 5 },
            },
        },
    },
}

local function BuildSelectorSpecFromGuide(guideRec, templateById)
    if type(guideRec) ~= "table" then return nil end
    local baseId = guideRec.buildId
    local tpl = (baseId and type(templateById) == "table") and templateById[baseId] or nil
    local rawAlloc = tostring(guideRec.rawAlloc or guideRec.allocation or "51/51")
    local specName = tostring(guideRec.spec or (tpl and tpl.label) or "Class Spec")
    local label = specName
    if rawAlloc ~= "" and not string.find(label, rawAlloc, 1, true) then
        label = string.format("%s (%s)", specName, rawAlloc)
    end
    local srcTag = tostring(guideRec.sourceTag or guideRec.sourceKey or "WOWENGINE")
    local pdfFile = tostring(guideRec.pdfFile or guideRec.pdf or "")
    local orderTbl = (tpl and type(tpl.order) == "table") and tpl.order or {}
    local capsTbl = (tpl and type(tpl.caps) == "table") and tpl.caps or { defense = 0, meleeHit = 0, spellHit = 0, critTarget = 0 }

    return {
        id = tostring(guideRec.id or ("gi:" .. srcTag .. ":" .. specName)),
        baseBuildId = baseId,
        guideId = tostring(guideRec.id or ""),
        guideRecord = guideRec,
        sourceTag = srcTag,
        sourceName = srcTag,
        sourceUrl = (type(guideRec.url) == "string" and guideRec.url ~= "") and guideRec.url or (tpl and tpl.sourceUrl) or nil,
        pdfFile = pdfFile,
        slot = guideRec.slot,
        allocation = guideRec.allocation or (rawAlloc .. " (51/51)"),
        rawAlloc = rawAlloc,
        updated = guideRec.updated or (tpl and tpl.updated) or nil,
        mechanicNote = guideRec.notes or (tpl and tpl.mechanicNote) or nil,
        label = label,
        role = guideRec.role or (tpl and tpl.role) or "DPS",
        weapon = (tpl and tpl.weapon) or "Class Standard",
        priority = (tpl and tpl.priority) or "Hit Cap > Crit > Primary Stat",
        caps = capsTbl,
        order = orderTbl,
        hasOrder = (#orderTbl > 0),
        isCustom = false,
    }
end

-- Pulls all matching class specs from WOWEngine.GuideIndex (Ms. Herman / IllusoryBias PvE Raid & PvP,
-- third-party meta sources) merged with static TA.BUILDS templates, plus nil/type guards.
function TA:GetSelectorBuildsForClass(classTokenOverride)
    local cTok = classTokenOverride
    if not cTok and UnitClass then
        local _, ct = UnitClass("player")
        cTok = ct
    end
    cTok = string.upper(tostring(cTok or "WARRIOR"))

    local staticBuilds = TA.BUILDS[cTok] or TA.BUILDS.WARRIOR or {}
    local templateById = {}
    for _, b in ipairs(staticBuilds) do
        if type(b) == "table" and b.id then
            templateById[b.id] = b
        end
    end

    local result = {}
    local seenIds = {}
    local seenBaseIds = {}
    local gi = NS.GuideIndex or (_G.WOWEngine and _G.WOWEngine.GuideIndex)
    if type(gi) == "table" and type(gi.GetSelectorGuidesForClass) == "function" then
        local okG, guideList = pcall(gi.GetSelectorGuidesForClass, gi, cTok)
        if okG and type(guideList) == "table" then
            for _, g in ipairs(guideList) do
                local specObj = BuildSelectorSpecFromGuide(g, templateById)
                if specObj and not seenIds[specObj.id] then
                    seenIds[specObj.id] = true
                    if specObj.baseBuildId then seenBaseIds[specObj.baseBuildId] = true end
                    table.insert(result, specObj)
                end
            end
        end
    end

    -- Preserve any static TA.BUILDS entry not already represented by a GuideIndex entry
    for _, b in ipairs(staticBuilds) do
        if type(b) == "table" and b.id and not seenBaseIds[b.id] and not seenIds[b.id] then
            seenIds[b.id] = true
            table.insert(result, b)
        end
    end

    return result, cTok
end

function TA:GetPlayerClassBuilds()
    return TA:GetSelectorBuildsForClass(nil)
end

-- Returns playstyle- and source-filtered candidate specs for a given spec group (1=Primary, 2=Secondary)
-- with safe fallback when a filter has 0 exact matches.
function TA:GetFilteredBuildsForGroup(forGroup, playstyleOverride, sourceOverride, ignoreFilter)
    local grp = tonumber(forGroup) or TA:GetActiveSpecGroup()
    local cTok = nil
    if UnitClass then
        local okC, _, ct = pcall(UnitClass, "player")
        if okC and type(ct) == "string" and ct ~= "" then cTok = ct end
    end
    cTok = string.upper(tostring(cTok or "WARRIOR"))

    local staticBuilds = TA.BUILDS[cTok] or TA.BUILDS.WARRIOR or {}
    local templateById = {}
    for _, b in ipairs(staticBuilds) do
        if type(b) == "table" and b.id then templateById[b.id] = b end
    end

    local playstyle = playstyleOverride
    local sourceFilter = sourceOverride
    local showAllOverride = ignoreFilter and true or false
    if NS.PlanBuilder and type(NS.PlanBuilder.GetGroupFilterConfig) == "function" then
        local okF, ps, sf, showAll = pcall(NS.PlanBuilder.GetGroupFilterConfig, NS.PlanBuilder, grp)
        if okF then
            if playstyle == nil then playstyle = ps end
            if sourceFilter == nil then sourceFilter = sf end
            if ignoreFilter == nil then showAllOverride = showAll and true or false end
        end
    end

    if showAllOverride then
        playstyle = "All"
        sourceFilter = "ALL"
    end

    local result = {}
    local seenIds = {}
    local exactCount = 0
    local usedFallback = nil
    local gi = NS.GuideIndex or (_G.WOWEngine and _G.WOWEngine.GuideIndex)
    if type(gi) == "table" and type(gi.GetFilteredGuidesForClass) == "function" then
        local okG, guideList, exCnt, fb = pcall(gi.GetFilteredGuidesForClass, gi, cTok, playstyle, sourceFilter)
        if okG and type(guideList) == "table" then
            exactCount = tonumber(exCnt) or 0
            usedFallback = fb
            for _, g in ipairs(guideList) do
                local specObj = BuildSelectorSpecFromGuide(g, templateById)
                if specObj and not seenIds[specObj.id] then
                    seenIds[specObj.id] = true
                    table.insert(result, specObj)
                end
            end
        end
    end

    if #result == 0 then
        local allBuilds = TA:GetSelectorBuildsForClass(cTok)
        for _, b in ipairs(allBuilds) do
            table.insert(result, b)
        end
        usedFallback = usedFallback or "all_class"
    end

    return result, exactCount, usedFallback, tostring(playstyle or "All"), tostring(sourceFilter or "ALL")
end

-- Persist active tracked guide binding (sourceTag + pdfFile + guideId) per character & spec group
local function SaveTrackedGuideSelection(cKey, grp, picked)
    if not WOWEngineDB or type(picked) ~= "table" then return end
    WOWEngineDB.selectedSpecs = WOWEngineDB.selectedSpecs or {}
    WOWEngineDB.trackedGuides = WOWEngineDB.trackedGuides or {}
    local key = tostring(cKey) .. ":" .. tostring(grp)
    WOWEngineDB.selectedSpecs[key] = picked.id
    if grp == 1 then
        WOWEngineDB.selectedSpecs[cKey] = picked.id
    end
    local binding = {
        id = picked.id,
        baseBuildId = picked.baseBuildId or picked.id,
        guideId = picked.guideId or (picked.isCustom and "custom" or nil),
        sourceTag = picked.sourceTag or picked.sourceName or (picked.isCustom and "CUSTOM" or "WOWENGINE"),
        pdfFile = picked.pdfFile or "",
        slot = picked.slot,
        allocation = picked.allocation or "51/51",
        isCustom = picked.isCustom and true or false,
    }
    WOWEngineDB.trackedGuides[key] = binding
    if grp == 1 then
        WOWEngineDB.trackedGuides[cKey] = binding
    end
end

-- Directly select and persist a specific filtered spec (Meta, Ms. Herman, IllusoryBias, or Custom) for a spec group
function TA:SelectSpecificBuild(picked, forGroup, silent)
    NS:EnsureDB()
    if type(picked) ~= "table" then return end
    local grp = tonumber(forGroup) or TA:GetActiveSpecGroup()
    local cKey = C.CanonicalCharKey(C.GetPlayerName() or "Player") or "player"
    SaveTrackedGuideSelection(cKey, grp, picked)
    if not silent then
        local srcTag = tostring(picked.sourceTag or picked.sourceName or "WOWENGINE")
        NS:Print(string.format("Bound Group %d Spec • |cff00aeff%s|r: |cffffd100%s|r", grp, srcTag, tostring(picked.label or "Spec")))
    end
    TA:UpdateTalentHighlight()
    if TA.fullTreeFrame and TA.fullTreeFrame:IsShown() then
        pcall(function() TA:RefreshFullTreePreview() end)
    end
    if NS.GuideReferenceUI and NS.GuideReferenceUI.frame and NS.GuideReferenceUI.frame:IsShown() then
        pcall(function() NS.GuideReferenceUI:Refresh() end)
    end
    if NS.StatCapsUI and NS.StatCapsUI.Refresh then NS.StatCapsUI:Refresh() end
    if NS.Onboarding and NS.Onboarding.RefreshIfShown then
        pcall(function() NS.Onboarding:RefreshIfShown() end)
    end
end

function TA:GetTrackedGuideBinding(forGroup)
    NS:EnsureDB()
    local cKey = C.CanonicalCharKey(C.GetPlayerName() or "Player") or "player"
    local grp = tonumber(forGroup) or TA:GetActiveSpecGroup()
    local tg = WOWEngineDB and WOWEngineDB.trackedGuides
    if type(tg) == "table" then
        local rec = tg[cKey .. ":" .. tostring(grp)] or (grp == 1 and tg[cKey] or nil)
        if type(rec) == "table" then
            return rec
        end
    end
    return nil
end

function TA:GetActiveRotationMeta(buildOverride, forGroup)
    local grp = tonumber(forGroup) or TA:GetActiveSpecGroup()
    local builds = TA:GetFilteredBuildsForGroup(grp)
    local cycleList = {}
    for _, b in ipairs(builds) do table.insert(cycleList, b) end
    table.insert(cycleList, TA:BuildCustomSpecObject(grp))

    local cur = buildOverride or TA:GetSelectedBuild(grp)
    local idx = nil
    for i, b in ipairs(cycleList) do
        if type(cur) == "table" and b.id == cur.id then
            idx = i
            break
        end
    end
    if not idx and type(cur) == "table" and not cur.isCustom then
        table.insert(cycleList, 1, cur)
        idx = 1
    end
    idx = idx or 1
    local srcTag = (type(cur) == "table" and (cur.sourceTag or cur.sourceName)) or "WOWENGINE"
    return {
        index = idx,
        total = #cycleList,
        sourceTag = tostring(srcTag),
        label = (type(cur) == "table" and cur.label) or "Select Pre-Load",
        pdfFile = (type(cur) == "table" and cur.pdfFile) or "",
        slot = (type(cur) == "table" and cur.slot) or nil,
        isCustom = (type(cur) == "table" and cur.isCustom) or false,
    }
end

function TA:GetActiveSpecGroup()
    if NS.PlanBuilder and NS.PlanBuilder.GetActiveSpecGroupSafe then
        return NS.PlanBuilder:GetActiveSpecGroupSafe()
    end
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        local ok, g = pcall(C_SpecializationInfo.GetActiveSpecGroup)
        if ok and type(g) == "number" and g >= 1 then return g end
    end
    if GetActiveSpecGroup then
        local ok, g = pcall(GetActiveSpecGroup)
        if ok and type(g) == "number" and g >= 1 then return g end
    end
    if GetActiveTalentGroup then
        local ok, g = pcall(GetActiveTalentGroup)
        if ok and type(g) == "number" and g >= 1 then return g end
    end
    return 1
end

function TA:BuildCustomSpecObject(groupNum)
    local grp = tonumber(groupNum) or TA:GetActiveSpecGroup()
    local cName, cSrc, cUrl = "Custom Spec", "Custom", nil
    local ps = "All"
    if NS.PlanBuilder and NS.PlanBuilder.GetCustomSpecConfig then
        cName, cSrc, cUrl = NS.PlanBuilder:GetCustomSpecConfig(grp)
    end
    if NS.PlanBuilder and NS.PlanBuilder.GetGroupFilterConfig then
        local okF, grpPs = pcall(NS.PlanBuilder.GetGroupFilterConfig, NS.PlanBuilder, grp)
        if okF and type(grpPs) == "string" and grpPs ~= "" then ps = grpPs end
    end
    local srcLabel = (cSrc and cSrc ~= "") and cSrc or "Custom"
    local roleTag = (ps == "PvP" and "PvP")
        or (ps == "Tank" and "Tank / Dungeon")
        or (ps == "Raid" and "PvE Raid")
        or (ps == "Leveling" and "Leveling")
        or "Custom"
    local defaultCaps = (ps == "PvP")
        and { defense = 0, meleeHit = 5.0, spellHit = 3.0, critTarget = 25.0 }
        or ((ps == "Tank")
            and { defense = 440, meleeHit = 6.0, spellHit = 0, critTarget = 0 }
            or ((ps == "Raid")
                and { defense = 0, meleeHit = 9.0, spellHit = 16.0, critTarget = 0 }
                or { defense = 0, meleeHit = 5.0, spellHit = 4.0, critTarget = 0 }))
    return {
        id = "custom",
        guideId = "custom",
        isCustom = true,
        label = (cName and cName ~= "") and cName or ("Custom " .. roleTag .. " Spec"),
        role = roleTag,
        playstyle = ps,
        weapon = "Custom Weapon & Gear Setup (" .. roleTag .. " — Player Defined)",
        priority = "Custom " .. roleTag .. " Stat Priority (Configure in /he plan)",
        caps = defaultCaps,
        order = {},
        hasOrder = false,
        sourceTag = string.upper(srcLabel),
        sourceName = srcLabel,
        sourceUrl = (cUrl and cUrl ~= "") and cUrl or nil,
        pdfFile = "(Custom " .. roleTag .. " Spec — No Repository PDF)",
        allocation = "Custom (51/51)",
    }
end

function TA:PickBuildForPlanFocus(builds, specFocus, groupNum, metaSource)
    if not builds or #builds == 0 then return TA:BuildCustomSpecObject(groupNum) end
    local focus = string.lower(tostring(specFocus or "pve"))
    if focus == "custom" then
        return TA:BuildCustomSpecObject(groupNum)
    end

    local gi = NS.GuideIndex or (_G.WOWEngine and _G.WOWEngine.GuideIndex)
    local wantSrc = nil
    if focus == "meta" and metaSource and type(gi) == "table" and type(gi.ResolveSourceKey) == "function" then
        local okS, resolved = pcall(gi.ResolveSourceKey, gi, metaSource)
        if okS and type(resolved) == "string" and resolved ~= "" then wantSrc = resolved end
    elseif focus == "pvp" then
        wantSrc = "ILLUSORYBIAS PVP"
    elseif focus == "raid" or focus == "pve" then
        wantSrc = "ILLUSORYBIAS PVE RAID"
    end

    if wantSrc then
        for _, b in ipairs(builds) do
            if type(b) == "table" and (b.sourceTag == wantSrc or b.sourceName == wantSrc) then
                if focus ~= "pvp" or string.lower(b.role or "") == "pvp" or string.find(string.lower(b.id or ""), "pvp", 1, true) then
                    return b
                end
            end
        end
    end

    if focus == "pvp" then
        for _, b in ipairs(builds) do
            if string.lower(b.role or "") == "pvp" or string.find(string.lower(b.id or ""), "pvp", 1, true) then
                return b
            end
        end
    elseif focus == "raid" then
        for _, b in ipairs(builds) do
            local lbl = string.lower(b.label or "")
            if string.find(lbl, "raid", 1, true) or string.find(lbl, "pve", 1, true) then
                return b
            end
        end
    elseif focus == "pve" or focus == "meta" then
        for _, b in ipairs(builds) do
            if string.lower(b.role or "") ~= "pvp" then
                return b
            end
        end
    end
    return builds[1]
end

function TA:ApplyPlanFocus(specFocus, metaSource, groupNum, preserveIfMatching)
    NS:EnsureDB()
    local grp = tonumber(groupNum) or TA:GetActiveSpecGroup()
    local builds = TA:GetFilteredBuildsForGroup(grp)
    local picked = nil
    local focusLower = string.lower(tostring(specFocus or ""))
    if focusLower == "custom" then
        picked = TA:BuildCustomSpecObject(grp)
    elseif preserveIfMatching then
        local cur = TA:GetSelectedBuild(grp)
        if type(cur) == "table" and not cur.isCustom then
            for _, b in ipairs(builds) do
                if type(b) == "table" and b.id == cur.id then
                    picked = b
                    break
                end
            end
        end
    end
    if not picked then
        picked = TA:PickBuildForPlanFocus(builds, specFocus, grp, metaSource)
    end
    if not picked then return end
    local cKey = C.CanonicalCharKey(C.GetPlayerName() or "Player") or "player"
    SaveTrackedGuideSelection(cKey, grp, picked)
    TA:UpdateTalentHighlight()
    if TA.fullTreeFrame and TA.fullTreeFrame:IsShown() then
        pcall(function() TA:RefreshFullTreePreview() end)
    end
    if NS.GuideReferenceUI and NS.GuideReferenceUI.frame and NS.GuideReferenceUI.frame:IsShown() then
        pcall(function() NS.GuideReferenceUI:Refresh() end)
    end
    if NS.StatCapsUI and NS.StatCapsUI.Refresh then NS.StatCapsUI:Refresh() end
end

function TA:GetSelectedBuild(forGroup)
    NS:EnsureDB()
    local builds = TA:GetPlayerClassBuilds()
    local cKey = C.CanonicalCharKey(C.GetPlayerName() or "Player") or "player"
    local grp = tonumber(forGroup) or TA:GetActiveSpecGroup()
    local savedId = WOWEngineDB.selectedSpecs and (WOWEngineDB.selectedSpecs[cKey .. ":" .. tostring(grp)] or (grp == 1 and WOWEngineDB.selectedSpecs[cKey] or nil))
    local tracked = TA:GetTrackedGuideBinding(grp)

    if savedId == "custom" or (tracked and tracked.isCustom) then
        return TA:BuildCustomSpecObject(grp)
    end

    -- 1. Exact match by persisted guideId / id / pdfFile
    local wantId = (tracked and tracked.id) or savedId
    local wantPdf = tracked and tracked.pdfFile or nil
    local wantSrc = tracked and tracked.sourceTag or nil
    if wantId or (wantPdf and wantPdf ~= "") then
        for _, b in ipairs(builds) do
            if type(b) == "table" then
                if wantId and (b.id == wantId or b.guideId == wantId) then
                    return b
                end
                if wantPdf and wantPdf ~= "" and b.pdfFile == wantPdf then
                    return b
                end
            end
        end
    end

    -- 2. Backward-compatible fallback for legacy baseBuildId (e.g. "aff_lvl", "ret_lvl")
    local legacyBase = (tracked and tracked.baseBuildId) or savedId
    if legacyBase then
        if wantSrc then
            for _, b in ipairs(builds) do
                if type(b) == "table" and b.baseBuildId == legacyBase and (b.sourceTag == wantSrc or b.sourceName == wantSrc) then
                    return b
                end
            end
        end
        for _, b in ipairs(builds) do
            if type(b) == "table" and (b.baseBuildId == legacyBase or b.id == legacyBase) then
                return b
            end
        end
    end

    if NS.PlanBuilder and NS.PlanBuilder.GetPlanForGroup then
        local planFocus, metaSrc = NS.PlanBuilder:GetPlanForGroup(grp)
        if planFocus then
            return TA:PickBuildForPlanFocus(builds, planFocus, grp, metaSrc) or builds[1]
        end
    end
    local planTbl = (type(WOWEngineDB) == "table" and type(WOWEngineDB.userPlan) == "table") and WOWEngineDB.userPlan or nil
    local planFocus = planTbl and planTbl.specFocus or nil
    local metaSrc = planTbl and planTbl.metaSource or nil
    if planFocus then
        return TA:PickBuildForPlanFocus(builds, planFocus, grp, metaSrc) or builds[1]
    end
    return builds[1] or TA:BuildCustomSpecObject(grp)
end

function TA:CycleBuild(delta, forGroup)
    NS:EnsureDB()
    local grp = tonumber(forGroup) or TA:GetActiveSpecGroup()
    local builds = TA:GetFilteredBuildsForGroup(grp)
    if #builds == 0 then
        builds = TA:GetPlayerClassBuilds()
    end
    if #builds == 0 then return end
    local cur = TA:GetSelectedBuild(grp)
    local step = delta or 1

    -- Rotate through playstyle/source-filtered class GuideIndex specs + Custom Spec
    local cycleList = {}
    for _, b in ipairs(builds) do table.insert(cycleList, b) end
    table.insert(cycleList, TA:BuildCustomSpecObject(grp))

    local nextIdx = 1
    for i, b in ipairs(cycleList) do
        if b.id == (cur and cur.id) then
            nextIdx = ((i - 1 + step) % #cycleList) + 1
            break
        end
    end
    local picked = cycleList[nextIdx]
    local cKey = C.CanonicalCharKey(C.GetPlayerName() or "Player") or "player"
    SaveTrackedGuideSelection(cKey, grp, picked)
    local srcTag = tostring(picked.sourceTag or picked.sourceName or "WOWENGINE")
    local pdfShort = string.match(tostring(picked.pdfFile or ""), "([^/\\]+)$") or tostring(picked.pdfFile or "")
    local pdfNote = (pdfShort ~= "") and (" |cffaaaaaa[" .. pdfShort .. "]|r") or ""
    NS:Print(string.format("Spec %d/%d (Group %d) • |cff00aeff%s|r: |cffffd100%s|r (%s)%s",
        nextIdx, #cycleList, grp, srcTag, tostring(picked.label or "Spec"), tostring(picked.role or "DPS"), pdfNote))
    TA:UpdateTalentHighlight()
    if TA.fullTreeFrame and TA.fullTreeFrame:IsShown() then
        pcall(function() TA:RefreshFullTreePreview() end)
    end
    if NS.GuideReferenceUI and NS.GuideReferenceUI.frame and NS.GuideReferenceUI.frame:IsShown() then
        pcall(function() NS.GuideReferenceUI:Refresh() end)
    end
    if NS.StatCapsUI and NS.StatCapsUI.Refresh then NS.StatCapsUI:Refresh() end
    if NS.PlanBuilder and NS.PlanBuilder.frame and NS.PlanBuilder.frame:IsShown() then
        pcall(function() NS.PlanBuilder:Refresh() end)
    end
    if NS.PlanBuilder and NS.PlanBuilder.secondaryFrame and NS.PlanBuilder.secondaryFrame:IsShown() then
        pcall(function() NS.PlanBuilder:RefreshSecondaryWizard() end)
    end
end

function TA:PrevBuild()
    return TA:CycleBuild(-1)
end

function TA:NextBuild()
    return TA:CycleBuild(1)
end

-- Dynamically resolve the active Blizzard talent window across Classic & Modern clients
function TA:GetTalentParentFrame()
    return _G.PlayerSpellsFrame or _G.PlayerTalentFrame or _G.TalentFrame or _G.ClassTalentFrame
end

local function GetSpellNameSafe(spellID)
    if not spellID then return nil end
    local name = nil
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, spellID)
        if ok and n then name = n end
    end
    if not name and GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, spellID)
        if ok and n then name = n end
    end
    if name and C and C.IsSecret and C.IsSecret(name) then
        return nil
    end
    return name
end

local function AddUniqueName(list, seen, rawName)
    if not rawName or type(rawName) ~= "string" or rawName == "" then return end
    if C and C.IsSecret and C.IsSecret(rawName) then return end
    if not seen[rawName] then
        seen[rawName] = true
        table.insert(list, rawName)
    end
end

local function GetNodeNames(configID, nodeInfo)
    local names, seen = {}, {}
    if type(nodeInfo) ~= "table" then return names end

    local function addEntry(entryID)
        if not entryID or not configID or not C_Traits or not C_Traits.GetEntryInfo then return end
        local okE, entryInfo = pcall(C_Traits.GetEntryInfo, configID, entryID)
        if okE and type(entryInfo) == "table" and entryInfo.definitionID and C_Traits.GetDefinitionInfo then
            local okD, defInfo = pcall(C_Traits.GetDefinitionInfo, entryInfo.definitionID)
            if okD and type(defInfo) == "table" then
                AddUniqueName(names, seen, defInfo.overrideName)
                if defInfo.spellID then
                    AddUniqueName(names, seen, GetSpellNameSafe(defInfo.spellID))
                end
            end
        end
    end

    if type(nodeInfo.activeEntry) == "table" and nodeInfo.activeEntry.entryID then
        addEntry(nodeInfo.activeEntry.entryID)
    end
    if type(nodeInfo.entryIDs) == "table" then
        for _, eid in ipairs(nodeInfo.entryIDs) do
            addEntry(eid)
        end
    end
    return names
end

local function GetActiveTraitConfigID(talentsFrame)
    if talentsFrame and talentsFrame.GetConfigID then
        local okC, cid = pcall(talentsFrame.GetConfigID, talentsFrame)
        if okC and cid then return cid end
    end
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local okC, cid = pcall(C_ClassTalents.GetActiveConfigID)
        if okC and cid then return cid end
    end
    return nil
end

local function CollectModernTalentButtons(talentsFrame)
    local buttons, seen = {}, {}
    if not talentsFrame then return buttons end

    if talentsFrame.EnumerateAllTalentButtons then
        pcall(function()
            for btn in talentsFrame:EnumerateAllTalentButtons() do
                if btn and not seen[btn] then
                    seen[btn] = true
                    table.insert(buttons, btn)
                end
            end
        end)
    end
    if #buttons == 0 and type(talentsFrame.nodeIDToButton) == "table" then
        for _, btn in pairs(talentsFrame.nodeIDToButton) do
            if btn and not seen[btn] then
                seen[btn] = true
                table.insert(buttons, btn)
            end
        end
    end
    if #buttons == 0 and talentsFrame.talentButtonCollection and talentsFrame.talentButtonCollection.EnumerateActive then
        pcall(function()
            for btn in talentsFrame.talentButtonCollection:EnumerateActive() do
                if btn and not seen[btn] then
                    seen[btn] = true
                    table.insert(buttons, btn)
                end
            end
        end)
    end
    if #buttons == 0 then
        local container = talentsFrame.ButtonsParent or talentsFrame
        local isForbContainer = false
        if type(container) == "table" and type(container.IsForbidden) == "function" then
            local okF, forb = pcall(container.IsForbidden, container)
            if okF and forb then isForbContainer = true end
        end
        if container and not isForbContainer and container.GetChildren then
            local okCh, children = pcall(function() return { container:GetChildren() } end)
            if okCh and type(children) == "table" then
                for _, child in ipairs(children) do
                    local childForb = false
                    if type(child) == "table" and type(child.IsForbidden) == "function" then
                        local okCF, cf = pcall(child.IsForbidden, child)
                        if okCF and cf then childForb = true end
                    end
                    if child and not childForb and not seen[child] and (child.GetNodeInfo or child.GetNodeID or child.GetSpellID or child.nodeInfo) then
                        seen[child] = true
                        table.insert(buttons, child)
                    end
                end
            end
        end
    end
    return buttons
end

local function GetButtonTalentMeta(btn, talentsFrame)
    local names, seen = {}, {}
    if not btn then return names, nil, nil end

    if btn.GetSpellID then
        local okS, sid = pcall(btn.GetSpellID, btn)
        if okS and sid then
            AddUniqueName(names, seen, GetSpellNameSafe(sid))
        end
    end
    if btn.GetTalentName then
        local okN, n = pcall(btn.GetTalentName, btn)
        if okN then AddUniqueName(names, seen, n) end
    end

    local nodeInfo = nil
    if btn.GetNodeInfo then
        local okNI, ni = pcall(btn.GetNodeInfo, btn)
        if okNI and type(ni) == "table" then nodeInfo = ni end
    end
    if not nodeInfo and type(btn.nodeInfo) == "table" then
        nodeInfo = btn.nodeInfo
    end

    local nodeID = nil
    if btn.GetNodeID then
        local okID, id = pcall(btn.GetNodeID, btn)
        if okID and id then nodeID = id end
    end
    if not nodeID and nodeInfo and nodeInfo.ID then
        nodeID = nodeInfo.ID
    end
    if not nodeID and btn.nodeID then
        nodeID = btn.nodeID
    end

    local configID = GetActiveTraitConfigID(talentsFrame)
    if not nodeInfo and configID and nodeID and C_Traits and C_Traits.GetNodeInfo then
        local okNI, ni = pcall(C_Traits.GetNodeInfo, configID, nodeID)
        if okNI and type(ni) == "table" then nodeInfo = ni end
    end

    if nodeInfo then
        for _, n in ipairs(GetNodeNames(configID, nodeInfo)) do
            AddUniqueName(names, seen, n)
        end
    end

    if type(btn.entryInfo) == "table" and btn.entryInfo.definitionID and C_Traits and C_Traits.GetDefinitionInfo then
        local okD, defInfo = pcall(C_Traits.GetDefinitionInfo, btn.entryInfo.definitionID)
        if okD and type(defInfo) == "table" then
            AddUniqueName(names, seen, defInfo.overrideName)
            if defInfo.spellID then
                AddUniqueName(names, seen, GetSpellNameSafe(defInfo.spellID))
            end
        end
    end

    return names, nodeID, nodeInfo
end

-- Snapshot a Classic talent tab with exact tier, column, rank, maxRank, pointsSpent, and prerequisite arrows
local function SnapshotClassicTab(tabIdx)
    if not GetNumTalents or not GetTalentInfo then return nil end
    local okN, numTalents = pcall(GetNumTalents, tabIdx)
    if not okN or type(numTalents) ~= "number" or numTalents <= 0 then
        return nil
    end

    local talents = {}
    local byGrid = {}
    local pointsSpent = 0

    for tIdx = 1, numTalents do
        local okT, tName, iconTex, tier, col, curRank, maxRank, _, available = pcall(GetTalentInfo, tabIdx, tIdx)
        if okT and tName and not (C and C.IsSecret and C.IsSecret(tName)) then
            local r = tonumber(curRank) or 0
            local m = tonumber(maxRank) or 1
            local tr = tonumber(tier) or 1
            local cl = tonumber(col) or 1
            pointsSpent = pointsSpent + r

            local prereqs = {}
            if GetTalentPrereqs then
                local okP, p1, p2, p3, p4, p5, p6, p7, p8, p9 = pcall(GetTalentPrereqs, tabIdx, tIdx)
                if okP then
                    local raw = { p1, p2, p3, p4, p5, p6, p7, p8, p9 }
                    for i = 1, #raw, 3 do
                        local reqTier, reqCol = tonumber(raw[i]), tonumber(raw[i + 1])
                        if reqTier and reqCol then
                            table.insert(prereqs, { tier = reqTier, col = reqCol })
                        end
                    end
                end
            end

            local entry = {
                tab = tabIdx,
                index = tIdx,
                name = tName,
                icon = iconTex,
                lower = string.lower(tName),
                tier = tr,
                col = cl,
                curRank = r,
                maxRank = m,
                available = available,
                prereqs = prereqs,
            }
            table.insert(talents, entry)
            byGrid[tr .. ":" .. cl] = entry
        end
    end

    local bgFile = nil
    if GetTalentTabInfo then
        local okTab, r1, r2, r3, r4, r5, r6 = pcall(GetTalentTabInfo, tabIdx)
        if okTab then
            -- Classic: (name, icon, pointsSpent, fileName); Cata/MoP: (id, name, desc, icon, pointsSpent, bg, ...)
            if type(r4) == "string" and r4 ~= "" and not string.find(r4, "\\") and not string.find(r4, "/") then
                bgFile = r4
            elseif type(r6) == "string" and r6 ~= "" then
                bgFile = r6
            end
        end
    end

    return {
        tab = tabIdx,
        talents = talents,
        byGrid = byGrid,
        pointsSpent = pointsSpent,
        bgFile = bgFile,
    }
end

local function MatchClassicTalentByName(tabSnap, wantName)
    if not tabSnap or not wantName then return nil end
    local wantLow = string.lower(wantName)
    local partial = nil
    for _, t in ipairs(tabSnap.talents) do
        if t.lower == wantLow then
            return t
        elseif not partial and string.find(t.lower, wantLow, 1, true) then
            partial = t
        end
    end
    return partial
end

local function AreClassicPrereqsMet(tabSnap, talent)
    if not tabSnap or not talent then return false, nil end
    for _, pr in ipairs(talent.prereqs or {}) do
        local req = tabSnap.byGrid[pr.tier .. ":" .. pr.col]
        if req and req.curRank < req.maxRank then
            return false, req
        end
    end
    return true, nil
end

local function IsClassicTalentUnlocked(tabSnap, talent)
    if not tabSnap or not talent then return false, "missing", nil end
    if talent.curRank >= talent.maxRank then return false, "maxed", nil end
    local reqPoints = (math.max(1, talent.tier) - 1) * 5
    if tabSnap.pointsSpent < reqPoints then
        return false, "tier", reqPoints
    end
    local prereqOk, missingPrereq = AreClassicPrereqsMet(tabSnap, talent)
    if not prereqOk then
        return false, "prereq", missingPrereq
    end
    return true, nil, nil
end

local function IsModernNodeUnlocked(configID, nodeInfo)
    if type(nodeInfo) ~= "table" then return false end
    if nodeInfo.isVisible == false then return false end
    local cur = nodeInfo.activeRank or nodeInfo.currentRank or nodeInfo.ranksPurchased or 0
    local maxR = nodeInfo.maxRanks or 1
    if cur >= maxR then return false end
    if nodeInfo.canPurchaseRank == true then return true end
    if nodeInfo.meetsEdgeRequirements == false then return false end
    if configID and type(nodeInfo.conditionIDs) == "table" and C_Traits and C_Traits.GetConditionInfo then
        for _, cid in ipairs(nodeInfo.conditionIDs) do
            local okC, cInfo = pcall(C_Traits.GetConditionInfo, configID, cid)
            if okC and type(cInfo) == "table" and cInfo.isMet == false then
                return false
            end
        end
    end
    return true
end

local function ClusterSortedCoords(vals, tol)
    local centers = {}
    if #vals == 0 then return centers end
    table.sort(vals)
    local sum, cnt = vals[1], 1
    for i = 2, #vals do
        if (vals[i] - (sum / cnt)) <= tol then
            sum = sum + vals[i]
            cnt = cnt + 1
        else
            table.insert(centers, sum / cnt)
            sum, cnt = vals[i], 1
        end
    end
    table.insert(centers, sum / cnt)
    return centers
end

local function AssignModernNodeTiers(nodes)
    if not nodes or #nodes == 0 then return end

    -- Group nodes by treeID first
    local byTreeID = {}
    local treeOrder = {}
    for _, node in ipairs(nodes) do
        local tid = tonumber(node.treeID) or 0
        if not byTreeID[tid] then
            byTreeID[tid] = {}
            table.insert(treeOrder, tid)
        end
        table.insert(byTreeID[tid], node)
    end
    table.sort(treeOrder)

    -- Split each treeID into visual trees (by subTreeID if present, else by posX horizontal bands)
    local visualTrees = {}
    for _, tid in ipairs(treeOrder) do
        local list = byTreeID[tid]
        local subMap, subOrder = {}, {}
        for _, n in ipairs(list) do
            local st = (n.nodeInfo and tonumber(n.nodeInfo.subTreeID)) or 0
            if st > 0 then
                if not subMap[st] then
                    subMap[st] = { nodes = {}, minX = 999999 }
                    table.insert(subOrder, st)
                end
                table.insert(subMap[st].nodes, n)
                if n.posX and n.posX < subMap[st].minX then subMap[st].minX = n.posX end
            end
        end

        if #subOrder >= 2 then
            table.sort(subOrder, function(a, b) return subMap[a].minX < subMap[b].minX end)
            for _, st in ipairs(subOrder) do
                table.insert(visualTrees, subMap[st].nodes)
            end
            local unassigned = {}
            for _, n in ipairs(list) do
                local st = (n.nodeInfo and tonumber(n.nodeInfo.subTreeID)) or 0
                if st <= 0 then table.insert(unassigned, n) end
            end
            if #unassigned > 0 then table.insert(visualTrees, unassigned) end
        else
            -- Cluster by posX gaps to separate side-by-side Classic trees (e.g. BM / MM / Survival)
            local validX = {}
            for _, n in ipairs(list) do
                if n.posX and n.posX < 99990 then table.insert(validX, n.posX) end
            end
            if #validX > 0 then
                table.sort(validX)
                local xSpan = validX[#validX] - validX[1]
                local xTol = (xSpan <= 50) and 0.4 or math.max(10, xSpan * 0.015)
                local xCenters = ClusterSortedCoords(validX, xTol)

                local gaps = {}
                for i = 1, #xCenters - 1 do
                    local g = xCenters[i + 1] - xCenters[i]
                    if g > 0 then table.insert(gaps, g) end
                end
                local colStep = 0
                if #gaps > 0 then
                    table.sort(gaps)
                    colStep = gaps[math.max(1, math.floor(#gaps * 0.25))]
                end

                local bandSplits = {}
                if colStep > 0 then
                    for i = 1, #xCenters - 1 do
                        if (xCenters[i + 1] - xCenters[i]) > (colStep * 1.65) then
                            table.insert(bandSplits, (xCenters[i] + xCenters[i + 1]) * 0.5)
                        end
                    end
                end

                local bands = {}
                local numBands = #bandSplits + 1
                for b = 1, numBands do bands[b] = {} end
                for _, n in ipairs(list) do
                    local bIdx = 1
                    if n.posX and n.posX < 99990 then
                        for _, splitX in ipairs(bandSplits) do
                            if n.posX > splitX then bIdx = bIdx + 1 end
                        end
                    end
                    table.insert(bands[bIdx], n)
                end
                for b = 1, numBands do
                    if #bands[b] > 0 then table.insert(visualTrees, bands[b]) end
                end
            else
                table.insert(visualTrees, list)
            end
        end
    end

    -- Assign simTreeIdx, simTreeKey, simTier (Row 1..N from posY), and simCol (Col 1..N from posX)
    for tIdx, tNodes in ipairs(visualTrees) do
        local validY, validX = {}, {}
        for _, n in ipairs(tNodes) do
            if n.posY and n.posY < 99990 then table.insert(validY, n.posY) end
            if n.posX and n.posX < 99990 then table.insert(validX, n.posX) end
        end

        local yCenters, rowStep = {}, 0
        if #validY > 0 then
            table.sort(validY)
            local ySpan = validY[#validY] - validY[1]
            local yTol = (ySpan <= 50) and 0.4 or math.max(10, ySpan * 0.03)
            yCenters = ClusterSortedCoords(validY, yTol)
            local yGaps = {}
            for i = 1, #yCenters - 1 do
                local g = yCenters[i + 1] - yCenters[i]
                if g > 0 then table.insert(yGaps, g) end
            end
            if #yGaps > 0 then
                table.sort(yGaps)
                rowStep = yGaps[math.max(1, math.floor(#yGaps * 0.25))]
            end
        end

        local xCenters, colStep = {}, 0
        if #validX > 0 then
            table.sort(validX)
            local xSpan = validX[#validX] - validX[1]
            local xTol = (xSpan <= 50) and 0.4 or math.max(10, xSpan * 0.03)
            xCenters = ClusterSortedCoords(validX, xTol)
            local xGaps = {}
            for i = 1, #xCenters - 1 do
                local g = xCenters[i + 1] - xCenters[i]
                if g > 0 then table.insert(xGaps, g) end
            end
            if #xGaps > 0 then
                table.sort(xGaps)
                colStep = xGaps[math.max(1, math.floor(#xGaps * 0.25))]
            end
        end

        for _, n in ipairs(tNodes) do
            n.simTreeIdx = tIdx
            n.simTreeKey = "tree:" .. tostring(tIdx)
            if n.posY and n.posY < 99990 and #yCenters > 0 then
                if rowStep > 0 then
                    n.simTier = math.max(1, math.floor(((n.posY - yCenters[1]) / rowStep) + 0.5) + 1)
                else
                    n.simTier = 1
                end
            else
                n.simTier = 1
            end
            if n.posX and n.posX < 99990 and #xCenters > 0 then
                if colStep > 0 then
                    n.simCol = math.max(1, math.floor(((n.posX - xCenters[1]) / colStep) + 0.5) + 1)
                else
                    n.simCol = 1
                end
            else
                n.simCol = 1
            end
        end
    end
end

local function CollectModernTreeSnapshot()
    local parent = TA:GetTalentParentFrame()
    local talentsFrame = parent and parent.TalentsFrame
    local configID = GetActiveTraitConfigID(talentsFrame)

    local nodes = {}
    local seenNodes = {}

    if configID and C_Traits and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo then
        local treeIDs = {}
        local seenTrees = {}
        if talentsFrame and talentsFrame.GetTalentTreeID then
            local okT, tid = pcall(talentsFrame.GetTalentTreeID, talentsFrame)
            if okT and tid and not seenTrees[tid] then
                seenTrees[tid] = true
                table.insert(treeIDs, tid)
            end
        end
        if C_Traits.GetConfigInfo then
            local okCI, cfg = pcall(C_Traits.GetConfigInfo, configID)
            if okCI and type(cfg) == "table" and type(cfg.treeIDs) == "table" then
                for _, tid in ipairs(cfg.treeIDs) do
                    if tid and not seenTrees[tid] then
                        seenTrees[tid] = true
                        table.insert(treeIDs, tid)
                    end
                end
            end
        end

        for _, tid in ipairs(treeIDs) do
            local okNodes, nodeIDs = pcall(C_Traits.GetTreeNodes, tid)
            if okNodes and type(nodeIDs) == "table" then
                for _, nodeID in ipairs(nodeIDs) do
                    if nodeID and not seenNodes[nodeID] then
                        local okNI, nodeInfo = pcall(C_Traits.GetNodeInfo, configID, nodeID)
                        if okNI and type(nodeInfo) == "table" and nodeInfo.isVisible ~= false then
                            local names = GetNodeNames(configID, nodeInfo)
                            if #names > 0 then
                                seenNodes[nodeID] = true
                                table.insert(nodes, {
                                    treeID = tid,
                                    nodeID = nodeID,
                                    names = names,
                                    curRank = nodeInfo.activeRank or nodeInfo.currentRank or nodeInfo.ranksPurchased or 0,
                                    maxRank = nodeInfo.maxRanks or 1,
                                    posY = tonumber(nodeInfo.posY) or 99999,
                                    posX = tonumber(nodeInfo.posX) or 99999,
                                    unlocked = IsModernNodeUnlocked(configID, nodeInfo),
                                    nodeInfo = nodeInfo,
                                })
                            end
                        end
                    end
                end
            end
        end
    end

    if #nodes == 0 and talentsFrame then
        for _, btn in ipairs(CollectModernTalentButtons(talentsFrame)) do
            local names, nodeID, nodeInfo = GetButtonTalentMeta(btn, talentsFrame)
            local key = nodeID or btn
            if #names > 0 and not seenNodes[key] then
                seenNodes[key] = true
                local unlocked = nodeInfo and IsModernNodeUnlocked(configID, nodeInfo) or true
                table.insert(nodes, {
                    treeID = 0,
                    nodeID = nodeID,
                    names = names,
                    curRank = (nodeInfo and (nodeInfo.activeRank or nodeInfo.currentRank or nodeInfo.ranksPurchased)) or 0,
                    maxRank = (nodeInfo and nodeInfo.maxRanks) or 1,
                    posY = (nodeInfo and tonumber(nodeInfo.posY)) or 99999,
                    posX = (nodeInfo and tonumber(nodeInfo.posX)) or 99999,
                    unlocked = unlocked,
                    nodeInfo = nodeInfo,
                })
            end
        end
    end

    AssignModernNodeTiers(nodes)
    return nodes
end

local function MatchModernNodeByName(nodes, wantName, preferredTreeIdx)
    if not nodes or not wantName then return nil, nil end
    local wantLow = string.lower(wantName)
    local exactAnyNode, exactAnyName = nil, nil
    local partialPrefNode, partialPrefName = nil, nil
    local partialAnyNode, partialAnyName = nil, nil
    for _, node in ipairs(nodes) do
        local isPref = (preferredTreeIdx ~= nil and node.simTreeIdx == preferredTreeIdx)
        for _, n in ipairs(node.names) do
            local low = string.lower(n)
            if low == wantLow then
                if isPref or not preferredTreeIdx then
                    return node, n
                elseif not exactAnyNode then
                    exactAnyNode, exactAnyName = node, n
                end
            elseif string.find(low, wantLow, 1, true) then
                if isPref and not partialPrefNode then
                    partialPrefNode, partialPrefName = node, n
                elseif not partialAnyNode then
                    partialAnyNode, partialAnyName = node, n
                end
            end
        end
    end
    if exactAnyNode then return exactAnyNode, exactAnyName end
    if partialPrefNode then return partialPrefNode, partialPrefName end
    return partialAnyNode, partialAnyName
end

local function FindModernRecommendedTalent(build)
    local nodes = CollectModernTreeSnapshot()
    if #nodes == 0 then return nil end

    local sawLockedNeed = false
    local firstLockedTreeKey = nil
    local firstLockedTab = 1
    for stepIdx, step in ipairs(build.order) do
        local tabIdx, wantName, wantRank = step[1], step[2], step[3]
        local node, matchedName = MatchModernNodeByName(nodes, wantName, tabIdx)
        if node then
            local target = math.min(wantRank or node.maxRank or 1, node.maxRank or 1)
            if (node.curRank or 0) < target then
                if node.unlocked then
                    return {
                        tab = tabIdx,
                        nodeID = node.nodeID,
                        name = matchedName or node.names[1],
                        curRank = node.curRank or 0,
                        targetRank = target,
                        stepNum = stepIdx,
                        source = "modern",
                    }
                else
                    if not sawLockedNeed then
                        sawLockedNeed = true
                        firstLockedTreeKey = node.simTreeKey
                        firstLockedTab = tabIdx or 1
                    end
                end
            end
        end
    end

    -- Fallback: if desired build node is locked by row/gate requirements, pick highest-priority unlocked lower-row node in the SAME tree first
    if sawLockedNeed then
        local function pickBest(sameTreeOnly)
            local best = nil
            for _, node in ipairs(nodes) do
                if node.unlocked and (node.curRank or 0) < (node.maxRank or 1) then
                    if not sameTreeOnly or (firstLockedTreeKey and node.simTreeKey == firstLockedTreeKey) then
                        if not best
                            or (node.simTier or 99) < (best.simTier or 99)
                            or ((node.simTier or 99) == (best.simTier or 99) and node.posY < best.posY)
                            or ((node.simTier or 99) == (best.simTier or 99) and node.posY == best.posY and node.posX < best.posX) then
                            best = node
                        end
                    end
                end
            end
            return best
        end

        local bestFallback = pickBest(true) or pickBest(false)
        if bestFallback then
            return {
                tab = firstLockedTab,
                nodeID = bestFallback.nodeID,
                name = bestFallback.names[1],
                curRank = bestFallback.curRank or 0,
                targetRank = bestFallback.maxRank or 1,
                stepNum = 0,
                source = "modern",
                isFallback = true,
            }
        end
    end
    return nil
end

-- Determine next recommended talent button based on LIVE tree existence, tier unlock, and prerequisites
function TA:FindNextRecommendedTalent()
    local build = TA:GetSelectedBuild()
    if not build or not build.order then
        return nil, build
    end

    -- Classic / WoW Forever 3-tab talent API path
    if GetNumTalents and GetTalentInfo then
        local tabSnaps = {}
        local sawAnyClassicTalents = false
        for tabIdx = 1, 3 do
            local snap = SnapshotClassicTab(tabIdx)
            if snap then
                tabSnaps[tabIdx] = snap
                sawAnyClassicTalents = true
            end
        end

        if sawAnyClassicTalents then
            local firstLockedTab = nil
            local firstLockedTier = nil

            for stepIdx, step in ipairs(build.order) do
                local tabIdx, wantName, wantRank = step[1], step[2], step[3]
                local snap = tabSnaps[tabIdx]
                if snap then
                    local t = MatchClassicTalentByName(snap, wantName)
                    if t then
                        local target = math.min(wantRank or t.maxRank or 1, t.maxRank or 1)
                        if t.curRank < target then
                            local unlocked, reason, detail = IsClassicTalentUnlocked(snap, t)
                            if unlocked then
                                return {
                                    tab = tabIdx,
                                    index = t.index,
                                    name = t.name,
                                    curRank = t.curRank,
                                    targetRank = target,
                                    tier = t.tier,
                                    stepNum = stepIdx,
                                    source = "classic",
                                }, build
                            elseif reason == "prereq" and detail then
                                -- If locked by a prerequisite arrow whose own tier is unlocked, recommend that prerequisite!
                                local prUnlocked = IsClassicTalentUnlocked(snap, detail)
                                if prUnlocked then
                                    return {
                                        tab = tabIdx,
                                        index = detail.index,
                                        name = detail.name,
                                        curRank = detail.curRank,
                                        targetRank = detail.maxRank,
                                        tier = detail.tier,
                                        stepNum = stepIdx,
                                        source = "classic",
                                        isFallback = true,
                                    }, build
                                end
                            end

                            if not firstLockedTab then
                                firstLockedTab = tabIdx
                                firstLockedTier = t.tier
                            end
                        end
                    end
                end
            end

            -- Fallback: desired build step is in a locked tier -> pick highest-priority UNLOCKED lower-tier talent
            -- in the SAME tab (Row 1 / Row 2) to legally advance pointsSpent toward (tier - 1) * 5!
            if firstLockedTab and tabSnaps[firstLockedTab] then
                local snap = tabSnaps[firstLockedTab]
                local bestFallback = nil
                for _, t in ipairs(snap.talents) do
                    if t.tier < (firstLockedTier or 99) then
                        local unlocked = IsClassicTalentUnlocked(snap, t)
                        if unlocked then
                            if not bestFallback
                                or t.tier < bestFallback.tier
                                or (t.tier == bestFallback.tier and t.maxRank > bestFallback.maxRank)
                                or (t.tier == bestFallback.tier and t.maxRank == bestFallback.maxRank and t.col < bestFallback.col) then
                                bestFallback = t
                            end
                        end
                    end
                end
                if bestFallback then
                    return {
                        tab = firstLockedTab,
                        index = bestFallback.index,
                        name = bestFallback.name,
                        curRank = bestFallback.curRank,
                        targetRank = bestFallback.maxRank,
                        tier = bestFallback.tier,
                        stepNum = 0,
                        source = "classic",
                        isFallback = true,
                    }, build
                end
            end

            return nil, build
        end
    end

    -- Modern PlayerSpellsFrame / C_Traits talent tree path
    local modernPick = FindModernRecommendedTalent(build)
    if modernPick then
        return modernPick, build
    end

    return nil, build
end

local function GetClassicTabName(tabIdx)
    if GetTalentTabInfo then
        local ok, r1, r2 = pcall(GetTalentTabInfo, tabIdx)
        if ok then
            if type(r1) == "string" and r1 ~= "" and not (C and C.IsSecret and C.IsSecret(r1)) then
                return r1
            elseif type(r2) == "string" and r2 ~= "" and not (C and C.IsSecret and C.IsSecret(r2)) then
                return r2
            end
        end
    end
    return "Tab " .. tostring(tabIdx)
end

-- Scrollable, copyable Blizzard blue-and-gold popup window (matches /he bug EditBox style)
function TA:ShowAuditReportPopup(reportText, classToken)
    if not TA.auditFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineTalentAuditFrame", UIParent, template)
        f:SetSize(580, 460)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

        if f.SetBackdrop then
            pcall(function()
                f:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 14,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 },
                })
                f:SetBackdropColor(0.04, 0.09, 0.19, 0.97)
                f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        end

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineTalentAuditFrame")
        end

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -12)
        f.title = title

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, { kind = "window", closeBtn = closeBtn, titleFS = title })
        end

        local hint = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
        hint:SetText("|cffffd100All text is pre-selected — press Ctrl+C to copy both the audit mismatches and full live talent tree dump:|r")

        local scroll = CreateFrame("ScrollFrame", "WOWEngineTalentAuditScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 14, -56)
        scroll:SetPoint("BOTTOMRIGHT", -34, 46)

        local editBox = CreateFrame("EditBox", "WOWEngineTalentAuditEditBox", scroll)
        editBox:SetMultiLine(true)
        editBox:SetFontObject("ChatFontNormal")
        editBox:SetWidth(520)
        editBox:SetHeight(340)
        editBox:SetAutoFocus(false)
        editBox:SetScript("OnEscapePressed", function() f:Hide() end)
        editBox:SetScript("OnTextChanged", function()
            pcall(function()
                if scroll and scroll.UpdateScrollChildRect then
                    scroll:UpdateScrollChildRect()
                end
            end)
        end)
        scroll:SetScrollChild(editBox)
        f.editBox = editBox

        local selectBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        selectBtn:SetSize(156, 24)
        selectBtn:SetPoint("BOTTOMLEFT", 14, 12)
        selectBtn:SetText("Select All (Ctrl+C)")
        selectBtn:SetScript("OnClick", function()
            pcall(function()
                f.editBox:SetFocus()
                f.editBox:HighlightText()
            end)
        end)

        local doneBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        doneBtn:SetSize(84, 24)
        doneBtn:SetPoint("BOTTOMRIGHT", -14, 12)
        doneBtn:SetText("Close")
        doneBtn:SetScript("OnClick", function() f:Hide() end)

        TA.auditFrame = f
    end

    TA.auditFrame.title:SetText("|cff00aeffWOWEngine|r |cffffd100Talent Tree Audit & Dump (" .. tostring(classToken or "?") .. ")|r")
    pcall(function() TA.auditFrame.editBox:SetText(tostring(reportText or "")) end)
    TA.auditFrame:Show()
    TA.auditFrame:Raise()
    pcall(function()
        TA.auditFrame.editBox:SetFocus()
        TA.auditFrame.editBox:HighlightText()
    end)
end

-- Live Tree Audit Command (/he talent audit): checks every saved build for current class against live client tree
-- Prints summary to chat AND opens a copyable popup with (1) Audit Mismatches and (2) Full Live Client Talent Tree Dump
function TA:AuditClassBuilds()
    local builds, classToken = TA:GetPlayerClassBuilds()
    NS:Print("=== WOWEngine Live Talent Tree Audit (" .. tostring(classToken or "?") .. ") ===")

    local ver, buildNum, _, iface = "?", "?", "?", "?"
    if GetBuildInfo then
        local okB, v, b, bd, i = pcall(GetBuildInfo)
        if okB then ver, buildNum, _, iface = v or "?", b or "?", bd or "?", i or "?" end
    end

    local reportLines = {
        "=== WOWEngine Live Talent Tree Audit (" .. tostring(classToken or "?") .. ") ===",
        string.format("Character: %s (Lv%d %s) | Client: %s (%s) | Interface: %s",
            tostring(C.GetPlayerName() or "Player"), tonumber(UnitLevel and UnitLevel("player")) or 0,
            tostring(classToken or "?"), tostring(ver), tostring(buildNum), tostring(iface)),
        "",
        "=== SECTION 1: BUILD AUDIT MISMATCHES ===",
    }

    -- 1. Classic / WoW Forever 3-tab audit
    local tabSnaps = {}
    local hasClassic = false
    if GetNumTalents and GetTalentInfo then
        for tabIdx = 1, 3 do
            local snap = SnapshotClassicTab(tabIdx)
            if snap then
                tabSnaps[tabIdx] = snap
                hasClassic = true
            end
        end
    end

    if hasClassic then
        for _, build in ipairs(builds) do
            local simTabPoints = { [1] = 0, [2] = 0, [3] = 0 }
            local simRanks = {}
            local missingIssues = {}
            local lockedIssues = {}

            for stepIdx, step in ipairs(build.order or {}) do
                local tabIdx, wantName, wantRank = step[1], step[2], step[3]
                local snap = tabSnaps[tabIdx]
                local t = snap and MatchClassicTalentByName(snap, wantName) or nil
                if not t then
                    table.insert(missingIssues, string.format("Step #%d (Tab %d): '%s' does NOT exist in live client", stepIdx, tabIdx or 0, tostring(wantName)))
                else
                    local reqPts = (math.max(1, t.tier) - 1) * 5
                    local curTabPts = simTabPoints[tabIdx] or 0
                    if curTabPts < reqPts then
                        table.insert(lockedIssues, string.format("Step #%d (Tab %d): '%s' is Row %d (needs %d pts, only %d spent so far)", stepIdx, tabIdx, t.name, t.tier, reqPts, curTabPts))
                    end
                    for _, pr in ipairs(t.prereqs or {}) do
                        local req = snap.byGrid[pr.tier .. ":" .. pr.col]
                        if req then
                            local rKey = tabIdx .. ":" .. req.index
                            if (simRanks[rKey] or 0) < req.maxRank then
                                table.insert(lockedIssues, string.format("Step #%d (Tab %d): '%s' missing maxed prereq '%s'", stepIdx, tabIdx, t.name, req.name))
                            end
                        end
                    end
                    local key = tabIdx .. ":" .. t.index
                    local prevSim = simRanks[key] or 0
                    local target = math.min(wantRank or t.maxRank or 1, t.maxRank or 1)
                    local added = math.max(0, target - prevSim)
                    simRanks[key] = prevSim + added
                    simTabPoints[tabIdx] = curTabPts + added
                end
            end

            if #missingIssues == 0 and #lockedIssues == 0 then
                local passLine = string.format("[PASS] %s — All %d steps exist & pass (tier-1)*5 and prereq checks.", build.label, #(build.order or {}))
                NS:Print("  |cff00ff00[PASS]|r |cffffd100" .. build.label .. "|r — All " .. tostring(#(build.order or {})) .. " steps exist & pass (tier-1)*5 and prereq checks.")
                table.insert(reportLines, passLine)
            else
                NS:Print(string.format("  |cffff5555[ISSUES]|r |cffffd100%s|r — %d missing, %d locked-tier/prereq issue(s):", build.label, #missingIssues, #lockedIssues))
                table.insert(reportLines, string.format("[ISSUES] %s — %d missing, %d locked-tier/prereq issue(s):", build.label, #missingIssues, #lockedIssues))
                for _, m in ipairs(missingIssues) do
                    NS:Print("    |cffff5555MISSING:|r " .. m)
                    table.insert(reportLines, "  MISSING: " .. m)
                end
                for _, l in ipairs(lockedIssues) do
                    NS:Print("    |cffff9900LOCKED:|r " .. l)
                    table.insert(reportLines, "  LOCKED: " .. l)
                end
            end
        end

        -- Section 2: Full dump of live client's Classic / WoW Forever talent tree
        table.insert(reportLines, "")
        table.insert(reportLines, "=== SECTION 2: LIVE CLIENT TALENT TREE DUMP ===")
        for tabIdx = 1, 3 do
            local snap = tabSnaps[tabIdx]
            if snap then
                local tabName = GetClassicTabName(tabIdx)
                table.insert(reportLines, string.format("-- Tab %d: %s (%d talents | %d pts spent) --",
                    tabIdx, tabName, #snap.talents, snap.pointsSpent or 0))
                local sorted = {}
                for _, t in ipairs(snap.talents) do table.insert(sorted, t) end
                table.sort(sorted, function(a, b)
                    if a.tier ~= b.tier then return a.tier < b.tier end
                    if a.col ~= b.col then return a.col < b.col end
                    return (a.index or 0) < (b.index or 0)
                end)
                for _, t in ipairs(sorted) do
                    local prereqNote = ""
                    if t.prereqs and #t.prereqs > 0 then
                        local pParts = {}
                        for _, pr in ipairs(t.prereqs) do
                            local req = snap.byGrid[pr.tier .. ":" .. pr.col]
                            table.insert(pParts, string.format("R%dC%d(%s)", pr.tier, pr.col, req and req.name or "?"))
                        end
                        prereqNote = " | Prereq: " .. table.concat(pParts, ", ")
                    end
                    table.insert(reportLines, string.format("Tab %d (%s) | Row %d | Col %d | %s | MaxRank %d (Cur %d)%s",
                        tabIdx, tabName, t.tier, t.col, t.name, t.maxRank, t.curRank, prereqNote))
                end
                table.insert(reportLines, "")
            end
        end

        TA:ShowAuditReportPopup(table.concat(reportLines, "\n"), classToken)
        return
    end

    -- 2. Modern C_Traits tree audit fallback
    local modernNodes = CollectModernTreeSnapshot()
    if #modernNodes == 0 then
        NS:Print("|cffff9900Talent tree data not loaded yet.|r Open your Talent window (press N) once, then re-run |cffffd100/he talent audit|r.")
        table.insert(reportLines, "(Talent tree data not loaded yet — press N to open your Talent window once, then re-run /he talent audit.)")
        TA:ShowAuditReportPopup(table.concat(reportLines, "\n"), classToken)
        return
    end

    -- Simulate spending points in build order per tree using posX/posY tiers (prevents false-positive LOCKED on low-level chars)
    for _, build in ipairs(builds) do
        local simTreePoints = {}
        local simRanks = {}
        local missingIssues = {}
        local lockedIssues = {}
        for stepIdx, step in ipairs(build.order or {}) do
            local tabIdx, wantName, wantRank = step[1], step[2], step[3]
            local node, matchedName = MatchModernNodeByName(modernNodes, wantName, tabIdx)
            if not node then
                table.insert(missingIssues, string.format("Step #%d (Tab %d): '%s' does NOT exist in live modern tree", stepIdx, tabIdx or 0, tostring(wantName)))
            else
                local treeKey = node.simTreeKey or ("tab:" .. tostring(tabIdx or 1))
                local tier = math.max(1, tonumber(node.simTier) or 1)
                local reqPts = (tier - 1) * 5
                local curTreePts = simTreePoints[treeKey] or 0
                if curTreePts < reqPts then
                    table.insert(lockedIssues, string.format("Step #%d (Tab %d / Tree %s): '%s' is Row %d (needs %d pts, only %d simulated pts spent so far)",
                        stepIdx, tabIdx or 0, tostring(node.simTreeIdx or tabIdx or 1), tostring(matchedName or wantName), tier, reqPts, curTreePts))
                end

                local nKey = tostring(node.nodeID or matchedName or wantName)
                local prevSim = simRanks[nKey] or 0
                local maxR = tonumber(node.maxRank) or 1
                local target = math.min(tonumber(wantRank) or maxR, maxR)
                local added = math.max(0, target - prevSim)
                simRanks[nKey] = prevSim + added
                simTreePoints[treeKey] = curTreePts + added
            end
        end
        if #missingIssues == 0 and #lockedIssues == 0 then
            NS:Print(string.format("  |cff00ff00[PASS]|r |cffffd100%s|r — All %d steps verified & pass simulated (tier-1)*5 check.", build.label, #(build.order or {})))
            table.insert(reportLines, string.format("[PASS] %s — All %d steps verified & pass simulated (tier-1)*5 check.", build.label, #(build.order or {})))
        else
            NS:Print(string.format("  |cffff5555[ISSUES]|r |cffffd100%s|r — %d missing, %d locked-tier issue(s):", build.label, #missingIssues, #lockedIssues))
            table.insert(reportLines, string.format("[ISSUES] %s — %d missing, %d locked-tier issue(s):", build.label, #missingIssues, #lockedIssues))
            for _, m in ipairs(missingIssues) do
                NS:Print("    |cffff5555MISSING:|r " .. m)
                table.insert(reportLines, "  MISSING: " .. m)
            end
            for _, l in ipairs(lockedIssues) do
                NS:Print("    |cffff9900LOCKED:|r " .. l)
                table.insert(reportLines, "  LOCKED: " .. l)
            end
        end
    end

    -- Section 2: Full dump of live modern C_Traits tree
    table.insert(reportLines, "")
    table.insert(reportLines, "=== SECTION 2: LIVE CLIENT TALENT TREE DUMP (MODERN C_TRAITS) ===")
    local sortedNodes = {}
    for _, node in ipairs(modernNodes) do table.insert(sortedNodes, node) end
    table.sort(sortedNodes, function(a, b)
        local ta, tb = tonumber(a.simTreeIdx) or 1, tonumber(b.simTreeIdx) or 1
        if ta ~= tb then return ta < tb end
        local ra, rb = tonumber(a.simTier) or 1, tonumber(b.simTier) or 1
        if ra ~= rb then return ra < rb end
        local ca, cb = tonumber(a.simCol) or 1, tonumber(b.simCol) or 1
        if ca ~= cb then return ca < cb end
        if a.posY ~= b.posY then return a.posY < b.posY end
        if a.posX ~= b.posX then return a.posX < b.posX end
        return (a.nodeID or 0) < (b.nodeID or 0)
    end)
    for _, node in ipairs(sortedNodes) do
        local allNames = table.concat(node.names or {}, " / ")
        table.insert(reportLines, string.format("Tree %d | Row %d | Col %d | Node %s | posY=%s | posX=%s | %s | MaxRank %d (Cur %d)",
            tonumber(node.simTreeIdx) or 1, tonumber(node.simTier) or 1, tonumber(node.simCol) or 1,
            tostring(node.nodeID or "?"), tostring(node.posY), tostring(node.posX),
            allNames, tonumber(node.maxRank) or 1, tonumber(node.curRank) or 0))
    end

    TA:ShowAuditReportPopup(table.concat(reportLines, "\n"), classToken)
end

-- Create high-contrast Gold Border + Additive Glow + NEXT Pill around recommended talent button
local function SetSolidColorTexture(tex, r, g, b, a)
    if tex.SetColorTexture then
        tex:SetColorTexture(r, g, b, a)
    else
        tex:SetTexture("Interface\\Buttons\\WHITE8x8")
        tex:SetVertexColor(r, g, b, a)
    end
end

local function EnsureGoldBorder()
    if TA.glowFrame then return TA.glowFrame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local g = CreateFrame("Frame", "WOWEngineTalentGoldBorder", UIParent, template)
    g:EnableMouse(false)
    g:SetFrameStrata("HIGH")
    g:SetFrameLevel(90)

    -- Thick 3px solid bright gold edge framing the talent icon clearly over Blizzard's green border
    local edgeSize = 3
    local edgeR, edgeG, edgeB, edgeA = 1.0, 0.85, 0.08, 1.0

    local topEdge = g:CreateTexture(nil, "OVERLAY")
    SetSolidColorTexture(topEdge, edgeR, edgeG, edgeB, edgeA)
    topEdge:SetPoint("TOPLEFT", g, "TOPLEFT", 0, 0)
    topEdge:SetPoint("TOPRIGHT", g, "TOPRIGHT", 0, 0)
    topEdge:SetHeight(edgeSize)

    local bottomEdge = g:CreateTexture(nil, "OVERLAY")
    SetSolidColorTexture(bottomEdge, edgeR, edgeG, edgeB, edgeA)
    bottomEdge:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", 0, 0)
    bottomEdge:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", 0, 0)
    bottomEdge:SetHeight(edgeSize)

    local leftEdge = g:CreateTexture(nil, "OVERLAY")
    SetSolidColorTexture(leftEdge, edgeR, edgeG, edgeB, edgeA)
    leftEdge:SetPoint("TOPLEFT", g, "TOPLEFT", 0, -edgeSize)
    leftEdge:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", 0, edgeSize)
    leftEdge:SetWidth(edgeSize)

    local rightEdge = g:CreateTexture(nil, "OVERLAY")
    SetSolidColorTexture(rightEdge, edgeR, edgeG, edgeB, edgeA)
    rightEdge:SetPoint("TOPRIGHT", g, "TOPRIGHT", 0, -edgeSize)
    rightEdge:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", 0, edgeSize)
    rightEdge:SetWidth(edgeSize)

    -- Additive gold action-button glow aura around the border
    local glowTex = g:CreateTexture(nil, "OVERLAY")
    glowTex:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glowTex:SetBlendMode("ADD")
    glowTex:SetVertexColor(1.0, 0.82, 0.0, 0.95)
    glowTex:SetPoint("TOPLEFT", g, "TOPLEFT", -10, 10)
    glowTex:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", 10, -10)
    g.glowTex = glowTex

    -- High-contrast dark pill with thin gold border for the "NEXT" label
    local pill = CreateFrame("Frame", nil, g, template)
    pill:EnableMouse(false)
    pill:SetPoint("BOTTOM", g, "TOP", 0, 3)
    if pill.SetBackdrop then
        pcall(function()
            pill:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                tile = false,
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            pill:SetBackdropColor(0.0, 0.0, 0.0, 0.85)
            pill:SetBackdropBorderColor(1.0, 0.82, 0.1, 0.95)
        end)
    else
        local pillBg = pill:CreateTexture(nil, "BACKGROUND")
        SetSolidColorTexture(pillBg, 0.0, 0.0, 0.0, 0.85)
        pillBg:SetAllPoints(pill)
    end

    local badge = pill:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    local fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    pcall(badge.SetFont, badge, fontPath, 12, "THICKOUTLINE")
    badge:SetTextColor(1.0, 0.85, 0.1, 1.0)
    badge:SetShadowOffset(1, -1)
    badge:SetShadowColor(0.0, 0.0, 0.0, 0.9)
    badge:SetPoint("CENTER", pill, "CENTER", 0, 0)
    badge:SetText("NEXT")

    local textW = (badge.GetStringWidth and badge:GetStringWidth()) or 36
    pill:SetSize(math.max(math.ceil(textW) + 12, 48), 18)

    g.badgePill = pill
    g.badge = badge
    g:Hide()
    TA.glowFrame = g
    return g
end

-- Nil-safe single-line button text fitter with font scaling + ellipsis safety (prevents arrow/border overlap)
local function FitBarSpecButtonText(btn, rawText, padX)
    if type(btn) ~= "table" or not btn.SetText then return end
    local label = tostring(rawText or "Select Pre-Load")
    btn:SetText(label)
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return end

    padX = padX or 8
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", padX, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -padX, 0)
    fs:SetJustifyH("CENTER")
    fs:SetJustifyV("MIDDLE")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end

    local btnW = (btn.GetWidth and tonumber(btn:GetWidth())) or 0
    if btnW <= 0 then
        local parentW = (btn.GetParent and btn:GetParent() and btn:GetParent().GetWidth and tonumber(btn:GetParent():GetWidth())) or 580
        btnW = math.max(180, parentW - 340)
    end
    local maxW = math.max(40, btnW - (padX * 2))

    local fontPath, _, fontFlags = fs:GetFont()
    fontPath = fontPath or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    local fits = false
    for _, size in ipairs({ 11, 10, 9 }) do
        pcall(fs.SetFont, fs, fontPath, size, fontFlags)
        local textW = (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
            or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 0
        if textW <= maxW then
            fits = true
            break
        end
    end

    if not fits and string.len(label) > 6 then
        local trimmed = label
        while string.len(trimmed) > 6 do
            trimmed = string.sub(trimmed, 1, string.len(trimmed) - 2)
            btn:SetText(trimmed .. "...")
            local textW = (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
                or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 0
            if textW <= maxW then
                break
            end
        end
    end
end

-- Nil-safe Master Guide Index metadata line fitter (prevents right-border clipping on PDF filenames)
local function FitGuideMetaLine(fs, summary, maxW, defaultSize)
    if not fs or not fs.SetText then return end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end

    if type(summary) ~= "table" then
        fs:SetText("|cff00aeff[WOWENGINE]|r |cffffd10051/51|r |cff88ccff[Lv 10-60]|r")
        return
    end

    local srcColor = tostring(summary.sourceColor or "|cff00aeff")
    local srcLabel = tostring(summary.sourceLabel or "WOWENGINE")
    local alloc = tostring(summary.allocation or "51/51")
    local bracketColor = (summary.legacyShift and summary.legacyShift > 0) and "|cff00ff88" or "|cff88ccff"
    local bracket = tostring(summary.bracketLabel or "Lv 10-60")
    local slotPart = (summary.slot and summary.slot ~= "") and (" |cff00ff00[" .. tostring(summary.slot) .. "]|r") or ""
    local prefix = string.format("%s[%s]|r |cffffd100%s|r %s[%s]|r%s", srcColor, srcLabel, alloc, bracketColor, bracket, slotPart)

    local fullPdf = tostring(summary.pdf or "")
    local shortPdf = string.match(fullPdf, "([^/\\]+)$") or fullPdf

    local availW = (type(maxW) == "number" and maxW > 80) and maxW or 540
    local fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    local baseSize = defaultSize or 9

    local function measureText(txt, sz)
        pcall(fs.SetFont, fs, fontPath, sz, "THICKOUTLINE")
        fs:SetText(txt)
        return (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
            or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 0
    end

    -- 1. Try full path at default size, then clean PDF basename at default & compact sizes
    local candidates = {}
    if fullPdf ~= "" then
        table.insert(candidates, { text = prefix .. " |cffd8e4f5" .. fullPdf .. "|r", size = baseSize })
        if shortPdf ~= fullPdf then
            table.insert(candidates, { text = prefix .. " |cffd8e4f5" .. shortPdf .. "|r", size = baseSize })
        end
        if baseSize > 8 then
            table.insert(candidates, { text = prefix .. " |cffd8e4f5" .. shortPdf .. "|r", size = 8 })
        end
    else
        table.insert(candidates, { text = prefix, size = baseSize })
    end

    for _, cand in ipairs(candidates) do
        if measureText(cand.text, cand.size) <= availW then
            return
        end
    end

    -- 2. Gracefully ellipsis-truncate the trailing PDF filename so it NEVER touches or passes the right border
    if shortPdf ~= "" then
        local cut = shortPdf
        while string.len(cut) > 8 do
            cut = string.sub(cut, 1, string.len(cut) - 3)
            if measureText(prefix .. " |cffd8e4f5" .. cut .. "...|r", 8) <= availW then
                return
            end
        end
    end

    -- 3. Final fallback: keep core source tag, 51/51 split, level bracket, and slot cleanly within bounds
    measureText(prefix, 8)
end

local function AnchorTalentBar(bar, parent)
    if not bar or not parent then return end
    if bar:GetParent() ~= parent then
        bar:SetParent(parent)
    end

    local parentW = 0
    if parent == _G.PlayerSpellsFrame and parent.TitleContainer and parent.TitleContainer.GetWidth then
        local okW, w = pcall(parent.TitleContainer.GetWidth, parent.TitleContainer)
        if okW and type(w) == "number" and w > 0 then parentW = w end
    end
    if parentW <= 0 and parent.GetWidth then
        local okW, w = pcall(parent.GetWidth, parent)
        if okW and type(w) == "number" and w > 0 then parentW = w end
    end
    local targetW = math.max(580, math.min(760, (parentW > 0 and math.floor(parentW) or 620)))
    bar:SetSize(targetW, 74)

    bar:ClearAllPoints()
    if parent == _G.PlayerSpellsFrame and parent.TitleContainer then
        bar:SetPoint("BOTTOMLEFT", parent.TitleContainer, "TOPLEFT", 0, 4)
    else
        bar:SetPoint("BOTTOMLEFT", parent, "TOPLEFT", 16, 2)
    end
    bar:SetFrameStrata("HIGH")
    local parentLevel = (parent.GetFrameLevel and parent:GetFrameLevel()) or 1
    bar:SetFrameLevel(math.max(parentLevel + 10, 50))
end

-- ============================================================
-- FULL BLIZZARD-GRAPHICS 3-PANEL TALENT TREE POP-OUT PREVIEW
-- ============================================================
TA.fullTreeFrame = nil
TA.fullTreeGroup = nil

-- Official WoW Forever (Interface 16001) 3-tree metadata (spec name, icon, Blizzard 4-quadrant tree art)
local CLASS_TREE_META = {
    WARRIOR = {
        { name = "Arms",       icon = "Interface\\Icons\\Ability_Rogue_Eviscerate",      bgFile = "WarriorArms" },
        { name = "Fury",       icon = "Interface\\Icons\\Ability_Warrior_InnerRage",     bgFile = "WarriorFury" },
        { name = "Protection", icon = "Interface\\Icons\\Ability_Warrior_DefensiveStance", bgFile = "WarriorProtection" },
    },
    PALADIN = {
        { name = "Holy",        icon = "Interface\\Icons\\Spell_Holy_HolyBolt",          bgFile = "PaladinHoly" },
        { name = "Protection",  icon = "Interface\\Icons\\Spell_Holy_DevotionAura",      bgFile = "PaladinProtection" },
        { name = "Retribution", icon = "Interface\\Icons\\Spell_Holy_AuraOfLight",       bgFile = "PaladinCombat" },
    },
    HUNTER = {
        { name = "Beast Mastery", icon = "Interface\\Icons\\Ability_Hunter_BeastTaming", bgFile = "HunterBeastMastery" },
        { name = "Marksmanship",  icon = "Interface\\Icons\\Ability_Marksmanship",       bgFile = "HunterMarksmanship" },
        { name = "Survival",      icon = "Interface\\Icons\\Ability_Hunter_SwiftStrike", bgFile = "HunterSurvival" },
    },
    ROGUE = {
        { name = "Assassination", icon = "Interface\\Icons\\Ability_Rogue_Eviscerate",   bgFile = "RogueAssassination" },
        { name = "Combat",        icon = "Interface\\Icons\\Ability_BackStab",           bgFile = "RogueCombat" },
        { name = "Subtlety",      icon = "Interface\\Icons\\Ability_Stealth",            bgFile = "RogueSubtlety" },
    },
    PRIEST = {
        { name = "Discipline", icon = "Interface\\Icons\\Spell_Holy_WordFortitude",      bgFile = "PriestDiscipline" },
        { name = "Holy",       icon = "Interface\\Icons\\Spell_Holy_Guardianspirit",     bgFile = "PriestHoly" },
        { name = "Shadow",     icon = "Interface\\Icons\\Spell_Shadow_ShadowWordPain",   bgFile = "PriestShadow" },
    },
    SHAMAN = {
        { name = "Elemental",   icon = "Interface\\Icons\\Spell_Nature_Lightning",       bgFile = "ShamanElementalCombat" },
        { name = "Enhancement", icon = "Interface\\Icons\\Spell_Nature_LightningShield", bgFile = "ShamanEnhancement" },
        { name = "Restoration", icon = "Interface\\Icons\\Spell_Nature_MagicImmunity",   bgFile = "ShamanRestoration" },
    },
    MAGE = {
        { name = "Arcane", icon = "Interface\\Icons\\Spell_Holy_MagicalSentry",          bgFile = "MageArcane" },
        { name = "Fire",   icon = "Interface\\Icons\\Spell_Fire_FireBolt02",             bgFile = "MageFire" },
        { name = "Frost",  icon = "Interface\\Icons\\Spell_Frost_FrostBolt02",           bgFile = "MageFrost" },
    },
    WARLOCK = {
        { name = "Affliction",  icon = "Interface\\Icons\\Spell_Shadow_DeathCoil",       bgFile = "WarlockCurses" },
        { name = "Demonology",  icon = "Interface\\Icons\\Spell_Shadow_Metamorphosis",   bgFile = "WarlockSummoning" },
        { name = "Destruction", icon = "Interface\\Icons\\Spell_Shadow_RainOfFire",      bgFile = "WarlockDestruction" },
    },
    DRUID = {
        { name = "Balance",     icon = "Interface\\Icons\\Spell_Nature_StarFall",        bgFile = "DruidBalance" },
        { name = "Feral",       icon = "Interface\\Icons\\Ability_Racial_BearForm",      bgFile = "DruidFeralCombat" },
        { name = "Restoration", icon = "Interface\\Icons\\Spell_Nature_HealingTouch",    bgFile = "DruidRestoration" },
    },
}

local function SetColorTexSafe(tex, r, g, b, a)
    if tex.SetColorTexture then
        tex:SetColorTexture(r, g, b, a)
    else
        tex:SetTexture("Interface\\Buttons\\WHITE8x8")
        tex:SetVertexColor(r, g, b, a)
    end
end

local function GetClassTreeMeta(classToken, tabIdx, liveTabName, liveBgFile)
    local classTbl = CLASS_TREE_META[classToken or "WARRIOR"]
    local base = classTbl and classTbl[tabIdx] or nil
    local name = (liveTabName and liveTabName ~= "" and liveTabName ~= ("Tab " .. tostring(tabIdx))) and liveTabName
        or (base and base.name)
        or ("Tree " .. tostring(tabIdx))
    local icon = (base and base.icon) or "Interface\\Icons\\INV_Misc_QuestionMark"
    local bgFile = (liveBgFile and liveBgFile ~= "") and liveBgFile or (base and base.bgFile) or nil

    -- Try live specialization icon/name if client exposes GetSpecializationInfoForClassID
    if C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo then
        local ok, _, spName, _, spIcon = pcall(C_SpecializationInfo.GetSpecializationInfo, tabIdx)
        if ok then
            if (not liveTabName or liveTabName == "") and type(spName) == "string" and spName ~= "" and not (C and C.IsSecret and C.IsSecret(spName)) then
                name = spName
            end
            if spIcon and spIcon ~= "" then
                icon = spIcon
            end
        end
    elseif GetSpecializationInfo then
        local ok, _, spName, _, spIcon = pcall(GetSpecializationInfo, tabIdx)
        if ok then
            if (not liveTabName or liveTabName == "") and type(spName) == "string" and spName ~= "" and not (C and C.IsSecret and C.IsSecret(spName)) then
                name = spName
            end
            if spIcon and spIcon ~= "" then
                icon = spIcon
            end
        end
    end

    return name, icon, bgFile
end

local function ApplyBlizzardTreeBackground(panel, bgFile)
    if not panel or not panel.bgQuads then return end
    if panel.bgBase then
        SetColorTexSafe(panel.bgBase, 0.04, 0.08, 0.16, 0.96)
    end
    if bgFile and type(bgFile) == "string" and bgFile ~= "" then
        local base = "Interface\\TalentFrame\\" .. bgFile
        local ok = pcall(function()
            panel.bgQuads.tl:SetTexture(base .. "-TopLeft")
            panel.bgQuads.tr:SetTexture(base .. "-TopRight")
            panel.bgQuads.bl:SetTexture(base .. "-BottomLeft")
            panel.bgQuads.br:SetTexture(base .. "-BottomRight")
            panel.bgQuads.tl:SetVertexColor(0.85, 0.87, 0.92, 0.90)
            panel.bgQuads.tr:SetVertexColor(0.85, 0.87, 0.92, 0.90)
            panel.bgQuads.bl:SetVertexColor(0.85, 0.87, 0.92, 0.90)
            panel.bgQuads.br:SetVertexColor(0.85, 0.87, 0.92, 0.90)
            panel.bgQuads.tl:Show()
            panel.bgQuads.tr:Show()
            panel.bgQuads.bl:Show()
            panel.bgQuads.br:Show()
        end)
        if ok then return end
    end
    panel.bgQuads.tl:Hide()
    panel.bgQuads.tr:Hide()
    panel.bgQuads.bl:Hide()
    panel.bgQuads.br:Hide()
end

-- Resolve icon texture & spellID for any C_Traits node (works for BOTH picked AND unpicked nodes!)
local function ResolveModernNodeIconAndSpell(configID, node, liveBtnIconMap)
    local iconTex = nil
    local spellID = nil

    if node and node.nodeID and liveBtnIconMap and liveBtnIconMap[node.nodeID] then
        iconTex = liveBtnIconMap[node.nodeID].icon
        spellID = liveBtnIconMap[node.nodeID].spellID
    end

    if node and type(node.nodeInfo) == "table" and configID and C_Traits and C_Traits.GetEntryInfo and C_Traits.GetDefinitionInfo then
        local entryID = (type(node.nodeInfo.activeEntry) == "table" and node.nodeInfo.activeEntry.entryID)
            or (type(node.nodeInfo.entryIDs) == "table" and node.nodeInfo.entryIDs[1])
            or nil
        if entryID then
            local okE, ei = pcall(C_Traits.GetEntryInfo, configID, entryID)
            if okE and type(ei) == "table" and ei.definitionID then
                local okD, di = pcall(C_Traits.GetDefinitionInfo, ei.definitionID)
                if okD and type(di) == "table" then
                    if di.overrideIcon and di.overrideIcon ~= 0 then
                        iconTex = di.overrideIcon
                    end
                    if di.spellID and di.spellID > 0 then
                        spellID = di.spellID
                        if not iconTex then
                            if C_Spell and C_Spell.GetSpellTexture then
                                local okTx, tx = pcall(C_Spell.GetSpellTexture, spellID)
                                if okTx and tx then iconTex = tx end
                            elseif GetSpellTexture then
                                local okTx, tx = pcall(GetSpellTexture, spellID)
                                if okTx and tx then iconTex = tx end
                            end
                        end
                    end
                end
            end
        end
    end

    return iconTex or "Interface\\Icons\\INV_Misc_QuestionMark", spellID
end

-- Read-only harvest of live icon/spellID from open PlayerSpellsFrame buttons (nil-safe when closed)
local function BuildLiveButtonIconMap()
    local map = {}
    local parent = TA:GetTalentParentFrame()
    local talentsFrame = parent and parent.TalentsFrame
    if not talentsFrame then return map end
    for _, btn in ipairs(CollectModernTalentButtons(talentsFrame)) do
        local _, nodeID = GetButtonTalentMeta(btn, talentsFrame)
        if nodeID then
            local tex = nil
            if btn.Icon and btn.Icon.GetTexture then
                local okT, t = pcall(btn.Icon.GetTexture, btn.Icon)
                if okT and t then tex = t end
            end
            local sid = nil
            if btn.GetSpellID then
                local okS, s = pcall(btn.GetSpellID, btn)
                if okS and s then sid = s end
            end
            if tex or sid then
                map[nodeID] = { icon = tex, spellID = sid }
            end
        end
    end
    return map
end

-- Nil-safe direct query of live class unspent talent points (never calls PointNagBanner to avoid recursion)
local function GetLiveClassUnspentPoints()
    local unspent = 0
    if UnitCharacterPoints then
        local ok, pts = pcall(UnitCharacterPoints, "player")
        if ok and type(pts) == "number" and pts > unspent then
            unspent = pts
        end
    end
    if unspent == 0 and GetUnspentTalentPoints then
        local ok, pts = pcall(GetUnspentTalentPoints, false, false)
        if ok and type(pts) == "number" and pts > unspent then
            unspent = pts
        end
    end
    if unspent == 0 and C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeCurrencyInfo then
        local okCfg, cfgID = pcall(C_ClassTalents.GetActiveConfigID)
        if okCfg and type(cfgID) == "number" and cfgID > 0 then
            local okInfo, cfgInfo = pcall(C_Traits.GetConfigInfo, cfgID)
            if okInfo and type(cfgInfo) == "table" and type(cfgInfo.treeIDs) == "table" then
                local sum = 0
                for _, tid in ipairs(cfgInfo.treeIDs) do
                    local okCur, curList = pcall(C_Traits.GetTreeCurrencyInfo, cfgID, tid, true)
                    if okCur and type(curList) == "table" then
                        for _, cur in ipairs(curList) do
                            if type(cur) == "table" and type(cur.quantity) == "number" and cur.quantity > 0 then
                                sum = sum + cur.quantity
                            end
                        end
                    end
                end
                if sum > unspent then unspent = sum end
            end
        end
    end
    return unspent
end

-- Compute bonus talent points above normal (Level - 9) if WoW Forever Legacy Talented 5/5 (+5) is active
-- Honors explicit userPlan.levelBracket override ("10-60" -> 0 shift, "5-55" -> 5 shift, "auto" -> live detection)
local function ComputeBonusTalentPointOffset(totalSpentLive)
    local pref = WOWEngineDB and type(WOWEngineDB.userPlan) == "table" and WOWEngineDB.userPlan.levelBracket or "auto"
    if pref == "5-55" then
        return 5
    elseif pref == "10-60" then
        return 0
    end
    local lv = (UnitLevel and tonumber(UnitLevel("player"))) or 1
    if lv < 1 then return 0 end
    local expected = math.max(0, lv - 9)
    local unspent = GetLiveClassUnspentPoints()
    local totalAvail = (tonumber(totalSpentLive) or 0) + unspent
    if totalAvail > expected then
        return math.min(5, totalAvail - expected)
    end
    return 0
end

-- Nil-safe live total class talent points spent across Classic 3-tab OR WoW Forever C_Traits trees
function TA:GetLiveTotalSpentClassPoints()
    local totalSpent = 0
    local hasClassic = false
    if GetNumTalents and GetTalentInfo then
        for tabIdx = 1, 3 do
            local snap = SnapshotClassicTab(tabIdx)
            if snap then
                hasClassic = true
                totalSpent = totalSpent + (tonumber(snap.pointsSpent) or 0)
            end
        end
    end
    if not hasClassic then
        local modernNodes = CollectModernTreeSnapshot()
        if type(modernNodes) == "table" then
            for _, n in ipairs(modernNodes) do
                if type(n) == "table" then
                    totalSpent = totalSpent + (tonumber(n.curRank) or 0)
                end
            end
        end
    end
    return totalSpent
end

-- Compute planned point total, live spent, Legacy Talented 5/5 level bracket shift, and standard 51-pt completion guard
function TA:GetStandard51BuildStatus(buildOverride, groupOverride)
    local grp = tonumber(groupOverride) or TA:GetActiveSpecGroup()
    local build = buildOverride or TA:GetSelectedBuild(grp)
    local totalPlanned = 0
    if type(build) == "table" and not build.isCustom and type(build.order) == "table" then
        local prevByKey = {}
        for _, step in ipairs(build.order) do
            if type(step) == "table" then
                local tabIdx = tonumber(step[1]) or 1
                local rawName = tostring(step[2] or "")
                local wantRank = tonumber(step[3]) or 1
                local key = tabIdx .. ":" .. string.lower(rawName)
                local prevR = prevByKey[key] or 0
                if wantRank > prevR then
                    totalPlanned = totalPlanned + (wantRank - prevR)
                    prevByKey[key] = wantRank
                end
            end
        end
    end
    local liveSpent = TA:GetLiveTotalSpentClassPoints()
    local legacyShift = ComputeBonusTalentPointOffset(liveSpent)
    local startLv = math.max(1, 10 - legacyShift)
    local endLv = math.max(startLv, 60 - legacyShift)
    local bracketLabel = string.format("Lv %d-%d", startLv, endLv)
    if legacyShift > 0 then
        bracketLabel = string.format("Lv %d-%d (Legacy +%d)", startLv, endLv, legacyShift)
    end
    local isStandard51 = (type(build) == "table") and (not build.isCustom) and (totalPlanned >= 45 and totalPlanned <= 55)
    local targetCap = (totalPlanned > 0) and math.min(51, totalPlanned) or 51
    local isComplete51 = isStandard51 and (liveSpent >= targetCap)

    return {
        isStandard51 = isStandard51,
        totalPlanned = totalPlanned,
        liveSpent = liveSpent,
        legacyShift = legacyShift,
        startLv = startLv,
        endLv = endLv,
        bracketLabel = bracketLabel,
        isComplete51 = isComplete51,
    }
end

-- Nil-safe Master Guide Index summary for the active spec (source badge, 51/51 split, Lv 10-60/5-55 bracket, PDF)
function TA:GetActiveGuideSummary(buildOverride, groupOverride)
    local grp = tonumber(groupOverride) or TA:GetActiveSpecGroup()
    local build = buildOverride or TA:GetSelectedBuild(grp)
    local _, classToken = UnitClass("player")
    local gi = NS.GuideIndex or (_G.WOWEngine and _G.WOWEngine.GuideIndex)
    local rec = nil
    if type(gi) == "table" and type(gi.ResolveActiveGuide) == "function" then
        local okR, r = pcall(gi.ResolveActiveGuide, gi, classToken, build, grp)
        if okR and type(r) == "table" then
            rec = r
        end
    end

    local status = TA:GetStandard51BuildStatus(build, grp)
    local rot = TA:GetActiveRotationMeta(build, grp)
    local srcKey = (rec and (rec.sourceTag or rec.sourceKey))
        or (type(build) == "table" and (build.sourceTag or build.sourceName))
        or nil
    local srcLabel = "WOWENGINE"
    if type(gi) == "table" and type(gi.GetSourceLabel) == "function" and srcKey then
        local okL, lbl = pcall(gi.GetSourceLabel, gi, srcKey)
        if okL and type(lbl) == "string" and lbl ~= "" then
            srcLabel = lbl
        end
    elseif rec and type(rec.sourceLabel) == "string" and rec.sourceLabel ~= "" then
        srcLabel = rec.sourceLabel
    elseif type(srcKey) == "string" and srcKey ~= "" then
        srcLabel = string.upper(srcKey)
    end

    local srcColor = "|cff00aeff"
    if type(gi) == "table" and type(gi.GetSourceInfo) == "function" and srcKey then
        local okI, info = pcall(gi.GetSourceInfo, gi, srcKey)
        if okI and type(info) == "table" and type(info.color) == "string" and info.color ~= "" then
            srcColor = info.color
        end
    end

    local resolvedPdf = (rec and (rec.pdfFile or rec.pdf)) or (type(build) == "table" and build.pdfFile) or ""
    return {
        guideId = (rec and rec.id) or (type(build) == "table" and build.guideId) or nil,
        sourceKey = srcKey or srcLabel,
        sourceTag = srcLabel,
        sourceLabel = srcLabel,
        sourceColor = srcColor,
        allocation = (rec and rec.allocation) or (type(build) == "table" and build.allocation) or "51/51",
        rawAlloc = (rec and rec.rawAlloc) or (type(build) == "table" and build.rawAlloc) or nil,
        slot = (rec and rec.slot) or (type(build) == "table" and build.slot) or nil,
        pdf = resolvedPdf,
        pdfFile = resolvedPdf,
        url = (rec and rec.url) or (type(build) == "table" and build.sourceUrl) or nil,
        updated = (rec and rec.updated) or (type(build) == "table" and build.updated) or nil,
        notes = (rec and rec.notes) or (type(build) == "table" and build.mechanicNote) or nil,
        patch = (rec and rec.patch) or (gi and gi.PATCH) or "1.60.1.71139",
        isCustom = (rec and rec.isCustom) or (type(build) == "table" and build.isCustom) or false,
        rotationIndex = rot and rot.index or 1,
        rotationTotal = rot and rot.total or 1,
        bracketLabel = status.bracketLabel,
        startLv = status.startLv,
        endLv = status.endLv,
        legacyShift = status.legacyShift,
        liveSpent = status.liveSpent,
        totalPlanned = status.totalPlanned,
        isStandard51 = status.isStandard51,
        isComplete51 = status.isComplete51,
    }
end

-- WoW: Forever (Patch 1.60.1.71139) spec hit-talent table for remaining gear Hit % calculations (ERR-089 9-Class Audit)
local SPEC_HIT_TALENTS = {
    WARRIOR = {
        -- Furious Precision applies to Off-Hand Hit ONLY (does not reduce yellow 2H/MH hit cap!)
        { name = "furious precision", perRank = 1, maxRank = 3, kind = "melee", conditional = true, label = "Furious Precision (OH)" },
    },
    PALADIN = {
        { name = "precision", perRank = 1, maxRank = 3, kind = "both", conditional = false, label = "Precision" },
    },
    HUNTER = {
        { name = "surefooted", perRank = 1, maxRank = 3, kind = "melee", conditional = false, label = "Surefooted" },
    },
    ROGUE = {
        { name = "precision", perRank = 1, maxRank = 3, kind = "melee", conditional = false, label = "Precision" },
    },
    PRIEST = {
        { name = "shadow focus", perRank = 1, maxRank = 5, kind = "spell", conditional = true, label = "Shadow Focus" },
        { name = "holy precision", perRank = 6, maxRank = 3, kind = "spell", conditional = true, label = "Holy Precision" },
    },
    SHAMAN = {
        -- Nature's Guidance & Elemental Precision do NOT exist in Forever 1.60.1; only Enh Maelstrom Weapon grants Spell Hit
        { name = "maelstrom weapon", rankValues = { 1, 3, 5, 7, 9 }, maxRank = 5, kind = "spell", conditional = false, label = "Maelstrom Weapon" },
    },
    MAGE = {
        -- Precision grants +2%/rank (+6% ALL spells) in Forever 1.60.1; Elemental Precision & Arcane Focus were removed
        { name = "precision", perRank = 2, maxRank = 3, kind = "spell", conditional = false, label = "Precision" },
    },
    WARLOCK = {
        -- Forever 1.60.1 Suppression grants +1% Spell Hit & -4% Threat per rank across ALL Warlock spells!
        { name = "suppression", perRank = 1, maxRank = 5, kind = "spell", conditional = false, label = "Suppression" },
    },
    DRUID = {
        -- Zero Druid spell/melee hit talents exist in Forever 1.60.1 (Balance of Power does not exist!)
    },
}

-- WoW: Forever (Patch 1.60.1, Dec 1-2, 2026 Hotfix) 51-Point / 7-Tier Balance Druid Talent Metadata
-- Authoritative rank caps, passive bonuses, and tooltip summaries for preview/advisor display.
TA.FOREVER_TALENT_DATA = {
    DRUID_BALANCE = {
        ["Starlight Wrath"] = {
            name = "Starlight Wrath",
            replaces = "Improved Wrath",
            tab = 1, tier = 1, maxRank = 5,
            wrathCastTimeSec = { -0.1, -0.2, -0.3, -0.4, -0.5 },
            starfireCastTimeSec = { -0.1, -0.2, -0.3, -0.4, -0.5 },
            tooltip = "Reduces the cast time of Wrath and Starfire by 0.1/0.2/0.3/0.4/0.5 sec.",
        },
        ["Moon and Stars"] = {
            name = "Moon and Stars",
            replaces = "Improved Moonfire",
            tab = 1, tier = 2, maxRank = 2,
            starfirePushbackResistPct = { 50, 100 },
            tooltip = "Enhances Moonfire and grants Starfire 50%/100% chance to resist spell casting pushback (Row 2, maxRank 2 in Forever 1.60.1).",
        },
        ["Improved Starfire"] = {
            name = "Improved Starfire",
            tab = 1, tier = 4, maxRank = 2,
            stunChancePct = { 8, 15 },
            tooltip = "Gives your Starfire spell an 8%/15% chance to stun the target for 3 sec (maxRank 2 in Forever 1.60.1).",
        },
        ["Eclipse"] = {
            name = "Eclipse",
            tab = 1, tier = 5, maxRank = 3,
            passiveWrathCritPct = { 7, 13, 20 },
            tooltip = "Passively increases Wrath critical strike chance by +7%/13%/20% and triggers Eclipse procs.",
        },
        ["Dreamstate"] = {
            name = "Dreamstate",
            replaces = "Moonfury",
            tab = 1, tier = 6, maxRank = 5,
            allyInnervateBenefitPct = { 20, 40, 60, 80, 100 },
            tooltip = "When casting Innervate on an ally, you also gain 20%/40%/60%/80%/100% of its benefit.",
        },
        ["Moonkin Form"] = {
            name = "Moonkin Form",
            tab = 1, tier = 7, maxRank = 1,
            arcaneDamagePct = 10,
            natureDamagePct = 10,
            spellCritAuraPct = 5,
            tooltip = "Shapeshift into Moonkin Form, increasing Arcane and Nature damage by +10% and party Spell Crit by 5%.",
        },
    },
}

local _FOREVER_TALENT_BY_LOW = {}
for _, treeTbl in pairs(TA.FOREVER_TALENT_DATA) do
    if type(treeTbl) == "table" then
        for tName, meta in pairs(treeTbl) do
            _FOREVER_TALENT_BY_LOW[string.lower(tostring(tName))] = meta
        end
    end
end

function TA:GetForeverTalentMeta(talentName)
    if type(talentName) ~= "string" or talentName == "" then return nil end
    return _FOREVER_TALENT_BY_LOW[string.lower(talentName)]
end

-- Nil-safe live & planned talent Hit % calculator for StatCapsUI remaining gear Hit % display
function TA:GetLiveTalentHitBonus(buildOverride)
    local _, classToken = UnitClass("player")
    local defs = SPEC_HIT_TALENTS[classToken or ""]
    local result = {
        meleeTotal = 0,
        meleeConditional = 0,
        spellTotal = 0,
        spellConditional = 0,
        sources = {},
        fromLive = false,
    }
    if type(defs) ~= "table" or #defs == 0 then
        return result
    end

    -- Collect live ranks from Classic 3-tab OR modern C_Traits snapshot
    local liveRanks = {}
    local hasLiveTree = false
    if GetNumTalents and GetTalentInfo then
        for tabIdx = 1, 3 do
            local snap = SnapshotClassicTab(tabIdx)
            if snap and type(snap.talents) == "table" then
                hasLiveTree = true
                for _, t in ipairs(snap.talents) do
                    if t and type(t.name) == "string" then
                        local low = string.lower(t.name)
                        local rk = tonumber(t.curRank) or 0
                        if rk > (liveRanks[low] or 0) then liveRanks[low] = rk end
                    end
                end
            end
        end
    end
    if not hasLiveTree then
        local modernNodes = CollectModernTreeSnapshot()
        if type(modernNodes) == "table" and #modernNodes > 0 then
            hasLiveTree = true
            for _, n in ipairs(modernNodes) do
                if type(n) == "table" and type(n.names) == "table" then
                    local rk = tonumber(n.curRank) or 0
                    for _, nm in ipairs(n.names) do
                        if type(nm) == "string" then
                            local low = string.lower(nm)
                            if rk > (liveRanks[low] or 0) then liveRanks[low] = rk end
                        end
                    end
                end
            end
        end
    end

    -- If player has live talent ranks spent, prefer live ranks; otherwise fall back to planned build ranks for planning clarity
    local plannedRanks = {}
    local build = buildOverride or TA:GetSelectedBuild()
    if type(build) == "table" and type(build.order) == "table" then
        for _, step in ipairs(build.order) do
            if type(step) == "table" and type(step[2]) == "string" then
                local low = string.lower(step[2])
                local rk = tonumber(step[3]) or 0
                if rk > (plannedRanks[low] or 0) then plannedRanks[low] = rk end
            end
        end
    end

    local anyLiveHit = false
    for _, def in ipairs(defs) do
        if (liveRanks[def.name] or 0) > 0 then
            anyLiveHit = true
            break
        end
    end
    result.fromLive = hasLiveTree and anyLiveHit

    for _, def in ipairs(defs) do
        local rk = result.fromLive and (liveRanks[def.name] or 0) or (plannedRanks[def.name] or 0)
        if rk > 0 then
            rk = math.min(rk, def.maxRank)
            local bonus = (type(def.rankValues) == "table" and def.rankValues[rk]) or (rk * (def.perRank or 0))
            if def.kind == "melee" or def.kind == "both" then
                result.meleeTotal = result.meleeTotal + bonus
                if def.conditional then
                    result.meleeConditional = result.meleeConditional + bonus
                end
            end
            if def.kind == "spell" or def.kind == "both" then
                result.spellTotal = result.spellTotal + bonus
                if def.conditional then
                    result.spellConditional = result.spellConditional + bonus
                end
            end
            table.insert(result.sources, string.format("%s %d/%d (+%d%%)", def.label, rk, def.maxRank, bonus))
        end
    end

    return result
end

local function FormatLevelTag(startLv, endLv)
    if not startLv or startLv <= 0 then return nil end
    if not endLv or endLv <= startLv then
        return "L" .. tostring(startLv)
    end
    return string.format("L%d-%d", startLv, endLv)
end

local function AcquirePreviewArrow(panel, arrowIdx)
    panel.arrows = panel.arrows or {}
    local a = panel.arrows[arrowIdx]
    if not a then
        a = {}
        a.line1 = panel:CreateTexture(nil, "ARTWORK")
        a.line2 = panel:CreateTexture(nil, "ARTWORK")
        a.head = panel:CreateTexture(nil, "OVERLAY")
        a.head:SetSize(7, 7)
        panel.arrows[arrowIdx] = a
    end
    return a
end

local function DrawPreviewPrereqArrow(panel, arrowIdx, x1, y1, x2, y2, r, g, b, alpha)
    local a = AcquirePreviewArrow(panel, arrowIdx)
    a.line1:ClearAllPoints()
    a.line2:ClearAllPoints()
    a.head:ClearAllPoints()
    SetColorTexSafe(a.line1, r, g, b, alpha)
    SetColorTexSafe(a.line2, r, g, b, alpha)
    SetColorTexSafe(a.head, r, g, b, alpha)

    if math.abs(x1 - x2) < 2 then
        local topY = math.max(y1, y2) - 18
        local botY = math.min(y1, y2) + 18
        local h = math.max(4, topY - botY)
        a.line1:SetSize(3, h)
        a.line1:SetPoint("TOP", panel, "TOPLEFT", x1, topY)
        a.line1:Show()
        a.line2:Hide()
        a.head:SetPoint("CENTER", panel, "TOPLEFT", x2, botY + 2)
        a.head:Show()
    elseif math.abs(y1 - y2) < 2 then
        local leftX = math.min(x1, x2) + 18
        local rightX = math.max(x1, x2) - 18
        local w = math.max(4, rightX - leftX)
        a.line1:SetSize(w, 3)
        a.line1:SetPoint("LEFT", panel, "TOPLEFT", leftX, y1)
        a.line1:Show()
        a.line2:Hide()
        a.head:SetPoint("CENTER", panel, "TOPLEFT", (x2 > x1) and (rightX - 2) or (leftX + 2), y2)
        a.head:Show()
    else
        local leftX = math.min(x1, x2)
        local w = math.max(4, math.abs(x2 - x1))
        a.line1:SetSize(w, 3)
        a.line1:SetPoint("LEFT", panel, "TOPLEFT", leftX, y1)
        a.line1:Show()

        local topY = math.max(y1, y2)
        local botY = math.min(y1, y2) + 18
        local h = math.max(4, topY - botY)
        a.line2:SetSize(3, h)
        a.line2:SetPoint("TOP", panel, "TOPLEFT", x2, topY)
        a.line2:Show()

        a.head:SetPoint("CENTER", panel, "TOPLEFT", x2, botY + 2)
        a.head:Show()
    end
end

local function AcquirePreviewSlot(panel, slotIdx)
    panel.slots = panel.slots or {}
    local btn = panel.slots[slotIdx]
    if not btn then
        btn = CreateFrame("Button", nil, panel)
        btn:SetSize(36, 36)

        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", -2, 2)
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        btn.icon = icon

        local slotBorder = btn:CreateTexture(nil, "OVERLAY")
        slotBorder:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        slotBorder:SetPoint("TOPLEFT", -11, 11)
        slotBorder:SetPoint("BOTTOMRIGHT", 11, -11)
        btn.slotBorder = slotBorder

        -- Crisp green (learned) / gold (planned) / dark (unpicked) border frame
        local edge = {}
        local function mkEdge()
            return btn:CreateTexture(nil, "OVERLAY")
        end
        edge.t = mkEdge(); edge.t:SetPoint("TOPLEFT", 0, 0); edge.t:SetPoint("TOPRIGHT", 0, 0); edge.t:SetHeight(2)
        edge.b = mkEdge(); edge.b:SetPoint("BOTTOMLEFT", 0, 0); edge.b:SetPoint("BOTTOMRIGHT", 0, 0); edge.b:SetHeight(2)
        edge.l = mkEdge(); edge.l:SetPoint("TOPLEFT", 0, 0); edge.l:SetPoint("BOTTOMLEFT", 0, 0); edge.l:SetWidth(2)
        edge.r = mkEdge(); edge.r:SetPoint("TOPRIGHT", 0, 0); edge.r:SetPoint("BOTTOMRIGHT", 0, 0); edge.r:SetWidth(2)
        btn.edges = edge

        -- Bottom-right rank counter pill (e.g. 5/5)
        local rankBg = btn:CreateTexture(nil, "OVERLAY")
        SetColorTexSafe(rankBg, 0.0, 0.0, 0.0, 0.88)
        rankBg:SetSize(26, 13)
        rankBg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 4, -3)
        btn.rankBg = rankBg

        local rankTxt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rankTxt:SetPoint("CENTER", rankBg, "CENTER", 0, 0)
        local fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        pcall(rankTxt.SetFont, rankTxt, fontPath, 10, "OUTLINE")
        btn.rankTxt = rankTxt

        -- Top compact level milestone pill (e.g. L10-14) for planned picks
        local lvlBg = btn:CreateTexture(nil, "OVERLAY")
        SetColorTexSafe(lvlBg, 0.03, 0.09, 0.22, 0.92)
        lvlBg:SetSize(42, 12)
        lvlBg:SetPoint("BOTTOM", btn, "TOP", 0, 1)
        btn.lvlBg = lvlBg

        local lvlTxt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lvlTxt:SetPoint("CENTER", lvlBg, "CENTER", 0, 0)
        pcall(lvlTxt.SetFont, lvlTxt, fontPath, 8, "OUTLINE")
        lvlTxt:SetTextColor(1.0, 0.85, 0.15, 1.0)
        btn.lvlTxt = lvlTxt

        btn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local showedBlizz = false
            if self.classicTab and self.classicIndex and GameTooltip.SetTalent then
                local ok = pcall(GameTooltip.SetTalent, GameTooltip, self.classicTab, self.classicIndex)
                if ok then showedBlizz = true end
            elseif self.spellID and GameTooltip.SetSpellByID then
                local ok = pcall(GameTooltip.SetSpellByID, GameTooltip, self.spellID)
                if ok then showedBlizz = true end
            end
            if not showedBlizz then
                GameTooltip:AddLine(tostring(self.talentName or "Talent"), 1.0, 0.85, 0.1)
            end
            local fMeta = (TA and TA.GetForeverTalentMeta) and TA:GetForeverTalentMeta(self.talentName) or nil
            if type(fMeta) == "table" and type(fMeta.tooltip) == "string" and fMeta.tooltip ~= "" then
                GameTooltip:AddLine("|cff00ff88Forever 1.60.1:|r " .. fMeta.tooltip, 0.85, 1.0, 0.85, true)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format("|cffaaaaaaRow %d, Col %d  |  Live Rank: %d/%d|r",
                tonumber(self.gridRow) or 1, tonumber(self.gridCol) or 1,
                tonumber(self.curRank) or 0, tonumber(self.maxRank) or 1), 0.85, 0.85, 0.85)
            if self.plannedRank and self.plannedRank > 0 then
                local stepStr = (self.planStep and self.planStep > 0) and ("Step #" .. tostring(self.planStep)) or "Planned"
                local lvlNote = ""
                if self.startLv and self.startLv > 0 then
                    if self.endLv and self.endLv > self.startLv then
                        lvlNote = string.format("  |  Levels %d-%d", self.startLv, self.endLv)
                    else
                        lvlNote = string.format("  |  Level %d", self.startLv)
                    end
                end
                GameTooltip:AddLine(string.format("|cff00aeffWOWEngine Plan:|r Target |cffffd100%d/%d|r  (%s%s)",
                    self.plannedRank, self.maxRank or 1, stepStr, lvlNote), 1, 1, 1)
                if self.legacyShift and self.legacyShift > 0 then
                    GameTooltip:AddLine(string.format("|cff00ff00(Adjusted -%d Lv for bonus Legacy talent points)|r", self.legacyShift), 0.7, 1.0, 0.7)
                end
            else
                GameTooltip:AddLine("|cff888888Not selected in this build pre-load.|r", 0.65, 0.65, 0.65)
            end
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        panel.slots[slotIdx] = btn
    end
    return btn
end

local function ApplyPreviewSlotVisuals(btn, curRank, maxRank, plannedRank, levelTag)
    curRank = tonumber(curRank) or 0
    maxRank = math.max(1, tonumber(maxRank) or 1)
    plannedRank = tonumber(plannedRank) or 0

    if plannedRank > 0 then
        if btn.icon.SetDesaturated then btn.icon:SetDesaturated(false) end
        btn.icon:SetVertexColor(1, 1, 1, 1)
        local isDone = (curRank >= plannedRank)
        local er, eg, eb = isDone and 0.15 or 1.0, isDone and 0.95 or 0.84, isDone and 0.25 or 0.10
        for _, e in pairs(btn.edges) do SetColorTexSafe(e, er, eg, eb, 1.0); e:Show() end
        btn.rankTxt:SetText(string.format("%s%d/%d|r", isDone and "|cff00ff00" or "|cffffd100", plannedRank, maxRank))
        if levelTag and levelTag ~= "" then
            btn.lvlTxt:SetText(levelTag)
            local w = (btn.lvlTxt.GetStringWidth and btn.lvlTxt:GetStringWidth()) or 30
            btn.lvlBg:SetWidth(math.max(24, math.min(48, math.ceil(w) + 8)))
            btn.lvlBg:Show()
            btn.lvlTxt:Show()
        else
            btn.lvlBg:Hide()
            btn.lvlTxt:Hide()
        end
    elseif curRank > 0 then
        -- Learned talent (e.g. Custom Spec or off-plan point): full color + green border
        if btn.icon.SetDesaturated then btn.icon:SetDesaturated(false) end
        btn.icon:SetVertexColor(1, 1, 1, 1)
        for _, e in pairs(btn.edges) do SetColorTexSafe(e, 0.15, 0.95, 0.25, 0.95); e:Show() end
        btn.rankTxt:SetText(string.format("|cff00ff00%d/%d|r", curRank, maxRank))
        btn.lvlBg:Hide()
        btn.lvlTxt:Hide()
    else
        -- Unpicked talent: desaturated/dimmed with subtle dark border
        if btn.icon.SetDesaturated then btn.icon:SetDesaturated(true) end
        btn.icon:SetVertexColor(0.46, 0.46, 0.48, 0.84)
        for _, e in pairs(btn.edges) do SetColorTexSafe(e, 0.16, 0.20, 0.28, 0.85); e:Show() end
        btn.rankTxt:SetText(string.format("|cff7777770/%d|r", maxRank))
        btn.lvlBg:Hide()
        btn.lvlTxt:Hide()
    end
end

function TA:RefreshFullTreePreview(buildOverride, groupOverride)
    local f = TA.fullTreeFrame
    if not f then return end

    -- ERR-087: Always sync to active spec group when opened fresh, and keep header/badge/summary locked 1:1 to exact plotted build!
    local grp = tonumber(groupOverride) or TA:GetActiveSpecGroup() or TA.fullTreeGroup or 1
    TA.fullTreeGroup = grp
    local build = (type(buildOverride) == "table" and buildOverride) or TA:GetSelectedBuild(grp)
    if not build then return end
    TA.fullTreeBuild = build

    local _, classToken = UnitClass("player")
    local grpLabel = (grp == 2) and "Secondary Spec (Group 2)" or "Primary Spec (Group 1)"
    local summary = TA:GetActiveGuideSummary(build, grp)
    -- Guarantee header allocation & source strictly match the exact build plotted in the 7x4 grid
    if type(summary) == "table" and type(build.order) == "table" and #build.order > 0 then
        local t1, t2, t3 = 0, 0, 0
        for _, st in ipairs(build.order) do
            local tb = tonumber(st[1]) or 1
            local rk = tonumber(st[3]) or 1
            if tb == 1 then t1 = t1 + rk elseif tb == 2 then t2 = t2 + rk elseif tb == 3 then t3 = t3 + rk end
        end
        if (t1 + t2 + t3) > 0 then
            summary.allocation = string.format("%d/%d/%d (%d/51)", t1, t2, t3, t1 + t2 + t3)
        end
        if type(build.sourceTag) == "string" and build.sourceTag ~= "" then
            summary.sourceTag = build.sourceTag
            summary.sourceLabel = build.sourceTag
        elseif type(build.sourceName) == "string" and build.sourceName ~= "" then
            summary.sourceTag = build.sourceName
            summary.sourceLabel = build.sourceName
        end
    end
    local rotTag = (summary and summary.rotationIndex and summary.rotationTotal)
        and string.format("Spec %d/%d • %s", summary.rotationIndex, summary.rotationTotal, tostring(summary.sourceTag or "WOWENGINE"))
        or "Spec Pre-Load"
    f.title:SetText(string.format("|cff00aeffWOWEngine Full Talent Tree|r -- |cffffd100%s|r", tostring(build.label or "Spec")))
    f.sub:SetText(string.format("%s  |  |cff00ff00%s|r  |  7x4 Live Tree Map (Hover for Blizzard tooltip & Lv milestone)", grpLabel, rotTag))
    if f.sourceBadge and NS.PlanBuilder and NS.PlanBuilder.GetSourceInfo then
        f.sourceBadge:SetSource(NS.PlanBuilder:GetSourceInfo(grp, build))
    end
    if f.guideMetaTxt then
        local stripW = (f.GetWidth and tonumber(f:GetWidth()) or 808) - 48
        FitGuideMetaLine(f.guideMetaTxt, summary, stripW, 10)
        f.guideMetaRec = summary
    end

    -- Gather live talent snapshot FIRST (Classic 3-tab OR WoW Forever C_Traits) so we know exact live spent & maxRanks
    local hasClassic = false
    local tabSnaps = {}
    local totalLiveSpent = 0
    if GetNumTalents and GetTalentInfo then
        for tabIdx = 1, 3 do
            local snap = SnapshotClassicTab(tabIdx)
            if snap then
                tabSnaps[tabIdx] = snap
                hasClassic = true
                totalLiveSpent = totalLiveSpent + (snap.pointsSpent or 0)
            end
        end
    end

    local modernNodes = {}
    local modernConfigID = nil
    local liveBtnIconMap = nil
    if not hasClassic then
        modernNodes = CollectModernTreeSnapshot()
        local parent = TA:GetTalentParentFrame()
        modernConfigID = GetActiveTraitConfigID(parent and parent.TalentsFrame)
        liveBtnIconMap = BuildLiveButtonIconMap()
        for _, n in ipairs(modernNodes) do
            totalLiveSpent = totalLiveSpent + (tonumber(n.curRank) or 0)
        end
    end

    -- Compute Legacy bonus point offset (0 on standard leveling; shifts Lv milestones earlier if Legacy talent points exist)
    local legacyShift = ComputeBonusTalentPointOffset(totalLiveSpent)

    -- Precompute cumulative level milestones for every step in build.order (starting at Level 10, adjusted for Legacy bonus)
    local plannedByTabName = { [1] = {}, [2] = {}, [3] = {} }
    local cumPts = 0
    local prevRankByKey = {}
    for stepIdx, step in ipairs(build.order or {}) do
        local tabIdx = tonumber(step[1]) or 1
        local rawName = tostring(step[2] or "")
        local lowName = string.lower(rawName)
        local wantRank = tonumber(step[3]) or 1
        if plannedByTabName[tabIdx] then
            local maxClamp = wantRank
            if hasClassic and tabSnaps[tabIdx] then
                local mt = MatchClassicTalentByName(tabSnaps[tabIdx], rawName)
                if mt and mt.maxRank then maxClamp = math.min(wantRank, mt.maxRank) end
            elseif #modernNodes > 0 then
                local mn = MatchModernNodeByName(modernNodes, rawName, tabIdx)
                if mn and mn.maxRank then maxClamp = math.min(wantRank, mn.maxRank) end
            end

            local rkKey = tabIdx .. ":" .. lowName
            local prevR = prevRankByKey[rkKey] or 0
            local added = math.max(0, maxClamp - prevR)
            prevRankByKey[rkKey] = prevR + added

            local startLv, endLv = nil, nil
            if added > 0 then
                local sPt = cumPts + 1
                local ePt = cumPts + added
                startLv = math.max(1, (9 + sPt) - legacyShift)
                endLv = math.max(startLv, (9 + ePt) - legacyShift)
                cumPts = ePt
            end

            local existing = plannedByTabName[tabIdx][lowName]
            if not existing then
                plannedByTabName[tabIdx][lowName] = {
                    rank = maxClamp,
                    step = stepIdx,
                    startLv = startLv,
                    endLv = endLv,
                }
            else
                existing.rank = math.max(existing.rank, maxClamp)
                if endLv then existing.endLv = math.max(existing.endLv or endLv, endLv) end
            end
        end
    end

    local function lookupPlanned(tabIdx, talentNames, maxRank)
        local map = plannedByTabName[tabIdx]
        if not map then return 0, nil, nil, nil end
        local list = (type(talentNames) == "table") and talentNames or { talentNames }
        for _, nm in ipairs(list) do
            if type(nm) == "string" and nm ~= "" then
                local low = string.lower(nm)
                local rec = map[low]
                if rec then
                    return math.min(rec.rank, maxRank or rec.rank), rec.step, rec.startLv, rec.endLv
                end
            end
        end
        for _, nm in ipairs(list) do
            if type(nm) == "string" and nm ~= "" then
                local low = string.lower(nm)
                for wantKey, rec in pairs(map) do
                    if string.find(low, wantKey, 1, true) then
                        return math.min(rec.rank, maxRank or rec.rank), rec.step, rec.startLv, rec.endLv
                    end
                end
            end
        end
        return 0, nil, nil, nil
    end

    local splitCounts = { 0, 0, 0 }
    local spentCounts = { 0, 0, 0 }

    -- Grid geometry inside each 254x448 panel (7 rows x 4 cols with room for L10-14 top pills & 5/5 bottom-right badges)
    local function GridXY(row, col)
        local c = math.max(1, math.min(4, tonumber(col) or 1))
        local r = math.max(1, math.min(7, tonumber(row) or 1))
        local cx = 37 + (c - 1) * 60
        local cy = -58 - (r - 1) * 58
        return cx, cy
    end

    if hasClassic then
        for tabIdx = 1, 3 do
            local panel = f.panels[tabIdx]
            local snap = tabSnaps[tabIdx]
            local specName, specIcon, bgFile = GetClassTreeMeta(classToken, tabIdx, GetClassicTabName(tabIdx), snap and snap.bgFile or nil)
            ApplyBlizzardTreeBackground(panel, bgFile)
            panel.hdrIcon:SetTexture(specIcon)

            local slotUsed = 0
            local arrowUsed = 0
            local plannedSum = 0
            local spentSum = snap and snap.pointsSpent or 0

            if snap then
                local posCache = {}
                for _, t in ipairs(snap.talents) do
                    local plannedR, planStep, startLv, endLv = lookupPlanned(tabIdx, t.name, t.maxRank)
                    plannedSum = plannedSum + plannedR

                    local cx, cy = GridXY(t.tier, t.col)
                    posCache[t.tier .. ":" .. t.col] = { x = cx, y = cy, planned = plannedR, cur = t.curRank, max = t.maxRank }

                    slotUsed = slotUsed + 1
                    local btn = AcquirePreviewSlot(panel, slotUsed)
                    btn:ClearAllPoints()
                    btn:SetPoint("CENTER", panel, "TOPLEFT", cx, cy)
                    btn.icon:SetTexture(t.icon or "Interface\\Icons\\INV_Misc_QuestionMark")

                    btn.classicTab = tabIdx
                    btn.classicIndex = t.index
                    btn.spellID = nil
                    btn.talentName = t.name
                    btn.curRank = t.curRank
                    btn.maxRank = t.maxRank
                    btn.plannedRank = plannedR
                    btn.planStep = planStep
                    btn.startLv = startLv
                    btn.endLv = endLv
                    btn.legacyShift = legacyShift
                    btn.gridRow = t.tier
                    btn.gridCol = t.col

                    ApplyPreviewSlotVisuals(btn, t.curRank, t.maxRank, plannedR, FormatLevelTag(startLv, endLv))
                    btn:Show()
                end

                for _, t in ipairs(snap.talents) do
                    local childPos = posCache[t.tier .. ":" .. t.col]
                    if childPos and t.prereqs then
                        for _, pr in ipairs(t.prereqs) do
                            local parPos = posCache[pr.tier .. ":" .. pr.col]
                            if parPos then
                                arrowUsed = arrowUsed + 1
                                local ar, ag, ab, aa = 0.42, 0.48, 0.58, 0.55
                                if childPos.planned > 0 then
                                    if childPos.cur >= childPos.planned then
                                        ar, ag, ab, aa = 0.15, 0.95, 0.25, 0.92
                                    else
                                        ar, ag, ab, aa = 1.0, 0.84, 0.10, 0.92
                                    end
                                elseif childPos.cur > 0 then
                                    ar, ag, ab, aa = 0.15, 0.95, 0.25, 0.85
                                end
                                DrawPreviewPrereqArrow(panel, arrowUsed, parPos.x, parPos.y, childPos.x, childPos.y, ar, ag, ab, aa)
                            end
                        end
                    end
                end
            end

            splitCounts[tabIdx] = plannedSum
            spentCounts[tabIdx] = spentSum
            panel.hdrTxt:SetText("|cffffd100" .. specName .. "|r")
            if build.isCustom then
                panel.hdrPts:SetText(string.format("|cff00ff00%d pts|r", spentSum))
            else
                panel.hdrPts:SetText(string.format("|cff00ff00%d|r/|cffffd100%d|r", spentSum, plannedSum))
            end

            for i = slotUsed + 1, #(panel.slots or {}) do panel.slots[i]:Hide() end
            for i = arrowUsed + 1, #(panel.arrows or {}) do
                panel.arrows[i].line1:Hide()
                panel.arrows[i].line2:Hide()
                panel.arrows[i].head:Hide()
            end
        end
    else
        -- Full Live C_Traits 7x4 Grid across ALL 3 trees (picked AND unpicked, including 0-point trees!)
        local nodesByTree = { [1] = {}, [2] = {}, [3] = {} }
        for _, node in ipairs(modernNodes) do
            local tIdx = tonumber(node.simTreeIdx) or 1
            if tIdx >= 1 and tIdx <= 3 then
                table.insert(nodesByTree[tIdx], node)
            end
        end

        for tabIdx = 1, 3 do
            local panel = f.panels[tabIdx]
            local specName, specIcon, bgFile = GetClassTreeMeta(classToken, tabIdx, nil, nil)
            ApplyBlizzardTreeBackground(panel, bgFile)
            panel.hdrIcon:SetTexture(specIcon)

            local slotUsed = 0
            local arrowUsed = 0
            local plannedSum = 0
            local spentSum = 0
            local treeNodes = nodesByTree[tabIdx] or {}

            if #treeNodes > 0 then
                local posByNodeID = {}
                local occupied = {}

                -- Sort top-to-bottom, left-to-right for deterministic placement
                table.sort(treeNodes, function(a, b)
                    if (a.simTier or 1) ~= (b.simTier or 1) then return (a.simTier or 1) < (b.simTier or 1) end
                    if (a.simCol or 1) ~= (b.simCol or 1) then return (a.simCol or 1) < (b.simCol or 1) end
                    return (a.nodeID or 0) < (b.nodeID or 0)
                end)

                for _, node in ipairs(treeNodes) do
                    local row = math.max(1, math.min(7, tonumber(node.simTier) or 1))
                    local col = math.max(1, math.min(4, tonumber(node.simCol) or 1))
                    -- Guard against rare coordinate collisions by shifting to next open slot in row if occupied
                    local occKey = row .. ":" .. col
                    if occupied[occKey] then
                        for altC = 1, 4 do
                            if not occupied[row .. ":" .. altC] then
                                col = altC
                                occKey = row .. ":" .. col
                                break
                            end
                        end
                    end
                    occupied[occKey] = true

                    local curR = tonumber(node.curRank) or 0
                    local maxR = math.max(1, tonumber(node.maxRank) or 1)
                    spentSum = spentSum + curR

                    local plannedR, planStep, startLv, endLv = lookupPlanned(tabIdx, node.names, maxR)
                    plannedSum = plannedSum + plannedR

                    local cx, cy = GridXY(row, col)
                    if node.nodeID then
                        posByNodeID[node.nodeID] = { x = cx, y = cy, planned = plannedR, cur = curR, max = maxR }
                    end

                    slotUsed = slotUsed + 1
                    local btn = AcquirePreviewSlot(panel, slotUsed)
                    btn:ClearAllPoints()
                    btn:SetPoint("CENTER", panel, "TOPLEFT", cx, cy)

                    local iconTex, sid = ResolveModernNodeIconAndSpell(modernConfigID, node, liveBtnIconMap)
                    btn.icon:SetTexture(iconTex)
                    btn.classicTab = nil
                    btn.classicIndex = nil
                    btn.spellID = sid
                    btn.talentName = (node.names and node.names[1]) or "Talent"
                    btn.curRank = curR
                    btn.maxRank = maxR
                    btn.plannedRank = plannedR
                    btn.planStep = planStep
                    btn.startLv = startLv
                    btn.endLv = endLv
                    btn.legacyShift = legacyShift
                    btn.gridRow = row
                    btn.gridCol = col

                    ApplyPreviewSlotVisuals(btn, curR, maxR, plannedR, FormatLevelTag(startLv, endLv))
                    btn:Show()
                end

                -- Draw prerequisite connector lines from C_Traits nodeInfo.visibleEdges
                for _, node in ipairs(treeNodes) do
                    local parPos = node.nodeID and posByNodeID[node.nodeID] or nil
                    local edges = node.nodeInfo and node.nodeInfo.visibleEdges
                    if parPos and type(edges) == "table" then
                        for _, edge in ipairs(edges) do
                            local targetID = type(edge) == "table" and edge.targetNode or nil
                            local childPos = targetID and posByNodeID[targetID] or nil
                            if childPos then
                                arrowUsed = arrowUsed + 1
                                local ar, ag, ab, aa = 0.42, 0.48, 0.58, 0.55
                                if childPos.planned > 0 then
                                    if childPos.cur >= childPos.planned then
                                        ar, ag, ab, aa = 0.15, 0.95, 0.25, 0.92
                                    else
                                        ar, ag, ab, aa = 1.0, 0.84, 0.10, 0.92
                                    end
                                elseif childPos.cur > 0 then
                                    ar, ag, ab, aa = 0.15, 0.95, 0.25, 0.85
                                end
                                DrawPreviewPrereqArrow(panel, arrowUsed, parPos.x, parPos.y, childPos.x, childPos.y, ar, ag, ab, aa)
                            end
                        end
                    end
                end
            else
                -- Fallback only if C_Traits hasn't initialized yet (e.g., before first talent data load):
                -- render build order steps cleanly so panel is still informative with zero nil errors
                for stepIdx, step in ipairs(build.order or {}) do
                    if step[1] == tabIdx and slotUsed < 28 then
                        local wantName, wantRank = step[2], tonumber(step[3]) or 1
                        local plannedR, pStep, startLv, endLv = lookupPlanned(tabIdx, wantName, wantRank)
                        plannedSum = plannedSum + plannedR

                        slotUsed = slotUsed + 1
                        local col = ((slotUsed - 1) % 4) + 1
                        local row = math.floor((slotUsed - 1) / 4) + 1
                        local cx, cy = GridXY(row, col)

                        local btn = AcquirePreviewSlot(panel, slotUsed)
                        btn:ClearAllPoints()
                        btn:SetPoint("CENTER", panel, "TOPLEFT", cx, cy)
                        btn.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                        btn.classicTab = nil
                        btn.classicIndex = nil
                        btn.spellID = nil
                        btn.talentName = wantName
                        btn.curRank = 0
                        btn.maxRank = wantRank
                        btn.plannedRank = plannedR
                        btn.planStep = pStep or stepIdx
                        btn.startLv = startLv
                        btn.endLv = endLv
                        btn.legacyShift = legacyShift
                        btn.gridRow = row
                        btn.gridCol = col

                        ApplyPreviewSlotVisuals(btn, 0, wantRank, plannedR, FormatLevelTag(startLv, endLv))
                        btn:Show()
                    end
                end
            end

            splitCounts[tabIdx] = plannedSum
            spentCounts[tabIdx] = spentSum
            panel.hdrTxt:SetText("|cffffd100" .. specName .. "|r")
            if build.isCustom then
                panel.hdrPts:SetText(string.format("|cff00ff00%d pts|r", spentSum))
            else
                panel.hdrPts:SetText(string.format("|cff00ff00%d|r/|cffffd100%d|r", spentSum, plannedSum))
            end

            for i = slotUsed + 1, #(panel.slots or {}) do panel.slots[i]:Hide() end
            for i = arrowUsed + 1, #(panel.arrows or {}) do
                panel.arrows[i].line1:Hide()
                panel.arrows[i].line2:Hide()
                panel.arrows[i].head:Hide()
            end
        end
    end

    if build.isCustom then
        f.splitTxt:SetText(string.format("|cff00aeffCustom Spec|r — Live Spent: |cff00ff00%d / %d / %d|r  (Edit custom spec/source in |cffffd100/he plan|r)",
            spentCounts[1], spentCounts[2], spentCounts[3]))
    else
        f.splitTxt:SetText(string.format("Spent |cff00ff00%d/%d/%d|r  |  Plan |cffffd100%d/%d/%d|r  (Green=Learned | Gold=Planned | Dim=Unpicked)",
            spentCounts[1], spentCounts[2], spentCounts[3], splitCounts[1], splitCounts[2], splitCounts[3]))
    end
end

function TA:OpenFullTreePreview(buildOverride, groupOverride)
    if not TA.fullTreeFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineFullTreeFrame", UIParent, template)
        f:SetSize(808, 578)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

        if f.SetBackdrop then
            pcall(function()
                f:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 14,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 },
                })
                f:SetBackdropColor(0.04, 0.09, 0.19, 0.98)
                f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        end

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineFullTreeFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        SetColorTexSafe(headerBg, 0.06, 0.16, 0.34, 0.96)

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local sourceBadge = nil
        if NS.PlanBuilder and NS.PlanBuilder.CreateSourceBadge then
            sourceBadge = NS.PlanBuilder:CreateSourceBadge(f, false)
            sourceBadge:SetPoint("RIGHT", closeBtn, "LEFT", -8, -1)
        end
        f.sourceBadge = sourceBadge

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -10)
        if sourceBadge then
            title:SetPoint("RIGHT", sourceBadge, "LEFT", -10, 0)
        else
            title:SetPoint("RIGHT", closeBtn, "LEFT", -10, 0)
        end
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        f.title = title

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, { kind = "window", headerBg = headerBg, headerHeight = 46, closeBtn = closeBtn, titleFS = title, bodyFS = sub })
        end
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        if sourceBadge then
            sub:SetPoint("RIGHT", sourceBadge, "LEFT", -10, 0)
        else
            sub:SetPoint("RIGHT", closeBtn, "LEFT", -10, 0)
        end
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        f.sub = sub

        -- Master Guide Index Ribbon (Source Tag, 51/51 Allocation, Roster Slot & Exact PDF Filename in THICKOUTLINE)
        local guideStrip = CreateFrame("Frame", nil, f, template)
        guideStrip:SetPoint("TOPLEFT", 14, -54)
        guideStrip:SetPoint("TOPRIGHT", -14, -54)
        guideStrip:SetHeight(22)
        if guideStrip.SetBackdrop then
            pcall(function()
                guideStrip:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                guideStrip:SetBackdropColor(0.03, 0.08, 0.18, 0.96)
                guideStrip:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.75)
            end)
        end
        guideStrip:EnableMouse(true)
        guideStrip:SetScript("OnEnter", function(self)
            local rec = f.guideMetaRec
            if not GameTooltip or not rec then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            local gi = NS.GuideIndex
            local srcLbl = (gi and gi.GetSourceLabel) and gi:GetSourceLabel(rec.sourceKey) or tostring(rec.sourceLabel or "CUSTOM")
            GameTooltip:AddLine("Master Guide Index (Patch " .. tostring(rec.patch or "1.60.1.71139") .. ")", 1.0, 0.85, 0.1)
            GameTooltip:AddLine("Source: " .. srcLbl, 0.35, 0.78, 1.0)
            GameTooltip:AddLine("Allocation: " .. tostring(rec.allocation or "51/51"), 1.0, 0.85, 0.1)
            GameTooltip:AddLine("Talent Order Bracket: " .. tostring(rec.bracketLabel or "Lv 10-60"), 0.55, 0.85, 1.0)
            if rec.slot and rec.slot ~= "" then
                GameTooltip:AddLine("Roster Slot: " .. tostring(rec.slot), 0.2, 1.0, 0.4)
            end
            if rec.updated and rec.updated ~= "" then
                GameTooltip:AddLine("Updated: " .. tostring(rec.updated), 0.65, 0.9, 1.0)
            end
            if rec.notes and rec.notes ~= "" then
                GameTooltip:AddLine(tostring(rec.notes), 0.85, 0.95, 0.85, true)
            end
            GameTooltip:AddLine("Companion PDF: " .. tostring(rec.pdf or ""), 0.9, 0.9, 0.9, true)
            if gi and gi.TOTAL_GUIDES then
                GameTooltip:AddLine(string.format("Indexed %d Master Repository guides.", gi.TOTAL_GUIDES), 0.65, 0.65, 0.65)
            end
            GameTooltip:Show()
        end)
        guideStrip:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        local guideMetaTxt = guideStrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        local gmFont = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        pcall(guideMetaTxt.SetFont, guideMetaTxt, gmFont, 10, "THICKOUTLINE")
        guideMetaTxt:SetPoint("LEFT", guideStrip, "LEFT", 8, 0)
        guideMetaTxt:SetPoint("RIGHT", guideStrip, "RIGHT", -8, 0)
        guideMetaTxt:SetJustifyH("LEFT")
        if guideMetaTxt.SetWordWrap then guideMetaTxt:SetWordWrap(false) end
        f.guideMetaTxt = guideMetaTxt

        -- 3 Side-by-Side Official Blizzard 7x4 Talent Tree Panels
        f.panels = {}
        for tabIdx = 1, 3 do
            local panel = CreateFrame("Frame", nil, f, template)
            panel:SetSize(254, 448)
            panel:SetPoint("TOPLEFT", 14 + (tabIdx - 1) * 263, -80)
            if panel.SetBackdrop then
                pcall(function()
                    panel:SetBackdrop({
                        edgeFile = "Interface\\Buttons\\WHITE8x8",
                        edgeSize = 1,
                    })
                    panel:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.85)
                end)
            end

            -- Solid Blizzard dark-navy base behind background art (fallback if art unavailable)
            local bgBase = panel:CreateTexture(nil, "BACKGROUND", nil, -2)
            bgBase:SetPoint("TOPLEFT", 1, -26)
            bgBase:SetPoint("BOTTOMRIGHT", -1, 1)
            SetColorTexSafe(bgBase, 0.04, 0.08, 0.16, 0.96)
            panel.bgBase = bgBase

            -- 4-quadrant Blizzard talent tree background art
            local tl = panel:CreateTexture(nil, "BACKGROUND", nil, 0)
            tl:SetPoint("TOPLEFT", 1, -26)
            tl:SetSize(200, 266)
            local tr = panel:CreateTexture(nil, "BACKGROUND", nil, 0)
            tr:SetPoint("TOPLEFT", tl, "TOPRIGHT", 0, 0)
            tr:SetPoint("TOPRIGHT", -1, -26)
            tr:SetHeight(266)
            local bl = panel:CreateTexture(nil, "BACKGROUND", nil, 0)
            bl:SetPoint("TOPLEFT", tl, "BOTTOMLEFT", 0, 0)
            bl:SetPoint("BOTTOMLEFT", 1, 1)
            bl:SetWidth(200)
            local br = panel:CreateTexture(nil, "BACKGROUND", nil, 0)
            br:SetPoint("TOPLEFT", bl, "TOPRIGHT", 0, 0)
            br:SetPoint("BOTTOMRIGHT", -1, 1)
            panel.bgQuads = { tl = tl, tr = tr, bl = bl, br = br }

            -- Dark readability veil over background art so icons, pills & arrows pop cleanly
            local veil = panel:CreateTexture(nil, "BORDER")
            SetColorTexSafe(veil, 0.02, 0.05, 0.11, 0.44)
            veil:SetPoint("TOPLEFT", 1, -26)
            veil:SetPoint("BOTTOMRIGHT", -1, 1)

            local hdrBar = panel:CreateTexture(nil, "ARTWORK")
            SetColorTexSafe(hdrBar, 0.06, 0.16, 0.34, 0.96)
            hdrBar:SetPoint("TOPLEFT", 1, -1)
            hdrBar:SetPoint("TOPRIGHT", -1, -1)
            hdrBar:SetHeight(25)

            local hdrIcon = panel:CreateTexture(nil, "OVERLAY")
            hdrIcon:SetSize(18, 18)
            hdrIcon:SetPoint("LEFT", hdrBar, "LEFT", 6, 0)
            hdrIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            panel.hdrIcon = hdrIcon

            local hdrPts = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            hdrPts:SetPoint("RIGHT", hdrBar, "RIGHT", -8, 0)
            hdrPts:SetJustifyH("RIGHT")
            panel.hdrPts = hdrPts

            local hdrTxt = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            hdrTxt:SetPoint("LEFT", hdrIcon, "RIGHT", 6, 0)
            hdrTxt:SetPoint("RIGHT", hdrPts, "LEFT", -6, 0)
            hdrTxt:SetJustifyH("LEFT")
            if hdrTxt.SetWordWrap then hdrTxt:SetWordWrap(false) end
            panel.hdrTxt = hdrTxt

            f.panels[tabIdx] = panel
        end

        -- Footer Controls: [<] [Switch Spec] [>] + Split Summary + Close
        local prevSpecBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        prevSpecBtn:SetSize(24, 24)
        prevSpecBtn:SetPoint("BOTTOMLEFT", 14, 12)
        prevSpecBtn:SetText("<")
        prevSpecBtn:SetScript("OnClick", function() TA:CycleBuild(-1, TA.fullTreeGroup) end)

        local swSpecBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        swSpecBtn:SetSize(96, 24)
        swSpecBtn:SetPoint("LEFT", prevSpecBtn, "RIGHT", 2, 0)
        swSpecBtn:SetText("Switch Spec")
        swSpecBtn:SetScript("OnClick", function() TA:CycleBuild(1, TA.fullTreeGroup) end)

        local nextSpecBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        nextSpecBtn:SetSize(24, 24)
        nextSpecBtn:SetPoint("LEFT", swSpecBtn, "RIGHT", 2, 0)
        nextSpecBtn:SetText(">")
        nextSpecBtn:SetScript("OnClick", function() TA:CycleBuild(1, TA.fullTreeGroup) end)

        local splitTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        splitTxt:SetPoint("LEFT", nextSpecBtn, "RIGHT", 14, 0)
        splitTxt:SetJustifyH("LEFT")
        if splitTxt.SetWordWrap then splitTxt:SetWordWrap(false) end
        f.splitTxt = splitTxt

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        closeFoot:SetText("Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local guideFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        guideFoot:SetSize(92, 24)
        guideFoot:SetPoint("RIGHT", closeFoot, "LEFT", -8, 0)
        guideFoot:SetText("Spec Guide")
        guideFoot:SetScript("OnClick", function()
            if NS.GuideReferenceUI and NS.GuideReferenceUI.Show then
                pcall(function() NS.GuideReferenceUI:Show(TA:GetSelectedBuild(TA.fullTreeGroup)) end)
            end
        end)
        splitTxt:SetPoint("RIGHT", guideFoot, "LEFT", -10, 0)

        TA.fullTreeFrame = f
    end

    TA:RefreshFullTreePreview(buildOverride, groupOverride)
    TA.fullTreeFrame:Show()
    TA.fullTreeFrame:Raise()
end

function TA:EnsureTalentBar()
    local parent = TA:GetTalentParentFrame()
    if not parent then return nil end

    if not TA.bar then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local bar = CreateFrame("Frame", "WOWEngineTalentBar", parent, template)
        bar:SetSize(620, 74)
        bar:SetClampedToScreen(true)
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(bar, { kind = "hud" })
        elseif bar.SetBackdrop then
            pcall(function()
                bar:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 12,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 },
                })
                bar:SetBackdropColor(0.04, 0.09, 0.19, 0.96)
                bar:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        end

        -- Row 1 Right-Side Action Buttons (anchored right-to-left with explicit padding so nothing overlaps)
        local guideBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        guideBtn:SetSize(80, 22)
        guideBtn:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -6)
        guideBtn:SetText("Spec Guide")
        guideBtn:SetScript("OnClick", function()
            if NS.GuideReferenceUI and NS.GuideReferenceUI.Toggle then
                pcall(function() NS.GuideReferenceUI:Toggle() end)
            end
        end)
        bar.guideBtn = guideBtn

        local capsBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        capsBtn:SetSize(76, 22)
        capsBtn:SetPoint("RIGHT", guideBtn, "LEFT", -6, 0)
        capsBtn:SetText("Stat Caps")
        capsBtn:SetScript("OnClick", function()
            if NS.StatCapsUI and NS.StatCapsUI.Toggle then NS.StatCapsUI:Toggle() end
        end)
        bar.capsBtn = capsBtn

        local fullTreeBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        fullTreeBtn:SetSize(96, 22)
        fullTreeBtn:SetPoint("RIGHT", capsBtn, "LEFT", -6, 0)
        fullTreeBtn:SetText("View Full Tree")
        fullTreeBtn:SetScript("OnClick", function()
            pcall(function()
                local activeGrp = TA:GetActiveSpecGroup()
                local activeBuild = TA:GetSelectedBuild(activeGrp)
                TA:OpenFullTreePreview(activeBuild, activeGrp)
            end)
        end)
        bar.fullTreeBtn = fullTreeBtn

        -- Row 1 Left-Side Spec Selector: [<] [Spec Title bounded cleanly inside] [>] clear of View Full Tree
        local specPrevBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        specPrevBtn:SetSize(22, 22)
        specPrevBtn:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, -6)
        specPrevBtn:SetText("<")
        specPrevBtn:SetScript("OnClick", function() TA:CycleBuild(-1) end)
        bar.specPrevBtn = specPrevBtn

        local specNextBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        specNextBtn:SetSize(22, 22)
        specNextBtn:SetPoint("RIGHT", fullTreeBtn, "LEFT", -10, 0)
        specNextBtn:SetText(">")
        specNextBtn:SetScript("OnClick", function() TA:CycleBuild(1) end)
        bar.specNextBtn = specNextBtn

        local specBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
        specBtn:SetHeight(22)
        specBtn:SetPoint("LEFT", specPrevBtn, "RIGHT", 3, 0)
        specBtn:SetPoint("RIGHT", specNextBtn, "LEFT", -3, 0)
        specBtn:SetScript("OnClick", function() TA:CycleBuild(1) end)
        bar.specBtn = specBtn

        -- Row 2: Next Pick on Left + Clickable Top-Right Source Badge cleanly separated below Spec Guide
        local nextTxt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nextTxt:SetPoint("TOPLEFT", bar, "TOPLEFT", 10, -34)
        nextTxt:SetJustifyH("LEFT")
        if nextTxt.SetWordWrap then nextTxt:SetWordWrap(false) end
        if nextTxt.SetMaxLines then nextTxt:SetMaxLines(1) end
        bar.nextTxt = nextTxt

        if NS.PlanBuilder and NS.PlanBuilder.CreateSourceBadge then
            local barSrcBadge = NS.PlanBuilder:CreateSourceBadge(bar, true)
            barSrcBadge:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -32)
            nextTxt:SetPoint("RIGHT", barSrcBadge, "LEFT", -10, 0)
            bar.sourceBadge = barSrcBadge
        else
            nextTxt:SetPoint("RIGHT", bar, "RIGHT", -10, 0)
        end

        -- Row 3: Master Guide Index Strip with explicit left/right padding inside panel bounds
        local barDivider = bar:CreateTexture(nil, "ARTWORK")
        SetColorTexSafe(barDivider, 0.95, 0.78, 0.18, 0.45)
        barDivider:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 21)
        barDivider:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -8, 21)
        barDivider:SetHeight(1)

        local barGuideBtn = CreateFrame("Button", nil, bar)
        barGuideBtn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 4)
        barGuideBtn:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -8, 4)
        barGuideBtn:SetHeight(16)
        barGuideBtn:SetScript("OnEnter", function(self)
            local rec = bar.guideMetaRec
            if not GameTooltip or not rec then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            local gi = NS.GuideIndex
            local srcLbl = (gi and gi.GetSourceLabel) and gi:GetSourceLabel(rec.sourceKey) or tostring(rec.sourceLabel or "CUSTOM")
            GameTooltip:AddLine("Master Guide Index (Patch " .. tostring(rec.patch or "1.60.1.71139") .. ")", 1.0, 0.85, 0.1)
            GameTooltip:AddLine("Source: " .. srcLbl, 0.35, 0.78, 1.0)
            GameTooltip:AddLine("Allocation: " .. tostring(rec.allocation or "51/51"), 1.0, 0.85, 0.1)
            GameTooltip:AddLine("Talent Order Bracket: " .. tostring(rec.bracketLabel or "Lv 10-60"), 0.55, 0.85, 1.0)
            if rec.slot and rec.slot ~= "" then
                GameTooltip:AddLine("Roster Slot: " .. tostring(rec.slot), 0.2, 1.0, 0.4)
            end
            if rec.updated and rec.updated ~= "" then
                GameTooltip:AddLine("Updated: " .. tostring(rec.updated), 0.65, 0.9, 1.0)
            end
            if rec.notes and rec.notes ~= "" then
                GameTooltip:AddLine(tostring(rec.notes), 0.85, 0.95, 0.85, true)
            end
            GameTooltip:AddLine("Companion PDF: " .. tostring(rec.pdf or ""), 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        barGuideBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        barGuideBtn:SetScript("OnClick", function()
            if NS.GuideReferenceUI and NS.GuideReferenceUI.Toggle then
                pcall(function() NS.GuideReferenceUI:Toggle() end)
            end
        end)

        local guideInfoTxt = barGuideBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        local gFont = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        pcall(guideInfoTxt.SetFont, guideInfoTxt, gFont, 9, "THICKOUTLINE")
        guideInfoTxt:SetPoint("LEFT", barGuideBtn, "LEFT", 4, 0)
        guideInfoTxt:SetPoint("RIGHT", barGuideBtn, "RIGHT", -4, 0)
        guideInfoTxt:SetJustifyH("LEFT")
        if guideInfoTxt.SetWordWrap then guideInfoTxt:SetWordWrap(false) end
        if guideInfoTxt.SetMaxLines then guideInfoTxt:SetMaxLines(1) end
        bar.guideInfoTxt = guideInfoTxt

        TA.bar = bar
    end

    AnchorTalentBar(TA.bar, parent)
    return TA.bar
end

local function IsButtonVisible(btn)
    if not btn or not btn:IsShown() then return false end
    if btn.IsVisible and not btn:IsVisible() then return false end
    return true
end

local function FindRecommendedTalentButton(parent, nextPick)
    if not parent or not nextPick then return nil, nil end

    -- Modern PlayerSpellsFrame / ClassTalentFrame TalentsFrame nodes/buttons
    local talentsFrame = parent.TalentsFrame
    if talentsFrame then
        if not talentsFrame:IsShown() then
            return nil, nil
        end

        if nextPick.nodeID then
            if talentsFrame.GetTalentButtonByNodeID then
                local okB, btn = pcall(talentsFrame.GetTalentButtonByNodeID, talentsFrame, nextPick.nodeID)
                if okB and IsButtonVisible(btn) then
                    return btn, talentsFrame
                end
            end
            if type(talentsFrame.nodeIDToButton) == "table" then
                local btn = talentsFrame.nodeIDToButton[nextPick.nodeID]
                if IsButtonVisible(btn) then
                    return btn, talentsFrame
                end
            end
        end

        local wantLower = nextPick.name and string.lower(nextPick.name)
        local partialMatch = nil
        for _, btn in ipairs(CollectModernTalentButtons(talentsFrame)) do
            if IsButtonVisible(btn) then
                local names, btnNodeID = GetButtonTalentMeta(btn, talentsFrame)
                if nextPick.nodeID and btnNodeID and btnNodeID == nextPick.nodeID then
                    return btn, talentsFrame
                end
                if wantLower and names then
                    for _, n in ipairs(names) do
                        local low = string.lower(n)
                        if low == wantLower then
                            return btn, talentsFrame
                        elseif not partialMatch and string.find(low, wantLower, 1, true) then
                            partialMatch = btn
                        end
                    end
                end
            end
        end
        if partialMatch then
            return partialMatch, talentsFrame
        end

        -- Fallback if a hybrid client renders Classic talent buttons inside TalentsFrame
        if nextPick.index then
            local classicBtn = _G["PlayerTalentFrameTalent" .. nextPick.index]
                or _G["TalentFrameTalent" .. nextPick.index]
            if IsButtonVisible(classicBtn) then
                return classicBtn, talentsFrame
            end
        end
        return nil, nil
    end

    -- Classic PlayerTalentFrame / TalentFrame tab & button lookup
    local activeTab = (PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(parent)) or parent.selectedTab or 1
    if nextPick.tab and activeTab ~= nextPick.tab then
        return nil, nil
    end
    if nextPick.index then
        local btn = _G["PlayerTalentFrameTalent" .. nextPick.index]
            or _G["TalentFrameTalent" .. nextPick.index]
            or parent["Talent" .. nextPick.index]
        if IsButtonVisible(btn) then
            return btn, parent
        end
    end
    return nil, nil
end

function TA:ScheduleHighlightRefresh()
    if not (C_Timer and C_Timer.After) then return end
    if TA.refreshPending then return end
    TA.refreshPending = true
    C_Timer.After(0.05, function()
        TA.refreshPending = false
        pcall(function() TA:UpdateTalentHighlight() end)
    end)
end

function TA:UpdateTalentHighlight()
    local nextPick, build = TA:FindNextRecommendedTalent()
    TA.currentNextPick = nextPick

    if TA.fullTreeFrame and TA.fullTreeFrame:IsShown() then
        pcall(function() TA:RefreshFullTreePreview() end)
    end

    local bar = TA:EnsureTalentBar()
    if bar then
        local activeGrp = TA:GetActiveSpecGroup()
        local summary = TA:GetActiveGuideSummary(build, activeGrp)
        local rotLabel = (type(build) == "table" and build.label) or "Select Pre-Load"
        if summary and summary.rotationIndex and summary.rotationTotal then
            local shortSrc = tostring(summary.sourceTag or summary.sourceLabel or "WOWENGINE")
            rotLabel = string.format("Spec %d/%d • %s — %s", summary.rotationIndex, summary.rotationTotal, shortSrc, rotLabel)
        end
        FitBarSpecButtonText(bar.specBtn, rotLabel, 8)
        if bar.sourceBadge and NS.PlanBuilder and NS.PlanBuilder.GetSourceInfo then
            bar.sourceBadge:SetSource(NS.PlanBuilder:GetSourceInfo(activeGrp, build))
        end
        if bar.guideInfoTxt then
            local metaMaxW = math.max(200, ((bar.GetWidth and tonumber(bar:GetWidth())) or 620) - 28)
            FitGuideMetaLine(bar.guideInfoTxt, summary, metaMaxW, 9)
            bar.guideMetaRec = summary
        end
        local hasOrderSteps = (type(build) == "table" and type(build.order) == "table" and #build.order > 0)
        if type(build) == "table" and build.isCustom then
            bar.nextTxt:SetText("|cff00aeffCustom Spec:|r Spend points freely (edit in |cffffd100/he plan|r)")
        elseif not hasOrderSteps then
            bar.nextTxt:SetText(string.format("|cff00aeff%s:|r |cffffd100%s|r (%s) — see |cffffd100Spec Guide|r / PDF",
                tostring(summary and summary.sourceTag or "Guide"),
                tostring(summary and summary.allocation or "51/51"),
                tostring(summary and summary.bracketLabel or "Lv 10-60")))
        elseif nextPick then
            if nextPick.source == "modern" then
                bar.nextTxt:SetText(string.format("|cffffd100Next Pick:|r |cff00ff00%s|r (%d/%d)",
                    nextPick.name, nextPick.curRank, nextPick.targetRank))
            else
                bar.nextTxt:SetText(string.format("|cffffd100Next Pick (Tab %d):|r |cff00ff00%s|r (%d/%d)",
                    nextPick.tab, nextPick.name, nextPick.curRank, nextPick.targetRank))
            end
        else
            bar.nextTxt:SetText("|cff00ff00Pre-load core talents complete!|r")
        end
    end

    local glow = EnsureGoldBorder()
    local parent = TA:GetTalentParentFrame()
    if not parent or not parent:IsShown() or not nextPick then
        glow:Hide()
        return
    end

    local btn, host = FindRecommendedTalentButton(parent, nextPick)
    if btn then
        local targetHost = host or parent
        if glow:GetParent() ~= targetHost then
            glow:SetParent(targetHost)
        end
        local strata = (btn.GetFrameStrata and btn:GetFrameStrata()) or "HIGH"
        glow:SetFrameStrata(strata)
        local btnLevel = (btn.GetFrameLevel and btn:GetFrameLevel()) or 10
        local highlightLevel = btnLevel + 10
        glow:SetFrameLevel(highlightLevel)
        if glow.badgePill then
            glow.badgePill:SetFrameStrata(strata)
            glow.badgePill:SetFrameLevel(highlightLevel + 2)
        end
        glow:ClearAllPoints()
        glow:SetPoint("TOPLEFT", btn, "TOPLEFT", -3, 3)
        glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 3, -3)
        glow:Show()
        glow:Raise()
    else
        glow:Hide()
    end
end

function TA:HookTalentFrame()
    local parent = TA:GetTalentParentFrame()
    if not parent then return end

    if not TA.hookedFrames[parent] then
        TA.hookedFrames[parent] = true
        parent:HookScript("OnShow", function()
            pcall(function()
                TA:HookTalentFrame()
                TA:EnsureTalentBar()
                TA:UpdateTalentHighlight()
                TA:ScheduleHighlightRefresh()
            end)
        end)
        parent:HookScript("OnHide", function()
            if TA.glowFrame then TA.glowFrame:Hide() end
        end)
        if hooksecurefunc and type(parent.SetTab) == "function" and not TA.hookedFuncs["parent_SetTab"] then
            TA.hookedFuncs["parent_SetTab"] = true
            hooksecurefunc(parent, "SetTab", function()
                pcall(function()
                    TA:HookTalentFrame()
                    TA:UpdateTalentHighlight()
                    TA:ScheduleHighlightRefresh()
                end)
            end)
        end
    end

    local talentsFrame = parent.TalentsFrame
    if talentsFrame and not TA.hookedFrames[talentsFrame] then
        TA.hookedFrames[talentsFrame] = true
        talentsFrame:HookScript("OnShow", function()
            pcall(function()
                TA:EnsureTalentBar()
                TA:UpdateTalentHighlight()
                TA:ScheduleHighlightRefresh()
            end)
        end)
        talentsFrame:HookScript("OnHide", function()
            if TA.glowFrame then TA.glowFrame:Hide() end
        end)
        if hooksecurefunc then
            if type(talentsFrame.LoadTalentTreeInternal) == "function" and not TA.hookedFuncs["LoadTalentTreeInternal"] then
                TA.hookedFuncs["LoadTalentTreeInternal"] = true
                hooksecurefunc(talentsFrame, "LoadTalentTreeInternal", function()
                    pcall(function() TA:ScheduleHighlightRefresh() end)
                end)
            end
            if type(talentsFrame.UpdateAllButtons) == "function" and not TA.hookedFuncs["UpdateAllButtons"] then
                TA.hookedFuncs["UpdateAllButtons"] = true
                hooksecurefunc(talentsFrame, "UpdateAllButtons", function()
                    pcall(function() TA:ScheduleHighlightRefresh() end)
                end)
            end
        end
    end

    if hooksecurefunc then
        if _G.PlayerTalentFrame_Update and not TA.hookedFuncs["PlayerTalentFrame_Update"] then
            TA.hookedFuncs["PlayerTalentFrame_Update"] = true
            hooksecurefunc("PlayerTalentFrame_Update", function()
                pcall(function() TA:UpdateTalentHighlight() end)
            end)
        end
        if _G.TalentFrame_Update and not TA.hookedFuncs["TalentFrame_Update"] then
            TA.hookedFuncs["TalentFrame_Update"] = true
            hooksecurefunc("TalentFrame_Update", function()
                pcall(function() TA:UpdateTalentHighlight() end)
            end)
        end
    end

    if parent:IsShown() then
        TA:EnsureTalentBar()
        TA:UpdateTalentHighlight()
        TA:ScheduleHighlightRefresh()
    end
end

function TA:PrintNextPick()
    local nextPick, build = TA:FindNextRecommendedTalent()
    local summary = TA:GetActiveGuideSummary(build)
    local rotPrefix = (summary and summary.rotationIndex and summary.rotationTotal)
        and string.format("Spec %d/%d • %s — ", summary.rotationIndex, summary.rotationTotal, tostring(summary.sourceTag or "WOWENGINE"))
        or ""
    NS:Print("Active Spec Pre-Load: |cff00aeff" .. rotPrefix .. "|r|cffffd100" .. (build and build.label or "?") .. "|r")
    if summary then
        local slotTxt = (summary.slot and summary.slot ~= "") and (" | Slot " .. tostring(summary.slot)) or ""
        NS:Print(string.format("  Guide Index: %s[%s]|r | |cffffd100%s|r | |cff88ccff%s|r%s",
            summary.sourceColor or "|cff00aeff", tostring(summary.sourceTag or summary.sourceLabel or "WOWENGINE"),
            tostring(summary.allocation or "51/51"), tostring(summary.bracketLabel or "Lv 10-60"), slotTxt))
        if summary.pdfFile and summary.pdfFile ~= "" then
            NS:Print("  Companion PDF: |cffd8e4f5" .. tostring(summary.pdfFile) .. "|r")
        end
    end
    if nextPick then
        if nextPick.source == "modern" then
            NS:Print(string.format("  Next Recommended Talent: |cff00ff00%s|r (Rank %d/%d)",
                nextPick.name, nextPick.curRank, nextPick.targetRank))
        else
            NS:Print(string.format("  Next Recommended Talent: |cff00ff00%s|r (Tab %d | Rank %d/%d)",
                nextPick.name, nextPick.tab, nextPick.curRank, nextPick.targetRank))
        end
    else
        NS:Print("  Open your Talent Tree (N) to view the docked pre-load bar & gold border highlight.")
    end
end

local taEvents = CreateFrame("Frame")
taEvents:RegisterEvent("ADDON_LOADED")
taEvents:RegisterEvent("PLAYER_LOGIN")
pcall(taEvents.RegisterEvent, taEvents, "CHARACTER_POINTS_CHANGED")
pcall(taEvents.RegisterEvent, taEvents, "PLAYER_LEVEL_UP")
pcall(taEvents.RegisterEvent, taEvents, "PLAYER_TALENT_UPDATE")
pcall(taEvents.RegisterEvent, taEvents, "TRAIT_CONFIG_UPDATED")
pcall(taEvents.RegisterEvent, taEvents, "ACTIVE_TALENT_GROUP_CHANGED")
taEvents:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == "Blizzard_PlayerSpells" or arg1 == "Blizzard_TalentUI" or arg1 == "Blizzard_ClassTalentUI" or arg1 == addonName then
            pcall(function() TA:HookTalentFrame() end)
        end
    elseif event == "PLAYER_LOGIN" then
        if _G.PlayerSpellsFrame or TA:GetTalentParentFrame() then
            pcall(function() TA:HookTalentFrame() end)
        end
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" then
        TA.fullTreeGroup = TA:GetActiveSpecGroup()
        pcall(function() TA:UpdateTalentHighlight() end)
        if NS.StatCapsUI and NS.StatCapsUI.Refresh then
            pcall(function() NS.StatCapsUI:Refresh() end)
        end
    else
        pcall(function() TA:UpdateTalentHighlight() end)
    end
end)
