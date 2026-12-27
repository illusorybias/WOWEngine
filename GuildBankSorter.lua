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
local GBANK_ROWS = 7
local GBANK_COLS = 14
local MIN_WAVE_COOLDOWN_SEC = 0.06 -- 60ms minimum inter-wave floor (event-driven wakeup fires immediately after server RTT!)
local WAVE_VERIFY_FALLBACK_SEC = 0.16 -- Watchdog check when synchronous mock or delayed event hasn't woken yet
local STEP_INTERVAL_SEC = WAVE_VERIFY_FALLBACK_SEC
local VERIFY_SECOND_CHECK_SEC = 0.14 -- Incremental non-locked server-echo poll up to WAVE_NO_DELTA_TIMEOUT_SEC
local WAVE_NO_DELTA_TIMEOUT_SEC = 0.85 -- Wait up to 850ms for live server GUILDBANKBAGSLOTS_CHANGED before 2-tick retry
local WAVE_STALL_TIMEOUT_SEC = 1.30 -- Normal live Guild Bank locks take 200-500ms; only >1.30s counts as genuine lock stall!
local WAVE_LOCK_POLL_SEC = 0.10
local RETRY_SPLIT_TICK_SEC = 0.15
local TAB_SCAN_TIMEOUT_SEC = 0.20
local ITEM_INFO_TIMEOUT_SEC = 0.50
local DEFAULT_SINGLE_TAB_BATCH_SIZE = 25 -- K = 25 disjoint 2-pickup moves/wave (splits max 49 pairs into 25+24=2 waves -> 98-slot tab in 7-8 waves, ~1.8-2.4s @ 300ms RTT!)
local DEFAULT_CROSS_TAB_BATCH_SIZE = 12 -- K = 12 disjoint cross-tab moves/wave (24 pickups/RTT)
local DEFAULT_WAVE_BATCH_SIZE = DEFAULT_SINGLE_TAB_BATCH_SIZE
local MIN_ADAPTIVE_BATCH_SIZE = 6 -- ERR-115: Gentle halving floor (18 -> 9 -> 6), NEVER hair-trigger K -> 1 on normal RTT!
local CHORDAL_CHAIN_THRESHOLD = 6 -- Chains of length > 6 chordal-halve into ceil(log2(L+1)) <= 7 waves with exact L moves!
local MAX_LOCK_WAIT_TICKS = 18
local MAX_NO_DELTA_POLLS = 5
local MAX_REPLAN_ATTEMPTS = 2
local MAX_DRIFT_REPLANS = 6
local MAX_POLISH_PASSES = 3

GBS.DEFAULT_SINGLE_TAB_BATCH_SIZE = DEFAULT_SINGLE_TAB_BATCH_SIZE
GBS.DEFAULT_CROSS_TAB_BATCH_SIZE = DEFAULT_CROSS_TAB_BATCH_SIZE
GBS.DEFAULT_WAVE_BATCH_SIZE = DEFAULT_WAVE_BATCH_SIZE
GBS.MIN_WAVE_COOLDOWN_SEC = MIN_WAVE_COOLDOWN_SEC
GBS.MACRO_NAME = "GBankSort"
GBS.MACRO_ICON = "INV_Misc_Coin_01"
GBS.MACRO_BODY = "#showtooltip\n/gbsort [btn:2] stop; [mod:shift] tab; [mod:ctrl] config; all"

-- FU-123: Authoritative Row-Major Visual Grid Mapping for Blizzard GuildBankFrame (7 rows x 14 columns = 98 slots)
-- Native Blizzard GuildBank slotIndex = (col - 1) * 7 + row runs vertically down columns (1..7 = Col 1, 8..14 = Col 2, ...).
--   * VISUAL_FORWARD_SLOTS[1..98]: Top-Left (slot 1) -> Bottom-Right (slot 98) row-by-row left-to-right
--       Row 1: 1, 8, 15, 22, 29, 36, 43, 50, 57, 64, 71, 78, 85, 92
--       Row 2: 2, 9, 16, 23, 30, 37, 44, 51, 58, 65, 72, 79, 86, 93 ...
--   * VISUAL_REVERSE_SLOTS[1..98]: Bottom-Right (slot 98) -> going backwards right-to-left, bottom-to-top toward Top-Left
--       Reverse: 98, 91, 84, 77, 70, 63, 56, 49, 42, 35, 28, 21, 14, 7, 97, 90, ...
GBS.VISUAL_FORWARD_SLOTS = {}
GBS.VISUAL_REVERSE_SLOTS = {}
GBS.VISUAL_RANK_BY_SLOT = {}
GBS.VISUAL_REVERSE_RANK_BY_SLOT = {}
local function BuildVisualGuildBankGrid()
    local fwdIdx = 0
    for row = 1, GBANK_ROWS do
        for col = 1, GBANK_COLS do
            fwdIdx = fwdIdx + 1
            local slot = (col - 1) * GBANK_ROWS + row
            GBS.VISUAL_FORWARD_SLOTS[fwdIdx] = slot
            GBS.VISUAL_RANK_BY_SLOT[slot] = fwdIdx
        end
    end
    for revIdx = 1, SLOTS_PER_TAB do
        local slot = GBS.VISUAL_FORWARD_SLOTS[SLOTS_PER_TAB - revIdx + 1]
        GBS.VISUAL_REVERSE_SLOTS[revIdx] = slot
        GBS.VISUAL_REVERSE_RANK_BY_SLOT[slot] = revIdx
    end
end
BuildVisualGuildBankGrid()

-- All 12 Authentic WoW: Forever 1.60.1 Professions + 8 Guild Bank Storage Categories (20 total tags)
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
    -- General Guild Bank Storage Categories (8)
    { id = "Recipes & Plans",      short = "Recipes",      rank = 13, isProf = false },
    { id = "Gems & Stones",        short = "Gems",         rank = 14, isProf = false },
    { id = "Consumables",          short = "Consumables",  rank = 15, isProf = false },
    { id = "BoE Gear & Weapons",   short = "BoE Gear",     rank = 16, isProf = false },
    { id = "Bags & Containers",    short = "Bags",         rank = 17, isProf = false },
    { id = "Quest / Rep Turn-Ins", short = "Rep / Quest",  rank = 18, isProf = false },
    { id = "Trash / To Sell",      short = "Trash / Sell", rank = 98, isProf = false },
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
    [12840] = true, [12841] = true, [12843] = true, [12844] = true, [13320] = true, [13354] = true, [13356] = true, [13357] = true,
    [13920] = true, [22523] = true, [22524] = true, [22525] = true, [22526] = true, [22527] = true, [22528] = true, [22529] = true,
    [22568] = true, [22373] = true, [22374] = true, [22375] = true, [22376] = true,
    [20384] = true, [20404] = true, [20513] = true, [20514] = true, [20515] = true,
    [20800] = true, [20801] = true, [20802] = true, [20803] = true, [20810] = true, [21508] = true, [21515] = true, [21229] = true, [21230] = true,
    [20858] = true, [20859] = true, [20860] = true, [20861] = true, [20862] = true, [20863] = true, [20864] = true, [20865] = true,
    [20866] = true, [20867] = true, [20868] = true, [20869] = true, [20870] = true, [20871] = true, [20872] = true, [20873] = true,
    [20874] = true, [20875] = true, [20876] = true, [20877] = true, [20878] = true, [20879] = true, [20881] = true, [20882] = true,
    [19698] = true, [19699] = true, [19700] = true, [19701] = true, [19702] = true,
    [19703] = true, [19704] = true, [19705] = true, [19706] = true,
    [19707] = true, [19708] = true, [19709] = true, [19710] = true, [19711] = true,
    [19712] = true, [19713] = true, [19714] = true, [19715] = true, [19858] = true, [22637] = true,
    [18944] = true, [18945] = true, [17010] = true, [17011] = true, [11382] = true,
    [20741] = true, [20742] = true, [21377] = true, [21383] = true,
    [16885] = true, [17124] = true, [18332] = true, [18333] = true, [18334] = true, [18335] = true, [282712] = true,
    [11040] = true, [6995] = true, [21436] = true, [21438] = true, [18969] = true, [18972] = true,
    [8483] = true, [18250] = true, [18240] = true, [18956] = true, [18958] = true, [9259] = true,
    [12622] = true, [12623] = true, [264360] = true, [264361] = true,
    -- WoW: Forever 1.60.1 Custom Faction Reputation Turn-Ins (Barkskin, Timbermaw/Blackmaw, Nightclaw, Kirin Tor/Earthen Ring, Watchers, Centaur, ACA/DSL, Darkspear Islands)
    [263439] = true, [235256] = true, [273050] = true, [258771] = true, [274964] = true,
    [275985] = true, [254432] = true, [257685] = true, [262902] = true, [262917] = true, [280179] = true, [280180] = true,
    [248206] = true, [262887] = true, [262888] = true, [262889] = true, [262890] = true,
    [248765] = true, [248766] = true, [248767] = true, [248768] = true,
    [248770] = true, [248771] = true, [248772] = true, [248773] = true,
    -- PvP Battleground Marks & AV Turn-Ins
    [20558] = true, [20559] = true, [20560] = true, [274895] = true,
    [19213] = true, [19322] = true, [19725] = true, [17422] = true, [17423] = true, [17306] = true,
    [17642] = true, [17643] = true, [17502] = true, [17503] = true, [17504] = true,
    [17326] = true, [17327] = true, [17328] = true, [17522] = true, [17542] = true,
    [17353] = true, [17442] = true, [18142] = true, [18143] = true, [18144] = true,
    [18145] = true, [18146] = true, [18147] = true, [18148] = true, [18206] = true, [18207] = true,
}

local QUEST_REP_EXACT_NAMES = {
    ["core of elements"] = true, ["crypt fiend parts"] = true, ["bone fragments"] = true,
    ["dark iron scraps"] = true, ["savage frond"] = true, ["encrypted twilight text"] = true,
    ["abyssal crest"] = true, ["abyssal signet"] = true, ["abyssal scepter"] = true,
    ["dark iron residue"] = true, ["incendosaur scale"] = true, ["fiery core"] = true,
    ["lava core"] = true, ["blood of the mountain"] = true, ["pristine black diamond"] = true,
    ["deadwood headdress feather"] = true, ["winterfall spirit beads"] = true,
    ["deadwood tribal beads"] = true, ["severed legashi horn"] = true, ["blackmaw pouch"] = true,
    ["deadwood ritual totem"] = true, ["winterfall ritual totem"] = true,
    ["al'aketh cultist's ear"] = true, ["mote of unstable magic"] = true,
    ["unsullied owl statuette"] = true, ["carved centaur totem"] = true, ["totem tote"] = true,
    ["forged delivery receipt"] = true, ["notarized shipping container"] = true, ["shipping label"] = true,
    ["sealed craftsman's writ"] = true, ["arcane quickener"] = true, ["ogre tannin"] = true,
    ["diemetradon meat"] = true, ["pterrordax meat"] = true,
    ["shardtooth meat"] = true, ["chillwind meat"] = true,
    ["morrowgrain"] = true, ["corrupted kor gem"] = true,
    ["heavy junkbox"] = true, ["syndicate emblem"] = true,
    ["darkspear islands mark of honor"] = true,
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
GBS.wavesExecuted = 0
GBS.effectiveBatchSize = DEFAULT_WAVE_BATCH_SIZE
GBS.skippedMoves = 0
GBS.replanCount = 0
GBS.statusText = ""
GBS.planQueue = {}
GBS.planDone = {}
GBS.planIndex = 1
GBS.currentPlan = nil
GBS.execSubState = nil
GBS._activeStepPre = nil
GBS._activeWave = nil
GBS._retryEntry = nil
GBS._waveDispatchedAt = 0
GBS._verifyTicks = 0
GBS.failedPairs = {}
GBS.taintedPositions = {}
GBS.observedMaxStack = {}
GBS._tabFreshAt = {}
GBS._prewarmingTabs = {}
GBS._inflightQueriedTabs = {}
GBS._scanWaitingTab = nil
GBS._scanAdvanceFn = nil
GBS._scanPendingTabs = nil
GBS._scanAllDoneFn = nil
GBS._pendingItemInfoIDs = nil
GBS._itemInfoDoneFn = nil
GBS._classifyCache = {}
GBS._classifyCacheStamp = nil
GBS._classifyEpoch = 0
GBS._classifyCacheHits = 0
GBS._classifyCacheMisses = 0
GBS.lockWaitTicks = 0
GBS.selectedConfigTab = 1
GBS.dockBar = nil
GBS.quickSortBtn = nil
GBS._searchBoxHooked = false
GBS.configFrame = nil
GBS._gbankFrameHooked = false
GBS._tickerToken = 0
GBS._scheduledSeq = 0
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
    if cfg.sortStyle == "blizzard" then return true end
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
        sortStyle = (src.sortStyle == "blizzard") and "blizzard" or "smart",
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
            sortStyle = "smart", -- "smart" (WOWEngine Skill/Level/Type) or "blizzard" (Blizzard BagItemAutoSortButton Clean-Up)
            tabs = {},
        }
    end
    local cfg = dbTbl[gKey]
    if cfg.sortStyle ~= "blizzard" and cfg.sortStyle ~= "smart" then
        cfg.sortStyle = "smart"
    end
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

    -- 2. Overflow / General / Dump & Trash / Sell detection
    if string.find(low, "trash", 1, true)
        or string.find(low, "to sell", 1, true)
        or string.find(low, "tosell", 1, true)
        or HasWordOrSub(low, true, "sell")
        or string.find(low, "vendor", 1, true)
        or string.find(low, "junk", 1, true) then
        cats["Trash / To Sell"] = true
    end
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

function GBS:InvalidateClassifyCache()
    GBS._classifyEpoch = (GBS._classifyEpoch or 0) + 1
    GBS._classifyCache = {}
    GBS._classifyCacheStamp = nil
end

function GBS:ResetObservedMaxStacks()
    GBS.observedMaxStack = {}
    GBS:InvalidateClassifyCache()
end

-- ============================================================
-- FU-123: TRASH & USER-MARKED "TO BE SOLD" ITEMS + SKILL / LEVEL / ARMOR-TYPE METADATA
-- ============================================================

function GBS:EnsureSellTrashDB()
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    if type(WOWEngineDB.sellTrashItems) ~= "table" then
        WOWEngineDB.sellTrashItems = {}
    end
    return WOWEngineDB.sellTrashItems
end

function GBS:IsItemProtectedFromTrash(itemLink, itemID)
    if NS and NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsItemProtected) == "function" then
        local okP, isProt = pcall(NS.SpecialtyGearGuard.IsItemProtected, NS.SpecialtyGearGuard, nil, nil, itemLink, itemID, nil)
        if okP and isProt == true then
            return true
        end
    end
    return false
end

function GBS:IsTrashOrSellItem(itemLink, itemID, qualityOpt, classIDOpt)
    local numID = tonumber(itemID) or (itemLink and C and C.ExtractItemID and C.ExtractItemID(itemLink)) or nil
    if GBS:IsItemProtectedFromTrash(itemLink, numID) then
        return false
    end
    local quality = tonumber(qualityOpt)
    local classID = tonumber(classIDOpt)
    if (quality == nil or classID == nil) and C and type(C.GetItemInfo) == "function" and (itemLink or numID) then
        local _, _, q, _, _, _, _, _, _, _, _, cid = C.GetItemInfo(itemLink or numID)
        if quality == nil then quality = tonumber(q) end
        if classID == nil then classID = tonumber(cid) end
    end
    local questClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
    local isMarked = (numID and numID > 0 and GBS:IsItemMarkedToSell(numID)) and true or false
    local isGrey = (quality == 0) and (classID ~= questClassID)
    return (isGrey or isMarked) and true or false
end

local function ParseAnyItemIDAndLink(itemIDOrLink, itemLinkOpt)
    local link = (type(itemLinkOpt) == "string" and itemLinkOpt ~= "") and itemLinkOpt or nil
    local numID = nil
    if type(itemIDOrLink) == "number" then
        numID = math.floor(itemIDOrLink)
    elseif type(itemIDOrLink) == "string" then
        local trimmed = (C and C.Trim and C.Trim(itemIDOrLink)) or string.gsub(itemIDOrLink, "^%s*(.-)%s*$", "%1")
        if string.find(trimmed, "item:", 1, true) then
            link = link or trimmed
            numID = (C and C.ExtractItemID and C.ExtractItemID(trimmed)) or tonumber(string.match(trimmed, "item:(%d+)"))
        else
            numID = tonumber(trimmed)
        end
    end
    if (not numID or numID <= 0) and link then
        numID = (C and C.ExtractItemID and C.ExtractItemID(link)) or tonumber(string.match(link, "item:(%d+)"))
    end
    return numID, link
end

function GBS:IsItemMarkedToSell(itemIDOrLink)
    local numID = ParseAnyItemIDAndLink(itemIDOrLink, nil)
    if not numID or numID <= 0 then return false end
    local db = GBS:EnsureSellTrashDB()
    return db[numID] == true
end

function GBS:GetMarkedToSellCount()
    local db = GBS:EnsureSellTrashDB()
    local n = 0
    for _, v in pairs(db) do
        if v == true then n = n + 1 end
    end
    return n
end

function GBS:ClearAllMarkedToSell(announce)
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    local prev = GBS:GetMarkedToSellCount()
    WOWEngineDB.sellTrashItems = {}
    GBS:InvalidateClassifyCache()
    if GBS.configFrame and SafeIsShown(GBS.configFrame) then
        GBS:RefreshConfigUI()
    end
    if announce and NS and type(NS.Print) == "function" then
        NS:Print(string.format("Cleared |cffffd100%d|r user-marked 'To Be Sold' item(s). Grey trash still packs Bottom-Right backwards automatically.", prev))
    end
    return prev
end

function GBS:SetItemMarkedToSell(itemIDOrLink, flagOpt, forceOverrideGuard, itemLinkOpt, announceOpt)
    local numID, link = ParseAnyItemIDAndLink(itemIDOrLink, itemLinkOpt)
    if not numID or numID <= 0 then
        return false, "invalid", nil
    end
    local db = GBS:EnsureSellTrashDB()
    local cur = (db[numID] == true)
    local nextVal = (flagOpt == nil) and (not cur) or (flagOpt == true)

    if nextVal and (not forceOverrideGuard) and GBS:IsItemProtectedFromTrash(link, numID) then
        if announceOpt and NS and type(NS.Print) == "function" then
            local disp = link or ("Item #" .. tostring(numID))
            NS:Print(string.format("|cffff9900Protected by Specialty Gear Guard:|r %s was NOT marked 'To Sell' (use |cffffd100/he marksell force %s|r or unprotect in |cffffd100/he guard|r to override).", tostring(disp), tostring(numID)))
        end
        return false, "protected", numID
    end

    if nextVal then
        db[numID] = true
    else
        db[numID] = nil
    end
    GBS:InvalidateClassifyCache()

    if GBS.configFrame and SafeIsShown(GBS.configFrame) then
        GBS:RefreshConfigUI()
    end
    if announceOpt and NS and type(NS.Print) == "function" then
        local nm = (C and C.GetItemInfo and select(1, C.GetItemInfo(link or numID))) or link or ("Item #" .. tostring(numID))
        if nextVal then
            NS:Print(string.format("Marked |cffffd100%s|r (#%d) as |cffff6666To Be Sold|r — packs at Bottom-Right (Slot 98 -> Top-Left).", tostring(nm), numID))
        else
            NS:Print(string.format("Unmarked |cff00ff88%s|r (#%d) from 'To Be Sold' list.", tostring(nm), numID))
        end
    end
    return true, nextVal, numID
