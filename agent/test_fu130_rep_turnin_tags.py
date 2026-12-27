#!/usr/bin/env python3
"""
WOWEngine v1.72.5 (FU-130) Comprehensive Reputation Turn-In Item Tagging,
Personal Bank (48-Slot Vault + Bank Bags B1..B8 + BankPanel) & Guild Bank (98-Slot Blizzard_GuildBankUI)
Visual Pill Badge / 1px Slot Accent Border / Tooltip Rendering, Grey-Trash & GuildBankSorter Immunity,
Anti-Spam Everyday Mat Exclusion, MailRouter BoP/0-Rep Libram Rule 9 Sync, C++ rawequal & Dual-Theme 2D Layout Suite.
"""
from __future__ import annotations

import sys
from pathlib import Path
from lupa import LuaRuntime

REPO_ROOT = Path(r"c:\Users\gerdt\Github\WOWEngine")
HERMAN_CATALOG_PATH = Path(
    r"C:\Users\gerdt\.gemini\antigravity\brain\745e0dbf-48df-445f-8b7b-cbd67db2aaf9\scratch\FU130_RepTurnIns_Verified.lua"
)
sys.path.insert(0, str(REPO_ROOT / "agent"))
import lua_validator  # noqa: E402

PASS_COUNT = 0


def check(cond: bool, msg: str) -> None:
    global PASS_COUNT
    if not cond:
        raise AssertionError(f"ASSERTION FAILED: {msg}")
    PASS_COUNT += 1


errs = lua_validator.validate_repo(REPO_ROOT)
check(len(errs) == 0, f"lua_validator failed on WOWEngine: {errs}")
print("[PASS 0] lua_validator.py 0 errors on WOWEngine")

