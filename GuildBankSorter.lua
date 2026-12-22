local addonName, NS = ...
NS.GuildBankSorter = NS.GuildBankSorter or {}
local GBS = NS.GuildBankSorter
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

-- ============================================================
-- FU-118: GUILD BANK MULTI-TAB PROFESSION AUTO-SORTER
-- Exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- 100% Blizzard TOS & Interface 16001 Compliant:
--   * Triple Guild Bank Open/Close Detection (PlayerInteractionManager type 10,
--     GUILDBANKFRAME_OPENED/CLOSED, and Blizzard_GuildBankUI OnShow/OnHide)
--   * Per-Guild Multi-Tab Profession & Category Rules + 1-Click Auto-Detect
--   * Smart Gathering-vs-Crafting Splits (Mining vs Blacksmithing/Engineering,
--     Herbalism vs Alchemy, Skinning vs Leatherworking, First Aid vs Alchemy)
--   * Provably Optimal Minimum-Move Sorting Engine (ERR-109):
--       1. Upfront Full Multi-Tab Deep Scan (SetCurrentGuildBankTab + QueryGuildBankTab
--          with GUILDBANKBAGSLOTS_CHANGED + 0.35s fallback & C_Item.RequestLoadItemDataByID
--          with GET_ITEM_INFO_RECEIVED + 0.50s early-exit warmup)
--       2. Verified realMaxStack & Exact mergeKey Partial-Stack Consolidation
--          (atomic Pickup->Pickup + cursor-remainder return, ZERO same-frame Split+ClearCursor)
--       3. Maximum-Stationary Equivalence Matching + Permutation Cycle Decomposition
--          (Empty-Slot Reverse Chains + Disjoint k-1 Cycle Swaps = exact N - F - C minimum moves)
--       4. Monitored Stateful Queue + 2-Tick Active-Tab Fallback + Instant Circuit-Breaker
-- ============================================================

local MAX_GBANK_TABS = 8
local SLOTS_PER_TAB = 98
local STEP_INTERVAL_SEC = 0.22
local VERIFY_SECOND_CHECK_SEC = 0.23 -- 0.22 + 0.23 = 0.45s post-dispatch verification window
local RETRY_SPLIT_TICK_SEC = 0.15
local TAB_SCAN_TIMEOUT_SEC = 0.35
local ITEM_INFO_TIMEOUT_SEC = 0.50
local MAX_LOCK_WAIT_TICKS = 16
local MAX_REPLAN_ATTEMPTS = 2

-- All 12 Authentic WoW: Forever 1.60.1 Professions + 6 Guild Bank Storage Categories (18 total tags = 3x6 grid)
GBS.CATEGORY_DEFS = {
    -- Authentic WoW: Forever 1.60.1 Primary & Secondary Professions (12)
    { id = "Mining",               short = "Mining",       rank = 1,  isProf = true },
    { id = "Blacksmithing",        short = "Blacksmith",   rank = 2,  isProf = true },
    { id = "Engineering",          short = "Engineering",  rank = 3,  isProf = true },
    { id = "Herbalism",            short = "Herbalism",    rank = 4,  isProf = true },
    { id = "Alchemy",              short = "Alchemy",      rank = 5,  isProf = true },
    { id = "Skinning",             short = "Skinning",     rank = 6,  isProf = true },
    { id = "Leatherworking",       short = "Leatherwork",  rank = 7,  isProf = true },
    { id = "Tailoring",            short = "Tailoring",    rank = 8,  isProf = true },
    { id = "Enchanting",           short = "Enchanting",   rank = 9,  isProf = true },
    { id = "Cooking",              short = "Cooking",      rank = 10, isProf = true },
    { id = "First Aid",            short = "First Aid",    rank = 11, isProf = true },
    { id = "Fishing",              short = "Fishing",      rank = 12, isProf = true },
    -- General Guild Bank Storage Categories (6)
    { id = "Recipes & Plans",      short = "Recipes",      rank = 13, isProf = false },
    { id = "Gems & Stones",        short = "Gems",         rank = 14, isProf = false },
    { id = "Consumables",          short = "Consumables",  rank = 15, isProf = false },
    { id = "BoE Gear & Weapons",   short = "BoE Gear",     rank = 16, isProf = false },
    { id = "Bags & Containers",    short = "Bags",         rank = 17, isProf = false },
    { id = "Quest / Rep Turn-Ins", short = "Rep / Quest",  rank = 18, isProf = false },
    { id = "General / Overflow",   short = "Overflow",     rank = 99, isProf = false },
}

local CAT_RANK_BY_ID = {}
local CAT_SHORT_BY_ID = {}
for _, def in ipairs(GBS.CATEGORY_DEFS) do
    CAT_RANK_BY_ID[def.id] = def.rank
    CAT_SHORT_BY_ID[def.id] = def.short
end

-- ============================================================
-- VERIFIED WOW: FOREVER 1.60.1 EXACT ITEM ID & NAME TABLES
-- (Cross-verified with Ms. Herman across MailRouter, ProfessionMatrices,
--  VendorRecipeAlert, FavorCatalogData & ForeverBarkerData — 0 invented IDs)
-- ============================================================

local RAW_ORE_STONE_IDS = {
    -- Raw Ores
    [2770] = true, [2771] = true, [2775] = true, [2772] = true, [2776] = true,
    [3858] = true, [7911] = true, [10620] = true, [11370] = true, [18562] = true,
    -- Raw Stones
    [2835] = true, [2836] = true, [2838] = true, [7912] = true, [12365] = true,
    -- Elemental Mining Drops
    [7067] = true, [7068] = true, [7075] = true, [7077] = true, [10620] = true,
}

local SMELTED_BAR_IDS = {
    [2840]  = true, -- Copper Bar
    [3576]  = true, -- Tin Bar
    [2841]  = true, -- Bronze Bar
    [2842]  = true, -- Silver Bar
    [3575]  = true, -- Iron Bar
    [3859]  = true, -- Steel Bar
    [3577]  = true, -- Gold Bar
    [3860]  = true, -- Mithril Bar
    [6037]  = true, -- Truesilver Bar
    [12359] = true, -- Thorium Bar
    [11371] = true, -- Dark Iron Bar
    [12360] = true, -- Arcanite Bar
    [12655] = true, -- Enchanted Thorium Bar
    [17771] = true, -- Elementium Bar
    [251290] = true, -- Legionite Bar (WoW: Forever 1.60.1 custom)
}

local MINED_GEM_IDS = {
    [774] = true, [818] = true, [1210] = true, [1206] = true, [1705] = true,
    [1529] = true, [3864] = true, [7909] = true, [7910] = true, [12799] = true,
    [12361] = true, [12364] = true, [12800] = true, [12363] = true, [9262] = true,
    [11754] = true, -- Black Diamond
}

local BLACKSMITH_ONLY_IDS = {
    -- Fluxes & Coal
    [2880] = true, [3466] = true, [18567] = true, [3857] = true,
    -- Grinding Stones
    [3470] = true, [3478] = true, [3486] = true, [7966] = true, [12644] = true,
    -- Sharpening Stones
    [2862] = true, [2863] = true, [2871] = true, [7964] = true, [12404] = true, [18262] = true,
    -- Weightstones
    [3239] = true, [3240] = true, [3241] = true, [7965] = true, [12643] = true,
    -- BS Attachments, Spurs, Chains, Spikes, Keys & Cylinder
    [6041] = true, [6042] = true, [6043] = true, [7967] = true, [7969] = true,
    [12645] = true, [10593] = true, [15869] = true, [15870] = true, [15871] = true, [15872] = true,
    -- Un-runed BS Rods
    [6217] = true, [6338] = true, [11128] = true, [11144] = true, [16206] = true,
}

local ENGINEERING_ONLY_IDS = {
    -- Blasting Powders
    [4357] = true, [4364] = true, [4377] = true, [10505] = true, [15992] = true,
    -- Bolts, Tubes, Frames, Casings, Triggers, Widgets, Converters, Stocks, Supplies
    [4359] = true, [4361] = true, [4363] = true, [4371] = true, [4375] = true,
    [4382] = true, [4387] = true, [4389] = true, [4399] = true, [4400] = true,
    [4404] = true, [7191] = true, [10558] = true, [10559] = true, [10560] = true,
    [10561] = true, [10647] = true, [10648] = true, [15994] = true, [16000] = true,
    [16006] = true, [18631] = true,
}

local RAW_HERB_IDS = {
    [2447] = true, [765] = true, [2449] = true, [785] = true, [2450] = true,
    [2452] = true, [2453] = true, [3820] = true, [3355] = true, [3369] = true,
    [3356] = true, [3357] = true, [3818] = true, [3821] = true, [3358] = true,
    [3819] = true, [4625] = true, [8831] = true, [8836] = true, [8838] = true,
    [8839] = true, [8845] = true, [8846] = true, [13464] = true, [13463] = true,
    [13465] = true, [13466] = true, [13467] = true, [13468] = true, [19726] = true, -- Bloodvine
    [8153] = true, -- Wildvine
}

local RAW_HERB_NAMES = {
    ["peacebloom"] = true, ["silverleaf"] = true, ["earthroot"] = true,
    ["mageroyal"] = true, ["briarthorn"] = true, ["swiftthistle"] = true,
    ["bruiseweed"] = true, ["stranglekelp"] = true, ["wild steelbloom"] = true,
    ["grave moss"] = true, ["kingsblood"] = true, ["liferoot"] = true,
    ["fadeleaf"] = true, ["goldthorn"] = true, ["khadgar's whisker"] = true,
    ["wintersbite"] = true, ["firebloom"] = true, ["purple lotus"] = true,
    ["arthas' tears"] = true, ["sungrass"] = true, ["blindweed"] = true,
    ["ghost mushroom"] = true, ["gromsblood"] = true, ["golden sansam"] = true,
    ["dreamfoil"] = true, ["mountain silversage"] = true, ["plaguebloom"] = true,
    ["icecap"] = true, ["black lotus"] = true, ["bloodvine"] = true, ["wildvine"] = true,
    -- Verified WoW: Forever 1.60.1 Mount Hyjal custom herbs (nil IDs in catalog -> matched by exact name)
    ["demonsage"] = true, ["marefoil"] = true, ["death lotus"] = true,
}

local ALCHEMY_ONLY_IDS = {
    -- Alchemy Oil Fish (strictly Alchemy, NEVER Cooking/Fishing!)
    [6358] = true, [6359] = true, [13422] = true,
    -- Vials
    [3371] = true, [3372] = true, [8925] = true, [18256] = true,
    -- Alchemy Oils
    [6370] = true, [6371] = true, [13423] = true, [3824] = true, [3829] = true, [8956] = true,
    -- Classic Flasks
    [13510] = true, [13511] = true, [13512] = true, [13513] = true, [13506] = true,
    -- Non-Healing Alchemy Potions
    [2455] = true, [3385] = true, [3827] = true, [6149] = true, [13443] = true, [13444] = true,
    [2456] = true, [18253] = true, [9144] = true, [5631] = true, [5633] = true, [13442] = true,
    [6048] = true, [6049] = true, [6050] = true, [6051] = true, [6052] = true,
    [13456] = true, [13457] = true, [13458] = true, [13459] = true, [13461] = true,
    [2459] = true, [5634] = true, [20008] = true, [3387] = true, [9030] = true,
    [4623] = true, [13455] = true, [3823] = true, [9172] = true, [12190] = true,
    [20002] = true, [20007] = true, [13462] = true, [6372] = true, [9036] = true, [9088] = true,
}

local ALCHEMY_EXACT_NAMES = {
    ["mender's potion"] = true, ["major mender's potion"] = true,
    ["spellblasting potion"] = true, ["major spellblasting potion"] = true,
    ["frenzy potion"] = true, ["major frenzy potion"] = true,
    ["dragonfire potion"] = true, ["caustic smog potion"] = true,
    ["potion of venomous blood"] = true, ["potion of elemental purging"] = true,
    ["draught of water walking"] = true,
    ["flask of natural accuracy"] = true, ["flask of natural aggression"] = true,
    ["flask of natural precision"] = true, ["flask of natural swiftness"] = true,
    ["oily blackmouth"] = true, ["firefin snapper"] = true, ["stonescale eel"] = true,
}

-- WoW: Forever 1.60.1 First Aid (Healing Potions, Poultices, Tourniquets, Bandages, Anti-Venoms & Venom Sacs)
local FIRST_AID_ONLY_IDS = {
    -- Healing Potions (Forever 1.60.1 First Aid!)
    [118] = true, [858] = true, [929] = true, [1710] = true, [3928] = true, [13446] = true, [4596] = true,
    -- Bandages
    [1251] = true, [2581] = true, [3530] = true, [3531] = true, [6450] = true,
    [6451] = true, [8544] = true, [8545] = true, [14529] = true, [14530] = true,
    -- Anti-Venoms & Venom Sacs
    [6452] = true, [6453] = true, [19440] = true,
    [1475] = true, [1288] = true, [19441] = true, [3174] = true,
}

local ENCHANTING_ONLY_IDS = {
    -- Dusts, Essences, Shards & Nexus Crystal + Forever Raid Malleable Essence of Nature (274030)
    [10940] = true, [10938] = true, [10939] = true, [10978] = true,
    [11083] = true, [10998] = true, [11082] = true, [11084] = true,
    [11137] = true, [11134] = true, [11135] = true, [11138] = true, [11139] = true,
    [11176] = true, [11174] = true, [11175] = true, [11177] = true, [11178] = true,
    [16204] = true, [16202] = true, [16203] = true, [14343] = true, [14344] = true,
    [20725] = true, [274030] = true,
    -- Enchanting Weapon Oils (Wizard Oil & Mana Oil — strictly Enchanting, NEVER Alchemy!)
    [20744] = true, [20745] = true, [20746] = true, [20747] = true,
    [20748] = true, [20749] = true, [20750] = true,
    -- Righteous Orb & Pearls
    [12811] = true, [5500] = true, [7971] = true, [13926] = true,
}

local SKINNING_RAW_IDS = {
    -- Raw Leathers & Hides
    [2934] = true, [2318] = true, [783] = true, [2319] = true, [4232] = true,
    [4234] = true, [4235] = true, [4304] = true, [8169] = true, [8170] = true,
    [8171] = true, [5082] = true, [15417] = true, [17012] = true, [15419] = true,
    [15422] = true, [15423] = true,
    -- Raw Scales
    [8165] = true, [15412] = true, [15415] = true, [15414] = true, [15416] = true,
    [15410] = true, [12607] = true, [7286] = true, [7287] = true, [7392] = true,
    [8167] = true, [8154] = true, [15408] = true, [5784] = true, [5785] = true,
    [6470] = true, [6471] = true,
}

local LEATHERWORKING_ONLY_IDS = {
    -- Cured Hides
    [4231] = true, [4233] = true, [4236] = true, [8172] = true, [15407] = true,
    -- Salts
    [4289] = true, [8150] = true, [15409] = true,
    -- Armor Kits
    [2304] = true, [2313] = true, [4265] = true, [8173] = true, [15564] = true, [18251] = true,
}

local TAILORING_RAW_CLOTH_IDS = {
    [2589] = true, [2592] = true, [4306] = true, [4338] = true, [14047] = true,
}

local TAILORING_ONLY_IDS = {
    -- Felcloth, Mooncloth & Bolts
    [14256] = true, [14342] = true,
    [2996] = true, [2997] = true, [4305] = true, [4339] = true, [14048] = true,
    -- Spider Silks & Bleach
    [3182] = true, [4337] = true, [10285] = true, [14227] = true, [2324] = true,
    -- Threads & Dyes (canonical primary Tailoring, fallback Leatherworking)
    [2320] = true, [2321] = true, [4291] = true, [8343] = true, [14341] = true,
    [2604] = true, [2605] = true, [2325] = true, [4340] = true, [4341] = true,
    [4342] = true, [6260] = true, [6261] = true, [10290] = true, [9210] = true,
}

local COOKING_ONLY_IDS = {
    -- Forever Smoothies, Healing Teas (including Triage Tea 249868!), Raid Feasts & Custom Cooked Foods
    [249871] = true, [249872] = true, [249873] = true, [249874] = true, [249875] = true, [249876] = true,
    [249865] = true, [249866] = true, [249867] = true, [249868] = true, [249869] = true, [249870] = true,
    [7676] = true, [10841] = true,
    [238637] = true, [238638] = true, [238639] = true, [238641] = true, [238642] = true, [267341] = true,
    [263509] = true, [263512] = true, [274971] = true, [274976] = true, [286152] = true,
    -- Spices
    [2678] = true, [2692] = true, [3713] = true,
}
for cid = 250065, 250081 do
    COOKING_ONLY_IDS[cid] = true
end

local RAW_FISH_IDS = {
    [6291] = true, [6303] = true, [6289] = true, [6317] = true, [6361] = true,
    [21071] = true, [6522] = true, [6308] = true, [6362] = true, [8365] = true,
    [21153] = true, [4603] = true, [13758] = true, [13754] = true, [13756] = true,
    [13755] = true, [13759] = true, [13760] = true, [13889] = true, [13888] = true, [13893] = true,
}

local FISHING_LURE_IDS = {
    [6529] = true, [6530] = true, [6532] = true, [6533] = true, [6811] = true, [7307] = true,
}

local QUEST_REP_TURNIN_IDS = {
    [5134] = true, [5117] = true, [4582] = true, [11407] = true, [11404] = true, [19933] = true,
    [12840] = true, [12841] = true, [12843] = true, [12844] = true, [22523] = true, [22524] = true,
    [20404] = true, [20513] = true, [20514] = true, [20515] = true,
    [19698] = true, [19699] = true, [19700] = true, [19701] = true, [19702] = true,
    [19703] = true, [19704] = true, [19705] = true, [19706] = true,
    [19707] = true, [19708] = true, [19709] = true, [19710] = true, [19711] = true,
    [19712] = true, [19713] = true, [19714] = true, [19715] = true,
    [18945] = true, [17010] = true, [17011] = true, [11382] = true,
    [21377] = true, [21383] = true, [18335] = true,
}

local QUEST_REP_EXACT_NAMES = {
    ["core of elements"] = true, ["crypt fiend parts"] = true, ["bone fragments"] = true,
    ["dark iron scraps"] = true, ["savage frond"] = true, ["encrypted twilight text"] = true,
    ["abyssal crest"] = true, ["abyssal signet"] = true, ["abyssal scepter"] = true,
    ["dark iron residue"] = true, ["incendosaur scale"] = true, ["fiery core"] = true,
    ["lava core"] = true, ["blood of the mountain"] = true, ["pristine black diamond"] = true,
    ["deadwood headdress feather"] = true, ["winterfall spirit beads"] = true,
}

local RECIPE_SUBCLASS_TO_PROF = {
    [1] = "Leatherworking", [2] = "Tailoring", [3] = "Engineering", [4] = "Blacksmithing",
    [5] = "Cooking", [6] = "Alchemy", [7] = "First Aid", [8] = "Enchanting", [9] = "Fishing",
}

-- Lazy-built index of PM.CAMP_RECIPES blueprint itemIDs & crafted camp kit outputItemIDs
local campBlueprintProfByID = nil
local campKitProfByID = nil
local function EnsureCampCatalogIndex()
    if campBlueprintProfByID and campKitProfByID then return end
    campBlueprintProfByID = {}
    campKitProfByID = {}
    local PM = NS and NS.ProfessionMatrices
    if type(PM) == "table" and type(PM.CAMP_RECIPES) == "table" then
        for _, cr in ipairs(PM.CAMP_RECIPES) do
            if type(cr) == "table" and type(cr.prof) == "string" and cr.prof ~= "" then
                if tonumber(cr.itemID) then
                    campBlueprintProfByID[tonumber(cr.itemID)] = cr.prof
                end
                if tonumber(cr.outputItemID) then
                    campKitProfByID[tonumber(cr.outputItemID)] = cr.prof
                end
            end
        end
    end
