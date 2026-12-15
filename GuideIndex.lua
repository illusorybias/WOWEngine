local addonName, NS = ...
NS.GuideIndex = {}
local GI = NS.GuideIndex
if _G.WOWEngine then
    _G.WOWEngine.GuideIndex = GI
end

GI.PATCH = "1.60.1.71139"
GI.REPOSITORY_NAME = "Ms. Herman's Master Repository"

-- 7 Official Source Badges & Master Repository Folder Mappings
GI.sources = {
    ["ILLUSORYBIAS PVP"] = {
        key = "ILLUSORYBIAS PVP",
        folder = "01_IllusoryBias_PvP/",
        label = "ILLUSORYBIAS PVP",
        shortTag = "IB-PvP",
        color = "|cffff5555",
        url = nil,
    },
    ["ILLUSORYBIAS PVE RAID"] = {
        key = "ILLUSORYBIAS PVE RAID",
        folder = "02_IllusoryBias_PvE_Raid/",
        label = "ILLUSORYBIAS PVE RAID",
        shortTag = "IB-PvE",
        color = "|cff00aeff",
        url = nil,
    },
    ["ARCHON.GG"] = {
        key = "ARCHON.GG",
        folder = "03_Archon/",
        label = "ARCHON.GG",
        shortTag = "Archon",
        color = "|cffa335ee",
        url = "https://www.archon.gg",
    },
    ["MOBALYTICS.GG"] = {
        key = "MOBALYTICS.GG",
        folder = "04_Mobalytics/",
        label = "MOBALYTICS.GG",
        shortTag = "Mobalytics",
        color = "|cff33ccff",
        url = "https://mobalytics.gg/wow",
    },
    ["MAXROLL.GG"] = {
        key = "MAXROLL.GG",
        folder = "05_Maxroll/",
        label = "MAXROLL.GG",
        shortTag = "Maxroll",
        color = "|cffffaa00",
        url = "https://maxroll.gg/wow",
    },
    ["WOWHEAD.COM/FOREVER"] = {
        key = "WOWHEAD.COM/FOREVER",
        folder = "06_Wowhead/",
        label = "WOWHEAD.COM/FOREVER",
        shortTag = "Wowhead",
        color = "|cffffd100",
        url = "https://www.wowhead.com/forever/database",
    },
    ["WOWFOREVERMETA.IO"] = {
        key = "WOWFOREVERMETA.IO",
        folder = "07_WoWForeverMeta/",
        label = "WOWFOREVERMETA.IO",
        shortTag = "ForeverMeta",
        color = "|cff00ff88",
        url = "https://wowforevermeta.io/",
    },
}

local SOURCE_ORDER = {
    "ILLUSORYBIAS PVP",
    "ILLUSORYBIAS PVE RAID",
    "ARCHON.GG",
    "MOBALYTICS.GG",
    "MAXROLL.GG",
    "WOWHEAD.COM/FOREVER",
    "WOWFOREVERMETA.IO",
}

local SOURCE_ALIASES = {
    ["illusorybias pvp"]      = "ILLUSORYBIAS PVP",
    ["ib pvp"]                = "ILLUSORYBIAS PVP",
    ["pvp"]                   = "ILLUSORYBIAS PVP",
    ["illusorybias pve raid"] = "ILLUSORYBIAS PVE RAID",
    ["illusorybias pve"]      = "ILLUSORYBIAS PVE RAID",
    ["ms. herman"]            = "ILLUSORYBIAS PVE RAID",
    ["ms herman"]             = "ILLUSORYBIAS PVE RAID",
    ["pve"]                   = "ILLUSORYBIAS PVE RAID",
    ["raid"]                  = "ILLUSORYBIAS PVE RAID",
    ["archon"]                = "ARCHON.GG",
    ["archon.gg"]             = "ARCHON.GG",
    ["mobalytics"]            = "MOBALYTICS.GG",
    ["mobalytics.gg"]         = "MOBALYTICS.GG",
    ["maxroll"]               = "MAXROLL.GG",
    ["maxroll.gg"]            = "MAXROLL.GG",
    ["wowhead"]               = "WOWHEAD.COM/FOREVER",
    ["wowhead.com"]           = "WOWHEAD.COM/FOREVER",
    ["wowhead.com/forever"]   = "WOWHEAD.COM/FOREVER",
    ["icy veins"]             = "WOWHEAD.COM/FOREVER",
    ["murlok.io"]             = "WOWFOREVERMETA.IO",
    ["wowforevermeta"]        = "WOWFOREVERMETA.IO",
    ["wowforevermeta.io"]     = "WOWFOREVERMETA.IO",
}

