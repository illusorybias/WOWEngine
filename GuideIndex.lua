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
        url = "https://www.archon.gg/classic-era",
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
        url = "https://www.wowhead.com/classic/guides",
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
    { class = "WARRIOR", spec = "Arms",          fileSlug = "Warrior_Arms",          pveAlloc = "31/20/0", pvpAlloc = "31/20/0", role = "Melee DPS",  buildId = "arms_lvl",  slot = "H01" },
    { class = "WARRIOR", spec = "Fury",          fileSlug = "Warrior_Fury",          pveAlloc = "17/34/0", pvpAlloc = "17/34/0", role = "Melee DPS",  buildId = "fury_pve",  slot = "H02" },
    { class = "WARRIOR", spec = "Protection",    fileSlug = "Warrior_Protection",    pveAlloc = "11/5/35", pvpAlloc = "11/5/35", role = "Tank",       buildId = "prot_warr", slot = "H03" },
    -- PALADIN
    { class = "PALADIN", spec = "Holy",          fileSlug = "Paladin_Holy",          pveAlloc = "31/20/0", pvpAlloc = "31/20/0", role = "Healer",     buildId = "prot_pve",  slot = "A01" },
    { class = "PALADIN", spec = "Protection",    fileSlug = "Paladin_Protection",    pveAlloc = "0/39/12", pvpAlloc = "0/25/26", role = "Tank",       buildId = "prot_pve",  slot = "A02" },
    { class = "PALADIN", spec = "Retribution",   fileSlug = "Paladin_Retribution",   pveAlloc = "12/8/31", pvpAlloc = "0/25/26", role = "Melee DPS",  buildId = "ret_lvl",   slot = "A03" },
    -- HUNTER
    { class = "HUNTER",  spec = "Beast Mastery", fileSlug = "Hunter_BeastMastery",   pveAlloc = "31/20/0", pvpAlloc = "31/20/0", role = "Ranged DPS", buildId = "bm_lvl",    slot = "H04" },
    { class = "HUNTER",  spec = "Marksmanship",  fileSlug = "Hunter_Marksmanship",   pveAlloc = "2/31/18", pvpAlloc = "0/21/30", role = "Ranged DPS", buildId = "mm_pve",    slot = "H05" },
    { class = "HUNTER",  spec = "Survival",      fileSlug = "Hunter_Survival",       pveAlloc = "0/20/31", pvpAlloc = "0/21/30", role = "PvP",        buildId = "hunt_pvp",  slot = "H06" },
    -- ROGUE
    { class = "ROGUE",   spec = "Assassination", fileSlug = "Rogue_Assassination",   pveAlloc = "31/20/0", pvpAlloc = "31/0/20", role = "Melee DPS",  buildId = "combat_lvl",slot = "H07" },
    { class = "ROGUE",   spec = "Combat",        fileSlug = "Rogue_Combat",          pveAlloc = "16/35/0", pvpAlloc = "16/35/0", role = "Melee DPS",  buildId = "combat_lvl",slot = "H08" },
    { class = "ROGUE",   spec = "Subtlety",      fileSlug = "Rogue_Subtlety",        pveAlloc = "21/0/30", pvpAlloc = "21/0/30", role = "PvP",        buildId = "rogue_pvp", slot = "H09" },
    -- PRIEST
    { class = "PRIEST",  spec = "Discipline",    fileSlug = "Priest_Discipline",     pveAlloc = "31/20/0", pvpAlloc = "31/0/20", role = "Healer",     buildId = "holy_pve",  slot = "H10" },
    { class = "PRIEST",  spec = "Holy",          fileSlug = "Priest_Holy",           pveAlloc = "21/30/0", pvpAlloc = "21/30/0", role = "Healer",     buildId = "holy_pve",  slot = "H11" },
    { class = "PRIEST",  spec = "Shadow",        fileSlug = "Priest_Shadow",         pveAlloc = "13/0/38", pvpAlloc = "15/0/36", role = "Caster DPS", buildId = "shadow_lvl",slot = "H12" },
    -- SHAMAN
    { class = "SHAMAN",  spec = "Elemental",     fileSlug = "Shaman_Elemental",      pveAlloc = "31/0/20", pvpAlloc = "31/0/20", role = "Caster DPS", buildId = "ele_pve",   slot = "H13" },
    { class = "SHAMAN",  spec = "Enhancement",   fileSlug = "Shaman_Enhancement",    pveAlloc = "0/39/12", pvpAlloc = "0/39/12", role = "Melee DPS",  buildId = "enh_lvl",   slot = "H14" },
    { class = "SHAMAN",  spec = "Restoration",   fileSlug = "Shaman_Restoration",    pveAlloc = "0/5/46",  pveRole = "Healer", pvpAlloc = "0/5/46", role = "Healer", buildId = "resto_pve", slot = "H15" },
    -- MAGE
    { class = "MAGE",    spec = "Arcane",        fileSlug = "Mage_Arcane",           pveAlloc = "31/20/0", pvpAlloc = "31/0/20", role = "Caster DPS", buildId = "arc_pve",   slot = "H16" },
    { class = "MAGE",    spec = "Fire",          fileSlug = "Mage_Fire",             pveAlloc = "20/31/0", pvpAlloc = "17/34/0", role = "Caster DPS", buildId = "arc_pve",   slot = "A04" },
    { class = "MAGE",    spec = "Frost",         fileSlug = "Mage_Frost",            pveAlloc = "0/0/51",  pvpAlloc = "11/0/40", role = "Caster DPS", buildId = "frost_lvl", slot = "H17" },
    -- WARLOCK
    { class = "WARLOCK", spec = "Affliction",    fileSlug = "Warlock_Affliction",    pveAlloc = "40/11/0", pvpAlloc = "20/31/0", role = "Caster DPS", buildId = "aff_lvl",   slot = "H18" },
    { class = "WARLOCK", spec = "Demonology",    fileSlug = "Warlock_Demonology",    pveAlloc = "9/31/11", pvpAlloc = "20/31/0", role = "Caster DPS", buildId = "demo_pve",  slot = "A05" },
    { class = "WARLOCK", spec = "Destruction",   fileSlug = "Warlock_Destruction",   pveAlloc = "0/20/31", pvpAlloc = "0/20/31", role = "Caster DPS", buildId = "lock_pvp",  slot = "A06" },
    -- DRUID
    { class = "DRUID",   spec = "Balance",       fileSlug = "Druid_Balance",         pveAlloc = "31/0/20", pvpAlloc = "31/0/20", role = "Caster DPS", buildId = "bal_pve",   slot = "A07" },
    { class = "DRUID",   spec = "Feral",         fileSlug = "Druid_Feral",           pveAlloc = "0/39/12", pvpAlloc = "0/22/29", role = "Feral DPS / Tank", buildId = "feral_lvl", slot = "A08" },
    { class = "DRUID",   spec = "Restoration",   fileSlug = "Druid_Restoration",     pveAlloc = "0/11/40", pvpAlloc = "0/22/29", role = "Healer",     buildId = "druid_pvp", slot = "A09" },
}