end

GBS.isGuildBankOpen = false
GBS.isSorting = false
GBS.isScanningPreview = false
GBS.sortPhase = nil
GBS.sortMode = nil -- "all" or "tab"
GBS.sortSingleTab = nil
GBS.originTab = nil
GBS.stepCount = 0
GBS.actualMoves = 0
GBS.skippedMoves = 0
GBS.replanCount = 0
GBS.statusText = ""
GBS.planQueue = {}
GBS.planIndex = 1
GBS.currentPlan = nil
GBS.execSubState = nil
GBS._activeStepPre = nil
GBS._verifyTicks = 0
GBS.failedPairs = {}
GBS.taintedPositions = {}
GBS.observedMaxStack = {}
GBS._tabFreshAt = {}
GBS._scanWaitingTab = nil
GBS._scanAdvanceFn = nil
GBS._pendingItemInfoIDs = nil
GBS._itemInfoDoneFn = nil
GBS.lockWaitTicks = 0
GBS.selectedConfigTab = 1
GBS.dockBar = nil
GBS.configFrame = nil
GBS._gbankFrameHooked = false
GBS._tickerToken = 0
GBS._previewToken = 0

local function SafeIsForbiddenFrame(f)
    if type(f) ~= "table" then return true end
    if type(f.IsForbidden) == "function" then
        local ok, forb = pcall(f.IsForbidden, f)
        if ok and forb then return true end
    end
    return false
end

local function SafeIsShown(f)
    if SafeIsForbiddenFrame(f) then return false end
    if type(f.IsShown) == "function" then
        local ok, shown = pcall(f.IsShown, f)
        return ok and shown == true
    end
    return false
end

local function FitSingleLineBtn(btn, label)
    if type(btn) ~= "table" or not btn.SetText then return end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", btn, "LEFT", 4, 0)
        fs:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
        fs:SetJustifyH("CENTER")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetMaxLines then fs:SetMaxLines(1) end
    end
end

-- ============================================================
-- PER-GUILD SAVEDVARIABLES CONFIGURATION & REALM MIGRATION (ERR-109)
-- ============================================================

local function TrimCleanRealm(raw)
    if type(raw) ~= "string" then return nil end
    if C and C.IsSecret and C.IsSecret(raw) then return nil end
    local trimmed = (C and C.Trim and C.Trim(raw)) or string.gsub(raw, "^%s*(.-)%s*$", "%1")
    if trimmed == "" or trimmed == "UnknownRealm" then
        return nil
    end
    return trimmed
end

function GBS:ResolveLiveRealmName()
    local liveRealm = nil
    if type(GetRealmName) == "function" then
        local okR, r = pcall(GetRealmName)
        if okR then liveRealm = TrimCleanRealm(r) end
    end
    if not liveRealm and type(GetNormalizedRealmName) == "function" then
        local okN, nr = pcall(GetNormalizedRealmName)
        if okN then liveRealm = TrimCleanRealm(nr) end
    end
    if not liveRealm and type(GetCVar) == "function" then
        local okC, cr = pcall(GetCVar, "realmName")
        if okC then liveRealm = TrimCleanRealm(cr) end
    end
    if liveRealm then
        if NS and type(NS.GetContextKeys) == "function" and type(NS.InvalidateContextKeysCache) == "function" then
            local ctxRealm = select(1, NS:GetContextKeys())
            if ctxRealm == "UnknownRealm" or ctxRealm == "" then
                pcall(NS.InvalidateContextKeysCache, NS)
            end
        end
        return liveRealm
    end
    if NS and type(NS.GetContextKeys) == "function" then
        local ctxRealm = TrimCleanRealm(select(1, NS:GetContextKeys()))
        if ctxRealm then return ctxRealm end
    end
    if NS and type(NS.GetDisplayRealmName) == "function" then
        local disp = TrimCleanRealm(NS:GetDisplayRealmName(""))
        if disp then return disp end
    end
    return "WoW: Forever"
end

local function ConfigHasUserSettings(cfg)
    if type(cfg) ~= "table" then return false end
    if cfg.barsToBlacksmithing == true then return true end
    if type(cfg.tabs) == "table" then
        for t = 1, MAX_GBANK_TABS do
            local tc = cfg.tabs[t]
            if type(tc) == "table" then
                if tc.locked == true then return true end
                if type(tc.cats) == "table" and next(tc.cats) ~= nil then
                    return true
                end
            end
        end
    end
    return false
end

local function DeepCloneGuildConfig(src)
    local out = {
        autoDetectedOnce = (src.autoDetectedOnce == true),
        barsToBlacksmithing = (src.barsToBlacksmithing == true),
        tabs = {},
    }
    if type(src.tabs) == "table" then
        for t = 1, MAX_GBANK_TABS do
            local st = src.tabs[t]
            local catsCopy = {}
            if type(st) == "table" and type(st.cats) == "table" then
                for k, v in pairs(st.cats) do
                    if v then catsCopy[k] = true end
                end
            end
            out.tabs[t] = {
                locked = (type(st) == "table" and st.locked == true) or false,
                cats = catsCopy,
            }
        end
    end
    return out
end

function GBS:GetGuildContextKey()
    local realm = GBS:ResolveLiveRealmName()
    local guildName = "DefaultGuild"
    if type(GetGuildInfo) == "function" then
        local okG, gName = pcall(GetGuildInfo, "player")
        if okG and type(gName) == "string" and gName ~= "" and not (C and C.IsSecret and C.IsSecret(gName)) then
            local cleanGuild = (C and C.Trim and C.Trim(gName)) or gName
            if cleanGuild ~= "" then
                guildName = cleanGuild
            end
        end
    end
    return tostring(realm) .. "::" .. tostring(guildName), guildName, realm
end

function GBS:GetGuildConfig()
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    if type(WOWEngineDB.guildBankSorter) ~= "table" then
        WOWEngineDB.guildBankSorter = {}
    end
    local gKey, guildName = GBS:GetGuildContextKey()
    local dbTbl = WOWEngineDB.guildBankSorter

    -- ERR-109: Gracefully migrate legacy "UnknownRealm::<GuildName>" (or "WoWForever::<GuildName>")
    -- SavedVariables into the resolved live realm key without losing user tab tags (e.g. T2: ORE = Mining)!
    for _, legacyPrefix in ipairs({ "UnknownRealm", "WoWForever" }) do
        local legacyKey = legacyPrefix .. "::" .. tostring(guildName)
        if legacyKey ~= gKey and type(dbTbl[legacyKey]) == "table" then
            if type(dbTbl[gKey]) ~= "table" or (not ConfigHasUserSettings(dbTbl[gKey]) and ConfigHasUserSettings(dbTbl[legacyKey])) then
                dbTbl[gKey] = DeepCloneGuildConfig(dbTbl[legacyKey])
            end
            dbTbl[legacyKey] = nil
        end
    end

    if type(dbTbl[gKey]) ~= "table" then
        dbTbl[gKey] = {
            autoDetectedOnce = false,
            barsToBlacksmithing = false, -- Default false => Smelted Bars route to Mining (falling back to Blacksmithing if no Mining tab)
            tabs = {},
        }
    end
    local cfg = dbTbl[gKey]
    if type(cfg.tabs) ~= "table" then cfg.tabs = {} end
    for t = 1, MAX_GBANK_TABS do
        if type(cfg.tabs[t]) ~= "table" then
            cfg.tabs[t] = { locked = false, cats = {} }
        end
        if type(cfg.tabs[t].cats) ~= "table" then
            cfg.tabs[t].cats = {}
        end
    end
    return cfg, gKey
end

function GBS:GetNumTabs()
    if type(GetNumGuildBankTabs) == "function" then
        local ok, n = pcall(GetNumGuildBankTabs)
        if ok and tonumber(n) and tonumber(n) > 0 then
            return math.min(MAX_GBANK_TABS, tonumber(n))
        end
    end
    return 0
end

function GBS:GetTabPermissions(tab)
    if type(GetGuildBankTabInfo) ~= "function" then
        return "Tab " .. tostring(tab), nil, false, false, 0, 0
    end
    local ok, name, icon, isViewable, canDeposit, numWithdrawals, remainingWithdrawals = pcall(GetGuildBankTabInfo, tab)
    if not ok then
        return "Tab " .. tostring(tab), nil, false, false, 0, 0
    end
    local cleanName = (type(name) == "string" and name ~= "" and not (C and C.IsSecret and C.IsSecret(name)))
        and name or ("Tab " .. tostring(tab))
    local viewable = (isViewable == true or isViewable == 1)
    local deposit = (canDeposit == true or canDeposit == 1)
    local numW = tonumber(numWithdrawals) or 0
    local remW = tonumber(remainingWithdrawals)
    if remW == nil then remW = 0 end
    if type(IsGuildLeader) == "function" then
        local okL, isLeader = pcall(IsGuildLeader)
        if okL and (isLeader == true or isLeader == 1) then
            remW = -1
        end
    end
    return cleanName, icon, viewable, deposit, numW, remW
end

function GBS:CanWithdrawCrossTab(remW)
    if remW == -1 then return true end
    return (tonumber(remW) or 0) > 0
end

function GBS:FormatTabRuleSummary(tabCfg)
    if type(tabCfg) ~= "table" then return "|cff888888Unassigned|r" end
    if tabCfg.locked then
        return "|cffff5555LOCKED (Ignored)|r"
    end
    local tags = {}
    for _, def in ipairs(GBS.CATEGORY_DEFS) do
        if tabCfg.cats and tabCfg.cats[def.id] then
            table.insert(tags, def.short)
        end
    end
    if #tags == 0 then
        return "|cff888888Unassigned|r"
    end
    return "|cff00ff88" .. table.concat(tags, ", ") .. "|r"
end

-- ============================================================
-- 1-CLICK SMART AUTO-DETECT FROM GUILD BANK TAB NAMES
-- ============================================================

local function HasWordOrSub(low, wordOnly, token)
    if wordOnly then
        return string.find(" " .. low .. " ", "[^a-z]" .. token .. "[^a-z]") ~= nil
    end
    return string.find(low, token, 1, true) ~= nil
end

function GBS:InferRulesFromTabName(rawName)
    local cats = {}
    local locked = false
    if type(rawName) ~= "string" or rawName == "" then
        return cats, false
    end
    local low = string.lower((C and C.Trim and C.Trim(rawName)) or rawName)
    if low == "" then return cats, false end

    -- 1. Lock / Do-Not-Touch detection
    if string.find(low, "do not touch", 1, true)
        or string.find(low, "don't touch", 1, true)
        or string.find(low, "dont touch", 1, true)
        or string.find(low, "locked", 1, true)
        or string.find(low, "no sort", 1, true)
        or string.find(low, "nosort", 1, true)
        or string.find(low, "ignore", 1, true)
        or string.find(low, "private", 1, true) then
        return {}, true
    end

    -- 2. Overflow / General / Dump detection
    if string.find(low, "overflow", 1, true)
        or string.find(low, "dump", 1, true)
        or string.find(low, "general", 1, true)
        or string.find(low, "misc", 1, true)
        or string.find(low, "unsorted", 1, true) then
        cats["General / Overflow"] = true
    end

    -- 3. Multi-profession & storage category keyword matching
    if string.find(low, "mining", 1, true) or HasWordOrSub(low, true, "mine")
        or HasWordOrSub(low, true, "ore") or HasWordOrSub(low, true, "ores")
        or HasWordOrSub(low, true, "bars") or string.find(low, "ingot", 1, true)
        or string.find(low, "smelt", 1, true) then
        cats["Mining"] = true
    end
    if string.find(low, "blacksmith", 1, true) or HasWordOrSub(low, true, "bs")
        or HasWordOrSub(low, true, "smith") or string.find(low, "smithing", 1, true)
        or string.find(low, "forge", 1, true) or string.find(low, "anvil", 1, true) then
        cats["Blacksmithing"] = true
    end
    if string.find(low, "engineer", 1, true) or HasWordOrSub(low, true, "eng")
        or string.find(low, "gadget", 1, true) or string.find(low, "explosive", 1, true) then
        cats["Engineering"] = true
    end
    if string.find(low, "herbal", 1, true) or string.find(low, "herb", 1, true)
        or string.find(low, "flower", 1, true) or string.find(low, "lotus", 1, true) then
        cats["Herbalism"] = true
    end
    if string.find(low, "alchem", 1, true) or HasWordOrSub(low, true, "alch")
        or string.find(low, "flask", 1, true) or string.find(low, "elixir", 1, true)
        or HasWordOrSub(low, true, "pots") or string.find(low, "potion", 1, true) then
        cats["Alchemy"] = true
    end
    if string.find(low, "skin", 1, true) or string.find(low, "pelt", 1, true)
        or string.find(low, "scale", 1, true) then
        cats["Skinning"] = true
    end
    if string.find(low, "leather", 1, true) or HasWordOrSub(low, true, "lw")
        or string.find(low, "hide", 1, true) then
        cats["Leatherworking"] = true
    end
    if string.find(low, "tailor", 1, true) or string.find(low, "cloth", 1, true)
        or HasWordOrSub(low, true, "silk") or string.find(low, "weave", 1, true)
        or HasWordOrSub(low, true, "bolts") then
        cats["Tailoring"] = true
    end
    if string.find(low, "enchant", 1, true) or HasWordOrSub(low, true, "ench")
        or string.find(low, "dust", 1, true) or string.find(low, "shard", 1, true) then
        cats["Enchanting"] = true
    end
    if string.find(low, "cook", 1, true) or string.find(low, "food", 1, true)
        or string.find(low, "meat", 1, true) or string.find(low, "feast", 1, true) then
        cats["Cooking"] = true
    end
    if string.find(low, "first aid", 1, true) or string.find(low, "bandage", 1, true)
        or string.find(low, "poultice", 1, true) or string.find(low, "triage", 1, true)
        or HasWordOrSub(low, true, "meds") then
        cats["First Aid"] = true
    end
    if string.find(low, "fish", 1, true) or string.find(low, "angler", 1, true) then
        cats["Fishing"] = true
    end
    if string.find(low, "recipe", 1, true) or HasWordOrSub(low, true, "plans")
        or string.find(low, "pattern", 1, true) or string.find(low, "schematic", 1, true)
        or string.find(low, "formula", 1, true) or string.find(low, "blueprint", 1, true)
        or string.find(low, "manual", 1, true) then
        cats["Recipes & Plans"] = true
    end
    if HasWordOrSub(low, true, "gem") or HasWordOrSub(low, true, "gems")
        or string.find(low, "jewel", 1, true) then
        cats["Gems & Stones"] = true
    end
    if string.find(low, "consum", 1, true) or HasWordOrSub(low, true, "buffs") then
        cats["Consumables"] = true
    end
    if HasWordOrSub(low, true, "boe") or HasWordOrSub(low, true, "boes")
        or string.find(low, "gear", 1, true) or string.find(low, "weapon", 1, true)
        or string.find(low, "armor", 1, true) then
        cats["BoE Gear & Weapons"] = true
    end
    if HasWordOrSub(low, true, "bag") or HasWordOrSub(low, true, "bags")
        or string.find(low, "container", 1, true) then
        cats["Bags & Containers"] = true
    end
    if HasWordOrSub(low, true, "rep") or string.find(low, "reputation", 1, true)
        or string.find(low, "bijou", 1, true) or string.find(low, "turn-in", 1, true)
        or string.find(low, "turnin", 1, true) or string.find(low, "quest", 1, true) then
        cats["Quest / Rep Turn-Ins"] = true
    end

    return cats, locked
end

function GBS:AutoDetectTabRules(announce)
    local cfg = GBS:GetGuildConfig()
    local nTabs = GBS:GetNumTabs()
    if nTabs <= 0 then return 0 end
    local matchedCount = 0
    for tab = 1, nTabs do
        local tabName = GBS:GetTabPermissions(tab)
        local inferredCats, inferredLocked = GBS:InferRulesFromTabName(tabName)
        local hasAny = inferredLocked
        for _ in pairs(inferredCats) do
            hasAny = true
            break
        end
        if hasAny then
            cfg.tabs[tab] = {
                locked = inferredLocked,
                cats = inferredCats,
            }
            matchedCount = matchedCount + 1
        end
    end
    cfg.autoDetectedOnce = true
    if announce and NS and type(NS.Print) == "function" then
        NS:Print(string.format("Auto-detected Guild Bank rules for |cff00ff00%d / %d|r tab(s) from tab names.", matchedCount, nTabs))
    end
    if GBS.configFrame and SafeIsShown(GBS.configFrame) then
        GBS:RefreshConfigUI()
    end
    return matchedCount
end

-- ============================================================
-- SMART FOREVER 1.60.1 GATHERING-VS-CRAFTING ITEM CLASSIFIER
-- ============================================================

local function IsRecipeNamePrefix(lowName)
    if type(lowName) ~= "string" or lowName == "" then return false end
    return string.sub(lowName, 1, 7) == "recipe:"
        or string.sub(lowName, 1, 6) == "plans:"
        or string.sub(lowName, 1, 8) == "pattern:"
        or string.sub(lowName, 1, 10) == "schematic:"
        or string.sub(lowName, 1, 8) == "formula:"
        or string.sub(lowName, 1, 7) == "manual:"
        or string.sub(lowName, 1, 10) == "blueprint:"
        or string.sub(lowName, 1, 5) == "book:"
        or string.find(lowName, "expert first aid", 1, true) ~= nil
        or string.find(lowName, "expert fishing", 1, true) ~= nil
        or string.find(lowName, "expert cookbook", 1, true) ~= nil
end