-- All 27 WoW Forever (Interface 16001) class specs with canonical 51/51 allocations & IllusoryBias roster slots
-- 27 specs x 7 sources = 189 core guides + 20 specialized IllusoryBias PvP/PvE-Raid roster variants = 209 total guides
local CORE_27_SPECS = {
    -- WARRIOR
    { class = "WARRIOR", spec = "Arms",          fileSlug = "Warrior_Arms",          pveAlloc = "31/20/0", pvpAlloc = "31/20/0", role = "Melee DPS",  buildId = "arms_lvl",     pvpBuildId = "arms_pvp",     slot = "H01", updated = "2026-12-15", notes = "Dec 15: Dedicated Arms PvP (31/20/0 Imp. Charge 2/2 + Imp. Hamstring 3/3 + Piercing Howl + Imp. Execute 2/2); Furious Precision is Off-Hand Hit only." },
    { class = "WARRIOR", spec = "Fury",          fileSlug = "Warrior_Fury",          pveAlloc = "17/34/0", pvpAlloc = "17/34/0", role = "Melee DPS",  buildId = "fury_pve",     slot = "H02", updated = "2026-12-15", notes = "Dec 15: Full 8% yellow Raid Hit from gear (Furious Precision applies to Off-Hand Hit only)." },
    { class = "WARRIOR", spec = "Protection",    fileSlug = "Warrior_Protection",    pveAlloc = "11/5/35", pvpAlloc = "11/5/35", role = "Tank",       buildId = "prot_warr",    slot = "H03", updated = "2026-12-15" },
    -- PALADIN
    { class = "PALADIN", spec = "Holy",          fileSlug = "Paladin_Holy",          pveAlloc = "31/20/0", pvpAlloc = "31/14/6", role = "Healer",     buildId = "pal_holy_pve", pvpBuildId = "pal_holy_pvp", slot = "A01", updated = "2026-12-15", notes = "Dec 15: Legal Reverence 2 -> Illumination 5 + Holy Shock (+20%) + Light's Vigil; Arena PvP 31/14/6 w/ Imp. HoJ 3/3 + Guardian's Favor 2/2." },
    { class = "PALADIN", spec = "Protection",    fileSlug = "Paladin_Protection",    pveAlloc = "0/39/12", pvpAlloc = "0/25/26", role = "Tank",       buildId = "prot_pve",     pvpBuildId = "pal_pvp",      slot = "A02", updated = "2026-12-15", notes = "Dec 15: 1-hour Oath of Light; JoC does not proc weapon enchants/on-hit; Precision 3/3 covers Melee & Judgement Hit." },
    { class = "PALADIN", spec = "Retribution",   fileSlug = "Paladin_Retribution",   pveAlloc = "12/8/31", pvpAlloc = "21/0/30", role = "Melee DPS",  buildId = "ret_lvl",      pvpBuildId = "pal_shock_pvp",slot = "A03", updated = "2026-12-15", notes = "Dec 15: #1 Offensive Paladin PvP is 21/0/30 Shockadin (Holy Shock +20% + Divine Favor + Repentance + Vengeance 3/3); Libram of Law (+4% JoC)." },
    -- HUNTER
    { class = "HUNTER",  spec = "Beast Mastery", fileSlug = "Hunter_BeastMastery",   pveAlloc = "31/20/0", pvpAlloc = "31/20/0", role = "Ranged DPS", buildId = "bm_lvl",       slot = "H04", updated = "2026-12-15", notes = "Dec 15: Deadly Aspects 5/5 + Bestial Wrath; Pet Hit scales from Ranged Hit (+25% Pet HP & Mend Pet); Explosive Trap triggers Entrapment." },
    { class = "HUNTER",  spec = "Marksmanship",  fileSlug = "Hunter_Marksmanship",   pveAlloc = "5/31/15", pvpAlloc = "0/27/24", role = "Ranged DPS", buildId = "mm_pve",       pvpBuildId = "hunt_pvp",     slot = "H05", updated = "2026-12-15", notes = "Dec 15: Upgraded 5/31/15 Raid (Deadly Aspects 5/5 + Surefooted 3/3) & 0/27/24 MM/Surv PvP Champion (Barrage + Scatter + Strider Kick)." },
    { class = "HUNTER",  spec = "Survival",      fileSlug = "Hunter_Survival",       pveAlloc = "0/20/31", pvpAlloc = "0/27/24", role = "Ranged DPS", buildId = "surv_pve",     pvpBuildId = "hunt_pvp",     slot = "H06", updated = "2026-12-15", notes = "Dec 15: Dedicated 0/20/31 Survival Pet-Weave (#1 Phase 1 Raid DPS) + 0/27/24 MM/Surv Heavy Burst PvP (Surefooted 3/3 = +3% Ranged/Pet Hit)." },
    -- ROGUE
    { class = "ROGUE",   spec = "Assassination", fileSlug = "Rogue_Assassination",   pveAlloc = "31/20/0", pvpAlloc = "31/0/20", role = "Melee DPS",  buildId = "assa_pve",     pvpBuildId = "assa_pvp",     slot = "H07", updated = "2026-12-15", notes = "Dec 15: Dedicated Assassination Mutilate (31/20/0 Raid w/ Precision 3/3 + Seal Fate; 31/0/20 PvP w/ Cold Blood + Dirty Deeds + Grimstitch 3pc)." },
    { class = "ROGUE",   spec = "Combat",        fileSlug = "Rogue_Combat",          pveAlloc = "16/35/0", pvpAlloc = "16/35/0", role = "Melee DPS",  buildId = "combat_lvl",   slot = "H08", updated = "2026-12-15", notes = "Dec 15: Legal 16/35/0 Combat Swords (Precision 3/3 + Weapon Expertise 2/2 + Lethality 2/2); A-Tier Phase 1 cleave/DPS." },
    { class = "ROGUE",   spec = "Subtlety",      fileSlug = "Rogue_Subtlety",        pveAlloc = "21/0/30", pvpAlloc = "21/0/30", role = "PvP",        buildId = "rogue_pvp",    slot = "H09", updated = "2026-12-15", notes = "Dec 15: Legal 21/0/30 Subtlety Hemo (Boot Knife 5/5 + Lethality 2/2 + Cold Blood + Prep) -- S-Tier P1 Raid DPS + premier PvP control." },
    -- PRIEST
    { class = "PRIEST",  spec = "Discipline",    fileSlug = "Priest_Discipline",     pveAlloc = "31/20/0", pvpAlloc = "26/25/0", role = "Healer",     buildId = "disc_pve",     pvpBuildId = "disc_pvp",     slot = "H10", updated = "2026-12-15", notes = "Dec 15: Dedicated Discipline 31/20/0 Raid (PI + Penance + Soul Warding) & 26/25/0 Arena PvP; Magician's Cord (272393); Shadow Focus 1%/rank." },
    { class = "PRIEST",  spec = "Holy",          fileSlug = "Priest_Holy",           pveAlloc = "20/31/0", pvpAlloc = "26/25/0", role = "Healer",     buildId = "holy_pve",     pvpBuildId = "disc_pvp",     slot = "H11", updated = "2026-12-15", notes = "Dec 15: Upgraded 20/31/0 Holy Raid (Prayer of Mending + Soul Warding); Holy Precision grants +6%/rank Holy Hit; Chastise usable in Shadowform." },
    { class = "PRIEST",  spec = "Shadow",        fileSlug = "Priest_Shadow",         pveAlloc = "14/0/37", pvpAlloc = "16/0/35", role = "Caster DPS", buildId = "shadow_lvl",   pvpBuildId = "priest_pvp",   slot = "H12", updated = "2026-12-15", notes = "Dec 15: Upgraded 14/0/37 Raid & 16/0/35 PvP (Soul Warding + Silent Resolve 3/3 + Imp. Mind Flay 2/2 + Shadow Focus 3/5 = 3% PvP Hit)." },
    -- SHAMAN
    { class = "SHAMAN",  spec = "Elemental",     fileSlug = "Shaman_Elemental",      pveAlloc = "31/0/20", pvpAlloc = "30/0/21", role = "Caster DPS", buildId = "ele_pve",      pvpBuildId = "ele_pvp",      slot = "H13", updated = "2026-12-15", notes = "Dec 15: Fixed 31/0/20 Raid (Tidal Mastery 5/5 + Lightning Mastery) & new 30/0/21 Ele/NS PvP Champion (+31.1% score); zero Ele hit talents; Totem of Urgency (279249)." },
    { class = "SHAMAN",  spec = "Enhancement",   fileSlug = "Shaman_Enhancement",    pveAlloc = "0/39/12", pvpAlloc = "0/39/12", role = "Melee DPS",  buildId = "enh_lvl",      slot = "H14", updated = "2026-12-15", notes = "Dec 15: Totem of the Maelstrom / Totem of Urgency (279249); Flurry ignores WF Totem swings; Maelstrom Weapon grants +1/3/5/7/9% Spell Hit." },
    { class = "SHAMAN",  spec = "Restoration",   fileSlug = "Shaman_Restoration",    pveAlloc = "0/5/46",  pveRole = "Healer", pvpAlloc = "0/5/46", role = "Healer", buildId = "resto_pve", slot = "H15", updated = "2026-12-15", notes = "Dec 15: Legal 0/5/46 Chain Heal / Riptide (Healing Way 3/3 prereq satisfied); Totem of the Maelstrom / Totem of Urgency (279249)." },
    -- MAGE
    { class = "MAGE",    spec = "Arcane",        fileSlug = "Mage_Arcane",           pveAlloc = "31/17/3", pvpAlloc = "31/0/20", role = "Caster DPS", buildId = "arc_pve",      pvpBuildId = "arc_pvp",      slot = "H16", updated = "2026-12-15", notes = "Dec 15: Upgraded 31/17/3 Raid (Precision 3/3 = +6% ALL Spell Hit!) & 31/0/20 Arcane/Frost BG Burst (AP + PoM + Imp CS 4s Silence + Shatter)." },
    { class = "MAGE",    spec = "Fire",          fileSlug = "Mage_Fire",             pveAlloc = "15/33/3", pvpAlloc = "15/34/2", role = "Caster DPS", buildId = "fire_pve",     pvpBuildId = "fire_pvp",     slot = "A04", updated = "2026-12-15", notes = "Dec 15: Dedicated 15/33/3 Fire Raid (#1 Mage Raid DPS w/ Precision 3/3 = +6% ALL Hit!) & 15/34/2 Fire PvP (Impact + Blast Wave + Combustion)." },
    { class = "MAGE",    spec = "Frost",         fileSlug = "Mage_Frost",            pveAlloc = "12/5/34", pvpAlloc = "17/0/34", role = "Caster DPS", buildId = "frost_lvl",    pvpBuildId = "mage_pvp",     slot = "H17", updated = "2026-12-15", notes = "Dec 15: Legal 12/5/34 Frost Raid (replacing impossible 0/0/51) & 17/0/34 Deep Frost PvP Champion (Imp CS 2/2 4s Silence + Precision 2/3 = 4% Hit)." },
    -- WARLOCK
    { class = "WARLOCK", spec = "Affliction",    fileSlug = "Warlock_Affliction",    pveAlloc = "36/15/0", pvpAlloc = "31/9/11", role = "Caster DPS", buildId = "aff_raid",     pvpBuildId = "aff_pvp",      slot = "H18", updated = "2026-12-15", notes = "Dec 15: 36/15/0 DS+Wrack Raid & 31/9/11 Molten Skin PvP Champion; Suppression = 1% ALL Spell Hit/rank (3/5 = 3% PvP, 5/5 = 5% Raid); Pandemic 2.0x DoTs." },
    { class = "WARLOCK", spec = "Demonology",    fileSlug = "Warlock_Demonology",    pveAlloc = "5/31/15", pvpAlloc = "30/21/0", role = "Caster DPS", buildId = "demo_pve",     pvpBuildId = "lock_pvp",     slot = "A05", updated = "2026-12-15", notes = "Dec 15: Upgraded 5/31/15 Demo Pact+Ruin Raid (+39.2 DPS) & 30/21/0 SM+Soul Link 1v1 PvP King (11,691 EHP); +25% Pet HP & Health Funnel." },
    { class = "WARLOCK", spec = "Destruction",   fileSlug = "Warlock_Destruction",   pveAlloc = "5/15/31", pvpAlloc = "3/12/36", role = "Caster DPS", buildId = "destro_pve",   pvpBuildId = "destro_pvp",   slot = "A06", updated = "2026-12-15", notes = "Dec 15: Dedicated 5/15/31 DS+Incinerate Raid (+117.2 DPS) & 3/12/36 Molten Skin Destro PvP (+1,157 EHP); Magician's Cord (272393) Pre-Raid Waist BiS." },
    -- DRUID
    { class = "DRUID",   spec = "Balance",       fileSlug = "Druid_Balance",         pveAlloc = "31/0/20", pvpAlloc = "30/0/21", role = "Caster DPS", buildId = "bal_pve",      pvpBuildId = "bal_pvp",      slot = "A07", updated = "2026-12-15", notes = "Dec 15: Legal 31/0/20 Moonkin (Moon and Stars Row 2 max 2!) & 30/0/21 Balance/NS PvP; zero Druid hit talents (16% Raid / 3% PvP from gear)." },
    { class = "DRUID",   spec = "Feral",         fileSlug = "Druid_Feral",           pveAlloc = "0/39/12", pvpAlloc = "0/30/21", role = "Feral DPS / Tank", buildId = "feral_lvl",pvpBuildId = "feral_pvp",   slot = "A08", updated = "2026-12-15", notes = "Dec 15: Fixed 0/39/12 Feral (Naturalist 5/5 = +11.7% Cat DPS & Bear TPS!) & 0/30/21 Feral/NS PvP Bruiser; Idol of Brutality (23198)." },
    { class = "DRUID",   spec = "Restoration",   fileSlug = "Druid_Restoration",     pveAlloc = "11/0/40", pvpAlloc = "0/20/31", role = "Healer",     buildId = "druid_resto_pve", pvpBuildId = "druid_pvp", slot = "A09", updated = "2026-12-15", notes = "Dec 15: Fixed 11/0/40 Resto Raid (Bloom 1 + Living Spirit 3 + Wild Growth 1 + Moon and Stars 2) & 0/20/31 Legal Hybrid FC PvP." },
}