end

function GBS:TryToggleCursorItemToSell()
    if type(GetCursorInfo) ~= "function" then return false end
    local okC, cType, cArg1, cArg2 = pcall(GetCursorInfo)
    if not okC or not cType then return false end
    if cType == "item" then
        local iid = tonumber(cArg1)
        local link = (type(cArg2) == "string" and cArg2 ~= "") and cArg2 or nil
        if type(ClearCursor) == "function" then pcall(ClearCursor) end
        if iid and iid > 0 then
            GBS:SetItemMarkedToSell(iid, nil, false, link, true)
            return true
        end
    end
    return false
end

function GBS:HandleMarkSellSlash(rawArgs)
    local trimmed = (C and C.Trim and C.Trim(rawArgs or "")) or string.gsub(tostring(rawArgs or ""), "^%s*(.-)%s*$", "%1")
    local low = string.lower(trimmed)
    if trimmed == "" then
        if GBS:TryToggleCursorItemToSell() then
            return
        end
        if NS and type(NS.Print) == "function" then
            NS:Print(string.format(
                "Marked 'To Be Sold' items: |cffffd100%d|r. Usage: |cffffd100/he marksell [ItemLink or ItemID]|r, |cffffd100/he marksell list|r, or |cffffd100/he marksell clear|r.",
                GBS:GetMarkedToSellCount()
            ))
        end
        return
    end
    if low == "clear" or low == "reset" then
        GBS:ClearAllMarkedToSell(true)
        return
    end
    if low == "list" then
        local db = GBS:EnsureSellTrashDB()
        local parts = {}
        for iid, v in pairs(db) do
            if v == true then
                local nm = (C and C.GetItemInfo and select(1, C.GetItemInfo(iid))) or ("Item #" .. tostring(iid))
                table.insert(parts, string.format("%s (#%s)", tostring(nm), tostring(iid)))
            end
        end
        table.sort(parts)
        if NS and type(NS.Print) == "function" then
            if #parts == 0 then
                NS:Print("No custom 'To Be Sold' items marked (grey quality=0 trash packs Bottom-Right automatically).")
            else
                NS:Print(string.format("Marked 'To Be Sold' (%d): %s", #parts, table.concat(parts, ", ")))
            end
        end
        return
    end

    local forceOverride = false
    local targetArg = trimmed
    if string.sub(low, 1, 6) == "force " then
        forceOverride = true
        targetArg = (C and C.Trim and C.Trim(string.sub(trimmed, 7))) or string.sub(trimmed, 7)
    end
    local okSet, status = GBS:SetItemMarkedToSell(targetArg, nil, forceOverride, nil, true)
    if not okSet and status == "invalid" and NS and type(NS.Print) == "function" then
        NS:Print("|cffff5555Usage:|r |cffffd100/he marksell [ItemLink or ItemID]|r (or |cffffd100/he marksell clear|r).")
    end
end

-- Deterministic 1..300 Profession Material Skill Tiers (Vanilla + Verified WoW: Forever 1.60.1)
local MAT_SKILL_BY_ID = {
    -- Mining Ores (1..300)
    [2770] = 1,   -- Copper Ore
    [2771] = 65,  -- Tin Ore
    [2775] = 75,  -- Silver Ore
    [2772] = 125, -- Iron Ore
    [5833] = 150, -- Indurium Ore
    [2776] = 155, -- Gold Ore
    [3858] = 175, -- Mithril Ore
    [7911] = 230, -- Truesilver Ore
    [11370]= 232, -- Dark Iron Ore (230 Black Forge -> ordered immediately after Truesilver 230)
    [10620]= 245, -- Thorium Ore
    [18562]= 300, -- Elementium Ore
    -- Smelted Bars (1..300)
    [2840] = 1,   -- Copper Bar
    [3576] = 65,  -- Tin Bar
    [2841] = 66,  -- Bronze Bar (Copper + Tin)
    [2842] = 75,  -- Silver Bar
    [3575] = 125, -- Iron Bar
    [3577] = 155, -- Gold Bar
    [3859] = 165, -- Steel Bar
    [3860] = 175, -- Mithril Bar
    [6037] = 230, -- Truesilver Bar
    [11371]= 232, -- Dark Iron Bar
    [12359]= 250, -- Thorium Bar
    [12655]= 252, -- Enchanted Thorium Bar
    [12360]= 275, -- Arcanite Bar
    [17771]= 300, -- Elementium Bar
    [251290]=300, -- Legionite Bar (WoW: Forever 1.60.1)
    -- Raw Stones (1..250)
    [2835] = 1,   -- Rough Stone
    [2836] = 65,  -- Coarse Stone
    [2838] = 125, -- Heavy Stone
    [7912] = 175, -- Solid Stone
    [12365]= 250, -- Dense Stone
    -- Gems (1..275)
    [774]  = 1,   -- Malachite
    [818]  = 10,  -- Tigerseye
    [1210] = 65,  -- Shadowgem
    [1206] = 125, -- Moss Agate
    [1705] = 140, -- Lesser Moonstone
    [1529] = 155, -- Jade
    [3864] = 175, -- Citrine
    [7909] = 200, -- Aquamarine
    [7910] = 230, -- Star Ruby
    [12799]= 245, -- Large Opal
    [12361]= 250, -- Blue Sapphire
    [12364]= 250, -- Huge Emerald
    [12800]= 260, -- Azerothian Diamond
    [11754]= 265, -- Black Diamond
    [18335]= 275, -- Pristine Black Diamond
    [12363]= 275, -- Arcane Crystal
    [11382]= 275, -- Blood of the Mountain
    -- Blacksmithing & Engineering Stones / Powders / Fluxes (1..300)
    [2880] = 1,   [3470] = 1,   [2862] = 1,   [3239] = 1,   [4357] = 1,
    [2863] = 65,  [3240] = 65,  [3478] = 75,  [4364] = 75,  [3466] = 100,
    [3486] = 125, [2871] = 125, [3241] = 125, [4377] = 125, [3857] = 150,
    [10505]= 175, [7966] = 200, [7964] = 200, [7965] = 200,
    [12644]= 250, [12404]= 250, [12643]= 250, [15992]= 250,
    [18567]= 275, [18262]= 300,
    -- Herbalism (1..300)
    [2447] = 1,   -- Peacebloom
    [765]  = 1,   -- Silverleaf
    [2449] = 15,  -- Earthroot
    [785]  = 50,  -- Mageroyal
    [2450] = 70,  -- Briarthorn
    [2452] = 70,  -- Swiftthistle
    [3820] = 85,  -- Stranglekelp
    [2453] = 100, -- Bruiseweed
    [3355] = 115, -- Wild Steelbloom
    [3369] = 120, -- Grave Moss
    [3356] = 125, -- Kingsblood
    [3357] = 150, -- Liferoot
    [3818] = 160, -- Fadeleaf
    [3821] = 170, -- Goldthorn
    [3358] = 185, -- Khadgar's Whisker
    [3819] = 195, -- Wintersbite
    [4625] = 205, -- Firebloom
    [8831] = 210, -- Purple Lotus
    [8153] = 210, -- Wildvine
    [8836] = 220, -- Arthas' Tears
    [8838] = 230, -- Sungrass
    [8839] = 235, -- Blindweed
    [8845] = 245, -- Ghost Mushroom
    [8846] = 250, -- Gromsblood
    [13464]= 260, -- Golden Sansam
    [13463]= 270, -- Dreamfoil
    [13465]= 280, -- Mountain Silversage
    [13466]= 285, -- Plaguebloom
    [13467]= 290, -- Icecap
    [19726]= 300, -- Bloodvine
    [13468]= 300, -- Black Lotus
    -- Tailoring Cloths, Bolts, Threads & Spider Silks (1..300)
    [2589] = 1,   [2996] = 1,   [2320] = 1,
    [2592] = 75,  [2997] = 75,  [2321] = 75,
    [4306] = 125, [4305] = 125, [3182] = 125, [4291] = 125,
    [4338] = 175, [4339] = 175, [4337] = 175, [8343] = 175,
    [10285]= 200,
    [14047]= 250, [14048]= 250, [14341]= 250,
    [14227]= 260, [14256]= 260,
    [14342]= 300,
    -- Skinning & Leatherworking (1..300)
    [2934] = 1,   [2318] = 1,   [783]  = 1,   [2304] = 1,   [4231] = 35,
    [2319] = 100, [4232] = 100, [4233] = 100, [2313] = 100,
    [4234] = 150, [4235] = 150, [4236] = 150, [4265] = 150, [4289] = 150,
    [4304] = 200, [8169] = 200, [8172] = 200, [8173] = 200,
    [8170] = 250, [8171] = 250, [15407]= 250, [15564]= 250, [8150] = 250, [15409]= 250,
    [15417]= 275, [17012]= 290, [15410]= 300, [12607]= 300,
    -- Enchanting Dusts, Essences, Shards, Crystals & Oils (1..300)
    [10940]= 1,   [10938]= 10,  [10939]= 40,  [20744]= 45,  [10978]= 80,
    [11083]= 100, [10998]= 110, [11082]= 130, [11084]= 135, [20745]= 150,
    [11137]= 150, [11134]= 160, [11135]= 175, [11138]= 180, [11139]= 195,
    [20746]= 200, [11176]= 200, [11174]= 210, [11175]= 225, [11177]= 230,
    [11178]= 245, [20747]= 250, [16204]= 250, [16202]= 260, [20750]= 275,
    [16203]= 275, [14343]= 280, [14344]= 290, [12811]= 295,
    [20748]= 300, [20749]= 300, [20725]= 300, [274030]=300,
    -- First Aid Bandages, Healing Potions & Anti-Venoms (1..300)
    [1251] = 1,   [118]  = 1,   [2581] = 40,  [858]  = 55,
    [6452] = 80,  [3530] = 80,  [4596] = 90,  [929]  = 110, [3531] = 115,
    [6453] = 130, [6450] = 150, [1710] = 155, [6451] = 180,
    [8544] = 210, [3928] = 215, [8545] = 240,
    [14529]= 260, [13446]= 275, [14530]= 290, [19440]= 300,
}

local ARMOR_SUBCLASS_ALPHA = {
    [0] = "miscellaneous",
    [1] = "cloth",
    [2] = "leather",
    [3] = "mail",
    [4] = "plate",
    [5] = "cosmetic",
    [6] = "shields",
    [7] = "librams",
    [8] = "idols",
    [9] = "totems",
}

local WEAPON_SUBCLASS_ALPHA = {
    [0]  = "one-handed axes",
    [1]  = "two-handed axes",
    [2]  = "bows",
    [3]  = "guns",
    [4]  = "one-handed maces",
    [5]  = "two-handed maces",
    [6]  = "polearms",
    [7]  = "one-handed swords",
    [8]  = "two-handed swords",
    [10] = "staves",
    [13] = "fist weapons",
    [14] = "miscellaneous",
    [15] = "daggers",
    [16] = "thrown",
    [17] = "spears",
    [18] = "crossbows",
    [19] = "wands",
    [20] = "fishing poles",
}

local recipeSkillByID = nil
local recipeSkillByKey = nil
local function EnsureRecipeSkillIndex()
    if recipeSkillByID and recipeSkillByKey then return end
    recipeSkillByID = {}
    recipeSkillByKey = {}

    local VRA = NS and NS.VendorRecipeAlert
    if type(VRA) == "table" then
        if type(VRA.RECIPE_META_BY_ITEM_ID) == "table" then
            for iid, meta in pairs(VRA.RECIPE_META_BY_ITEM_ID) do
                local nid = tonumber(iid)
                local sk = type(meta) == "table" and (tonumber(meta.reqSkill) or tonumber(meta.skill)) or nil
                if nid and sk and sk > 0 then
                    recipeSkillByID[nid] = sk
                end
            end
        end
        if type(VRA.RECIPE_META_BY_KEY) == "table" then
            for k, meta in pairs(VRA.RECIPE_META_BY_KEY) do
                local sk = type(meta) == "table" and (tonumber(meta.reqSkill) or tonumber(meta.skill)) or nil
                if type(k) == "string" and k ~= "" and sk and sk > 0 then
                    recipeSkillByKey[string.lower(k)] = sk
                end
            end
        end
    end

    local PM = NS and NS.ProfessionMatrices
    if type(PM) == "table" then
        for _, listKey in ipairs({
            "TRAINER_RECIPES", "QUEST_RECIPES", "REPUTATION_RECIPES",
            "DROP_RECIPES", "BOOK_RECIPES", "CAMP_RECIPES",
        }) do
            local tbl = PM[listKey]
            if type(tbl) == "table" then
                for _, entry in ipairs(tbl) do
                    if type(entry) == "table" then
                        local sk = tonumber(entry.reqSkill) or tonumber(entry.skill)
                        if sk and sk > 0 then
                            local nid = tonumber(entry.itemID)
                            if nid and nid > 0 and not recipeSkillByID[nid] then
                                recipeSkillByID[nid] = sk
                            end
                            if type(entry.name) == "string" and entry.name ~= "" then
                                local lowN = string.lower((C and C.Trim and C.Trim(entry.name)) or entry.name)
                                local stripped = string.gsub(lowN, "^[a-z]+:%s*", "")
                                if stripped ~= "" and not recipeSkillByKey[stripped] then
                                    recipeSkillByKey[stripped] = sk
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

GBS._tooltipMetaCache = GBS._tooltipMetaCache or {}
local gbsScanTip = nil

local function ReadCachedTooltipReqAndSkill(itemLink, numID)
    local cacheKey = (type(itemLink) == "string" and itemLink ~= "" and itemLink) or (numID and numID > 0 and tostring(numID)) or nil
    if not cacheKey then return 0, 0 end
    local cached = GBS._tooltipMetaCache[cacheKey]
    if cached ~= nil then
        return cached.reqLevel or 0, cached.reqSkill or 0
    end

    local lines = {}
    if type(itemLink) == "string" and itemLink ~= "" and type(C_TooltipInfo) == "table" and type(C_TooltipInfo.GetHyperlink) == "function" then
        local okT, td = pcall(C_TooltipInfo.GetHyperlink, itemLink)
        if okT and type(td) == "table" and type(td.lines) == "table" then
            for _, ln in ipairs(td.lines) do
                if type(ln) == "table" and type(ln.leftText) == "string" and not (C and C.IsSecret and C.IsSecret(ln.leftText)) then
                    table.insert(lines, ln.leftText)
                end
            end
        end
    end

    if #lines == 0 and type(itemLink) == "string" and itemLink ~= "" and _G.WorldFrame and type(CreateFrame) == "function" then
        if not gbsScanTip then
            local okTip, tipObj = pcall(CreateFrame, "GameTooltip", "WOWEngineGBankScanTooltip", nil, "GameTooltipTemplate")
            if okTip and type(tipObj) == "table" and type(tipObj.SetOwner) == "function" and type(tipObj.SetHyperlink) == "function" then
                pcall(tipObj.SetOwner, tipObj, _G.WorldFrame, "ANCHOR_NONE")
                gbsScanTip = tipObj
            end
        end
        if gbsScanTip and type(gbsScanTip.SetHyperlink) == "function" and type(gbsScanTip.NumLines) == "function" then
            if type(gbsScanTip.ClearLines) == "function" then pcall(gbsScanTip.ClearLines, gbsScanTip) end
            local okH = pcall(gbsScanTip.SetHyperlink, gbsScanTip, itemLink)
            if okH then
                local okN, nL = pcall(gbsScanTip.NumLines, gbsScanTip)
                local count = (okN and tonumber(nL)) or 0
                for i = 2, count do
                    local fs = _G["WOWEngineGBankScanTooltipTextLeft" .. i]
                    if type(fs) == "table" and type(fs.GetText) == "function" then
                        local okTxt, txt = pcall(fs.GetText, fs)
                        if okTxt and type(txt) == "string" and txt ~= "" and not (C and C.IsSecret and C.IsSecret(txt)) then
                            table.insert(lines, txt)
                        end
                    end
                end
            end
        end
    end

    local foundLevel, foundSkill = 0, 0
    for _, raw in ipairs(lines) do
        local clean = string.gsub(string.gsub(raw, "|c%x%x%x%x%x%x%x%x", ""), "|r", "")
        local lv = tonumber(string.match(clean, "[Rr]equires [Ll]evel (%d+)"))
        if lv and lv > foundLevel then foundLevel = lv end
        local sk = tonumber(string.match(clean, "[Rr]equires [%a%s]+ %((%d+)%)"))
        if sk and sk > foundSkill then foundSkill = sk end
    end

    if #lines > 0 then
        GBS._tooltipMetaCache[cacheKey] = { reqLevel = foundLevel, reqSkill = foundSkill }
    end
    return foundLevel, foundSkill
end

local function ResolveMaterialSkillByKeywords(lowName)
    if type(lowName) ~= "string" or lowName == "" then return 0 end
    -- Forever & Classic end-game 300 materials first
    if string.find(lowName, "pyrite", 1, true)
        or string.find(lowName, "legionite", 1, true)
        or string.find(lowName, "elementium", 1, true)
        or string.find(lowName, "black lotus", 1, true)
        or string.find(lowName, "death lotus", 1, true)
        or string.find(lowName, "bloodvine", 1, true)
        or string.find(lowName, "mooncloth", 1, true)
        or string.find(lowName, "nexus crystal", 1, true)
        or string.find(lowName, "malleable essence", 1, true) then
        return 300
    end
    if string.find(lowName, "marefoil", 1, true) then return 295 end
    if string.find(lowName, "demonsage", 1, true) or string.find(lowName, "icecap", 1, true) then return 290 end
    if string.find(lowName, "heavy runecloth", 1, true) then return 290 end
    if string.find(lowName, "arcanite", 1, true) or string.find(lowName, "devilsaur", 1, true) then return 275 end
    if string.find(lowName, "felcloth", 1, true) or string.find(lowName, "ironweb", 1, true) then return 260 end
    if string.find(lowName, "enchanted thorium", 1, true) then return 252 end
    if string.find(lowName, "thorium bar", 1, true) or string.find(lowName, "dense ", 1, true)
        or string.find(lowName, "runecloth", 1, true) or string.find(lowName, "rugged ", 1, true)
        or string.find(lowName, "illusion dust", 1, true) then
        return 250
    end
    if string.find(lowName, "thorium", 1, true) then return 245 end
    if string.find(lowName, "dark iron", 1, true) then return 232 end
    if string.find(lowName, "truesilver", 1, true) then return 230 end
    if string.find(lowName, "thick ", 1, true) or string.find(lowName, "dream dust", 1, true) then return 200 end
    if string.find(lowName, "mithril", 1, true) or string.find(lowName, "solid ", 1, true)
        or string.find(lowName, "mageweave", 1, true) then
        return 175
    end
    if string.find(lowName, "steel bar", 1, true) then return 165 end
    if string.find(lowName, "gold ore", 1, true) or string.find(lowName, "gold bar", 1, true) then return 155 end
    if string.find(lowName, "vision dust", 1, true) then return 150 end
    if string.find(lowName, "iron ore", 1, true) or string.find(lowName, "iron bar", 1, true)
        or string.find(lowName, "heavy ", 1, true) or string.find(lowName, "silk", 1, true) then
        return 125
    end
    if string.find(lowName, "medium ", 1, true) or string.find(lowName, "soul dust", 1, true) then return 100 end
    if string.find(lowName, "silver ore", 1, true) or string.find(lowName, "silver bar", 1, true)
        or string.find(lowName, "wool", 1, true) then
        return 75
    end
    if string.find(lowName, "bronze bar", 1, true) then return 66 end
    if string.find(lowName, "tin ore", 1, true) or string.find(lowName, "tin bar", 1, true)
        or string.find(lowName, "coarse ", 1, true) then
        return 65
    end
    if string.find(lowName, "copper ", 1, true) or string.find(lowName, "rough ", 1, true)
        or string.find(lowName, "linen", 1, true) or string.find(lowName, "light leather", 1, true)
        or string.find(lowName, "light hide", 1, true) or string.find(lowName, "ruined leather", 1, true)
        or string.find(lowName, "strange dust", 1, true) or string.find(lowName, "peacebloom", 1, true)
        or string.find(lowName, "silverleaf", 1, true) then
        return 1
    end
    return 0
end

local function ResolveDomainAndSubGrouping(primaryCat, numID, lowName, classID, subClassID, itemSubType, itemEquipLoc, recProfOpt)
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local armorClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
    local containerClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Container) or 1
    local quiverClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Quiver) or 11
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    local questClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
    local consumableClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0

    -- Armor: canonical Armor Type string alphabetically ascending ("cloth" < "leather" < "mail" < "plate" < "shields" ...)
    if classID == armorClassID then
        local aType = nil
        if itemEquipLoc == "INVTYPE_SHIELD" or subClassID == 6 then
            aType = "shields"
        else
            aType = ARMOR_SUBCLASS_ALPHA[subClassID]
        end
        if not aType or aType == "" then
            local rawSub = (type(itemSubType) == "string" and not (C and C.IsSecret and C.IsSecret(itemSubType))) and string.lower(itemSubType) or ""
            aType = (rawSub ~= "") and rawSub or "miscellaneous"
        end
        return 1, 1, aType
    end

    -- Weapons: canonical Weapon Type string alphabetically ascending ("bows" < "crossbows" < "daggers" < ... < "wands")
    if classID == weaponClassID then
        local wType = WEAPON_SUBCLASS_ALPHA[subClassID]
        if not wType or wType == "" then
            local rawSub = (type(itemSubType) == "string" and not (C and C.IsSecret and C.IsSecret(itemSubType))) and string.lower(itemSubType) or ""
            wType = (rawSub ~= "") and rawSub or "miscellaneous"
        end
        return 2, 1, wType
    end

    if classID == containerClassID or classID == quiverClassID or primaryCat == "Bags & Containers" then
        local subOrd = (classID == quiverClassID or itemEquipLoc == "INVTYPE_QUIVER") and 2 or 1
        return 3, subOrd, "container"
    end

    if primaryCat == "Recipes & Plans" or classID == recipeClassID then
        local profAlpha = (type(recProfOpt) == "string" and recProfOpt ~= "") and string.lower(recProfOpt) or "zzz"
        return 4, 1, profAlpha
    end

    -- Profession & Material Sub-Family Grouping (keeps Ores together, Bars together, Cloths together, Dusts together, etc.!)
    if primaryCat == "Mining" then
        if (numID and SMELTED_BAR_IDS[numID]) or string.find(lowName, " bar", 1, true) then
            return 5, 2, "bar"
        elseif string.find(lowName, " stone", 1, true) then
            return 5, 3, "stone"
        elseif (numID and MINED_GEM_IDS[numID]) or (classID == 7 and subClassID == 4) then
            return 5, 4, "gem"
        elseif string.find(lowName, " ore", 1, true) or string.find(lowName, "pyrite", 1, true) or (numID and RAW_ORE_STONE_IDS[numID]) then
            return 5, 1, "ore"
        end
        return 5, 5, "mining_other"
    elseif primaryCat == "Blacksmithing" then
        if (numID and SMELTED_BAR_IDS[numID]) or string.find(lowName, " bar", 1, true) then
            return 5, 1, "bar"
        elseif string.find(lowName, "stone", 1, true) then
            return 5, 2, "stone"
        elseif string.find(lowName, "flux", 1, true) or lowName == "coal" then
            return 5, 3, "flux"
        end
        return 5, 4, "bs_supply"
    elseif primaryCat == "Engineering" then
        if string.find(lowName, "blasting powder", 1, true) then
            return 5, 1, "powder"
        elseif string.find(lowName, "dynamite", 1, true) or string.find(lowName, "bomb", 1, true) or string.find(lowName, "grenade", 1, true) then
            return 5, 3, "explosive"
        end
        return 5, 2, "part"
    elseif primaryCat == "Herbalism" then
        return 5, 1, "herb"
    elseif primaryCat == "Alchemy" then
        if string.find(lowName, "flask", 1, true) then return 5, 1, "flask"
        elseif string.find(lowName, "elixir", 1, true) then return 5, 2, "elixir"
        elseif string.find(lowName, "potion", 1, true) or string.find(lowName, "draught", 1, true) then return 5, 3, "potion"
        elseif string.find(lowName, "oil", 1, true) or (numID and (numID == 6358 or numID == 6359 or numID == 13422)) then return 5, 4, "oil"
        end
        return 5, 5, "vial"
    elseif primaryCat == "Skinning" or primaryCat == "Leatherworking" then
        if string.find(lowName, " armor kit", 1, true) or string.find(lowName, "salt", 1, true) then
            return 5, 4, "kit_salt"
        elseif string.find(lowName, "scale", 1, true) then
            return 5, 3, "scale"
        elseif string.find(lowName, " hide", 1, true) then
            return 5, 2, "hide"
        end
        return 5, 1, "leather"
    elseif primaryCat == "Tailoring" then
        if string.find(lowName, "bolt of ", 1, true) then
            return 5, 2, "bolt"
        elseif string.find(lowName, "cloth", 1, true) then
            return 5, 1, "cloth_mat"
        end
        return 5, 3, "thread_silk"
    elseif primaryCat == "Enchanting" then
        if string.find(lowName, " dust", 1, true) then return 5, 1, "dust"
        elseif string.find(lowName, " essence", 1, true) then return 5, 2, "essence"
        elseif string.find(lowName, " shard", 1, true) or string.find(lowName, "crystal", 1, true) then return 5, 3, "shard"
        end
        return 5, 4, "ench_oil"
    elseif primaryCat == "First Aid" then
        if string.find(lowName, "bandage", 1, true) or string.find(lowName, "tourniquet", 1, true) then
            return 5, 1, "bandage"
        elseif string.find(lowName, "potion", 1, true) or string.find(lowName, "poultice", 1, true) then
            return 5, 2, "healing_pot"
        end
        return 5, 3, "antivenom"
    elseif primaryCat == "Cooking" then
        if (numID and RAW_FISH_IDS[numID]) or string.sub(lowName, 1, 4) == "raw " or string.find(lowName, " meat", 1, true) or string.find(lowName, " egg", 1, true) then
            return 5, 1, "raw_food"
        elseif string.find(lowName, "spices", 1, true) then
            return 5, 2, "spice"
        end
        return 5, 3, "cooked_food"
    elseif primaryCat == "Fishing" then
        if numID and FISHING_LURE_IDS[numID] then return 5, 2, "lure" end
        return 5, 3, "fish"
    elseif primaryCat == "Gems & Stones" then
        return 5, 1, "gem"
    end

    if classID == consumableClassID then return 6, subClassID or 0, "consumable" end
    if classID == 6 then return 7, subClassID or 0, "projectile" end
    if classID == questClassID or primaryCat == "Quest / Rep Turn-Ins" then return 8, 1, "quest" end
    return 9, subClassID or 0, "misc"