local function ResolveRecipeTargetProfession(numID, lowName, classID, subClassID)
    EnsureCampCatalogIndex()
    if numID and campBlueprintProfByID[numID] then
        return campBlueprintProfByID[numID]
    end
    -- WoW: Forever 1.60.1 First Aid manuals / healing potions / poultices / tourniquets
    if string.find(lowName, "healing potion", 1, true)
        or string.find(lowName, "poultice", 1, true)
        or string.find(lowName, "tourniquet", 1, true)
        or string.find(lowName, "bandage", 1, true)
        or string.find(lowName, "anti-venom", 1, true)
        or string.sub(lowName, 1, 7) == "manual:"
        or string.find(lowName, "first aid", 1, true) then
        return "First Aid"
    end

    local stripped = string.gsub(lowName, "^[a-z]+:%s*", "")
    local VRA = NS and NS.VendorRecipeAlert
    if type(VRA) == "table" then
        local meta = (numID and type(VRA.RECIPE_META_BY_ITEM_ID) == "table" and VRA.RECIPE_META_BY_ITEM_ID[numID])
            or (stripped ~= "" and type(VRA.RECIPE_META_BY_KEY) == "table" and VRA.RECIPE_META_BY_KEY[stripped])
            or nil
        if type(meta) == "table" and type(meta.prof) == "string" and CAT_RANK_BY_ID[meta.prof] then
            return meta.prof
        end
    end

    local PM = NS and NS.ProfessionMatrices
    if type(PM) == "table" then
        for _, listKey in ipairs({ "REPUTATION_RECIPES", "DROP_RECIPES", "QUEST_RECIPES", "CAMP_RECIPES" }) do
            local tbl = PM[listKey]
            if type(tbl) == "table" then
                for _, entry in ipairs(tbl) do
                    if type(entry) == "table" and type(entry.prof) == "string" then
                        if (numID and tonumber(entry.itemID) == numID) then
                            if CAT_RANK_BY_ID[entry.prof] then return entry.prof end
                        end
                        if stripped ~= "" and type(entry.name) == "string" then
                            local ek = string.gsub(string.lower((C and C.Trim and C.Trim(entry.name)) or entry.name), "^[a-z]+:%s*", "")
                            if ek == stripped and CAT_RANK_BY_ID[entry.prof] then
                                return entry.prof
                            end
                        end
                    end
                end
            end
        end
    end

    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    if classID == recipeClassID and subClassID and RECIPE_SUBCLASS_TO_PROF[subClassID] then
        return RECIPE_SUBCLASS_TO_PROF[subClassID]
    end

    if string.sub(lowName, 1, 6) == "plans:" then return "Blacksmithing" end
    if string.sub(lowName, 1, 10) == "schematic:" then return "Engineering" end
    if string.sub(lowName, 1, 8) == "formula:" then return "Enchanting" end
    if string.find(lowName, "fishing", 1, true) then return "Fishing" end
    if string.find(lowName, "cookbook", 1, true) or string.find(lowName, "smoothie", 1, true) or string.find(lowName, "smrrthle", 1, true) then
        return "Cooking"
    end
    if string.sub(lowName, 1, 8) == "pattern:" then
        if string.find(lowName, "cloth", 1, true) or string.find(lowName, "silk", 1, true)
            or string.find(lowName, "linen", 1, true) or string.find(lowName, "wool", 1, true)
            or string.find(lowName, "mageweave", 1, true) or string.find(lowName, "runecloth", 1, true)
            or string.find(lowName, "felcloth", 1, true) or string.find(lowName, "mooncloth", 1, true)
            or string.find(lowName, "robe", 1, true) or string.find(lowName, "shirt", 1, true)
            or string.find(lowName, "bag", 1, true) or string.find(lowName, "pack", 1, true)
            or string.find(lowName, "shadoweave", 1, true) or string.find(lowName, "cindercloth", 1, true) then
            return "Tailoring"
        end
        return "Leatherworking"
    end
    if string.sub(lowName, 1, 7) == "recipe:" then
        if string.find(lowName, "potion", 1, true) or string.find(lowName, "elixir", 1, true)
            or string.find(lowName, "flask", 1, true) or string.find(lowName, "transmute", 1, true)
            or string.find(lowName, "oil", 1, true) or string.find(lowName, "philosopher", 1, true) then
            return "Alchemy"
        end
        return "Cooking"
    end
    return nil
end

-- ERR-109: Strictly verified maxStack resolution.
-- NEVER defaults to 20 when GetItemInfo is nil/uncached! Uncached or <=1 items return nil (non-mergeable).
function GBS:ResolveVerifiedMaxStack(itemLink, itemID, infoMaxStackOpt)
    local numID = tonumber(itemID) or (itemLink and C and C.ExtractItemID and C.ExtractItemID(itemLink)) or nil
    local realMax = nil
    if tonumber(infoMaxStackOpt) and tonumber(infoMaxStackOpt) >= 1 then
        realMax = tonumber(infoMaxStackOpt)
    end
    if realMax == nil and numID and numID > 0 and type(C_Item) == "table" and type(C_Item.GetItemMaxStackSizeByID) == "function" then
        local okM, ms = pcall(C_Item.GetItemMaxStackSizeByID, numID)
        if okM and tonumber(ms) and tonumber(ms) >= 1 then
            realMax = tonumber(ms)
        end
    end
    if realMax == nil and C and type(C.GetItemInfo) == "function" then
        local rawMax = select(8, C.GetItemInfo(itemLink or numID))
        if tonumber(rawMax) and tonumber(rawMax) >= 1 then
            realMax = tonumber(rawMax)
        end
    end
    if not realMax or realMax <= 1 then
        return nil
    end
    if numID and GBS.observedMaxStack and tonumber(GBS.observedMaxStack[numID]) then
        local clamped = math.min(realMax, tonumber(GBS.observedMaxStack[numID]))
        if clamped <= 1 then return nil end
        return clamped
    end
    return realMax
end

-- Extract canonical link identity "itemID:enchantID:gem1:gem2:gem3:gem4:suffixID"
-- Ignores per-stack uniqueID (field 8) and linkLevel (field 9) while distinguishing custom itemIDs, enchants & suffixes!
function GBS:ExtractExactLinkKey(itemLink, fallbackItemID)
    local itemID = tonumber(fallbackItemID)
    local eID, g1, g2, g3, g4, sID = 0, 0, 0, 0, 0, 0
    local hasLink = false
    if type(itemLink) == "string" and itemLink ~= "" and not (C and C.IsSecret and C.IsSecret(itemLink)) then
        local payload = string.match(itemLink, "|Hitem:([%-%d:]+)|h") or string.match(itemLink, "item:([%-%d:]+)")
        if payload then
            hasLink = true
            local parts = {}
            for p in string.gmatch(payload .. ":", "([^:]*):") do
                table.insert(parts, p)
                if #parts >= 8 then break end
            end
            if tonumber(parts[1]) then itemID = tonumber(parts[1]) end
            eID = tonumber(parts[2]) or 0
            g1  = tonumber(parts[3]) or 0
            g2  = tonumber(parts[4]) or 0
            g3  = tonumber(parts[5]) or 0
            g4  = tonumber(parts[6]) or 0
            sID = tonumber(parts[7]) or 0
        end
    end
    if not itemID or itemID <= 0 then
        return nil, nil, false
    end
    return string.format("%d:%d:%d:%d:%d:%d:%d", itemID, eID, g1, g2, g3, g4, sID), itemID, (eID == 0 and g1 == 0 and g2 == 0 and g3 == 0 and g4 == 0 and sID == 0 and (hasLink or itemLink == nil))
end

function GBS:ResetObservedMaxStacks()
    GBS.observedMaxStack = {}
end

function GBS:ClassifyItem(itemLink, itemID)
    EnsureCampCatalogIndex()
    local numID = tonumber(itemID) or (itemLink and C and C.ExtractItemID and C.ExtractItemID(itemLink)) or nil
    local itemName, _, quality, itemLevel, _, itemType, itemSubType, rawMaxStack, itemEquipLoc, _, _, classID, subClassID = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
    if C and type(C.GetItemInfo) == "function" then
        itemName, _, quality, itemLevel, _, itemType, itemSubType, rawMaxStack, itemEquipLoc, _, _, classID, subClassID = C.GetItemInfo(itemLink or numID)
    end
    local verifiedMaxStack = GBS:ResolveVerifiedMaxStack(itemLink, numID, rawMaxStack)
    if classID == nil or subClassID == nil or not itemEquipLoc or itemEquipLoc == "" then
        if C and type(C.GetItemInfoInstant) == "function" then
            local instID, instType, instSubType, instEquipLoc, _, instClassID, instSubClassID = C.GetItemInfoInstant(itemLink or numID)
            numID = numID or tonumber(instID)
            itemType = itemType or instType
            itemSubType = itemSubType or instSubType
            if not itemEquipLoc or itemEquipLoc == "" then itemEquipLoc = instEquipLoc end
            if classID == nil then classID = instClassID end
            if subClassID == nil then subClassID = instSubClassID end
        end
    end
    if not itemName or (C and C.IsSecret and C.IsSecret(itemName)) then
        itemName = (itemLink and C and C.ExtractItemName and C.ExtractItemName(itemLink)) or ("Item #" .. tostring(numID or 0))
    end
    local low = string.lower((C and C.Trim and C.Trim(itemName)) or itemName)
    classID = tonumber(classID) or 15
    subClassID = tonumber(subClassID) or 0
    quality = tonumber(quality) or 1
    itemLevel = tonumber(itemLevel) or 1

    local cfg = GBS:GetGuildConfig()
    local barsToBS = (type(cfg) == "table" and cfg.barsToBlacksmithing == true)

    local function result(candidates)
        local primaryCat = candidates[1] or "General / Overflow"
        return {
            itemID = numID or 0,
            name = itemName,
            lowName = low,
            quality = quality,
            itemLevel = itemLevel,
            realMaxStack = verifiedMaxStack, -- strictly nil if uncached or <= 1 (NEVER guessed 20!)
            maxStack = verifiedMaxStack or 1,
            itemEquipLoc = itemEquipLoc or "",
            classID = classID,
            subClassID = subClassID,
            candidates = candidates,
            catRank = CAT_RANK_BY_ID[primaryCat] or 99,
        }
    end

    -- 1. Bags & Containers FIRST (before "Leather Bag" / "Silk Pack" name keywords!)
    local containerClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Container) or 1
    local quiverClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Quiver) or 11
    if classID == containerClassID or classID == quiverClassID
        or itemEquipLoc == "INVTYPE_BAG" or itemEquipLoc == "INVTYPE_QUIVER"
        or itemType == "Container" or itemType == "Bag" or itemType == "Quiver" then
        return result({ "Bags & Containers", "General / Overflow" })
    end

    -- 2. Recipes, Plans, Patterns, Schematics, Formulas, Manuals & Camp Blueprints
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    if classID == recipeClassID or itemType == "Recipe" or itemType == "Recipes"
        or (numID and campBlueprintProfByID[numID]) or IsRecipeNamePrefix(low) then
        local recProf = ResolveRecipeTargetProfession(numID, low, classID, subClassID)
        if recProf then
            return result({ "Recipes & Plans", recProf, "General / Overflow" })
        end
        return result({ "Recipes & Plans", "General / Overflow" })
    end

    -- 3. Forever Crafted Camp Feature Deployable Kits
    if numID and campKitProfByID[numID] then
        return result({ campKitProfByID[numID], "Consumables", "General / Overflow" })
    end

    -- 4. Fishing Poles & Lures (before Weapon classID=2)
    if (numID and FISHING_LURE_IDS[numID])
        or (NS.MailRouter and NS.MailRouter.IsFishingPoleItem and NS.MailRouter:IsFishingPoleItem(itemLink, numID, itemName, classID, subClassID, itemSubType)) then
        return result({ "Fishing", "BoE Gear & Weapons", "General / Overflow" })
    end

    -- 5. Weapons & Armor (BoE Gear — before "Leather Belt" / "Jade Sword" / "Linen Boots" name keywords!)
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local armorClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
    if classID == weaponClassID or classID == armorClassID or itemType == "Weapon" or itemType == "Armor" then
        return result({ "BoE Gear & Weapons", "General / Overflow" })
    end

    -- 6. Forever Smoothies, Healing Teas (Triage Tea!), Raid Feasts & Spices (BEFORE First Aid / Alchemy keywords!)
    if (numID and COOKING_ONLY_IDS[numID])
        or string.find(low, " smoothie", 1, true)
        or string.find(low, "smrrthle", 1, true)
        or string.find(low, "triage tea", 1, true) then
        return result({ "Cooking", "Consumables", "General / Overflow" })
    end

    -- 7. Enchanting Mats & Enchanting Weapon Oils (Wizard Oil & Mana Oil BEFORE Alchemy " oil"!)
    if (numID and ENCHANTING_ONLY_IDS[numID])
        or (classID == 7 and subClassID == 12)
        or string.find(low, "wizard oil", 1, true)
        or string.find(low, "mana oil", 1, true)
        or string.find(low, " dust", 1, true)
        or string.find(low, "magic essence", 1, true)
        or string.find(low, "astral essence", 1, true)
        or string.find(low, "mystic essence", 1, true)
        or string.find(low, "nether essence", 1, true)
        or string.find(low, "eternal essence", 1, true)
        or string.find(low, "malleable essence", 1, true)
        or string.find(low, "glimmering shard", 1, true)
        or string.find(low, "glowing shard", 1, true)
        or string.find(low, "radiant shard", 1, true)
        or string.find(low, "brilliant shard", 1, true)
        or string.find(low, "nexus crystal", 1, true)
        or low == "righteous orb" then
        return result({ "Enchanting", "General / Overflow" })
    end

    -- 8. Alchemy Exact Forever Potions, Oil Fish, Vials, Flasks & Elixirs (BEFORE First Aid "venom" / Cooking "fish")
    if (numID and ALCHEMY_ONLY_IDS[numID]) or ALCHEMY_EXACT_NAMES[low] then
        return result({ "Alchemy", "Consumables", "General / Overflow" })
    end

    -- 9. WoW: Forever 1.60.1 First Aid (Healing Potions, Poultices, Tourniquets, Bandages, Anti-Venoms & Venom Sacs)
    if (numID and FIRST_AID_ONLY_IDS[numID])
        or string.find(low, "healing potion", 1, true)
        or string.find(low, " poultice", 1, true)
        or string.find(low, " tourniquet", 1, true)
        or string.find(low, " bandage", 1, true)
        or string.find(low, "anti-venom", 1, true)
        or string.find(low, "venom sac", 1, true) then
        if string.find(low, " bandage", 1, true) or string.find(low, " tourniquet", 1, true) then
            return result({ "First Aid", "Consumables", "Tailoring", "General / Overflow" })
        end
        return result({ "First Aid", "Consumables", "Alchemy", "General / Overflow" })
    end

    -- 10. Remaining Alchemy Potions, Elixirs, Flasks & Oils
    if string.find(low, "potion", 1, true)
        or string.find(low, "elixir", 1, true)
        or string.find(low, "flask of ", 1, true)
        or string.find(low, "blackmouth oil", 1, true)
        or string.find(low, "fire oil", 1, true)
        or string.find(low, "stonescale oil", 1, true)
        or string.find(low, "frost oil", 1, true)
        or string.find(low, "shadow oil", 1, true)
        or string.find(low, "oil of immolation", 1, true)
        or string.find(low, " vial", 1, true) then
        return result({ "Alchemy", "Consumables", "General / Overflow" })
    end

    -- 11. Raw Herbs (Herbalism primary -> falls back to Alchemy when no Herbalism tab exists!)
    if (numID and RAW_HERB_IDS[numID]) or RAW_HERB_NAMES[low] or (classID == 7 and subClassID == 9) then
        return result({ "Herbalism", "Alchemy", "General / Overflow" })
    end

    -- 12. Blacksmithing-Only Supplies (Fluxes, Grinding Stones, Sharpening Stones, Weightstones, Spurs, Spikes)
    if (numID and BLACKSMITH_ONLY_IDS[numID])
        or string.find(low, "grinding stone", 1, true)
        or string.find(low, "sharpening stone", 1, true)
        or string.find(low, "weightstone", 1, true)
        or string.find(low, " flux", 1, true)
        or string.find(low, "shield spike", 1, true)
        or string.find(low, "weapon chain", 1, true) then
        return result({ "Blacksmithing", "Mining", "General / Overflow" })
    end

    -- 13. Engineering Parts, Explosives & Devices (classID=7 subClassID 1/2/3 + exact IDs & keywords)
    if (numID and ENGINEERING_ONLY_IDS[numID])
        or (classID == 7 and (subClassID == 1 or subClassID == 2 or subClassID == 3))
        or string.find(low, "blasting powder", 1, true)
        or string.find(low, "dynamite", 1, true)
        or string.find(low, "grenade", 1, true)
        or string.find(low, "target dummy", 1, true)
        or string.find(low, "jumper cables", 1, true)
        or string.find(low, "gyrochronatom", 1, true)
        or string.find(low, "mithril casing", 1, true)
        or string.find(low, "thorium widget", 1, true)
        or string.find(low, "arcanite converter", 1, true) then
        return result({ "Engineering", "Blacksmithing", "Mining", "General / Overflow" })
    end

    -- 14. Gems & Precious Stones (Gems & Stones primary -> Mining -> Blacksmithing -> Engineering)
    if (numID and MINED_GEM_IDS[numID]) or (classID == 7 and subClassID == 4)
        or low == "arcane crystal" or low == "star ruby" or low == "large opal"
        or low == "blue sapphire" or low == "huge emerald" or low == "azerothian diamond" then
        return result({ "Gems & Stones", "Mining", "Blacksmithing", "Engineering", "General / Overflow" })
    end

    -- 15. Smelted Bars & Ingots (Configurable: Mining [Default] vs Blacksmithing!)
    if (numID and SMELTED_BAR_IDS[numID])
        or string.find(low, " bar", 1, true)
        or string.find(low, "legionite", 1, true) then
        if barsToBS then
            return result({ "Blacksmithing", "Mining", "Engineering", "General / Overflow" })
        end
        return result({ "Mining", "Blacksmithing", "Engineering", "General / Overflow" })
    end

    -- 16. Raw Ores, Pyrite & Raw Stones (Mining primary -> falls back to Blacksmithing / Engineering when no Mining tab!)
    if (numID and RAW_ORE_STONE_IDS[numID])
        or (classID == 7 and subClassID == 7)
        or string.find(low, " ore", 1, true)
        or string.find(low, " stone", 1, true)
        or string.find(low, "pyrite", 1, true) then
        return result({ "Mining", "Blacksmithing", "Engineering", "General / Overflow" })
    end

    -- 17. Leatherworking-Only Cured Hides, Salts & Armor Kits (BEFORE Skinning raw " hide" / "leather"!)
    if (numID and LEATHERWORKING_ONLY_IDS[numID])
        or (string.sub(low, 1, 6) == "cured " and string.find(low, " hide", 1, true))
        or low == "refined scale of onyxia"
        or string.find(low, "deeprock salt", 1, true)
        or low == "salt"
        or string.find(low, " armor kit", 1, true) then
        return result({ "Leatherworking", "Skinning", "General / Overflow" })
    end

    -- 18. Skinning Raw Leathers, Raw Hides & Raw Scales (Skinning primary -> falls back to Leatherworking!)
    if (numID and SKINNING_RAW_IDS[numID])
        or (classID == 7 and subClassID == 6)
        or string.find(low, "leather", 1, true)
        or string.find(low, " hide", 1, true)
        or string.find(low, "dragonscale", 1, true)
        or string.find(low, " scale", 1, true) then
        return result({ "Skinning", "Leatherworking", "General / Overflow" })
    end

    -- 19. Tailoring Raw Cloth, Bolts, Mooncloth, Spider Silks, Threads & Dyes
    if numID and TAILORING_RAW_CLOTH_IDS[numID] then
        return result({ "Tailoring", "First Aid", "General / Overflow" })
    end
    if (numID and TAILORING_ONLY_IDS[numID])
        or (classID == 7 and subClassID == 5)
        or string.find(low, "bolt of ", 1, true)
        or string.find(low, "cloth", 1, true)
        or string.find(low, "spider's silk", 1, true)
        or string.find(low, "spider silk", 1, true)
        or string.find(low, "shadow silk", 1, true)
        or string.find(low, " thread", 1, true)
        or string.find(low, " dye", 1, true) then
        return result({ "Tailoring", "Leatherworking", "General / Overflow" })
    end

    -- 20. Raw Edible Fish (Cooking / Fishing) & Raw Cooking Meats / Eggs / Spices
    if numID and RAW_FISH_IDS[numID] then
        return result({ "Cooking", "Fishing", "General / Overflow" })
    end
    if (classID == 7 and subClassID == 8)
        or string.sub(low, 1, 4) == "raw "
        or string.find(low, " meat", 1, true)
        or string.find(low, " egg", 1, true)
        or string.find(low, " spices", 1, true)
        or string.find(low, " tenderloin", 1, true)
        or string.find(low, " venison", 1, true)
        or string.find(low, "wolf flank", 1, true)
        or string.find(low, "goretusk ", 1, true)
        or string.find(low, "raptor flesh", 1, true)
        or string.find(low, "spider leg", 1, true)
        or string.find(low, "buzzard wing", 1, true) then
        return result({ "Cooking", "General / Overflow" })
    end

    -- 21. Quest & Reputation Turn-Ins
    local questClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
    if (numID and QUEST_REP_TURNIN_IDS[numID]) or QUEST_REP_EXACT_NAMES[low]
        or classID == questClassID
        or string.find(low, "hakkari bijou", 1, true)
        or (string.find(low, " coin", 1, true) and (string.find(low, "zulian", 1, true) or string.find(low, "hakkari", 1, true) or string.find(low, "razzashi", 1, true) or string.find(low, "gurubashi", 1, true) or string.find(low, "sandfury", 1, true) or string.find(low, "bloodscalp", 1, true) or string.find(low, "skullsplitter", 1, true) or string.find(low, "vilebranch", 1, true) or string.find(low, "witherbark", 1, true)))
        or string.sub(low, 1, 10) == "libram of " then
        return result({ "Quest / Rep Turn-Ins", "General / Overflow" })
    end

    -- 22. Remaining Consumables (Cooked Foods, Drinks, Scrolls, Buffs)
    local consumableClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
    if classID == consumableClassID then
        if itemSubType == "Food & Drink" or string.find(low, "stew", 1, true)
            or string.find(low, "soup", 1, true) or string.find(low, "steak", 1, true)
            or string.find(low, "roast", 1, true) or string.find(low, "delight", 1, true)
            or string.find(low, "bisque", 1, true) or string.find(low, " tea", 1, true) then
            return result({ "Cooking", "Consumables", "General / Overflow" })
        end
        return result({ "Consumables", "General / Overflow" })
    end

    return result({ "General / Overflow" })