-- 20 Additional IllusoryBias Master Roster Variant Guides (10 PvP + 10 PvE/Raid) bringing total to exactly 209 guides
local EXTRA_20_ROSTER_GUIDES = {
    -- 10 IllusoryBias PvP Roster Variants (01_IllusoryBias_PvP/)
    { sourceKey = "ILLUSORYBIAS PVP", class = "PALADIN", spec = "Shockadin Burst PvP",   fileSlug = "Paladin_ReckoningRet_PvP", alloc = "21/0/30", role = "PvP", buildId = "pal_shock_pvp", slot = "A10", updated = "2026-12-15", notes = "Dec 15: #1 Offensive Paladin PvP Champion (80.0 vs 49.4) -- Holy Shock (+20%) + Divine Favor + Repentance + Vengeance 3/3; Libram of Law (+4% JoC)." },
    { sourceKey = "ILLUSORYBIAS PVP", class = "WARLOCK", spec = "SL Nightfall PvP",      fileSlug = "Warlock_SLNightfall_PvP",  alloc = "30/21/0", role = "PvP", buildId = "lock_pvp",      slot = "A11", updated = "2026-12-15", notes = "Dec 15: 30/21/0 SM + Soul Link + Pandemic 3/3 + CoEx + Fel Domination (11,691 EHP 1v1/WPvP King); +25% Pet HP & Health Funnel." },
    { sourceKey = "ILLUSORYBIAS PVP", class = "DRUID",   spec = "Hybrid Flag Carrier",   fileSlug = "Druid_FlagCarrier_PvP",    alloc = "0/20/31", role = "PvP", buildId = "druid_pvp",     slot = "A12", updated = "2026-12-15", notes = "Dec 15: Legal 0/20/31 Hybrid FC (Feral Charge + Naturalist 5/5 -> NS + Bloom 1 + Swiftmend + Wild Growth 1); Warden Staff (943) + Idol of Brutality (23198)." },
    { sourceKey = "ILLUSORYBIAS PVP", class = "HUNTER",  spec = "MM Survival Scatter",   fileSlug = "Hunter_MMSurvival_PvP",    alloc = "0/27/24", role = "PvP", buildId = "hunt_pvp",      slot = "A13", updated = "2026-12-15", notes = "Dec 15: Recalculated 0/27/24 MM/Surv Heavy Burst (Barrage 3/3 + Scatter + Surefooted 3/3 + Strider Kick); Pet Hit scales from Ranged Hit." },
    { sourceKey = "ILLUSORYBIAS PVP", class = "MAGE",    spec = "Frost Shatter PvP",     fileSlug = "Mage_FrostShatter_PvP",    alloc = "17/0/34", role = "PvP", buildId = "mage_pvp",      slot = "A14", updated = "2026-12-15", notes = "Dec 15: Recalculated 17/0/34 Deep Frost PvP Champion (Improved Counterspell 2/2 4s Silence + Precision 2/3 = 4% ALL Hit + Ice Barrier)." },
    { sourceKey = "ILLUSORYBIAS PVP", class = "PRIEST",  spec = "Shadow Silence PvP",    fileSlug = "Priest_ShadowSilence_PvP", alloc = "16/0/35", role = "PvP", buildId = "priest_pvp",    slot = "A15", updated = "2026-12-15", notes = "Dec 15: Recalculated 16/0/35 Shadow PvP (Soul Warding + Silent Resolve 3/3 + Imp. Mind Flay 2/2 + Shadow Focus 3/5 = 3% Hit + Silence)." },
    { sourceKey = "ILLUSORYBIAS PVP", class = "ROGUE",   spec = "Hemo Prep PvP",         fileSlug = "Rogue_HemoPrep_PvP",       alloc = "21/0/30", role = "PvP", buildId = "rogue_pvp",     slot = "A16", updated = "2026-12-15", notes = "Dec 15: Legal 21/0/30 Subtlety Hemo (Boot Knife 5/5 + Lethality 2/2 + Cold Blood + Prep) -- S-Tier P1 Raid DPS + premier PvP control." },
    { sourceKey = "ILLUSORYBIAS PVP", class = "SHAMAN",  spec = "Ele NS Burst PvP",      fileSlug = "Shaman_EleNSBurst_PvP",    alloc = "30/0/21", role = "PvP", buildId = "ele_pvp",       slot = "A17", updated = "2026-12-15", notes = "Dec 15: True 30/0/21 Ele/NS Burst PvP (+31.1% score -- Nature's Swiftness + Earthbound + Tidal Mastery 5/5); Totem of Urgency (279249)." },
    { sourceKey = "ILLUSORYBIAS PVP", class = "WARRIOR", spec = "Arms Mortal Strike PvP",fileSlug = "Warrior_ArmsMS_PvP",       alloc = "31/20/0", role = "PvP", buildId = "arms_pvp",      slot = "A18", updated = "2026-12-15", notes = "Dec 15: Dedicated 31/20/0 Arms PvP (Imp. Charge 2/2 + Imp. Hamstring 3/3 + Piercing Howl + Imp. Execute 2/2); full 5% PvP Hit from gear." },
    { sourceKey = "ILLUSORYBIAS PVP", class = "PALADIN", spec = "Holy Shock Arena PvP",  fileSlug = "Paladin_HolyArena_PvP",    alloc = "31/14/6", role = "PvP", buildId = "pal_holy_pvp",  slot = "A19", updated = "2026-12-15", notes = "Dec 15: Upgraded 31/14/6 Holy Shock Arena PvP (Light's Vigil + Holy Shock +20% + Imp. HoJ 3/3 + Guardian's Favor 2/2)." },

    -- 10 IllusoryBias PvE / Raid Roster Variants (02_IllusoryBias_PvE_Raid/)
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "WARRIOR", spec = "Protection Raid Tank",  fileSlug = "Warrior_FuryProt_Raid",    alloc = "11/5/35", role = "Tank",       buildId = "prot_warr", slot = "A20", updated = "2026-12-15", notes = "Dec 15: Deep Protection Raid Tank (11/5/35 Shield Slam + Bastion 5/5 + Last Stand)." },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "PALADIN", spec = "Prot AoE Tank Raid",    fileSlug = "Paladin_ProtAoE_Raid",     alloc = "0/39/12", role = "Tank",       buildId = "prot_pve",  slot = "A21", updated = "2026-12-15", notes = "Dec 15: 1-hr Oath of Light; JoC does not proc weapon enchants/on-hit; Precision 3/3 covers Melee & Judgement Hit." },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "DRUID",   spec = "Feral Bear Tank Raid",  fileSlug = "Druid_BearTank_Raid",      alloc = "0/39/12", role = "Tank",       buildId = "feral_lvl", slot = "A22", updated = "2026-12-15", notes = "Dec 15: Naturalist 5/5 (+10% physical dmg = +11.7% Bear TPS!) + 15 HP/Stam (>20) Bear EHP scaling." },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "HUNTER",  spec = "MM Trueshot Raid",      fileSlug = "Hunter_MMTrueshot_Raid",   alloc = "5/31/15", role = "Ranged DPS", buildId = "mm_pve",    slot = "A23", updated = "2026-12-15", notes = "Dec 15: Upgraded 5/31/15 MM Raid (Deadly Aspects 5/5 + Sniper Shot + Surefooted 3/3); Pet Hit scales from Ranged Hit." },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "MAGE",    spec = "Arcane Fire Raid",      fileSlug = "Mage_ArcaneFire_Raid",     alloc = "31/17/3", role = "Caster DPS", buildId = "arc_pve",   slot = "A24", updated = "2026-12-15", notes = "Dec 15: Upgraded 31/17/3 Arcane/Fire Raid adding Frost Precision 3/3 (+6% ALL Spell Hit = +37.7 DPS!)." },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "PRIEST",  spec = "Holy PoM Raid",         fileSlug = "Priest_HolyDisc_Raid",     alloc = "20/31/0", role = "Healer",     buildId = "holy_pve",  slot = "A25", updated = "2026-12-15", notes = "Dec 15: Upgraded 20/31/0 Holy Raid (Prayer of Mending + Spirit of Redemption + Soul Warding); Magician's Cord (272393)." },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "ROGUE",   spec = "Combat Swords Raid",    fileSlug = "Rogue_CombatSwords_Raid",  alloc = "16/35/0", role = "Melee DPS",  buildId = "combat_lvl",slot = "A26", updated = "2026-12-15", notes = "Dec 15: Legal 16/35/0 Combat Swords (Precision 3/3 + Weapon Expertise 2/2 + Lethality 2/2); Barrow Deeps / Hyjal Summit." },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "SHAMAN",  spec = "Resto Chain Heal Raid", fileSlug = "Shaman_RestoChain_Raid",   alloc = "0/5/46",  role = "Healer",     buildId = "resto_pve", slot = "H19", updated = "2026-12-15", notes = "Dec 15: Legal 0/5/46 Chain Heal / Riptide (Healing Way 3/3 prereq satisfied); Totem of the Maelstrom." },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "WARLOCK", spec = "Demo Pact Solo Raid",   fileSlug = "Warlock_DemoPact_Raid",    alloc = "5/31/15", role = "Caster DPS", buildId = "demo_pve",  slot = "H20", updated = "2026-12-15", notes = "Dec 15: Upgraded 5/31/15 Demo Pact+Ruin Raid (Suppression 5/5 + Demonic Pact + Ruin 5/5); Magician's Cord (272393)." },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "HUNTER",  spec = "BM Wave Leveling",      fileSlug = "Hunter_BMLeveling_PvE",    alloc = "31/20/0", role = "Ranged DPS", buildId = "bm_lvl",    slot = "H21", updated = "2026-12-15", notes = "Dec 15: Deadly Aspects 5/5 + Bestial Wrath; Pet Hit scales from Ranged Hit (+25% Pet HP/Mend); Explosive Trap triggers Entrapment." },
}

