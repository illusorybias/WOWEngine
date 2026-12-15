local addonName, NS = ...
NS.GuideReferenceData = {}
local GD = NS.GuideReferenceData

-- Compact WoW Forever (Interface 16001) per-spec reference sheets.
-- All macros are 100% Blizzard TOS-compliant native slash commands only (zero /run or /script).
GD.SPECS = {
    -- ===================== PALADIN =====================
    prot_pve = {
        summary = "Dungeon & Raid Paladin Tank built around Holy Shield uptime, 1-hour Oath of Light, Shieldsworn mitigation, and high Spell Power threat scaling via Consecration and Improved Righteous Fury.",
        tierNotes = "Rush Protection Row 1-3 (Redoubt 5 -> Divine Intellect 5 -> Precision 3 -> Sacred Duty 2 -> Toughness 5 -> Templar's Bulwark) before taking Improved Righteous Fury & Anticipation in Row 4. Unlock Holy Shield (Row 5) and Shieldsworn (Row 7) before finishing Retribution Row 1-2 (Benediction 5, Deflection 5, Improved Judgement 2).",
        statNotes = "Defense Cap: 440 (Lv 63 Raid Boss crit immunity). Melee/Judgement Hit: 5% PvP / 6% Dungeon / 9% Raid Boss (6% gear with Precision 3/3; Judgement uses Ranged Hit). Expertise: 6.5%. Dec 2026: Judgement of Command no longer triggers weapon enchants or chance-on-hit effects; Oath of Light lasts 1 hour.",
        gearNotes = "Fast 1H Spell Power weapon (1.5-1.8 speed) + highest-Armor/Block Shield. Prioritize Defense/Stamina plate, Spell Power rings/trinkets (Don Julio's & Don Rodrigo's are Unique-Equipped together), and Mithril Shield Spike or Block Value shield enchants.",
        macros = {
            {
                title = "Pull & Seal Opener",
                body = "#showtooltip Judgement\n/startattack\n/cast Judgement",
            },
            {
                title = "Holy Shield + Attack",
                body = "#showtooltip Holy Shield\n/startattack\n/cast Holy Shield",
            },
            {
                title = "Emergency Bubble Cancel",
                body = "#showtooltip Divine Shield\n/stopcasting\n/cast Divine Shield",
            },
        },
    },
    ret_lvl = {
        summary = "Fast solo & dungeon 2H Retribution spec featuring Seal of Command bursts, 1-hour Oath of Light, Libram of Law (+4% JoC), Sacred Arbiter scaling, and Unsealed Wrath at 31 points.",
        tierNotes = "Spend 10 pts in Retribution Row 1 (Benediction 5, Deflection 5) -> Row 2 (Improved Judgement 2, Conviction 3) -> Row 3 Seal of Command immediately at Lv20. Push through 2H Spec, Vengeance, Repentance, and Unsealed Wrath (31 pts), then pick up Holy Divine Strength 5 / Spiritual Focus 5 and Protection Redoubt 5 / Precision 3.",
        statNotes = "Melee/Judgement Hit Cap: 5% PvP / 6% Dungeon / 9% Raid Boss (6% gear with Precision 3/3; Judgement rolls on Ranged Hit). Expertise Soft Cap: 6.5%. Dec 2026 Rule: Judgement of Command no longer triggers weapon enchants or chance-on-hit effects; Oath of Light is now 1-hour.",
        gearNotes = "Slowest, highest top-end 2H Sword/Mace/Axe (3.3+ speed for Seal of Command) + Libram of Law (+4% Judgement of Command). Note: JoC no longer procs weapon enchants/on-hit effects, so evaluate Crusader/AP strictly on melee swings. Don Julio's + Don Rodrigo's are Unique-Equipped together.",
        macros = {
            {
                title = "Start Attack + Judgement",
                body = "#showtooltip Judgement\n/startattack\n/cast Judgement",
            },
            {
                title = "Mouseover Cleanse",
                body = "#showtooltip Cleanse\n/cast [@mouseover,help,nodead][help,nodead][@player] Cleanse",
            },
            {
                title = "Mouseover Blessing of Freedom",
                body = "#showtooltip Blessing of Freedom\n/cast [@mouseover,help,nodead][help,nodead][@player] Blessing of Freedom",
            },
        },
    },
    pal_holy_pve = {
        summary = "Lv 60 Holy Paladin Raid Healer (31/20/0 — Dec 2, 2026) built around Illumination crit mana return, 1-hour Oath of Light, Holy Shock instant saves, Divine Favor, and Protection durability.",
        tierNotes = "Holy 31 pts: Divine Strength 5, Spiritual Focus 5 -> Improved Seals 2, Healing Light 3 -> Illumination 5, Divine Favor -> Imp. Blessing of Wisdom 2, Sanctified Light 2 -> Holy Power 5 -> Holy Shock. Protection 20 pts: Redoubt 5, Divine Intellect 5 -> Precision 3, Guardian's Favor 2 -> Toughness 5.",
        statNotes = "Bonus Healing > Spell Crit (triggers Illumination mana refund) > Intellect > MP5 > Stamina (15 HP/Stam above 20). Oath of Light lasts 1 hour. Judgement uses Ranged Hit and Judgement of Command no longer triggers weapon enchants or on-hit procs.",
        gearNotes = "1H Healing Mace/Sword + high-Intellect/Healing Shield. Don Rodrigo's Band is usable by all classes (Unique-Equipped with Don Julio's Band). Flash of Light scales cleanly with +Healing while Holy Light + Divine Favor covers tank spikes.",
        macros = {
            {
                title = "Mouseover Flash of Light",
                body = "#showtooltip Flash of Light\n/cast [@mouseover,help,nodead][help,nodead][@player] Flash of Light",
            },
            {
                title = "Divine Favor + Holy Light",
                body = "#showtooltip Divine Favor\n/cast Divine Favor\n/cast [@mouseover,help,nodead][help,nodead][@player] Holy Light",
            },
            {
                title = "Mouseover Cleanse",
                body = "#showtooltip Cleanse\n/cast [@mouseover,help,nodead][help,nodead][@player] Cleanse",
            },
        },
    },
    pal_pvp = {
        summary = "Reckoning / Retribution PvP Lv 60 hybrid (0/25/26 — Dec 2, 2026) pairing Repentance, Libram of Law (+4% JoC), 1-hour Oath of Light, and 5/5 Reckoning counter-burst against melee.",
        tierNotes = "Level Retribution to 26 pts (Benediction 5, Deflection 5, Conviction 3, Seal of Command, Pursuit of Justice 2, Eye for an Eye 2, 2H Spec 3, Repentance) and Protection to 25 pts (Redoubt 5, Divine Intellect 5, Precision 3, Guardian's Favor 2, Imp. HoJ 3, Toughness 2, Reckoning 5).",
        statNotes = "PvP Hit Cap: 5% (2% from gear with Precision 3/3; Judgement uses Ranged Hit). Dec 2026 Rule: Judgement of Command no longer triggers weapon enchants or chance-on-hit effects; Oath of Light lasts 1 hour. Stamina (15 HP/Stam >20) > Strength > Crit > Intellect.",
        gearNotes = "Slow 2H weapon + Libram of Law (+4% JoC) for burst windows; keep a 1H + Shield swap in bags while building Reckoning stacks. Don Julio's Band + Don Rodrigo's Band are Unique-Equipped together.",
        macros = {
            {
                title = "Focus / Target Hammer of Justice",
                body = "#showtooltip Hammer of Justice\n/cast [@focus,exists,harm,nodead][] Hammer of Justice",
            },
            {
                title = "Repentance Stopcast",
                body = "#showtooltip Repentance\n/stopcasting\n/cast Repentance",
            },
            {
                title = "Self Blessing of Protection",
                body = "#showtooltip Blessing of Protection\n/cast [@player] Blessing of Protection",
            },
        },
    },

    -- ===================== WARLOCK =====================
    aff_lvl = {
        summary = "Zero-downtime Drain-Tank & DoT Warlock (40/11/0) built around Improved Corruption, Improved Drains, Pandemic DoT crits, Siphon Life, and Wrack.",
        tierNotes = "Spend 12 pts in Affliction Row 1 (Imp. Corruption 5, Suppression 5, Imp. Life Tap 2) -> Row 2 (Imp. Drains 3, Grim Reach 2, Soul Harvest 2) -> Row 3 (Imp. Bane of Agony 2, Fel Concentration 3, Amplify Curse, Pandemic 3) -> Nightfall -> Siphon Life -> Shadow Mastery -> Wrack. Finish with Demonology Row 1-2 (Demonic Embrace 5, Imp. Voidwalker 3, Fel Vitality 3).",
        statNotes = "Spell Hit Cap: 16% vs Lv63 Raid bosses (Suppression 5/5 grants 5% Affliction hit at 1%/rank, leaving 11% from gear; 3% for PvP). Dec 8-11: Drain Life lower ranks buffed (R1-4 +20%, R5 +9%); +25% Pet HP & Health Funnel. Shadow Spell Power > Stamina (15 HP/Stam >20) > Intellect > Spirit.",
        gearNotes = "Pre-Raid Waist BiS: Magician's Cord (Tarnished Undermine Reals, Pix Xizzix). High-DPS Wand + 2H Staff or 1H + Shadow Off-Hand. Don Rodrigo's Band usable by all classes (Unique-Equipped with Don Julio's Band).",
        macros = {
            {
                title = "Corruption + Pet Attack",
                body = "#showtooltip Corruption\n/cast Corruption\n/petattack",
            },
            {
                title = "Mouseover Bane of Agony",
                body = "#showtooltip Bane of Agony\n/cast [@mouseover,harm,nodead][] Bane of Agony",
            },
            {
                title = "Stopcast Fear",
                body = "#showtooltip Fear\n/stopcasting\n/cast Fear",
            },
        },
    },
    aff_44_7_lvl = {
        summary = "Deep Affliction solo leveling Warlock (44/7/0 — Dec 2026) maximizing DoT sustain, curse utility, Pandemic crits, Siphon Life, and Wrack with a lean 7-pt Demonology durability dip.",
        tierNotes = "Spend 44 pts in Affliction (Imp. Corruption 5, Suppression 5, Imp. Life Tap 2 -> Imp. Drains 3, Grim Reach 2, Soul Harvest 2 -> Imp. Bane of Agony 2, Fel Concentration 3, Amplify Curse, Pandemic 3 -> Nightfall 2 + Curse utility -> Siphon Life, Soul Siphon 3 -> Shadow Mastery 5 -> Wrack), then finish Demonology Row 1-2 (Demonic Embrace 5, Fel Vitality 2).",
        statNotes = "Spell Hit Cap: 16% vs Lv63 Raid bosses (Suppression 5/5 grants 5% Affliction hit at 1%/rank, leaving 11% from gear; 3% for PvP). Dec 8-11: Drain Life lower ranks buffed (R1-4 +20%, R5 +9%); +25% Pet HP & Health Funnel. Shadow Spell Power > Stamina (15 HP/Stam >20) > Intellect > Spirit.",
        gearNotes = "Pre-Raid Waist BiS: Magician's Cord (Tarnished Undermine Reals). High-DPS Wand + 2H Staff or 1H + Shadow Off-Hand; Don Rodrigo's Band (all classes, Unique-Equipped with Don Julio's Band).",
        macros = {
            {
                title = "Corruption + Pet Attack",
                body = "#showtooltip Corruption\n/cast Corruption\n/petattack",
            },
            {
                title = "Mouseover Bane of Agony",
                body = "#showtooltip Bane of Agony\n/cast [@mouseover,harm,nodead][] Bane of Agony",
            },
            {
                title = "Stopcast Fear",
                body = "#showtooltip Fear\n/stopcasting\n/cast Fear",
            },
        },
    },
    demo_pve = {
        summary = "Resilient Demonology PvE/Solo build (9/31/11) maximizing pet scaling, Master Summoner, Soul Link survivability, and Demonic Pact group Spell Power.",
        tierNotes = "Fill Demonology Rows 1-7 in strict 5-pt tiers (Demonic Embrace 5, Unholy Power 5 -> Fel Vitality 3, Imp. Voidwalker 3 -> Master Summoner 2, Demonic Sacrifice -> Fel Domination, Demonic Brand 3 -> Soul Link, Demonic Knowledge 3 -> Master Demonologist 3 -> Demonic Pact), then add Affliction (9 pts) and Destruction (11 pts).",
        statNotes = "Spell Hit Cap: 16% vs Lv63 Raid bosses (3% PvP). Dec 8-11: +25% Pet HP & Health Funnel; Drain Life lower ranks buffed (R1-4 +20%, R5 +9%). Spell Power > Stamina (15 HP/Stam >20 scales Demonic Knowledge & pet HP) > Intellect > Spell Crit.",
        gearNotes = "Pre-Raid Waist BiS: Magician's Cord (Tarnished Undermine Reals). 2H Staff or 1H + Off-Hand with heavy Stamina/Spell Power. Don Rodrigo's Band usable by all classes (Unique-Equipped with Don Julio's Band).",
        macros = {
            {
                title = "Fast Resummon (Fel Domination)",
                body = "#showtooltip Fel Domination\n/cast Fel Domination\n/cast Summon Voidwalker",
            },
            {
                title = "Shadow Bolt + Pet Attack",
                body = "#showtooltip Shadow Bolt\n/cast Shadow Bolt\n/petattack",
            },
            {
                title = "Pet Passive / Follow Recall",
                body = "/petpassive\n/petfollow",
            },
        },
    },
    aff_pvp = {
        summary = "Affliction Molten Skin + Wrack + Shadowburn PvP Champion (31/9/11) pairing -10% undispellable all-damage reduction (10,392 EHP) with Shadow Mastery + Pandemic 2.0x DoTs, Curse of Exhaustion kiting, and instant Shadowburn executes.",
        tierNotes = "Spend 31 pts in Affliction (Imp. Life Tap 2, Suppression 3, Imp. Corruption 5 -> Grim Reach 2 -> Fel Concentration 3, Amplify Curse, Pandemic 3 -> Nightfall 2, Curse of Exhaustion -> Siphon Life, Soul Siphon 2 -> Shadow Mastery 5 -> Wrack), 9 pts in Demonology (Demonic Embrace 5, Demonic Aegis 2, Fel Vitality 2), and 11 pts in Destruction (Destructive Reach 2, Bane 3 -> Molten Skin 5 [-10% all dmg] -> Shadowburn 1).",
        statNotes = "PvP Spell Hit Cap: 3% (Suppression 3/5 = exact 3% Affliction hit at 1%/rank; grab 3% on gear for Shadowburn/Fear). Stamina (15 HP/Stam >20 = 19.17 EHP w/ Molten Skin!) > Spell Crit (Pandemic 3/3 2.0x DoT crits = ~12.5 SP per 1% Crit) > Shadow Spell Power > Armor > Intellect.",
        gearNotes = "Warlord/Marshal R12-13 PvP / Nemesis Skullcap (16929) / Demonheart Crafted T1 (@ Aisarra), Sapphiron Drape (17078), Magician's Cord (Reals) / Defiler's-Highlander's Girdle, Don Rodrigo's Band (AV Exalted), Tome of Shadow Force (AV), Insignia + Eye of the Beast / Tidal Charm, Minor Speed boots.",
        macros = {
            {
                title = "Amplify + Curse of Exhaustion",
                body = "#showtooltip Curse of Exhaustion\n/cast Amplify Curse\n/cast Curse of Exhaustion",
            },
            {
                title = "3-DoT PvP Opener (Bane of Agony)",
                body = "#showtooltip Bane of Agony\n/castsequence reset=combat/target/10 Bane of Agony, Corruption, Siphon Life",
            },
            {
                title = "Stopcast Shadowburn Execute",
                body = "#showtooltip Shadowburn\n/stopcasting\n/cast Shadowburn",
            },
        },
    },
    lock_pvp = {
        summary = "Shadow Mastery + Soul Link + Pandemic + CoEx PvP 1v1 & World PvP King (30/21/0) uniting full 30-pt Affliction DoT scaling with Soul Link (11,691 EHP) and instant Fel Domination pet resummons.",
        tierNotes = "Take Affliction to Shadow Mastery (Row 6, 30 pts: Imp. Life Tap 2, Suppression 3, Imp. Corruption 5 -> Grim Reach 2 -> Fel Concentration 3, Amplify Curse, Pandemic 3 -> Nightfall 2, Curse of Exhaustion -> Siphon Life, Soul Siphon 2 -> Shadow Mastery 5) and Demonology to Soul Link (21 pts: Demonic Embrace 5, Unholy Power 5 -> Demonic Aegis 2, Fel Vitality 3 -> Demonic Sacrifice, Master Summoner 2 -> Fel Domination, Demonic Brand 1 -> Soul Link 1).",
        statNotes = "PvP Spell Hit Cap: 3% (Suppression 3/5 = exact 3% Affliction hit at 1%/rank; grab 3% on gear for Fear/Shadow Bolt). Stamina (15 HP/Stam >20 = 21.56 EHP w/ Soul Link!) > Spell Crit (Pandemic 2.0x DoT crits = ~12.5 SP) > Shadow Spell Power > Armor > Intellect.",
        gearNotes = "Warlord/Marshal R12-13 PvP / Nemesis Skullcap (16929) / Demonheart Crafted T1, Sapphiron Drape (17078), Magician's Cord (Reals), Don Rodrigo's Band (AV Exalted), Tome of Shadow Force (AV), Insignia + Eye of the Beast / Tidal Charm, Minor Speed boots.",
        macros = {
            {
                title = "Spell Lock Focus / Target",
                body = "#showtooltip Spell Lock\n/cast [@focus,exists,harm,nodead][] Spell Lock",
            },
            {
                title = "Self Devour Magic Dispel",
                body = "#showtooltip Devour Magic\n/cast [@player] Devour Magic",
            },
            {
                title = "Death Coil Stopcast",
                body = "#showtooltip Death Coil\n/stopcasting\n/cast Death Coil",
            },
        },
    },
    destro_pvp = {
        summary = "Destruction Burst Warlock (0/20/31) unleashing Ruin, Shadowburn, Conflagrate, Bane of Havoc, Shadow and Flame, and Incinerate backed by Demonic Sacrifice / Fel Domination.",
        tierNotes = "Spend 31 pts in Destruction (Destructive Reach 2, Imp. Shadow Bolt 5, Bane 5 -> Cataclysm 3 -> Ruin 5, Shadowburn -> Intensity 2, Conflagrate -> Bane of Havoc -> Shadow and Flame 5 -> Incinerate) and 20 pts in Demonology (Demonic Embrace 5, Unholy Power 5 -> Demonic Aegis 2, Fel Vitality 3 -> Demonic Sacrifice, Master Summoner 2 -> Fel Domination, Demonic Brand 1).",
        statNotes = "Spell Hit Cap: 3% PvP / 5% Dungeon / 16% Raid Boss. Spell Power > Spell Crit (Ruin + Shadow and Flame) > Stamina (15 HP/Stam >20) > Intellect.",
        gearNotes = "Pre-Raid Waist BiS: Magician's Cord (Tarnished Undermine Reals). High Spell Crit + Fire/Shadow Spell Power pieces + Don Rodrigo's Band (Unique-Equipped with Don Julio's Band).",
        macros = {
            {
                title = "Stopcast Conflagrate Burst",
                body = "#showtooltip Conflagrate\n/stopcasting\n/cast Conflagrate",
            },
            {
                title = "Stopcast Shadowburn Finisher",
                body = "#showtooltip Shadowburn\n/stopcasting\n/cast Shadowburn",
            },
            {
                title = "Mouseover Bane of Havoc",
                body = "#showtooltip Bane of Havoc\n/cast [@mouseover,harm,nodead][] Bane of Havoc",
            },
        },
    },

    -- ===================== DRUID =====================
    feral_lvl = {
        summary = "Versatile Feral Cat/Bear leveling and tanking spec (0/39/12 — Dec 2, 2026 live 1.60.1: Rend and Tear applies on Pounce bleed; 15 HP/Stamina >20 boosts Bear EHP cleanly without armor-food gimmicks).",
        tierNotes = "Spend 10 pts in Feral Row 1 (Ferocity 5, Furor 5) -> Row 2 (Feral Swiftness 2, Thick Hide 3, Feral Instinct 3) -> Row 3 (Sharpened Claws 2, Feral Charge, Savage Fury 2) -> Row 4 (Predatory Strikes 3, Blood Frenzy 2, Lacerate) -> Row 5-7 (Leader of the Pack, Natural Instinct 2, Rend and Tear 5, Natural Reaction 1, Primal Bite). Finish in Restoration Row 1-2 (Heart of the Wild 5, Nature's Focus 5, Natural Shapeshifter 2).",
        statNotes = "Melee Hit Cap: 5% PvP / 6% Dungeon / 9% Raid Boss. Expertise Soft Cap: 6.5%. Bear Tank: 440 Defense + Stamina (15 HP/Stam above 20) + Bonus Armor leather/rings (no special armor-fish Bear scaling in live 1.60.1). Cat DPS: Agility > Strength > Crit > AP.",
        gearNotes = "2H Staff/Polearm/Mace with high Feral AP/Agility/Stamina (Druids cannot wear Shields). Don Julio's Band + Don Rodrigo's Band are Unique-Equipped together; carry Warden Staff & armor trinkets for Bear tanking.",
        macros = {
            {
                title = "Bear Form + Feral Charge",
                body = "#showtooltip Feral Charge\n/cast [noform:1] Dire Bear Form\n/cast Feral Charge",
            },
            {
                title = "Cat Form + Prowl",
                body = "#showtooltip Prowl\n/cast [noform:3] Cat Form\n/cast !Prowl",
            },
            {
                title = "Powershift Cat (Clear Roots)",
                body = "#showtooltip Cat Form\n/cancelform\n/cast Cat Form",
            },
        },
    },
    bal_pve = {
        summary = "Dec 1-2, 2026 Balance Moonkin rebuild (31/0/20) featuring Starlight Wrath (-0.5s Starfire), Moon and Stars (Starfire pushback), 2-pt Imp. Starfire (8/15% stun), passive Eclipse Wrath crit (+7/13/20%), Dreamstate, and Moonkin Form (+10% Arcane/Nature).",
        tierNotes = "Balance 31 pts (7-Tier 0/5/10/15/20/25/30): R1 Starlight Wrath 5 (-0.5s Starfire, replaces Imp. Wrath), Moon and Stars 5 (Starfire pushback, replaces Imp. Moonfire) -> R2 Moonglow 3, Nature's Majesty 2 -> R3 Nature's Splendor -> R4 Vengeance 5, Imp. Starfire 2 (8/15% stun), Insect Swarm -> R5 Nature's Grace, Eclipse 3 (passive +7/13/20% Wrath crit) -> R6 Dreamstate 2 (replaces Moonfury) -> R7 Moonkin Form (+10% Arcane/Nature). Resto 20 pts: Heart of the Wild 5, Nature's Focus 5, Reflection 3, Naturalist 5, Subtlety 2.",
        statNotes = "Spell Hit Cap: 16% vs Lv63 Raid bosses (3% PvP). Spell Crit (triggers Nature's Grace & stacks with passive Eclipse +7/13/20% Wrath crit) > Spell Power (+10% Arcane/Nature in Moonkin Form) > Intellect > MP5 (Dreamstate).",
        gearNotes = "2H Spell Power Staff or 1H Mace/Dagger + Spell Crit Off-Hand. Don Rodrigo's Band is usable by all classes (Unique-Equipped with Don Julio's Band). Mix Leather/Cloth Spell Hit/Crit pieces and Innervate on cooldown.",
        macros = {
            {
                title = "Moonfire + Stopcast",
                body = "#showtooltip Moonfire\n/cast Moonfire",
            },
            {
                title = "Self Innervate",
                body = "#showtooltip Innervate\n/cast [@player] Innervate",
            },
            {
                title = "Mouseover Faerie Fire",
                body = "#showtooltip Faerie Fire\n/cast [@mouseover,harm,nodead][] Faerie Fire",
            },
        },
    },
    druid_resto_pve = {
        summary = "Raid & Dungeon Restoration Druid Healer (11/0/40 — Dec 2, 2026) pairing Swiftmend, Nature's Swiftness, and Gift of Nature throughput with a lean Starlight Wrath / Moon and Stars / Moonglow Balance dip.",
        tierNotes = "Invest 40 pts in Restoration (Heart of the Wild 5, Nature's Focus 5 -> Reflection 3, Natural Shapeshifter 3, Naturalist 5 -> Gift of Nature 5, Subtlety 4 -> Imp. Rejuvenation 3, Swiftmend, Tranquil Spirit 5 -> Nature's Swiftness) and 11 pts in Balance (Starlight Wrath 5, Moon and Stars 5, Moonglow 1).",
        statNotes = "Bonus Healing > Spirit (scales Reflection regen) > MP5 > Intellect > Stamina (15 HP/Stam above 20). No Spell Hit needed for healing.",
        gearNotes = "High-Spirit / Bonus Healing 2H Staff or 1H Healing Mace + Off-Hand. Don Rodrigo's Band usable by all classes (Unique-Equipped with Don Julio's Band). Roll Rejuvenation & Regrowth HoTs cleanly on tanks.",
        macros = {
            {
                title = "Nature's Swiftness + Healing Touch",
                body = "#showtooltip Nature's Swiftness\n/stopcasting\n/cast Nature's Swiftness\n/cast [@mouseover,help,nodead][help,nodead][@player] Healing Touch",
            },
            {
                title = "Mouseover Swiftmend",
                body = "#showtooltip Swiftmend\n/cast [@mouseover,help,nodead][help,nodead][@player] Swiftmend",
            },
            {
                title = "Mouseover Abolish Poison",
                body = "#showtooltip Abolish Poison\n/cast [@mouseover,help,nodead][help,nodead][@player] Abolish Poison",
            },
        },
    },
    druid_pvp = {
        summary = "Hybrid Flag Carrier & PvP Healer (0/22/29) pairing Feral Charge, Feral Swiftness, and Thick Hide durability with Swiftmend and Nature's Swiftness.",
        tierNotes = "Take Feral to 22 pts (Ferocity 5, Furor 5, Feral Swiftness 2, Brutal Impact 2, Thick Hide 3, Feral Charge, Sharpened Claws 2, Savage Fury 2) and Restoration to 29 pts (Heart of the Wild 5, Nature's Focus 5, Reflection 3, Natural Shapeshifter 3, Gift of Nature 5, Imp. Rejuvenation 3, Swiftmend, Tranquil Spirit 3, Nature's Swiftness).",
        statNotes = "PvP Spell Hit: 3% (for Entangling Roots / Cyclone / Bash). Stamina > Intellect > Healing Power > Bonus Armor.",
        gearNotes = "High-Stamina / Intellect / Healing Power 2H Staff + Armor rings/cloak for Warsong Gulch flag carrying. Keep Swiftness Potions and Free Action Potions bound.",
        macros = {
            {
                title = "Nature's Swiftness + Healing Touch",
                body = "#showtooltip Nature's Swiftness\n/stopcasting\n/cast Nature's Swiftness\n/cast [@mouseover,help,nodead][help,nodead][@player] Healing Touch",
            },
            {
                title = "Travel Form Powershift",
                body = "#showtooltip Travel Form\n/cancelform\n/cast Travel Form",
            },
            {
                title = "Mouseover Abolish Poison",
                body = "#showtooltip Abolish Poison\n/cast [@mouseover,help,nodead][help,nodead][@player] Abolish Poison",
            },
        },
    },

    -- ===================== HUNTER =====================
    bm_lvl = {
        summary = "Premier solo & dungeon leveling build (31/20/0) turning your pet into an unstoppable tank/DPS engine with Bestial Wrath, Frenzy, and Trueshot Aura.",
        tierNotes = "Spend 10 legal points in BM Rows 1-2 (Endurance Training 5, Focused Fire 2, Imp. Aspect of the Monkey 3) before Row 3 (Pathfinding 2, Bestial Swiftness, Unleashed Fury 5) -> Ferocity 5 -> Intimidation -> Bestial Discipline 2 -> Frenzy 4 -> Bestial Wrath. Then fill MM Row 1 Lethal Attacks 5 before Row 2 Efficiency 5 & Careful Aim 5 -> Trueshot Aura -> Mortal Shots 4.",
        statNotes = "Ranged Hit Cap: 5% PvP / 6% Dungeon / 9% Raid Boss. Dec 8-11: Pet Hit scales from Ranged Hit (+25% Pet HP & Mend Pet); Explosive Trap triggers Entrapment. Agility > Attack Power > Ranged Crit > Intellect.",
        gearNotes = "Slow Bow/Gun/Crossbow (2.8+ speed) + Quiver/Ammo Pouch for 15% ranged haste + 2H Agility/AP stat stick (Polearm/Staff/2H Sword). Tame a Cat (fast attack speed for Frenzy) or Boar/Owl for solo leveling.",
        macros = {
            {
                title = "Hunter's Mark + Pet Attack",
                body = "#showtooltip Hunter's Mark\n/cast Hunter's Mark\n/petattack",
            },
            {
                title = "Auto Shot + Pet Attack",
                body = "#showtooltip Auto Shot\n/cast !Auto Shot\n/petattack",
            },
            {
                title = "Feign Death + Pet Passive",
                body = "#showtooltip Feign Death\n/stopcasting\n/petpassive\n/cast Feign Death",
            },
        },
    },
    mm_pve = {
        summary = "Endgame Raid Marksmanship DPS (2/31/18) delivering Trueshot Aura party AP, Mortal Shots crit scaling, Sniper Shot burst, and Surefooted hit/root defense.",
        tierNotes = "Start MM with Row 1 Lethal Attacks 5 before Row 2 Efficiency 5 & Careful Aim 5 -> Trueshot Aura -> Mortal Shots 5 -> Barrage 3 -> Scatter Shot -> Ranged Weapon Spec 5 -> Sniper Shot (31 pts). Then Survival Row 1 Improved Tracking 5 -> Entrapment 5 -> Survivalist 5 -> Surefooted 3 (18 pts) + 2 pts in BM Endurance Training.",
        statNotes = "Ranged Hit Cap: 5% PvP / 6% Dungeon / 9% Raid Boss (Surefooted 3/3 supplies 3% hit, leaving 6% from gear). Dec 8-11: Pet Hit scales from Ranged Hit (+25% Pet HP/Mend); Explosive Trap triggers Entrapment. Agility > Ranged Crit > AP > Intellect.",
        gearNotes = "Slow high top-end Bow or Crossbow (3.0+ speed) + top-tier arrows/bullets + 15% speed Quiver + Agility/Crit 2H weapon (or dual 1H Agility weapons with +15 Agi enchants).",
        macros = {
            {
                title = "Rapid Fire + Sniper Shot",
                body = "#showtooltip Sniper Shot\n/cast Rapid Fire\n/cast Sniper Shot",
            },
            {
                title = "Multi-Shot + Auto Shot",
                body = "#showtooltip Multi-Shot\n/cast !Auto Shot\n/cast Multi-Shot",
            },
            {
                title = "Aspect Toggle (Hawk / Cheetah)",
                body = "#showtooltip Aspect of the Hawk\n/cast !Aspect of the Hawk",
            },
        },
    },
    hunt_pvp = {
        summary = "S-Tier Phase 1 Raid DPS & Kiting/Burst PvP Survival/MM Hunter (0/21/30 PvP / 0/20/31 Raid — Dec 13, 2026) pairing Scatter Shot + Freezing Trap combos with Entrapment (now triggered by Explosive Trap), Surefooted, and Deterrence.",
        tierNotes = "MM 21 pts: Row 1 Lethal Attacks 5 -> Efficiency 5 -> Careful Aim 5 -> Mortal Shots 5 -> Scatter Shot. Survival 22+ pts: Row 1 Deflection 5 -> Entrapment 5 (Dec 10-11: Explosive Trap triggers Entrapment!) -> Imp. Wing Clip 3 -> Survivalist 5 -> Surefooted 3 -> Deterrence.",
        statNotes = "Hit Cap: 5% PvP / 9% Raid Boss (Surefooted 3/3 grants 3%). Dec 8-11: Pet Hit scales from Ranged Hit (+25% Pet HP & Mend Pet); Explosive Trap triggers Entrapment. Stamina/Agility > Crit > Attack Power.",
        gearNotes = "Slow high-burst Bow/Crossbow + high Stamina/Agility 2H stat stick + Quiver. Prioritize Mail with heavy Stamina & Agility.",
        macros = {
            {
                title = "Scatter Shot + Pet Passive (No Break)",
                body = "#showtooltip Scatter Shot\n/stopcasting\n/petpassive\n/cast Scatter Shot",
            },
            {
                title = "Feign Death + Freezing Trap",
                body = "#showtooltip Freezing Trap\n/petpassive\n/cast [combat] Feign Death\n/cast Freezing Trap",
            },
            {
                title = "Melee Wing Clip + Raptor Strike",
                body = "#showtooltip Wing Clip\n/startattack\n/cast Raptor Strike\n/cast Wing Clip",
            },
        },
    },

    -- ===================== MAGE =====================
    frost_lvl = {
        summary = "Safest solo & AoE farming Mage spec (0/0/51 — Dec 2, 2026) featuring Improved Blizzard slows (Fingers of Frost rolls once per Blizzard wave), Shatter + Ice Lance combos, Cold Snap resets, and Ice Barrier.",
        tierNotes = "Row 1: Imp. Frostbolt 5, Precision 3 -> Row 2: Ice Shards 5, Imp. Frost Nova 2, Permafrost 3 -> Row 3: Imp. Blizzard 3, Frost Channeling 3, Ice Lance -> Row 4: Ice Block, Shatter 3, Arctic Reach 2 -> Row 5: Cold Snap, Imp. Cone of Cold 3, Fingers of Frost 2 (rolls once per Blizzard wave) -> Row 6: Winter's Chill 5 -> Row 7: Ice Barrier -> finish Frostbite 3 & Frost Warding 2.",
        statNotes = "Spell Hit Cap: 16% vs Lv63 Raid bosses (Precision 3/3 supplies 3%; solo AoE needs ~4-6%). Dec 11: Ice Barrier lower ranks buffed (R1-2 +20%, R3 +10%); Fingers of Frost rolls once per Blizzard wave. Frost SP > Int > Crit > Stam (15 HP/Stam >20).",
        gearNotes = "2H Staff or 1H Sword/Dagger + Off-Hand + high-DPS Wand. Don Rodrigo's Band usable by all classes (Unique-Equipped with Don Julio's Band). Prioritize Int/Stam for AoE grinding or +Frost Spell Damage for single-target.",
        macros = {
            {
                title = "Stopcast Counterspell",
                body = "#showtooltip Counterspell\n/stopcasting\n/cast Counterspell",
            },
            {
                title = "Stopcast Ice Block",
                body = "#showtooltip Ice Block\n/stopcasting\n/cast Ice Block",
            },
            {
                title = "Mouseover Polymorph",
                body = "#showtooltip Polymorph\n/cast [@mouseover,harm,nodead][] Polymorph",
            },
        },
    },
    frost_32_16_3 = {
        summary = "Hybrid Arcane / Fire / Frost leveling Mage (16/3/32 — Dec 2, 2026) combining Ice Barrier, Shatter, and Winter's Chill control with Arcane Concentration Clearcasting and Incineration crit.",
        tierNotes = "Frost 32 pts: Imp. Frostbolt 5, Precision 3 -> Ice Shards 5, Imp. Frost Nova 2 -> Imp. Blizzard 3 (Fingers of Frost rolls once per Blizzard wave), Frost Channeling 1, Ice Lance -> Ice Block, Shatter 3, Arctic Reach 1 -> Cold Snap -> Winter's Chill 5 -> Ice Barrier. Arcane 16 pts: Imp. Channeling 5 -> Arcane Subtlety 2, Arcane Concentration 5, Missile Barrage 2 -> Arcane Impact 2. Fire 3 pts: Incineration 3.",
        statNotes = "Spell Hit Cap: 16% vs Lv63 Raid bosses (Precision 3/3 supplies 3%; Lv62 Dungeons need 2% from gear). Dec 11: Ice Barrier lower ranks buffed (R1-2 +20%, R3 +10%). Frost Spell Power > Intellect > Spell Crit > Stamina (15 HP/Stam >20).",
        gearNotes = "2H Intellect/Spell Power Staff or 1H + Off-Hand + high-DPS Wand. Don Rodrigo's Band usable by all classes (Unique-Equipped with Don Julio's Band).",
        macros = {
            {
                title = "Stopcast Counterspell",
                body = "#showtooltip Counterspell\n/stopcasting\n/cast Counterspell",
            },
            {
                title = "Stopcast Ice Block",
                body = "#showtooltip Ice Block\n/stopcasting\n/cast Ice Block",
            },
            {
                title = "Mouseover Polymorph",
                body = "#showtooltip Polymorph\n/cast [@mouseover,harm,nodead][] Polymorph",
            },
        },
    },
    arc_pve = {
        summary = "High-burst Arcane / Fire Raid DPS (31/20/0 — Dec 2, 2026) leveraging Missile Barrage, Arcane Blast, Presence of Mind, Arcane Power, and clean single-school Ignite scaling.",
        tierNotes = "Arcane 31 pts: Row 1 Imp. Channeling 5 -> Row 2 Arcane Subtlety 2, Arcane Concentration 5, Missile Barrage 2 -> Row 3 Arcane Impact 3, Arcane Blast -> Row 4 Arcane Meditation 3, Arcane Wrath -> Row 5 Presence of Mind, Arcane Mind 4 -> Row 6 Arcane Instability 3 -> Row 7 Arcane Power. Fire 20 pts: Incineration 5, Accelerant 5 -> Ignite 5, Flame Throwing 2 -> Pyroblast, Imp. Fire Blast 2.",
        statNotes = "Spell Hit Cap: 16% vs Lv63 Raid bosses. Spell Hit (to cap) > Spell Power > Spell Crit (scales Ignite & Arcane Instability) > Intellect. Clean single-cast burst timing in Dec 2026 live 1.60.1.",
        gearNotes = "1H Spellblade + Spell Hit/Crit Off-Hand (or Endgame Staff) + Spell Power Wand. Don Rodrigo's Band usable by all classes (Unique-Equipped with Don Julio's Band). Sync Arcane Power + Mana Gem + Trinkets on boss burn phases.",
        macros = {
            {
                title = "Arcane Power + PoM Burst",
                body = "#showtooltip Presence of Mind\n/cast Arcane Power\n/cast Presence of Mind\n/cast Fireball",
            },
            {
                title = "Stopcast Blink",
                body = "#showtooltip Blink\n/stopcasting\n/cast Blink",
            },
            {
                title = "Mouseover Remove Lesser Curse",
                body = "#showtooltip Remove Lesser Curse\n/cast [@mouseover,help,nodead][help,nodead][@player] Remove Lesser Curse",
            },
        },
    },
    mage_pvp = {
        summary = "Control & Shatter-burst PvP Frost Mage (Dec 2, 2026) featuring Frostbite procs, Fingers of Frost (rolls once per Blizzard wave) + Ice Lance shatters, Ice Block, Cold Snap, and Ice Barrier.",
        tierNotes = "Frost 40 pts: Row 1 Imp. Frostbolt 5, Precision 3 -> Row 2 Ice Shards 5, Frostbite 3, Imp. Frost Nova 2 -> Row 3 Ice Lance, Frost Channeling 3 -> Row 4 Ice Block, Shatter 3, Arctic Reach 2 -> Row 5 Cold Snap, Fingers of Frost 2 (once per Blizzard wave), Imp. Cone of Cold 3 -> Row 6 Winter's Chill 5 -> Row 7 Ice Barrier.",
        statNotes = "PvP Spell Hit Cap: 3% (fully covered by Precision 3/3!). Dec 11: Ice Barrier lower ranks buffed (R1-2 +20%, R3 +10%); Frigid Power is Magic-dispellable. Stamina (15 HP/Stam >20) > Intellect > Spell Power > Spell Crit.",
        gearNotes = "High-Stamina PvP Cloth + 1H/Off-Hand or Stamina Staff + Don Rodrigo's Band (Unique-Equipped with Don Julio's Band) + PvP Trinket. Keep Rank 1 Frostbolt bound for fast chill/slow applications.",
        macros = {
            {
                title = "Focus / Target Counterspell",
                body = "#showtooltip Counterspell\n/stopcasting\n/cast [@focus,exists,harm,nodead][] Counterspell",
            },
            {
                title = "Focus / Target Polymorph",
                body = "#showtooltip Polymorph\n/stopcasting\n/cast [@focus,exists,harm,nodead][] Polymorph",
            },
            {
                title = "Instant Ice Block / Cancel",
                body = "#showtooltip Ice Block\n/stopcasting\n/cancelaura Ice Block\n/cast Ice Block",
            },
        },
    },

    -- ===================== PRIEST =====================
    shadow_lvl = {
        summary = "Zero-downtime Spirit Tap & Mind Flay Shadow build (13/0/38 — Dec 2, 2026) with Shadow Focus applying hit to Mana Burn, Chastise castable in Shadowform, Vampiric Embrace sustain, and Wand efficiency.",
        tierNotes = "Take Shadow Row 1 Spirit Tap 5 & Shadow Focus 5 (also grants hit to Mana Burn!) -> Imp. SW:P 2, Imp. Mind Blast 5, Shadow Reach 2 -> Mind Flay, Imp. Mind Flay 2 -> Vampiric Embrace, Shadow Weaving 3 -> Devouring Contagion 2 -> Darkness 5 -> Shadowform (Chastise remains castable in Shadowform!) -> Dark Inspiration 4. Finish Discipline Row 1-3 (Wand Spec 2, Twin Disciplines 5, Silent Resolve 3, Meditation 3).",
        statNotes = "Spell Hit Cap: 16% vs Lv63 Raid bosses (Shadow Focus 5/5 grants 10% Shadow & Mana Burn hit, leaving 6% from gear; 0% extra needed for PvP). Dec 8-11: PW:S lower ranks buffed (R1-6 +30%, R7 +20%, R8 +15%, R9 +7%); Shadow Weaving 3%; Chastise castable in Shadowform. Shadow Power > Spirit > Int > Stam (15 HP/Stam >20).",
        gearNotes = "Pre-Raid Waist BiS: Magician's Cord (Tarnished Undermine Reals, Pix Xizzix). Upgrade Wands every 5-8 levels + 2H Spirit/Shadow Staff; Don Rodrigo's Band usable by all classes (Unique-Equipped with Don Julio's Band).",
        macros = {
            {
                title = "No-Clip Mind Flay",
                body = "#showtooltip Mind Flay\n/cast [nochanneling:Mind Flay] Mind Flay",
            },
            {
                title = "Wand Shoot Toggle",
                body = "#showtooltip Shoot\n/cast !Shoot",
            },
            {
                title = "Self Power Word: Shield",
                body = "#showtooltip Power Word: Shield\n/cast [@player] Power Word: Shield",
            },
        },
    },
    holy_pve = {
        summary = "Raid-ready Holy / Discipline Healer (21/30/0 — Dec 2, 2026) uniting Discipline Penance, Inner Focus, and Meditation with Holy Divine Fury, Inspiration, and Spiritual Healing.",
        tierNotes = "Discipline 21 pts: Twin Disciplines 5 -> Silent Resolve 3, Mental Strength 5 -> Inner Focus, Meditation 3, Mental Agility 3 -> Penance (Row 5). Holy 30 pts: Imp. Renew 3, Holy Spec 5 -> Divine Fury 5 -> Inspiration 3 -> Imp. Healing 3, Holy Reach 2 -> Spiritual Guidance 5, Spirit of Redemption -> Spiritual Healing 3.",
        statNotes = "Bonus Healing > Spirit (scales Meditation MP5 & Spiritual Guidance) > MP5 > Intellect > Stamina (15 HP/Stam >20). Dec 11: PW:S lower-rank absorb buffed (R1-6 +30%, R7 +20%, R8 +15%, R9 +7%); Shadow Focus applies hit to Mana Burn; Chastise castable in Shadowform.",
        gearNotes = "Pre-Raid Waist Option: Magician's Cord (Tarnished Undermine Reals) for Spell Power/Mana utility + 1H Healing Mace/Dagger & Spirit Off-Hand. Don Rodrigo's Band usable by all classes (Unique-Equipped with Don Julio's Band).",
        macros = {
            {
                title = "Mouseover Penance",
                body = "#showtooltip Penance\n/cast [@mouseover,help,nodead][help,nodead][@player] Penance",
            },
            {
                title = "Inner Focus + Greater Heal",
                body = "#showtooltip Greater Heal\n/cast Inner Focus\n/cast [@mouseover,help,nodead][help,nodead][@player] Greater Heal",
            },
            {
                title = "Mouseover Dispel Magic",
                body = "#showtooltip Dispel Magic\n/cast [@mouseover,exists,nodead][] Dispel Magic",
            },
        },
    },
    priest_pvp = {
        summary = "Disruptive Shadow / Silence PvP Priest (15/0/36 — Dec 2, 2026) combining Shadow Focus Mana Burn hit, Chastise castable in Shadowform, Blackout stuns, Silence lockouts, and Martyrdom.",
        tierNotes = "Shadow 36 pts: Blackout 5, Shadow Focus 5 (now applies hit to Mana Burn!) -> Imp. SW:P 2, Imp. Mind Blast 5, Shadow Reach 2 -> Mind Flay, Imp. Psychic Scream 2 -> Vampiric Embrace, Shadow Weaving 3 -> Silence, Devouring Contagion 2 -> Darkness 5, Early Demise -> Shadowform (Chastise castable without dropping Shadowform!). Discipline 15 pts: Twin Disciplines 5 -> Martyrdom 2, Mental Strength 3 -> Imp. PW:S 3, Inner Focus, Meditation 1.",
        statNotes = "PvP Spell Hit Cap: 3% (fully covered by Shadow Focus for Shadow spells AND Mana Burn!). Dec 11: PW:S lower-rank absorb buffed (R1-6 +30%, R7 +20%, R8 +15%, R9 +7%); Chastise castable in Shadowform. Stamina (15 HP/Stam >20) > Shadow SP > Int > Spirit.",
        gearNotes = "Pre-Raid Waist BiS: Magician's Cord (Tarnished Undermine Reals). High-Stamina Shadow cloth + Don Rodrigo's Band (Unique-Equipped with Don Julio's Band) + PvP Insignia.",
        macros = {
            {
                title = "Stopcast Focus / Target Silence",
                body = "#showtooltip Silence\n/stopcasting\n/cast [@focus,exists,harm,nodead][] Silence",
            },
            {
                title = "Stopcast Psychic Scream",
                body = "#showtooltip Psychic Scream\n/stopcasting\n/cast Psychic Scream",
            },
            {
                title = "Self Dispel Magic",
                body = "#showtooltip Dispel Magic\n/cast [@player] Dispel Magic",
            },
        },
    },

    -- ===================== ROGUE =====================
    combat_lvl = {
        summary = "Top-tier Combat Swords leveling & raid DPS (16/35/0) combining Efficient Strikes, Hack and Slash extra swings, Blade Flurry cleave, Flash of Steel, and Adrenaline Rush.",
        tierNotes = "Combat 35 pts: Row 1 Efficient Strikes 2, Coup de Grace 3 -> Row 2 Deflection 3, Precision 3 -> Row 3 Riposte, Endurance 2, Composure 1 -> Row 4 Weapon Expertise 2, Aggression 3, Flawless Execution -> Row 5 Dual Wield Spec 2, Blade Flurry, Hack and Slash 5 -> Row 6 Flash of Steel 5 -> Row 7 Adrenaline Rush. Assassination 13 pts: Malice 5 -> Ruthlessness 3, Imp. Slice and Dice 3 -> Lethality 2.",
        statNotes = "Melee Hit Cap: 5% PvP / 6% Dungeon / 9% Raid Boss (Precision 3/3 reduces gear hit needed by 3%). Expertise Soft Cap: 6.5% (reduces boss dodge from behind). Hit (to cap) > Expertise > Agility > Crit > Attack Power.",
        gearNotes = "Slow high top-end Sword in Main-Hand (2.5-2.8 speed for Sinister Strike/Hack and Slash) + Fast Off-Hand Sword/Dagger (1.4-1.8 speed for poison & Flash of Steel procs). Maintain Slice and Dice near 100% uptime.",
        macros = {
            {
                title = "Sinister Strike + Riposte + Attack",
                body = "#showtooltip Sinister Strike\n/startattack\n/cast Riposte\n/cast Sinister Strike",
            },
            {
                title = "Blade Flurry + Adrenaline Rush",
                body = "#showtooltip Adrenaline Rush\n/cast Blade Flurry\n/cast Adrenaline Rush",
            },
            {
                title = "Spammable Stealth",
                body = "#showtooltip Stealth\n/cast !Stealth",
            },
        },
    },
    rogue_pvp = {
        summary = "S-Tier Phase 1 Raid DPS & High-Control PvP Subtlety / Hemorrhage Rogue (21/0/30 — Dec 13, 2026) featuring Master of Deception, Premeditation, Preparation cooldown resets, Rupture/Garrote bleed scaling, Hemorrhage, and Cold Blood.",
        tierNotes = "Subtlety 30 pts: Row 1 Master of Deception 3, Opportunity 3, Setup 2 -> Row 2 Camouflage 3, Dirty Deeds 2 -> Row 3 Initiative 3, Serrated Blades 3, Premeditation -> Row 4 Elusiveness 2, Ghostly Strike -> Row 5 Preparation, Hemorrhage -> Row 6 Deadliness 5. Assassination 21 pts: Malice 5 -> Ruthlessness 3, Murder 2 -> Imp. Slice and Dice 3, Relentless Strikes, Lethality 5 -> Vigor -> Cold Blood.",
        statNotes = "Hit Cap: 5% PvP / 9% Raid Boss (6.5% Expertise for Barrow Deeps / Hyjal Summit). Stamina/Agility > Crit > Attack Power.",
        gearNotes = "Slow high top-end Main-Hand Sword or Mace (maximizes Hemorrhage/Ghostly Strike damage) + Fast Off-Hand with Crippling/Wound Poison. Carry Blinding Powder & Flash Powder.",
        macros = {
            {
                title = "Spammable Sap Nearest Enemy",
                body = "#showtooltip Sap\n/cleartarget\n/targetenemy\n/cast Sap",
            },
            {
                title = "Cold Blood + Eviscerate",
                body = "#showtooltip Eviscerate\n/cast Cold Blood\n/cast Eviscerate",
            },
            {
                title = "Focus / Target Blind",
                body = "#showtooltip Blind\n/cast [@focus,exists,harm,nodead][] Blind",
            },
        },
    },

    -- ===================== SHAMAN =====================
    enh_lvl = {
        summary = "Fast-paced Enhancement Melee/Maelstrom build (0/39/12 — Dec 2, 2026) blending Flurry (no longer consumes stacks on Windfury Totem swings), Stormstrike, Totem of the Maelstrom, Spirit Weapons, and Rage of the Farseer.",
        tierNotes = "Enhancement 39 pts: Row 1 Thundering Strikes 5, Ancestral Knowledge 5 -> Row 2 Mental Dexterity 3, Imp. Lightning Shield 3 -> Row 3 Elemental Weapons 3, Shamanistic Focus -> Row 4 Flurry 5 (Windfury Totem swings no longer consume Flurry stacks!), Stormstrike, Imp. Ghost Wolf 2 -> Row 5 Spirit Weapons, Mental Quickness 2, Imp. Stormstrike 2 -> Row 6 Maelstrom Weapon 5 -> Row 7 Rage of the Farseer. Restoration 12 pts: Tidal Focus 5 -> Mindfulness 3, Natural Grace 3 -> Water Shield.",
        statNotes = "Melee Hit Cap: 5% PvP / 6% Dungeon / 9% Raid Boss. Expertise Soft Cap: 6.5%. Dec 2026: Flurry no longer consumes stacks on Windfury Totem extra swings; Maelstrom Weapon grants +1/3/5/7/9% Spell Hit! Strength > Agility > Crit > Intellect (Mental Dexterity AP).",
        gearNotes = "Slow 2H Axe/Mace early or slow MH Dual-Wield after Spirit Weapons + Totem of the Maelstrom relic. Don Julio's + Don Rodrigo's are Unique-Equipped together.",
        macros = {
            {
                title = "Stormstrike + Start Attack",
                body = "#showtooltip Stormstrike\n/startattack\n/cast Stormstrike",
            },
            {
                title = "Stopcast Earth Shock Interrupt",
                body = "#showtooltip Earth Shock\n/stopcasting\n/cast Earth Shock",
            },
            {
                title = "Self Lesser Healing Wave (Maelstrom)",
                body = "#showtooltip Lesser Healing Wave\n/cast [@player] Lesser Healing Wave",
            },
        },
    },
    enh_4_36_11 = {
        summary = "Dec 2026 Enhancement leveling build (4/36/11) pushing deep into Rage of the Farseer & Maelstrom Weapon 5/5 with Flurry no longer consumed by Windfury Totem swings, Totem of the Maelstrom, and Water Shield.",
        tierNotes = "Enhancement 36 pts: Thundering Strikes 5, Ancestral Knowledge 5 -> Mental Dexterity 3, Imp. Lightning Shield 2 -> Elemental Weapons 3, Shamanistic Focus -> Flurry 5 (Windfury Totem swings do not consume stacks), Stormstrike -> Spirit Weapons, Mental Quickness 2, Imp. Stormstrike 2 -> Maelstrom Weapon 5 -> Rage of the Farseer. Restoration 11 pts: Tidal Focus 5 -> Mindfulness 3, Natural Grace 2 -> Water Shield. Elemental 4 pts: Concussion 4.",
        statNotes = "Melee Hit Cap: 5% PvP / 6% Dungeon / 9% Raid Boss. Expertise Soft Cap: 6.5%. Flurry no longer consumes stacks on Windfury Totem swings; Maelstrom Weapon grants +1/3/5/7/9% Spell Hit. Strength > Agility > Crit > Intellect.",
        gearNotes = "Slow 2H Axe/Mace early or slow MH Dual-Wield after Spirit Weapons + Totem of the Maelstrom relic. Maintain Water Shield and Windfury/Flametongue imbues.",
        macros = {
            {
                title = "Stormstrike + Start Attack",
                body = "#showtooltip Stormstrike\n/startattack\n/cast Stormstrike",
            },
            {
                title = "Stopcast Earth Shock Interrupt",
                body = "#showtooltip Earth Shock\n/stopcasting\n/cast Earth Shock",
            },
            {
                title = "Self Lesser Healing Wave (Maelstrom)",
                body = "#showtooltip Lesser Healing Wave\n/cast [@player] Lesser Healing Wave",
            },
        },
    },
    enh_7_33_11 = {
        summary = "Dec 2026 Enhancement / Elemental hybrid build (7/33/11) pairing Stormstrike, Flurry (Windfury Totem swings no longer consume stacks), Totem of the Maelstrom, and Maelstrom Weapon with Concussion 5/5 + Water Shield.",
        tierNotes = "Enhancement 33 pts: Thundering Strikes 5, Ancestral Knowledge 5 -> Mental Dexterity 3, Imp. Lightning Shield 2 -> Elemental Weapons 3, Shamanistic Focus -> Flurry 5 (no stack loss on Windfury Totem swings), Stormstrike -> Spirit Weapons, Mental Quickness 2, Imp. Stormstrike 2 -> Maelstrom Weapon 3. Restoration 11 pts: Tidal Focus 5 -> Mindfulness 3, Natural Grace 2 -> Water Shield. Elemental 7 pts: Concussion 5, Convection 2.",
        statNotes = "Melee Hit Cap: 5% PvP / 6% Dungeon / 9% Raid Boss. Expertise Soft Cap: 6.5%. Flurry no longer consumes stacks on Windfury Totem swings; Maelstrom Weapon grants +1/3/5/7/9% Spell Hit. Strength > Agility > Crit > Intellect.",
        gearNotes = "Slow 2H weapon or matched slow Dual-Wield weapons + Totem of the Maelstrom relic. Keep Water Shield up for continuous zero-downtime pulls.",
        macros = {
            {
                title = "Stormstrike + Start Attack",
                body = "#showtooltip Stormstrike\n/startattack\n/cast Stormstrike",
            },
            {
                title = "Stopcast Earth Shock Interrupt",
                body = "#showtooltip Earth Shock\n/stopcasting\n/cast Earth Shock",
            },
            {
                title = "Self Lesser Healing Wave (Maelstrom)",
                body = "#showtooltip Lesser Healing Wave\n/cast [@player] Lesser Healing Wave",
            },
        },
    },
    ele_pve = {
        summary = "High-crit Elemental Caster (31/0/20 — Dec 2, 2026) unleashing Lightning Overload procs, Totem of the Maelstrom relic synergy, Elemental Fury crit damage, and Lightning Mastery alongside Restoration mana sustain.",
        tierNotes = "Elemental 31 pts: Row 1 Concussion 5, Convection 5 -> Row 2 Elemental Alacrity 3, Call of Flame 3 -> Row 3 Elemental Focus -> Row 4 Trial by Fire 2, Eye of the Storm 2 -> Row 5 Call of Thunder, Lightning Overload 3 -> Row 6 Elemental Fury 5 -> Row 7 Lightning Mastery. Restoration 20 pts: Tidal Focus 5, Imp. Healing Wave 5 -> Totemic Focus 5 -> Water Shield, Healing Focus 3 -> Tidal Mastery 1.",
        statNotes = "Spell Hit Cap: 16% vs Lv63 Raid bosses (3% PvP). Spell Hit (to cap) > Spell Crit (triggers Elemental Focus Clearcasting & Elemental Fury) > Spell Power > Intellect > Stamina (15 HP/Stam >20).",
        gearNotes = "1H Spell Power Mace/Dagger + Spell Crit/Power Shield + Totem of the Maelstrom relic. Don Rodrigo's Band usable by all classes (Unique-Equipped with Don Julio's Band).",
        macros = {
            {
                title = "Stopcast Focus Earth Shock",
                body = "#showtooltip Earth Shock\n/stopcasting\n/cast [@focus,exists,harm,nodead][] Earth Shock",
            },
            {
                title = "Chain Lightning + Stopcast",
                body = "#showtooltip Chain Lightning\n/cast Chain Lightning",
            },
            {
                title = "Offensive Purge",
                body = "#showtooltip Purge\n/cast [@mouseover,harm,nodead][] Purge",
            },
        },
    },
    resto_pve = {
        summary = "Premier Raid Restoration Shaman (0/5/46 — Dec 2, 2026) delivering Chain Heal throughput, Totem of the Maelstrom / Restorative Totem utility, Nature's Swiftness saves, and Riptide.",
        tierNotes = "Restoration 46 pts: Row 1 Imp. Healing Wave 5, Tidal Focus 5 -> Row 2 Totemic Focus 4, Mindfulness 3, Natural Grace 3 -> Row 3 Ancestral Healing 3, Healing Focus 3, Water Shield -> Row 4 Tidal Mastery 5, Restorative Totems 5, Mana Tide Totem -> Row 5 Healing Way 1, Nature's Swiftness -> Row 6 Purification 5 -> Row 7 Riptide. Enhancement 5 pts: Ancestral Knowledge 5.",
        statNotes = "Bonus Healing > MP5 > Intellect > Spell Crit (procs Ancestral Healing +25% armor on tanks). Stamina scales 15 HP/Stam above 20. Note: Windfury Totem swings no longer consume melee Flurry stacks.",
        gearNotes = "1H Healing Mace + MP5/Healing Shield (Totem of the Maelstrom for off-spec / Lightning weaving). Don Rodrigo's Band usable by all classes (Unique-Equipped with Don Julio's Band).",
        macros = {
            {
                title = "Mouseover Riptide",
                body = "#showtooltip Riptide\n/cast [@mouseover,help,nodead][help,nodead][@player] Riptide",
            },
            {
                title = "Nature's Swiftness + Healing Wave",
                body = "#showtooltip Nature's Swiftness\n/stopcasting\n/cast Nature's Swiftness\n/cast [@mouseover,help,nodead][help,nodead][@player] Healing Wave",
            },
            {
                title = "Mouseover Chain Heal",
                body = "#showtooltip Chain Heal\n/cast [@mouseover,help,nodead][help,nodead][@player] Chain Heal",
            },
        },
    },

    -- ===================== WARRIOR =====================
    arms_lvl = {
        summary = "Iconic 2H Arms Leveling & PvP spec (31/20/0) delivering Sweeping Strikes cleave, Weaponmaster, Deep Wounds/Impale crits, and Mortal Strike.",
        tierNotes = "Arms 31 pts: Row 1 Deflection 5, Imp. Rend 3 -> Row 2 Imp. Tactical Mastery 3, Imp. Overpower 2 -> Row 3 Anger Management, Deep Wounds 3 -> Row 4 Impale 2, 2H Weapon Spec 3 -> Row 5 Sweeping Strikes, Weaponmaster 5 -> Row 6 Imp. Hamstring 2 -> Row 7 Mortal Strike. Fury 20 pts: Cruelty 5, Booming Voice 5 -> Unbridled Wrath 5 -> Piercing Howl, Enrage 4.",
        statNotes = "Melee Hit Cap: 5% PvP / 6% Dungeon / 9% Raid Boss. Expertise Soft Cap: 6.5%. Strength > Crit > Stamina > Attack Power. Keep Weapon Skill maxed on your 2H weapon.",
        gearNotes = "Slowest, highest top-end damage 2H Axe/Sword/Polearm (3.4-3.8 speed: Whirlwind Axe -> Ravager -> Arcanite Reaper -> Raid 2H). Always wear highest-Strength/Crit Mail (Lv1-39) and Plate (Lv40+).",
        macros = {
            {
                title = "Charge + Start Attack",
                body = "#showtooltip Charge\n/cast [nostance:1] Battle Stance\n/cast Charge\n/startattack",
            },
            {
                title = "Battle Stance + Overpower",
                body = "#showtooltip Overpower\n/cast [nostance:1] Battle Stance\n/cast Overpower",
            },
            {
                title = "Mortal Strike + Start Attack",
                body = "#showtooltip Mortal Strike\n/startattack\n/cast Mortal Strike",
            },
        },
    },
    fury_pve = {
        summary = "Relentless Dual-Wield Fury Raid DPS (17/34/0) scaling exponentially with Flurry haste, Death Wish burn windows, Bloodthirst, and Arms Impale.",
        tierNotes = "Fury 34 pts: Row 1 Cruelty 5, Booming Voice 5 -> Row 2 Unbridled Wrath 5 -> Row 3 Furious Precision 3, Enrage 2 -> Row 4 Dual Wield Spec 5, Imp. Execute 2 -> Row 5 Death Wish -> Row 6 Flurry 3, Imp. Whirlwind 2 -> Row 7 Bloodthirst. Arms 17 pts: Imp. Heroic Strike 3, Imp. Rend 3 -> Imp. Tactical Mastery 3, Imp. Charge 2 -> Anger Management, Deep Wounds 3 -> Impale 2.",
        statNotes = "Melee Hit Cap: 5% PvP / 6% Dungeon / 9% Raid Boss. Expertise Soft Cap: 6.5%. Hit (to cap) > Expertise > Crit (fuels Flurry & Impale) > Strength / Attack Power.",
        gearNotes = "Slow high-damage Main-Hand (2.5-2.8 speed) + Fast Off-Hand (1.4-2.0 speed) Swords/Axes/Daggers (zero racial weapon skills in Forever 1.60.1). Dual Crusader enchants for raid.",
        macros = {
            {
                title = "Bloodthirst + Start Attack",
                body = "#showtooltip Bloodthirst\n/startattack\n/cast Bloodthirst",
            },
            {
                title = "Berserker Stance + Whirlwind",
                body = "#showtooltip Whirlwind\n/cast [nostance:3] Berserker Stance\n/cast Whirlwind",
            },
            {
                title = "Berserker Stance + Pummel",
                body = "#showtooltip Pummel\n/cast [nostance:3] Berserker Stance\n/cast Pummel",
            },
        },
    },
    prot_warr = {
        summary = "MT-ready Protection Raid Tank (11/5/35) combining Shield Specialization, Last Stand, Defiance, Vanguard, Bastion mitigation, and Shield Slam threat.",
        tierNotes = "Protection 35 pts: Row 1 Shield Spec 5, Imp. Bloodrage 2, Iron Will 3 -> Row 2 Anticipation 5 -> Row 3 Last Stand, Defiance 3, Master of Defense 2 -> Row 4 Imp. Sunder Armor 3, Vanguard -> Row 5 Concussion Blow, Focused Rage 3 -> Row 6 Bastion 5 -> Row 7 Shield Slam. Arms 11 pts: Deflection 5, Imp. Heroic Strike 3, Imp. Tactical Mastery 3. Fury 5 pts: Cruelty 5.",
        statNotes = "Defense Cap: 440 (Lv 63 Raid Boss crit immunity). Melee Hit Cap: 5% PvP / 6% Dungeon / 9% Raid Boss. Expertise Soft Cap: 6.5%. Defense (440) > Hit > Expertise > Stamina > Block Value / Dodge / Parry.",
        gearNotes = "Fast 1H Sword/Dagger (1.3-1.8 speed for Heroic Strike rage dump) + highest-Armor/Block Value Shield. Maintain Shield Block against crushing blows and keep Sunder Armor / Thunder Clap / Demo Shout active.",
        macros = {
            {
                title = "Defensive Stance + Taunt",
                body = "#showtooltip Taunt\n/cast [nostance:2] Defensive Stance\n/cast Taunt",
            },
            {
                title = "Shield Slam + Shield Block",
                body = "#showtooltip Shield Slam\n/startattack\n/cast Shield Block\n/cast Shield Slam",
            },
            {
                title = "Emergency Last Stand",
                body = "#showtooltip Last Stand\n/cast Last Stand",
            },
        },
    },
}