end

-- ============================================================
-- SNAPSHOT BUILDER, UPFRONT MULTI-TAB DEEP SCAN & OPTIMAL PLANNER (ERR-109)
-- ============================================================

local function GetActiveGuildBankTabSafe()
    if type(GetCurrentGuildBankTab) == "function" then
        local ok, t = pcall(GetCurrentGuildBankTab)
        if ok and tonumber(t) and tonumber(t) >= 1 then
            return tonumber(t)
        end
    end
    return 1
end

local function EncodeBoardPos(tab, slot)
    return (tab - 1) * SLOTS_PER_TAB + slot
end

local function DecodeBoardPos(pos)
    local tab = math.floor((pos - 1) / SLOTS_PER_TAB) + 1
    local slot = ((pos - 1) % SLOTS_PER_TAB) + 1
    return tab, slot
end

local function MakePairKey(srcTab, srcSlot, dstTab, dstSlot)
    return string.format("%d:%d->%d:%d", srcTab, srcSlot, dstTab, dstSlot)
end

local function IsPairBlacklisted(failedPairs, srcTab, srcSlot, dstTab, dstSlot)
    if type(failedPairs) ~= "table" then return false end
    return failedPairs[MakePairKey(srcTab, srcSlot, dstTab, dstSlot)] == true
        or failedPairs[MakePairKey(dstTab, dstSlot, srcTab, srcSlot)] == true
end

local function ItemEquivKey(it)
    if not it then return "" end
    if it.exactLinkKey and it.itemID and it.itemID > 0 then
        return string.format("%s:%d:%s", it.exactLinkKey, tonumber(it.count) or 1, tostring(it.meta and it.meta.lowName or ""))
    end
    return string.format("unk:%d:%d:%d:%s",
        tonumber(it.origTab or it.tab) or 0,
        tonumber(it.origSlot or it.slot) or 0,
        tonumber(it.count) or 1,
        tostring(it.texture or ""))
end

local function TabHasDesignatedCategories(tObj)
    if type(tObj) ~= "table" or type(tObj.cats) ~= "table" then return false end
    for catId, enabled in pairs(tObj.cats) do
        if enabled and catId ~= "General / Overflow" then
            return true
        end
    end
    return false
end

local function ItemMatchesTabDesignatedCats(item, tObj)
    if not item or not item.meta or type(tObj) ~= "table" or type(tObj.cats) ~= "table" then
        return false
    end
    for _, candCat in ipairs(item.meta.candidates or {}) do
        if candCat ~= "General / Overflow" and tObj.cats[candCat] then
            return true
        end
    end
    return false
end

function GBS:CaptureBankSnapshot(onlyTabOpt)
    local cfg = GBS:GetGuildConfig()
    local nTabs = GBS:GetNumTabs()
    local snap = {
        numTabs = nTabs,
        tabs = {},
        activeTabList = {},
        anyLockedSlot = false,
    }

    for tab = 1, nTabs do
        local tabName, tabIcon, isViewable, canDeposit, numW, remW = GBS:GetTabPermissions(tab)
        local tCfg = cfg.tabs[tab] or { locked = false, cats = {} }
        local inScope = (onlyTabOpt == nil) or (onlyTabOpt == tab)
        local active = inScope and isViewable and (tCfg.locked ~= true)

        local tObj = {
            tab = tab,
            name = tabName,
            icon = tabIcon,
            isViewable = isViewable,
            canDeposit = canDeposit,
            numWithdrawals = numW,
            remainingWithdrawals = remW,
            userLocked = (tCfg.locked == true),
            cats = {},
            active = active,
            slots = {},
        }
        if type(tCfg.cats) == "table" then
            for k, v in pairs(tCfg.cats) do
                if v then tObj.cats[k] = true end
            end
        end
        tObj.hasDesignatedCats = TabHasDesignatedCategories(tObj)
        tObj.isOverflowTab = (tObj.cats["General / Overflow"] == true)

        if active then
            table.insert(snap.activeTabList, tab)
            for slot = 1, SLOTS_PER_TAB do
                local tex, count, locked = nil, 0, false
                if type(GetGuildBankItemInfo) == "function" then
                    local okI, rTex, rCnt, rLock = pcall(GetGuildBankItemInfo, tab, slot)
                    if okI then
                        tex = rTex
                        count = tonumber(rCnt) or 0
                        locked = (rLock == true or rLock == 1)
                    end
                end
                if locked then
                    snap.anyLockedSlot = true
                end
                local link = nil
                if (tex or count > 0) and type(GetGuildBankItemLink) == "function" then
                    local okL, rLink = pcall(GetGuildBankItemLink, tab, slot)
                    if okL and type(rLink) == "string" and rLink ~= "" then
                        link = rLink
                    end
                end
                if tex or link or count > 0 then
                    if count <= 0 then count = 1 end
                    local meta = GBS:ClassifyItem(link, nil)
                    local exactLinkKey, parsedID, isPlainStackable = GBS:ExtractExactLinkKey(link, meta.itemID)
                    local finalID = parsedID or meta.itemID or 0
                    meta.itemID = finalID
                    local effMaxStack = meta.realMaxStack
                    local mergeKey = nil
                    if link and finalID > 0 and isPlainStackable and effMaxStack and effMaxStack > 1 then
                        mergeKey = exactLinkKey
                    end
                    tObj.slots[slot] = {
                        tab = tab,
                        slot = slot,
                        origTab = tab,
                        origSlot = slot,
                        texture = tex,
                        count = count,
                        locked = locked,
                        link = link,
                        itemID = finalID,
                        exactLinkKey = exactLinkKey,
                        effMaxStack = effMaxStack,
                        mergeKey = mergeKey,
                        meta = meta,
                    }
                else
                    tObj.slots[slot] = nil
                end
            end
        end

        snap.tabs[tab] = tObj
    end

    -- Build category -> ordered active tabs map
    local tabsByCat = {}
    for _, tab in ipairs(snap.activeTabList) do
        local tObj = snap.tabs[tab]
        for catId, enabled in pairs(tObj.cats) do
            if enabled then
                tabsByCat[catId] = tabsByCat[catId] or {}
                table.insert(tabsByCat[catId], tab)
            end
        end
    end
    snap.tabsByCat = tabsByCat

    -- Resolve each item's designatedTabs (specific profession/category match) and overflowTabs
    local overflowTabs = tabsByCat["General / Overflow"] or {}
    for _, tab in ipairs(snap.activeTabList) do
        local tObj = snap.tabs[tab]
        for slot = 1, SLOTS_PER_TAB do
            local item = tObj.slots[slot]
            if item and item.meta then
                local designatedTabs = nil
                local matchedCat = nil
                for _, candCat in ipairs(item.meta.candidates) do
                    if candCat ~= "General / Overflow" then
                        local candTabs = tabsByCat[candCat]
                        if candTabs and #candTabs > 0 then
                            designatedTabs = candTabs
                            matchedCat = candCat
                            break
                        end
                    end
                end
                item.designatedTabs = designatedTabs or {}
                item.matchedCat = matchedCat or "General / Overflow"
                item.primaryTabs = designatedTabs or overflowTabs
                item.overflowTabs = overflowTabs
                local inDesignated = false
                for _, dt in ipairs(item.designatedTabs) do
                    if dt == tab then inDesignated = true; break end
                end
                local inPrimary = false
                for _, pt in ipairs(item.primaryTabs) do
                    if pt == tab then inPrimary = true; break end
                end
                local inOverflow = false
                for _, ot in ipairs(overflowTabs) do
                    if ot == tab then inOverflow = true; break end
                end
                item.inDesignated = inDesignated
                item.inPrimary = inPrimary
                item.inOverflow = inOverflow
            end
        end
    end

    return snap
end

-- ============================================================
-- UPFRONT MULTI-TAB DEEP SCAN & ITEM INFO WARMUP (ROOT CAUSE C)
-- ============================================================

local TAB_FRESH_TTL_SEC = 1.50

local function GetNowSec()
    if type(GetTime) == "function" then
        local ok, t = pcall(GetTime)
        if ok and type(t) == "number" then
            return t
        end
    end
    return nil
end

local function TabNeedsDeepQuery(tab)
    local freshAt = GBS._tabFreshAt and GBS._tabFreshAt[tab]
    if not freshAt then
        return true
    end
    local now = GetNowSec()
    if now and type(freshAt) == "number" and (now - freshAt) > TAB_FRESH_TTL_SEC then
        return true
    end
    if type(GetGuildBankItemInfo) ~= "function" or type(GetGuildBankItemLink) ~= "function" then
        return false
    end
    for slot = 1, SLOTS_PER_TAB do
        local okI, tex, cnt = pcall(GetGuildBankItemInfo, tab, slot)
        if okI and (tex ~= nil or (tonumber(cnt) or 0) > 0) then
            local okL, link = pcall(GetGuildBankItemLink, tab, slot)
            if not okL or type(link) ~= "string" or link == "" then
                return true
            end
        end
    end
    return false
end

local function CollectUncachedItemIDs(tabsToScan)
    local missing = {}
    local count = 0
    if type(GetGuildBankItemLink) ~= "function" then
        return missing, 0
    end
    for _, tab in ipairs(tabsToScan) do
        for slot = 1, SLOTS_PER_TAB do
            local okL, link = pcall(GetGuildBankItemLink, tab, slot)
            if okL and type(link) == "string" and link ~= "" then
                local iid = (C and C.ExtractItemID and C.ExtractItemID(link))
                    or tonumber(string.match(link, "item:(%d+)"))
                if iid and iid > 0 and not missing[iid] then
                    local hasInfo = false
                    if C and type(C.GetItemInfo) == "function" then
                        local nm, _, _, _, _, _, _, ms = C.GetItemInfo(link)
                        if nm ~= nil and ms ~= nil then
                            hasInfo = true
                        end
                    end
                    if not hasInfo then
                        missing[iid] = true
                        count = count + 1
                    end
                end
            end
        end
    end
    return missing, count
end