-- November 2026 WoW: Forever (Interface 16001) Live Build & General Reference Entries
local NOVEMBER_2026_GUIDES = {
    -- Class Leveling & Spec Builds (Nov 2026)
    {
        sourceKey = "MOBALYTICS.GG",
        class = "WARLOCK",
        spec = "Affliction / Demo Leveling",
        fileSlug = "Warlock_AfflictionDemo_Leveling",
        alloc = "40/11/0",
        role = "Caster DPS",
        buildId = "aff_lvl",
        url = "https://mobalytics.gg/wow",
        updated = "2026-11",
        notes = "WoW Forever 40/11/0 Affliction/Demonology drain-tank leveling build.",
    },
    {
        sourceKey = "WOWFOREVERMETA.IO",
        class = "WARLOCK",
        spec = "Affliction Leveling",
        fileSlug = "Warlock_Affliction_44-7-0_Leveling",
        alloc = "44/7/0",
        role = "Caster DPS",
        buildId = "aff_44_7_lvl",
        url = "https://wowforevermeta.io/",
        updated = "2026-11",
        notes = "WoW Forever 44/7/0 deep Affliction solo & quest leveling build.",
    },
    {
        sourceKey = "MAXROLL.GG",
        class = "HUNTER",
        spec = "Beast Mastery Leveling",
        fileSlug = "Hunter_BeastMastery_31-20-0_Leveling",
        alloc = "31/20/0",
        role = "Ranged DPS",
        buildId = "bm_lvl",
        url = "https://maxroll.gg/wow",
        updated = "2026-11",
        notes = "WoW Forever 31/20/0 Beast Mastery leveling guide (Bestial Wrath + Trueshot Aura).",
    },
    {
        sourceKey = "WOWFOREVERMETA.IO",
        class = "PALADIN",
        spec = "Retribution Leveling",
        fileSlug = "Paladin_Retribution_12-8-31_Leveling",
        alloc = "12/8/31",
        role = "Melee DPS",
        buildId = "ret_lvl",
        url = "https://wowforevermeta.io/",
        updated = "2026-11",
        notes = "WoW Forever 12/8/31 Retribution leveling guide (Precision 3/3 + Unsealed Wrath).",
    },
    {
        sourceKey = "MOBALYTICS.GG",
        class = "PALADIN",
        spec = "Protection Tank",
        fileSlug = "Paladin_Protection_0-39-12_Tank",
        alloc = "0/39/12",
        role = "Tank",
        buildId = "prot_pve",
        url = "https://mobalytics.gg/wow",
        updated = "2026-11",
        notes = "WoW Forever 0/39/12 Protection Paladin dungeon & raid tanking build.",
    },
    {
        sourceKey = "MAXROLL.GG",
        class = "MAGE",
        spec = "Frost Leveling Hybrid",
        fileSlug = "Mage_Frost_32-16-3_Leveling",
        alloc = "16/3/32",
        role = "Caster DPS",
        buildId = "frost_32_16_3",
        url = "https://maxroll.gg/wow",
        updated = "2026-11",
        notes = "WoW Forever 16/3/32 Frost leveling hybrid (16 Arcane / 3 Fire / 32 Frost for sustain & burst).",
    },
    {
        sourceKey = "WOWFOREVERMETA.IO",
        class = "SHAMAN",
        spec = "Enhancement Leveling (4/36/11)",
        fileSlug = "Shaman_Enhancement_4-36-11_Leveling",
        alloc = "4/36/11",
        role = "Melee DPS",
        buildId = "enh_4_36_11",
        url = "https://wowforevermeta.io/",
        updated = "2026-11-26",
        notes = "WoW Forever 4/36/11 Enhancement: Maelstrom Weapon (+1/3/5/7/9% Spell Hit) scales with main-hand weapon speed & Windfury procs — use slow MH weapons.",
    },
    {
        sourceKey = "MOBALYTICS.GG",
        class = "SHAMAN",
        spec = "Enhancement Leveling (7/33/11)",
        fileSlug = "Shaman_Enhancement_7-33-11_Leveling",
        alloc = "7/33/11",
        role = "Melee DPS",
        buildId = "enh_7_33_11",
        url = "https://mobalytics.gg/wow",
        updated = "2026-11-26",
        notes = "WoW Forever 7/33/11 Enhancement: Maelstrom Weapon (+1/3/5/7/9% Spell Hit) scales with main-hand weapon speed & Windfury procs; pairs Stormstrike with Concussion 5/5.",
    },
    {
        sourceKey = "WOWFOREVERMETA.IO",
        class = "DRUID",
        spec = "Balance PvE (Dec 2026)",
        fileSlug = "Druid_Balance_31-0-20_StarlightWrath",
        alloc = "31/0/20",
        role = "Caster DPS",
        buildId = "bal_pve",
        url = "https://wowforevermeta.io/",
        updated = "2026-12-12",
        notes = "Updated Dec 2026 for live Forever 16001 Starlight Wrath / passive Eclipse / Moonkin Form Phase 1 raid meta.",
    },
    {
        sourceKey = "MOBALYTICS.GG",
        class = "DRUID",
        spec = "Restoration PvE (Dec 2026)",
        fileSlug = "Druid_Restoration_11-0-40_StarlightWrath",
        alloc = "11/0/40",
        role = "Healer",
        buildId = "druid_resto_pve",
        url = "https://mobalytics.gg/wow",
        updated = "2026-12-12",
        notes = "Updated Dec 2026 for live Forever 16001 (11 Balance Starlight Wrath/Moon and Stars/Moonglow + 40 Restoration).",
    },

    -- Late-November 2026 Ms. Herman WoW: Forever Class Leveling & Lv 60 Guides (Nov 23-28, 2026)
    {
        sourceKey = "MAXROLL.GG",
        class = "MAGE",
        spec = "Mage Leveling (Nov 27)",
        fileSlug = "Mage_Leveling_Nov27",
        alloc = "16/3/32",
        role = "Caster DPS",
        buildId = "frost_32_16_3",
        url = "https://maxroll.gg/wow",
        updated = "2026-11-27",
        notes = "Nov 27, 2026 Mage Leveling Guide (16 Arcane / 3 Fire / 32 Frost hybrid sustain & Shatter burst).",
    },
    {
        sourceKey = "WOWFOREVERMETA.IO",
        class = "MAGE",
        spec = "Arcane Mage Lv 60 Raid",
        fileSlug = "Mage_Arcane_Lv60_Raid",
        alloc = "31/20/0",
        role = "Caster DPS",
        buildId = "arc_pve",
        url = "https://wowforevermeta.io/",
        updated = "2026-11-27",
        notes = "Lv 60 Arcane/Fire Raid DPS (16% Lv 63 Boss Spell Hit cap, Missile Barrage & Arcane Power burst).",
    },
    {
        sourceKey = "ILLUSORYBIAS PVE RAID",
        class = "MAGE",
        spec = "Frost Mage AoE Leveling",
        fileSlug = "Mage_Frost_AoE_Leveling",
        alloc = "0/0/51",
        role = "Caster DPS",
        buildId = "frost_lvl",
        url = nil,
        updated = "2026-11-27",
        notes = "Nov 27, 2026 Pure Frost leveling & AoE grinding build (Precision 3/3 + Ice Barrier).",
    },
    {
        sourceKey = "MAXROLL.GG",
        class = "PALADIN",
        spec = "Paladin Leveling (Nov 24)",
        fileSlug = "Paladin_Leveling_Nov24",
        alloc = "12/8/31",
        role = "Melee DPS",
        buildId = "ret_lvl",
        url = "https://maxroll.gg/wow",
        updated = "2026-11-24",
        notes = "Nov 24, 2026 Paladin Leveling: Paladin Judgement uses the Ranged Hit table in WoW Forever (Precision 3/3 + gear hit).",
    },
    {
        sourceKey = "ILLUSORYBIAS PVP",
        class = "PALADIN",
        spec = "Retribution PvP Lv 60 (Nov 28)",
        fileSlug = "Paladin_RetPvP_Lv60_Nov28",
        alloc = "0/25/26",
        role = "PvP",
        buildId = "pal_pvp",
        url = nil,
        updated = "2026-11-28",
        notes = "Nov 28, 2026 Ret PvP Lv 60: 5% PvP Hit cap; Paladin Judgement uses the Ranged Hit table in WoW Forever.",
    },
    {
        sourceKey = "ILLUSORYBIAS PVE RAID",
        class = "PALADIN",
        spec = "Protection Paladin Lv 60 Tank",
        fileSlug = "Paladin_Protection_Lv60_Tank",
        alloc = "0/39/12",
        role = "Tank",
        buildId = "prot_pve",
        url = nil,
        updated = "2026-11-28",
        notes = "Lv 60 Prot Tank: 440 Defense crit-immunity, 9% Raid Boss Hit / 6.5% Expertise; Paladin Judgement uses Ranged Hit.",
    },
    {
        sourceKey = "WOWFOREVERMETA.IO",
        class = "PALADIN",
        spec = "Retribution Paladin Lv 60 DPS",
        fileSlug = "Paladin_Retribution_Lv60_DPS",
        alloc = "12/8/31",
        role = "Melee DPS",
        buildId = "ret_lvl",
        url = "https://wowforevermeta.io/",
        updated = "2026-11-28",
        notes = "Lv 60 Ret DPS: 9% Raid Boss Hit / 6.5% Expertise soft cap; Paladin Judgement uses the Ranged Hit table.",
    },
    {
        sourceKey = "ILLUSORYBIAS PVE RAID",
        class = "PALADIN",
        spec = "Holy Paladin Lv 60 Raid Healer",
        fileSlug = "Paladin_Holy_Lv60_Raid",
        alloc = "31/20/0",
        role = "Healer",
        buildId = "pal_holy_pve",
        url = nil,
        updated = "2026-11-28",
        notes = "Lv 60 Holy Raid Healer (Illumination + Holy Shock + Blessing utility; Judgement uses Ranged Hit for seals).",
    },
    {
        sourceKey = "MAXROLL.GG",
        class = "WARLOCK",
        spec = "Warlock Leveling (Nov 23)",
        fileSlug = "Warlock_Leveling_Nov23",
        alloc = "40/11/0",
        role = "Caster DPS",
        buildId = "aff_lvl",
        url = "https://maxroll.gg/wow",
        updated = "2026-11-23",
        notes = "Nov 23, 2026 Warlock Leveling Guide: Drain-tanking Affliction/Demo 40/11/0 (Suppression 5/5 = +10% Affliction Hit).",
    },
    {
        sourceKey = "ILLUSORYBIAS PVE RAID",
        class = "WARLOCK",
        spec = "Affliction Leveling Plan (Nov 23)",
        fileSlug = "Warlock_Affliction_Leveling_Nov23",
        alloc = "44/7/0",
        role = "Caster DPS",
        buildId = "aff_44_7_lvl",
        url = nil,
        updated = "2026-11-23",
        notes = "Nov 23, 2026 Deep Affliction 44/7/0 leveling plan for nonstop multi-DoT pulls.",
    },
    {
        sourceKey = "MAXROLL.GG",
        class = "WARRIOR",
        spec = "Warrior Arms Leveling Plan",
        fileSlug = "Warrior_Arms_Leveling_Plan",
        alloc = "31/20/0",
        role = "Melee DPS",
        buildId = "arms_lvl",
        url = "https://maxroll.gg/wow",
        updated = "2026-11-26",
        notes = "Lv 10-60 Arms 2H leveling plan (Sweeping Strikes + Mortal Strike; 5% PvP / 6% Dung / 9% Raid Boss Hit).",
    },
    {
        sourceKey = "ILLUSORYBIAS PVE RAID",
        class = "WARRIOR",
        spec = "Warrior Fury / Prot Lv 60 Raid Plan",
        fileSlug = "Warrior_FuryProt_Lv60_Plan",
        alloc = "17/34/0",
        role = "Melee DPS",
        buildId = "fury_pve",
        url = nil,
        updated = "2026-11-26",
        notes = "Lv 60 Raid DPS (9% Raid Boss Hit / 6.5% Expertise soft cap) & Prot Raid Tank 11/5/35 (440 Defense crit-immunity).",
    },
    {
        sourceKey = "WOWFOREVERMETA.IO",
        class = "HUNTER",
        spec = "Hunter Marksmanship Lv 60 Raid Plan",
        fileSlug = "Hunter_MM_Lv60_Raid_Plan",
        alloc = "2/31/18",
        role = "Ranged DPS",
        buildId = "mm_pve",
        url = "https://wowforevermeta.io/",
        updated = "2026-11-26",
        notes = "Lv 60 MM Raid Plan: Surefooted 3/3 supplies +3% Ranged Hit (6% remaining gear Hit for 9% Lv 63 Boss cap).",
    },
    {
        sourceKey = "ILLUSORYBIAS PVE RAID",
        class = "ROGUE",
        spec = "Rogue Combat Leveling & Lv 60 Plan",
        fileSlug = "Rogue_Combat_Lv60_Plan",
        alloc = "16/35/0",
        role = "Melee DPS",
        buildId = "combat_lvl",
        url = nil,
        updated = "2026-11-26",
        notes = "Lv 10-60 & Raid Combat Swords: Precision 3/3 (+3% Hit), Weapon Expertise, and 6.5% Expertise soft cap.",
    },
    {
        sourceKey = "ILLUSORYBIAS PVP",
        class = "ROGUE",
        spec = "Rogue Subtlety PvP Lv 60 Plan",
        fileSlug = "Rogue_Subtlety_PvP_Lv60",
        alloc = "21/0/30",
        role = "PvP",
        buildId = "rogue_pvp",
        url = nil,
        updated = "2026-11-26",
        notes = "Lv 60 PvP Hemo/Prep Rogue: 5% PvP Hit cap + Preparation cooldown resets.",
    },
    {
        sourceKey = "WOWFOREVERMETA.IO",
        class = "PRIEST",
        spec = "Priest Shadow Leveling & Lv 60 Plan",
        fileSlug = "Priest_Shadow_Leveling_Lv60",
        alloc = "13/0/38",
        role = "Caster DPS",
        buildId = "shadow_lvl",
        url = "https://wowforevermeta.io/",
        updated = "2026-11-26",
        notes = "Spirit Tap + Shadow Focus 5/5 (+10% Shadow Hit, 6% gear Hit for Lv 63 Boss cap) leveling & endgame plan.",
    },
    {
        sourceKey = "ILLUSORYBIAS PVE RAID",
        class = "PRIEST",
        spec = "Priest Holy/Disc Lv 60 Raid Plan",
        fileSlug = "Priest_HolyDisc_Lv60_Raid",
        alloc = "21/30/0",
        role = "Healer",
        buildId = "holy_pve",
        url = nil,
        updated = "2026-11-26",
        notes = "Lv 60 Raid Healer: Penance, Inner Focus, Meditation & Spiritual Guidance scaling.",
    },
    {
        sourceKey = "ILLUSORYBIAS PVE RAID",
        class = "SHAMAN",
        spec = "Shaman Enhancement Lv 60 Raid Plan",
        fileSlug = "Shaman_Enhancement_Lv60_Raid",
        alloc = "0/39/12",
        role = "Melee DPS",
        buildId = "enh_lvl",
        url = nil,
        updated = "2026-11-26",
        notes = "WoW Forever Enhancement: Normalized Maelstrom Weapon (+1/3/5/7/9% Spell Hit) scales with main-hand weapon speed and Windfury procs — favor slow MH weapons (6.5% Expertise).",
    },
    {
        sourceKey = "MAXROLL.GG",
        class = "SHAMAN",
        spec = "Shaman Elemental & Resto Lv 60 Plan",
        fileSlug = "Shaman_EleResto_Lv60_Plan",
        alloc = "31/0/20",
        role = "Caster DPS",
        buildId = "ele_pve",
        url = "https://maxroll.gg/wow",
        updated = "2026-11-26",
        notes = "Lv 60 Elemental (31/0/20, 16% Spell Hit Boss cap) & Restoration (0/5/46 Chain Heal/Riptide) raid plans.",
    },
    {
        sourceKey = "ILLUSORYBIAS PVE RAID",
        class = "DRUID",
        spec = "Druid Feral Leveling & Tank Lv 60 Plan",
        fileSlug = "Druid_Feral_Lv60_Plan",
        alloc = "0/39/12",
        role = "Feral DPS / Tank",
        buildId = "feral_lvl",
        url = nil,
        updated = "2026-11-26",
        notes = "Lv 10-60 Cat/Bear leveling & Lv 60 tank plan (Nov 2026 hotfix: Rend and Tear applies on Pounce bleed; 9% Raid Hit / 6.5% Expertise / 440 Defense).",
    },

    -- General WoW: Forever Reference Guides (Nov 2026)
    {
        sourceKey = "WOWFOREVERMETA.IO",
        class = "GENERAL",
        spec = "Legacy System Guide",
        fileSlug = "WoWForever_Legacy_System",
        alloc = "Account-Wide",
        role = "Reference",
        buildId = "general_legacy_system",
        category = "General",
        url = "https://wowforevermeta.io/",
        updated = "2026-11",
        notes = "WoW Forever Legacy Tree, Legacy Talented 5/5 (+5 bonus talent points shifting Lv 10-60 to Lv 5-55), and account perks.",
    },
    {
        sourceKey = "MAXROLL.GG",
        class = "GENERAL",
        spec = "Level 60 Endgame Guide",
        fileSlug = "WoWForever_Level60_Endgame",
        alloc = "Lv 60-63 Caps",
        role = "Reference",
        buildId = "general_level60_endgame",
        category = "General",
        url = "https://maxroll.gg/wow",
        updated = "2026-11",
        notes = "Level 60 Endgame progression, Lv 62 Dungeon & Lv 63 Raid Boss Hit/Expertise/Defense caps, pre-BiS gearing & raids.",
    },
    {
        sourceKey = "ILLUSORYBIAS PVP",
        class = "GENERAL",
        spec = "PvP Overview Guide",
        fileSlug = "WoWForever_PvP_Overview",
        alloc = "Lv 60 PvP",
        role = "PvP",
        buildId = "general_pvp_overview",
        category = "General",
        url = nil,
        updated = "2026-11",
        notes = "WoW Forever PvP overview: Lv 60 Hit caps (5% Melee / 3% Spell), Battlegrounds, Honor ranking & class roles.",
    },
    {
        sourceKey = "MOBALYTICS.GG",
        class = "GENERAL",
        spec = "Riding & Mounts Guide",
        fileSlug = "WoWForever_Riding_And_Mounts",
        alloc = "Lv 40 / Lv 60",
        role = "Reference",
        buildId = "general_riding_mounts",
        category = "General",
        url = "https://mobalytics.gg/wow",
        updated = "2026-11",
        notes = "WoW Forever Riding & Mounts: Lv 40 Apprentice (60%) and Lv 60 Journeyman (100%) riding trainers, costs & faction discounts.",
    },
}