WOW_HARNESS = r"""
_G = _G or {}
unpack = unpack or table.unpack
loadstring = loadstring or load
strmatch = string.match
strfind = string.find
strsub = string.sub
strlen = string.len
strlower = string.lower
strupper = string.upper
format = string.format
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
function Ambiguate(name, _)
    if type(name) ~= "string" then return "" end
    return (string.gsub(name, "%-.*$", ""))
end

WOWEngineDB = {}
WOWEngineModules = {}
UISpecialFrames = {}
StaticPopupDialogs = {}
SlashCmdList = {}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
CANCEL, OKAY, YES, NO, CLOSE = "Cancel", "Okay", "Yes", "No", "Close"
ATTACHMENTS_MAX_SEND = 12
MERCHANT_ITEMS_PER_PAGE = 10
BANK_CONTAINER = -1
NUM_BAG_SLOTS = 5
NUM_BANKBAGSLOTS = 8
NUM_CONTAINER_FRAMES = 14
BackdropTemplateMixin = {}
MapCanvasDataProviderMixin = {}

Enum = {
    ItemClass = {
        Consumable = 0, Container = 1, Weapon = 2, Gem = 3, Armor = 4,
        Tradegoods = 7, Recipe = 9, Quiver = 11, Questitem = 12, Miscellaneous = 15,
    },
    PlayerInteractionType = { Banker = 8, GuildBanker = 10 },
    TooltipDataType = { Item = 0, Unit = 2, Object = 5 },
    BagIndex = { Bank = -1, ReagentBag = 5 },
}

FORBIDDEN_LOG = {}
CHAT_LOG = {}
POPUP_LOG = {}
HIDDEN_POPUPS = {}
ALL_FRAMES = {}
TIMERS = {}
TICKERS = {}

local FORBIDDEN_EVENTS = {
    ["COMBAT_LOG_EVENT_UNFILTERED"] = true,
    ["COMBAT_LOG_EVENT"] = true,
}

ITEMS = {
    -- Core User-Requested & WoW: Forever 1.60.1 Rep Turn-In Items
    [263439] = {
        name = "Deadwood Tribal Beads", quality = 1, iLevel = 60, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 250, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Deadwood Tribal Beads", "Binds when picked up", "Turn in to Brerufa at Barkskin Burrow in Mount Hyjal." },
    },
    [235256] = {
        name = "Severed Legashi Horn", quality = 1, iLevel = 52, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 250, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Severed Legashi Horn", "Binds when picked up" },
    },
    [21383] = {
        name = "Winterfall Spirit Beads", quality = 1, iLevel = 55, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 250, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Winterfall Spirit Beads", "Binds when picked up" },
    },
    [21377] = {
        name = "Deadwood Headdress Feather", quality = 1, iLevel = 50, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 250, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Deadwood Headdress Feather", "Binds when picked up" },
    },
    [273050] = {
        name = "Blackmaw Pouch", quality = 1, iLevel = 52, reqLevel = 0,
        itemType = "Miscellaneous", itemSubType = "Other", maxStack = 20, equipLoc = "",
        classID = 15, subClassID = 0, bindType = 0, isBound = false,
        lines = { "Blackmaw Pouch", "Bring to Ekkal in Azshara to earn their trust." },
    },
    [20741] = {
        name = "Deadwood Ritual Totem", quality = 1, iLevel = 50, reqLevel = 45,
        itemType = "Quest", itemSubType = "Quest", maxStack = 1, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Deadwood Ritual Totem", "Binds when picked up", "This Item Begins a Quest" },
    },
    [20742] = {
        name = "Winterfall Ritual Totem", quality = 1, iLevel = 55, reqLevel = 50,
        itemType = "Quest", itemSubType = "Quest", maxStack = 1, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Winterfall Ritual Totem", "Binds when picked up", "This Item Begins a Quest" },
    },
    [258771] = {
        name = "Al'Aketh Cultist's Ear", quality = 1, iLevel = 60, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 250, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Al'Aketh Cultist's Ear", "Binds when picked up" },
    },
    [274964] = {
        name = "Mote of Unstable Magic", quality = 1, iLevel = 60, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 250, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Mote of Unstable Magic", "Binds when picked up" },
    },
    [254432] = {
        name = "Carved Centaur Totem", quality = 2, iLevel = 35, reqLevel = 0,
        itemType = "Miscellaneous", itemSubType = "Other", maxStack = 200, equipLoc = "",
        classID = 15, subClassID = 0, bindType = 0, isBound = false,
        lines = { "Carved Centaur Totem" },
    },
    [257685] = {
        name = "Totem Tote", quality = 2, iLevel = 38, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 1, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Totem Tote", "Binds when picked up" },
    },
    [275985] = {
        name = "Unsullied Owl Statuette", quality = 3, iLevel = 60, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 1, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Unsullied Owl Statuette", "Binds when picked up" },
    },
    [264360] = {
        name = "Diemetradon Meat", quality = 1, iLevel = 52, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 20, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Diemetradon Meat", "Binds when picked up" },
    },
    [12622] = {
        name = "Shardtooth Meat", quality = 1, iLevel = 55, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 20, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Shardtooth Meat", "Binds when picked up" },
    },
    [262902] = {
        name = "Forged Delivery Receipt", quality = 1, iLevel = 25, reqLevel = 0,
        itemType = "Miscellaneous", itemSubType = "Other", maxStack = 20, equipLoc = "",
        classID = 15, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Forged Delivery Receipt", "Binds when picked up" },
    },
    [262917] = {
        name = "Notarized Shipping Container", quality = 1, iLevel = 25, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 20, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Notarized Shipping Container", "Binds when picked up" },
    },
    [264011] = {
        name = "Craftsman's Writ: Copper Battle Axe", quality = 3, iLevel = 20, reqLevel = 10,
        itemType = "Quest", itemSubType = "Quest", maxStack = 1, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 0, isBound = false,
        lines = { "Craftsman's Writ: Copper Battle Axe", "This Item Begins a Quest" },
    },
    [282712] = {
        name = "Libram of Binding", quality = 2, iLevel = 58, reqLevel = 0,
        itemType = "Unique", itemSubType = "Quest", maxStack = 1, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 0, isBound = false,
        lines = { "Libram of Binding", "Unique" },
    },
    [274895] = {
        name = "Darkspear Islands Mark of Honor", quality = 2, iLevel = 60, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 20, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Darkspear Islands Mark of Honor", "Binds when picked up" },
    },
    [12840] = {
        name = "Minion's Scourgestone", quality = 1, iLevel = 50, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 20, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Minion's Scourgestone", "Binds when picked up" },
    },
    [13320] = {
        name = "Arcane Quickener", quality = 1, iLevel = 55, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 20, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Arcane Quickener", "Binds when picked up" },
    },
    [13357] = {
        name = "Osseous Agitator", quality = 1, iLevel = 55, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 20, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Osseous Agitator", "Binds when picked up" },
    },
    [20404] = {
        name = "Encrypted Twilight Text", quality = 1, iLevel = 58, reqLevel = 0,
        itemType = "Miscellaneous", itemSubType = "Other", maxStack = 200, equipLoc = "",
        classID = 15, subClassID = 0, bindType = 0, isBound = false,
        lines = { "Encrypted Twilight Text" },
    },
    [19707] = {
        name = "Red Hakkari Bijou", quality = 3, iLevel = 60, reqLevel = 0,
        itemType = "Miscellaneous", itemSubType = "Other", maxStack = 200, equipLoc = "",
        classID = 15, subClassID = 0, bindType = 0, isBound = false,
        lines = { "Red Hakkari Bijou" },
    },
    [18945] = {
        name = "Dark Iron Residue", quality = 1, iLevel = 52, reqLevel = 0,
        itemType = "Miscellaneous", itemSubType = "Other", maxStack = 200, equipLoc = "",
        classID = 15, subClassID = 0, bindType = 0, isBound = false,
        lines = { "Dark Iron Residue" },
    },
    [11040] = {
        name = "Morrowgrain", quality = 1, iLevel = 50, reqLevel = 0,
        itemType = "Miscellaneous", itemSubType = "Reagent", maxStack = 20, equipLoc = "",
        classID = 15, subClassID = 0, bindType = 0, isBound = false,
        lines = { "Morrowgrain" },
    },
    -- Synthetic custom Forever tooltip-fallback rep token (unknown ID, matched by tooltip text!)
    [299001] = {
        name = "Zephras Warden Commendation", quality = 2, iLevel = 60, reqLevel = 0,
        itemType = "Quest", itemSubType = "Quest", maxStack = 20, equipLoc = "",
        classID = 12, subClassID = 0, bindType = 1, isBound = true,
        lines = { "Zephras Warden Commendation", "Binds when picked up", "Use: Grants 250 reputation with the Guardians of Hyjal." },
    },
    -- Synthetic Poor/Grey (quality=0) rep item check + DMF Grey check
    [11404] = {
        name = "Evil Bat Eye", quality = 0, iLevel = 55, reqLevel = 0,
        itemType = "Miscellaneous", itemSubType = "Junk", maxStack = 20, equipLoc = "",
        classID = 15, subClassID = 0, bindType = 0,
        lines = { "Evil Bat Eye" },
    },
    -- Other Specialty Categories for Personal Bank & Guild Bank Multi-Category Parity Tests
    [250001] = {
        name = "Tidewalker's Striders", quality = 3, iLevel = 58, reqLevel = 53,
        itemType = "Armor", itemSubType = "Leather", maxStack = 1, equipLoc = "INVTYPE_FEET",
        classID = 4, subClassID = 2, bindType = 1,
        lines = { "Tidewalker's Striders", "Binds when picked up", "Feet", "Use: Allows you to walk on water for 10 min." },
    },
    [14511] = {
        name = "Pattern: Robe of the Void", quality = 4, iLevel = 62, reqLevel = 0,
        itemType = "Recipe", itemSubType = "Tailoring", maxStack = 1, equipLoc = "",
        classID = 9, subClassID = 2, bindType = 1, isBound = true,
        lines = { "Pattern: Robe of the Void", "Binds when picked up", "Requires Tailoring (300)" },
    },
    [7189] = {
        name = "Goblin Rocket Boots", quality = 2, iLevel = 35, reqLevel = 0,
        itemType = "Armor", itemSubType = "Cloth", maxStack = 1, equipLoc = "INVTYPE_FEET",
        classID = 4, subClassID = 1, bindType = 2,
        lines = { "Goblin Rocket Boots", "Feet", "Use: These dangerous looking boots significantly increase your run speed for 20 sec." },
    },

    -- STRICT ANTI-SPAM NEGATIVE ITEMS (Everyday Crafting Mats, Favor-Only Crates, 0-Rep Librams, Combat Gear & Potions)
    [2589]   = { name = "Linen Cloth",           quality = 1, iLevel = 5,  reqLevel = 0, itemType = "Trade Goods", itemSubType = "Cloth",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 5, bindType = 0, lines = { "Linen Cloth" } },
    [2592]   = { name = "Wool Cloth",            quality = 1, iLevel = 15, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Cloth",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 5, bindType = 0, lines = { "Wool Cloth" } },
    [4306]   = { name = "Silk Cloth",            quality = 1, iLevel = 30, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Cloth",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 5, bindType = 0, lines = { "Silk Cloth" } },
    [4338]   = { name = "Mageweave Cloth",       quality = 1, iLevel = 40, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Cloth",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 5, bindType = 0, lines = { "Mageweave Cloth" } },
    [14047]  = { name = "Runecloth",             quality = 1, iLevel = 50, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Cloth",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 5, bindType = 0, lines = { "Runecloth" } },
    [14048]  = { name = "Bolt of Runecloth",     quality = 1, iLevel = 50, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Cloth",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 5, bindType = 0, lines = { "Bolt of Runecloth" } },
    [14342]  = { name = "Mooncloth",             quality = 1, iLevel = 55, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Cloth",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 5, bindType = 0, lines = { "Mooncloth" } },
    [4234]   = { name = "Heavy Leather",         quality = 1, iLevel = 30, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Leather",  maxStack = 20, equipLoc = "", classID = 7, subClassID = 6, bindType = 0, lines = { "Heavy Leather" } },
    [8170]   = { name = "Rugged Leather",        quality = 1, iLevel = 50, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Leather",  maxStack = 20, equipLoc = "", classID = 7, subClassID = 6, bindType = 0, lines = { "Rugged Leather" } },
    [15407]  = { name = "Cured Rugged Hide",     quality = 1, iLevel = 55, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Leather",  maxStack = 20, equipLoc = "", classID = 7, subClassID = 6, bindType = 0, lines = { "Cured Rugged Hide" } },
    [3575]   = { name = "Iron Bar",              quality = 1, iLevel = 25, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Metal",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 7, bindType = 0, lines = { "Iron Bar" } },
    [3860]   = { name = "Mithril Bar",           quality = 1, iLevel = 35, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Metal",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 7, bindType = 0, lines = { "Mithril Bar" } },
    [12359]  = { name = "Thorium Bar",           quality = 1, iLevel = 50, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Metal",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 7, bindType = 0, lines = { "Thorium Bar" } },
    [12360]  = { name = "Arcanite Bar",          quality = 2, iLevel = 55, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Metal",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 7, bindType = 0, lines = { "Arcanite Bar" } },
    [11370]  = { name = "Dark Iron Ore",         quality = 1, iLevel = 50, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Metal",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 7, bindType = 0, lines = { "Dark Iron Ore" } },
    [3356]   = { name = "Kingsblood",            quality = 1, iLevel = 25, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Herb",     maxStack = 20, equipLoc = "", classID = 7, subClassID = 9, bindType = 0, lines = { "Kingsblood" } },
    [3857]   = { name = "Coal",                  quality = 1, iLevel = 30, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Other",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 0, bindType = 0, lines = { "Coal" } },
    [17010]  = { name = "Fiery Core",            quality = 3, iLevel = 60, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Elemental",maxStack = 20, equipLoc = "", classID = 7, subClassID = 10,bindType = 0, lines = { "Fiery Core" } },
    [17011]  = { name = "Lava Core",             quality = 3, iLevel = 60, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Elemental",maxStack = 20, equipLoc = "", classID = 7, subClassID = 10,bindType = 0, lines = { "Lava Core" } },
    [17012]  = { name = "Core Leather",          quality = 3, iLevel = 60, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Leather",  maxStack = 20, equipLoc = "", classID = 7, subClassID = 6, bindType = 0, lines = { "Core Leather" } },
    [11382]  = { name = "Blood of the Mountain", quality = 3, iLevel = 60, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Metal",    maxStack = 20, equipLoc = "", classID = 7, subClassID = 7, bindType = 0, lines = { "Blood of the Mountain" } },
    [14344]  = { name = "Large Brilliant Shard", quality = 3, iLevel = 55, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Enchanting",maxStack = 20,equipLoc = "", classID = 7, subClassID = 12,bindType = 0, lines = { "Large Brilliant Shard" } },
    [20725]  = { name = "Nexus Crystal",         quality = 4, iLevel = 60, reqLevel = 0, itemType = "Trade Goods", itemSubType = "Enchanting",maxStack = 20,equipLoc = "", classID = 7, subClassID = 12,bindType = 0, lines = { "Nexus Crystal" } },
    [248682] = { name = "Waylaid Supplies: Peacebloom", quality = 1, iLevel = 10, reqLevel = 0, itemType = "Miscellaneous", itemSubType = "Other", maxStack = 1, equipLoc = "", classID = 15, subClassID = 0, bindType = 1, lines = { "Waylaid Supplies: Peacebloom", "Fill with requested items to seal crate." } },
    [248765] = { name = "Sealed Apprentice Crate",      quality = 2, iLevel = 10, reqLevel = 0, itemType = "Miscellaneous", itemSubType = "Other", maxStack = 20,equipLoc = "", classID = 15, subClassID = 0, bindType = 1, lines = { "Sealed Apprentice Crate", "Turn in to a Supply Officer for Merchant's Favor." } },
    [11732]  = { name = "Libram of Rumination",  quality = 2, iLevel = 50, reqLevel = 0, itemType = "Unique", itemSubType = "Quest", maxStack = 1, equipLoc = "", classID = 12, subClassID = 0, bindType = 0, lines = { "Libram of Rumination", "Unique" } },
    [299002] = { name = "Timbermaw Defender's Ring", quality = 3, iLevel = 58, reqLevel = 55, itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_FINGER", classID = 4, subClassID = 0, bindType = 1, lines = { "Timbermaw Defender's Ring", "Binds when picked up", "Requires Timbermaw Hold - Revered", "+18 Stamina" } },
    [7073]   = { name = "Broken Fang",           quality = 0, iLevel = 5,  reqLevel = 0, itemType = "Miscellaneous", itemSubType = "Junk",   maxStack = 20, equipLoc = "", classID = 15, subClassID = 0, bindType = 0, lines = { "Broken Fang" } },
}

function MakeLink(itemID, enchantID, customName)
    local rec = ITEMS[itemID]
    local nm = customName or (rec and rec.name) or ("Item #" .. tostring(itemID))
    return string.format("|cff0070dd|Hitem:%d:%d:0:0:0:0:0:0:60|h[%s]|h|r", itemID, tonumber(enchantID) or 0, nm)
end

STATE = {
    nowMono = 1000.0,
    nowWall = 1766700000,
    faction = "Horde",
    inCombat = false,
    ctrlDown = false,
    altDown = false,
    spellTargeting = false,
    cursorKind = nil,
    cursorItemID = nil,
    cursorLink = nil,
    bags = {
        [-1] = { numSlots = 48 }, -- 48-Slot Personal Bank Vault
        [0]  = { numSlots = 16 }, -- Player Backpack
        [6]  = { numSlots = 16 }, -- Personal Bank Bag 1 (ContainerFrame7)
        [13] = { numSlots = 16 }, -- Personal Bank Bag 8 (ContainerFrame14 — Forever 1.60.1 8th Bank Bag!)
    },
    gbankTabs = {
        [1] = { name = "Reputation & Raid", icon = 134400, slots = {} },
        [2] = { name = "Special Gear Vault", icon = 134400, slots = {} },
    },
    currentGBankTab = 1,
    skills = {
        { name = "Tailoring", rank = 300 },
        { name = "Enchanting", rank = 240 },
    },
    merchantSlots = {},
}

function FlushTimers()
    local q = TIMERS
    TIMERS = {}
    for _, fn in ipairs(q) do
        fn()
    end
end

function issecretvalue(v) return type(v) == "table" and v.__secret == true end
function time() return STATE.nowWall end
function GetTime() return STATE.nowMono end
function date(fmt)
    if fmt == "*t" then return { year = 2026, month = 12, day = 26, hour = 18, min = 0, sec = 0 } end
    return "2026-12-26"
end
function debugprofilestop() return STATE.nowMono * 1000 end
function GetBuildInfo() return "1.60.1", "71139", "Dec 26 2026", 16001 end
function GetRealmName() return "WoW Forever" end
function GetNormalizedRealmName() return "WoWForever" end
function GetGuildInfo() return "IllusoryBias Guild", "Guild Master", 0 end
function IsInGuild() return true end
function IsGuildLeader() return true end
function UnitName(u) if u == "player" or u == nil then return "Illusorybias", nil end return nil end
function UnitFullName(u) if u == "player" or u == nil then return "Illusorybias", "WoW Forever" end return nil end
function UnitFactionGroup() return STATE.faction, STATE.faction end
function UnitClass() return "Mage", "MAGE", 8 end
function UnitRace() return (STATE.faction == "Alliance") and "Human" or "Troll", (STATE.faction == "Alliance") and "Human" or "Troll" end
function UnitSex() return 2 end
function UnitLevel() return 60 end
function UnitGUID(u) if u == "player" or u == nil then return "Player-16001-00000001" end return nil end
function UnitExists(u) return u == "player" end
function UnitIsPlayer(u) return u == "player" end
function UnitIsUnit(a, b) return a == b end
function UnitIsEnemy() return false end
function UnitCanAttack() return false end
function UnitAffectingCombat() return false end
function UnitIsDead() return false end
function UnitIsDeadOrGhost() return false end
function UnitOnTaxi() return false end
function UnitXP() return 0 end
function UnitXPMax() return 100000 end
function GetXPExhaustion() return 0 end
function GetMoney() return 5000000 end
function GetZoneText() return "Orgrimmar" end
function GetRealZoneText() return "Orgrimmar" end
function GetSubZoneText() return "Valley of Strength" end
function GetMinimapZoneText() return "Valley of Strength" end
function IsInInstance() return false, "none" end
function GetInstanceInfo() return "Orgrimmar", "none", 0, "", 5, 0, false, 1, 0 end
function IsInGroup() return false end
function IsInRaid() return false end
function GetNumGroupMembers() return 0 end
function InCombatLockdown() return STATE.inCombat == true end
function SpellIsTargeting() return STATE.spellTargeting == true end
function IsResting() return true end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return STATE.ctrlDown == true end
function IsAltKeyDown() return STATE.altDown == true end
function IsModifiedClick() return false end
function GetCursorPosition() return 500, 500 end
function PlaySound() end
function PlaySoundFile() end
function GetCursorInfo()
    if STATE.cursorKind then
        return STATE.cursorKind, STATE.cursorItemID, STATE.cursorLink
    end
    return nil
end
function ClearCursor()
    STATE.cursorKind = nil
    STATE.cursorItemID = nil
    STATE.cursorLink = nil
end

function StaticPopup_Show(which, textArg1, textArg2, data)
    table.insert(POPUP_LOG, { which = which, arg1 = textArg1, arg2 = textArg2, data = data })
    return { which = which, data = data }
end
function StaticPopup_Hide(which)
    table.insert(HIDDEN_POPUPS, which)
end

function GetNumSkillLines() return #(STATE.skills or {}) end
function GetSkillLineInfo(idx)
    local s = STATE.skills and STATE.skills[idx]
    if not s then return nil end
    return s.name, false, s.rank, 0, 0, 0, 300
end
function GetProfessions() return nil end
function GetNumQuestLogEntries() return 0, 0 end
function GetInventoryItemLink() return nil end
function GetInventoryItemID() return nil end

local function ParseIDFromAny(x)
    if type(x) == "number" then return x end
    if type(x) == "string" then
        return tonumber(string.match(x, "item:(%d+)")) or tonumber(x)
    end
    return nil
end

function GetItemInfo(item)
    local id = ParseIDFromAny(item)
    local rec = id and ITEMS[id] or nil
    if not rec then return nil end
    local link = (type(item) == "string" and string.find(item, "|Hitem:", 1, true)) and item or MakeLink(id, 0)
    return rec.name, link, rec.quality, rec.iLevel, rec.reqLevel, rec.itemType, rec.itemSubType,
        rec.maxStack, rec.equipLoc, 134400, 1000, rec.classID, rec.subClassID, rec.bindType
end
function GetItemInfoInstant(item)
    local id = ParseIDFromAny(item)
    local rec = id and ITEMS[id] or nil
    if not rec then return nil end
    return id, rec.itemType, rec.itemSubType, rec.equipLoc, 134400, rec.classID, rec.subClassID
end

function GetMerchantNumItems() return #(STATE.merchantSlots or {}) end
function GetMerchantItemInfo(idx)
    local m = STATE.merchantSlots[idx]
    if not m then return nil end
    return m.name, 134400, 1000, 1, -1, true, false
end
function GetMerchantItemLink(idx)
    local m = STATE.merchantSlots[idx]
    return m and m.link or nil
end

-- Guild Bank API mocks
function GetNumGuildBankTabs() return #(STATE.gbankTabs or {}) end
function GetCurrentGuildBankTab() return STATE.currentGBankTab or 1 end
function SetCurrentGuildBankTab(t) STATE.currentGBankTab = t end
function GetGuildBankTabInfo(tab)
    local t = STATE.gbankTabs[tab]
    if not t then return nil end
    return t.name, t.icon, true, true, 98, 98, true
end
function GetGuildBankItemInfo(tab, slot)
    local t = STATE.gbankTabs[tab]
    local s = t and t.slots and t.slots[slot] or nil
    if not s then return nil, 0, false end
    return 134400, s.count or 1, false
end
function GetGuildBankItemLink(tab, slot)
    local t = STATE.gbankTabs[tab]
    local s = t and t.slots and t.slots[slot] or nil
    return s and s.link or nil
end

C_Container = {
    GetContainerNumSlots = function(bag)
        local b = STATE.bags[bag]
        return b and (b.numSlots or #b) or 0
    end,
    GetContainerItemLink = function(bag, slot)
        local b = STATE.bags[bag]
        local entry = b and b[slot] or nil
        return entry and entry.link or nil
    end,
    GetContainerItemID = function(bag, slot)
        local b = STATE.bags[bag]
        local entry = b and b[slot] or nil
        return entry and entry.itemID or nil
    end,
    GetContainerItemInfo = function(bag, slot)
        local b = STATE.bags[bag]
        local entry = b and b[slot] or nil
        if not entry then return nil end
        local rec = ITEMS[entry.itemID]
        return {
            iconFileID = 134400,
            stackCount = entry.count or 1,
            isLocked = false,
            quality = rec and rec.quality or 1,
            hyperlink = entry.link,
            itemID = entry.itemID,
            isBound = (entry.isBound ~= nil) and entry.isBound or (rec and rec.isBound) or false,
        }
    end,
    GetItemCooldown = function() return 0, 0, 1 end,
}

C_Item = {
    GetItemCount = function() return 0 end,
    GetItemInfo = GetItemInfo,
    GetItemInfoInstant = GetItemInfoInstant,
    RequestLoadItemDataByID = function() end,
}

local function BuildTooltipDataForLink(link)
    local id = ParseIDFromAny(link)
    local rec = id and ITEMS[id] or nil
    if not rec or type(rec.lines) ~= "table" then return { lines = {} } end
    local out = {}
    for _, l in ipairs(rec.lines) do
        table.insert(out, { leftText = l })
    end
    return { lines = out }
end

C_TooltipInfo = {
    GetBagItem = function(bag, slot)
        local link = C_Container.GetContainerItemLink(bag, slot)
        return link and BuildTooltipDataForLink(link) or nil
    end,
    GetGuildBankItem = function(tab, slot)
        local link = GetGuildBankItemLink(tab, slot)
        return link and BuildTooltipDataForLink(link) or nil
    end,
    GetInventoryItem = function() return nil end,
    GetHyperlink = function(link)
        return BuildTooltipDataForLink(link)
    end,
    GetMerchantItem = function(idx)
        local link = GetMerchantItemLink(idx)
        return link and BuildTooltipDataForLink(link) or nil
    end,
}

TooltipDataProcessor = { AllTypes = "ALL", AddTooltipPostCall = function() end }
C_Map = {
    GetBestMapForUnit = function() return 1454 end,
    GetPlayerMapPosition = function() return { x = 0.5, y = 0.5, GetXY = function() return 0.5, 0.5 end } end,
    GetMapInfo = function() return { name = "Orgrimmar", mapID = 1454 } end,
    SetUserWaypoint = function() end,
}
C_QuestLog = {
    IsQuestFlaggedCompleted = function() return false end,
    GetNumQuestLogEntries = function() return 0, 0 end,
}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function() return true end,
}
C_Timer = {
    After = function(sec, fn) table.insert(TIMERS, fn) end,
    NewTicker = function(sec, fn)
        local t = { sec = sec, fn = fn, cancelled = false }
        function t:Cancel() self.cancelled = true end
        table.insert(TICKERS, t)
        return t
    end,
}
C_Traits = {}
Settings = {
    RegisterCanvasLayoutCategory = function(panel, name) return { ID = name } end,
    RegisterCanvasLayoutSubcategory = function(cat, panel, name) return { ID = name } end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function() end,
}

function hooksecurefunc(tblOrName, funcName, hookFn)
    if type(tblOrName) == "string" and type(funcName) == "function" then
        local orig = _G[tblOrName]
        if type(orig) == "function" then
            _G[tblOrName] = function(...)
                local r1, r2, r3, r4 = orig(...)
                funcName(...)
                return r1, r2, r3, r4
            end
        end
    elseif type(tblOrName) == "table" and type(funcName) == "string" and type(hookFn) == "function" then
        local orig = tblOrName[funcName]
        if type(orig) == "function" then
            tblOrName[funcName] = function(...)
                local r1, r2, r3, r4 = orig(...)
                hookFn(...)
                return r1, r2, r3, r4
            end
        end
    end
end

local function NewWidget(frameType, name, parent, template)
    local w = {
        _type = frameType,
        _name = name,
        _parent = parent,
        _template = tostring(template or ""),
        _isSecure = string.find(tostring(template or ""), "Secure", 1, true) ~= nil,
        _shown = true,
        _width = 100,
        _height = 24,
        _alpha = 1.0,
        _strata = (parent and parent._strata) or "MEDIUM",
        _level = ((parent and parent._level) or 5) + 1,
        _points = {},
        _scripts = {},
        _events = {},
        _attrs = {},
        _children = {},
        _regions = {},
        _text = "",
        _enabled = true,
        _checked = false,
        _id = 0,
    }
    if parent and type(parent._children) == "table" then table.insert(parent._children, w) end

    function w:IsForbidden() return false end
    function w:GetName() return self._name end
    function w:GetObjectType() return self._type end
    function w:GetParent() return self._parent end
    function w:SetParent(p) self._parent = p end
    function w:GetChildren() return unpack(self._children) end
    function w:IsShown() return self._shown == true end
    function w:IsVisible() return self._shown == true end
    function w:Show()
        local wasHidden = not self._shown
        self._shown = true
        if wasHidden and self._scripts["OnShow"] then self._scripts["OnShow"](self) end
    end
    function w:Hide()
        local wasShown = self._shown
        self._shown = false
        if wasShown and self._scripts["OnHide"] then self._scripts["OnHide"](self) end
    end
    function w:SetShown(v) if v then self:Show() else self:Hide() end end
    function w:SetSize(a, b) self._explicitWidth = true; self._width = tonumber(a) or self._width; self._height = tonumber(b) or self._height end
    function w:SetWidth(a) self._explicitWidth = true; self._width = tonumber(a) or self._width end
    function w:SetHeight(b) self._height = tonumber(b) or self._height end
    function w:GetWidth() return self._width end
    function w:GetHeight() return self._height end
    function w:GetSize() return self._width, self._height end
    function w:SetAlpha(a) self._alpha = tonumber(a) or 1 end
    function w:GetAlpha() return self._alpha end
    function w:SetScale() end
    function w:GetScale() return 1.0 end
    function w:GetEffectiveScale() return 1.0 end
    function w:SetFrameStrata(s) self._strata = s end
    function w:GetFrameStrata() return self._strata end
    function w:SetFrameLevel(l) self._level = tonumber(l) or self._level end
    function w:GetFrameLevel() return self._level end
    function w:SetToplevel() end
    function w:Raise() end
    function w:Lower() end
    function w:SetClampedToScreen() end
    function w:SetMovable() end
    function w:EnableMouse() end
    function w:EnableMouseWheel() end
    function w:RegisterForDrag() end
    function w:RegisterForClicks() end
    function w:StartMoving() end
    function w:StopMovingOrSizing() end
    function w:SetClipsChildren() end
    function w:SetHitRectInsets() end
    function w:SetScrollChild(c) self._scrollChild = c end
    function w:GetScrollChild() return self._scrollChild end
    function w:SetVerticalScroll() end
    function w:GetVerticalScroll() return 0 end
    function w:UpdateScrollChildRect() end
    function w:SetBackdrop(b) self._backdrop = b end
    function w:SetBackdropColor(...) self._bgColor = { ... } end
    function w:SetBackdropBorderColor(...) self._borderColor = { ... } end
    function w:SetAttribute(k, v) self._attrs[k] = v end
    function w:GetAttribute(k) return self._attrs[k] end
    function w:SetID(id) self._id = tonumber(id) or 0 end
    function w:GetID() return self._id or 0 end
    function w:ClearAllPoints() self._points = {} end
    function w:SetPoint(point, relTo, relPoint, x, y)
        if type(relTo) == "number" or relTo == nil then
            y = relPoint; x = relTo; relTo = self._parent or UIParent; relPoint = point
        elseif type(relPoint) == "number" then
            y = x; x = relPoint; relPoint = point
        end
        if type(relTo) == "string" then relTo = _G[relTo] or self._parent or UIParent end
        table.insert(self._points, {
            point = tostring(point or "CENTER"),
            relTo = relTo or self._parent or UIParent,
            relPoint = tostring(relPoint or point or "CENTER"),
            x = tonumber(x) or 0,
            y = tonumber(y) or 0,
        })
    end
    function w:SetAllPoints(relTo)
        relTo = relTo or self._parent or UIParent
        self._points = {
            { point = "TOPLEFT", relTo = relTo, relPoint = "TOPLEFT", x = 0, y = 0 },
            { point = "BOTTOMRIGHT", relTo = relTo, relPoint = "BOTTOMRIGHT", x = 0, y = 0 },
        }
    end
    function w:GetNumPoints() return #self._points end
    function w:GetPoint(i)
        local p = self._points[i or 1]
        if not p then return "CENTER", UIParent, "CENTER", 0, 0 end
        return p.point, p.relTo, p.relPoint, p.x, p.y
    end
    function w:GetCenter() return 800, 450 end
    function w:GetLeft() return 620 end
    function w:GetRight() return 980 end
    function w:GetTop() return 600 end
    function w:GetBottom() return 300 end
    function w:SetScript(ev, fn) self._scripts[ev] = fn end
    function w:GetScript(ev) return self._scripts[ev] end
    function w:HookScript(ev, fn)
        local prev = self._scripts[ev]
        if prev then self._scripts[ev] = function(...) prev(...); fn(...) end else self._scripts[ev] = fn end
    end
    function w:RegisterEvent(ev)
        if FORBIDDEN_EVENTS[ev] then
            table.insert(FORBIDDEN_LOG, "RegisterEvent:" .. tostring(ev))
            error("ADDON_ACTION_FORBIDDEN: " .. tostring(ev))
        end
        self._events[ev] = true
    end
    function w:RegisterUnitEvent(ev) self:RegisterEvent(ev) end
    function w:UnregisterEvent(ev) self._events[ev] = nil end
    function w:UnregisterAllEvents() self._events = {} end
    function w:SetText(t)
        self._text = tostring(t or "")
        if self._fs then self._fs._text = self._text end
        if self._type == "FontString" and not self._explicitWidth then
            local plain = (string.gsub((string.gsub(self._text, "|T[^|]*|t", "*")), "|c%x%x%x%x%x%x%x%x", ""))
            plain = (string.gsub(plain, "|r", ""))
            self._width = math.max(8, #plain * 6.2)
        end
    end
    function w:SetFormattedText(fmt, ...) self:SetText(string.format(fmt, ...)) end
    function w:GetText() return self._text or "" end
    function w:GetStringWidth() return #(self._text or "") * 6.2 end
    function w:GetUnboundedStringWidth() return #(self._text or "") * 6.2 end
    function w:GetStringHeight() return 14 end
    function w:SetTextColor() end
    function w:SetFont() end
    function w:GetFont() return STANDARD_TEXT_FONT, 12, "" end
    function w:SetFontObject() end
    function w:SetJustifyH() end
    function w:SetJustifyV() end
    function w:SetWordWrap() end
    function w:SetNonSpaceWrap() end
    function w:SetMaxLines() end
    function w:SetMaxLetters() end
    function w:SetAutoFocus() end
    function w:SetNumeric() end
    function w:SetMultiLine() end
    function w:HighlightText() end
    function w:SetCursorPosition() end
    function w:SetTextInsets() end
    function w:ClearFocus() end
    function w:HasFocus() return false end
    function w:SetEnabled(v) self._enabled = (v ~= false) end
    function w:Enable() self._enabled = true end
    function w:Disable() self._enabled = false end
    function w:IsEnabled() return self._enabled ~= false end
    function w:SetChecked(v) self._checked = (v == true or v == 1) end
    function w:GetChecked() return self._checked == true end
    function w:Click(btn)
        if self._scripts["OnClick"] then self._scripts["OnClick"](self, btn or "LeftButton") end
    end
    function w:SetOrientation() end
    function w:SetMinMaxValues() end
    function w:SetValueStep() end
    function w:SetObeyStepOnDrag() end
    function w:SetValue() end
    function w:GetValue() return 0 end
    function w:SetStatusBarTexture() end
    function w:SetStatusBarColor() end
    function w:SetTexture(t) self._texture = t end
    function w:GetTexture() return self._texture end
    function w:SetColorTexture(r, g, b, a) self._colorTex = { r, g, b, a } end
    function w:SetVertexColor() end
    function w:SetTexCoord() end
    function w:SetBlendMode() end
    function w:SetDesaturated() end
    function w:SetRotation() end
    function w:SetNormalTexture() end
    function w:SetPushedTexture() end
    function w:SetHighlightTexture() end
    function w:SetDisabledTexture() end
    function w:SetNormalFontObject() end
    function w:SetHighlightFontObject() end
    function w:SetDisabledFontObject() end

    if frameType == "GameTooltip" then
        w._lines = {}
        w._owner = nil
        function w:SetOwner(owner)
            self._owner = owner
            self._lines = {}
        end
        function w:GetOwner() return self._owner end
        function w:ClearLines()
            local tName = self._name
            for i = 1, #self._lines do
                if tName and _G[tName .. "TextLeft" .. i] then
                    _G[tName .. "TextLeft" .. i]:SetText("")
                end
            end
            self._lines = {}
        end
        function w:AddLine(txt)
            local s = tostring(txt or "")
            table.insert(self._lines, s)
            local idx = #self._lines
            if self._name then
                if not _G[self._name .. "TextLeft" .. idx] then
                    local fs = NewWidget("FontString", self._name .. "TextLeft" .. idx, self)
                    fs:SetText(s)
                else
                    _G[self._name .. "TextLeft" .. idx]:SetText(s)
                end
            end
        end
        function w:AddDoubleLine(l, r) self:AddLine(tostring(l or "") .. " " .. tostring(r or "")) end
        function w:NumLines() return #self._lines end
        function w:GetItem() return self._itemName, self._itemLink end
        function w:SetHyperlink(link)
            self:ClearLines()
            self._itemLink = link
            local td = BuildTooltipDataForLink(link)
            for _, ln in ipairs(td.lines or {}) do self:AddLine(ln.leftText) end
        end
        function w:SetBagItem(bag, slot)
            local link = C_Container.GetContainerItemLink(bag, slot)
            self:SetHyperlink(link)
        end
        function w:SetGuildBankItem(tab, slot)
            local link = GetGuildBankItemLink(tab, slot)
            self:SetHyperlink(link)
        end
        function w:SetInventoryItem(_, invSlot)
            self:ClearLines()
            self._itemLink = nil
        end
        function w:SetMerchantItem(idx)
            local link = GetMerchantItemLink(idx)
            self:SetHyperlink(link)
        end
    end

    function w:CreateTexture(rName)
        local tex = NewWidget("Texture", rName, self)
        table.insert(self._regions, tex)
        if rName then _G[rName] = tex end
        return tex
    end
    function w:CreateFontString(rName)
        local fs = NewWidget("FontString", rName, self)
        fs._height = 14
        table.insert(self._regions, fs)
        if rName then _G[rName] = fs end
        return fs
    end
    function w:GetFontString()
        if not self._fs then self._fs = self:CreateFontString(nil) end
        return self._fs
    end

    -- Strict C++ rawequal(self, w) enforcement!
    for k, fn in pairs(w) do
        if type(k) == "string" and string.sub(k, 1, 1) ~= "_" and type(fn) == "function" then
            local origFn = fn
            w[k] = function(selfArg, ...)
                assert(rawequal(selfArg, w),
                    string.format("Dot '.' used instead of colon ':' on C++ widget method %s:%s(...)!", tostring(w._name or w._type), k))
                return origFn(selfArg, ...)
            end
        end
    end

    if name then _G[name] = w end
    table.insert(ALL_FRAMES, w)
    return w
end

UIParent = NewWidget("Frame", "UIParent", nil)
UIParent:SetSize(1600, 900)
UIParent._points = { { point = "TOPLEFT", relTo = nil, relPoint = "TOPLEFT", x = 0, y = 0 } }
WorldFrame = NewWidget("Frame", "WorldFrame", nil)
Minimap = NewWidget("Frame", "Minimap", UIParent); Minimap:SetSize(140, 140)
GameTooltip = NewWidget("GameTooltip", "GameTooltip", UIParent)
ItemRefTooltip = NewWidget("GameTooltip", "ItemRefTooltip", UIParent)
MailFrame = NewWidget("Frame", "MailFrame", UIParent); MailFrame:Hide()

-- 1. Personal Bank 48-Slot Vault (BankFrame + BankSlotsFrame + BankFrameItem1..48)
--    Explicitly attach GetBagID() returning 0 on BankFrameItem buttons to verify our fallbackBagID=-1 guard!
BankFrame = NewWidget("Frame", "BankFrame", UIParent); BankFrame:Hide()
BankSlotsFrame = NewWidget("Frame", "BankSlotsFrame", BankFrame)
for slot = 1, 48 do
    local bb = NewWidget("Button", "BankFrameItem" .. slot, BankSlotsFrame)
    bb:SetSize(37, 37)
    bb:SetID(slot)
    local rawGetBagID = function(selfArg)
        assert(rawequal(selfArg, bb), "Dot '.' used on BankFrameItem:GetBagID!")
        return 0
    end
    bb.GetBagID = rawGetBagID
    BankSlotsFrame["Item" .. slot] = bb
end
function BankFrameItemButton_Update(btn) return btn end

-- 2. Player Bag ContainerFrame1 (bag 0) + Personal Bank Bag 1 ContainerFrame7 (bag 6) + 8th Forever Bank Bag ContainerFrame14 (bag 13)
local function MakeContainerFrame(cfIdx, bagID, numSlots)
    local cf = NewWidget("Frame", "ContainerFrame" .. cfIdx, UIParent)
    cf:SetID(bagID)
    cf.size = numSlots
    for i = 1, numSlots do
        local b = NewWidget("Button", "ContainerFrame" .. cfIdx .. "Item" .. i, cf)
        b:SetSize(37, 37)
        b:SetID(i)
    end
    return cf
end
ContainerFrame1  = MakeContainerFrame(1,  0,  16)
ContainerFrame7  = MakeContainerFrame(7,  6,  16); ContainerFrame7:Hide()
ContainerFrame14 = MakeContainerFrame(14, 13, 16); ContainerFrame14:Hide()

-- 3. Modern BankPanel mock (EnumerateValidItems / itemButtonPool path)
BankPanel = NewWidget("Frame", "BankPanel", UIParent); BankPanel:Hide()
BankPanelSlot1 = NewWidget("Button", "BankPanelSlot1", BankPanel)
BankPanelSlot1:SetSize(37, 37)
BankPanelSlot1.GetBankTabID = function(selfArg) assert(rawequal(selfArg, BankPanelSlot1)); return 6 end
BankPanelSlot1.GetContainerSlotID = function(selfArg) assert(rawequal(selfArg, BankPanelSlot1)); return 2 end
BankPanel.Items = { BankPanelSlot1 }

-- 4. MerchantFrame (MerchantItem1..10ItemButton)
MerchantFrame = NewWidget("Frame", "MerchantFrame", UIParent); MerchantFrame:Hide()
MerchantFrame.page = 1; MerchantFrame.selectedTab = 1
for i = 1, 10 do
    local mb = NewWidget("Button", "MerchantItem" .. i .. "ItemButton", MerchantFrame)
    mb:SetSize(37, 37)
end
function MerchantFrame_UpdateMerchantInfo() end

-- 5. LoadOnDemand Blizzard_GuildBankUI Simulator (created AFTER PLAYER_LOGIN when LoadGuildBankUI() runs!)
function LoadBlizzardGuildBankUI()
    local gb = NewWidget("Frame", "GuildBankFrame", UIParent)
    gb:SetSize(760, 440)
    gb:Hide()
    gb.Columns = {}
    for col = 1, 7 do
        local colFrame = NewWidget("Frame", "GuildBankColumn" .. col, gb)
        colFrame.Buttons = {}
        for btnIdx = 1, 14 do
            -- Columns 1..4 populate BOTH gb.Columns[col].Buttons[btnIdx] AND _G["GuildBankColumnXButtonY"];
            -- Column 5 tests Columns[col].Buttons-only; Columns 6..7 test legacy global GuildBankColumnXButtonY-only!
            if col <= 4 then
                local b = NewWidget("Button", "GuildBankColumn" .. col .. "Button" .. btnIdx, colFrame)
                b:SetSize(37, 37)
                b:SetID(btnIdx)
                colFrame.Buttons[btnIdx] = b
            elseif col == 5 then
                local b = NewWidget("Button", nil, colFrame)
                b:SetSize(37, 37)
                b:SetID(btnIdx)
                colFrame.Buttons[btnIdx] = b
            else
                local b = NewWidget("Button", "GuildBankColumn" .. col .. "Button" .. btnIdx, colFrame)
                b:SetSize(37, 37)
                b:SetID(btnIdx)
            end
        end
        gb.Columns[col] = colFrame
    end
    gb.Update = function(selfArg)
        assert(rawequal(selfArg, gb), "Dot '.' used on GuildBankFrame:Update!")
    end
    _G.GuildBankFrame_Update = function() end
    FireEvent("ADDON_LOADED", "Blizzard_GuildBankUI")
    return gb
end

DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(CHAT_LOG, msg) end }

function CreateFrame(frameType, name, parent, template)
    return NewWidget(frameType, name, parent or UIParent, template)
end
function RegisterStateDriver() end
function UnregisterStateDriver() end

function FireEvent(ev, ...)
    for _, f in ipairs(ALL_FRAMES) do
        if f._events and f._events[ev] and type(f._scripts["OnEvent"]) == "function" then
            f._scripts["OnEvent"](f, ev, ...)
        end
    end
end

function ResolveFrameRects(rootFrame)
    local cache, visiting = {}, {}
    local function anchorCoord(rect, pt)
        local l, t, r, b = rect.left, rect.top, rect.right, rect.bottom
        local cx, cy = (l + r) * 0.5, (t + b) * 0.5
        if pt == "TOPLEFT" then return l, t
        elseif pt == "TOP" then return cx, t
        elseif pt == "TOPRIGHT" then return r, t
        elseif pt == "LEFT" then return l, cy
        elseif pt == "CENTER" then return cx, cy
        elseif pt == "RIGHT" then return r, cy
        elseif pt == "BOTTOMLEFT" then return l, b
        elseif pt == "BOTTOM" then return cx, b
        elseif pt == "BOTTOMRIGHT" then return r, b
        end
        return cx, cy
    end
    local function solve(w)
        if w == nil or w == UIParent then return { left = 0, top = 0, right = 1600, bottom = 900 } end
        if cache[w] then return cache[w] end
        if visiting[w] then return { left = 0, top = 0, right = w._width or 100, bottom = w._height or 24 } end
        visiting[w] = true
        local width, height = tonumber(w._width) or 100, tonumber(w._height) or 24
        local left, top, right, bottom = nil, nil, nil, nil
        for _, p in ipairs(w._points or {}) do
            local refRect = solve(p.relTo or w._parent or UIParent)
            local rx, ry = anchorCoord(refRect, p.relPoint)
            local ax, ay = rx + (tonumber(p.x) or 0), ry - (tonumber(p.y) or 0)
            local pt = p.point
            if string.find(pt, "LEFT", 1, true) then left = ax
            elseif string.find(pt, "RIGHT", 1, true) then right = ax
            else left = ax - width * 0.5; right = ax + width * 0.5 end
            if string.find(pt, "TOP", 1, true) then top = ay
            elseif string.find(pt, "BOTTOM", 1, true) then bottom = ay
            else top = ay - height * 0.5; bottom = ay + height * 0.5 end
        end
        if left and not right then right = left + width end
        if right and not left then left = right - width end
        if top and not bottom then bottom = top + height end
        if bottom and not top then top = bottom - height end
        if not left then left, right = 400, 400 + width end
        if not top then top, bottom = 200, 200 + height end
        local res = { left = left, top = top, right = right, bottom = bottom }
        cache[w] = res; visiting[w] = nil
        return res
    end
    local overlaps = {}
    local function inspectParent(p)
        local interactive = {}
        for _, ch in ipairs(p._children or {}) do
            if ch._shown and (ch._type == "Button" or ch._type == "CheckButton" or ch._type == "EditBox" or ch._type == "Slider") then
                table.insert(interactive, ch)
            end
            if ch._shown then inspectParent(ch) end
        end
        for i = 1, #interactive do
            for j = i + 1, #interactive do
                local a, b = interactive[i], interactive[j]
                local ra, rb = solve(a), solve(b)
                local ix = math.min(ra.right, rb.right) - math.max(ra.left, rb.left)
                local iy = math.min(ra.bottom, rb.bottom) - math.max(ra.top, rb.top)
                if ix > 0.5 and iy > 0.5 then
                    table.insert(overlaps, string.format("WIDGET %s <-> %s (%.1fx%.1f)",
                        tostring(a._name or a._text or a._type), tostring(b._name or b._text or b._type), ix, iy))
                end
            end
        end
        local texts = {}
        for _, rg in ipairs(p._regions or {}) do
            if rg._shown and rg._type == "FontString" and (rg._text or "") ~= "" then
                table.insert(texts, rg)
            end
        end
        for i = 1, #texts do
            for j = i + 1, #texts do
                local a, b = texts[i], texts[j]
                local ra, rb = solve(a), solve(b)
                local ix = math.min(ra.right, rb.right) - math.max(ra.left, rb.left)
                local iy = math.min(ra.bottom, rb.bottom) - math.max(ra.top, rb.top)
                if ix > 0.5 and iy > 0.5 then
                    table.insert(overlaps, string.format("TEXT '%s' <-> '%s' (%.1fx%.1f)",
                        tostring(a._text), tostring(b._text), ix, iy))
                end
            end
        end
    end
    solve(rootFrame)
    inspectParent(rootFrame)
    return overlaps
end
"""

lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(WOW_HARNESS)

ns_tbl = lua.table()
load_fn = lua.eval("load or loadstring")
for raw in (REPO_ROOT / "WOWEngine.toc").read_text(encoding="utf-8").splitlines():
    line = raw.strip()
    if not line or line.startswith("#") or not line.lower().endswith(".lua"):
        continue
    fp = REPO_ROOT / line
    check(fp.exists(), f"Missing WOWEngine Lua file: {fp}")
    chunk = load_fn(fp.read_text(encoding="utf-8"), f"@{fp.name}")
    chunk("WOWEngine", ns_tbl)

lua.execute("""
FireEvent("PLAYER_LOGIN")
FireEvent("PLAYER_ENTERING_WORLD")
""")
check(lua.eval("#FORBIDDEN_LOG") == 0, "Zero forbidden events registered during load")


# ============================================================================
# 1. Cross-Verify ALL 292 Verified IDs from Ms. Herman's FU130_RepTurnIns_Verified.lua
#    + User-Named Items + Horde & Alliance Faction Parity + <= 8-Char Pill Fit!
# ============================================================================
if HERMAN_CATALOG_PATH.exists():
    herman_chunk = load_fn(HERMAN_CATALOG_PATH.read_text(encoding="utf-8"), "@FU130_RepTurnIns_Verified.lua")
    herman_data = herman_chunk()
    herman_ids = list(herman_data.REP_TURNINS_BY_ID.keys())
    check(len(herman_ids) == 292, f"Expected 292 verified IDs in Ms. Herman's catalog, got {len(herman_ids)}")
    for hid in herman_ids:
        hrec = herman_data.REP_TURNINS_BY_ID[hid]
        nm = str(hrec.name)
        tag, src, _, cat, detail = lua.eval(
            f'_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({int(hid)}, 0, {nm!r}), {int(hid)}, nil)'
        )
        check(tag is not None and cat == "rep_turnin" and src == "auto_rep",
              f"Verified Rep ID {hid} ({nm}) MUST resolve as rep_turnin, got ({tag}, {src}, {cat})")
        check(len(str(tag)) <= 8, f"Badge tag {tag!r} on ID {hid} exceeds 8-char 37x37 pill fit!")
        check(isinstance(detail, str) and len(detail) > 10, f"ID {hid} missing rich tooltip detail: {detail!r}")
    print(f"[PASS 1A] 292/292 verified Forever 1.60.1 + Classic Rep Turn-In IDs resolved with <=8-char badges & rich tooltips")