-- 20 Additional IllusoryBias Master Roster Variant Guides (10 PvP + 10 PvE/Raid) bringing total to exactly 209 guides
local EXTRA_20_ROSTER_GUIDES = {
    -- 10 IllusoryBias PvP Roster Variants (01_IllusoryBias_PvP/)
    { sourceKey = "ILLUSORYBIAS PVP", class = "PALADIN", spec = "Reckoning Ret PvP",     fileSlug = "Paladin_ReckoningRet_PvP", alloc = "0/25/26", role = "PvP", buildId = "pal_pvp",   slot = "A10" },
    { sourceKey = "ILLUSORYBIAS PVP", class = "WARLOCK", spec = "SL Nightfall PvP",      fileSlug = "Warlock_SLNightfall_PvP",  alloc = "20/31/0", role = "PvP", buildId = "lock_pvp",  slot = "A11" },
    { sourceKey = "ILLUSORYBIAS PVP", class = "DRUID",   spec = "Hybrid Flag Carrier",   fileSlug = "Druid_FlagCarrier_PvP",    alloc = "0/22/29", role = "PvP", buildId = "druid_pvp", slot = "A12" },
    { sourceKey = "ILLUSORYBIAS PVP", class = "HUNTER",  spec = "MM Survival Scatter",   fileSlug = "Hunter_MMSurvival_PvP",    alloc = "0/21/30", role = "PvP", buildId = "hunt_pvp",  slot = "A13" },
    { sourceKey = "ILLUSORYBIAS PVP", class = "MAGE",    spec = "Frost Shatter PvP",     fileSlug = "Mage_FrostShatter_PvP",    alloc = "11/0/40", role = "PvP", buildId = "mage_pvp",  slot = "A14" },
    { sourceKey = "ILLUSORYBIAS PVP", class = "PRIEST",  spec = "Shadow Silence PvP",    fileSlug = "Priest_ShadowSilence_PvP", alloc = "15/0/36", role = "PvP", buildId = "priest_pvp",slot = "A15" },
    { sourceKey = "ILLUSORYBIAS PVP", class = "ROGUE",   spec = "Hemo Prep PvP",         fileSlug = "Rogue_HemoPrep_PvP",       alloc = "21/0/30", role = "PvP", buildId = "rogue_pvp", slot = "A16" },
    { sourceKey = "ILLUSORYBIAS PVP", class = "SHAMAN",  spec = "Ele NS Burst PvP",      fileSlug = "Shaman_EleNSBurst_PvP",    alloc = "31/0/20", role = "PvP", buildId = "ele_pve",   slot = "A17" },
    { sourceKey = "ILLUSORYBIAS PVP", class = "WARRIOR", spec = "Arms Mortal Strike PvP",fileSlug = "Warrior_ArmsMS_PvP",       alloc = "31/20/0", role = "PvP", buildId = "arms_lvl",  slot = "A18" },
    { sourceKey = "ILLUSORYBIAS PVP", class = "PALADIN", spec = "Holy Shock Arena PvP",  fileSlug = "Paladin_HolyArena_PvP",    alloc = "31/20/0", role = "PvP", buildId = "pal_pvp",   slot = "A19" },

    -- 10 IllusoryBias PvE / Raid Roster Variants (02_IllusoryBias_PvE_Raid/)
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "WARRIOR", spec = "Fury Prot OT Raid",     fileSlug = "Warrior_FuryProt_Raid",    alloc = "11/5/35", role = "Tank",       buildId = "prot_warr", slot = "A20" },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "PALADIN", spec = "Prot AoE Tank Raid",    fileSlug = "Paladin_ProtAoE_Raid",     alloc = "0/39/12", role = "Tank",       buildId = "prot_pve",  slot = "A21" },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "DRUID",   spec = "Feral Bear Tank Raid",  fileSlug = "Druid_BearTank_Raid",      alloc = "0/39/12", role = "Tank",       buildId = "feral_lvl", slot = "A22" },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "HUNTER",  spec = "MM Trueshot Raid",      fileSlug = "Hunter_MMTrueshot_Raid",   alloc = "2/31/18", role = "Ranged DPS", buildId = "mm_pve",    slot = "A23" },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "MAGE",    spec = "Arcane Fire Raid",      fileSlug = "Mage_ArcaneFire_Raid",     alloc = "31/20/0", role = "Caster DPS", buildId = "arc_pve",   slot = "A24" },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "PRIEST",  spec = "Holy Disc Penance Raid",fileSlug = "Priest_HolyDisc_Raid",     alloc = "21/30/0", role = "Healer",     buildId = "holy_pve",  slot = "A25" },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "ROGUE",   spec = "Combat Swords Raid",    fileSlug = "Rogue_CombatSwords_Raid",  alloc = "16/35/0", role = "Melee DPS",  buildId = "combat_lvl",slot = "A26" },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "SHAMAN",  spec = "Resto Chain Heal Raid", fileSlug = "Shaman_RestoChain_Raid",   alloc = "0/5/46",  role = "Healer",     buildId = "resto_pve", slot = "H19" },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "WARLOCK", spec = "Demo Pact Solo Raid",   fileSlug = "Warlock_DemoPact_Raid",    alloc = "9/31/11", role = "Caster DPS", buildId = "demo_pve",  slot = "H20" },
    { sourceKey = "ILLUSORYBIAS PVE RAID", class = "HUNTER",  spec = "BM Wave Leveling",      fileSlug = "Hunter_BMLeveling_PvE",    alloc = "31/20/0", role = "Ranged DPS", buildId = "bm_lvl",    slot = "H21" },
}