GI.guides = {}
GI.byClass = {}
GI.bySlot = {}
GI.bySource = {}
GI.byId = {}
GI.byPdf = {}
GI.generalGuides = {}

local function NormalizeKey(raw)
    if type(raw) ~= "string" then return nil end
    local trimmed = (string.gsub(raw, "^%s*(.-)%s*$", "%1"))
    if trimmed == "" then return nil end
    return trimmed
end

local function BuildStableGuideId(entry)
    local srcPart = string.gsub(tostring(entry.sourceKey or entry.sourceTag or "CUSTOM"), "[^%w]+", "_")
    local pdfPart = string.gsub(tostring(entry.pdf or entry.pdfFile or entry.spec or entry.index or "guide"), "[^%w_%-%.]+", "_")
    return "gi:" .. srcPart .. ":" .. pdfPart
end

local function AddGuideEntry(entry)
    if type(entry) ~= "table" then return end
    entry.sourceTag = entry.sourceTag or entry.sourceKey or "CUSTOM"
    entry.sourceKey = entry.sourceKey or entry.sourceTag
    entry.pdfFile = entry.pdfFile or entry.pdf or ""
    entry.pdf = entry.pdf or entry.pdfFile
    entry.id = entry.id or BuildStableGuideId(entry)

    table.insert(GI.guides, entry)
    GI.byId[entry.id] = entry
    if entry.pdfFile ~= "" then
        GI.byPdf[entry.pdfFile] = entry
    end

    local c = entry.classToken
    if c and c ~= "" then
        GI.byClass[c] = GI.byClass[c] or {}
        table.insert(GI.byClass[c], entry)
    end
    if c == "GENERAL" or entry.category == "General" then
        table.insert(GI.generalGuides, entry)
    end

    if entry.slot and entry.slot ~= "" then
        local sk = string.upper(entry.slot)
        GI.bySlot[sk] = GI.bySlot[sk] or {}
        table.insert(GI.bySlot[sk], entry)
    end

    local src = entry.sourceKey
    if src and src ~= "" then
        GI.bySource[src] = GI.bySource[src] or {}
        table.insert(GI.bySource[src], entry)
    end