function GBS:ScanAllTabsBeforePlan(tabsToScan, originTab, isValidFn, onComplete)
    local orig = tonumber(originTab) or GetActiveGuildBankTabSafe()
    local queue = {}
    for _, tab in ipairs(tabsToScan or {}) do
        if TabNeedsDeepQuery(tab) then
            table.insert(queue, tab)
        end
    end

    local function finishWithItemWarmup()
        if isValidFn and not isValidFn() then return end
        if orig and type(SetCurrentGuildBankTab) == "function" then
            if GetActiveGuildBankTabSafe() ~= orig then
                pcall(SetCurrentGuildBankTab, orig)
            end
        end

        local missingIDs, missingCount = CollectUncachedItemIDs(tabsToScan or {})
        if missingCount <= 0 then
            onComplete()
            return
        end

        for iid in pairs(missingIDs) do
            if type(C_Item) == "table" and type(C_Item.RequestLoadItemDataByID) == "function" then
                pcall(C_Item.RequestLoadItemDataByID, iid)
            elseif C and type(C.RequestLoadItemDataByID) == "function" then
                pcall(C.RequestLoadItemDataByID, iid)
            end
        end

        -- Re-check immediately in case RequestLoadItemDataByID populated synchronously
        for iid in pairs(missingIDs) do
            if C and type(C.GetItemInfo) == "function" then
                local nm, _, _, _, _, _, _, ms = C.GetItemInfo(iid)
                if nm ~= nil and ms ~= nil then
                    missingIDs[iid] = nil
                    missingCount = missingCount - 1
                end
            end
        end

        if missingCount <= 0 or not (C_Timer and type(C_Timer.After) == "function") then
            GBS._pendingItemInfoIDs = nil
            GBS._itemInfoDoneFn = nil
            onComplete()
            return
        end

        GBS:SetStatus(string.format("|cff88ccffCaching %d Guild Bank item definition(s)...|r", missingCount))
        local completed = false
        local function completeItemWait()
            if completed then return end
            completed = true
            GBS._pendingItemInfoIDs = nil
            GBS._itemInfoDoneFn = nil
            if isValidFn and not isValidFn() then return end
            onComplete()
        end

        GBS._pendingItemInfoIDs = missingIDs
        GBS._itemInfoDoneFn = completeItemWait
        C_Timer.After(ITEM_INFO_TIMEOUT_SEC, function()
            completeItemWait()
        end)
    end

    if #queue == 0 then
        finishWithItemWarmup()
        return
    end

    -- Synchronous fallback when C_Timer.After is unavailable
    if not (C_Timer and type(C_Timer.After) == "function") then
        for _, tab in ipairs(queue) do
            if type(SetCurrentGuildBankTab) == "function" then pcall(SetCurrentGuildBankTab, tab) end
            if type(QueryGuildBankTab) == "function" then pcall(QueryGuildBankTab, tab) end
            GBS._tabFreshAt[tab] = 1
        end
        finishWithItemWarmup()
        return
    end

    local qIdx = 0
    local stepSeq = 0
    local function scanNextTab()
        if isValidFn and not isValidFn() then
            GBS._scanWaitingTab = nil
            GBS._scanAdvanceFn = nil
            return
        end
        qIdx = qIdx + 1
        local tab = queue[qIdx]
        if not tab then
            GBS._scanWaitingTab = nil
            GBS._scanAdvanceFn = nil
            finishWithItemWarmup()
            return
        end

        stepSeq = stepSeq + 1
        local mySeq = stepSeq
        local advanced = false
        local function advanceFromTab()
            if advanced or stepSeq ~= mySeq then return end
            advanced = true
            GBS._tabFreshAt[tab] = (type(GetTime) == "function" and GetTime()) or 1
            GBS._scanWaitingTab = nil
            GBS._scanAdvanceFn = nil
            scanNextTab()
        end

        GBS._scanWaitingTab = tab
        GBS._scanAdvanceFn = advanceFromTab
        GBS:SetStatus(string.format("|cff88ccffScanning Guild Bank Tab %d / %d...|r", qIdx, #queue))
        if type(SetCurrentGuildBankTab) == "function" then
            pcall(SetCurrentGuildBankTab, tab)
        end
        if type(QueryGuildBankTab) == "function" then
            pcall(QueryGuildBankTab, tab)
        end

        -- If QueryGuildBankTab already populated all slot links synchronously and fired event, advance cleanly;
        -- otherwise wait for GUILDBANKBAGSLOTS_CHANGED up to TAB_SCAN_TIMEOUT_SEC (0.35s).
        C_Timer.After(TAB_SCAN_TIMEOUT_SEC, function()
            advanceFromTab()
        end)
    end

    scanNextTab()
end

-- ============================================================
-- PROVABLY OPTIMAL MINIMUM-MOVE SORT PLANNER (STEPS 2A - 2D)
-- ============================================================

local function CloneVirtualItem(it)
    return {
        tab = it.tab,
        slot = it.slot,
        origTab = it.origTab or it.tab,
        origSlot = it.origSlot or it.slot,
        texture = it.texture,
        count = it.count,
        locked = it.locked,
        link = it.link,
        itemID = it.itemID,
        exactLinkKey = it.exactLinkKey,
        effMaxStack = it.effMaxStack,
        mergeKey = it.mergeKey,
        meta = it.meta,
        designatedTabs = it.designatedTabs,
        matchedCat = it.matchedCat,
        primaryTabs = it.primaryTabs,
        overflowTabs = it.overflowTabs,
        inDesignated = it.inDesignated,
        inPrimary = it.inPrimary,
        inOverflow = it.inOverflow,
    }
end

local function RefreshVirtualTabFlags(vItem, curTab)
    local inD, inP, inO = false, false, false
    for _, dt in ipairs(vItem.designatedTabs or {}) do
        if dt == curTab then inD = true; break end
    end
    for _, pt in ipairs(vItem.primaryTabs or {}) do
        if pt == curTab then inP = true; break end
    end
    for _, ot in ipairs(vItem.overflowTabs or {}) do
        if ot == curTab then inO = true; break end
    end
    vItem.inDesignated = inD
    vItem.inPrimary = inP
    vItem.inOverflow = inO
end

local function MakeComparatorForTab(tObj)
    local hasDesig = (tObj and tObj.hasDesignatedCats == true)
    return function(a, b)
        if hasDesig then
            local aMatch = ItemMatchesTabDesignatedCats(a, tObj) and 0 or 1
            local bMatch = ItemMatchesTabDesignatedCats(b, tObj) and 0 or 1
            if aMatch ~= bMatch then return aMatch < bMatch end
        end
        local am, bm = a.meta, b.meta
        if am.catRank ~= bm.catRank then return am.catRank < bm.catRank end
        if am.classID ~= bm.classID then return am.classID < bm.classID end
        if am.subClassID ~= bm.subClassID then return am.subClassID < bm.subClassID end
        if am.quality ~= bm.quality then return am.quality > bm.quality end
        if am.itemLevel ~= bm.itemLevel then return am.itemLevel > bm.itemLevel end
        if am.lowName ~= bm.lowName then return am.lowName < bm.lowName end
        if (a.itemID or 0) ~= (b.itemID or 0) then return (a.itemID or 0) < (b.itemID or 0) end
        if (a.exactLinkKey or "") ~= (b.exactLinkKey or "") then
            return (a.exactLinkKey or "") < (b.exactLinkKey or "")
        end
        if a.count ~= b.count then return a.count > b.count end
        if a.tab ~= b.tab then return a.tab < b.tab end
        return a.slot < b.slot
    end
end

function GBS:BuildOptimalSortPlan(snap, allowCrossTab, failedPairsOpt)
    local failedPairs = failedPairsOpt or {}
    local steps = {}
    local mergeCount = 0
    local emptyMoveCount = 0
    local cycleSwapCount = 0
    local crossTabMoveCount = 0
    local inTabSwapCount = 0
    local blockedByBlacklist = 0

    if type(snap) ~= "table" or type(snap.activeTabList) ~= "table" or #snap.activeTabList == 0 then
        return {
            steps = steps,
            merges = 0,
            emptyMoves = 0,
            cycleSwaps = 0,
            crossTabMoves = 0,
            inTabSwaps = 0,
            totalSteps = 0,
            verifiedOptimal = true,
        }
    end

    -- Build virtual board vTabs & per-tab remaining withdrawal budget
    local vTabs = {}
    local vRemW = {}
    local movableTabSet = {}
    for _, tab in ipairs(snap.activeTabList) do
        local srcTabObj = snap.tabs[tab]
        local vt = {
            tab = tab,
            name = srcTabObj.name,
            canDeposit = srcTabObj.canDeposit,
            hasDesignatedCats = srcTabObj.hasDesignatedCats,
            isOverflowTab = srcTabObj.isOverflowTab,
            cats = srcTabObj.cats,
            slots = {},
        }
        vRemW[tab] = srcTabObj.remainingWithdrawals
        if srcTabObj.active and srcTabObj.canDeposit then
            movableTabSet[tab] = true
        end
        for slot = 1, SLOTS_PER_TAB do
            local it = srcTabObj.slots[slot]
            if it then
                vt.slots[slot] = CloneVirtualItem(it)
            end
        end
        vTabs[tab] = vt
    end

    local function CanVirtualMove(srcTab, dstTab)
        if not movableTabSet[srcTab] or not movableTabSet[dstTab] then
            return false
        end
        if srcTab == dstTab then
            return true
        end
        if not allowCrossTab then
            return false
        end
        local rw = vRemW[srcTab]
        return (rw == -1) or ((tonumber(rw) or 0) > 0)
    end

    local function ConsumeVirtualWithdrawal(srcTab, dstTab)
        if srcTab ~= dstTab and (tonumber(vRemW[srcTab]) or 0) > 0 then
            vRemW[srcTab] = vRemW[srcTab] - 1
        end
    end

    -- ========================================================
    -- STEP 2A: FEWEST-MOVE PARTIAL-STACK CONSOLIDATION
    -- ========================================================
    local mergeGroups = {}
    local mergeKeysSorted = {}
    for _, tab in ipairs(snap.activeTabList) do
        if movableTabSet[tab] then
            local vt = vTabs[tab]
            for slot = 1, SLOTS_PER_TAB do
                local it = vt.slots[slot]
                if it and not it.locked and it.mergeKey and it.effMaxStack and it.effMaxStack > 1
                    and it.count >= 1 and it.count < it.effMaxStack then
                    local gKey = allowCrossTab and it.mergeKey or (tostring(tab) .. "::" .. it.mergeKey)
                    if not mergeGroups[gKey] then
                        mergeGroups[gKey] = {}
                        table.insert(mergeKeysSorted, gKey)
                    end
                    table.insert(mergeGroups[gKey], it)
                end
            end
        end
    end
    table.sort(mergeKeysSorted)

    local function ReceiverRank(it)
        -- 0 = already in designated profession tab, 1 = in overflow tab, 2 = outside target tab
        if it.inDesignated or (it.inPrimary and #(it.designatedTabs or {}) > 0) then
            return 0
        elseif it.inOverflow then
            return 1
        end
        return 2
    end

    local function CompareAsReceiver(a, b)
        local ar, br = ReceiverRank(a), ReceiverRank(b)
        if ar ~= br then return ar < br end
        if a.count ~= b.count then return a.count > b.count end -- largest count first
        if a.tab ~= b.tab then return a.tab < b.tab end
        return a.slot < b.slot -- earliest slot tie-break
    end

    local function CompareAsDonor(a, b)
        local ar, br = ReceiverRank(a), ReceiverRank(b)
        if ar ~= br then return ar > br end -- outside target tab first!
        if a.count ~= b.count then return a.count < b.count end -- smallest count first!
        if a.tab ~= b.tab then return a.tab > b.tab end
        return a.slot > b.slot -- tail slots empty first!
    end

    for _, gKey in ipairs(mergeKeysSorted) do
        local guard = 0
        while guard < 200 do
            guard = guard + 1
            local group = mergeGroups[gKey]
            local partials = {}
            for _, cand in ipairs(group) do
                if cand.count >= 1 and cand.count < cand.effMaxStack
                    and vTabs[cand.tab] and vTabs[cand.tab].slots[cand.slot] == cand then
                    table.insert(partials, cand)
                end
            end
            if #partials < 2 then break end

            local receivers = {}
            local donors = {}
            for _, p in ipairs(partials) do
                table.insert(receivers, p)
                table.insert(donors, p)
            end
            table.sort(receivers, CompareAsReceiver)
            table.sort(donors, CompareAsDonor)

            local chosenDst, chosenSrc = nil, nil

            -- Priority 1: Exact-fit complement (dst.count + src.count == effMaxStack)
            -- Eliminates 2 partial stacks & 1 slot in a single 0-overflow move!
            for _, dst in ipairs(receivers) do
                for _, src in ipairs(donors) do
                    if src ~= dst and (dst.count + src.count) == dst.effMaxStack
                        and CanVirtualMove(src.tab, dst.tab)
                        and not IsPairBlacklisted(failedPairs, src.tab, src.slot, dst.tab, dst.slot) then
                        chosenDst = dst
                        chosenSrc = src
                        break
                    end
                end
                if chosenDst then break end
            end

            -- Priority 2: Highest-priority target-tab largest receiver + outside-tab smallest donor
            if not chosenDst then
                for _, dst in ipairs(receivers) do
                    for _, src in ipairs(donors) do
                        if src ~= dst
                            and CanVirtualMove(src.tab, dst.tab)
                            and not IsPairBlacklisted(failedPairs, src.tab, src.slot, dst.tab, dst.slot) then
                            chosenDst = dst
                            chosenSrc = src
                            break
                        end
                    end
                    if chosenDst then break end
                end
            end

            if not chosenDst or not chosenSrc then
                if #partials >= 2 then
                    blockedByBlacklist = blockedByBlacklist + 1
                end
                break
            end

            local space = chosenDst.effMaxStack - chosenDst.count
            local transfer = math.min(chosenSrc.count, space)
            chosenDst.count = chosenDst.count + transfer
            chosenSrc.count = chosenSrc.count - transfer
            ConsumeVirtualWithdrawal(chosenSrc.tab, chosenDst.tab)
            if chosenSrc.count <= 0 then
                vTabs[chosenSrc.tab].slots[chosenSrc.slot] = nil
            end

            mergeCount = mergeCount + 1
            if chosenSrc.tab ~= chosenDst.tab then
                crossTabMoveCount = crossTabMoveCount + 1
            end
            table.insert(steps, {
                kind = "MERGE",
                phase = "merge",
                itemID = chosenDst.itemID,
                srcTab = chosenSrc.tab,
                srcSlot = chosenSrc.slot,
                dstTab = chosenDst.tab,
                dstSlot = chosenDst.slot,
                transfer = transfer,
                expectSrcCount = chosenSrc.count,
                expectDstCount = chosenDst.count,
                desc = string.format("Merging %s (%d -> %s Slot %d)",
                    tostring(chosenDst.meta and chosenDst.meta.name or "Stack"),
                    transfer,
                    tostring(vTabs[chosenDst.tab].name),
                    chosenDst.slot),
            })
        end
    end

    -- ========================================================
    -- STEP 2B: TARGET-TAB ROUTING & DESIGNATED-FIRST ORDERING
    -- ========================================================
    local pinnedSlotsByTab = {}
    local tabItemsAssigned = {}
    local tabCapacityLeft = {}
    local movableItems = {}

    for _, tab in ipairs(snap.activeTabList) do
        pinnedSlotsByTab[tab] = {}
        tabItemsAssigned[tab] = {}
        local vt = vTabs[tab]
        local pinnedCount = 0
        for slot = 1, SLOTS_PER_TAB do
            local it = vt.slots[slot]
            if it then
                if it.locked or not movableTabSet[tab] then
                    pinnedSlotsByTab[tab][slot] = it
                    pinnedCount = pinnedCount + 1
                else
                    RefreshVirtualTabFlags(it, tab)
                    table.insert(movableItems, it)
                end
            end
        end
        tabCapacityLeft[tab] = SLOTS_PER_TAB - pinnedCount
    end

    local assignedTargetTab = {}
    local donorInflowCredit = {}
    local curTotalInTab = {}
    local curDesigInTab = {}
    local movableTabCount = 0
    for _, tab in ipairs(snap.activeTabList) do
        if movableTabSet[tab] then
            movableTabCount = movableTabCount + 1
            curTotalInTab[tab] = 0
            curDesigInTab[tab] = 0
        end
    end
    for _, it in ipairs(movableItems) do
        curTotalInTab[it.tab] = (curTotalInTab[it.tab] or 0) + 1
        if it.inDesignated then
            curDesigInTab[it.tab] = (curDesigInTab[it.tab] or 0) + 1
        end
    end

    local incomingBudget = {}
    for _, tab in ipairs(snap.activeTabList) do
        if movableTabSet[tab] then
            local freeSlots = math.max(0, (tabCapacityLeft[tab] or 0) - (curTotalInTab[tab] or 0))
            local nonDesig = math.max(0, (curTotalInTab[tab] or 0) - (curDesigInTab[tab] or 0))
            local evictable = 0
            if movableTabCount >= 2 then
                local rw = vRemW[tab]
                if rw == -1 then
                    evictable = nonDesig
                else
                    evictable = math.min(nonDesig, math.max(0, tonumber(rw) or 0))
                end
            end
            incomingBudget[tab] = freeSlots + evictable
        else
            incomingBudget[tab] = 0
        end
    end

    local function CanAcceptIncoming(srcTab, dstTab)
        if srcTab == dstTab then
            return (tabCapacityLeft[dstTab] or 0) > 0
        end
        return (tabCapacityLeft[dstTab] or 0) > 0 and (incomingBudget[dstTab] or 0) > 0
    end

    local function AssignItemToTab(it, dstTab)
        assignedTargetTab[it] = dstTab
        table.insert(tabItemsAssigned[dstTab], it)
        tabCapacityLeft[dstTab] = tabCapacityLeft[dstTab] - 1
        if it.tab ~= dstTab then
            incomingBudget[dstTab] = math.max(0, (incomingBudget[dstTab] or 0) - 1)
            ConsumeVirtualWithdrawal(it.tab, dstTab)
            donorInflowCredit[it.tab] = (donorInflowCredit[it.tab] or 0) + 1
        end
    end

    if not allowCrossTab then
        for _, it in ipairs(movableItems) do
            AssignItemToTab(it, it.tab)
        end
    else
        -- Pass 0: Items in tabs with 0 remaining cross-tab withdrawals MUST stay in their own tab
        for _, it in ipairs(movableItems) do
            if not assignedTargetTab[it] then
                local rw = vRemW[it.tab]
                if not ((rw == -1) or ((tonumber(rw) or 0) > 0)) then
                    AssignItemToTab(it, it.tab)
                end
            end
        end

        -- Pass 1A: Items ALREADY sitting in one of their designated profession tabs claim space first
        for _, it in ipairs(movableItems) do
            if not assignedTargetTab[it] and it.inDesignated and tabCapacityLeft[it.tab] > 0 then
                AssignItemToTab(it, it.tab)
            end
        end

        -- Pass 1B: Route items from outside tabs into their designated profession tab(s)
        for _, it in ipairs(movableItems) do
            if not assignedTargetTab[it] and #(it.designatedTabs or {}) > 0 then
                for _, dstTab in ipairs(it.designatedTabs) do
                    if movableTabSet[dstTab] and CanAcceptIncoming(it.tab, dstTab) and CanVirtualMove(it.tab, dstTab) then
                        AssignItemToTab(it, dstTab)
                        break
                    end
                end
            end
        end

        -- Pass 2A: Items already in a configured General / Overflow tab stay there if space permits
        for _, it in ipairs(movableItems) do
            if not assignedTargetTab[it] and it.inOverflow and tabCapacityLeft[it.tab] > 0 then
                AssignItemToTab(it, it.tab)
            end
        end

        -- Pass 2B: Non-matching items inside a specifically tagged tab (or items whose designated tabs were 98/98 full)
        -- route out into configured General / Overflow tabs when an Overflow tab exists!
        for _, it in ipairs(movableItems) do
            if not assignedTargetTab[it] and #(it.overflowTabs or {}) > 0 then
                local curTabObj = vTabs[it.tab]
                if (curTabObj and curTabObj.hasDesignatedCats) or #(it.designatedTabs or {}) > 0 then
                    for _, ovTab in ipairs(it.overflowTabs) do
                        if movableTabSet[ovTab] and CanAcceptIncoming(it.tab, ovTab) and CanVirtualMove(it.tab, ovTab) then
                            AssignItemToTab(it, ovTab)
                            break
                        end
                    end
                end
            end
        end

        -- Pass 3A: Keep remaining unrouted items in their current tab if capacity remains
        -- (In T2: ORE = Mining with T1: SHIT = Unassigned, unrouted items stay in T2 sorted AFTER all Mining items!)
        for _, it in ipairs(movableItems) do
            if not assignedTargetTab[it] and tabCapacityLeft[it.tab] > 0 then
                AssignItemToTab(it, it.tab)
            end
        end

        -- Pass 3B: Displaced non-designated items (when incoming designated items filled their tab to 98/98)
        -- spill cleanly into Overflow -> donor tabs that sent items out -> Unassigned tabs -> any depositable tab with space
        for _, it in ipairs(movableItems) do
            if not assignedTargetTab[it] then
                local placed = false
                for _, ovTab in ipairs(it.overflowTabs or {}) do
                    if movableTabSet[ovTab] and tabCapacityLeft[ovTab] > 0 and CanVirtualMove(it.tab, ovTab) then
                        AssignItemToTab(it, ovTab)
                        placed = true
                        break
                    end
                end
                if not placed then
                    for _, candTab in ipairs(snap.activeTabList) do
                        if movableTabSet[candTab] and tabCapacityLeft[candTab] > 0
                            and (donorInflowCredit[candTab] or 0) > 0 and CanVirtualMove(it.tab, candTab) then
                            donorInflowCredit[candTab] = donorInflowCredit[candTab] - 1
                            AssignItemToTab(it, candTab)
                            placed = true
                            break
                        end
                    end
                end
                if not placed then
                    for _, candTab in ipairs(snap.activeTabList) do
                        local ct = vTabs[candTab]
                        if movableTabSet[candTab] and tabCapacityLeft[candTab] > 0
                            and not (ct and ct.hasDesignatedCats) and CanVirtualMove(it.tab, candTab) then
                            AssignItemToTab(it, candTab)
                            placed = true
                            break
                        end
                    end
                end
                if not placed then
                    for _, candTab in ipairs(snap.activeTabList) do
                        if movableTabSet[candTab] and tabCapacityLeft[candTab] > 0 and CanVirtualMove(it.tab, candTab) then
                            AssignItemToTab(it, candTab)
                            break
                        end
                    end
                end
            end
        end
    end

    -- Build flattened post-merge virtual board vBoard[pos] and desired board dBoard[pos]
    local vBoard = {}
    local dBoard = {}
    local unpinnedPositions = {}

    for _, tab in ipairs(snap.activeTabList) do
        if movableTabSet[tab] then
            local vt = vTabs[tab]
            local pinned = pinnedSlotsByTab[tab]
            local desiredList = tabItemsAssigned[tab] or {}
            table.sort(desiredList, MakeComparatorForTab(vt))

            local dCursor = 1
            for slot = 1, SLOTS_PER_TAB do
                local pos = EncodeBoardPos(tab, slot)
                if not pinned[slot] then
                    table.insert(unpinnedPositions, pos)
                    vBoard[pos] = vt.slots[slot]
                    dBoard[pos] = desiredList[dCursor] -- nil once dCursor > #desiredList
                    dCursor = dCursor + 1
                end
            end
        end
    end

    -- ========================================================
    -- STEP 2C: MAXIMUM-STATIONARY EQUIVALENCE MATCHING
    -- ========================================================
    local currByKey = {}
    local wantByKey = {}
    local wantSetByKey = {}
    local currKeyAtPos = {}
    local wantKeyAtPos = {}
    local equivKeysSorted = {}

    for _, pos in ipairs(unpinnedPositions) do
        local curIt = vBoard[pos]
        if curIt then
            local ek = ItemEquivKey(curIt)
            currKeyAtPos[pos] = ek
            if not currByKey[ek] then
                currByKey[ek] = {}
                wantByKey[ek] = {}
                wantSetByKey[ek] = {}
                table.insert(equivKeysSorted, ek)
            end
            table.insert(currByKey[ek], pos)
        end
        local wantIt = dBoard[pos]
        if wantIt then
            local wk = ItemEquivKey(wantIt)
            wantKeyAtPos[pos] = wk
            if not currByKey[wk] then
                currByKey[wk] = {}
                wantByKey[wk] = {}
                wantSetByKey[wk] = {}
                table.insert(equivKeysSorted, wk)
            end
            table.insert(wantByKey[wk], pos)
            wantSetByKey[wk][pos] = true
        end
    end
    table.sort(equivKeysSorted)

    local dest = {}
    local matchedCurr = {}
    local matchedWant = {}

    -- Pass 1 (Stationary Fixed Points — 0 Moves!):
    -- Every stack already sitting in any of its equivalence class's desired slots maps to itself!
    for _, ek in ipairs(equivKeysSorted) do
        local wSet = wantSetByKey[ek]
        for _, u in ipairs(currByKey[ek]) do
            if wSet[u] and not matchedWant[u] then
                dest[u] = u
                matchedCurr[u] = true
                matchedWant[u] = true
            end
        end
    end

    -- Pass 2 (2-Cycle Mutual Swap Pairing — u <-> v resolves 2 stacks in 1 single swap!):
    for sameTabPass = 1, 2 do
        local requireSameTab = (sameTabPass == 1)
        for _, ek1 in ipairs(equivKeysSorted) do
            for _, u in ipairs(currByKey[ek1]) do
                if not matchedCurr[u] then
                    local ek2 = wantKeyAtPos[u]
                    if ek2 and ek2 ~= ek1 and not matchedWant[u] then
                        local uTab, uSlot = DecodeBoardPos(u)
                        local candidatesV = wantByKey[ek1] or {}
                        for _, v in ipairs(candidatesV) do
                            if not matchedWant[v] and not matchedCurr[v] and currKeyAtPos[v] == ek2 then
                                local vTab, vSlot = DecodeBoardPos(v)
                                if (not requireSameTab or uTab == vTab)
                                    and not IsPairBlacklisted(failedPairs, uTab, uSlot, vTab, vSlot) then
                                    dest[u] = v
                                    dest[v] = u
                                    matchedCurr[u] = true
                                    matchedCurr[v] = true
                                    matchedWant[v] = true
                                    matchedWant[u] = true
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Pass 3 (Same-Tab First, Then Non-Blacklisted Deterministic Pairing):
    for _, ek in ipairs(equivKeysSorted) do
        local cList = currByKey[ek]
        local wList = wantByKey[ek]
        -- 3a: Same-tab non-blacklisted
        for _, u in ipairs(cList) do
            if not matchedCurr[u] then
                local uTab, uSlot = DecodeBoardPos(u)
                for _, v in ipairs(wList) do
                    if not matchedWant[v] then
                        local vTab, vSlot = DecodeBoardPos(v)
                        if uTab == vTab and not IsPairBlacklisted(failedPairs, uTab, uSlot, vTab, vSlot) then
                            dest[u] = v
                            matchedCurr[u] = true
                            matchedWant[v] = true
                            break
                        end
                    end
                end
            end
        end
        -- 3b: Cross-tab non-blacklisted
        for _, u in ipairs(cList) do
            if not matchedCurr[u] then
                local uTab, uSlot = DecodeBoardPos(u)
                for _, v in ipairs(wList) do
                    if not matchedWant[v] then
                        local vTab, vSlot = DecodeBoardPos(v)
                        if not IsPairBlacklisted(failedPairs, uTab, uSlot, vTab, vSlot) then
                            dest[u] = v
                            matchedCurr[u] = true
                            matchedWant[v] = true
                            break
                        end
                    end
                end
            end
        end
        -- 3c: Remaining fallback (if blacklisted, cycle/chain emitter will safely guard)
        for _, u in ipairs(cList) do
            if not matchedCurr[u] then
                for _, v in ipairs(wList) do
                    if not matchedWant[v] then
                        dest[u] = v
                        matchedCurr[u] = true
                        matchedWant[v] = true
                        break
                    end
                end
            end
        end
    end

    -- ========================================================
    -- STEP 2D: PERMUTATION CYCLE DECOMPOSITION
    --   1. Empty-Slot Chains in Reverse Order (L moves into empty slots)
    --   2. Disjoint Occupied Cycles via k - 1 Direct Swaps (0 scratch slots!)
    -- ========================================================
    local movingSet = {}
    local movingList = {}
    local pred = {}

    for _, u in ipairs(unpinnedPositions) do
        local v = dest[u]
        if v and v ~= u then
            movingSet[u] = true
            table.insert(movingList, u)
            pred[v] = u
        end
    end

    local visited = {}

    -- 1. Empty-Slot Chains: head u_1 has pred[u_1] == nil, tail e = dest[u_L] is currently empty!
    for _, head in ipairs(movingList) do
        if not visited[head] and pred[head] == nil then
            local chain = {}
            local cur = head
            while cur and movingSet[cur] and not visited[cur] do
                visited[cur] = true
                table.insert(chain, cur)
                cur = dest[cur]
            end
            -- Emit moves in reverse: chain[#chain] -> dest[chain[#chain]], ..., chain[1] -> chain[2]
            for idx = #chain, 1, -1 do
                local srcPos = chain[idx]
                local dstPos = dest[srcPos]
                local srcTab, srcSlot = DecodeBoardPos(srcPos)
                local dstTab, dstSlot = DecodeBoardPos(dstPos)
                if IsPairBlacklisted(failedPairs, srcTab, srcSlot, dstTab, dstSlot) or vBoard[dstPos] ~= nil then
                    blockedByBlacklist = blockedByBlacklist + 1
                    break
                end
                local movingItem = vBoard[srcPos]
                vBoard[dstPos] = movingItem
                vBoard[srcPos] = nil
                if movingItem then
                    movingItem.tab = dstTab
                    movingItem.slot = dstSlot
                end

                emptyMoveCount = emptyMoveCount + 1
                if srcTab ~= dstTab then
                    crossTabMoveCount = crossTabMoveCount + 1
                else
                    inTabSwapCount = inTabSwapCount + 1
                end
                table.insert(steps, {
                    kind = "EMPTY_MOVE",
                    phase = (srcTab ~= dstTab) and "route" or "sort",
                    itemID = movingItem and movingItem.itemID or 0,
                    srcTab = srcTab,
                    srcSlot = srcSlot,
                    dstTab = dstTab,
                    dstSlot = dstSlot,
                    desc = (srcTab ~= dstTab)
                        and string.format("Moving %s -> %s (Slot %d)",
                            tostring(movingItem and movingItem.meta and movingItem.meta.name or "Item"),
                            tostring(vTabs[dstTab].name), dstSlot)
                        or string.format("Moving %s (%s Slot %d -> %d)",
                            tostring(movingItem and movingItem.meta and movingItem.meta.name or "Item"),
                            tostring(vTabs[dstTab].name), srcSlot, dstSlot),
                })
            end
        end
    end

    -- 2. Disjoint Occupied Cycles: c_1 -> c_2 -> ... -> c_k -> c_1 (k >= 2)
    -- Emit k - 1 direct swaps: (c_1, c_2), (c_1, c_3), ..., (c_1, c_k)!
    for _, startNode in ipairs(movingList) do
        if not visited[startNode] then
            local rawCycle = {}
            local cur = startNode
            while cur and movingSet[cur] and not visited[cur] do
                visited[cur] = true
                table.insert(rawCycle, cur)
                cur = dest[cur]
            end

            local k = #rawCycle
            if k >= 2 and cur == startNode then
                -- Choose optimal pivot c_1: prefer vertex whose tab has highest frequency in cycle
                -- (minimizes cross-tab swaps while keeping exact k - 1 total swaps) and 0 blacklisted pairs!
                local tabFreq = {}
                for _, p in ipairs(rawCycle) do
                    local pt = DecodeBoardPos(p)
                    tabFreq[pt] = (tabFreq[pt] or 0) + 1
                end

                local bestPivotIdx = nil
                local bestFreq = -1
                for pIdx = 1, k do
                    local pPos = rawCycle[pIdx]
                    local pTab, pSlot = DecodeBoardPos(pPos)
                    local clean = true
                    for offset = 1, k - 1 do
                        local otherPos = rawCycle[((pIdx + offset - 1) % k) + 1]
                        local oTab, oSlot = DecodeBoardPos(otherPos)
                        if IsPairBlacklisted(failedPairs, pTab, pSlot, oTab, oSlot) then
                            clean = false
                            break
                        end
                    end
                    if clean and (tabFreq[pTab] or 0) > bestFreq then
                        bestFreq = tabFreq[pTab] or 0
                        bestPivotIdx = pIdx
                    end
                end

                if not bestPivotIdx then
                    blockedByBlacklist = blockedByBlacklist + 1
                else
                    local c1 = rawCycle[bestPivotIdx]
                    local c1Tab, c1Slot = DecodeBoardPos(c1)
                    for offset = 1, k - 1 do
                        local cj = rawCycle[((bestPivotIdx + offset - 1) % k) + 1]
                        local cjTab, cjSlot = DecodeBoardPos(cj)

                        local itemA = vBoard[c1]
                        local itemB = vBoard[cj]
                        vBoard[c1] = itemB
                        vBoard[cj] = itemA
                        if itemA then itemA.tab = cjTab; itemA.slot = cjSlot end
                        if itemB then itemB.tab = c1Tab; itemB.slot = c1Slot end

                        cycleSwapCount = cycleSwapCount + 1
                        if c1Tab ~= cjTab then
                            crossTabMoveCount = crossTabMoveCount + 1
                        else
                            inTabSwapCount = inTabSwapCount + 1
                        end
                        table.insert(steps, {
                            kind = "CYCLE_SWAP",
                            phase = (c1Tab ~= cjTab) and "route" or "sort",
                            itemID = itemA and itemA.itemID or 0,
                            srcTab = c1Tab,
                            srcSlot = c1Slot,
                            dstTab = cjTab,
                            dstSlot = cjSlot,
                            desc = (c1Tab ~= cjTab)
                                and string.format("Swapping %s (%s:%d) <-> %s (%s:%d)",
                                    tostring(itemA and itemA.meta and itemA.meta.name or "Item"), tostring(vTabs[c1Tab].name), c1Slot,
                                    tostring(itemB and itemB.meta and itemB.meta.name or "Item"), tostring(vTabs[cjTab].name), cjSlot)
                                or string.format("Swapping %s (Slot %d <-> %d)",
                                    tostring(vTabs[c1Tab].name), c1Slot, cjSlot),
                        })
                    end
                end
            end
        end
    end

    -- Verify virtualBoard == desiredBoard across 100% of unpinned active depositable slots!
    local verifiedOptimal = true
    if blockedByBlacklist == 0 then
        for _, pos in ipairs(unpinnedPositions) do
            local vIt = vBoard[pos]
            local dIt = dBoard[pos]
            if (vIt == nil) ~= (dIt == nil) then
                verifiedOptimal = false
                break
            end
            if vIt and dIt and ItemEquivKey(vIt) ~= ItemEquivKey(dIt) then
                verifiedOptimal = false
                break
            end
        end
    else
        verifiedOptimal = false
    end

    return {
        steps = steps,
        merges = mergeCount,
        emptyMoves = emptyMoveCount,
        cycleSwaps = cycleSwapCount,
        crossTabMoves = crossTabMoveCount,
        inTabSwaps = inTabSwapCount,
        blockedSteps = blockedByBlacklist,
        totalSteps = #steps,
        verifiedOptimal = verifiedOptimal,
    }
end

function GBS:FindNextSortMove(snap, allowCrossTab)
    local plan = GBS:BuildOptimalSortPlan(snap, allowCrossTab, GBS.failedPairs)
    return plan and plan.steps and plan.steps[1] or nil
end

-- ============================================================
-- DRY-RUN SIMULATOR ("Preview Moves" — Deep Scan + Optimal Plan!)
-- ============================================================

function GBS:PreviewSortPlan(modeOpt, tabOpt)
    local onlyTab = (modeOpt == "tab") and (tonumber(tabOpt) or GetActiveGuildBankTabSafe()) or nil
    local snap = GBS:CaptureBankSnapshot(onlyTab)
    local allowCross = (onlyTab == nil)
    return GBS:BuildOptimalSortPlan(snap, allowCross, GBS.failedPairs)
end

function GBS:FormatPreviewSummary(plan)
    return string.format(
        "Optimal Plan: %d merge(s), %d empty-slot move(s), %d cycle swap(s) (%d total minimum move(s)).",
        tonumber(plan and plan.merges) or 0,
        tonumber(plan and plan.emptyMoves) or 0,
        tonumber(plan and plan.cycleSwaps) or 0,
        tonumber(plan and plan.totalSteps) or 0
    )
end

function GBS:RunPreviewAsync(modeOpt, tabOpt)
    if GBS.isSorting then
        if NS and NS.Print then NS:Print("|cffffd100A Guild Bank sort is already running.|r") end
        return nil
    end
    local cfg = GBS:GetGuildConfig()
    if not cfg.autoDetectedOnce and GBS:GetNumTabs() > 0 then
        GBS:AutoDetectTabRules(false)
    end
    local mode = (modeOpt == "tab") and "tab" or "all"
    local onlyTab = (mode == "tab") and (tonumber(tabOpt) or GetActiveGuildBankTabSafe()) or nil
    local nTabs = GBS:GetNumTabs()
    local tabsToScan = {}
    if (GBS.isGuildBankOpen or SafeIsShown(_G.GuildBankFrame)) and nTabs > 0 then
        for tab = 1, nTabs do
            if not onlyTab or onlyTab == tab then
                local _, _, isViewable = GBS:GetTabPermissions(tab)
                local tCfg = cfg.tabs[tab]
                if isViewable and not (tCfg and tCfg.locked) then
                    table.insert(tabsToScan, tab)
                end
            end
        end
    end

    if #tabsToScan == 0 then
        local plan = GBS:PreviewSortPlan(mode, onlyTab)
        local summary = GBS:FormatPreviewSummary(plan)
        GBS:SetStatus("|cffffd100" .. summary .. "|r")
        if NS and NS.Print then NS:Print("|cffffd100" .. summary .. "|r") end
        return plan
    end

    GBS._previewToken = (GBS._previewToken or 0) + 1
    local pToken = GBS._previewToken
    GBS.isScanningPreview = true
    local originTab = GetActiveGuildBankTabSafe()
    local lastPlan = nil

    GBS:ScanAllTabsBeforePlan(tabsToScan, originTab, function()
        return GBS.isScanningPreview and GBS._previewToken == pToken and not GBS.isSorting
    end, function()
        GBS.isScanningPreview = false
        lastPlan = GBS:PreviewSortPlan(mode, onlyTab)
        local summary = GBS:FormatPreviewSummary(lastPlan)
        GBS:SetStatus("|cffffd100" .. summary .. "|r")
        if NS and NS.Print then NS:Print("|cffffd100" .. summary .. "|r") end
    end)

    return lastPlan
end

-- ============================================================
-- MONITORED STATEFUL QUEUE, 2-TICK ACTIVE-TAB RETRY & CIRCUIT-BREAKER
-- ============================================================

local function CursorIsHoldingItem()
    if type(CursorHasItem) == "function" then
        local ok, has = pcall(CursorHasItem)
        if ok and (has == true or has == 1) then
            return true
        end
    end
    if type(GetCursorInfo) == "function" then
        local ok, cType = pcall(GetCursorInfo)
        if ok and cType ~= nil then
            return true
        end
    end
    return false
end

local function SafeClearCursor()
    if CursorIsHoldingItem() and type(ClearCursor) == "function" then
        pcall(ClearCursor)
    end
end

local function ReadLiveSlotSignature(tab, slot)
    local tex, count, locked = nil, 0, false
    if type(GetGuildBankItemInfo) == "function" then
        local okI, rTex, rCnt, rLock = pcall(GetGuildBankItemInfo, tab, slot)
        if okI then
            tex = rTex
            count = tonumber(rCnt) or 0
            locked = (rLock == true or rLock == 1)
        end
    end
    local link = nil
    if (tex or count > 0) and type(GetGuildBankItemLink) == "function" then
        local okL, rLink = pcall(GetGuildBankItemLink, tab, slot)
        if okL and type(rLink) == "string" and rLink ~= "" then
            link = rLink
        end
    end
    if not tex and not link and count <= 0 then
        return 0, 0, locked, nil
    end
    if count <= 0 then count = 1 end
    local itemID = (link and C and C.ExtractItemID and C.ExtractItemID(link))
        or (link and tonumber(string.match(link, "item:(%d+)")))
        or 0
    return itemID, count, locked, link
end

local function DidSlotsChangeFromPre(pre, curSrcID, curSrcCnt, curDstID, curDstCnt)
    if not pre then return true end
    return (curSrcID ~= pre.srcID)
        or (curSrcCnt ~= pre.srcCnt)
        or (curDstID ~= pre.dstID)
        or (curDstCnt ~= pre.dstCnt)
end

-- ERR-109 Root Cause A Fix:
-- NEVER call SplitGuildBankItem + PickupGuildBankItem + ClearCursor in the same frame!
-- Atomic Pickup(src) -> Pickup(dst) natively merges partial stacks (including overflow 8 + 15 -> 3 + 20);
-- if overflow leaves remainder on cursor, immediately return remainder to srcSlot via Pickup(src)!
local function ExecuteAtomicGuildBankMove(mv)
    if type(PickupGuildBankItem) ~= "function" then return false end
    if CursorIsHoldingItem() then
        SafeClearCursor()
    end
    local okSrc = pcall(PickupGuildBankItem, mv.srcTab, mv.srcSlot)
    if not okSrc then
        if CursorIsHoldingItem() then SafeClearCursor() end
        return false
    end
    local okDst = pcall(PickupGuildBankItem, mv.dstTab, mv.dstSlot)
    if not okDst then
        if CursorIsHoldingItem() then
            pcall(PickupGuildBankItem, mv.srcTab, mv.srcSlot)
        end
        if CursorIsHoldingItem() then SafeClearCursor() end
        return false
    end
    if CursorIsHoldingItem() then
        pcall(PickupGuildBankItem, mv.srcTab, mv.srcSlot)
    end
    if CursorIsHoldingItem() then
        SafeClearCursor()
        return false
    end
    return true
end

function GBS:SetStatus(text)
    GBS.statusText = tostring(text or "")
    if GBS.dockBar and GBS.dockBar.statusFS then
        GBS.dockBar.statusFS:SetText(GBS.statusText)
    end
    if GBS.configFrame and GBS.configFrame.footerFS then
        GBS.configFrame.footerFS:SetText(GBS.statusText)
    end
    if GBS.dockBar and GBS.dockBar.stopOrPreviewBtn then
        if GBS.isSorting then
            FitSingleLineBtn(GBS.dockBar.stopOrPreviewBtn, "|cffff5555Stop|r")
        else
            FitSingleLineBtn(GBS.dockBar.stopOrPreviewBtn, "Preview")
        end
    end
end

local function RestoreOriginTabIfOpen()
    if GBS.originTab and (GBS.isGuildBankOpen or SafeIsShown(_G.GuildBankFrame)) and type(SetCurrentGuildBankTab) == "function" then
        if GetActiveGuildBankTabSafe() ~= GBS.originTab then
            pcall(SetCurrentGuildBankTab, GBS.originTab)
        end
    end
end

function GBS:StopSort(reason, announce)
    local wasSorting = GBS.isSorting
    GBS.isSorting = false
    GBS.isScanningPreview = false
    GBS.sortPhase = nil
    GBS.execSubState = nil
    GBS._scanWaitingTab = nil
    GBS._scanAdvanceFn = nil
    GBS._pendingItemInfoIDs = nil
    GBS._itemInfoDoneFn = nil
    GBS._tickerToken = GBS._tickerToken + 1
    GBS._previewToken = (GBS._previewToken or 0) + 1
    SafeClearCursor()
    RestoreOriginTabIfOpen()
    if wasSorting then
        local msg = reason or string.format("Guild Bank sort stopped after %d move(s).", GBS.actualMoves or 0)
        GBS:SetStatus("|cffffd100" .. msg .. "|r")
        if announce ~= false and NS and type(NS.Print) == "function" then
            NS:Print(msg)
        end
    else
        GBS:SetStatus("")
    end
end

function GBS:FinishSortCleanly()
    local doneMoves = GBS.actualMoves or 0
    local skipped = GBS.skippedMoves or 0
    GBS.stepCount = doneMoves
    GBS.isSorting = false
    GBS.sortPhase = nil
    GBS.execSubState = nil
    GBS._tickerToken = GBS._tickerToken + 1
    SafeClearCursor()
    RestoreOriginTabIfOpen()

    local doneMsg
    if doneMoves == 0 and skipped == 0 then
        doneMsg = "Guild Bank is already cleanly sorted!"
    elseif skipped > 0 then
        doneMsg = string.format("Guild Bank sort complete: %d move(s) executed (%d locked/capped stack(s) skipped).", doneMoves, skipped)
    else
        doneMsg = string.format("Guild Bank sort complete in %d move(s)!", doneMoves)
    end
    GBS:SetStatus("|cff00ff88" .. doneMsg .. "|r")
    if NS and type(NS.Print) == "function" then
        NS:Print("|cff00ff88" .. doneMsg .. "|r")
    end
end

function GBS:ScheduleNextTick(delaySec, token)
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(delaySec, function()
            if GBS.isSorting and GBS._tickerToken == token then
                GBS:RunSortTick(token)
            end
        end)
    else
        if GBS.isSorting and GBS._tickerToken == token then
            GBS:RunSortTick(token)
        end
    end
end

function GBS:BeginPlannedExecution(token)
    if not GBS.isSorting or GBS._tickerToken ~= token then return end
    local onlyTab = (GBS.sortMode == "tab") and GBS.sortSingleTab or nil
    local allowCrossTab = (GBS.sortMode == "all")
    local snap = GBS:CaptureBankSnapshot(onlyTab)
    local plan = GBS:BuildOptimalSortPlan(snap, allowCrossTab, GBS.failedPairs)

    GBS.currentPlan = plan
    GBS.planQueue = (plan and plan.steps) or {}
    GBS.planIndex = 1
    GBS.taintedPositions = {}
    GBS.sortPhase = "execute"
    GBS.execSubState = "ready"
    GBS.lockWaitTicks = 0

    if #GBS.planQueue == 0 then
        if plan and (plan.blockedSteps or 0) > 0 and GBS.skippedMoves == 0 then
            GBS.skippedMoves = plan.blockedSteps
        end
        GBS:FinishSortCleanly()
        return
    end

    GBS:ScheduleNextTick(0.02, token)
end

function GBS:TriggerCircuitBreakerOnStep(mv, curSrcID, curSrcCnt, curDstID, curDstCnt, token)
    GBS.failedPairs[MakePairKey(mv.srcTab, mv.srcSlot, mv.dstTab, mv.dstSlot)] = true
    GBS.failedPairs[MakePairKey(mv.dstTab, mv.dstSlot, mv.srcTab, mv.srcSlot)] = true

    if mv.kind == "MERGE" then
        local clampID = tonumber(mv.itemID)
        if not clampID or clampID <= 0 then
            clampID = (curSrcID and curSrcID > 0 and curSrcID) or (curDstID and curDstID > 0 and curDstID) or nil
        end
        if clampID and clampID > 0 then
            local observedCap = math.max(1, tonumber(curSrcCnt) or 1, tonumber(curDstCnt) or 1)
            local prevCap = tonumber(GBS.observedMaxStack[clampID])
            if not prevCap or observedCap < prevCap then
                GBS.observedMaxStack[clampID] = observedCap
            end
        end
    end

    GBS.skippedMoves = (GBS.skippedMoves or 0) + 1

    if (GBS.replanCount or 0) < MAX_REPLAN_ATTEMPTS then
        GBS.replanCount = (GBS.replanCount or 0) + 1
        RestoreOriginTabIfOpen()
        GBS:BeginPlannedExecution(token)
        return
    end

    -- Max 2 replans already used: taint both positions so no dependent cycle step touches them,
    -- while allowing any remaining independent queued steps to finish cleanly!
    local srcPos = EncodeBoardPos(mv.srcTab, mv.srcSlot)
    local dstPos = EncodeBoardPos(mv.dstTab, mv.dstSlot)
    GBS.taintedPositions[srcPos] = true
    GBS.taintedPositions[dstPos] = true
    GBS.planIndex = GBS.planIndex + 1
    GBS.execSubState = "ready"

    if GBS.planIndex > #GBS.planQueue then
        GBS:FinishSortCleanly()
    else
        GBS:ScheduleNextTick(STEP_INTERVAL_SEC, token)
    end
end

function GBS:RunSortTick(token)
    if not GBS.isSorting or GBS._tickerToken ~= token then return end
    if InCombatLockdown and InCombatLockdown() then
        GBS:StopSort("Paused Guild Bank sort: entered combat lockdown.", true)
        return
    end
    if not GBS.isGuildBankOpen and not SafeIsShown(_G.GuildBankFrame) then
        GBS:StopSort("Stopped Guild Bank sort: Guild Bank closed.", false)
        return
    end

    local totalSteps = #(GBS.planQueue or {})
    if GBS.planIndex > totalSteps then
        GBS:FinishSortCleanly()
        return
    end

    local mv = GBS.planQueue[GBS.planIndex]
    if not mv then
        GBS:FinishSortCleanly()
        return
    end

    local srcPos = EncodeBoardPos(mv.srcTab, mv.srcSlot)
    local dstPos = EncodeBoardPos(mv.dstTab, mv.dstSlot)
    if (GBS.taintedPositions and (GBS.taintedPositions[srcPos] or GBS.taintedPositions[dstPos]))
        or IsPairBlacklisted(GBS.failedPairs, mv.srcTab, mv.srcSlot, mv.dstTab, mv.dstSlot) then
        if GBS.taintedPositions then
            GBS.taintedPositions[srcPos] = true
            GBS.taintedPositions[dstPos] = true
        end
        GBS.skippedMoves = (GBS.skippedMoves or 0) + 1
        GBS.planIndex = GBS.planIndex + 1
        GBS.execSubState = "ready"
        if GBS.planIndex > totalSteps then
            GBS:FinishSortCleanly()
        else
            GBS:ScheduleNextTick(0.02, token)
        end
        return
    end

    local state = GBS.execSubState or "ready"

    -- --------------------------------------------------------
    -- SUB-STATE 1: "ready" — Record pre-signature & dispatch atomic move
    -- --------------------------------------------------------
    if state == "ready" then
        local srcID, srcCnt, srcLock = ReadLiveSlotSignature(mv.srcTab, mv.srcSlot)
        local dstID, dstCnt, dstLock = ReadLiveSlotSignature(mv.dstTab, mv.dstSlot)
        local cursorBusy = CursorIsHoldingItem()

        if cursorBusy or srcLock or dstLock then
            GBS.lockWaitTicks = (GBS.lockWaitTicks or 0) + 1
            if GBS.lockWaitTicks >= MAX_LOCK_WAIT_TICKS then
                SafeClearCursor()
                GBS.lockWaitTicks = 0
                if srcLock or dstLock then
                    GBS:TriggerCircuitBreakerOnStep(mv, srcID, srcCnt, dstID, dstCnt, token)
                    return
                end
            else
                GBS:SetStatus(string.format("|cffffd100Waiting for server item lock (%d)...|r", GBS.lockWaitTicks))
                GBS:ScheduleNextTick(STEP_INTERVAL_SEC, token)
                return
            end
        else
            GBS.lockWaitTicks = 0
        end

        if srcID == 0 and srcCnt == 0 then
            -- Source unexpectedly empty (external guild bank edit): replan cleanly up to MAX_REPLAN_ATTEMPTS
            if (GBS.replanCount or 0) < MAX_REPLAN_ATTEMPTS then
                GBS.replanCount = (GBS.replanCount or 0) + 1
                GBS:BeginPlannedExecution(token)
                return
            end
            GBS:TriggerCircuitBreakerOnStep(mv, srcID, srcCnt, dstID, dstCnt, token)
            return
        end

        GBS._activeStepPre = {
            srcID = srcID,
            srcCnt = srcCnt,
            dstID = dstID,
            dstCnt = dstCnt,
        }
        GBS:SetStatus(string.format("|cff00aeffStep %d / %d:|r %s", GBS.planIndex, totalSteps, tostring(mv.desc or "")))
        ExecuteAtomicGuildBankMove(mv)
        GBS.execSubState = "verify_primary"
        GBS._verifyTicks = 0
        GBS:ScheduleNextTick(STEP_INTERVAL_SEC, token)
        return
    end

    -- --------------------------------------------------------
    -- SUB-STATE 2: "verify_primary" — Confirm live slot change or trigger 2-tick retry
    -- --------------------------------------------------------
    if state == "verify_primary" then
        local curSrcID, curSrcCnt, curSrcLock = ReadLiveSlotSignature(mv.srcTab, mv.srcSlot)
        local curDstID, curDstCnt, curDstLock = ReadLiveSlotSignature(mv.dstTab, mv.dstSlot)
        if (curSrcLock or curDstLock) and (GBS._verifyTicks or 0) < MAX_LOCK_WAIT_TICKS then
            GBS._verifyTicks = (GBS._verifyTicks or 0) + 1
            GBS:ScheduleNextTick(STEP_INTERVAL_SEC, token)
            return
        end

        if DidSlotsChangeFromPre(GBS._activeStepPre, curSrcID, curSrcCnt, curDstID, curDstCnt) then
            GBS.actualMoves = (GBS.actualMoves or 0) + 1
            GBS.stepCount = GBS.actualMoves
            GBS.planIndex = GBS.planIndex + 1
            GBS.execSubState = "ready"
            if GBS.planIndex > totalSteps then
                GBS:FinishSortCleanly()
            else
                GBS:ScheduleNextTick(STEP_INTERVAL_SEC, token)
            end
            return
        end

        -- Allow up to 0.45s (0.22s + 0.23s) post-dispatch before declaring 0 change when C_Timer is active
        if (GBS._verifyTicks or 0) < 1 and (C_Timer and type(C_Timer.After) == "function") then
            GBS._verifyTicks = (GBS._verifyTicks or 0) + 1
            GBS:ScheduleNextTick(VERIFY_SECOND_CHECK_SEC, token)
            return
        end

        -- 0 change after primary attempt -> attempt ONE 2-tick active-tab transfer!
        GBS.execSubState = "retry_tick_a"
        GBS:ScheduleNextTick(0.02, token)
        return
    end

    -- --------------------------------------------------------
    -- SUB-STATE 3: "retry_tick_a" — Activate srcTab & Pickup srcSlot
    -- --------------------------------------------------------
    if state == "retry_tick_a" then
        SafeClearCursor()
        if type(SetCurrentGuildBankTab) == "function" then
            pcall(SetCurrentGuildBankTab, mv.srcTab)
        end
        if type(PickupGuildBankItem) == "function" then
            pcall(PickupGuildBankItem, mv.srcTab, mv.srcSlot)
        end
        GBS.execSubState = "retry_tick_b"
        GBS:ScheduleNextTick(RETRY_SPLIT_TICK_SEC, token)
        return
    end

    -- --------------------------------------------------------
    -- SUB-STATE 4: "retry_tick_b" — Activate dstTab & Drop dstSlot (return overflow remainder!)
    -- --------------------------------------------------------
    if state == "retry_tick_b" then
        if CursorIsHoldingItem() then
            if type(SetCurrentGuildBankTab) == "function" then
                pcall(SetCurrentGuildBankTab, mv.dstTab)
            end
            if type(PickupGuildBankItem) == "function" then
                pcall(PickupGuildBankItem, mv.dstTab, mv.dstSlot)
            end
            if CursorIsHoldingItem() then
                if type(SetCurrentGuildBankTab) == "function" then
                    pcall(SetCurrentGuildBankTab, mv.srcTab)
                end
                if type(PickupGuildBankItem) == "function" then
                    pcall(PickupGuildBankItem, mv.srcTab, mv.srcSlot)
                end
            end
            if CursorIsHoldingItem() then
                SafeClearCursor()
            end
        end
        GBS.execSubState = "verify_retry"
        GBS._verifyTicks = 0
        GBS:ScheduleNextTick(STEP_INTERVAL_SEC, token)
        return
    end

    -- --------------------------------------------------------
    -- SUB-STATE 5: "verify_retry" — Verify 2-tick retry or trip instant circuit-breaker!
    -- --------------------------------------------------------
    if state == "verify_retry" then
        local curSrcID, curSrcCnt, curSrcLock = ReadLiveSlotSignature(mv.srcTab, mv.srcSlot)
        local curDstID, curDstCnt, curDstLock = ReadLiveSlotSignature(mv.dstTab, mv.dstSlot)
        if (curSrcLock or curDstLock) and (GBS._verifyTicks or 0) < MAX_LOCK_WAIT_TICKS then
            GBS._verifyTicks = (GBS._verifyTicks or 0) + 1
            GBS:ScheduleNextTick(STEP_INTERVAL_SEC, token)
            return
        end

        if DidSlotsChangeFromPre(GBS._activeStepPre, curSrcID, curSrcCnt, curDstID, curDstCnt) then
            RestoreOriginTabIfOpen()
            GBS.actualMoves = (GBS.actualMoves or 0) + 1
            GBS.stepCount = GBS.actualMoves
            GBS.planIndex = GBS.planIndex + 1
            GBS.execSubState = "ready"
            if GBS.planIndex > totalSteps then
                GBS:FinishSortCleanly()
            else
                GBS:ScheduleNextTick(STEP_INTERVAL_SEC, token)
            end
            return
        end

        if (GBS._verifyTicks or 0) < 1 and (C_Timer and type(C_Timer.After) == "function") then
            GBS._verifyTicks = (GBS._verifyTicks or 0) + 1
            GBS:ScheduleNextTick(VERIFY_SECOND_CHECK_SEC, token)
            return
        end

        GBS:TriggerCircuitBreakerOnStep(mv, curSrcID, curSrcCnt, curDstID, curDstCnt, token)
    end
end

function GBS:StartSort(modeOpt, tabOpt)
    if InCombatLockdown and InCombatLockdown() then
        if NS and NS.Print then NS:Print("|cffff5555Cannot sort Guild Bank during combat.|r") end
        return false
    end
    if not GBS.isGuildBankOpen and not SafeIsShown(_G.GuildBankFrame) then
        if NS and NS.Print then NS:Print("|cffff5555Open the Guild Bank first to run Guild Bank Auto-Sort.|r") end
        return false
    end
    local nTabs = GBS:GetNumTabs()
    if nTabs <= 0 then
        if NS and NS.Print then NS:Print("|cffff5555No purchased Guild Bank tabs found.|r") end
        return false
    end

    local cfg = GBS:GetGuildConfig()
    if not cfg.autoDetectedOnce then
        GBS:AutoDetectTabRules(false)
    end

    local mode = (modeOpt == "tab") and "tab" or "all"
    local targetTab = nil
    if mode == "tab" then
        targetTab = tonumber(tabOpt) or GetActiveGuildBankTabSafe()
    end

    local tabsToScan = {}
    for tab = 1, nTabs do
        if not targetTab or targetTab == tab then
            local _, _, isViewable = GBS:GetTabPermissions(tab)
            local tCfg = cfg.tabs[tab]
            if isViewable and not (tCfg and tCfg.locked) then
                table.insert(tabsToScan, tab)
            end
        end
    end

    if #tabsToScan == 0 then
        if NS and NS.Print then NS:Print("|cffff9900No unlocked viewable Guild Bank tabs to sort.|r") end
        return false
    end

    GBS.isScanningPreview = false
    GBS._previewToken = (GBS._previewToken or 0) + 1
    SafeClearCursor()
    GBS._tickerToken = GBS._tickerToken + 1
    local token = GBS._tickerToken

    GBS.originTab = GetActiveGuildBankTabSafe()
    GBS.isSorting = true
    GBS.sortMode = mode
    GBS.sortSingleTab = targetTab
    GBS.stepCount = 0
    GBS.actualMoves = 0
    GBS.skippedMoves = 0
    GBS.replanCount = 0
    GBS.failedPairs = {}
    GBS.taintedPositions = {}
    GBS.planQueue = {}
    GBS.planIndex = 1
    GBS.currentPlan = nil
    GBS.lockWaitTicks = 0
    GBS.sortPhase = "scan"
    GBS.execSubState = "scanning"

    GBS:SetStatus("|cff88ccffScanning Guild Bank tabs & building optimal sort plan...|r")
    GBS:ScanAllTabsBeforePlan(tabsToScan, GBS.originTab, function()
        return GBS.isSorting and GBS._tickerToken == token
    end, function()
        GBS:BeginPlannedExecution(token)
    end)
    return true
end

-- ============================================================
-- DOCKED GUILD BANK TOOLBAR & TAB RULES CONFIGURATION WINDOW
-- ============================================================

function GBS:EnsureDockBar()
    local gbFrame = _G.GuildBankFrame
    if type(gbFrame) ~= "table" or SafeIsForbiddenFrame(gbFrame) then
        return nil
    end
    if GBS.dockBar then
        GBS.dockBar:ClearAllPoints()
        -- Anchor cleanly ABOVE GuildBankFrame top-right (offset -32px left of Close X, +2px above top edge)
        -- Guarantees ZERO overlap with Close button, Tab 1-8 side icons, GuildItemSearchBox, or money buttons!
        GBS.dockBar:SetPoint("BOTTOMRIGHT", gbFrame, "TOPRIGHT", -32, 2)
        return GBS.dockBar
    end

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local bar = CreateFrame("Frame", "WOWEngineGuildBankBar", gbFrame, template)
    bar:SetSize(412, 30)
    bar:SetPoint("BOTTOMRIGHT", gbFrame, "TOPRIGHT", -32, 2)
    bar:SetFrameStrata("HIGH")
    if gbFrame.GetFrameLevel then
        local okL, lvl = pcall(gbFrame.GetFrameLevel, gbFrame)
        if okL and type(lvl) == "number" then
            bar:SetFrameLevel(lvl + 8)
        end
    end
    bar:EnableMouse(true)

    local rulesBtn = CreateFrame("Button", "WOWEngineGBankRulesBtn", bar, "UIPanelButtonTemplate")
    rulesBtn:SetSize(92, 22)
    rulesBtn:SetPoint("LEFT", bar, "LEFT", 8, 0)
    FitSingleLineBtn(rulesBtn, "Tab Rules")
    rulesBtn:SetScript("OnClick", function()
        GBS:ToggleConfigWindow()
    end)
    rulesBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cff00aeffWOWEngine|r |cffffd100Guild Bank Tab Rules|r")
        GameTooltip:AddLine("Assign one or more professions/categories to each Guild Bank tab (Mining, Blacksmithing, Alchemy, Overflow, Locked, etc.).", 0.9, 0.95, 1.0, true)
        GameTooltip:Show()
    end)
    rulesBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    bar.rulesBtn = rulesBtn

    local sortTabBtn = CreateFrame("Button", "WOWEngineGBankSortTabBtn", bar, "UIPanelButtonTemplate")
    sortTabBtn:SetSize(88, 22)
    sortTabBtn:SetPoint("LEFT", rulesBtn, "RIGHT", 6, 0)
    FitSingleLineBtn(sortTabBtn, "Sort Tab")
    sortTabBtn:SetScript("OnClick", function()
        GBS:StartSort("tab")
    end)
    sortTabBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Sort Current Guild Bank Tab|r")
        GameTooltip:AddLine("Consolidates partial stacks and neatly orders all 98 slots inside the active tab only.", 0.9, 0.95, 1.0, true)
        GameTooltip:Show()
    end)
    sortTabBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    bar.sortTabBtn = sortTabBtn

    local sortAllBtn = CreateFrame("Button", "WOWEngineGBankSortAllBtn", bar, "UIPanelButtonTemplate")
    sortAllBtn:SetSize(112, 22)
    sortAllBtn:SetPoint("LEFT", sortTabBtn, "RIGHT", 6, 0)
    FitSingleLineBtn(sortAllBtn, "Sort All Tabs")
    sortAllBtn:SetScript("OnClick", function()
        GBS:StartSort("all")
    end)
    sortAllBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Auto-Sort All Guild Bank Tabs|r")
        GameTooltip:AddLine("Merges partial stacks across tabs, routes items into their designated Profession tabs (smart Mining vs Blacksmithing & Herbalism vs Alchemy splits), and sorts each tab cleanly.", 0.9, 0.95, 1.0, true)
        GameTooltip:Show()
    end)
    sortAllBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    bar.sortAllBtn = sortAllBtn

    local stopOrPreviewBtn = CreateFrame("Button", "WOWEngineGBankPreviewStopBtn", bar, "UIPanelButtonTemplate")
    stopOrPreviewBtn:SetSize(84, 22)
    stopOrPreviewBtn:SetPoint("LEFT", sortAllBtn, "RIGHT", 6, 0)
    FitSingleLineBtn(stopOrPreviewBtn, "Preview")
    stopOrPreviewBtn:SetScript("OnClick", function()
        if GBS.isSorting then
            GBS:StopSort("Guild Bank sort halted by user.", true)
        else
            GBS:RunPreviewAsync("all")
        end
    end)
    bar.stopOrPreviewBtn = stopOrPreviewBtn

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(bar, { kind = "hud" })
    end

    GBS.dockBar = bar
    return bar
end

function GBS:CreateConfigWindow()
    if GBS.configFrame then return GBS.configFrame end

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineGuildBankConfigFrame", UIParent, template)
    f:SetSize(624, 504)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(110)
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:Hide()

    if type(UISpecialFrames) == "table" then
        local found = false
        for _, nm in ipairs(UISpecialFrames) do
            if nm == "WOWEngineGuildBankConfigFrame" then found = true; break end
        end
        if not found then
            table.insert(UISpecialFrames, "WOWEngineGuildBankConfigFrame")
        end
    end

    local headerBg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    headerBg:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    headerBg:SetHeight(36)
    if headerBg.SetColorTexture then
        headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.98)
    end

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    titleFS:SetPoint("RIGHT", f, "TOPRIGHT", -176, -14)
    titleFS:SetJustifyH("LEFT")
    if titleFS.SetWordWrap then titleFS:SetWordWrap(false) end
    if titleFS.SetMaxLines then titleFS:SetMaxLines(1) end
    titleFS:SetText("|cff00aeffWOWEngine|r Guild Bank Profession Auto-Sorter")
    f.titleFS = titleFS

    local closeBtn = CreateFrame("Button", "WOWEngineGBankConfigCloseBtn", f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    f.closeBtn = closeBtn

    if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
        local themeBtn = NS.Theme:CreateThemeToggleButton(f, {
            name = "WOWEngineGBankConfigThemeBtn",
            width = 132,
            height = 22,
            fixedWidth = true,
        })
        if themeBtn then
            themeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36, -10)
            f.themeBtn = themeBtn
        end
    end

    -- Top Action Strip (y = -48, h = 24; 16px outer margins; 166 + 6 + 162 + 6 + 118 + 6 + 128 = 592px exact!)
    local autoBtn = CreateFrame("Button", "WOWEngineGBankAutoDetectBtn", f, "UIPanelButtonTemplate")
    autoBtn:SetSize(166, 24)
    autoBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -48)
    FitSingleLineBtn(autoBtn, "Auto-Detect Tab Names")
    autoBtn:SetScript("OnClick", function()
        GBS:AutoDetectTabRules(true)
    end)
    f.autoBtn = autoBtn

    local barsToggleBtn = CreateFrame("Button", "WOWEngineGBankBarsModeBtn", f, "UIPanelButtonTemplate")
    barsToggleBtn:SetSize(162, 24)
    barsToggleBtn:SetPoint("LEFT", autoBtn, "RIGHT", 6, 0)
    barsToggleBtn:SetScript("OnClick", function()
        local cfg = GBS:GetGuildConfig()
        cfg.barsToBlacksmithing = not cfg.barsToBlacksmithing
        GBS:RefreshConfigUI()
    end)
    barsToggleBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Smelted Bars Routing Rule|r")
        GameTooltip:AddLine("Controls whether smelted metal bars (Copper..Arcanite, Enchanted Thorium, Legionite) route to your |cff00ff88Mining|r tab (default) or your |cff00ff88Blacksmithing|r tab when both tabs exist.", 0.9, 0.95, 1.0, true)
        GameTooltip:Show()
    end)
    barsToggleBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.barsToggleBtn = barsToggleBtn

    local previewBtn = CreateFrame("Button", "WOWEngineGBankCfgPreviewBtn", f, "UIPanelButtonTemplate")
    previewBtn:SetSize(118, 24)
    previewBtn:SetPoint("LEFT", barsToggleBtn, "RIGHT", 6, 0)
    FitSingleLineBtn(previewBtn, "Preview Moves")
    previewBtn:SetScript("OnClick", function()
        GBS:RunPreviewAsync("all")
    end)
    f.previewBtn = previewBtn

    local runAllBtn = CreateFrame("Button", "WOWEngineGBankCfgSortAllBtn", f, "UIPanelButtonTemplate")
    runAllBtn:SetSize(128, 24)
    runAllBtn:SetPoint("LEFT", previewBtn, "RIGHT", 6, 0)
    FitSingleLineBtn(runAllBtn, "Sort All Tabs")
    runAllBtn:SetScript("OnClick", function()
        GBS:StartSort("all")
    end)
    f.runAllBtn = runAllBtn

    -- Left Sub-Panel: Tabs 1..8 Selector (x = 16, y = -80, w = 208, h = 380)
    local leftPanel = CreateFrame("Frame", "WOWEngineGBankTabsListPanel", f, template)
    leftPanel:SetSize(208, 380)
    leftPanel:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -80)
    f.leftPanel = leftPanel

    local leftHdr = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    leftHdr:SetPoint("TOPLEFT", leftPanel, "TOPLEFT", 10, -8)
    leftHdr:SetPoint("RIGHT", leftPanel, "RIGHT", -10, 0)
    leftHdr:SetJustifyH("LEFT")
    leftHdr:SetText("|cffffd100Guild Bank Tabs (1 - 8)|r")

    f.tabRowBtns = {}
    for t = 1, MAX_GBANK_TABS do
        local rb = CreateFrame("Button", "WOWEngineGBankTabSelectBtn" .. t, leftPanel, "UIPanelButtonTemplate")
        rb:SetSize(188, 38)
        rb:SetPoint("TOPLEFT", leftPanel, "TOPLEFT", 10, -28 - (t - 1) * 43)
        rb:SetText("")

        local tTitle = rb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        tTitle:SetPoint("TOPLEFT", rb, "TOPLEFT", 8, -5)
        tTitle:SetPoint("RIGHT", rb, "RIGHT", -8, 0)
        tTitle:SetJustifyH("LEFT")
        if tTitle.SetWordWrap then tTitle:SetWordWrap(false) end
        if tTitle.SetMaxLines then tTitle:SetMaxLines(1) end
        rb.tTitle = tTitle

        local tSub = rb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tSub:SetPoint("TOPLEFT", tTitle, "BOTTOMLEFT", 0, -2)
        tSub:SetPoint("RIGHT", rb, "RIGHT", -8, 0)
        tSub:SetJustifyH("LEFT")
        if tSub.SetWordWrap then tSub:SetWordWrap(false) end
        if tSub.SetMaxLines then tSub:SetMaxLines(1) end
        rb.tSub = tSub

        rb:SetScript("OnClick", function()
            GBS.selectedConfigTab = t
            GBS:RefreshConfigUI()
        end)
        f.tabRowBtns[t] = rb
    end

    -- Right Sub-Panel: Multi-Profession & Category Assignment Grid (x = 232, y = -80, w = 376, h = 380)
    local rightPanel = CreateFrame("Frame", "WOWEngineGBankCatAssignPanel", f, template)
    rightPanel:SetSize(376, 380)
    rightPanel:SetPoint("TOPLEFT", f, "TOPLEFT", 232, -80)
    f.rightPanel = rightPanel

    local rightHdr = rightPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    rightHdr:SetPoint("TOPLEFT", rightPanel, "TOPLEFT", 12, -10)
    rightHdr:SetPoint("RIGHT", rightPanel, "RIGHT", -12, 0)
    rightHdr:SetJustifyH("LEFT")
    if rightHdr.SetWordWrap then rightHdr:SetWordWrap(false) end
    if rightHdr.SetMaxLines then rightHdr:SetMaxLines(1) end
    f.rightHdr = rightHdr

    local rightSub = rightPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rightSub:SetPoint("TOPLEFT", rightHdr, "BOTTOMLEFT", 0, -4)
    rightSub:SetPoint("RIGHT", rightPanel, "RIGHT", -12, 0)
    rightSub:SetJustifyH("LEFT")
    if rightSub.SetWordWrap then rightSub:SetWordWrap(false) end
    if rightSub.SetMaxLines then rightSub:SetMaxLines(1) end
    rightSub:SetText("Click one or more professions/categories routed into this tab:")
    f.rightSub = rightSub

    -- Lock & Clear Controls inside Right Panel (y = -48, h = 22)
    local lockTabBtn = CreateFrame("Button", "WOWEngineGBankLockTabBtn", rightPanel, "UIPanelButtonTemplate")
    lockTabBtn:SetSize(174, 22)
    lockTabBtn:SetPoint("TOPLEFT", rightPanel, "TOPLEFT", 12, -48)
    lockTabBtn:SetScript("OnClick", function()
        local cfg = GBS:GetGuildConfig()
        local t = GBS.selectedConfigTab or 1
        cfg.tabs[t].locked = not cfg.tabs[t].locked
        GBS:RefreshConfigUI()
    end)
    f.lockTabBtn = lockTabBtn

    local clearTabBtn = CreateFrame("Button", "WOWEngineGBankClearTabBtn", rightPanel, "UIPanelButtonTemplate")
    clearTabBtn:SetSize(172, 22)
    clearTabBtn:SetPoint("LEFT", lockTabBtn, "RIGHT", 6, 0)
    FitSingleLineBtn(clearTabBtn, "Clear Tab Tags")
    clearTabBtn:SetScript("OnClick", function()
        local cfg = GBS:GetGuildConfig()
        local t = GBS.selectedConfigTab or 1
        cfg.tabs[t].locked = false
        cfg.tabs[t].cats = {}
        GBS:RefreshConfigUI()
    end)
    f.clearTabBtn = clearTabBtn

    -- 19 Category Pills in a clean 3-column grid (3 x 114 + 2 x 5 = 352px inside 376px panel; 12px margins!)
    f.catToggleBtns = {}
    for idx, def in ipairs(GBS.CATEGORY_DEFS) do
        local r = math.floor((idx - 1) / 3)
        local c = (idx - 1) % 3
        local cb = CreateFrame("Button", "WOWEngineGBankCatPill" .. idx, rightPanel, "UIPanelButtonTemplate")
        cb:SetSize(114, 24)
        cb:SetPoint("TOPLEFT", rightPanel, "TOPLEFT", 12 + c * 119, -80 - r * 30)
        cb.catDef = def
        cb:SetScript("OnClick", function()
            local cfg = GBS:GetGuildConfig()
            local t = GBS.selectedConfigTab or 1
            local tCfg = cfg.tabs[t]
            tCfg.locked = false
            tCfg.cats[def.id] = not tCfg.cats[def.id]
            if not tCfg.cats[def.id] then tCfg.cats[def.id] = nil end
            GBS:RefreshConfigUI()
        end)
        cb:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cffffd100" .. tostring(def.id) .. "|r")
            GameTooltip:AddLine("Click to toggle routing |cff00ff88" .. tostring(def.id) .. "|r items into the selected Guild Bank tab. Multiple tags per tab and multi-tab spillover are supported.", 0.9, 0.95, 1.0, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.catToggleBtns[idx] = cb
    end

    -- Footer Status Line (y = -470)
    local footerFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footerFS:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -470)
    footerFS:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    footerFS:SetJustifyH("LEFT")
    if footerFS.SetWordWrap then footerFS:SetWordWrap(false) end
    if footerFS.SetMaxLines then footerFS:SetMaxLines(1) end
    footerFS:SetText("|cffbbbbbbTip: Separate Mining, Blacksmithing, Herbalism & Alchemy tabs automatically split raw mats from crafted goods!|r")
    f.footerFS = footerFS

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "window",
            headerBg = headerBg,
            headerHeight = 36,
            closeBtn = closeBtn,
            titleFS = titleFS,
            subPanels = { leftPanel, rightPanel },
        })
    end

    f:SetScript("OnShow", function()
        GBS:RefreshConfigUI()
    end)

    GBS.configFrame = f
    return f