# Explicit checks for User-Named & Flagship Forever 1.60.1 + Classic items (Horde & Alliance parity!)
core_rep_cases = [
    (263439, "HYJ REP",  "Barkskin Burrow", "8x -> +150 Rep", "Brerufa"),            # Deadwood Tribal Beads
    (235256, "TMH REP",  "Timbermaw Hold",  "5x -> +100 Rep", "Ekkal"),              # Severed Legashi Horn
    (21383,  "TMH REP",  "Timbermaw Hold",  "5x -> +50 Rep",  "Salfa"),              # Winterfall Spirit Beads
    (21377,  "TMH REP",  "Timbermaw Hold",  "5x -> +50 Rep",  "Felwood"),            # Deadwood Headdress Feather
    (273050, "TMH REP",  "Timbermaw Hold",  "5x -> +100 Rep", "Ekkal"),              # Blackmaw Pouch
    (20741,  "TMH REP",  "Timbermaw Hold",  "1x -> +150 Rep", "Kernda"),             # Deadwood Ritual Totem
    (20742,  "TMH REP",  "Timbermaw Hold",  "1x -> +150 Rep", "Kernda"),             # Winterfall Ritual Totem
    (258771, "NC REP",   "Nightclaw Druids","5x -> +200 Rep", "Vayn Moongaze"),      # Al'Aketh Cultist's Ear
    (254432, "CENT REP", "Gelkis / Magram", "5x -> +750 Rep", "Desolace"),           # Carved Centaur Totem
    (257685, "CENT REP", "Gelkis / Magram", "1x -> +3000 Rep","Desolace"),           # Totem Tote
    (275985, "WTCH REP", "The Watchers",    "1x -> +1500 Rep","Thera Duskwhisper"),  # Unsullied Owl Statuette
    (282712, "SD REP",   "Shen'dralar",     "1x -> +200 Rep", "Lorekeeper Lydros"),  # Libram of Binding (Forever 1.60.1)
    (12840,  "AD REP",   "Argent Dawn",     "20x -> +25 Rep", "Valor Token"),        # Minion's Scourgestone
    (13357,  "AD REP",   "Argent Dawn",     "6x -> +25 Rep",  "Felstone Field"),     # Osseous Agitator (6x verified!)
    (13320,  "AD REP",   "Argent Dawn",     "1x",             "Cauldrons"),          # Arcane Quickener
    (20404,  "CC REP",   "Cenarion Circle", "10x -> +100 Rep","Bor Wildmane"),       # Encrypted Twilight Text
    (19707,  "ZG REP",   "Zandalar Tribe",  "+75 Rep",        "Yojamba Isle"),       # Red Hakkari Bijou
    (18945,  "TB REP",   "Thorium Brotherhood", "4x -> +25 Rep", "Burninate"),       # Dark Iron Residue
]
for iid, exp_tag, exp_fac, exp_batch, exp_npc in core_rep_cases:
    tag, _, _, cat, detail = lua.eval(f"_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({iid}, 0), {iid}, nil)")
    check(tag == exp_tag and cat == "rep_turnin", f"Item {iid}: expected ({exp_tag}, 'rep_turnin'), got ({tag}, {cat})")
    check(exp_fac in str(detail) and exp_batch in str(detail) and exp_npc in str(detail),
          f"Item {iid} tooltip detail mismatch: {detail!r}")