end

-- Populate all 189 core guides (7 sources x 27 specs) + 20 roster variant guides = 209 Master Repository guides
local function BuildMasterGuideIndex()
    local seq = 0
    for _, srcKey in ipairs(SOURCE_ORDER) do
        local srcMeta = GI.sources[srcKey]
        local isPvP = (srcKey == "ILLUSORYBIAS PVP")
        local isIB = (srcKey == "ILLUSORYBIAS PVP" or srcKey == "ILLUSORYBIAS PVE RAID")
        for _, sp in ipairs(CORE_27_SPECS) do
            seq = seq + 1
            local alloc = isPvP and sp.pvpAlloc or sp.pveAlloc
            local allocSlug = string.gsub(alloc, "/", "-")
            local modeSlug = isPvP and "PvP" or "PvE"
            local slotPrefix = (isIB and sp.slot) and (sp.slot .. "_") or ""
            local pdfFile = string.format("%s%s%s_%s_%s_%s.pdf",
                srcMeta.folder, slotPrefix, sp.fileSlug, modeSlug, allocSlug, GI.PATCH)

            AddGuideEntry({
                index = seq,
                sourceKey = srcKey,
                folder = srcMeta.folder,
                classToken = sp.class,
                spec = sp.spec,
                buildId = (isPvP and sp.pvpBuildId) or sp.buildId,
                allocation = alloc .. " (51/51)",
                rawAlloc = alloc,
                slot = isIB and sp.slot or nil,
                role = isPvP and "PvP" or sp.role,
                pdf = pdfFile,
                url = srcMeta.url,
                updated = sp.updated,
                notes = sp.notes,
                patch = GI.PATCH,
            })
        end
    end

    for _, ex in ipairs(EXTRA_20_ROSTER_GUIDES) do
        seq = seq + 1
        local srcMeta = GI.sources[ex.sourceKey]
        local allocSlug = string.gsub(ex.alloc, "/", "-")
        local slotPrefix = ex.slot and (ex.slot .. "_") or ""
        local pdfFile = string.format("%s%s%s_%s_%s.pdf",
            srcMeta.folder, slotPrefix, ex.fileSlug, allocSlug, GI.PATCH)

        AddGuideEntry({
            index = seq,
            sourceKey = ex.sourceKey,
            folder = srcMeta.folder,
            classToken = ex.class,
            spec = ex.spec,
            buildId = ex.buildId,
            allocation = ex.alloc .. " (51/51)",
            rawAlloc = ex.alloc,
            slot = ex.slot,
            role = ex.role,
            pdf = pdfFile,
            url = ex.url or srcMeta.url,
            updated = ex.updated,
            notes = ex.notes,
            patch = GI.PATCH,
        })
    end

    for _, nov in ipairs(NOVEMBER_2026_GUIDES) do
        local srcMeta = GI.sources[nov.sourceKey]
        if type(srcMeta) == "table" then
            seq = seq + 1
            local allocRaw = tostring(nov.alloc or "51/51")
            local allocSlug = string.gsub(string.gsub(allocRaw, "/", "-"), "%s+", "_")
            local isClassBuild = (nov.class ~= "GENERAL")
            local allocDisplay = isClassBuild and (allocRaw .. " (51/51)") or allocRaw
            local pdfFile = string.format("%s%s_%s_%s.pdf",
                srcMeta.folder, tostring(nov.fileSlug or "Guide"), allocSlug, GI.PATCH)

            AddGuideEntry({
                index = seq,
                sourceKey = nov.sourceKey,
                folder = srcMeta.folder,
                classToken = nov.class,
                spec = nov.spec,
                buildId = nov.buildId,
                category = nov.category,
                allocation = allocDisplay,
                rawAlloc = allocRaw,
                slot = nov.slot,
                role = nov.role,
                pdf = pdfFile,
                url = nov.url or srcMeta.url,
                updated = nov.updated or "2026-11",
                notes = nov.notes,
                isNov2026 = true,
                patch = GI.PATCH,
            })
        end
    end
    GI.TOTAL_GUIDES = seq