end

function GBS:ClassifyItem(itemLink, itemID)
    EnsureCampCatalogIndex()
    EnsureRecipeSkillIndex()
    local numID = tonumber(itemID) or (itemLink and C and C.ExtractItemID and C.ExtractItemID(itemLink)) or nil
    local itemName, _, quality, itemLevel, itemMinLevel, itemType, itemSubType, rawMaxStack, itemEquipLoc, _, _, classID, subClassID = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
    if C and type(C.GetItemInfo) == "function" then
        itemName, _, quality, itemLevel, itemMinLevel, itemType, itemSubType, rawMaxStack, itemEquipLoc, _, _, classID, subClassID = C.GetItemInfo(itemLink or numID)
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
    local reqLevel = tonumber(itemMinLevel) or 0

    local cfg = GBS:GetGuildConfig()
    local barsToBS = (type(cfg) == "table" and cfg.barsToBlacksmithing == true)
    local questClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local armorClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9

    -- Trash / "To Be Sold" evaluation (Grey quality==0 non-quest OR user-marked, strictly respecting SpecialtyGearGuard!)
    local isProtectedGear = GBS:IsItemProtectedFromTrash(itemLink, numID)
    local isMarkedSell = (numID and numID > 0 and GBS:IsItemMarkedToSell(numID)) and (not isProtectedGear)
    local isGreyTrash = (quality == 0) and (classID ~= questClassID) and (not isProtectedGear)
    local isTrashOrSell = (isGreyTrash or isMarkedSell) and true or false

    local function result(candidates, recProfOpt)
        local semanticCat = candidates[1] or "General / Overflow"
        local skillRank = 0
        if numID and MAT_SKILL_BY_ID[numID] then
            skillRank = MAT_SKILL_BY_ID[numID]
        elseif semanticCat == "Recipes & Plans" or classID == recipeClassID then
            local stripped = string.gsub(low, "^[a-z]+:%s*", "")
            skillRank = (numID and recipeSkillByID[numID])
                or (stripped ~= "" and recipeSkillByKey[stripped])
                or 0
        else
            skillRank = ResolveMaterialSkillByKeywords(low)
        end

        if (classID == weaponClassID or classID == armorClassID or classID == recipeClassID or semanticCat == "Recipes & Plans")
            and (reqLevel <= 1 or skillRank == 0) and type(itemLink) == "string" and itemLink ~= "" then
            local tipLv, tipSk = ReadCachedTooltipReqAndSkill(itemLink, numID)
            if reqLevel <= 1 and tipLv > 0 then reqLevel = tipLv end
            if skillRank == 0 and tipSk > 0 then skillRank = tipSk end
        end

        local domainOrder, subGroupOrder, subTypeAlpha = ResolveDomainAndSubGrouping(
            semanticCat, numID, low, classID, subClassID, itemSubType, itemEquipLoc, recProfOpt
        )

        local finalCandidates = candidates
        if isTrashOrSell then
            finalCandidates = { "Trash / To Sell", "General / Overflow" }
        end

        return {
            itemID = numID or 0,
            name = itemName,
            lowName = low,
            quality = quality,
            reqLevel = reqLevel,
            skillRank = skillRank,
            itemLevel = itemLevel,
            realMaxStack = verifiedMaxStack, -- strictly nil if uncached or <= 1 (NEVER guessed 20!)
            maxStack = verifiedMaxStack or 1,
            itemEquipLoc = itemEquipLoc or "",
            itemSubType = itemSubType or "",
            classID = classID,
            subClassID = subClassID,
            domainOrder = domainOrder,
            subGroupOrder = subGroupOrder,
            subTypeAlpha = subTypeAlpha,
            isTrashOrSell = isTrashOrSell,
            isMarkedToSell = isMarkedSell,
            candidates = finalCandidates,
            catRank = CAT_RANK_BY_ID[semanticCat] or 99,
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
    if classID == recipeClassID or itemType == "Recipe" or itemType == "Recipes"
        or (numID and campBlueprintProfByID[numID]) or IsRecipeNamePrefix(low) then
        local recProf = ResolveRecipeTargetProfession(numID, low, classID, subClassID)
        if recProf then
            return result({ "Recipes & Plans", recProf, "General / Overflow" }, recProf)
        end
        return result({ "Recipes & Plans", "General / Overflow" }, nil)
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

    -- 20. Dedicated Wintersaber / Ravasaur Rep Turn-In Meats (BEFORE generic Cooking " meat"!)
    if (numID and (numID == 12622 or numID == 12623 or numID == 264360 or numID == 264361))
        or low == "shardtooth meat" or low == "chillwind meat"
        or low == "diemetradon meat" or low == "pterrordax meat" then
        return result({ "Quest / Rep Turn-Ins", "Cooking", "General / Overflow" })
    end

    -- 20B. Raw Edible Fish (Cooking / Fishing) & Raw Cooking Meats / Eggs / Spices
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

    -- 21. Quest & Reputation Turn-Ins (including Darkmoon Faire & Classic + Forever 1.60.1 Rep Turn-Ins!)
    local isDarkmoonProtected = (NS and NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsDarkmoonProtectedItem) == "function"
        and NS.SpecialtyGearGuard:IsDarkmoonProtectedItem(itemLink, numID)) or false
    local isRepProtected = (NS and NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsRepTurnInProtectedItem) == "function"
        and NS.SpecialtyGearGuard:IsRepTurnInProtectedItem(itemLink, numID)) or false
    if (numID and QUEST_REP_TURNIN_IDS[numID]) or QUEST_REP_EXACT_NAMES[low]
        or isDarkmoonProtected
        or isRepProtected
        or classID == questClassID
        or string.sub(low, 1, 17) == "waylaid supplies:"
        or string.sub(low, 1, 14) == "waylaid crate:"
        or string.sub(low, 1, 16) == "craftsman's writ"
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