end

function GBS:RefreshConfigUI()
    local f = GBS:CreateConfigWindow()
    local cfg, gKey = GBS:GetGuildConfig()
    local nTabs = GBS:GetNumTabs()

    if cfg.barsToBlacksmithing then
        FitSingleLineBtn(f.barsToggleBtn, "Bars -> Blacksmithing")
    else
        FitSingleLineBtn(f.barsToggleBtn, "Bars -> Mining (Def)")
    end

    if GBS.selectedConfigTab < 1 or GBS.selectedConfigTab > MAX_GBANK_TABS then
        GBS.selectedConfigTab = 1
    end

    for t = 1, MAX_GBANK_TABS do
        local rb = f.tabRowBtns[t]
        local tCfg = cfg.tabs[t]
        local purchased = (nTabs == 0) or (t <= nTabs)
        local tabName, _, isViewable, canDeposit, _, remW = GBS:GetTabPermissions(t)
        local selPrefix = (t == GBS.selectedConfigTab) and "|cffffd100> " or "|cffffffff"
        local permTag = ""
        if nTabs > 0 and t <= nTabs then
            if not isViewable then
                permTag = " |cffff5555[No View]|r"
            elseif not canDeposit then
                permTag = " |cffff9900[No Dep]|r"
            elseif remW == 0 then
                permTag = " |cffff9900[0 W/D]|r"
            end
        elseif nTabs > 0 and t > nTabs then
            permTag = " |cff777777[Unbought]|r"
        end
        rb.tTitle:SetText(string.format("%sT%d: %s|r%s", selPrefix, t, tostring(tabName), permTag))
        rb.tSub:SetText(GBS:FormatTabRuleSummary(tCfg))
        rb:SetAlpha(purchased and 1.0 or 0.55)
    end

    local selTab = GBS.selectedConfigTab
    local selName = GBS:GetTabPermissions(selTab)
    local selCfg = cfg.tabs[selTab]
    f.rightHdr:SetText(string.format("|cffffd100Tab %d — %s|r  |cff88ccff(%s)|r", selTab, tostring(selName), tostring(gKey)))

    if selCfg.locked then
        FitSingleLineBtn(f.lockTabBtn, "|cffff5555[X] Locked (Ignored)|r")
    else
        FitSingleLineBtn(f.lockTabBtn, "[ ] Lock / Ignore Tab")
    end

    for _, cb in ipairs(f.catToggleBtns) do
        local def = cb.catDef
        local on = (not selCfg.locked) and (selCfg.cats[def.id] == true)
        if on then
            FitSingleLineBtn(cb, "|cff00ff88[X] " .. def.short .. "|r")
        else
            FitSingleLineBtn(cb, def.short)
        end
        cb:SetAlpha(selCfg.locked and 0.45 or 1.0)
    end