end
BuildMasterGuideIndex()

-- ============================================================
-- NIL-SAFE PUBLIC LOOKUP API (WOWEngine.GuideIndex)
-- ============================================================

function GI:ResolveSourceKey(sourceKey)
    local clean = NormalizeKey(sourceKey)
    if not clean then return nil end
    local up = string.upper(clean)
    if GI.sources[up] then return up end
    local low = string.lower(clean)
    if SOURCE_ALIASES[low] then return SOURCE_ALIASES[low] end
    for k, meta in pairs(GI.sources) do
        if string.lower(meta.folder) == low or string.lower(meta.shortTag or "") == low then
            return k
        end
    end
    return nil
end

function GI:GetSourceLabel(sourceKey)
    local resolved = GI:ResolveSourceKey(sourceKey)
    if resolved and GI.sources[resolved] then
        return GI.sources[resolved].label
    end
    local clean = NormalizeKey(sourceKey)
    if clean then
        return string.upper(clean)
    end
    return "CUSTOM"
end

function GI:GetSourceFolder(sourceKey)
    local resolved = GI:ResolveSourceKey(sourceKey)
    if resolved and GI.sources[resolved] then
        return GI.sources[resolved].folder
    end
    return ""
end

function GI:GetSourceInfo(sourceKey)
    local resolved = GI:ResolveSourceKey(sourceKey)
    if resolved and GI.sources[resolved] then
        return GI.sources[resolved]
    end
    return nil
end

function GI:GetGuidesForClass(classToken)
    local clean = NormalizeKey(classToken)
    if not clean then return {} end
    local list = GI.byClass[string.upper(clean)]
    if type(list) ~= "table" then return {} end
    local copy = {}
    for i, entry in ipairs(list) do copy[i] = entry end
    return copy
end

function GI:GetGuidesForSlot(slotToken)
    local clean = NormalizeKey(slotToken)
    if not clean then return {} end
    local list = GI.bySlot[string.upper(clean)]
    if type(list) ~= "table" then return {} end
    local copy = {}
    for i, entry in ipairs(list) do copy[i] = entry end
    return copy
end

function GI:GetGeneralGuides()
    if type(GI.generalGuides) ~= "table" then return {} end
    local copy = {}
    for i, entry in ipairs(GI.generalGuides) do copy[i] = entry end
    return copy
end

function GI:GetGuideById(guideId)
    local clean = NormalizeKey(guideId)
    if not clean or type(GI.byId) ~= "table" then return nil end
    return GI.byId[clean]
end

function GI:GetGuideByPdf(pdfFile)
    local clean = NormalizeKey(pdfFile)
    if not clean or type(GI.byPdf) ~= "table" then return nil end
    return GI.byPdf[clean]
end

-- Returns a clean, deterministic, deduplicated rotation list for a class containing:
-- Ms. Herman / IllusoryBias PvE Raid & PvP specs first, followed by all third-party meta sources.
local SELECTOR_SOURCE_PRIORITY = {
    ["ILLUSORYBIAS PVE RAID"] = 1,
    ["ILLUSORYBIAS PVP"]      = 2,
    ["MAXROLL.GG"]            = 3,
    ["WOWFOREVERMETA.IO"]     = 4,
    ["MOBALYTICS.GG"]         = 5,
    ["ARCHON.GG"]             = 6,
    ["WOWHEAD.COM/FOREVER"]   = 7,
}

function GI:GetSelectorGuidesForClass(classToken)
    local clean = NormalizeKey(classToken)
    if not clean then return {} end
    local rawList = GI.byClass[string.upper(clean)]
    if type(rawList) ~= "table" or #rawList == 0 then return {} end

    -- Deduplicate identical (sourceTag, buildId/spec, rawAlloc) keeping the newest updated/Nov2026 entry
    local dedupMap = {}
    local dedupList = {}
    for _, g in ipairs(rawList) do
        if type(g) == "table" then
            local src = tostring(g.sourceTag or g.sourceKey or "CUSTOM")
            local specKey = string.lower(tostring(g.spec or g.buildId or ""))
            local allocKey = tostring(g.rawAlloc or g.allocation or "")
            local key = src .. "|" .. specKey .. "|" .. allocKey
            local existing = dedupMap[key]
            if not existing then
                dedupMap[key] = g
                table.insert(dedupList, g)
            elseif (g.isNov2026 and not existing.isNov2026)
                or (tostring(g.updated or "") > tostring(existing.updated or "")) then
                dedupMap[key] = g
                for i, cur in ipairs(dedupList) do
                    if cur == existing then
                        dedupList[i] = g
                        break
                    end
                end
            end
        end
    end

    table.sort(dedupList, function(a, b)
        local pa = SELECTOR_SOURCE_PRIORITY[a.sourceTag or a.sourceKey or ""] or 99
        local pb = SELECTOR_SOURCE_PRIORITY[b.sourceTag or b.sourceKey or ""] or 99
        if pa ~= pb then return pa < pb end
        local na = a.isNov2026 and 0 or 1
        local nb = b.isNov2026 and 0 or 1
        if na ~= nb then return na < nb end
        local ua = tostring(a.updated or "")
        local ub = tostring(b.updated or "")
        if ua ~= ub then return ua > ub end
        local sa = string.lower(tostring(a.spec or ""))
        local sb = string.lower(tostring(b.spec or ""))
        if sa ~= sb then return sa < sb end
        return (tonumber(a.index) or 0) < (tonumber(b.index) or 0)
    end)

    return dedupList
end

local function NormalizePlaystyle(raw)
    if type(raw) ~= "string" then return "all" end
    local low = string.lower((string.gsub(raw, "^%s*(.-)%s*$", "%1")))
    if low == "" or low == "all" or low == "any" or low == "meta" then return "all" end
    if low == "pvp" or low == "arena" or low == "bg" then return "pvp" end
    if low == "tank" or low == "dungeon" or low == "tank/dungeon" then return "tank" end
    if low == "raid" or low == "endgame" or low == "pve raid" then return "raid" end
    if low == "leveling" or low == "pve" or low == "solo" then return "leveling" end
    return "all"
end