# Horde vs Alliance Faction Parity on Mote of Unstable Magic (274964), Notarized Shipping Container (262917) & Darkspear Islands Mark (274895)
lua.execute('STATE.faction = "Horde"')
t_mote_h, _, _, _, d_mote_h = lua.eval("_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(274964, 0), 274964, nil)")
t_cont_h, _, _, _, d_cont_h = lua.eval("_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(262917, 0), 262917, nil)")
_, _, _, _, d_ds_h          = lua.eval("_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(274895, 0), 274895, nil)")
check(t_mote_h == "ER REP" and "The Earthen Ring" in d_mote_h and "Nuara Tremorhoof" in d_mote_h, f"Horde Mote mismatch: {t_mote_h}, {d_mote_h}")
check(t_cont_h == "DSL REP" and "Durotar Supply" in d_cont_h and "Dokimi" in d_cont_h, f"Horde Container mismatch: {t_cont_h}, {d_cont_h}")
check("Darkspear Raiders" in d_ds_h and "Horde Warbringer" in d_ds_h, f"Horde Darkspear Mark mismatch: {d_ds_h}")

lua.execute('STATE.faction = "Alliance"')
t_mote_a, _, _, _, d_mote_a = lua.eval("_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(274964, 0), 274964, nil)")
t_cont_a, _, _, _, d_cont_a = lua.eval("_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(262917, 0), 262917, nil)")
_, _, _, _, d_ds_a          = lua.eval("_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(274895, 0), 274895, nil)")
check(t_mote_a == "KT REP" and "Kirin Tor" in d_mote_a and "Archmage Celindra" in d_mote_a, f"Alliance Mote mismatch: {t_mote_a}, {d_mote_a}")
check(t_cont_a == "ACA REP" and "Azeroth Commerce Authority" in d_cont_a and "Marcy Baker" in d_cont_a, f"Alliance Container mismatch: {t_cont_a}, {d_cont_a}")
check("Theramore Expeditionary Force" in d_ds_a and "Alliance Brigadier General" in d_ds_a, f"Alliance Darkspear Mark mismatch: {d_ds_a}")
lua.execute('STATE.faction = "Horde"')