-- ============================================================
-- FU-021: NATIVE SLASH-COMMAND ROTATION GUIDANCE (WoW: Forever 1.60.1)
-- Strictly native Blizzard slash commands only (zero dynamic script execution).
-- ============================================================
GD.ROTATIONS = {
    WARRIOR_ARMS = {
        priority = "1. Keep Battle Shout active and open with Charge -> Rend (if leveling) / Sweeping Strikes (2+ targets).\n2. Mortal Strike on cooldown -> Whirlwind (when Berserker Stance rage allows) -> Overpower on dodge procs.\n3. Dump excess rage (>60) with Heroic Strike or Cleave; use Execute below 20% HP.",
        macro = {
            title = "Arms Rotation Opener (Native Slash)",
            body = "#showtooltip Mortal Strike\n/startattack\n/castsequence reset=combat/target/6 Mortal Strike, Whirlwind, Heroic Strike",
        },
    },
    WARRIOR_FURY = {
        priority = "1. Maintain Battle Shout; use Death Wish / Recklessness on burn windows.\n2. Bloodthirst on cooldown -> Whirlwind on cooldown -> Overpower / Execute (<20% HP).\n3. Queue Heroic Strike (or Cleave on 2+ targets) when above 55 rage to keep Flurry uptime maxed.",
        macro = {
            title = "Fury Rotation Sequence (Native Slash)",
            body = "#showtooltip Bloodthirst\n/startattack\n/castsequence reset=combat/target/6 Bloodthirst, Whirlwind, Bloodthirst, Heroic Strike",
        },
    },
    WARRIOR_PROT = {
        priority = "1. Keep Defensive Stance & Shield Block up against heavy melee bosses; pull with Bloodrage / Shield Slam.\n2. Priority: Shield Slam > Revenge (proc) > Sunder Armor (maintain 5 stacks) > Demo Shout / Thunder Clap.\n3. Spend excess rage (>45) on Heroic Strike without starving Shield Block.",
        macro = {
            title = "Prot Threat Sequence (Native Slash)",
            body = "#showtooltip Shield Slam\n/startattack\n/castsequence reset=combat/target/6 Shield Slam, Revenge, Sunder Armor, Sunder Armor",
        },
    },
    PALADIN_PROT = {
        priority = "1. Keep Righteous Fury and Sanctuary/Kings active; maintain Seal of Wisdom or Righteousness.\n2. Keep Holy Shield active on cooldown -> Consecration (Rank 1 for mana efficiency, max rank for snap AoE) -> Judgement.\n3. Use Exorcism on Undead/Demons and Hammer of Justice / Divine Shield defensively.",
        macro = {
            title = "Prot Paladin Rotation (Native Slash)",
            body = "#showtooltip Holy Shield\n/startattack\n/castsequence reset=combat/target/8 Holy Shield, Judgement, Consecration, Seal of Righteousness",
        },
    },
    PALADIN_RET = {
        priority = "1. Maintain 1-hour Oath of Light, Seal of Command (with Libram of Law +4% JoC), and Blessing of Might.\n2. Opener: Seal of Command -> Judgement (no longer procs weapon enchants/on-hit effects) -> Re-seal -> Consecration.\n3. Use Hammer of Wrath below 20% HP and Exorcism vs Undead/Demons.",
        macro = {
            title = "Retribution Seal/Judge Rotation (Native Slash)",
            body = "#showtooltip Seal of Command\n/startattack\n/castsequence reset=combat/target/8 Seal of Command, Judgement, Seal of Command",
        },
    },
    PALADIN_HOLY = {
        priority = "1. Keep Blessing of Wisdom / Light active; Judge Light or Wisdom on bosses when safe.\n2. Tank sustain: Flash of Light (downranked or max rank) for steady triage; Holy Light + Divine Favor for spike damage.\n3. Use Holy Shock for instant movement saves and Cleanse magic/poison/disease immediately.",
        macro = {
            title = "Holy Triage Sequence (Native Slash)",
            body = "#showtooltip Flash of Light\n/cast [@mouseover,help,nodead][help,nodead][@player] Flash of Light",
        },
    },
    HUNTER_ALL = {
        priority = "1. Open with Hunter's Mark -> send Pet -> Serpent Sting (solo/trash) -> weave Aimed Shot / Multi-Shot between Auto Shots.\n2. Never clip Auto Shot timers; use Rapid Fire + Bestial Wrath (BM) on cooldown.\n3. Feign Death early to drop threat and weave Aspect of the Hawk / Viper/Cheetah cleanly.",
        macro = {
            title = "Hunter Mark + Pet + Shot Opener (Native Slash)",
            body = "#showtooltip Auto Shot\n/petattack\n/castsequence reset=combat/target/8 Hunter's Mark, Serpent Sting, Arcane Shot",
        },
    },
    ROGUE_ALL = {
        priority = "1. Open from Stealth (Cheap Shot / Ambush / Garrote) -> keep Slice and Dice active at 100% uptime.\n2. Build combo points with Sinister Strike (Combat) or Backstab (Dagger) -> dump 5 CP into Eviscerate or Rupture.\n3. Pair Blade Flurry + Adrenaline Rush on cleave/boss windows and Kick dangerous casts.",
        macro = {
            title = "Rogue Builder & Finisher (Native Slash)",
            body = "#showtooltip Sinister Strike\n/startattack\n/castsequence reset=combat/target/6 Sinister Strike, Sinister Strike, Slice and Dice",
        },
    },
    PRIEST_SHADOW = {
        priority = "1. Maintain Shadowform & Inner Fire; open with Vampiric Embrace -> Shadow Word: Pain -> Mind Blast.\n2. Channel Mind Flay between Mind Blast cooldowns without clipping ticks.\n3. Refresh Shadow Word: Pain immediately on expiry and Wand/Dispersion when conserving mana.",
        macro = {
            title = "Shadow Priest Opener (Native Slash)",
            body = "#showtooltip Shadow Word: Pain\n/castsequence reset=combat/target/10 Shadow Word: Pain, Mind Blast, Mind Flay, Mind Flay",
        },
    },
    PRIEST_HEAL = {
        priority = "1. Pre-shield / Renew the active tank and maintain Power Word: Fortitude + Divine Spirit.\n2. Primary efficiency: Heal / Greater Heal (rank-matched to damage) + Flash Heal for emergencies.\n3. Use Inner Focus with Prayer of Healing or Greater Heal and Dispel Magic promptly.",
        macro = {
            title = "Mouseover Heal Rotation (Native Slash)",
            body = "#showtooltip Flash Heal\n/cast [@mouseover,help,nodead][help,nodead][@player] Flash Heal",
        },
    },
    SHAMAN_ENH = {
        priority = "1. Keep Windfury Weapon (or Rockbiter early) and Lightning Shield active; drop Strength of Earth + Windfury/Grace of Air Totems.\n2. Priority: Stormstrike on cooldown -> Earth Shock (Rank 1 interrupt or max rank with Stormstrike debuff) -> Flame Shock.\n3. Maintain Water/Mana Spring totem or weave Lesser Healing Wave between pulls.",
        macro = {
            title = "Enhancement Melee Rotation (Native Slash)",
            body = "#showtooltip Stormstrike\n/startattack\n/castsequence reset=combat/target/8 Stormstrike, Earth Shock, Lightning Shield",
        },
    },
    SHAMAN_ELE = {
        priority = "1. Drop Searing Totem / Mana Spring Totem and maintain Lightning Shield.\n2. Cast Lightning Bolt as primary filler -> Chain Lightning on cooldown (paired with Elemental Mastery for burst).\n3. Finish low-HP targets or interrupt casts with Earth Shock.",
        macro = {
            title = "Elemental Cast Sequence (Native Slash)",
            body = "#showtooltip Lightning Bolt\n/castsequence reset=combat/target/6 Flame Shock, Lightning Bolt, Lightning Bolt, Chain Lightning",
        },
    },
    SHAMAN_RESTO = {
        priority = "1. Maintain Mana Tide / Mana Spring and Windfury/Tranquil Air totems for your party.\n2. Chain Heal (Rank 1 / Rank 3) for multi-target raid healing; Healing Wave / Lesser Healing Wave for tank spikes.\n3. Pair Nature's Swiftness + max-rank Healing Wave for instant saves.",
        macro = {
            title = "Mouseover Chain Heal (Native Slash)",
            body = "#showtooltip Chain Heal\n/cast [@mouseover,help,nodead][help,nodead][@player] Chain Heal",
        },
    },
    MAGE_FROST = {
        priority = "1. Maintain Ice Armor / Mage Armor and Arcane Intellect.\n2. Single-target: Frostbolt spam -> Ice Lance on Shatter/FoF -> Fire Blast / Cone of Cold finishers; Cold Snap + Ice Barrier defensively.\n3. AoE: Frost Nova -> Blink/step back -> Blizzard (Dec 2026: Fingers of Frost rolls once per Blizzard wave).",
        macro = {
            title = "Frost Rotation Sequence (Native Slash)",
            body = "#showtooltip Frostbolt\n/castsequence reset=combat/target/6 Frostbolt, Frostbolt, Frostbolt, Fire Blast",
        },
    },
    MAGE_FIRE = {
        priority = "1. Maintain Molten/Mage Armor and keep Scorch (Improved Scorch 5x Fire Vulnerability) rolling on bosses.\n2. Core: Fireball spam -> Fire Blast on movement -> Combustion on crit burn windows.\n3. Use Blast Wave / Flamestrike on clustered packs and Counterspell casters.",
        macro = {
            title = "Fire Rotation Sequence (Native Slash)",
            body = "#showtooltip Fireball\n/castsequence reset=combat/target/8 Scorch, Fireball, Fireball, Fire Blast",
        },
    },
    WARLOCK_AFF = {
        priority = "1. Send Pet -> apply Bane of Agony (or Elements/Shadow in raids) -> Corruption -> Siphon Life -> Immolate.\n2. Filler: Drain Life (drain-tanking) or Shadow Bolt (on Nightfall procs / raid DPS); Life Tap whenever mana dips.\n3. Finish low-HP mobs with Drain Soul (for Soul Shards) or Wand.",
        macro = {
            title = "Affliction DoT Opener (Native Slash)",
            body = "#showtooltip Corruption\n/petattack\n/castsequence reset=combat/target/12 Bane of Agony, Corruption, Siphon Life, Drain Life",
        },
    },
    WARLOCK_DESTRO = {
        priority = "1. Maintain Demon Armor / Fel Armor and active Raid Curse; keep Immolate up for Conflagrate.\n2. Core: Shadow Bolt (or Incinerate/Searing Pain) -> Shadowburn finisher -> Conflagrate on cooldown.\n3. Use Life Tap during movement and Soulshatter / Death Coil if threat spikes.",
        macro = {
            title = "Destruction Rotation Opener (Native Slash)",
            body = "#showtooltip Shadow Bolt\n/petattack\n/castsequence reset=combat/target/10 Immolate, Corruption, Shadow Bolt, Shadow Bolt",
        },
    },
    DRUID_FERAL = {
        priority = "1. Cat DPS: Maintain Faerie Fire (Feral) -> open with Ravage/Shred -> keep Tiger's Fury / Rip / Ferocious Bite rolling.\n2. Bear Tank: Keep Demoralizing Roar + Faerie Fire up -> Maul / Swipe -> Bash & Feral Charge for control.\n3. Shift out cleanly between pulls to Rejuvenation/Regrowth for zero downtime.",
        macro = {
            title = "Feral Cat Opener (Native Slash)",
            body = "#showtooltip Claw\n/startattack\n/castsequence reset=combat/target/6 Faerie Fire (Feral), Claw, Claw, Ferocious Bite",
        },
    },
    DRUID_BALANCE = {
        priority = "1. Maintain Moonkin Form, Mark of the Wild, and Faerie Fire on priority targets.\n2. Open with Starfire -> Moonfire -> Wrath / Starfire weave (respecting Arcane/Nature resists).\n3. Use Innervate early on long boss fights and Hurricane on AoE packs.",
        macro = {
            title = "Balance Cast Sequence (Native Slash)",
            body = "#showtooltip Moonfire\n/castsequence reset=combat/target/8 Moonfire, Wrath, Wrath, Starfire",
        },
    },
    DRUID_RESTO = {
        priority = "1. Keep Mark of the Wild & Thorns on tank; roll Rejuvenation / Regrowth on active damage targets.\n2. Primary throughput: Healing Touch (downranked to match damage) + Swiftmend / Nature's Swiftness for spikes.\n3. Use Innervate proactively and Abolish Poison / Remove Curse immediately.",
        macro = {
            title = "Mouseover Rejuvenation (Native Slash)",
            body = "#showtooltip Rejuvenation\n/cast [@mouseover,help,nodead][help,nodead][@player] Rejuvenation",
        },
    },
}