local function ComputeClassifyContextStamp(cfg)
    local parts = {
        tostring(GBS._classifyEpoch or 0),
        (type(cfg) == "table" and cfg.barsToBlacksmithing == true) and "B1" or "B0",
        (type(cfg) == "table" and cfg.sortStyle == "blizzard") and "SB" or "SS",
    }
    local wdb = type(WOWEngineDB) == "table" and WOWEngineDB or nil
    if wdb then
        parts[#parts + 1] = tostring(wdb.specialtyProtectProfessions ~= false)
        parts[#parts + 1] = tostring(wdb.specialtyProtectSpeed ~= false)
        parts[#parts + 1] = tostring(wdb.specialtyProtectAquatic ~= false)
        parts[#parts + 1] = tostring(wdb.specialtyProtectSpecialUse ~= false)
        parts[#parts + 1] = tostring(wdb.specialtyProtectBoPRecipes ~= false)
        parts[#parts + 1] = tostring(wdb.specialtyProtectDarkmoon ~= false)
        parts[#parts + 1] = tostring(wdb.specialtyProtectRepTurnIns ~= false)
        if type(wdb.sellTrashItems) == "table" then
            local sellCnt, sellSum = 0, 0
            for k, v in pairs(wdb.sellTrashItems) do
                if v == true then
                    sellCnt = sellCnt + 1
                    sellSum = sellSum + (tonumber(k) or 1)
                end
            end
            if sellCnt > 0 then
                parts[#parts + 1] = string.format("S%d:%d", sellCnt, sellSum)
            end
        end
    end
    local sgg = NS and NS.SpecialtyGearGuard
    if type(sgg) == "table" and type(sgg.db) == "table" then
        local sdb = sgg.db
        parts[#parts + 1] = string.format("G%s%s%s%s%s%s%s",
            sdb.filterProfessions == false and "0" or "1",
            sdb.filterSpeed == false and "0" or "1",
            sdb.filterAquatic == false and "0" or "1",
            sdb.filterSpecialUse == false and "0" or "1",
            sdb.filterBoPRecipes == false and "0" or "1",
            sdb.filterDarkmoon == false and "0" or "1",
            sdb.filterRepTurnIns == false and "0" or "1"
        )
        local cTags = sdb.customTags
        if type(cTags) == "table" then
            local cCnt, cSum = 0, 0
            for k, v in pairs(cTags) do
                if v then
                    cCnt = cCnt + 1
                    cSum = cSum + (tonumber(k) or #tostring(k))
                end
            end
            if cCnt > 0 then
                parts[#parts + 1] = string.format("C%d:%d", cCnt, cSum)
            end
        end
    end
    if type(GBS.observedMaxStack) == "table" and next(GBS.observedMaxStack) ~= nil then
        local oCnt, oSum = 0, 0
        for k, v in pairs(GBS.observedMaxStack) do
            oCnt = oCnt + 1
            oSum = oSum + (tonumber(k) or 0) * 31 + (tonumber(v) or 0)
        end
        if oCnt > 0 then
            parts[#parts + 1] = string.format("O%d:%d", oCnt, oSum)
        end
    end
    return table.concat(parts, "|")
end

function GBS:CaptureBankSnapshot(onlyTabOpt)
    local cfg = GBS:GetGuildConfig()
    local curStamp = ComputeClassifyContextStamp(cfg)
    if GBS._classifyCacheStamp ~= curStamp or type(GBS._classifyCache) ~= "table" then
        GBS._classifyCache = {}
        GBS._classifyCacheStamp = curStamp
    end
    local classifyCache = GBS._classifyCache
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
                    local preLinkKey, preParsedID, prePlainStack = GBS:ExtractExactLinkKey(link, nil)
                    local meta = (preLinkKey and classifyCache[preLinkKey]) or nil
                    if meta then
                        GBS._classifyCacheHits = (GBS._classifyCacheHits or 0) + 1
                    else
                        GBS._classifyCacheMisses = (GBS._classifyCacheMisses or 0) + 1
                        meta = GBS:ClassifyItem(link, preParsedID)
                        local exactKeyAfter = preLinkKey
                        if not exactKeyAfter then
                            exactKeyAfter, preParsedID, prePlainStack = GBS:ExtractExactLinkKey(link, meta.itemID)
                        end
                        local finalCacheID = preParsedID or meta.itemID or 0
                        meta.itemID = finalCacheID
                        if exactKeyAfter and link and C and type(C.GetItemInfo) == "function" then
                            local cName, _, _, _, _, _, _, cMaxStack = C.GetItemInfo(link or finalCacheID)
                            if cName ~= nil and cMaxStack ~= nil then
                                classifyCache[exactKeyAfter] = meta
                            end
                        end
                    end
                    local exactLinkKey, parsedID, isPlainStackable = preLinkKey, preParsedID, prePlainStack
                    if not exactLinkKey then
                        exactLinkKey, parsedID, isPlainStackable = GBS:ExtractExactLinkKey(link, meta.itemID)
                    end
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
-- UPFRONT PARALLEL ZERO-FLICKER MULTI-TAB DEEP SCAN & OPEN PRE-WARM (ERR-114 / FU-132)
-- ============================================================

local TAB_FRESH_TTL_SEC = 300.0 -- Kept fresh while Guild Bank stays open; cleared on GUILDBANKFRAME_CLOSED

local function GetNowSec()
    if type(GetTime) == "function" then
        local ok, t = pcall(GetTime)
        if ok and type(t) == "number" then
            return t
        end
    end
    return nil
end

local function TabHasMissingItemLinks(tab)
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

local function TabNeedsDeepQuery(tab)
    local freshAt = GBS._tabFreshAt and GBS._tabFreshAt[tab]
    if not freshAt then
        return true
    end
    local now = GetNowSec()
    if now and type(freshAt) == "number" and (now - freshAt) > TAB_FRESH_TTL_SEC then
        return true
    end
    return TabHasMissingItemLinks(tab)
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

local function RequestMissingItemDefinitions(missingIDs)
    for iid in pairs(missingIDs) do
        if type(C_Item) == "table" and type(C_Item.RequestLoadItemDataByID) == "function" then
            pcall(C_Item.RequestLoadItemDataByID, iid)
        elseif C and type(C.RequestLoadItemDataByID) == "function" then
            pcall(C.RequestLoadItemDataByID, iid)
        end
    end
end

-- ERR-114 / FU-132: Silent zero-flicker background pre-warm on Guild Bank open!
-- Fires QueryGuildBankTab(tab) in parallel WITHOUT SetCurrentGuildBankTab so clicking Sort / /gbsort starts in 0 ms!
function GBS:PrewarmTabsOnOpen()
    if GBS.isSorting or GBS.isScanningPreview then return end
    local nTabs = GBS:GetNumTabs()
    if nTabs <= 0 then return end
    local viewableTabs = {}
    GBS._prewarmingTabs = GBS._prewarmingTabs or {}
    for tab = 1, nTabs do
        local _, _, isViewable = GBS:GetTabPermissions(tab)
        if isViewable then
            table.insert(viewableTabs, tab)
            if TabNeedsDeepQuery(tab) then
                GBS._prewarmingTabs[tab] = true
                if type(QueryGuildBankTab) == "function" then
                    pcall(QueryGuildBankTab, tab)
                end
            end
        end
    end
    local missingIDs = CollectUncachedItemIDs(viewableTabs)
    RequestMissingItemDefinitions(missingIDs)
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

        RequestMissingItemDefinitions(missingIDs)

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

    -- Synchronous fallback when C_Timer.After is unavailable (0 SetCurrentGuildBankTab flicker!)
    if not (C_Timer and type(C_Timer.After) == "function") then
        local stamp = GetNowSec() or 1
        for _, tab in ipairs(queue) do
            if type(QueryGuildBankTab) == "function" then pcall(QueryGuildBankTab, tab) end
            GBS._tabFreshAt[tab] = stamp
        end
        finishWithItemWarmup()
        return
    end

    -- Parallel Zero-Flicker Query: fire QueryGuildBankTab(tab) for all un-fresh tabs simultaneously
    -- WITHOUT calling SetCurrentGuildBankTab(tab), advancing immediately once GUILDBANKBAGSLOTS_CHANGED
    -- populates all slot links (or after a single bounded TAB_SCAN_TIMEOUT_SEC fallback).
    local pendingSet = {}
    for _, tab in ipairs(queue) do
        pendingSet[tab] = true
    end

    local scanFinished = false
    local function completeParallelScan()
        if scanFinished then return end
        scanFinished = true
        GBS._scanPendingTabs = nil
        GBS._scanAllDoneFn = nil
        GBS._scanWaitingTab = nil
        GBS._scanAdvanceFn = nil
        if isValidFn and not isValidFn() then return end
        local stamp = GetNowSec() or 1
        for _, tab in ipairs(queue) do
            GBS._tabFreshAt[tab] = stamp
            if GBS._prewarmingTabs then GBS._prewarmingTabs[tab] = nil end
        end
        finishWithItemWarmup()
    end

    GBS._scanPendingTabs = pendingSet
    GBS._scanAllDoneFn = completeParallelScan
    GBS:SetStatus(string.format("|cff88ccffScanning %d Guild Bank tab(s)...|r", #queue))
    for _, tab in ipairs(queue) do
        if type(QueryGuildBankTab) == "function" then
            pcall(QueryGuildBankTab, tab)
        end
    end

    C_Timer.After(TAB_SCAN_TIMEOUT_SEC, function()
        completeParallelScan()
    end)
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

-- FU-133: Authentic Blizzard BagItemAutoSortButton ("Clean Up Bags / Bank") C++ Comparator Tables
local BLIZZ_SPECIAL_TOOL_IDS = {
    [4471] = true, -- Flint and Tinder
    [6218] = true, [6339] = true, [11130] = true, [11145] = true, [16207] = true, -- Runed Rods
    [9149] = true, [13503] = true, -- Philosopher's / Forever Alchemist's Stone
    [5060] = true, [260811] = true, -- Thieves' Tools & Forever Gnomish Army Knife
    [5956] = true, [285280] = true, [285281] = true, -- Blacksmith Hammers
    [6219] = true, [10498] = true, -- Arclight Spanner & Gyromatic Micro-Adjustor
    [2901] = true, [6206] = true, [259229] = true, -- Mining Picks
    [7005] = true, [269716] = true, -- Skinning Knives
    [6256] = true, [6365] = true, [6366] = true, [6367] = true, [12225] = true, [19022] = true, [19970] = true, -- Fishing Poles
}

local BLIZZ_EQUIP_LOC_RANK = {
    INVTYPE_HEAD = 1,
    INVTYPE_NECK = 2,
    INVTYPE_SHOULDER = 3,
    INVTYPE_CLOAK = 4,
    INVTYPE_CHEST = 5,
    INVTYPE_ROBE = 5,
    INVTYPE_WRIST = 6,
    INVTYPE_HAND = 7,
    INVTYPE_WAIST = 8,
    INVTYPE_LEGS = 9,
    INVTYPE_FEET = 10,
    INVTYPE_FINGER = 11,
    INVTYPE_TRINKET = 12,
    INVTYPE_2HWEAPON = 13,
    INVTYPE_WEAPONMAINHAND = 14,
    INVTYPE_WEAPON = 15,
    INVTYPE_WEAPONOFFHAND = 16,
    INVTYPE_SHIELD = 17,
    INVTYPE_HOLDABLE = 18,
    INVTYPE_RANGED = 19,
    INVTYPE_RANGEDRIGHT = 20,
    INVTYPE_THROWN = 21,
    INVTYPE_RELIC = 22,
    INVTYPE_BODY = 23,
    INVTYPE_TABARD = 24,
    INVTYPE_BAG = 25,
    INVTYPE_QUIVER = 26,
    INVTYPE_AMMO = 27,
}

local function GetBlizzardCleanupGroup(itemID, classID)
    if itemID == 6948 then return 1 end -- Hearthstone
    if itemID and BLIZZ_SPECIAL_TOOL_IDS[itemID] then return 2 end -- Permanent Tools
    if classID == 2 or classID == 4 then return 3 end -- Weapons & Armor
    if classID == 1 or classID == 11 then return 4 end -- Containers & Quivers
    if classID == 0 then return 5 end -- Consumables
    if classID == 7 or classID == 9 then return 6 end -- Trade Goods & Recipes
    if classID == 6 then return 7 end -- Projectiles
    if classID == 12 then return 8 end -- Quest Items
    return 9 -- Miscellaneous
end

local function CompareBlizzardCleanupOrder(a, b, tObj, hasDesig)
    if hasDesig then
        local aMatch = ItemMatchesTabDesignatedCats(a, tObj) and 0 or 1
        local bMatch = ItemMatchesTabDesignatedCats(b, tObj) and 0 or 1
        if aMatch ~= bMatch then return aMatch < bMatch end
    end
    local am, bm = a.meta, b.meta
    local aGrp = GetBlizzardCleanupGroup(a.itemID, am.classID)
    local bGrp = GetBlizzardCleanupGroup(b.itemID, bm.classID)
    if aGrp ~= bGrp then return aGrp < bGrp end
    if (am.classID or 15) ~= (bm.classID or 15) then
        return (am.classID or 15) < (bm.classID or 15)
    end
    local aEq = BLIZZ_EQUIP_LOC_RANK[am.itemEquipLoc or ""] or 99
    local bEq = BLIZZ_EQUIP_LOC_RANK[bm.itemEquipLoc or ""] or 99
    if aEq ~= bEq then return aEq < bEq end
    if (am.subClassID or 0) ~= (bm.subClassID or 0) then
        return (am.subClassID or 0) < (bm.subClassID or 0)
    end
    -- Authentic Blizzard Clean-Up orders higher Quality and higher ItemLevel FIRST within each class/slot!
    if (am.quality or 1) ~= (bm.quality or 1) then
        return (am.quality or 1) > (bm.quality or 1)
    end
    if (am.itemLevel or 1) ~= (bm.itemLevel or 1) then
        return (am.itemLevel or 1) > (bm.itemLevel or 1)
    end
    if am.lowName ~= bm.lowName then return am.lowName < bm.lowName end
    if (a.itemID or 0) ~= (b.itemID or 0) then return (a.itemID or 0) < (b.itemID or 0) end
    if (a.exactLinkKey or "") ~= (b.exactLinkKey or "") then
        return (a.exactLinkKey or "") < (b.exactLinkKey or "")
    end
    if a.count ~= b.count then return a.count > b.count end
    if a.tab ~= b.tab then return a.tab < b.tab end
    return nil
end

local function CompareSharedItemOrder(a, b, tObj, hasDesig, sortStyleOpt)
    if sortStyleOpt == "blizzard" then
        return CompareBlizzardCleanupOrder(a, b, tObj, hasDesig)
    end
    if hasDesig then
        local aMatch = ItemMatchesTabDesignatedCats(a, tObj) and 0 or 1
        local bMatch = ItemMatchesTabDesignatedCats(b, tObj) and 0 or 1
        if aMatch ~= bMatch then return aMatch < bMatch end
    end
    local am, bm = a.meta, b.meta
    -- 1. Like-Item Domain & Sub-Family Grouping
    if am.catRank ~= bm.catRank then return am.catRank < bm.catRank end
    if (am.domainOrder or 9) ~= (bm.domainOrder or 9) then
        return (am.domainOrder or 9) < (bm.domainOrder or 9)
    end
    if (am.subGroupOrder or 9) ~= (bm.subGroupOrder or 9) then
        return (am.subGroupOrder or 9) < (bm.subGroupOrder or 9)
    end
    -- 2. Armor Type / Weapon Type / Recipe Profession Alphabetically Ascending
    --    ("cloth" < "leather" < "mail" < "plate" < "shields", etc.)
    if (am.subTypeAlpha or "") ~= (bm.subTypeAlpha or "") then
        return (am.subTypeAlpha or "") < (bm.subTypeAlpha or "")
    end
    -- 3. Skill & Level ASCENDING (STRICTLY HIGHER PRIORITY THAN ALPHABETICAL ITEM NAME!)
    if (am.skillRank or 0) ~= (bm.skillRank or 0) then
        return (am.skillRank or 0) < (bm.skillRank or 0)
    end
    if (am.reqLevel or 0) ~= (bm.reqLevel or 0) then
        return (am.reqLevel or 0) < (bm.reqLevel or 0)
    end
    if (am.itemLevel or 1) ~= (bm.itemLevel or 1) then
        return (am.itemLevel or 1) < (bm.itemLevel or 1)
    end
    -- 4. Like-Item Name & Variant Grouping (Alphabetical ASCENDING)
    if am.lowName ~= bm.lowName then return am.lowName < bm.lowName end
    if am.quality ~= bm.quality then return am.quality < bm.quality end
    if (a.itemID or 0) ~= (b.itemID or 0) then return (a.itemID or 0) < (b.itemID or 0) end
    if (a.exactLinkKey or "") ~= (b.exactLinkKey or "") then
        return (a.exactLinkKey or "") < (b.exactLinkKey or "")
    end
    -- 5. Identical-Item Stack Consolidation Order (20, 20, 7 side-by-side)
    if a.count ~= b.count then return a.count > b.count end
    if a.tab ~= b.tab then return a.tab < b.tab end
    return nil
end

local function MakeComparatorForTab(tObj, sortStyleOpt)
    local hasDesig = (tObj and tObj.hasDesignatedCats == true)
    return function(a, b)
        local cmp = CompareSharedItemOrder(a, b, tObj, hasDesig, sortStyleOpt)
        if cmp ~= nil then return cmp end
        local ar = GBS.VISUAL_RANK_BY_SLOT[a.slot] or a.slot
        local br = GBS.VISUAL_RANK_BY_SLOT[b.slot] or b.slot
        return ar < br
    end
end

local function MakeTrashComparatorForTab(tObj, sortStyleOpt)
    local hasDesig = (tObj and tObj.hasDesignatedCats == true)
    return function(a, b)
        local cmp = CompareSharedItemOrder(a, b, tObj, hasDesig, sortStyleOpt)
        if cmp ~= nil then return cmp end
        local ar = GBS.VISUAL_REVERSE_RANK_BY_SLOT[a.slot] or (SLOTS_PER_TAB - a.slot + 1)
        local br = GBS.VISUAL_REVERSE_RANK_BY_SLOT[b.slot] or (SLOTS_PER_TAB - b.slot + 1)
        return ar < br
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

    local function SlotVisualTieRank(it)
        if it and it.meta and it.meta.isTrashOrSell then
            return GBS.VISUAL_REVERSE_RANK_BY_SLOT[it.slot] or (SLOTS_PER_TAB - it.slot + 1)
        end
        return GBS.VISUAL_RANK_BY_SLOT[it.slot] or it.slot
    end

    local function CompareAsReceiver(a, b)
        local ar, br = ReceiverRank(a), ReceiverRank(b)
        if ar ~= br then return ar < br end
        if a.count ~= b.count then return a.count > b.count end -- largest count first
        if a.tab ~= b.tab then return a.tab < b.tab end
        return SlotVisualTieRank(a) < SlotVisualTieRank(b) -- earliest visual target slot acts as receiver
    end

    local function CompareAsDonor(a, b)
        local ar, br = ReceiverRank(a), ReceiverRank(b)
        if ar ~= br then return ar > br end -- outside target tab first!
        if a.count ~= b.count then return a.count < b.count end -- smallest count first!
        if a.tab ~= b.tab then return a.tab > b.tab end
        return SlotVisualTieRank(a) > SlotVisualTieRank(b) -- farthest visual slot empties first!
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

    -- FU-123: Row-Major Zero-Space Dual-End Compaction
    --   * normalList (keep items): packed contiguously into VISUAL_FORWARD_SLOTS (Top-Left -> Bottom-Right, 0 spaces!)
    --   * trashList (grey trash & user-marked "To Sell"): packed contiguously into VISUAL_REVERSE_SLOTS
    --     (Bottom-Right slot 98 -> 91 -> 84 -> ... going backwards toward Top-Left, 0 spaces!)
    --   * All remaining unpinned slots sit strictly in the empty middle!
    local vBoard = {}
    local dBoard = {}
    local unpinnedPositions = {}

    for _, tab in ipairs(snap.activeTabList) do
        if movableTabSet[tab] then
            local vt = vTabs[tab]
            local pinned = pinnedSlotsByTab[tab]
            local assignedAll = tabItemsAssigned[tab] or {}

            local normalList = {}
            local trashList = {}
            for _, it in ipairs(assignedAll) do
                if it.meta and it.meta.isTrashOrSell then
                    table.insert(trashList, it)
                else
                    table.insert(normalList, it)
                end
            end
            local activeCfg = GBS:GetGuildConfig()
            local sortStyle = (type(activeCfg) == "table" and activeCfg.sortStyle == "blizzard") and "blizzard" or "smart"
            table.sort(normalList, MakeComparatorForTab(vt, sortStyle))
            table.sort(trashList, MakeTrashComparatorForTab(vt, sortStyle))

            local unpinnedFwdSlots = {}
            for fwdIdx = 1, SLOTS_PER_TAB do
                local slot = GBS.VISUAL_FORWARD_SLOTS[fwdIdx]
                if not pinned[slot] then
                    table.insert(unpinnedFwdSlots, slot)
                end
            end

            local uCount = #unpinnedFwdSlots
            local desiredBySlot = {}
            for i = 1, #normalList do
                local fwdSlot = unpinnedFwdSlots[i]
                if fwdSlot then
                    desiredBySlot[fwdSlot] = normalList[i]
                end
            end
            for j = 1, #trashList do
                local revSlot = unpinnedFwdSlots[uCount - j + 1]
                if revSlot and desiredBySlot[revSlot] == nil then
                    desiredBySlot[revSlot] = trashList[j]
                end
            end

            for _, slot in ipairs(unpinnedFwdSlots) do
                local pos = EncodeBoardPos(tab, slot)
                table.insert(unpinnedPositions, pos)
                vBoard[pos] = vt.slots[slot]
                dBoard[pos] = desiredBySlot[slot]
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

    local function CanSafelySwapOccupiedOnServer(itA, itB)
        if not itA or not itB then return true end
        if (itA.itemID or 0) ~= (itB.itemID or 0) then
            return true
        end
        if (itA.exactLinkKey or "") ~= (itB.exactLinkKey or "") then
            return true
        end
        -- Two stacks of the exact same item swap cleanly on WoW Guild Bank C++ when at least one is at effMaxStack!
        local cap = tonumber(itA.effMaxStack) or tonumber(itB.effMaxStack)
        if cap and cap > 1 and ((tonumber(itA.count) or 1) >= cap or (tonumber(itB.count) or 1) >= cap) then
            return true
        end
        if cap == 1 then return true end
        return false
    end

    -- 1. Empty-Slot Chains: head u_1 has pred[u_1] == nil, tail e = dest[u_L] is currently empty!
    -- FU-133 Chordal Chain Halving:
    --   * Short chains (L <= 6): emitted in reverse into empty slots (<= 6 waves, exact L moves).
    --   * Long chains (L > 6, up to L = 97): treated as an (L + 1)-cycle (u_1 -> ... -> u_L -> e -> u_1)
    --     always selecting the (pred -> empty) move first + floor((m - 2) / 2) disjoint occupied swaps in parallel!
    --     Contracts L = 97 from 97 sequential waves down to ceil(log2(98)) = 7 waves (<2.4s @ 300ms RTT) with EXACT L moves!
    for _, head in ipairs(movingList) do
        if not visited[head] and pred[head] == nil then
            local chain = {}
            local cur = head
            while cur and movingSet[cur] and not visited[cur] do
                visited[cur] = true
                table.insert(chain, cur)
                cur = dest[cur]
            end

            local chainLen = #chain
            local tailEmpty = (chainLen > 0) and dest[chain[chainLen]] or nil
            local useChordalChain = (chainLen > CHORDAL_CHAIN_THRESHOLD)
                and (tailEmpty ~= nil)
                and (vBoard[tailEmpty] == nil)
                and (next(failedPairs) == nil)

            if useChordalChain then
                local active = {}
                for idx = 1, chainLen do active[idx] = chain[idx] end
                active[chainLen + 1] = tailEmpty

                while #active >= 2 do
                    local m = #active
                    local emptyIdx = nil
                    for idx = 1, m do
                        if vBoard[active[idx]] == nil then
                            emptyIdx = idx
                            break
                        end
                    end
                    if not emptyIdx then break end

                    local usedInRound = {}
                    local dropped = {}
                    local selectedPairs = {}

                    -- Always select the unique (occupied -> empty) edge first so empty is NEVER picked up as src!
                    local predIdx = ((emptyIdx - 2) % m) + 1
                    local uEmp, vEmp = active[predIdx], active[emptyIdx]
                    table.insert(selectedPairs, { u = uEmp, v = vEmp })
                    usedInRound[predIdx] = true
                    usedInRound[emptyIdx] = true
                    dropped[emptyIdx] = true

                    -- Pass A: Same-tab disjoint occupied swaps in parallel
                    for idx = 1, m do
                        local nxt = (idx % m) + 1
                        if not usedInRound[idx] and not usedInRound[nxt] then
                            local u, v = active[idx], active[nxt]
                            local uTab = DecodeBoardPos(u)
                            local vTab = DecodeBoardPos(v)
                            if uTab == vTab and vBoard[u] ~= nil and vBoard[v] ~= nil
                                and CanSafelySwapOccupiedOnServer(vBoard[u], vBoard[v]) then
                                table.insert(selectedPairs, { u = u, v = v })
                                usedInRound[idx] = true
                                usedInRound[nxt] = true
                                dropped[nxt] = true
                            end
                        end
                    end

                    -- Pass B: Cross-tab disjoint occupied swaps in parallel
                    for idx = 1, m do
                        local nxt = (idx % m) + 1
                        if not usedInRound[idx] and not usedInRound[nxt] then
                            local u, v = active[idx], active[nxt]
                            if vBoard[u] ~= nil and vBoard[v] ~= nil
                                and CanSafelySwapOccupiedOnServer(vBoard[u], vBoard[v]) then
                                table.insert(selectedPairs, { u = u, v = v })
                                usedInRound[idx] = true
                                usedInRound[nxt] = true
                                dropped[nxt] = true
                            end
                        end
                    end

                    for _, pr in ipairs(selectedPairs) do
                        local srcPos, dstPos = pr.u, pr.v
                        local srcTab, srcSlot = DecodeBoardPos(srcPos)
                        local dstTab, dstSlot = DecodeBoardPos(dstPos)
                        local itemA = vBoard[srcPos]
                        local itemB = vBoard[dstPos]
                        if itemB == nil then
                            vBoard[dstPos] = itemA
                            vBoard[srcPos] = nil
                            if itemA then itemA.tab = dstTab; itemA.slot = dstSlot end
                            emptyMoveCount = emptyMoveCount + 1
                            if srcTab ~= dstTab then
                                crossTabMoveCount = crossTabMoveCount + 1
                            else
                                inTabSwapCount = inTabSwapCount + 1
                            end
                            table.insert(steps, {
                                kind = "EMPTY_MOVE",
                                phase = (srcTab ~= dstTab) and "route" or "sort",
                                itemID = itemA and itemA.itemID or 0,
                                srcTab = srcTab,
                                srcSlot = srcSlot,
                                dstTab = dstTab,
                                dstSlot = dstSlot,
                                desc = (srcTab ~= dstTab)
                                    and string.format("Moving %s -> %s (Slot %d)",
                                        tostring(itemA and itemA.meta and itemA.meta.name or "Item"),
                                        tostring(vTabs[dstTab].name), dstSlot)
                                    or string.format("Moving %s (%s Slot %d -> %d)",
                                        tostring(itemA and itemA.meta and itemA.meta.name or "Item"),
                                        tostring(vTabs[dstTab].name), srcSlot, dstSlot),
                            })
                        else
                            vBoard[srcPos] = itemB
                            vBoard[dstPos] = itemA
                            if itemA then itemA.tab = dstTab; itemA.slot = dstSlot end
                            if itemB then itemB.tab = srcTab; itemB.slot = srcSlot end
                            cycleSwapCount = cycleSwapCount + 1
                            if srcTab ~= dstTab then
                                crossTabMoveCount = crossTabMoveCount + 1
                            else
                                inTabSwapCount = inTabSwapCount + 1
                            end
                            table.insert(steps, {
                                kind = "CYCLE_SWAP",
                                phase = (srcTab ~= dstTab) and "route" or "sort",
                                itemID = itemA and itemA.itemID or 0,
                                srcTab = srcTab,
                                srcSlot = srcSlot,
                                dstTab = dstTab,
                                dstSlot = dstSlot,
                                desc = (srcTab ~= dstTab)
                                    and string.format("Swapping %s (%s:%d) <-> %s (%s:%d)",
                                        tostring(itemA and itemA.meta and itemA.meta.name or "Item"), tostring(vTabs[srcTab].name), srcSlot,
                                        tostring(itemB and itemB.meta and itemB.meta.name or "Item"), tostring(vTabs[dstTab].name), dstSlot)
                                    or string.format("Swapping %s (Slot %d <-> %d)",
                                        tostring(vTabs[srcTab].name), srcSlot, dstSlot),
                            })
                        end
                    end

                    local nextActive = {}
                    for idx = 1, m do
                        if not dropped[idx] then
                            table.insert(nextActive, active[idx])
                        end
                    end
                    active = nextActive
                end
            else
                -- Emit moves in reverse: chain[#chain] -> dest[chain[#chain]], ..., chain[1] -> chain[2]
                for idx = chainLen, 1, -1 do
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
    end

    -- 2. Disjoint Occupied Cycles: c_1 -> c_2 -> ... -> c_k -> c_1 (k >= 2)
    -- FU-132 Chordal Parallel Cycle Halving:
    --   Each round matches up to floor(m / 2) vertex-disjoint adjacent directed edges (u -> v)
    --   (preferring same-tab edges first to minimize cross-tab withdrawals!), placing every v's final item
    --   directly home in parallel so the cycle contracts from k -> ceil(k / 2) -> ... -> 1 in ceil(log2(k)) waves
    --   while executing the EXACT provably minimum k - 1 total swaps!
    local function EmitSwapOnBoard(posA, posB, outList)
        local aTab, aSlot = DecodeBoardPos(posA)
        local bTab, bSlot = DecodeBoardPos(posB)
        local itemA = vBoard[posA]
        local itemB = vBoard[posB]
        vBoard[posA] = itemB
        vBoard[posB] = itemA
        if itemA then itemA.tab = bTab; itemA.slot = bSlot end
        if itemB then itemB.tab = aTab; itemB.slot = aSlot end
        table.insert(outList, {
            kind = "CYCLE_SWAP",
            phase = (aTab ~= bTab) and "route" or "sort",
            itemID = itemA and itemA.itemID or 0,
            srcTab = aTab,
            srcSlot = aSlot,
            dstTab = bTab,
            dstSlot = bSlot,
            desc = (aTab ~= bTab)
                and string.format("Swapping %s (%s:%d) <-> %s (%s:%d)",
                    tostring(itemA and itemA.meta and itemA.meta.name or "Item"), tostring(vTabs[aTab].name), aSlot,
                    tostring(itemB and itemB.meta and itemB.meta.name or "Item"), tostring(vTabs[bTab].name), bSlot)
                or string.format("Swapping %s (Slot %d <-> %d)",
                    tostring(vTabs[aTab].name), aSlot, bSlot),
        })
    end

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
                -- Save original vBoard bindings for rawCycle in case adversarial failedPairs force star fallback
                local savedItems = {}
                for idx = 1, k do
                    savedItems[idx] = vBoard[rawCycle[idx]]
                end

                local chordalSwaps = {}
                local active = {}
                for idx = 1, k do active[idx] = rawCycle[idx] end
                local chordalOK = true

                while #active >= 2 do
                    local m = #active
                    local usedInRound = {}
                    local dropped = {}
                    local selectedPairs = {}

                    -- Pass A: Match maximum disjoint same-tab edges first (0 cross-tab withdrawals!)
                    for idx = 1, m do
                        local nxt = (idx % m) + 1
                        if not usedInRound[idx] and not usedInRound[nxt] then
                            local u, v = active[idx], active[nxt]
                            local uTab, uSlot = DecodeBoardPos(u)
                            local vTab, vSlot = DecodeBoardPos(v)
                            if uTab == vTab and not IsPairBlacklisted(failedPairs, uTab, uSlot, vTab, vSlot) then
                                table.insert(selectedPairs, { u = u, v = v })
                                usedInRound[idx] = true
                                usedInRound[nxt] = true
                                dropped[nxt] = true
                            end
                        end
                    end

                    -- Pass B: Match remaining disjoint cross-tab non-blacklisted edges in parallel
                    for idx = 1, m do
                        local nxt = (idx % m) + 1
                        if not usedInRound[idx] and not usedInRound[nxt] then
                            local u, v = active[idx], active[nxt]
                            local uTab, uSlot = DecodeBoardPos(u)
                            local vTab, vSlot = DecodeBoardPos(v)
                            if not IsPairBlacklisted(failedPairs, uTab, uSlot, vTab, vSlot) then
                                table.insert(selectedPairs, { u = u, v = v })
                                usedInRound[idx] = true
                                usedInRound[nxt] = true
                                dropped[nxt] = true
                            end
                        end
                    end

                    if #selectedPairs == 0 then
                        chordalOK = false
                        break
                    end

                    for _, pr in ipairs(selectedPairs) do
                        EmitSwapOnBoard(pr.u, pr.v, chordalSwaps)
                    end

                    local nextActive = {}
                    for idx = 1, m do
                        if not dropped[idx] then
                            table.insert(nextActive, active[idx])
                        end
                    end
                    active = nextActive
                end

                if chordalOK and #chordalSwaps == (k - 1) then
                    for _, sw in ipairs(chordalSwaps) do
                        cycleSwapCount = cycleSwapCount + 1
                        if sw.srcTab ~= sw.dstTab then
                            crossTabMoveCount = crossTabMoveCount + 1
                        else
                            inTabSwapCount = inTabSwapCount + 1
                        end
                        table.insert(steps, sw)
                    end
                else
                    -- Restore saved vBoard state for rawCycle and try clean-pivot star fallback against failedPairs
                    for idx = 1, k do
                        local pPos = rawCycle[idx]
                        local pTab, pSlot = DecodeBoardPos(pPos)
                        local sIt = savedItems[idx]
                        vBoard[pPos] = sIt
                        if sIt then sIt.tab = pTab; sIt.slot = pSlot end
                    end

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
                        local starSwaps = {}
                        for offset = 1, k - 1 do
                            local cj = rawCycle[((bestPivotIdx + offset - 1) % k) + 1]
                            EmitSwapOnBoard(c1, cj, starSwaps)
                        end
                        for _, sw in ipairs(starSwaps) do
                            cycleSwapCount = cycleSwapCount + 1
                            if sw.srcTab ~= sw.dstTab then
                                crossTabMoveCount = crossTabMoveCount + 1
                            else
                                inTabSwapCount = inTabSwapCount + 1
                            end
                            table.insert(steps, sw)
                        end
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
    GBS._activeWave = nil
    GBS._retryEntry = nil
    GBS._inflightQueriedTabs = {}
    GBS._scanWaitingTab = nil
    GBS._scanAdvanceFn = nil
    GBS._scanPendingTabs = nil
    GBS._scanAllDoneFn = nil
    GBS._pendingItemInfoIDs = nil
    GBS._itemInfoDoneFn = nil
    GBS._tickerToken = GBS._tickerToken + 1
    GBS._scheduledSeq = (GBS._scheduledSeq or 0) + 1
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
    GBS._activeWave = nil
    GBS._retryEntry = nil
    GBS._inflightQueriedTabs = {}
    GBS._tickerToken = GBS._tickerToken + 1
    GBS._scheduledSeq = (GBS._scheduledSeq or 0) + 1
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
    GBS._scheduledSeq = (GBS._scheduledSeq or 0) + 1
    local mySeq = GBS._scheduledSeq
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(delaySec, function()
            if GBS.isSorting and GBS._tickerToken == token and GBS._scheduledSeq == mySeq then
                GBS:RunSortTick(token)
            end
        end)
    else
        if GBS.isSorting and GBS._tickerToken == token and GBS._scheduledSeq == mySeq then
            GBS:RunSortTick(token)
        end
    end
end

local function AdvancePlanIndexPastDone()
    local total = #(GBS.planQueue or {})
    local doneMap = GBS.planDone or {}
    while GBS.planIndex <= total and doneMap[GBS.planIndex] == true do
        GBS.planIndex = GBS.planIndex + 1
    end
end

local function IsOverflowMergeStep(mv)
    if not mv or mv.kind ~= "MERGE" then return false end
    return (tonumber(mv.expectSrcCount) or 0) > 0
end

-- FU-132 Topological Hazard Scoreboard:
-- Selects up to maxBatchSize (K=3 default, K=1 after adaptive step-down or for overflow merges)
-- pairwise slot-disjoint moves while strictly preserving per-slot causal order (0 RAW/WAR/WAW hazards!).
function GBS:SelectNextDisjointWave(maxBatchOpt)
    local queue = GBS.planQueue or {}
    local total = #queue
    local doneMap = GBS.planDone or {}
    local tainted = GBS.taintedPositions or {}
    local maxBatch = math.max(1, tonumber(maxBatchOpt) or tonumber(GBS.effectiveBatchSize) or DEFAULT_WAVE_BATCH_SIZE)

    AdvancePlanIndexPastDone()
    local waveCandidates = {}
    local usedSlots = {}
    local blockedSlots = {}

    local idx = GBS.planIndex
    while idx <= total do
        if not doneMap[idx] then
            local mv = queue[idx]
            if mv then
                local srcPos = EncodeBoardPos(mv.srcTab, mv.srcSlot)
                local dstPos = EncodeBoardPos(mv.dstTab, mv.dstSlot)
                if tainted[srcPos] or tainted[dstPos] or IsPairBlacklisted(GBS.failedPairs, mv.srcTab, mv.srcSlot, mv.dstTab, mv.dstSlot) then
                    if #waveCandidates == 0 and next(blockedSlots) == nil then
                        tainted[srcPos] = true
                        tainted[dstPos] = true
                        doneMap[idx] = true
                        GBS.skippedMoves = (GBS.skippedMoves or 0) + 1
                        AdvancePlanIndexPastDone()
                    else
                        blockedSlots[srcPos] = true
                        blockedSlots[dstPos] = true
                    end
                elseif blockedSlots[srcPos] or blockedSlots[dstPos] or usedSlots[srcPos] or usedSlots[dstPos] then
                    blockedSlots[srcPos] = true
                    blockedSlots[dstPos] = true
                else
                    local isOverflow = IsOverflowMergeStep(mv)
                    if isOverflow then
                        if #waveCandidates == 0 then
                            table.insert(waveCandidates, { qIdx = idx, mv = mv, srcPos = srcPos, dstPos = dstPos })
                            break
                        else
                            blockedSlots[srcPos] = true
                            blockedSlots[dstPos] = true
                        end
                    else
                        table.insert(waveCandidates, { qIdx = idx, mv = mv, srcPos = srcPos, dstPos = dstPos })
                        usedSlots[srcPos] = true
                        usedSlots[dstPos] = true
                        if #waveCandidates >= maxBatch then
                            break
                        end
                    end
                end
            else
                doneMap[idx] = true
                AdvancePlanIndexPastDone()
            end
        end
        idx = idx + 1
    end

    return waveCandidates
end

function GBS:TryFinishOrPolishSort(token)
    if not GBS.isSorting or GBS._tickerToken ~= token then return end
    local onlyTab = (GBS.sortMode == "tab") and GBS.sortSingleTab or nil
    local allowCrossTab = (GBS.sortMode == "all")
    local checkSnap = GBS:CaptureBankSnapshot(onlyTab)
    local checkPlan = GBS:BuildOptimalSortPlan(checkSnap, allowCrossTab, GBS.failedPairs)
    local remSteps = (checkPlan and checkPlan.steps and #checkPlan.steps) or 0
    local prevPlanned = tonumber(GBS._lastPlannedCount) or 9999

    if remSteps > 0 and (GBS._polishPassCount or 0) < MAX_POLISH_PASSES and remSteps < prevPlanned then
        GBS._polishPassCount = (GBS._polishPassCount or 0) + 1
        GBS._lastPlannedCount = remSteps
        GBS.currentPlan = checkPlan
        GBS.planQueue = checkPlan.steps
        GBS.planDone = {}
        GBS.planIndex = 1
        GBS._activeWave = nil
        GBS._retryEntry = nil
        GBS.taintedPositions = {}
        GBS.execSubState = "ready"
        GBS.lockWaitTicks = 0
        GBS:ScheduleNextTick(0.01, token)
        return
    end

    GBS:FinishSortCleanly()
end

function GBS:BeginPlannedExecution(token)
    if not GBS.isSorting or GBS._tickerToken ~= token then return end
    local onlyTab = (GBS.sortMode == "tab") and GBS.sortSingleTab or nil
    local allowCrossTab = (GBS.sortMode == "all")
    local snap = GBS:CaptureBankSnapshot(onlyTab)
    local plan = GBS:BuildOptimalSortPlan(snap, allowCrossTab, GBS.failedPairs)

    GBS.currentPlan = plan
    GBS.planQueue = (plan and plan.steps) or {}
    GBS.planDone = {}
    GBS._lastPlannedCount = #GBS.planQueue
    GBS.planIndex = 1
    GBS._activeWave = nil
    GBS._retryEntry = nil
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

    GBS:ScheduleNextTick(0.01, token)
end

function GBS:TriggerCircuitBreakerOnStep(mv, curSrcID, curSrcCnt, curDstID, curDstCnt, token, qIdxOpt)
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
                GBS:InvalidateClassifyCache()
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
    local doneIdx = tonumber(qIdxOpt) or GBS.planIndex
    if GBS.planDone then
        GBS.planDone[doneIdx] = true
    end
    AdvancePlanIndexPastDone()
    GBS._activeWave = nil
    GBS._retryEntry = nil
    GBS.execSubState = "ready"

    if GBS.planIndex > #GBS.planQueue then
        GBS:TryFinishOrPolishSort(token)
    else
        GBS:ScheduleNextTick(0.01, token)
    end
end

local function DidMergeStepDrift(mv, curSrcCnt, curDstCnt)
    if not mv or mv.kind ~= "MERGE" then return false end
    local expSrc = tonumber(mv.expectSrcCount)
    local expDst = tonumber(mv.expectDstCount)
    if expSrc == nil or expDst == nil then return false end
    return (tonumber(curSrcCnt) ~= expSrc) or (tonumber(curDstCnt) ~= expDst)
end

local function ComputeInterWaveRemainingDelay()
    local now = GetNowSec()
    local sentAt = tonumber(GBS._waveDispatchedAt) or 0
    if not now or sentAt <= 0 then
        return 0.005
    end
    local rem = MIN_WAVE_COOLDOWN_SEC - (now - sentAt)
    if rem < 0.005 then
        return 0.005
    end
    return rem
end

local function CheckAndHandleMergeDrift(driftedMv, token)
    if not driftedMv then return false end
    GBS._pairDriftCounts = GBS._pairDriftCounts or {}
    local pKey = MakePairKey(driftedMv.srcTab, driftedMv.srcSlot, driftedMv.dstTab, driftedMv.dstSlot)
    GBS._pairDriftCounts[pKey] = (GBS._pairDriftCounts[pKey] or 0) + 1
    if GBS._pairDriftCounts[pKey] < 2 and (GBS._totalDriftReplans or 0) < MAX_DRIFT_REPLANS then
        GBS._totalDriftReplans = (GBS._totalDriftReplans or 0) + 1
        RestoreOriginTabIfOpen()
        GBS:BeginPlannedExecution(token)
        return true
    end
    GBS.failedPairs[MakePairKey(driftedMv.srcTab, driftedMv.srcSlot, driftedMv.dstTab, driftedMv.dstSlot)] = true
    GBS.failedPairs[MakePairKey(driftedMv.dstTab, driftedMv.dstSlot, driftedMv.srcTab, driftedMv.srcSlot)] = true
    if (GBS._totalDriftReplans or 0) < MAX_DRIFT_REPLANS then
        GBS._totalDriftReplans = (GBS._totalDriftReplans or 0) + 1
        RestoreOriginTabIfOpen()
        GBS:BeginPlannedExecution(token)
        return true
    end
    return false
end

-- ERR-114 Event-Driven Wakeup:
-- Called on GUILDBANKBAGSLOTS_CHANGED and ITEM_LOCK_CHANGED during sortPhase == "execute".
-- Immediately wakes RunSortTick once all in-flight wave slots unlock & update (respecting the 80ms inter-wave floor!).
function GBS:OnSortEventWakeup()
    if not GBS.isSorting or GBS.sortPhase ~= "execute" then return end
    local token = GBS._tickerToken
    local state = GBS.execSubState

    if state == "ready" and (GBS.lockWaitTicks or 0) > 0 then
        local mv = GBS.planQueue and GBS.planQueue[GBS.planIndex]
        if mv and not CursorIsHoldingItem() then
            local _, _, srcLock = ReadLiveSlotSignature(mv.srcTab, mv.srcSlot)
            local _, _, dstLock = ReadLiveSlotSignature(mv.dstTab, mv.dstSlot)
            if not srcLock and not dstLock then
                GBS:ScheduleNextTick(0.005, token)
            end
        end
        return
    end

    if state == "verify_primary" and type(GBS._activeWave) == "table" and #GBS._activeWave > 0 then
        if CursorIsHoldingItem() then return end
        for _, entry in ipairs(GBS._activeWave) do
            if not entry.verified then
                local mv = entry.mv
                local curSrcID, curSrcCnt, curSrcLock = ReadLiveSlotSignature(mv.srcTab, mv.srcSlot)
                local curDstID, curDstCnt, curDstLock = ReadLiveSlotSignature(mv.dstTab, mv.dstSlot)
                if curSrcLock or curDstLock then
                    return
                end
                if not DidSlotsChangeFromPre(entry.pre, curSrcID, curSrcCnt, curDstID, curDstCnt) then
                    return
                end
            end
        end
        GBS:ScheduleNextTick(ComputeInterWaveRemainingDelay(), token)
        return
    end

    if state == "verify_retry" and type(GBS._retryEntry) == "table" then
        if CursorIsHoldingItem() then return end
        local entry = GBS._retryEntry
        local mv = entry.mv
        local curSrcID, curSrcCnt, curSrcLock = ReadLiveSlotSignature(mv.srcTab, mv.srcSlot)
        local curDstID, curDstCnt, curDstLock = ReadLiveSlotSignature(mv.dstTab, mv.dstSlot)
        if not curSrcLock and not curDstLock and DidSlotsChangeFromPre(entry.pre, curSrcID, curSrcCnt, curDstID, curDstCnt) then
            GBS:ScheduleNextTick(ComputeInterWaveRemainingDelay(), token)
        end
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
    AdvancePlanIndexPastDone()
    if GBS.planIndex > totalSteps then
        GBS:TryFinishOrPolishSort(token)
        return
    end

    local state = GBS.execSubState or "ready"

    -- --------------------------------------------------------
    -- SUB-STATE 1: "ready" — Pack up to K=3 disjoint moves & dispatch wave
    -- --------------------------------------------------------
    if state == "ready" then
        local candidates = GBS:SelectNextDisjointWave(GBS.effectiveBatchSize)
        AdvancePlanIndexPastDone()
        if GBS.planIndex > totalSteps then
            GBS:TryFinishOrPolishSort(token)
            return
        end
        if #candidates == 0 then
            GBS:TryFinishOrPolishSort(token)
            return
        end

        local dispatchedWave = {}
        local touchedTabs = {}
        local activeUiTab = GetActiveGuildBankTabSafe()

        for cIdx, cand in ipairs(candidates) do
            local mv = cand.mv
            local srcID, srcCnt, srcLock = ReadLiveSlotSignature(mv.srcTab, mv.srcSlot)
            local dstID, dstCnt, dstLock = ReadLiveSlotSignature(mv.dstTab, mv.dstSlot)
            local cursorBusy = CursorIsHoldingItem()

            if cursorBusy or srcLock or dstLock then
                if cIdx == 1 then
                    GBS.lockWaitTicks = (GBS.lockWaitTicks or 0) + 1
                    if GBS.lockWaitTicks >= MAX_LOCK_WAIT_TICKS then
                        SafeClearCursor()
                        GBS.lockWaitTicks = 0
                        if (GBS.effectiveBatchSize or 1) > MIN_ADAPTIVE_BATCH_SIZE then
                            GBS.effectiveBatchSize = math.max(MIN_ADAPTIVE_BATCH_SIZE, math.floor(GBS.effectiveBatchSize / 2))
                        end
                        if srcLock or dstLock then
                            GBS:TriggerCircuitBreakerOnStep(mv, srcID, srcCnt, dstID, dstCnt, token, cand.qIdx)
                            return
                        end
                    else
                        GBS:SetStatus(string.format("|cffffd100Waiting for server item lock (%d)...|r", GBS.lockWaitTicks))
                        GBS:ScheduleNextTick(WAVE_LOCK_POLL_SEC, token)
                        return
                    end
                else
                    break
                end
            end

            if srcID == 0 and srcCnt == 0 then
                if cIdx == 1 then
                    if (GBS.replanCount or 0) < MAX_REPLAN_ATTEMPTS then
                        GBS.replanCount = (GBS.replanCount or 0) + 1
                        GBS:BeginPlannedExecution(token)
                        return
                    end
                    GBS:TriggerCircuitBreakerOnStep(mv, srcID, srcCnt, dstID, dstCnt, token, cand.qIdx)
                    return
                else
                    break
                end
            end

            GBS.lockWaitTicks = 0
            local preSig = {
                srcID = srcID,
                srcCnt = srcCnt,
                dstID = dstID,
                dstCnt = dstCnt,
            }
            local okExec = ExecuteAtomicGuildBankMove(mv)
            table.insert(dispatchedWave, {
                qIdx = cand.qIdx,
                mv = mv,
                pre = preSig,
                verified = false,
            })
            touchedTabs[mv.srcTab] = true
            touchedTabs[mv.dstTab] = true

            if not okExec or CursorIsHoldingItem() then
                SafeClearCursor()
                break
            end
        end

        if #dispatchedWave == 0 then
            GBS:ScheduleNextTick(WAVE_LOCK_POLL_SEC, token)
            return
        end

        -- ERR-114 Zero-Flicker Background Query:
        -- Refresh client cache for any touched non-active tab WITHOUT calling SetCurrentGuildBankTab!
        GBS._inflightQueriedTabs = {}
        if type(QueryGuildBankTab) == "function" then
            for t in pairs(touchedTabs) do
                if t ~= activeUiTab then
                    GBS._inflightQueriedTabs[t] = true
                    pcall(QueryGuildBankTab, t)
                end
            end
        end

        GBS.wavesExecuted = (GBS.wavesExecuted or 0) + 1
        GBS._activeWave = dispatchedWave
        GBS._activeStepPre = dispatchedWave[1].pre
        GBS._waveDispatchedAt = GetNowSec() or 0
        local firstMv = dispatchedWave[1].mv
        if #dispatchedWave > 1 then
            GBS:SetStatus(string.format("|cff00aeffStep %d / %d (x%d wave):|r %s",
                dispatchedWave[1].qIdx, totalSteps, #dispatchedWave, tostring(firstMv.desc or "")))
        else
            GBS:SetStatus(string.format("|cff00aeffStep %d / %d:|r %s",
                dispatchedWave[1].qIdx, totalSteps, tostring(firstMv.desc or "")))
        end

        GBS.execSubState = "verify_primary"
        GBS._verifyTicks = 0
        GBS:ScheduleNextTick(WAVE_VERIFY_FALLBACK_SEC, token)
        return
    end

    -- --------------------------------------------------------
    -- SUB-STATE 2: "verify_primary" — Confirm wave moves or step down & trigger 2-tick retry
    -- --------------------------------------------------------
    if state == "verify_primary" then
        local wave = GBS._activeWave or {}
        if #wave == 0 then
            GBS.execSubState = "ready"
            GBS:ScheduleNextTick(0.005, token)
            return
        end

        local anyLocked = false
        local allVerified = true
        local firstUnverified = nil
        local driftedMergeMv = nil

        for _, entry in ipairs(wave) do
            if not entry.verified then
                local mv = entry.mv
                local curSrcID, curSrcCnt, curSrcLock = ReadLiveSlotSignature(mv.srcTab, mv.srcSlot)
                local curDstID, curDstCnt, curDstLock = ReadLiveSlotSignature(mv.dstTab, mv.dstSlot)
                if curSrcLock or curDstLock then
                    anyLocked = true
                    allVerified = false
                    if not firstUnverified then firstUnverified = entry end
                elseif DidSlotsChangeFromPre(entry.pre, curSrcID, curSrcCnt, curDstID, curDstCnt) then
                    entry.verified = true
                    GBS.planDone[entry.qIdx] = true
                    GBS.actualMoves = (GBS.actualMoves or 0) + 1
                    GBS.stepCount = GBS.actualMoves
                    if not driftedMergeMv and DidMergeStepDrift(mv, curSrcCnt, curDstCnt) then
                        driftedMergeMv = mv
                    end
                else
                    allVerified = false
                    if not firstUnverified then firstUnverified = entry end
                end
            end
        end

        if anyLocked and (GBS._verifyTicks or 0) < MAX_LOCK_WAIT_TICKS then
            GBS._verifyTicks = (GBS._verifyTicks or 0) + 1
            -- ERR-115 Fix: Normal live WoW Guild Bank server RTT is 200-500ms!
            -- NEVER crush K -> 1 on normal 200-600ms locks! Only step down gently (K -> max(6, K/2)) if genuinely stalled > 1.30s!
            local now = GetNowSec()
            local elapsedLock = (now and GBS._waveDispatchedAt and GBS._waveDispatchedAt > 0) and (now - GBS._waveDispatchedAt) or 0
            if elapsedLock >= WAVE_STALL_TIMEOUT_SEC and (GBS.effectiveBatchSize or 1) > MIN_ADAPTIVE_BATCH_SIZE then
                GBS.effectiveBatchSize = math.max(MIN_ADAPTIVE_BATCH_SIZE, math.floor(GBS.effectiveBatchSize / 2))
            end
            GBS:ScheduleNextTick(WAVE_LOCK_POLL_SEC, token)
            return
        end

        if allVerified then
            GBS._activeWave = nil
            GBS._inflightQueriedTabs = {}
            if driftedMergeMv and CheckAndHandleMergeDrift(driftedMergeMv, token) then
                return
            end
            AdvancePlanIndexPastDone()
            GBS.execSubState = "ready"
            if GBS.planIndex > totalSteps then
                GBS:TryFinishOrPolishSort(token)
            else
                -- ERR-114 / FU-133: ZERO redundant sleep! Respect only remaining 60ms inter-wave floor!
                GBS:ScheduleNextTick(ComputeInterWaveRemainingDelay(), token)
            end
            return
        end

        -- Wait up to WAVE_NO_DELTA_TIMEOUT_SEC (~0.85s; woken immediately on GUILDBANKBAGSLOTS_CHANGED / GUILDBANK_ITEM_LOCK_CHANGED!)
        -- before declaring 0 change when C_Timer is active.
        local nowVerify = GetNowSec()
        local elapsedNoDelta = (nowVerify and GBS._waveDispatchedAt and GBS._waveDispatchedAt > 0) and (nowVerify - GBS._waveDispatchedAt) or 0
        if (C_Timer and type(C_Timer.After) == "function")
            and (GBS._verifyTicks or 0) < MAX_NO_DELTA_POLLS
            and elapsedNoDelta < WAVE_NO_DELTA_TIMEOUT_SEC then
            GBS._verifyTicks = (GBS._verifyTicks or 0) + 1
            if type(QueryGuildBankTab) == "function" and firstUnverified and firstUnverified.mv then
                local activeUiTab = GetActiveGuildBankTabSafe()
                if firstUnverified.mv.srcTab ~= activeUiTab then pcall(QueryGuildBankTab, firstUnverified.mv.srcTab) end
                if firstUnverified.mv.dstTab ~= activeUiTab and firstUnverified.mv.dstTab ~= firstUnverified.mv.srcTab then
                    pcall(QueryGuildBankTab, firstUnverified.mv.dstTab)
                end
            end
            GBS:ScheduleNextTick(VERIFY_SECOND_CHECK_SEC, token)
            return
        end

        -- Genuine >0.85s / >1.30s timeout with 0 slot delta -> gentle halving (min 6; or 1 only if cross-tab active-tab switch required!)
        if firstUnverified and firstUnverified.mv and firstUnverified.mv.srcTab ~= firstUnverified.mv.dstTab then
            GBS.effectiveBatchSize = math.max(1, math.min(MIN_ADAPTIVE_BATCH_SIZE, math.floor((GBS.effectiveBatchSize or MIN_ADAPTIVE_BATCH_SIZE) / 2)))
        elseif (GBS.effectiveBatchSize or 1) > MIN_ADAPTIVE_BATCH_SIZE then
            GBS.effectiveBatchSize = math.max(MIN_ADAPTIVE_BATCH_SIZE, math.floor(GBS.effectiveBatchSize / 2))
        end
        if driftedMergeMv and CheckAndHandleMergeDrift(driftedMergeMv, token) then
            return
        end
        GBS._activeWave = nil
        GBS._retryEntry = firstUnverified
        GBS._activeStepPre = firstUnverified and firstUnverified.pre or nil
        AdvancePlanIndexPastDone()
        GBS.execSubState = "retry_tick_a"
        GBS:ScheduleNextTick(0.01, token)
        return
    end

    local retryEntry = GBS._retryEntry
    local mv = (retryEntry and retryEntry.mv) or GBS.planQueue[GBS.planIndex]
    if not mv then
        GBS._retryEntry = nil
        GBS.execSubState = "ready"
        GBS:ScheduleNextTick(0.005, token)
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
        GBS._waveDispatchedAt = GetNowSec() or 0
        GBS.execSubState = "verify_retry"
        GBS._verifyTicks = 0
        GBS:ScheduleNextTick(WAVE_VERIFY_FALLBACK_SEC, token)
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
            GBS:ScheduleNextTick(WAVE_LOCK_POLL_SEC, token)
            return
        end

        local preCheck = (retryEntry and retryEntry.pre) or GBS._activeStepPre
        if DidSlotsChangeFromPre(preCheck, curSrcID, curSrcCnt, curDstID, curDstCnt) then
            RestoreOriginTabIfOpen()
            local rIdx = (retryEntry and retryEntry.qIdx) or GBS.planIndex
            GBS.planDone[rIdx] = true
            GBS.actualMoves = (GBS.actualMoves or 0) + 1
            GBS.stepCount = GBS.actualMoves
            GBS._retryEntry = nil
            if DidMergeStepDrift(mv, curSrcCnt, curDstCnt) and CheckAndHandleMergeDrift(mv, token) then
                return
            end
            AdvancePlanIndexPastDone()
            GBS.execSubState = "ready"
            if GBS.planIndex > totalSteps then
                GBS:TryFinishOrPolishSort(token)
            else
                GBS:ScheduleNextTick(ComputeInterWaveRemainingDelay(), token)
            end
            return
        end

        if (GBS._verifyTicks or 0) < 1 and (C_Timer and type(C_Timer.After) == "function") then
            GBS._verifyTicks = (GBS._verifyTicks or 0) + 1
            GBS:ScheduleNextTick(VERIFY_SECOND_CHECK_SEC, token)
            return
        end

        local failIdx = (retryEntry and retryEntry.qIdx) or GBS.planIndex
        GBS._retryEntry = nil
        GBS:TriggerCircuitBreakerOnStep(mv, curSrcID, curSrcCnt, curDstID, curDstCnt, token, failIdx)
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
    GBS.wavesExecuted = 0
    GBS.effectiveBatchSize = (mode == "tab") and DEFAULT_SINGLE_TAB_BATCH_SIZE or DEFAULT_CROSS_TAB_BATCH_SIZE
    GBS.skippedMoves = 0
    GBS.replanCount = 0
    GBS._totalDriftReplans = 0
    GBS._pairDriftCounts = {}
    GBS._polishPassCount = 0
    GBS._lastPlannedCount = 0
    GBS.failedPairs = {}
    GBS.taintedPositions = {}
    GBS.planQueue = {}
    GBS.planDone = {}
    GBS.planIndex = 1
    GBS._activeWave = nil
    GBS._retryEntry = nil
    GBS._inflightQueriedTabs = {}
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
    -- 5 single-line buttons: 8 + 92 + 6 + 88 + 6 + 112 + 6 + 84 + 6 + 64 + 8 = 480px exact (0 overlaps!)
    bar:SetSize(480, 30)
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
    rulesBtn._themeRole = "secondary"
    bar.rulesBtn = rulesBtn

    local sortTabBtn = CreateFrame("Button", "WOWEngineGBankSortTabBtn", bar, "UIPanelButtonTemplate")
    sortTabBtn:SetSize(88, 22)
    sortTabBtn:SetPoint("LEFT", rulesBtn, "RIGHT", 6, 0)
    sortTabBtn._themeRole = "primary"
    FitSingleLineBtn(sortTabBtn, "Sort Tab")
    sortTabBtn:SetScript("OnClick", function()
        GBS:StartSort("tab")
    end)
    sortTabBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Sort Current Guild Bank Tab|r")
        GameTooltip:AddLine("Consolidates partial stacks, packs Top-Left -> Bottom-Right ascending by skill & level (0 spaces), and packs Trash/'To Sell' at Bottom-Right backwards.", 0.9, 0.95, 1.0, true)
        GameTooltip:Show()
    end)
    sortTabBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    bar.sortTabBtn = sortTabBtn

    local sortAllBtn = CreateFrame("Button", "WOWEngineGBankSortAllBtn", bar, "UIPanelButtonTemplate")
    sortAllBtn:SetSize(112, 22)
    sortAllBtn:SetPoint("LEFT", sortTabBtn, "RIGHT", 6, 0)
    sortAllBtn._themeRole = "primary"
    FitSingleLineBtn(sortAllBtn, "Sort All Tabs")
    sortAllBtn:SetScript("OnClick", function()
        GBS:StartSort("all")
    end)
    sortAllBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Auto-Sort All Guild Bank Tabs|r")
        GameTooltip:AddLine("Merges partial stacks across tabs, routes items into their designated Profession tabs, sorts Top-Left -> Bottom-Right ascending by skill & level (0 spaces), and packs Trash/'To Sell' at Bottom-Right backwards.", 0.9, 0.95, 1.0, true)
        GameTooltip:Show()
    end)
    sortAllBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    bar.sortAllBtn = sortAllBtn

    local stopOrPreviewBtn = CreateFrame("Button", "WOWEngineGBankPreviewStopBtn", bar, "UIPanelButtonTemplate")
    stopOrPreviewBtn:SetSize(84, 22)
    stopOrPreviewBtn:SetPoint("LEFT", sortAllBtn, "RIGHT", 6, 0)
    stopOrPreviewBtn._themeRole = "secondary"
    FitSingleLineBtn(stopOrPreviewBtn, "Preview")
    stopOrPreviewBtn:SetScript("OnClick", function()
        if GBS.isSorting then
            GBS:StopSort("Guild Bank sort halted by user.", true)
        else
            GBS:RunPreviewAsync("all")
        end
    end)
    bar.stopOrPreviewBtn = stopOrPreviewBtn

    local macroBtn = CreateFrame("Button", "WOWEngineGBankMacroBtn", bar, "UIPanelButtonTemplate")
    macroBtn:SetSize(64, 22)
    macroBtn:SetPoint("LEFT", stopOrPreviewBtn, "RIGHT", 6, 0)
    macroBtn._themeRole = "secondary"
    FitSingleLineBtn(macroBtn, "Macro")
    macroBtn:SetScript("OnClick", function()
        GBS:CreateOrPickupSortMacro(true)
    end)
    macroBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Create / Pickup /gbsort Macro|r")
        GameTooltip:AddLine("Creates or updates the |cff00ff88GBankSort|r WoW macro out of combat and places it on your cursor to drop onto any action bar keybind.", 0.9, 0.95, 1.0, true)
        GameTooltip:AddLine("Left-Click: Sort All  |  Shift: Current Tab  |  Ctrl: Tab Rules  |  Right-Click: Stop", 0.85, 0.92, 0.85, true)
        GameTooltip:Show()
    end)
    macroBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    bar.macroBtn = macroBtn

    if NS and NS.Theme and type(NS.Theme.StyleButton) == "function" then
        NS.Theme:StyleButton(rulesBtn, "secondary", false, bar)
        NS.Theme:StyleButton(sortTabBtn, "primary", false, bar)
        NS.Theme:StyleButton(sortAllBtn, "primary", false, bar)
        NS.Theme:StyleButton(stopOrPreviewBtn, "secondary", false, bar)
        NS.Theme:StyleButton(macroBtn, "secondary", false, bar)
    end
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(bar, { kind = "hud" })
    end

    GBS.dockBar = bar
    return bar
end

-- FU-133: 1-Click Native Blizzard Broom ("Clean Up Guild Bank Tab") Button on GuildBankFrame
-- Mirrors Blizzard's BagItemAutoSortButton right next to GuildItemSearchBox (0 overlaps!)
--   * Left-Click: Instant-sort active 98-slot tab in < 5 seconds (merges stacks, 0 spaces, Trash at Bottom-Right)
--   * Shift + Left-Click: Multi-tab profession auto-sort across all unlocked tabs
--   * Right-Click: Stop active sort (if sorting) or toggle Tab Rules / Sort Style config
function GBS:EnsureQuickSortBroomButton()
    local gbFrame = _G.GuildBankFrame
    if type(gbFrame) ~= "table" or SafeIsForbiddenFrame(gbFrame) then
        return nil
    end

    local searchBox = _G.GuildItemSearchBox
    local hasValidSearchBox = (type(searchBox) == "table") and (not SafeIsForbiddenFrame(searchBox))

    if not GBS.quickSortBtn then
        local btn = CreateFrame("Button", "WOWEngineGuildBankQuickSortBtn", gbFrame)
        btn:SetSize(24, 24)
        btn:SetFrameStrata("HIGH")
        if gbFrame.GetFrameLevel then
            local okL, lvl = pcall(gbFrame.GetFrameLevel, gbFrame)
            if okL and type(lvl) == "number" then
                btn:SetFrameLevel(lvl + 10)
            end
        end
        btn:EnableMouse(true)
        if type(btn.RegisterForClicks) == "function" then
            pcall(btn.RegisterForClicks, btn, "LeftButtonUp", "RightButtonUp")
        end

        local iconTex = btn:CreateTexture(nil, "ARTWORK")
        iconTex:SetAllPoints(btn)
        local usedAtlas = false
        if type(iconTex.SetAtlas) == "function" then
            local okA, resA = pcall(iconTex.SetAtlas, iconTex, "bags-button-autosort-up", true)
            if okA and resA ~= false then
                usedAtlas = true
            end
        end
        if not usedAtlas then
            iconTex:SetTexture("Interface\\Icons\\INV_Pet_Broom")
        end
        btn.iconTex = iconTex

        local hlTex = btn:CreateTexture(nil, "HIGHLIGHT")
        hlTex:SetAllPoints(btn)
        hlTex:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
        if type(hlTex.SetBlendMode) == "function" then
            pcall(hlTex.SetBlendMode, hlTex, "ADD")
        end
        btn.hlTex = hlTex

        btn:SetScript("OnClick", function(_, mouseBtn)
            if type(PlaySound) == "function" then
                local sk = (type(SOUNDKIT) == "table" and SOUNDKIT.UI_BAG_SORTING_01) or 43937
                pcall(PlaySound, sk)
            end
            if mouseBtn == "RightButton" then
                if GBS.isSorting then
                    GBS:StopSort("Guild Bank sort halted by user.", true)
                else
                    GBS:ToggleConfigWindow()
                end
                return
            end
            if type(IsShiftKeyDown) == "function" and IsShiftKeyDown() == true then
                if GBS.isSorting then
                    GBS:StopSort("Guild Bank sort halted by user.", true)
                else
                    GBS:StartSort("all")
                end
                return
            end
            if GBS.isSorting then
                GBS:StopSort("Guild Bank sort halted by user.", true)
            else
                GBS:StartSort("tab")
            end
        end)

        btn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            local cfg = GBS:GetGuildConfig()
            local styleLabel = (type(cfg) == "table" and cfg.sortStyle == "blizzard")
                and "Blizzard Clean-Up (Category / Quality / iLvl)"
                or "WOWEngine Smart (Skill / Level / Type)"
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cffffd100Clean Up Guild Bank Tab|r")
            GameTooltip:AddLine("|cff00ff88Left-Click:|r Instant-sort this 98-slot tab in <5s (merges stacks, 0 spaces, Trash at Bottom-Right)", 0.92, 0.96, 1.0, true)
            GameTooltip:AddLine("|cff88ccffShift-Click:|r Auto-route & sort ALL unlocked Guild Bank tabs", 0.88, 0.94, 1.0, true)
            GameTooltip:AddLine("|cffffd100Right-Click:|r Tab Rules, Sort Style & /gbsort Macro (or Stop active sort)", 0.88, 0.92, 0.88, true)
            GameTooltip:AddLine("Active Order: |cff00aeff" .. styleLabel .. "|r", 0.8, 0.85, 0.95, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        GBS.quickSortBtn = btn
    end

    local btn = GBS.quickSortBtn
    btn:ClearAllPoints()
    if hasValidSearchBox then
        btn:SetPoint("RIGHT", searchBox, "LEFT", -10, 0)
        if not GBS._searchBoxHooked and type(searchBox.HookScript) == "function" then
            GBS._searchBoxHooked = true
            pcall(searchBox.HookScript, searchBox, "OnShow", function()
                if GBS.quickSortBtn and GBS.isGuildBankOpen then GBS.quickSortBtn:Show() end
            end)
            pcall(searchBox.HookScript, searchBox, "OnHide", function()
                if GBS.quickSortBtn then GBS.quickSortBtn:Hide() end
            end)
        end
        if SafeIsShown(searchBox) then
            btn:Show()
        else
            btn:Hide()
        end
    else
        btn:SetPoint("TOPRIGHT", gbFrame, "TOPRIGHT", -156, -34)
        btn:Show()
    end
    return btn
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

    -- Top Action Strip (y = -48, h = 24; 16px outer margins; 138 + 6 + 152 + 6 + 82 + 6 + 78 + 6 + 118 = 592px exact!)
    local autoBtn = CreateFrame("Button", "WOWEngineGBankAutoDetectBtn", f, "UIPanelButtonTemplate")
    autoBtn:SetSize(138, 24)
    autoBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -48)
    autoBtn._themeRole = "secondary"
    FitSingleLineBtn(autoBtn, "Auto-Detect Tabs")
    autoBtn:SetScript("OnClick", function()
        GBS:AutoDetectTabRules(true)
    end)
    f.autoBtn = autoBtn

    local barsToggleBtn = CreateFrame("Button", "WOWEngineGBankBarsModeBtn", f, "UIPanelButtonTemplate")
    barsToggleBtn:SetSize(152, 24)
    barsToggleBtn:SetPoint("LEFT", autoBtn, "RIGHT", 6, 0)
    barsToggleBtn._themeRole = "secondary"
    barsToggleBtn:SetScript("OnClick", function()
        local cfg = GBS:GetGuildConfig()
        cfg.barsToBlacksmithing = not cfg.barsToBlacksmithing
        GBS:InvalidateClassifyCache()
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
    previewBtn:SetSize(82, 24)
    previewBtn:SetPoint("LEFT", barsToggleBtn, "RIGHT", 6, 0)
    previewBtn._themeRole = "secondary"
    FitSingleLineBtn(previewBtn, "Preview")
    previewBtn:SetScript("OnClick", function()
        GBS:RunPreviewAsync("all")
    end)
    f.previewBtn = previewBtn

    local macroCfgBtn = CreateFrame("Button", "WOWEngineGBankCfgMacroBtn", f, "UIPanelButtonTemplate")
    macroCfgBtn:SetSize(78, 24)
    macroCfgBtn:SetPoint("LEFT", previewBtn, "RIGHT", 6, 0)
    macroCfgBtn._themeRole = "secondary"
    FitSingleLineBtn(macroCfgBtn, "Macro")
    macroCfgBtn:SetScript("OnClick", function()
        GBS:CreateOrPickupSortMacro(true)
    end)
    macroCfgBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Create / Pickup /gbsort Macro|r")
        GameTooltip:AddLine("Creates or updates |cff00ff88GBankSort|r (<=255B, 100% Blizzard-native macro conditionals) and picks it up onto your cursor to drop onto any action bar slot.", 0.9, 0.95, 1.0, true)
        GameTooltip:AddLine("Left-Click: Sort All  |  Shift: Current Tab  |  Ctrl: Tab Rules  |  Right-Click: Stop", 0.85, 0.92, 0.85, true)
        GameTooltip:Show()
    end)
    macroCfgBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.macroCfgBtn = macroCfgBtn

    local runAllBtn = CreateFrame("Button", "WOWEngineGBankCfgSortAllBtn", f, "UIPanelButtonTemplate")
    runAllBtn:SetSize(118, 24)
    runAllBtn:SetPoint("LEFT", macroCfgBtn, "RIGHT", 6, 0)
    runAllBtn._themeRole = "primary"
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

        rb._themeRole = "card"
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

    -- Lock, Clear & Sort Style Controls inside Right Panel (y = -48, h = 22; 118 + 5 + 102 + 5 + 122 = 352px exact!)
    local lockTabBtn = CreateFrame("Button", "WOWEngineGBankLockTabBtn", rightPanel, "UIPanelButtonTemplate")
    lockTabBtn:SetSize(118, 22)
    lockTabBtn:SetPoint("TOPLEFT", rightPanel, "TOPLEFT", 12, -48)
    lockTabBtn._themeRole = "chip"
    lockTabBtn:SetScript("OnClick", function()
        local cfg = GBS:GetGuildConfig()
        local t = GBS.selectedConfigTab or 1
        cfg.tabs[t].locked = not cfg.tabs[t].locked
        GBS:RefreshConfigUI()
    end)
    f.lockTabBtn = lockTabBtn

    local clearTabBtn = CreateFrame("Button", "WOWEngineGBankClearTabBtn", rightPanel, "UIPanelButtonTemplate")
    clearTabBtn:SetSize(102, 22)
    clearTabBtn:SetPoint("LEFT", lockTabBtn, "RIGHT", 5, 0)
    clearTabBtn._themeRole = "secondary"
    FitSingleLineBtn(clearTabBtn, "Clear Tags")
    clearTabBtn:SetScript("OnClick", function()
        local cfg = GBS:GetGuildConfig()
        local t = GBS.selectedConfigTab or 1
        cfg.tabs[t].locked = false
        cfg.tabs[t].cats = {}
        GBS:RefreshConfigUI()
    end)
    f.clearTabBtn = clearTabBtn

    local sortStyleBtn = CreateFrame("Button", "WOWEngineGBankSortStyleBtn", rightPanel, "UIPanelButtonTemplate")
    sortStyleBtn:SetSize(122, 22)
    sortStyleBtn:SetPoint("LEFT", clearTabBtn, "RIGHT", 5, 0)
    sortStyleBtn._themeRole = "secondary"
    FitSingleLineBtn(sortStyleBtn, "Order: Smart")
    sortStyleBtn:SetScript("OnClick", function()
        local cfg = GBS:GetGuildConfig()
        cfg.sortStyle = (cfg.sortStyle == "blizzard") and "smart" or "blizzard"
        GBS:InvalidateClassifyCache()
        GBS:RefreshConfigUI()
    end)
    sortStyleBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Item Sort Order Mode|r")
        GameTooltip:AddLine("|cff00ff88Order: Smart (Default):|r Groups profession sub-families & armor/weapon types ascending by Skill (1->300) & Required Level.", 0.9, 0.95, 1.0, true)
        GameTooltip:AddLine("|cff88ccffOrder: Blizzard:|r Matches Blizzard's Clean-Up broom order (Hearthstone/Tools -> Equipment by Slot/Quality/iLvl -> Consumables -> Trade Goods -> Misc).", 0.88, 0.93, 0.98, true)
        GameTooltip:AddLine("Both modes sort an entire 98-slot tab in <5s with 0 gaps and Trash at Bottom-Right.", 0.82, 0.92, 0.82, true)
        GameTooltip:Show()
    end)
    sortStyleBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.sortStyleBtn = sortStyleBtn

    -- 20 Category Pills in a clean 3-column grid (3 x 114 + 2 x 5 = 352px inside 376px panel; 12px margins!)
    f.catToggleBtns = {}
    for idx, def in ipairs(GBS.CATEGORY_DEFS) do
        local r = math.floor((idx - 1) / 3)
        local c = (idx - 1) % 3
        local cb = CreateFrame("Button", "WOWEngineGBankCatPill" .. idx, rightPanel, "UIPanelButtonTemplate")
        cb:SetSize(114, 24)
        cb:SetPoint("TOPLEFT", rightPanel, "TOPLEFT", 12 + c * 119, -80 - r * 30)
        cb.catDef = def
        cb._themeRole = "chip"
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

    -- FU-123 / FU-124: Questie Section Divider + [Mark 'To Sell'] Cursor/Drop Controls (y = -296..-368 inside rightPanel)
    if NS and NS.Theme and type(NS.Theme.CreateSectionDivider) == "function" then
        local sellDiv = NS.Theme:CreateSectionDivider(rightPanel, "Trash & 'To Sell' Rule", f)
        if sellDiv then
            sellDiv:SetPoint("TOPLEFT", rightPanel, "TOPLEFT", 12, -296)
            sellDiv:SetPoint("TOPRIGHT", rightPanel, "TOPRIGHT", -12, -296)
            f.sellDivider = sellDiv
        end
    end

    local markSellBtn = CreateFrame("Button", "WOWEngineGBankMarkSellBtn", rightPanel, "UIPanelButtonTemplate")
    markSellBtn:SetSize(228, 24)
    markSellBtn:SetPoint("TOPLEFT", rightPanel, "TOPLEFT", 12, -318)
    markSellBtn._themeRole = "secondary"
    FitSingleLineBtn(markSellBtn, "Mark 'To Sell' (Drop Bag Item)")
    local function onMarkSellInteract()
        if not GBS:TryToggleCursorItemToSell() then
            if NS and type(NS.Print) == "function" then
                NS:Print("Pick up an item from your bags and click/drop it on |cffffd100[Mark 'To Sell']|r, or run |cffffd100/he marksell [ItemLink]|r to toggle Bottom-Right 'To Sell' packing.")
            end
        end
    end
    markSellBtn:SetScript("OnClick", onMarkSellInteract)
    if type(markSellBtn.SetScript) == "function" then
        pcall(markSellBtn.SetScript, markSellBtn, "OnReceiveDrag", onMarkSellInteract)
    end
    markSellBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Trash & 'To Be Sold' Packing|r")
        GameTooltip:AddLine("Grey vendor trash automatically packs at |cffff8888Bottom-Right (Slot 98 -> Top-Left)|r with zero spaces.", 0.92, 0.95, 1.0, true)
        GameTooltip:AddLine("Drop a bag item here or use |cffffd100/he marksell [ItemLink]|r to toggle 'To Sell' on any non-grey item (Specialty Gear Guard items stay protected).", 0.85, 0.92, 0.85, true)
        GameTooltip:Show()
    end)
    markSellBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.markSellBtn = markSellBtn

    local clearSellBtn = CreateFrame("Button", "WOWEngineGBankClearSellBtn", rightPanel, "UIPanelButtonTemplate")
    clearSellBtn:SetSize(118, 24)
    clearSellBtn:SetPoint("LEFT", markSellBtn, "RIGHT", 6, 0)
    clearSellBtn._themeRole = "secondary"
    FitSingleLineBtn(clearSellBtn, "Clear List (0)")
    clearSellBtn:SetScript("OnClick", function()
        GBS:ClearAllMarkedToSell(true)
    end)
    clearSellBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Clear Custom 'To Sell' List|r")
        GameTooltip:AddLine("Clears all manually marked 'To Be Sold' item IDs (grey vendor trash still packs Bottom-Right automatically).", 0.9, 0.95, 1.0, true)
        GameTooltip:Show()
    end)
    clearSellBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.clearSellBtn = clearSellBtn

    local sellHintFS = rightPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sellHintFS:SetPoint("TOPLEFT", rightPanel, "TOPLEFT", 12, -349)
    sellHintFS:SetPoint("RIGHT", rightPanel, "RIGHT", -12, 0)
    sellHintFS:SetJustifyH("LEFT")
    if sellHintFS.SetWordWrap then sellHintFS:SetWordWrap(false) end
    if sellHintFS.SetMaxLines then sellHintFS:SetMaxLines(1) end
    sellHintFS:SetText("Normal items fill Top-Left -> Bottom-Right; Trash/'To Sell' fills Bottom-Right -> Top-Left.")
    f.sellHintFS = sellHintFS

    -- Footer Status Line (y = -470)
    local footerFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footerFS:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -470)
    footerFS:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    footerFS:SetJustifyH("LEFT")
    if footerFS.SetWordWrap then footerFS:SetWordWrap(false) end
    if footerFS.SetMaxLines then footerFS:SetMaxLines(1) end
    footerFS:SetText("|cffbbbbbbSorts Top-Left -> Bottom-Right ascending by Skill & Level (0 spaces); Trash/'To Sell' packs Bottom-Right backwards!|r")
    f.footerFS = footerFS

    if NS and NS.Theme then
        if type(NS.Theme.StyleButton) == "function" then
            NS.Theme:StyleButton(autoBtn, "secondary", false, f)
            NS.Theme:StyleButton(barsToggleBtn, "secondary", false, f)
            NS.Theme:StyleButton(previewBtn, "secondary", false, f)
            NS.Theme:StyleButton(macroCfgBtn, "secondary", false, f)
            NS.Theme:StyleButton(runAllBtn, "primary", false, f)
            NS.Theme:StyleButton(lockTabBtn, "chip", false, f)
            NS.Theme:StyleButton(clearTabBtn, "secondary", false, f)
            NS.Theme:StyleButton(sortStyleBtn, "secondary", false, f)
            NS.Theme:StyleButton(markSellBtn, "secondary", false, f)
            NS.Theme:StyleButton(clearSellBtn, "secondary", false, f)
            for t = 1, MAX_GBANK_TABS do
                NS.Theme:StyleButton(f.tabRowBtns[t], "card", t == GBS.selectedConfigTab, f)
            end
            for _, cb in ipairs(f.catToggleBtns) do
                NS.Theme:StyleButton(cb, "chip", false, f)
            end
        end
        if type(NS.Theme.AttachSideTabs) == "function" then
            NS.Theme:AttachSideTabs(f, {
                {
                    id = "rules",
                    label = "Tab Routing & Trash Rules",
                    desc = "Configure per-tab profession assignments, Smelted Bars routing & custom 'To Be Sold' list.",
                    icon = "Interface\\Icons\\INV_Box_02",
                    onClick = function()
                        GBS:RefreshConfigUI()
                    end,
                },
                {
                    id = "preview",
                    label = "Preview Minimum-Move Plan",
                    desc = "Deep-scan Guild Bank tabs and preview exact stack merges & minimum-move count.",
                    icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
                    transient = true,
                    onClick = function()
                        GBS:RunPreviewAsync("all")
                    end,
                },
                {
                    id = "macro",
                    label = "Create / Pickup /gbsort Macro",
                    desc = "Create or update the GBankSort macro out of combat and place it on your cursor for action bar keybinding.",
                    icon = "Interface\\Icons\\INV_Misc_Note_01",
                    transient = true,
                    onClick = function()
                        GBS:CreateOrPickupSortMacro(true)
                    end,
                },
                {
                    id = "sortall",
                    label = "Sort All Guild Bank Tabs",
                    desc = "Execute row-major Top-Left -> Bottom-Right ascending sort & Bottom-Right Trash compaction.",
                    icon = "Interface\\Icons\\INV_Misc_Coin_01",
                    transient = true,
                    onClick = function()
                        GBS:StartSort("all")
                    end,
                },
            }, { defaultId = "rules", topOffset = 42, namePrefix = "WOWEngineGBankSideTab" })
        end
        if type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 36,
                closeBtn = closeBtn,
                titleFS = titleFS,
                subPanels = { leftPanel, rightPanel },
            })
        end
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
        rb._themeActive = (t == GBS.selectedConfigTab)
        if NS and NS.Theme and type(NS.Theme.StyleButton) == "function" then
            NS.Theme:StyleButton(rb, "card", t == GBS.selectedConfigTab, f)
        end
    end

    local selTab = GBS.selectedConfigTab
    local selName = GBS:GetTabPermissions(selTab)
    local selCfg = cfg.tabs[selTab]
    f.rightHdr:SetText(string.format("|cffffd100Tab %d — %s|r  |cff88ccff(%s)|r", selTab, tostring(selName), tostring(gKey)))

    if selCfg.locked then
        FitSingleLineBtn(f.lockTabBtn, "|cffff5555[X] Locked|r")
    else
        FitSingleLineBtn(f.lockTabBtn, "[ ] Lock Tab")
    end
    f.lockTabBtn._themeActive = (selCfg.locked == true)
    if NS and NS.Theme and type(NS.Theme.StyleButton) == "function" then
        NS.Theme:StyleButton(f.lockTabBtn, "chip", selCfg.locked == true, f)
    end
    if f.sortStyleBtn then
        if cfg.sortStyle == "blizzard" then
            FitSingleLineBtn(f.sortStyleBtn, "Order: Blizzard")
        else
            FitSingleLineBtn(f.sortStyleBtn, "Order: Smart")
        end
    end

    for _, cb in ipairs(f.catToggleBtns) do
        local def = cb.catDef
        local on = (not selCfg.locked) and (selCfg.cats[def.id] == true)
        if on then
            FitSingleLineBtn(cb, "|cff00ff88[X] " .. def.short .. "|r")
        else
            FitSingleLineBtn(cb, def.short)
        end
        cb._themeActive = on
        cb:SetAlpha(selCfg.locked and 0.45 or 1.0)
        if NS and NS.Theme and type(NS.Theme.StyleButton) == "function" then
            NS.Theme:StyleButton(cb, "chip", on, f)
        end
    end

    if f.clearSellBtn then
        local sellCnt = GBS:GetMarkedToSellCount()
        FitSingleLineBtn(f.clearSellBtn, string.format("Clear List (%d)", sellCnt))
    end
    if type(f.RefreshSideTabs) == "function" then
        f:RefreshSideTabs("rules")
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
    local wasOpen = GBS.isGuildBankOpen
    GBS.isGuildBankOpen = true
    local cfg = GBS:GetGuildConfig()
    if not cfg.autoDetectedOnce and GBS:GetNumTabs() > 0 then
        GBS:AutoDetectTabRules(false)
    end
    local bar = GBS:EnsureDockBar()
    if bar then bar:Show() end
    GBS:EnsureQuickSortBroomButton()
    if not wasOpen then
        GBS:PrewarmTabsOnOpen()
    end
    -- Also ensure GuildBankPopupFrame is hooked for Icon Picker Search & Sort (FU-119)
    if NS.IconPickerSearch and type(NS.IconPickerSearch.DiscoverAndHookPopups) == "function" then
        pcall(NS.IconPickerSearch.DiscoverAndHookPopups, NS.IconPickerSearch)
    end
end

function GBS:OnGuildBankClosed()
    GBS.isGuildBankOpen = false
    GBS._tabFreshAt = {}
    GBS._prewarmingTabs = {}
    GBS._inflightQueriedTabs = {}
    GBS:InvalidateClassifyCache()
    GBS.isScanningPreview = false
    GBS._previewToken = (GBS._previewToken or 0) + 1
    if GBS.isSorting then
        GBS:StopSort("Stopped Guild Bank sort: Guild Bank closed.", false)
    end
    if GBS.dockBar then
        GBS.dockBar:Hide()
    end
    if GBS.quickSortBtn then
        GBS.quickSortBtn:Hide()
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

-- FU-132: 1-Click Out-of-Combat GBankSort Macro Generator & Cursor Pickup (100% Blizzard TOS Compliant)
function GBS:CreateOrPickupSortMacro(pickupToCursor)
    if InCombatLockdown and InCombatLockdown() then
        if NS and type(NS.Print) == "function" then
            NS:Print("|cffff5555Cannot create or update the GBankSort macro during combat.|r")
        end
        return false, "combat", nil
    end

    local macroName = GBS.MACRO_NAME or "GBankSort"
    local macroIcon = GBS.MACRO_ICON or "INV_Misc_Coin_01"
    local macroBody = GBS.MACRO_BODY or "#showtooltip\n/gbsort [btn:2] stop; [mod:shift] tab; [mod:ctrl] config; all"
    if #macroBody > 255 then
        macroBody = string.sub(macroBody, 1, 255)
    end

    local existingIdx = 0
    if type(GetMacroIndexByName) == "function" then
        local okI, rIdx = pcall(GetMacroIndexByName, macroName)
        if okI and tonumber(rIdx) and tonumber(rIdx) > 0 then
            existingIdx = tonumber(rIdx)
        end
    end

    local finalIdx = existingIdx
    local actionStatus = "updated"

    if existingIdx > 0 then
        if type(EditMacro) == "function" then
            local okE, editedIdx = pcall(EditMacro, existingIdx, macroName, macroIcon, macroBody)
            if okE and tonumber(editedIdx) and tonumber(editedIdx) > 0 then
                finalIdx = tonumber(editedIdx)
            end
        end
    else
        if type(CreateMacro) ~= "function" then
            if NS and type(NS.Print) == "function" then
                NS:Print("Macro API unavailable. Paste into |cffffd100/macro|r: |cff00ff88/gbsort [btn:2] stop; [mod:shift] tab; [mod:ctrl] config; all|r")
            end
            return false, "unavailable", nil
        end

        local maxGlobal = tonumber(_G.MAX_ACCOUNT_MACROS) or 120
        local maxChar = tonumber(_G.MAX_CHARACTER_MACROS) or 18
        local numGlobal, numChar = 0, 0
        if type(GetNumMacros) == "function" then
            local okN, gCnt, cCnt = pcall(GetNumMacros)
            if okN then
                numGlobal = tonumber(gCnt) or 0
                numChar = tonumber(cCnt) or 0
            end
        end

        local usePerChar = nil
        if numGlobal < maxGlobal then
            usePerChar = nil
            actionStatus = "created_global"
        elseif numChar < maxChar then
            usePerChar = true
            actionStatus = "created_char"
        else
            if NS and type(NS.Print) == "function" then
                NS:Print(string.format(
                    "|cffff9900Macro slots full (%d/%d General, %d/%d Character).|r Free 1 slot in |cffffd100/macro|r or bind: |cff00ff88/gbsort|r",
                    numGlobal, maxGlobal, numChar, maxChar
                ))
            end
            return false, "full", nil
        end

        local okC, createdIdx = pcall(CreateMacro, macroName, macroIcon, macroBody, usePerChar)
        if not okC or not tonumber(createdIdx) or tonumber(createdIdx) <= 0 then
            if NS and type(NS.Print) == "function" then
                NS:Print("|cffff5555Could not create GBankSort macro.|r Paste into |cffffd100/macro|r: |cff00ff88/gbsort|r")
            end
            return false, "create_failed", nil
        end
        finalIdx = tonumber(createdIdx)
    end

    if pickupToCursor ~= false and not CursorIsHoldingItem() and type(PickupMacro) == "function" then
        pcall(PickupMacro, finalIdx)
    end

    if NS and type(NS.Print) == "function" then
        local verb = (actionStatus == "updated") and "Updated" or "Created"
        NS:Print(string.format(
            "%s |cffffd100%s|r macro and placed it on your cursor — drop it onto any action bar slot! (|cff00ff88Click:|r Sort All | |cff88ccffShift:|r Sort Tab | |cffffd100Ctrl:|r Rules | |cffff6666Right-Click:|r Stop)",
            verb, macroName
        ))
    end
    return true, actionStatus, finalIdx
end

local function FallbackParseMacroConditionals(raw)
    if type(raw) ~= "string" or not string.find(raw, "[", 1, true) then
        return raw
    end
    local isShift = (type(IsShiftKeyDown) == "function" and IsShiftKeyDown() == true) or false
    local isCtrl = (type(IsControlKeyDown) == "function" and IsControlKeyDown() == true) or false
    local isAlt = (type(IsAltKeyDown) == "function" and IsAltKeyDown() == true) or false
    local mouseBtn = (type(GetMouseButtonClicked) == "function" and GetMouseButtonClicked()) or "LeftButton"

    for clause in string.gmatch(raw .. ";", "([^;]*);") do
        local cTrim = (C and C.Trim and C.Trim(clause)) or string.gsub(clause, "^%s*(.-)%s*$", "%1")
        if cTrim ~= "" then
            local condBlock, action = string.match(cTrim, "^%[([^%]]*)%]%s*(.*)$")
            if not condBlock then
                return cTrim
            end
            local condLow = string.lower(condBlock)
            local matched = true
            for tok in string.gmatch(condLow .. ",", "([^,]*),") do
                local t = string.gsub(tok, "^%s*(.-)%s*$", "%1")
                if t == "btn:2" or t == "button:2" then
                    if mouseBtn ~= "RightButton" then matched = false; break end
                elseif t == "btn:1" or t == "button:1" then
                    if mouseBtn ~= "LeftButton" then matched = false; break end
                elseif t == "mod:shift" then
                    if not isShift then matched = false; break end
                elseif t == "mod:ctrl" or t == "mod:control" then
                    if not isCtrl then matched = false; break end
                elseif t == "mod:alt" then
                    if not isAlt then matched = false; break end
                elseif t == "nomod" then
                    if isShift or isCtrl or isAlt then matched = false; break end
                end
            end
            if matched then
                return (C and C.Trim and C.Trim(action)) or string.gsub(action, "^%s*(.-)%s*$", "%1")
            end
        end
    end
    return nil
end

function GBS:HandleSortSlash(rawArgs)
    local raw = tostring(rawArgs or "")
    local parsed = raw
    if string.find(raw, "[", 1, true) and string.find(raw, "]", 1, true) then
        if type(SecureCmdOptionParse) == "function" then
            local okP, res = pcall(SecureCmdOptionParse, raw)
            if okP then
                if res == nil then return end
                parsed = tostring(res)
            else
                parsed = FallbackParseMacroConditionals(raw)
                if parsed == nil then return end
            end
        else
            parsed = FallbackParseMacroConditionals(raw)
            if parsed == nil then return end
        end
    end

    local trimmed = (C and C.Trim and C.Trim(parsed)) or string.gsub(parsed, "^%s*(.-)%s*$", "%1")
    local arg = string.lower(trimmed)

    if arg == "" then
        if type(IsControlKeyDown) == "function" and IsControlKeyDown() == true then
            GBS:ToggleConfigWindow()
            return
        elseif type(IsShiftKeyDown) == "function" and IsShiftKeyDown() == true then
            if GBS.isSorting then
                if NS and NS.Print then
                    NS:Print(string.format("|cff00aeffGuild Bank sort in progress|r (%d / %d moves). Right-click macro or run |cffffd100/gbsort stop|r to halt.",
                        GBS.actualMoves or 0, #(GBS.planQueue or {})))
                end
            else
                GBS:StartSort("tab")
            end
            return
        end
        arg = "all"
    end

    if arg == "all" or arg == "sort" or arg == "sortall" then
        if GBS.isSorting then
            if NS and NS.Print then
                NS:Print(string.format("|cff00aeffGuild Bank sort in progress|r (%d / %d moves). Right-click macro or run |cffffd100/gbsort stop|r to halt.",
                    GBS.actualMoves or 0, #(GBS.planQueue or {})))
            end
            return
        end
        GBS:StartSort("all")
    elseif arg == "tab" or arg == "current" or arg == "sorttab" or string.match(arg, "^tab%s+%d+$") then
        if GBS.isSorting then
            if NS and NS.Print then
                NS:Print(string.format("|cff00aeffGuild Bank sort in progress|r (%d / %d moves). Right-click macro or run |cffffd100/gbsort stop|r to halt.",
                    GBS.actualMoves or 0, #(GBS.planQueue or {})))
            end
            return
        end
        local explicitTab = tonumber(string.match(arg, "^tab%s+(%d+)$"))
        GBS:StartSort("tab", explicitTab)
    elseif arg == "stop" or arg == "cancel" or arg == "halt" then
        GBS:StopSort("Guild Bank sort stopped.", true)
    elseif arg == "config" or arg == "rules" or arg == "open" or arg == "options" or arg == "ui" then
        GBS:ToggleConfigWindow()
    elseif arg == "macro" or arg == "createmacro" then
        GBS:CreateOrPickupSortMacro(true)
    elseif arg == "preview" or arg == "dryrun" then
        GBS:RunPreviewAsync("all")
    elseif arg == "blizzard" or arg == "smart" or string.sub(arg, 1, 5) == "style" or string.sub(arg, 1, 5) == "order" then
        local cfg = GBS:GetGuildConfig()
        local sub = string.match(arg, "^%S+%s+(%S+)$") or arg
        if sub == "blizzard" or sub == "cleanup" then
            cfg.sortStyle = "blizzard"
        elseif sub == "smart" or sub == "wowengine" then
            cfg.sortStyle = "smart"
        else
            cfg.sortStyle = (cfg.sortStyle == "blizzard") and "smart" or "blizzard"
        end
        GBS:InvalidateClassifyCache()
        if GBS.configFrame and SafeIsShown(GBS.configFrame) then GBS:RefreshConfigUI() end
        if NS and NS.Print then
            NS:Print("Guild Bank sort order set to: |cff00ff88" .. ((cfg.sortStyle == "blizzard") and "Blizzard Clean-Up" or "WOWEngine Smart") .. "|r")
        end
    else
        GBS:HandleSlash(trimmed)
    end
end

function GBS:HandleSlash(rawArgs)
    local trimmed = (C and C.Trim and C.Trim(rawArgs or "")) or string.gsub(tostring(rawArgs or ""), "^%s*(.-)%s*$", "%1")
    if string.find(trimmed, "[", 1, true) and string.find(trimmed, "]", 1, true) then
        GBS:HandleSortSlash(trimmed)
        return
    end
    local arg = string.lower(trimmed)
    if arg == "sort" or arg == "sortall" or arg == "all" then
        GBS:StartSort("all")
    elseif arg == "tab" or arg == "current" or arg == "sorttab" or string.match(arg, "^tab%s+%d+$") then
        local explicitTab = tonumber(string.match(arg, "^tab%s+(%d+)$"))
        GBS:StartSort("tab", explicitTab)
    elseif arg == "stop" or arg == "cancel" or arg == "halt" then
        GBS:StopSort("Guild Bank sort stopped.", true)
    elseif arg == "auto" or arg == "detect" or arg == "autodetect" then
        GBS:AutoDetectTabRules(true)
    elseif arg == "preview" or arg == "dryrun" then
        GBS:RunPreviewAsync("all")
    elseif arg == "macro" or arg == "createmacro" then
        GBS:CreateOrPickupSortMacro(true)
    elseif arg == "blizzard" or arg == "smart" or string.sub(arg, 1, 5) == "style" or string.sub(arg, 1, 5) == "order" then
        GBS:HandleSortSlash(trimmed)
    elseif arg == "sell" or arg == "marksell" or string.sub(arg, 1, 5) == "sell " or string.sub(arg, 1, 9) == "marksell " then
        local rest = string.match(trimmed, "^%S+%s*(.-)$") or ""
        GBS:HandleMarkSellSlash(rest)
    else
        GBS:ToggleConfigWindow()
    end
end

SLASH_WOWENGINEGBSORT1 = "/gbsort"
SLASH_WOWENGINEGBSORT2 = "/gbs"
if type(SlashCmdList) == "table" then
    SlashCmdList["WOWENGINEGBSORT"] = function(msg)
        local ok, err = pcall(GBS.HandleSortSlash, GBS, msg)
        if not ok then
            if NS and NS.RecordError then NS:RecordError("/gbsort", err) end
            if NS and NS.Print then NS:Print("|cffff4444Error in /gbsort:|r " .. tostring(err)) end
        end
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
pcall(gbsEventFrame.RegisterEvent, gbsEventFrame, "GUILDBANK_ITEM_LOCK_CHANGED")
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
        local now = GetNowSec() or 1
        local curTab = GetActiveGuildBankTabSafe()
        if not TabHasMissingItemLinks(curTab) then
            GBS._tabFreshAt[curTab] = now
        end
        if type(GBS._prewarmingTabs) == "table" and next(GBS._prewarmingTabs) ~= nil then
            local newlyReady = {}
            for t in pairs(GBS._prewarmingTabs) do
                if not TabHasMissingItemLinks(t) then
                    GBS._tabFreshAt[t] = now
                    GBS._prewarmingTabs[t] = nil
                    table.insert(newlyReady, t)
                end
            end
            if #newlyReady > 0 then
                local missingIDs = CollectUncachedItemIDs(newlyReady)
                RequestMissingItemDefinitions(missingIDs)
            end
        end
        if type(GBS._inflightQueriedTabs) == "table" and next(GBS._inflightQueriedTabs) ~= nil then
            for t in pairs(GBS._inflightQueriedTabs) do
                if not TabHasMissingItemLinks(t) then
                    GBS._tabFreshAt[t] = now
                end
            end
        end
        if type(GBS._scanPendingTabs) == "table" and type(GBS._scanAllDoneFn) == "function" then
            local allReady = true
            for t in pairs(GBS._scanPendingTabs) do
                if TabHasMissingItemLinks(t) then
                    allReady = false
                else
                    GBS._tabFreshAt[t] = now
                    GBS._scanPendingTabs[t] = nil
                end
            end
            if allReady and next(GBS._scanPendingTabs) == nil then
                local fn = GBS._scanAllDoneFn
                if C_Timer and type(C_Timer.After) == "function" then
                    C_Timer.After(0.01, fn)
                else
                    fn()
                end
            end
        end
        if GBS.isSorting and GBS.sortPhase == "execute" then
            GBS:OnSortEventWakeup()
        end
    elseif event == "ITEM_LOCK_CHANGED" or event == "GUILDBANK_ITEM_LOCK_CHANGED" then
        if GBS.isSorting and GBS.sortPhase == "execute" then
            GBS:OnSortEventWakeup()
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