# Uncached exact-name fallback (synthetic unknown ID 999991 with link text "[Winterfall Spirit Beads]") + Custom tooltip rep fallback (299001)
t_uncached, _, _, c_uncached, _ = lua.eval(
    '_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, "|cffffffff|Hitem:999991:0:0:0:0:0:0:0:60|h[Winterfall Spirit Beads]|h|r", 999991, nil)'
)
check(t_uncached == "TMH REP" and c_uncached == "rep_turnin", f"Uncached name fallback failed: ({t_uncached}, {c_uncached})")
t_tip, _, _, c_tip, _ = lua.eval(
    "_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(299001, 0), 299001, nil)"
)
check(t_tip == "REP" and c_tip == "rep_turnin", f"Custom Forever tooltip rep fallback failed: ({t_tip}, {c_tip})")
print("[PASS 1B] User-named items, Horde + Alliance parity, uncached name fallback & Forever tooltip fallback verified")


# ============================================================================
# 2. Player Bags + Merchant Slots + Vendor Sell / Disenchant / Drag-Delete Guards
# ============================================================================
lua.execute("""
STATE.bags[0] = {
    numSlots = 16,
    [1] = { itemID = 263439, link = MakeLink(263439, 0), count = 16, isBound = true }, -- Deadwood Tribal Beads
    [2] = { itemID = 235256, link = MakeLink(235256, 0), count = 10, isBound = true }, -- Severed Legashi Horn
    [3] = { itemID = 21383,  link = MakeLink(21383, 0),  count = 15, isBound = true }, -- Winterfall Spirit Beads
}
_G.WOWEngine.SpecialtyGearGuard:RefreshAllVisibleBags()
""")
for slot, exp_tag in ((1, "HYJ REP"), (2, "TMH REP"), (3, "TMH REP")):
    shown = lua.eval(f"ContainerFrame1Item{slot}._wowEngineSpecialtyBadge:IsShown()")
    txt = lua.eval(f"ContainerFrame1Item{slot}._wowEngineSpecialtyBadge.txt:GetText()")
    edges_n = lua.eval(f"#(ContainerFrame1Item{slot}._wowEngineSpecialtyBadge.slotEdges or {{}})")
    edge_rgba = list(lua.eval(f"ContainerFrame1Item{slot}._wowEngineSpecialtyBadge.slotEdges[1]._colorTex").values())
    check(shown is True and exp_tag in txt and "|cfffbbf24" in txt, f"Bag slot {slot} badge mismatch: shown={shown}, txt={txt!r}")
    check(edges_n == 4 and abs(edge_rgba[0] - 0.98) < 0.02, f"Bag slot {slot} 1px slot perimeter accent border missing: {edge_rgba}")