function GD:GetSpecRotation(classToken, build)
    local cls = string.upper(tostring(classToken or ""))
    if cls == "" and type(UnitClass) == "function" then
        local ok, _, tok = pcall(UnitClass, "player")
        if ok and type(tok) == "string" then cls = string.upper(tok) end
    end
    local blob = string.lower(
        tostring(type(build) == "table" and build.id or "") .. " " ..
        tostring(type(build) == "table" and build.label or "") .. " " ..
        tostring(type(build) == "table" and build.role or "")
    )

    if cls == "WARRIOR" then
        if string.find(blob, "prot", 1, true) or string.find(blob, "tank", 1, true) then return GD.ROTATIONS.WARRIOR_PROT end
        if string.find(blob, "fury", 1, true) then return GD.ROTATIONS.WARRIOR_FURY end
        return GD.ROTATIONS.WARRIOR_ARMS
    elseif cls == "PALADIN" then
        if string.find(blob, "holy", 1, true) or string.find(blob, "heal", 1, true) then return GD.ROTATIONS.PALADIN_HOLY end
        if string.find(blob, "prot", 1, true) or string.find(blob, "tank", 1, true) then return GD.ROTATIONS.PALADIN_PROT end
        return GD.ROTATIONS.PALADIN_RET
    elseif cls == "HUNTER" then
        return GD.ROTATIONS.HUNTER_ALL
    elseif cls == "ROGUE" then
        return GD.ROTATIONS.ROGUE_ALL
    elseif cls == "PRIEST" then
        if string.find(blob, "shadow", 1, true) or string.find(blob, "dps", 1, true) or string.find(blob, "level", 1, true) then
            return GD.ROTATIONS.PRIEST_SHADOW
        end
        return GD.ROTATIONS.PRIEST_HEAL
    elseif cls == "SHAMAN" then
        if string.find(blob, "resto", 1, true) or string.find(blob, "heal", 1, true) then return GD.ROTATIONS.SHAMAN_RESTO end
        if string.find(blob, "ele", 1, true) then return GD.ROTATIONS.SHAMAN_ELE end
        return GD.ROTATIONS.SHAMAN_ENH
    elseif cls == "MAGE" then
        if string.find(blob, "fire", 1, true) then return GD.ROTATIONS.MAGE_FIRE end
        return GD.ROTATIONS.MAGE_FROST
    elseif cls == "WARLOCK" then
        if string.find(blob, "destro", 1, true) or string.find(blob, "destruc", 1, true) or string.find(blob, "ruin", 1, true) then return GD.ROTATIONS.WARLOCK_DESTRO end
        return GD.ROTATIONS.WARLOCK_AFF
    elseif cls == "DRUID" then
        if string.find(blob, "resto", 1, true) or string.find(blob, "heal", 1, true) then return GD.ROTATIONS.DRUID_RESTO end
        if string.find(blob, "bal", 1, true) or string.find(blob, "moonkin", 1, true) then return GD.ROTATIONS.DRUID_BALANCE end
        return GD.ROTATIONS.DRUID_FERAL
    end

    return {
        priority = "1. Maintain core class buffs and open with your primary threat/damage ability.\n2. Keep highest-priority cooldowns on rotation without overcapping resource.\n3. Use class utility (interrupts, dispels, defensives) proactively.",
        macro = {
            title = "Start Attack Opener (Native Slash)",
            body = "/startattack",
        },
    }