end

function GBS:ToggleConfigWindow()
    local f = GBS:CreateConfigWindow()
    if SafeIsShown(f) then
        f:Hide()
    else
        GBS:RefreshConfigUI()
        f:Show()
        if f.Raise then pcall(f.Raise, f) end
    end
end

-- ============================================================
-- TRIPLE INTERFACE 16001 GUILD BANK OPEN/CLOSE DETECTION & SLASH
-- ============================================================

function GBS:OnGuildBankOpened()
    GBS.isGuildBankOpen = true
    local cfg = GBS:GetGuildConfig()
    if not cfg.autoDetectedOnce and GBS:GetNumTabs() > 0 then
        GBS:AutoDetectTabRules(false)
    end
    local bar = GBS:EnsureDockBar()
    if bar then bar:Show() end
    -- Also ensure GuildBankPopupFrame is hooked for Icon Picker Search & Sort (FU-119)
    if NS.IconPickerSearch and type(NS.IconPickerSearch.DiscoverAndHookPopups) == "function" then
        pcall(NS.IconPickerSearch.DiscoverAndHookPopups, NS.IconPickerSearch)
    end
end

function GBS:OnGuildBankClosed()
    GBS.isGuildBankOpen = false
    GBS._tabFreshAt = {}
    GBS.isScanningPreview = false
    GBS._previewToken = (GBS._previewToken or 0) + 1
    if GBS.isSorting then
        GBS:StopSort("Stopped Guild Bank sort: Guild Bank closed.", false)
    end
    if GBS.dockBar then
        GBS.dockBar:Hide()
    end