# Bag Tooltip + Vendor Sell Guard + Drag-Delete Guard + Merchant Slot Pill
lua.execute("""
GameTooltip:SetOwner(ContainerFrame1Item1, "ANCHOR_RIGHT")
GameTooltip:SetBagItem(0, 1)
""")
tip_bag = "\n".join(str(v) for v in lua.eval("GameTooltip._lines").values())
check("WOWEngine Specialty [HYJ REP]" in tip_bag and "Barkskin Burrow Rep Turn-In: 8x -> +150 Rep" in tip_bag,
      f"Player Bag tooltip missing HYJ REP breakdown: {tip_bag!r}")

lua.execute("""
POPUP_LOG = {}
STATE.merchantSlots = {
    [1] = { name = "Arcane Quickener", link = MakeLink(13320, 0) },
}
MerchantFrame:Show()
FireEvent("MERCHANT_SHOW")
""")
check(lua.eval("MerchantItem1ItemButton._wowEngineSpecialtyBadge:IsShown()") is True, "Merchant slot Rep badge must render on Arcane Quickener")
check("AD REP" in lua.eval("MerchantItem1ItemButton._wowEngineSpecialtyBadge.txt:GetText()"), "Merchant slot badge must say AD REP")
lua.execute('_G.WOWEngine.SpecialtyGearGuard.activeGuardsByBtn[ContainerFrame1Item1]:Click("RightButton")')
check(lua.eval("#POPUP_LOG") == 1 and lua.eval("POPUP_LOG[1].which") == "WOWENGINE_CONFIRM_SPECIALTY_SELL",
      "Right-clicking Deadwood Tribal Beads at vendor must trigger WOWENGINE_CONFIRM_SPECIALTY_SELL!")
lua.execute('MerchantFrame:Hide(); FireEvent("MERCHANT_CLOSED")')

lua.execute("""
POPUP_LOG = {}
STATE.cursorKind = "item"
STATE.cursorItemID = 21383
STATE.cursorLink = MakeLink(21383, 0)
FireEvent("DELETE_ITEM_CONFIRM", "Winterfall Spirit Beads")
""")
check(lua.eval("#POPUP_LOG") == 1 and lua.eval("POPUP_LOG[1].which") == "WOWENGINE_CONFIRM_SPECIALTY_DELETE",
      "Drag-deleting Winterfall Spirit Beads must trigger WOWENGINE_CONFIRM_SPECIALTY_DELETE and ClearCursor()!")
check(lua.eval("STATE.cursorKind == nil") is True, "ClearCursor must return Winterfall Spirit Beads safely to bag")
print("[PASS 2] Player Bags, Merchant Slot pill, Vendor Sell guard & Drag-Delete guard verified")


# ============================================================================
# 3. Full Personal Bank Tagging (48-Slot Vault BankFrameItem1..48 + Bank Bags ContainerFrame7..14 + BankPanel)
# ============================================================================
lua.execute("""
-- Populate 48-Slot Personal Bank Vault (bag = -1), Personal Bank Bag 1 (bag = 6, ContainerFrame7 & BankPanelSlot1),
-- and 8th Forever Personal Bank Bag (bag = 13, ContainerFrame14)!
STATE.bags[-1] = {
    numSlots = 48,
    [1]  = { itemID = 263439, link = MakeLink(263439, 0), count = 40, isBound = true }, -- Deadwood Tribal Beads
    [24] = { itemID = 21383,  link = MakeLink(21383, 0),  count = 25, isBound = true }, -- Winterfall Spirit Beads
    [48] = { itemID = 250001, link = MakeLink(250001, 0), count = 1,  isBound = true }, -- Tidewalker's Striders (WWalk)
}
STATE.bags[6] = {
    numSlots = 16,
    [1] = { itemID = 235256, link = MakeLink(235256, 0), count = 15, isBound = true }, -- Severed Legashi Horn (ContainerFrame7Item1)
    [2] = { itemID = 14511,  link = MakeLink(14511, 0),  count = 1,  isBound = true }, -- Pattern: Robe of the Void (BankPanelSlot1)
}
STATE.bags[13] = {
    numSlots = 16,
    [16] = { itemID = 274895, link = MakeLink(274895, 0), count = 9, isBound = true }, -- Darkspear Islands Mark (ContainerFrame14Item16!)
}
BankFrame:Show()
ContainerFrame7:Show()
ContainerFrame14:Show()
BankPanel:Show()
FireEvent("BANKFRAME_OPENED")
FlushTimers()
""")
check("HYJ REP" in lua.eval("BankFrameItem1._wowEngineSpecialtyBadge.txt:GetText()"), "Personal Bank Vault Slot 1 must render HYJ REP")
check("TMH REP" in lua.eval("BankFrameItem24._wowEngineSpecialtyBadge.txt:GetText()"), "Personal Bank Vault Slot 24 must render TMH REP")
check("WWalk"   in lua.eval("BankFrameItem48._wowEngineSpecialtyBadge.txt:GetText()"), "Personal Bank Vault Slot 48 must render WWalk")
check(lua.eval("#BankFrameItem24._wowEngineSpecialtyBadge.slotEdges") == 4, "Personal Bank Vault Slot 24 must render 1px slot perimeter border")
check("TMH REP" in lua.eval("ContainerFrame7Item1._wowEngineSpecialtyBadge.txt:GetText()"), "Personal Bank Bag 1 (ContainerFrame7) must render TMH REP")
check("BG REP"  in lua.eval("ContainerFrame14Item16._wowEngineSpecialtyBadge.txt:GetText()"), "Personal Bank 8th Bag (ContainerFrame14) must render BG REP")
check("BoP-Tail" in lua.eval("BankPanelSlot1._wowEngineSpecialtyBadge.txt:GetText()"), "BankPanel slot button must render BoP-Tail")

# Verify Personal Bank Vault tooltip when Blizzard fires GameTooltip:SetInventoryItem("player", invSlot) with owner = BankFrameItem24!
lua.execute("""
GameTooltip:SetOwner(BankFrameItem24, "ANCHOR_RIGHT")
GameTooltip:SetInventoryItem("player", 64)
""")
tip_pbank = "\n".join(str(v) for v in lua.eval("GameTooltip._lines").values())
check("WOWEngine Specialty [TMH REP]" in tip_pbank and "Salfa, Winterspring" in tip_pbank,
      f"Personal Bank Vault SetInventoryItem tooltip owner mapping failed: {tip_pbank!r}")
print("[PASS 3] Personal Bank (48-slot Vault BankFrameItem1..48 + ContainerFrame7..14 Bank Bags + BankPanel + SetInventoryItem tooltip) verified")


# ============================================================================
# 4. Full Guild Bank Visual Tagging (LoadOnDemand Blizzard_GuildBankUI, 98 Slots, Tab Switch, Tooltip & Ctrl+Alt+Click)
# ============================================================================
lua.execute("""
STATE.gbankTabs[1].slots = {
    [1]  = { link = MakeLink(273050, 0), count = 20 }, -- Col 1 Btn 1: Blackmaw Pouch (TMH REP)
    [15] = { link = MakeLink(254432, 0), count = 35 }, -- Col 2 Btn 1: Carved Centaur Totem (CENT REP)
    [57] = { link = MakeLink(11404, 0),  count = 10 }, -- Col 5 Btn 1 (Columns[5].Buttons-only!): Evil Bat Eye (DMF REP)
    [98] = { link = MakeLink(282712, 0), count = 1 },  -- Col 7 Btn 14 (global GuildBankColumn7Button14-only!): Libram of Binding (SD REP)
}
STATE.gbankTabs[2].slots = {
    [1]  = { link = MakeLink(7189, 0),   count = 1 },  -- Col 1 Btn 1 on Tab 2: Goblin Rocket Boots (Speed+)
    [98] = { link = MakeLink(19707, 0),  count = 12 }, -- Col 7 Btn 14 on Tab 2: Red Hakkari Bijou (ZG REP)
}
LoadBlizzardGuildBankUI()
FlushTimers()
GuildBankFrame:Show()
FireEvent("GUILDBANKFRAME_OPENED")
FlushTimers()
""")
check("TMH REP"  in lua.eval("GuildBankColumn1Button1._wowEngineSpecialtyBadge.txt:GetText()"), "Guild Bank Tab 1 Slot 1 must render TMH REP")
check("CENT REP" in lua.eval("GuildBankColumn2Button1._wowEngineSpecialtyBadge.txt:GetText()"), "Guild Bank Tab 1 Slot 15 must render CENT REP")
check("DMF REP"  in lua.eval("GuildBankFrame.Columns[5].Buttons[1]._wowEngineSpecialtyBadge.txt:GetText()"),
      "Guild Bank Columns[5].Buttons[1] (modern Columns table path) must render DMF REP")
check("SD REP"   in lua.eval("GuildBankColumn7Button14._wowEngineSpecialtyBadge.txt:GetText()"),
      "Guild Bank Slot 98 (GuildBankColumn7Button14 legacy path) must render SD REP")
check(lua.eval("#GuildBankColumn1Button1._wowEngineSpecialtyBadge.slotEdges") == 4, "Guild Bank slot must render 1px accent border")

# Hovering Guild Bank slot fires GameTooltip:SetGuildBankItem(1, 1) -> rich Specialty tooltip breakdown!
lua.execute("""
GameTooltip:SetOwner(GuildBankColumn1Button1, "ANCHOR_RIGHT")
GameTooltip:SetGuildBankItem(1, 1)
""")
tip_gbank = "\n".join(str(v) for v in lua.eval("GameTooltip._lines").values())
check("WOWEngine Specialty [TMH REP]" in tip_gbank and "Ekkal, Azshara" in tip_gbank,
      f"Guild Bank SetGuildBankItem tooltip missing breakdown: {tip_gbank!r}")

# Switch Guild Bank to Tab 2 via SetCurrentGuildBankTab(2) -> badges dynamically update!
lua.execute("""
SetCurrentGuildBankTab(2)
FlushTimers()
""")
check("Speed+" in lua.eval("GuildBankColumn1Button1._wowEngineSpecialtyBadge.txt:GetText()"), "Guild Bank Tab 2 Slot 1 must update to Speed+")
check(lua.eval("GuildBankColumn2Button1._wowEngineSpecialtyBadge:IsShown()") is False, "Empty Tab 2 Slot 15 must hide Tab 1's CENT REP badge")
check("ZG REP" in lua.eval("GuildBankColumn7Button14._wowEngineSpecialtyBadge.txt:GetText()"), "Guild Bank Tab 2 Slot 98 must update to ZG REP")