end

function GD:GetSpecGuide(classToken, build)
    local b = build
    if not b and NS.TalentAdvisor and NS.TalentAdvisor.GetSelectedBuild then
        b = NS.TalentAdvisor:GetSelectedBuild()
    end
    local entry = b and ((b.id and GD.SPECS[b.id]) or (b.baseBuildId and GD.SPECS[b.baseBuildId])) or nil
    local rot = GD:GetSpecRotation(classToken, b)

    local combinedMacros = {}
    if type(rot) == "table" and type(rot.macro) == "table" then
        table.insert(combinedMacros, rot.macro)
    end
    if entry and type(entry.macros) == "table" then
        for _, m in ipairs(entry.macros) do
            table.insert(combinedMacros, m)
        end
    end
    if #combinedMacros == 0 then
        table.insert(combinedMacros, { title = "Start Attack Opener", body = "/startattack" })
    end

    if entry then
        return {
            summary = entry.summary,
            tierNotes = entry.tierNotes,
            statNotes = entry.statNotes,
            gearNotes = entry.gearNotes,
            rotation = entry.rotation or (rot and rot.priority) or "",
            macros = combinedMacros,
        }, b
    end
    return {
        summary = "WoW Forever (Interface 16001) spec pre-load configured via WOWEngine Talent Advisor.",
        tierNotes = "Follow the gold NEXT highlight in your Talent Tree (press N) — WOWEngine validates every tier gate ((row - 1) * 5) and prerequisite live.",
        statNotes = (b and b.priority) or "Follow class Hit/Defense caps before stacking primary throughput stats.",
        gearNotes = (b and b.weapon) or "Equip your strongest level-appropriate class weapon and armor pieces.",
        rotation = (rot and rot.priority) or "",
        macros = combinedMacros,
    }, b
end