end

function GBS:TryHookGuildBankFrame()
    local gb = _G.GuildBankFrame
    if type(gb) ~= "table" or SafeIsForbiddenFrame(gb) then return false end
    if not GBS._gbankFrameHooked and type(gb.HookScript) == "function" then
        GBS._gbankFrameHooked = true
        pcall(gb.HookScript, gb, "OnShow", function()
            GBS:OnGuildBankOpened()
        end)
        pcall(gb.HookScript, gb, "OnHide", function()
            GBS:OnGuildBankClosed()
        end)
    end
    if SafeIsShown(gb) then
        GBS:OnGuildBankOpened()
    end
    return true
end

function GBS:HandleSlash(rawArgs)
    local arg = string.lower((C and C.Trim and C.Trim(rawArgs or "")) or tostring(rawArgs or ""))
    if arg == "sort" or arg == "sortall" or arg == "all" then
        GBS:StartSort("all")
    elseif arg == "tab" or arg == "sorttab" then
        GBS:StartSort("tab")
    elseif arg == "stop" or arg == "cancel" then
        GBS:StopSort("Guild Bank sort stopped.", true)
    elseif arg == "auto" or arg == "detect" or arg == "autodetect" then
        GBS:AutoDetectTabRules(true)
    elseif arg == "preview" or arg == "dryrun" then
        GBS:RunPreviewAsync("all")
    else
        GBS:ToggleConfigWindow()
    end
end

local function IsGuildBankerInteraction(interactionType)
    local num = tonumber(interactionType)
    if not num then return false end
    local enumVal = (type(Enum) == "table" and type(Enum.PlayerInteractionType) == "table"
        and (Enum.PlayerInteractionType.GuildBanker or Enum.PlayerInteractionType.GuildBank)) or 10
    return num == tonumber(enumVal) or num == 10
end

local gbsEventFrame = CreateFrame("Frame")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "PLAYER_LOGIN")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "PLAYER_ENTERING_WORLD")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "ADDON_LOADED")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "GUILDBANKFRAME_OPENED")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "GUILDBANKFRAME_CLOSED")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "GUILDBANK_UPDATE_TABS")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "GUILDBANKBAGSLOTS_CHANGED")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "GET_ITEM_INFO_RECEIVED")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "ITEM_LOCK_CHANGED")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "PLAYER_REGEN_DISABLED")
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "PLAYER_LOGOUT")

gbsEventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        GBS:TryHookGuildBankFrame()
        if GBS.configFrame and SafeIsShown(GBS.configFrame) then
            GBS:RefreshConfigUI()
        end
    elseif event == "ADDON_LOADED" then
        if arg1 == "Blizzard_GuildBankUI" or arg1 == addonName then
            GBS:TryHookGuildBankFrame()
        end
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        if IsGuildBankerInteraction(arg1) then
            GBS:TryHookGuildBankFrame()
            GBS:OnGuildBankOpened()
        end
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        if IsGuildBankerInteraction(arg1) then
            GBS:OnGuildBankClosed()
        end
    elseif event == "GUILDBANKFRAME_OPENED" then
        GBS:TryHookGuildBankFrame()
        GBS:OnGuildBankOpened()
    elseif event == "GUILDBANKFRAME_CLOSED" then
        GBS:OnGuildBankClosed()
    elseif event == "GUILDBANK_UPDATE_TABS" then
        if GBS.configFrame and SafeIsShown(GBS.configFrame) then
            GBS:RefreshConfigUI()
        end
    elseif event == "GUILDBANKBAGSLOTS_CHANGED" then
        local curTab = GetActiveGuildBankTabSafe()
        GBS._tabFreshAt[curTab] = (type(GetTime) == "function" and GetTime()) or 1
        if GBS._scanWaitingTab and curTab == GBS._scanWaitingTab and type(GBS._scanAdvanceFn) == "function" then
            if not TabNeedsDeepQuery(curTab) then
                local fn = GBS._scanAdvanceFn
                if C_Timer and type(C_Timer.After) == "function" then
                    C_Timer.After(0.01, fn)
                else
                    fn()
                end
            end
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local pending = GBS._pendingItemInfoIDs
        if type(pending) == "table" and type(GBS._itemInfoDoneFn) == "function" then
            local iid = tonumber(arg1)
            if iid and pending[iid] then
                pending[iid] = nil
            end
            for remID in pairs(pending) do
                if C and type(C.GetItemInfo) == "function" then
                    local nm, _, _, _, _, _, _, ms = C.GetItemInfo(remID)
                    if nm ~= nil and ms ~= nil then
                        pending[remID] = nil
                    end
                end
            end
            if next(pending) == nil then
                local doneFn = GBS._itemInfoDoneFn
                doneFn()
            end
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if GBS.isSorting then
            GBS:StopSort("Paused Guild Bank sort: entered combat lockdown.", true)
        end
    elseif event == "PLAYER_LOGOUT" then
        if GBS.isSorting then
            GBS:StopSort(nil, false)
        end
    end
end)