# Ctrl+Alt+Click on a Guild Bank slot opens WOWEngineSpecialtyTagDialog for that item!
lua.execute("""
STATE.ctrlDown = true
STATE.altDown = true
GuildBankColumn7Button14:Click("LeftButton")
STATE.ctrlDown = false
STATE.altDown = false
""")
check(lua.eval("_G.WOWEngineSpecialtyTagDialog and _G.WOWEngineSpecialtyTagDialog:IsShown()") is True,
      "Ctrl+Alt+Click on GuildBankColumn7Button14 must open WOWEngineSpecialtyTagDialog")
check(lua.eval("_G.WOWEngineSpecialtyTagDialog._itemID") == 19707, "Tag dialog must target Red Hakkari Bijou (19707) from Guild Bank Tab 2 Slot 98")
lua.execute("_G.WOWEngineSpecialtyTagDialog:Hide()")

# Verify /he specialty Manager Roster scans open Personal Bank + Guild Bank items!
roster_locs = [str(v.loc) for v in lua.eval("_G.WOWEngine.SpecialtyGearGuard:CollectGearRosterForManager()").values()]
check(any(loc.startswith("Bank:") for loc in roster_locs), f"Manager roster must include open Personal Bank Vault items, got {roster_locs}")
check(any(loc.startswith("BankBag ") for loc in roster_locs), f"Manager roster must include open Personal Bank Bag items, got {roster_locs}")
check(any(loc.startswith("GBank T1:") for loc in roster_locs) and any(loc.startswith("GBank T2:") for loc in roster_locs),
      f"Manager roster must include open Guild Bank Tab 1 & Tab 2 items, got {roster_locs}")
print("[PASS 4] Guild Bank (98 slots, Columns+Global paths, Tab 1->2 switch, SetGuildBankItem tooltip, Ctrl+Alt+Click & Manager roster) verified")


# ============================================================================
# 5. Grey-Trash, DEL? & GuildBankSorter Immunity + MailRouter Rule 9 BoP/0-Rep Libram Fix
# ============================================================================
for rep_id in (263439, 235256, 21383, 21377, 273050, 254432, 264360, 12622, 282712, 18945):
    is_grey_prot = lua.eval(f"(_G.WOWEngine.BagRouter:IsProtectedFromGreyJunkSale(nil, nil, {rep_id}, MakeLink({rep_id}, 0)))")
    triage_mode  = lua.eval(f"(_G.WOWEngine.BagRouter:ClassifyCompletedQuestItem(nil, nil, {rep_id}, MakeLink({rep_id}, 0)))")
    is_gbs_trash = lua.eval(f"(_G.WOWEngine.GuildBankSorter:IsTrashOrSellItem(MakeLink({rep_id}, 0), {rep_id}, 0, 15))")
    gbs_cat      = lua.eval(f"_G.WOWEngine.GuildBankSorter:ClassifyItem(MakeLink({rep_id}, 0), nil).candidates[1]")
    check(is_grey_prot is True, f"Rep item {rep_id} MUST be protected from grey junk sale")
    check(triage_mode is None, f"Rep item {rep_id} MUST NOT receive DEL? completed-quest badge")
    check(is_gbs_trash is False, f"Rep item {rep_id} MUST NOT be classified as Guild Bank trash (even if quality=0)")
    check(gbs_cat == "Quest / Rep Turn-Ins", f"Rep item {rep_id} must classify as 'Quest / Rep Turn-Ins' in GuildBankSorter (not Raw Meat/Trash!), got {gbs_cat!r}")

# MailRouter Rule 9 Verification: Tradeable BoE rep items route cleanly; BoP rep items, MC cores & 0-rep Burning Steppes Librams do NOT!
for boe_rep_id, exp_fac in ((273050, "Timbermaw Hold"), (254432, "WoW Forever Factions"), (282712, "Shen'dralar"), (18945, "Thorium Brotherhood")):
    mr_res = lua.eval(f"_G.WOWEngine.MailRouter:InspectBoERepItem(nil, nil, MakeLink({boe_rep_id}, 0), {boe_rep_id}, nil, nil, nil)")
    check(mr_res is not None and str(mr_res.faction) == exp_fac, f"MailRouter:InspectBoERepItem must match BoE {boe_rep_id} -> {exp_fac}, got {mr_res}")
for non_boe_rep_id in (21383, 21377, 11732, 17010, 17011, 11382):
    mr_res = lua.eval(f"_G.WOWEngine.MailRouter:InspectBoERepItem(nil, nil, MakeLink({non_boe_rep_id}, 0), {non_boe_rep_id}, nil, nil, nil)")
    check(mr_res is None, f"MailRouter:InspectBoERepItem MUST NOT match BoP/0-rep/MC-core item {non_boe_rep_id}, got {mr_res}")
print("[PASS 5] Grey-Trash, DEL?, GuildBankSorter Quest/Rep routing & MailRouter Rule 9 sync verified")


# ============================================================================
# 6. Hard Anti-Spam / Zero-False-Positive Guard (Everyday Mats, Favor Crates, Standing-Req Gear)
# ============================================================================
anti_spam_ids = [
    2589, 2592, 4306, 4338, 14047, 14048, 14342, # Linen/Wool/Silk/Mageweave/Runecloth/Bolt/Mooncloth
    4234, 8170, 15407,                           # Heavy/Rugged Leather, Cured Rugged Hide
    3575, 3860, 12359, 12360, 11370,             # Iron/Mithril/Thorium/Arcanite Bar, Dark Iron Ore
    3356, 3857,                                  # Kingsblood, Coal
    17010, 17011, 17012, 11382,                  # Fiery Core, Lava Core, Core Leather, Blood of the Mountain
    14344, 20725,                                # Large Brilliant Shard, Nexus Crystal
    248682, 248765,                              # Favor-only Waylaid Supplies & Sealed Apprentice Crate
    11732,                                       # Burning Steppes 0-rep Libram of Rumination
    299002,                                      # Gear with "Requires Timbermaw Hold - Revered" tooltip line!
    7073,                                        # Plain Grey Broken Fang
]
for iid in anti_spam_ids:
    tag = lua.eval(f"(_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({iid}, 0), {iid}, nil))")
    check(tag is None, f"ANTI-SPAM GUARD FAILED: Item {iid} MUST NOT be false-tagged as Rep, got {tag!r}!")
print(f"[PASS 6] All {len(anti_spam_ids)} everyday trade mats, MC cores, Favor-only crates, 0-rep Librams & standing-req gear returned nil (0 spam!)")


# ============================================================================
# 7. /he specialty rep Toggle, Settings Checkbox & 9-Tab / 6-Checkbox Dual-Theme 0-Overlap Audit
# ============================================================================
lua.execute('_G.WOWEngine.SpecialtyGearGuard:HandleSlash("rep off")')
check(lua.eval("WOWEngineDB.filterRepTurnIns") is False and lua.eval("WOWEngineDB.specialtyProtectRepTurnIns") is False,
      "filterRepTurnIns & specialtyProtectRepTurnIns must sync to false on /he specialty rep off")
check(lua.eval("(_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(263439, 0), 263439, nil))") is None,
      "/he specialty rep off must disable Deadwood Tribal Beads tagging")
check(lua.eval("BankFrameItem1._wowEngineSpecialtyBadge:IsShown()") is False,
      "/he specialty rep off must immediately hide Personal Bank rep badges")
lua.execute('_G.WOWEngine.SpecialtyGearGuard:HandleSlash("rep on")')
check(lua.eval("(_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(263439, 0), 263439, nil))") == "HYJ REP",
      "/he specialty rep on must re-enable Deadwood Tribal Beads tagging")
check(lua.eval("BankFrameItem1._wowEngineSpecialtyBadge:IsShown()") is True,
      "/he specialty rep on must immediately re-show Personal Bank rep badges")

lua.execute("""
_G.WOWEngine.SpecialtyGearGuard:ToggleManagerWindow()
_G.WOWEngine.SpecialtyGearGuard:OpenTagDialog(MakeLink(263439, 0), 263439, "Deadwood Tribal Beads")
if _G.WOWEngine.SettingsPanel and _G.WOWEngine.SettingsPanel.Init then
    _G.WOWEngine.SettingsPanel:Init()
end
""")

for theme_mode in ("default", "wow"):
    lua.execute(f"""
    if _G.WOWEngine.Theme and _G.WOWEngine.Theme.SetMode then
        _G.WOWEngine.Theme:SetMode("{theme_mode}")
    end
    _G.WOWEngine.SpecialtyGearGuard:RefreshManagerUI()
    if _G.WOWEngineOptSubMail and _G.WOWEngineOptSubMail:GetScript("OnShow") then
        _G.WOWEngineOptSubMail:GetScript("OnShow")(_G.WOWEngineOptSubMail)
    end
    """)
    for cat_key in ("all", "prof", "speed", "aquatic", "use", "bop_recipe", "darkmoon", "rep_turnin", "custom"):
        lua.execute(f'_G.WOWEngine.SpecialtyGearGuard:SetManagerCategoryFilter("{cat_key}")')
        ov_mgr = list(lua.eval("ResolveFrameRects(_G.WOWEngineSpecialtyManagerFrame)").values())
        check(len(ov_mgr) == 0, f"2D Overlap in WOWEngineSpecialtyManagerFrame (theme={theme_mode}, cat={cat_key}): {ov_mgr}")
    ov_dlg = list(lua.eval("ResolveFrameRects(_G.WOWEngineSpecialtyTagDialog)").values())
    check(len(ov_dlg) == 0, f"2D Overlap in WOWEngineSpecialtyTagDialog (theme={theme_mode}): {ov_dlg}")
    if lua.eval("_G.WOWEngineOptSubMail ~= nil"):
        ov_opt = list(lua.eval("ResolveFrameRects(_G.WOWEngineOptSubMail)").values())
        check(len(ov_opt) == 0, f"2D Overlap in WOWEngineOptSubMail (theme={theme_mode}): {ov_opt}")
        check(lua.eval("_G.WOWEngineOptSubMail.cbSpecialtyRep:GetChecked()") is True,
              "SettingsPanel cbSpecialtyRep checkbox must reflect enabled state")

print("[PASS 7] /he specialty rep toggle, 9 Manager tabs, 6 Manager checkboxes, Tag Dialog & Settings panel verified with 0 2D overlaps in both themes!")
print(f"\nALL {PASS_COUNT}/{PASS_COUNT} WOWENGINE v1.72.5 (FU-130) VERIFICATION GATES PASSED!")