GI.guides = {}
GI.byClass = {}
GI.bySlot = {}
GI.bySource = {}

local function NormalizeKey(raw)
    if type(raw) ~= "string" then return nil end
    local trimmed = (string.gsub(raw, "^%s*(.-)%s*$", "%1"))
    if trimmed == "" then return nil end
    return trimmed
end

local function AddGuideEntry(entry)
    table.insert(GI.guides, entry)
    local c = entry.classToken
    GI.byClass[c] = GI.byClass[c] or {}
    table.insert(GI.byClass[c], entry)

    if entry.slot and entry.slot ~= "" then
        local sk = string.upper(entry.slot)
        GI.bySlot[sk] = GI.bySlot[sk] or {}
        table.insert(GI.bySlot[sk], entry)
    end

    local src = entry.sourceKey
    GI.bySource[src] = GI.bySource[src] or {}
    table.insert(GI.bySource[src], entry)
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
                buildId = sp.buildId,
                allocation = alloc .. " (51/51)",
                rawAlloc = alloc,
                slot = isIB and sp.slot or nil,
                role = isPvP and "PvP" or sp.role,
                pdf = pdfFile,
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
            patch = GI.PATCH,
        })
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

-- Nil-safely resolves the matching Master Guide Index record for the active class, build, and Plan Builder focus
function GI:ResolveActiveGuide(classToken, build, groupNum)
    if build and build.isCustom then
        local srcName = (build.sourceName and build.sourceName ~= "") and build.sourceName or "Custom"
        return {
            sourceKey = string.upper(srcName),
            sourceLabel = string.upper(srcName),
            allocation = "Custom (51/51)",
            slot = nil,
            pdf = "(Custom Spec — No Repository PDF)",
            isCustom = true,
            patch = GI.PATCH,
        }
    end

    local cTok = NormalizeKey(classToken)
    if not cTok and UnitClass then
        local _, ct = UnitClass("player")
        cTok = ct
    end
    cTok = string.upper(cTok or "WARRIOR")

    local wantSourceKey = nil
    if NS.PlanBuilder and NS.PlanBuilder.GetPlanForGroup then
        local ok, focus, metaSrc = pcall(function() return NS.PlanBuilder:GetPlanForGroup(groupNum) end)
        if ok then
            if focus == "Meta" and metaSrc then
                wantSourceKey = GI:ResolveSourceKey(metaSrc)
            elseif focus == "PvP" then
                wantSourceKey = "ILLUSORYBIAS PVP"
            elseif focus == "Raid" or focus == "PvE" then
                wantSourceKey = "ILLUSORYBIAS PVE RAID"
            end
        end
    end

    if not wantSourceKey then
        local isPvPBuild = build and (string.lower(tostring(build.role or "")) == "pvp"
            or string.find(string.lower(tostring(build.id or "")), "pvp", 1, true) ~= nil)
        wantSourceKey = isPvPBuild and "ILLUSORYBIAS PVP" or "ILLUSORYBIAS PVE RAID"
    end

    local classGuides = GI.byClass[cTok] or {}
    local buildId = build and build.id or nil
    local bestMatch = nil
    local bestScore = -1

    for _, g in ipairs(classGuides) do
        local score = 0
        if g.sourceKey == wantSourceKey then score = score + 100 end
        if buildId and g.buildId == buildId then score = score + 50 end
        if g.slot then score = score + 5 end
        if score > bestScore then
            bestScore = score
            bestMatch = g
        end
    end

    if bestMatch then
        return bestMatch
    end

    local srcLabel = GI:GetSourceLabel(wantSourceKey)
    return {
        sourceKey = wantSourceKey or "ILLUSORYBIAS PVE RAID",
        sourceLabel = srcLabel,
        allocation = "51/51",
        slot = nil,
        pdf = GI:GetSourceFolder(wantSourceKey) .. cTok .. "_" .. GI.PATCH .. ".pdf",
        patch = GI.PATCH,
    }
end