function GI:GuideMatchesPlaystyle(entry, playstyle)
    if type(entry) ~= "table" then return false end
    local ps = NormalizePlaystyle(playstyle)
    if ps == "all" then return true end

    local roleLow = string.lower(tostring(entry.role or ""))
    local specLow = string.lower(tostring(entry.spec or ""))
    local srcTag = tostring(entry.sourceTag or entry.sourceKey or "")
    local bidLow = string.lower(tostring(entry.buildId or ""))
    local pdfLow = string.lower(tostring(entry.pdfFile or entry.pdf or ""))
    local noteLow = string.lower(tostring(entry.notes or ""))

    local isPvP = (roleLow == "pvp")
        or (srcTag == "ILLUSORYBIAS PVP")
        or (string.find(specLow, "pvp", 1, true) ~= nil)
        or (string.find(bidLow, "pvp", 1, true) ~= nil)
        or (string.find(pdfLow, "_pvp_", 1, true) ~= nil)

    if ps == "pvp" then
        return isPvP
    end
    if isPvP then
        return false
    end

    if ps == "tank" then
        return (string.find(roleLow, "tank", 1, true) ~= nil)
            or (string.find(specLow, "tank", 1, true) ~= nil)
            or (string.find(specLow, "prot", 1, true) ~= nil)
            or (string.find(specLow, "bear", 1, true) ~= nil)
            or (string.find(bidLow, "prot", 1, true) ~= nil)
            or (string.find(bidLow, "feral", 1, true) ~= nil)
            or (string.find(noteLow, "tank", 1, true) ~= nil)
    elseif ps == "leveling" then
        return (string.find(specLow, "level", 1, true) ~= nil)
            or (string.find(bidLow, "lvl", 1, true) ~= nil)
            or (string.find(pdfLow, "level", 1, true) ~= nil)
            or (string.find(noteLow, "level", 1, true) ~= nil)
            or (string.find(specLow, "aoe", 1, true) ~= nil)
            or (string.find(specLow, "solo", 1, true) ~= nil)
    elseif ps == "raid" then
        return (string.find(specLow, "raid", 1, true) ~= nil)
            or (string.find(specLow, "lv 60", 1, true) ~= nil)
            or (string.find(bidLow, "pve", 1, true) ~= nil)
            or (string.find(bidLow, "prot", 1, true) ~= nil)
            or (string.find(roleLow, "healer", 1, true) ~= nil)
            or (string.find(roleLow, "tank", 1, true) ~= nil)
            or (srcTag == "ILLUSORYBIAS PVE RAID")
            or (not isPvP)
    end
    return true
end

-- Returns (filteredGuides, exactCount, usedFallback) with nil/type guards & safe fallback if filter has 0 exact matches
function GI:GetFilteredGuidesForClass(classToken, playstyle, sourceFilter)
    local allGuides = GI:GetSelectorGuidesForClass(classToken)
    if type(allGuides) ~= "table" or #allGuides == 0 then
        return {}, 0, "none"
    end

    local ps = NormalizePlaystyle(playstyle)
    local srcKey = nil
    if type(sourceFilter) == "string" and sourceFilter ~= "" then
        local up = string.upper(NormalizeKey(sourceFilter) or "")
        if up ~= "" and up ~= "ALL" and up ~= "CUSTOM" then
            srcKey = GI:ResolveSourceKey(sourceFilter) or up
        end
    end

    if ps == "all" and not srcKey then
        return allGuides, #allGuides, nil
    end

    local exact = {}
    for _, g in ipairs(allGuides) do
        local okPs = GI:GuideMatchesPlaystyle(g, ps)
        local okSrc = (not srcKey) or (g.sourceTag == srcKey or g.sourceKey == srcKey)
        if okPs and okSrc then
            table.insert(exact, g)
        end
    end
    if #exact > 0 then
        return exact, #exact, nil
    end

    -- Safe fallback 1: match playstyle across all sources
    if ps ~= "all" and srcKey then
        local psOnly = {}
        for _, g in ipairs(allGuides) do
            if GI:GuideMatchesPlaystyle(g, ps) then
                table.insert(psOnly, g)
            end
        end
        if #psOnly > 0 then
            return psOnly, 0, "playstyle_only"
        end
    end

    -- Safe fallback 2: match source across all playstyles (e.g. Tank selected on pure DPS class)
    if srcKey then
        local srcOnly = {}
        for _, g in ipairs(allGuides) do
            if g.sourceTag == srcKey or g.sourceKey == srcKey then
                table.insert(srcOnly, g)
            end
        end
        if #srcOnly > 0 then
            return srcOnly, 0, "source_only"
        end
    end

    -- Safe fallback 3: all class guides
    return allGuides, 0, "all_class"
end

function GI:GetGuideByBuildId(classToken, buildId, preferredSourceKey)
    local cleanId = NormalizeKey(buildId)
    if not cleanId then return nil end
    local cTok = NormalizeKey(classToken)
    local pool = cTok and GI.byClass[string.upper(cTok)] or GI.guides
    if type(pool) ~= "table" then return nil end
    local prefSrc = preferredSourceKey and GI:ResolveSourceKey(preferredSourceKey) or nil
    local best, bestScore = nil, -1
    for _, g in ipairs(pool) do
        if type(g) == "table" and g.buildId == cleanId then
            local score = 10
            if prefSrc and g.sourceKey == prefSrc then score = score + 100 end
            if g.isNov2026 then score = score + 25 end
            if score > bestScore then
                bestScore = score
                best = g
            end
        end
    end
    return best
end

-- Nil-safely resolves the matching Master Guide Index record for the active class, build, and Plan Builder focus
function GI:ResolveActiveGuide(classToken, build, groupNum)
    if type(build) == "table" and build.isCustom then
        local srcName = (build.sourceName and build.sourceName ~= "") and build.sourceName or "Custom"
        return {
            id = "custom",
            sourceKey = string.upper(srcName),
            sourceTag = string.upper(srcName),
            sourceLabel = string.upper(srcName),
            allocation = "Custom (51/51)",
            slot = nil,
            pdf = "(Custom Spec — No Repository PDF)",
            pdfFile = "(Custom Spec — No Repository PDF)",
            url = build.sourceUrl,
            isCustom = true,
            patch = GI.PATCH,
        }
    end

    -- Direct binding: if the selected build already carries an explicit GuideIndex entry, guideId, or pdfFile,
    -- always honor that exact bound guide so rotating specs updates sourceTag + pdfFile deterministically.
    if type(build) == "table" then
        if type(build.guideRecord) == "table" then
            return build.guideRecord
        end
        if type(build.guideId) == "string" and build.guideId ~= "" then
            local exact = GI:GetGuideById(build.guideId)
            if exact then return exact end
        end
        if type(build.pdfFile) == "string" and build.pdfFile ~= "" then
            local byPdf = GI:GetGuideByPdf(build.pdfFile)
            if byPdf then return byPdf end
        end
    end

    local cTok = NormalizeKey(classToken)
    if not cTok and UnitClass then
        local _, ct = UnitClass("player")
        cTok = ct
    end
    cTok = string.upper(cTok or "WARRIOR")

    local wantSourceKey = nil
    local buildSourceKey = (type(build) == "table" and (build.sourceTag or build.sourceName))
        and GI:ResolveSourceKey(build.sourceTag or build.sourceName) or nil
    if NS.PlanBuilder and NS.PlanBuilder.GetPlanForGroup then
        local ok, focus, metaSrc = pcall(function() return NS.PlanBuilder:GetPlanForGroup(groupNum) end)
        if ok then
            if focus == "Meta" and metaSrc then
                wantSourceKey = GI:ResolveSourceKey(metaSrc)
            elseif focus == "PvP" then
                wantSourceKey = "ILLUSORYBIAS PVP"
            elseif focus == "Raid" or focus == "PvE" then
                wantSourceKey = buildSourceKey or "ILLUSORYBIAS PVE RAID"
            end
        end
    end

    if not wantSourceKey then
        local isPvPBuild = type(build) == "table" and (string.lower(tostring(build.role or "")) == "pvp"
            or string.find(string.lower(tostring(build.id or "")), "pvp", 1, true) ~= nil)
        wantSourceKey = isPvPBuild and "ILLUSORYBIAS PVP" or (buildSourceKey or "ILLUSORYBIAS PVE RAID")
    end

    local classGuides = GI.byClass[cTok] or {}
    local buildId = type(build) == "table" and (build.baseBuildId or build.id) or nil
    local bestMatch = nil
    local bestScore = -1

    for _, g in ipairs(classGuides) do
        if type(g) == "table" then
            local score = 0
            if buildId and g.buildId == buildId then score = score + 120 end
            if g.sourceKey == wantSourceKey then score = score + 100 end
            if buildSourceKey and g.sourceKey == buildSourceKey then score = score + 40 end
            if g.isNov2026 then score = score + 25 end
            if g.slot then score = score + 5 end
            if score > bestScore then
                bestScore = score
                bestMatch = g
            end
        end
    end

    if bestMatch then
        return bestMatch
    end

    local srcLabel = GI:GetSourceLabel(wantSourceKey)
    local srcInfo = GI:GetSourceInfo(wantSourceKey)
    local fallbackPdf = GI:GetSourceFolder(wantSourceKey) .. cTok .. "_" .. GI.PATCH .. ".pdf"
    return {
        id = "fallback:" .. tostring(wantSourceKey or "ILLUSORYBIAS_PVE_RAID") .. ":" .. cTok,
        sourceKey = wantSourceKey or "ILLUSORYBIAS PVE RAID",
        sourceTag = wantSourceKey or "ILLUSORYBIAS PVE RAID",
        sourceLabel = srcLabel,
        allocation = "51/51",
        slot = nil,
        pdf = fallbackPdf,
        pdfFile = fallbackPdf,
        url = srcInfo and srcInfo.url or nil,
        patch = GI.PATCH,
    }
end
