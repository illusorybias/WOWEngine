#!/usr/bin/env python3
"""
WOWEngine v1.72.4 (FU-129) Comprehensive Unified BoP Recipe, Aquatic (WWalk/Breath/Swim+),
Situational Special-Use Gear, Full Darkmoon Faire / Rep Tagging, Grey-Trash & Guild Bank Guard,
Zero-False-Positive, C++ rawequal & Dual-Theme 2D Layout Verification Suite.
"""
from __future__ import annotations

import sys
from pathlib import Path
from lupa import LuaRuntime

REPO_ROOT = Path(r"c:\Users\gerdt\Github\WOWEngine")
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

-- Synthetic Item Database: [itemID] = { name, quality, iLevel, reqLevel, itemType, itemSubType, maxStack, equipLoc, classID, subClassID, bindType, lines, isBound }
ITEMS = {
    -- 1. Aquatic Utility Gear (FU-129)
    [250001] = {
        name = "Tidewalker's Striders", quality = 3, iLevel = 58, reqLevel = 53,
        itemType = "Armor", itemSubType = "Leather", maxStack = 1, equipLoc = "INVTYPE_FEET",
        classID = 4, subClassID = 2, bindType = 1,
        lines = { "Tidewalker's Striders", "Binds when picked up", "Feet", "120 Armor", "Use: Allows you to walk on water for 10 min. (30 Min Cooldown)" },
    },
    [9452] = {
        name = "Hydrocane", quality = 3, iLevel = 32, reqLevel = 27,
        itemType = "Weapon", itemSubType = "Staves", maxStack = 1, equipLoc = "INVTYPE_2HWEAPON",
        classID = 2, subClassID = 10, bindType = 1,
        lines = { "Hydrocane", "Binds when picked up", "Two-Hand", "Equip: Allows underwater breathing." },
    },
    [10506] = {
        name = "Deepdive Helmet", quality = 2, iLevel = 46, reqLevel = 0,
        itemType = "Armor", itemSubType = "Cloth", maxStack = 1, equipLoc = "INVTYPE_HEAD",
        classID = 4, subClassID = 1, bindType = 2,
        lines = { "Deepdive Helmet", "Head", "Equip: Allows underwater breathing." },
    },
    [250002] = {
        name = "abyssal Pearl Charm", quality = 3, iLevel = 55, reqLevel = 50,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 1,
        lines = { "Abyssal Pearl Charm", "Binds when picked up", "Trinket", "Use: Allows underwater breathing for 30 min." },
    },
    [7052] = {
        name = "Azure Silk Belt", quality = 2, iLevel = 35, reqLevel = 30,
        itemType = "Armor", itemSubType = "Cloth", maxStack = 1, equipLoc = "INVTYPE_WAIST",
        classID = 4, subClassID = 1, bindType = 2,
        lines = { "Azure Silk Belt", "Waist", "Equip: Increases swim speed by 15%." },
    },
    [250003] = {
        name = " Coral-Stitched Bracers", quality = 2, iLevel = 40, reqLevel = 35,
        itemType = "Armor", itemSubType = "Leather", maxStack = 1, equipLoc = "INVTYPE_WRIST",
        classID = 4, subClassID = 2, bindType = 1,
        lines = { "Coral-Stitched Bracers", "Wrist", "+10% Swim Speed" },
    },

    -- 2. Unified BoP Recipes (Learnable, Skill-Short, Wrong-Prof, Already-Known)
    [14511] = {
        name = "Pattern: Robe of the Void", quality = 4, iLevel = 62, reqLevel = 0,
        itemType = "Recipe", itemSubType = "Tailoring", maxStack = 1, equipLoc = "",
        classID = 9, subClassID = 2, bindType = 1, isBound = true,
        lines = { "Pattern: Robe of the Void", "Binds when picked up", "Requires Tailoring (300)", "Use: Teaches you how to sew a Robe of the Void." },
    },
    [250010] = {
        name = "Formula: Enchant Weapon - Arcane Surge", quality = 3, iLevel = 60, reqLevel = 0,
        itemType = "Recipe", itemSubType = "Enchanting", maxStack = 1, equipLoc = "",
        classID = 9, subClassID = 8, bindType = 1, isBound = true,
        lines = { "Formula: Enchant Weapon - Arcane Surge", "Binds when picked up", "Requires Enchanting (290)", "Use: Teaches you how to permanently enchant a weapon." },
    },
    [250011] = {
        name = "Plans: Obsidian Bulwark", quality = 3, iLevel = 60, reqLevel = 0,
        itemType = "Recipe", itemSubType = "Blacksmithing", maxStack = 1, equipLoc = "",
        classID = 9, subClassID = 4, bindType = 1, isBound = true,
        lines = { "Plans: Obsidian Bulwark", "Binds when picked up", "Requires Blacksmithing (300)", "Use: Teaches you how to forge an Obsidian Bulwark." },
    },
    [250012] = {
        name = "Blueprint: Reinforced Hunter Tent", quality = 3, iLevel = 45, reqLevel = 0,
        itemType = "Recipe", itemSubType = "Leatherworking", maxStack = 1, equipLoc = "",
        classID = 9, subClassID = 1, bindType = 1, isBound = true,
        lines = { "Blueprint: Reinforced Hunter Tent", "Binds when picked up", "Requires Leatherworking (200)", "Already known" },
    },

    -- 3. Situational Use: / Equip: Bag-Swap Utility Gear
    [7189] = {
        name = "Goblin Rocket Boots", quality = 2, iLevel = 35, reqLevel = 0,
        itemType = "Armor", itemSubType = "Cloth", maxStack = 1, equipLoc = "INVTYPE_FEET",
        classID = 4, subClassID = 1, bindType = 2,
        lines = { "Goblin Rocket Boots", "Feet", "Use: These dangerous looking boots significantly increase your run speed for 20 sec." },
    },
    [250020] = {
        name = "Windrunner's Anklets", quality = 3, iLevel = 55, reqLevel = 50,
        itemType = "Armor", itemSubType = "Mail", maxStack = 1, equipLoc = "INVTYPE_FEET",
        classID = 4, subClassID = 3, bindType = 1,
        lines = { "Windrunner's Anklets", "Feet", "Use: Vastly increase your run speed for 12 sec." },
    },
    [11122] = {
        name = "Carrot on a Stick", quality = 2, iLevel = 50, reqLevel = 0,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 1,
        lines = { "Carrot on a Stick", "Trinket", "Equip: Increases mount speed by 3%." },
    },
    [18986] = {
        name = "Ultrasafe Transporter: Gadgetzan", quality = 3, iLevel = 51, reqLevel = 0,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 1,
        lines = { "Ultrasafe Transporter: Gadgetzan", "Trinket", "Requires Gnomish Engineering (260)", "Use: Safely transports you to Gadgetzan in Tanaris!" },
    },
    [250021] = {
        name = "Boots of the Bay", quality = 3, iLevel = 45, reqLevel = 0,
        itemType = "Armor", itemSubType = "Cloth", maxStack = 1, equipLoc = "INVTYPE_FEET",
        classID = 4, subClassID = 1, bindType = 1,
        lines = { "Boots of the Bay", "Feet", "Use: Teleports you to Booty Bay." },
    },
    [10518] = {
        name = "Parachute Cloak", quality = 2, iLevel = 45, reqLevel = 0,
        itemType = "Armor", itemSubType = "Cloth", maxStack = 1, equipLoc = "INVTYPE_CLOAK",
        classID = 4, subClassID = 1, bindType = 2,
        lines = { "Parachute Cloak", "Back", "Use: Slows your falling speed for 10 sec." },
    },
    [250022] = {
        name = "Featherfall Grips", quality = 3, iLevel = 52, reqLevel = 48,
        itemType = "Armor", itemSubType = "Leather", maxStack = 1, equipLoc = "INVTYPE_FEET",
        classID = 4, subClassID = 2, bindType = 1,
        lines = { "Featherfall Grips", "Feet", "Equip: Reduces falling damage by 50%." },
    },
    [10501] = {
        name = "Catseye Ultra Goggles", quality = 2, iLevel = 47, reqLevel = 0,
        itemType = "Armor", itemSubType = "Leather", maxStack = 1, equipLoc = "INVTYPE_HEAD",
        classID = 4, subClassID = 2, bindType = 2,
        lines = { "Catseye Ultra Goggles", "Head", "Equip: Increases your stealth detection." },
    },
    [8197] = {
        name = "Nightscape Boots", quality = 2, iLevel = 46, reqLevel = 41,
        itemType = "Armor", itemSubType = "Leather", maxStack = 1, equipLoc = "INVTYPE_FEET",
        classID = 4, subClassID = 2, bindType = 2,
        lines = { "Nightscape Boots", "Feet", "Equip: Increases your effective stealth level." },
    },
    [4397] = {
        name = "Gnomish Cloaking Device", quality = 2, iLevel = 40, reqLevel = 0,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 2,
        lines = { "Gnomish Cloaking Device", "Trinket", "Use: Gives invisibility for 10 sec." },
    },
    [18587] = {
        name = "Goblin Jumper Cables XL", quality = 3, iLevel = 53, reqLevel = 0,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 2,
        lines = { "Goblin Jumper Cables XL", "Trinket", "Use: Jumper Cables can sometimes shock a dead player back to life. Resurrection cannot be attempted in combat." },
    },
    [18638] = {
        name = "Hyper-Radiant Flame Reflector", quality = 3, iLevel = 58, reqLevel = 0,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 2,
        lines = { "Hyper-Radiant Flame Reflector", "Trinket", "Use: Reflects Fire spells back at their caster for 5 sec." },
    },
    [10726] = {
        name = "Gnomish Mind Control Cap", quality = 3, iLevel = 43, reqLevel = 0,
        itemType = "Armor", itemSubType = "Cloth", maxStack = 1, equipLoc = "INVTYPE_HEAD",
        classID = 4, subClassID = 1, bindType = 2,
        lines = { "Gnomish Mind Control Cap", "Head", "Use: Engage in mental combat with a humanoid target to try and control their mind." },
    },
    [10720] = {
        name = "Gnomish Net-o-Matic Projector", quality = 2, iLevel = 42, reqLevel = 0,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 2,
        lines = { "Gnomish Net-o-Matic Projector", "Trinket", "Use: Captures a target in a net for 10 sec." },
    },
    [18854] = {
        name = "Insignia of the Horde", quality = 3, iLevel = 60, reqLevel = 0,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 1,
        lines = { "Insignia of the Horde", "Trinket", "Use: Dispels all Charm, Fear and Polymorph effects." },
    },
    [1973] = {
        name = "Orb of Deception", quality = 3, iLevel = 54, reqLevel = 0,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 2,
        lines = { "Orb of Deception", "Trinket", "Use: Transforms you to look like a member of the opposing faction for 5 min." },
    },

    -- 4. Darkmoon Faire Reputation Turn-Ins (including Poor/Grey quality=0 beast drops!) & Tickets / Cards / Decks / Fortunes
    [5134]  = { name = "Small Furry Paw",          quality = 0, iLevel = 15, reqLevel = 0, itemType = "Miscellaneous", itemSubType = "Junk", maxStack = 20, equipLoc = "", classID = 15, subClassID = 0, bindType = 0, lines = { "Small Furry Paw" } },
    [11407] = { name = "Torn Bear Pelt",           quality = 0, iLevel = 25, reqLevel = 0, itemType = "Miscellaneous", itemSubType = "Junk", maxStack = 20, equipLoc = "", classID = 15, subClassID = 0, bindType = 0, lines = { "Torn Bear Pelt" } },
    [4582]  = { name = "Soft Bushy Tail",          quality = 0, iLevel = 35, reqLevel = 0, itemType = "Miscellaneous", itemSubType = "Junk", maxStack = 20, equipLoc = "", classID = 15, subClassID = 0, bindType = 0, lines = { "Soft Bushy Tail" } },
    [5117]  = { name = "Vibrant Plume",            quality = 0, iLevel = 45, reqLevel = 0, itemType = "Miscellaneous", itemSubType = "Junk", maxStack = 20, equipLoc = "", classID = 15, subClassID = 0, bindType = 0, lines = { "Vibrant Plume" } },
    [11404] = { name = "Evil Bat Eye",             quality = 0, iLevel = 55, reqLevel = 0, itemType = "Miscellaneous", itemSubType = "Junk", maxStack = 20, equipLoc = "", classID = 15, subClassID = 0, bindType = 0, lines = { "Evil Bat Eye" } },
    [19933] = { name = "Glowing Scorpid Blood",    quality = 1, iLevel = 55, reqLevel = 0, itemType = "Trade Goods",   itemSubType = "Parts", maxStack = 20, equipLoc = "", classID = 7,  subClassID = 0, bindType = 0, lines = { "Glowing Scorpid Blood" } },
    [3240]  = { name = "Coarse Weightstone",       quality = 1, iLevel = 15, reqLevel = 0, itemType = "Consumable",    itemSubType = "Other", maxStack = 20, equipLoc = "", classID = 0,  subClassID = 0, bindType = 0, lines = { "Coarse Weightstone" } },
    [3486]  = { name = "Heavy Grinding Stone",     quality = 1, iLevel = 25, reqLevel = 0, itemType = "Trade Goods",   itemSubType = "Parts", maxStack = 20, equipLoc = "", classID = 7,  subClassID = 0, bindType = 0, lines = { "Heavy Grinding Stone" } },
    [3835]  = { name = "Green Iron Bracers",       quality = 2, iLevel = 33, reqLevel = 28,itemType = "Armor",         itemSubType = "Mail",  maxStack = 1,  equipLoc = "INVTYPE_WRIST", classID = 4, subClassID = 3, bindType = 2, lines = { "Green Iron Bracers" } },
    [7945]  = { name = "Big Black Mace",           quality = 2, iLevel = 47, reqLevel = 42,itemType = "Weapon",        itemSubType = "Maces", maxStack = 1,  equipLoc = "INVTYPE_2HWEAPON", classID = 2, subClassID = 5, bindType = 2, lines = { "Big Black Mace" } },
    [12644] = { name = "Dense Grinding Stone",     quality = 1, iLevel = 50, reqLevel = 0, itemType = "Trade Goods",   itemSubType = "Parts", maxStack = 20, equipLoc = "", classID = 7,  subClassID = 0, bindType = 0, lines = { "Dense Grinding Stone" } },
    [4363]  = { name = "Copper Modulator",         quality = 1, iLevel = 15, reqLevel = 0, itemType = "Trade Goods",   itemSubType = "Parts", maxStack = 20, equipLoc = "", classID = 7,  subClassID = 1, bindType = 0, lines = { "Copper Modulator" } },
    [4375]  = { name = "Whirring Bronze Gizmo",    quality = 1, iLevel = 25, reqLevel = 0, itemType = "Trade Goods",   itemSubType = "Parts", maxStack = 20, equipLoc = "", classID = 7,  subClassID = 1, bindType = 0, lines = { "Whirring Bronze Gizmo" } },
    [9313]  = { name = "Green Firework",           quality = 1, iLevel = 30, reqLevel = 0, itemType = "Trade Goods",   itemSubType = "Devices", maxStack = 20, equipLoc = "", classID = 7, subClassID = 3, bindType = 0, lines = { "Green Firework" } },
    [11590] = { name = "Mechanical Repair Kit",    quality = 1, iLevel = 40, reqLevel = 0, itemType = "Trade Goods",   itemSubType = "Devices", maxStack = 20, equipLoc = "", classID = 7, subClassID = 3, bindType = 0, lines = { "Mechanical Repair Kit" } },
    [15994] = { name = "Thorium Widget",           quality = 1, iLevel = 50, reqLevel = 0, itemType = "Trade Goods",   itemSubType = "Parts", maxStack = 20, equipLoc = "", classID = 7,  subClassID = 1, bindType = 0, lines = { "Thorium Widget" } },
    [2309]  = { name = "Embossed Leather Boots",   quality = 2, iLevel = 15, reqLevel = 10,itemType = "Armor",         itemSubType = "Leather", maxStack = 1, equipLoc = "INVTYPE_FEET", classID = 4, subClassID = 2, bindType = 2, lines = { "Embossed Leather Boots" } },
    [2314]  = { name = "Toughened Leather Armor",  quality = 2, iLevel = 26, reqLevel = 21,itemType = "Armor",         itemSubType = "Leather", maxStack = 1, equipLoc = "INVTYPE_CHEST", classID = 4, subClassID = 2, bindType = 2, lines = { "Toughened Leather Armor" } },
    [5739]  = { name = "Barbaric Harness",         quality = 2, iLevel = 35, reqLevel = 30,itemType = "Armor",         itemSubType = "Leather", maxStack = 1, equipLoc = "INVTYPE_CHEST", classID = 4, subClassID = 2, bindType = 2, lines = { "Barbaric Harness" } },
    [8185]  = { name = "Turtle Scale Leggings",    quality = 2, iLevel = 46, reqLevel = 41,itemType = "Armor",         itemSubType = "Mail",  maxStack = 1,  equipLoc = "INVTYPE_LEGS", classID = 4, subClassID = 3, bindType = 2, lines = { "Turtle Scale Leggings" } },
    [15564] = { name = "Rugged Armor Kit",         quality = 1, iLevel = 50, reqLevel = 0, itemType = "Consumable",    itemSubType = "Other", maxStack = 20, equipLoc = "", classID = 0,  subClassID = 0, bindType = 0, lines = { "Rugged Armor Kit" } },
    [19182] = { name = "Darkmoon Faire Prize Ticket", quality = 1, iLevel = 1, reqLevel = 0, itemType = "Quest", itemSubType = "Quest", maxStack = 200, equipLoc = "", classID = 12, subClassID = 0, bindType = 1, lines = { "Darkmoon Faire Prize Ticket", "Binds when picked up" } },
    [19227] = { name = "Ace of Beasts",            quality = 3, iLevel = 60, reqLevel = 0, itemType = "Quest", itemSubType = "Quest", maxStack = 1, equipLoc = "", classID = 12, subClassID = 0, bindType = 0, lines = { "Ace of Beasts", "Use: Combine the Ace through Eight of Beasts to complete the set." } },
    [19228] = { name = "Beasts Deck",              quality = 4, iLevel = 60, reqLevel = 0, itemType = "Quest", itemSubType = "Quest", maxStack = 1, equipLoc = "", classID = 12, subClassID = 0, bindType = 0, lines = { "Beasts Deck", "Bring the deck to the Darkmoon Faire when it comes to town." } },
    [250030]= { name = "Three of Shadows",         quality = 3, iLevel = 60, reqLevel = 0, itemType = "Miscellaneous", itemSubType = "Other", maxStack = 1, equipLoc = "", classID = 15, subClassID = 0, bindType = 0, lines = { "Three of Shadows", "Use: Combine the Ace through Eight of Shadows to complete the set." } },
    [250031]= { name = "Shadows Deck",             quality = 4, iLevel = 60, reqLevel = 0, itemType = "Miscellaneous", itemSubType = "Other", maxStack = 1, equipLoc = "", classID = 15, subClassID = 0, bindType = 0, lines = { "Shadows Deck", "Bring the deck to the Darkmoon Faire when it comes to town." } },
    [250032]= { name = "Sayge's Dark Fortune of Damage", quality = 1, iLevel = 1, reqLevel = 0, itemType = "Consumable", itemSubType = "Other", maxStack = 1, equipLoc = "", classID = 0, subClassID = 0, bindType = 1, lines = { "Sayge's Dark Fortune of Damage", "Binds when picked up" } },

    -- 5. Negative Test Items (MUST NEVER BE FALSE-TAGGED!)
    [18820] = {
        name = "Talisman of Ephemeral Power", quality = 4, iLevel = 66, reqLevel = 60,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 1,
        lines = { "Talisman of Ephemeral Power", "Binds when picked up", "Trinket", "Use: Increases your spell damage and healing by up to 175 for 15 sec." },
    },
    [21180] = {
        name = "Earthstrike", quality = 4, iLevel = 66, reqLevel = 60,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 1,
        lines = { "Earthstrike", "Binds when picked up", "Trinket", "Use: Increases attack power by 280 for 20 sec." },
    },
    [19341] = {
        name = "Lifegiving Gem", quality = 4, iLevel = 70, reqLevel = 60,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 1,
        lines = { "Lifegiving Gem", "Binds when picked up", "Trinket", "Use: Grants 15% of your maximum Health, and increases your maximum health by 15% for 20 sec." },
    },
    [23558] = {
        name = "The Burrower's Shell", quality = 4, iLevel = 78, reqLevel = 60,
        itemType = "Armor", itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET",
        classID = 4, subClassID = 0, bindType = 1,
        lines = { "The Burrower's Shell", "Binds when picked up", "Trinket", "Use: Absorbs 900 damage for 20 sec." },
    },
    [250040] = {
        name = "Frostbite Cleaver", quality = 3, iLevel = 58, reqLevel = 53,
        itemType = "Weapon", itemSubType = "Axes", maxStack = 1, equipLoc = "INVTYPE_WEAPON",
        classID = 2, subClassID = 0, bindType = 1,
        lines = { "Frostbite Cleaver", "One-Hand", "Equip: Increases your attack speed by 2%.", "Chance on hit: Reduces target's movement speed by 50% for 6 sec." },
    },
    [8827] = {
        name = "Elixir of Water Walking", quality = 1, iLevel = 45, reqLevel = 35,
        itemType = "Consumable", itemSubType = "Elixir", maxStack = 20, equipLoc = "",
        classID = 0, subClassID = 2, bindType = 0,
        lines = { "Elixir of Water Walking", "Use: Allows you to walk across water for 10 min." },
    },
    [5996] = {
        name = "Elixir of Water Breathing", quality = 1, iLevel = 18, reqLevel = 8,
        itemType = "Consumable", itemSubType = "Elixir", maxStack = 20, equipLoc = "",
        classID = 0, subClassID = 2, bindType = 0,
        lines = { "Elixir of Water Breathing", "Use: Allows the Imbiber to breathe water for 30 min." },
    },
    [6372] = {
        name = "Swim Speed Potion", quality = 1, iLevel = 20, reqLevel = 10,
        itemType = "Consumable", itemSubType = "Potion", maxStack = 20, equipLoc = "",
        classID = 0, subClassID = 1, bindType = 0,
        lines = { "Swim Speed Potion", "Use: Increases swim speed by 100% for 20 sec." },
    },
    [14468] = {
        name = "Pattern: Runecloth Bag", quality = 1, iLevel = 52, reqLevel = 0,
        itemType = "Recipe", itemSubType = "Tailoring", maxStack = 1, equipLoc = "",
        classID = 9, subClassID = 2, bindType = 0, isBound = false,
        lines = { "Pattern: Runecloth Bag", "Requires Tailoring (260)", "Use: Teaches you how to sew a Runecloth Bag." },
    },
    [2592] = {
        name = "Wool Cloth", quality = 1, iLevel = 15, reqLevel = 0,
        itemType = "Trade Goods", itemSubType = "Cloth", maxStack = 20, equipLoc = "",
        classID = 7, subClassID = 5, bindType = 0,
        lines = { "Wool Cloth" },
    },
    [7073] = {
        name = "Broken Fang", quality = 0, iLevel = 5, reqLevel = 0,
        itemType = "Miscellaneous", itemSubType = "Junk", maxStack = 20, equipLoc = "",
        classID = 15, subClassID = 0, bindType = 0,
        lines = { "Broken Fang" },
    },
}

function MakeLink(itemID, enchantID)
    local rec = ITEMS[itemID]
    local nm = (rec and rec.name) or ("Item #" .. tostring(itemID))
    return string.format("|cff0070dd|Hitem:%d:%d:0:0:0:0:0:0:60|h[%s]|h|r", itemID, tonumber(enchantID) or 0, nm)
end

STATE = {
    nowMono = 1000.0,
    nowWall = 1766700000,
    inCombat = false,
    spellTargeting = false,
    cursorKind = nil,
    cursorItemID = nil,
    cursorLink = nil,
    bags = { [0] = {} },
    gbankTabs = {
        [1] = { name = "General", icon = 134400, slots = {} },
    },
    currentGBankTab = 1,
    skills = {
        { name = "Tailoring", rank = 300 },
        { name = "Enchanting", rank = 240 },
    },
    merchantSlots = {},
}

function issecretvalue(v) return type(v) == "table" and v.__secret == true end
function time() return STATE.nowWall end
function GetTime() return STATE.nowMono end
function date(fmt)
    if fmt == "*t" then return { year = 2026, month = 12, day = 26, hour = 12, min = 0, sec = 0 } end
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
function UnitFactionGroup() return "Horde", "Horde" end
function UnitClass() return "Mage", "MAGE", 8 end
function UnitRace() return "Troll", "Troll" end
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
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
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

-- Guild Bank API mocks for GuildBankSorter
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
        function w:SetOwner() self._lines = {} end
        function w:GetOwner() return nil end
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
        function w:SetInventoryItem() self:ClearLines() end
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
BankFrame = NewWidget("Frame", "BankFrame", UIParent); BankFrame:Hide()
MerchantFrame = NewWidget("Frame", "MerchantFrame", UIParent); MerchantFrame:Hide()
MerchantFrame.page = 1; MerchantFrame.selectedTab = 1
for i = 1, 10 do
    local mb = NewWidget("Button", "MerchantItem" .. i .. "ItemButton", MerchantFrame)
    mb:SetSize(37, 37)
end
ContainerFrame1 = NewWidget("Frame", "ContainerFrame1", UIParent)
ContainerFrame1:SetID(0)
ContainerFrame1.size = 16
for i = 1, 16 do
    local b = NewWidget("Button", "ContainerFrame1Item" .. i, ContainerFrame1)
    b:SetSize(37, 37)
    b:SetID(i)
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
check(lua.eval("#FORBIDDEN_LOG") == 0, "0 forbidden events registered")
print("[PASS 0B] Full WOWEngine loaded cleanly under strict rawequal(self, widget) C++ enforcement")


# ============================================================================
# 1. Aquatic Utility Gear: On-Use Water-Walking Boots, Underwater Breath & Swim Speed
#    + Sell, Disenchant & Zero-Taint Drag-Delete Confirmation Prompts!
# ============================================================================
lua.execute("""
STATE.bags[0] = {
    numSlots = 16,
    [1] = { itemID = 250001, link = MakeLink(250001, 0), count = 1 }, -- Tidewalker's Striders (On-Use Water Walking)
    [2] = { itemID = 9452,   link = MakeLink(9452, 0),   count = 1 }, -- Hydrocane (Underwater Breathing)
    [3] = { itemID = 250002, link = MakeLink(250002, 0), count = 1 }, -- Abyssal Pearl Charm (On-Use Underwater Breathing)
    [4] = { itemID = 7052,   link = MakeLink(7052, 0),   count = 1 }, -- Azure Silk Belt (Swim Speed +15%)
    [5] = { itemID = 250003, link = MakeLink(250003, 0), count = 1 }, -- Coral-Stitched Bracers (+10% Swim Speed enchant)
    [6] = { itemID = 10506,  link = MakeLink(10506, 0),  count = 1 }, -- Deepdive Helmet
}
_G.WOWEngine.SpecialtyGearGuard:RefreshAllVisibleBags()
""")

for slot, expected_tag in ((1, "WWalk"), (2, "Breath"), (3, "Breath"), (4, "Swim+"), (5, "Swim+"), (6, "Breath")):
    tag, _, _, cat, _ = lua.eval(f"_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(0, {slot}, nil, nil, nil)")
    badge_shown = lua.eval(f"ContainerFrame1Item{slot}._wowEngineSpecialtyBadge and ContainerFrame1Item{slot}._wowEngineSpecialtyBadge:IsShown()")
    badge_txt = lua.eval(f"ContainerFrame1Item{slot}._wowEngineSpecialtyBadge.txt:GetText()")
    check(tag == expected_tag and cat == "aquatic", f"Aquatic slot {slot}: expected ({expected_tag}, 'aquatic'), got ({tag}, {cat})")
    check(badge_shown is True and expected_tag in badge_txt, f"Aquatic slot {slot} passive bag badge must display {expected_tag}, got {badge_txt!r}")

# Verify Tooltip, Vendor Sell Prompt, Disenchant Prompt & Drag-Delete Prompt on On-Use Water-Walking Boots!
lua.execute("""
GameTooltip:SetBagItem(0, 1)
-- 1A: Vendor Sell Guard
POPUP_LOG = {}
MerchantFrame:Show()
FireEvent("MERCHANT_SHOW")
local guard = _G.WOWEngine.SpecialtyGearGuard.activeGuardsByBtn[ContainerFrame1Item1]
assert(guard and guard:IsShown(), "UIParent vendor guard overlay must be shown over Water-Walking Boots")
guard:Click("RightButton")
""")
check(any("WOWEngine Specialty [WWalk]" in s for s in lua.eval("GameTooltip._lines").values()), "Water-Walking Boots tooltip must show WOWEngine Specialty [WWalk]")
check(lua.eval("#POPUP_LOG") == 1 and lua.eval("POPUP_LOG[1].which") == "WOWENGINE_CONFIRM_SPECIALTY_SELL", "Vendor right-click on Water-Walking Boots must trigger WOWENGINE_CONFIRM_SPECIALTY_SELL")

lua.execute("""
MerchantFrame:Hide()
FireEvent("MERCHANT_CLOSED")
-- 1B: Disenchant Guard (13262)
POPUP_LOG = {}
STATE.spellTargeting = true
FireEvent("UNIT_SPELLCAST_SENT", "player", "Disenchant", "Cast-1", 13262)
local guard = _G.WOWEngine.SpecialtyGearGuard.activeGuardsByBtn[ContainerFrame1Item1]
assert(guard and guard:IsShown(), "UIParent disenchant guard overlay must be shown over Water-Walking Boots")
guard:Click("LeftButton")
STATE.spellTargeting = false
FireEvent("UNIT_SPELLCAST_STOP", "player")
""")
check(lua.eval("#POPUP_LOG") == 1 and lua.eval("POPUP_LOG[1].which") == "WOWENGINE_CONFIRM_SPECIALTY_DISENCHANT", "Disenchant targeting on Water-Walking Boots must trigger WOWENGINE_CONFIRM_SPECIALTY_DISENCHANT")

lua.execute("""
-- 1C: Zero-Taint Drag-Delete Guard (DELETE_ITEM_CONFIRM)
POPUP_LOG = {}
HIDDEN_POPUPS = {}
STATE.cursorKind = "item"
STATE.cursorItemID = 250001
STATE.cursorLink = MakeLink(250001, 0)
FireEvent("CURSOR_CHANGED")
FireEvent("DELETE_ITEM_CONFIRM", "Tidewalker's Striders")
""")
check(lua.eval("STATE.cursorKind") is None, "Delete guard must return item to bag via ClearCursor()")
check(lua.eval("#POPUP_LOG") == 1 and lua.eval("POPUP_LOG[1].which") == "WOWENGINE_CONFIRM_SPECIALTY_DELETE", "Drag-deleting Water-Walking Boots must trigger WOWENGINE_CONFIRM_SPECIALTY_DELETE")
print("[PASS 1] Aquatic Utility (WWalk / Breath / Swim+) + Bag Badges + Tooltip + Sell/Disenchant/Delete Prompts verified")


# ============================================================================
# 2. Unified BoP Recipe Tagging (Learnable, Skill-Short, Wrong-Prof, Known + Merchant Pill)
# ============================================================================
lua.execute("""
STATE.bags[0] = {
    numSlots = 16,
    [1] = { itemID = 14511,  link = MakeLink(14511, 0),  count = 1, isBound = true }, -- Pattern: Robe of the Void (Tailoring 300 - Learnable Now!)
    [2] = { itemID = 250010, link = MakeLink(250010, 0), count = 1, isBound = true }, -- Formula: Arcane Surge (Enchanting 290 vs player 240)
    [3] = { itemID = 250011, link = MakeLink(250011, 0), count = 1, isBound = true }, -- Plans: Obsidian Bulwark (Blacksmithing 300 - Not Learned!)
    [4] = { itemID = 250012, link = MakeLink(250012, 0), count = 1, isBound = true }, -- Blueprint: Reinforced Hunter Tent (Already known)
}
_G.WOWEngine.SpecialtyGearGuard:RefreshAllVisibleBags()
""")

expected_bop = [
    (1, "BoP-Tail", "Learnable Now"),
    (2, "BoP-Ench", "Requires Enchanting (290), You have 240"),
    (3, "BoP-BS",   "Wrong Profession"),
    (4, "BoP-LW",   "Already Known"),
]
for slot, exp_tag, exp_tip_substr in expected_bop:
    tag, _, _, cat, detail = lua.eval(f"_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(0, {slot}, nil, nil, nil)")
    check(tag == exp_tag and cat == "bop_recipe", f"BoP Recipe slot {slot}: expected ({exp_tag}, 'bop_recipe'), got ({tag}, {cat})")
    check(exp_tip_substr in str(detail), f"BoP Recipe slot {slot} detail expected {exp_tip_substr!r} in {detail!r}")
    check(lua.eval(f"ContainerFrame1Item{slot}._wowEngineSpecialtyBadge:IsShown()") is True, f"BoP Recipe slot {slot} passive badge shown")

# Also check Merchant BoP Recipe Pill parity in VendorRecipeAlert.lua
lua.execute("""
STATE.merchantSlots = {
    [1] = { name = "Plans: Obsidian Bulwark", link = MakeLink(250011, 0) },
}
MerchantFrame:Show()
_G.WOWEngine.VendorRecipeAlert:UpdateMerchantBoPOverlays()
""")
m_badge_txt = lua.eval("_G.WOWEngine.VendorRecipeAlert.merchantBoPOverlays[1].badge.txt:GetText()")
check("BoP-BS" in m_badge_txt, f"Merchant BoP recipe slot must render unified 'BoP-BS' pill badge, got {m_badge_txt!r}")
lua.execute("MerchantFrame:Hide()")
print("[PASS 2] Unified BoP Recipe tagging (Learnable / Skill-Short / Wrong-Prof / Already Known + Merchant Pill) verified")


# ============================================================================
# 3. Situational Use: / Equip: Bag-Swap Utility Gear (Speed, Port, Fall, Stealth, Gadget)
# ============================================================================
special_use_cases = [
    (7189,   0,   "Speed+",  "speed"),   # Goblin Rocket Boots
    (250020, 0,   "Speed+",  "speed"),   # Windrunner's Anklets ("Use: Vastly increase your run speed")
    (11122,  0,   "Ride+",   "speed"),   # Carrot on a Stick
    (250020, 911, "Speed+",  "speed"),   # Minor Speed boot enchant (911)
    (250020, 464, "Ride+",   "speed"),   # Mithril Spurs boot enchant (464)
    (18986,  0,   "Port",    "use"),     # Ultrasafe Transporter: Gadgetzan
    (250021, 0,   "Port",    "use"),     # Boots of the Bay ("Use: Teleports you to Booty Bay.")
    (10518,  0,   "Fall",    "use"),     # Parachute Cloak
    (250022, 0,   "Fall",    "use"),     # Featherfall Grips ("Equip: Reduces falling damage")
    (10501,  0,   "Stealth", "use"),     # Catseye Ultra Goggles
    (8197,   0,   "Stealth", "use"),     # Nightscape Boots
    (4397,   0,   "Stealth", "use"),     # Gnomish Cloaking Device
    (18587,  0,   "Gadget",  "use"),     # Goblin Jumper Cables XL
    (18638,  0,   "Gadget",  "use"),     # Hyper-Radiant Flame Reflector
    (10726,  0,   "Gadget",  "use"),     # Gnomish Mind Control Cap
    (10720,  0,   "Gadget",  "use"),     # Gnomish Net-o-Matic Projector
    (18854,  0,   "Gadget",  "use"),     # Insignia of the Horde
    (1973,   0,   "Gadget",  "use"),     # Orb of Deception
]
for iid, ench, exp_tag, exp_cat in special_use_cases:
    tag, _, _, cat, _ = lua.eval(f"_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({iid}, {ench}), {iid}, nil)")
    check(tag == exp_tag and cat == exp_cat, f"Special-Use item {iid} (ench={ench}): expected ({exp_tag}, {exp_cat}), got ({tag}, {cat})")
print(f"[PASS 3] All {len(special_use_cases)} Situational Use:/Equip: & Speed/Mount items tagged accurately")


# ============================================================================
# 4. Full Darkmoon Faire & Darkmoon Rep Tagging + Grey-Junk & Guild Bank Trash Immunity!
# ============================================================================
dmf_rep_ids = [
    (5134,  "5x -> +50 DMF Rep & 1 Ticket",   "Yebb Neblegear"),
    (11407, "5x -> +100 DMF Rep & 4 Tickets", "Yebb Neblegear"),
    (4582,  "5x -> +150 DMF Rep & 8 Tickets", "Yebb Neblegear"),
    (5117,  "5x -> +200 DMF Rep & 12 Tickets","Yebb Neblegear"),
    (11404, "5x -> +250 DMF Rep & 20 Tickets","Yebb Neblegear"),
    (19933, "10x -> +250 DMF Rep & 20 Tickets","Yebb Neblegear"),
    (3240,  "10x -> +50 DMF Rep & 1 Ticket",  "Kerri Hicks"),
    (3486,  "7x -> +100 DMF Rep & 4 Tickets", "Kerri Hicks"),
    (3835,  "3x -> +150 DMF Rep & 8 Tickets", "Kerri Hicks"),
    (7945,  "1x -> +200 DMF Rep & 12 Tickets","Kerri Hicks"),
    (12644, "8x -> +250 DMF Rep & 20 Tickets","Kerri Hicks"),
    (4363,  "5x -> +50 DMF Rep & 1 Ticket",   "Rinling"),
    (4375,  "7x -> +100 DMF Rep & 4 Tickets", "Rinling"),
    (9313,  "36x -> +150 DMF Rep & 8 Tickets","Rinling"),
    (11590, "6x -> +200 DMF Rep & 12 Tickets","Rinling"),
    (15994, "6x -> +250 DMF Rep & 20 Tickets","Rinling"),
    (2309,  "3x -> +50 DMF Rep & 1 Ticket",   "Chronos"),
    (2314,  "3x -> +100 DMF Rep & 4 Tickets", "Chronos"),
    (5739,  "3x -> +150 DMF Rep & 8 Tickets", "Chronos"),
    (8185,  "1x -> +200 DMF Rep & 12 Tickets","Chronos"),
    (15564, "8x -> +250 DMF Rep & 20 Tickets","Chronos"),
]
for iid, exp_batch_rep, exp_npc in dmf_rep_ids:
    tag, _, _, cat, detail = lua.eval(f"_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({iid}, 0), {iid}, nil)")
    check(tag == "DMF REP" and cat == "darkmoon", f"DMF Rep item {iid}: expected ('DMF REP', 'darkmoon'), got ({tag}, {cat})")
    check(exp_batch_rep in str(detail) and exp_npc in str(detail), f"DMF Rep {iid} tooltip detail mismatch: {detail!r}")

# Grey Beast-Drop Immunity: 5134, 11407, 4582, 5117, 11404 (quality == 0 Poor/Grey!)
for grey_dmf_id in (5134, 11407, 4582, 5117, 11404):
    is_grey_prot = lua.eval(f"(_G.WOWEngine.BagRouter:IsProtectedFromGreyJunkSale(nil, nil, {grey_dmf_id}, MakeLink({grey_dmf_id}, 0)))")
    triage_mode = lua.eval(f"(_G.WOWEngine.BagRouter:ClassifyCompletedQuestItem(nil, nil, {grey_dmf_id}, MakeLink({grey_dmf_id}, 0)))")
    is_gbs_trash = lua.eval(f"(_G.WOWEngine.GuildBankSorter:IsTrashOrSellItem(MakeLink({grey_dmf_id}, 0), {grey_dmf_id}, 0, 15))")
    check(is_grey_prot is True, f"Grey DMF {grey_dmf_id} MUST be protected from grey auto-sell")
    check(triage_mode is None, f"Grey DMF {grey_dmf_id} MUST NOT receive DEL? quest badge")
    check(is_gbs_trash is False, f"Grey DMF {grey_dmf_id} MUST NOT be classified as Guild Bank trash!")

# Verify plain grey junk Broken Fang (7073) IS still classified as Guild Bank trash & placed at Slot 98 while Evil Bat Eye (11404) & Vibrant Plume (5117) sort to Top-Left Slot 1 & 8!
check(lua.eval("_G.WOWEngine.GuildBankSorter:IsTrashOrSellItem(MakeLink(7073, 0), 7073, 0, 15)") is True, "Plain grey Broken Fang (7073) must remain trash")

lua.execute("""
STATE.gbankTabs[1].slots = {
    [50] = { link = MakeLink(11404, 0), count = 5 }, -- Evil Bat Eye (Grey DMF!)
    [60] = { link = MakeLink(5117, 0),  count = 5 }, -- Vibrant Plume (Grey DMF!)
    [25] = { link = MakeLink(7073, 0),  count = 3 }, -- Broken Fang (Genuine Grey Trash!)
}
local cfg = _G.WOWEngine.GuildBankSorter:GetGuildConfig()
cfg.tabs[1] = { locked = false, cats = { ["General / Overflow"] = true, ["Quest / Rep Turn-Ins"] = true } }
GBANK_SNAP = _G.WOWEngine.GuildBankSorter:CaptureBankSnapshot(1)
GBANK_PLAN = _G.WOWEngine.GuildBankSorter:BuildOptimalSortPlan(GBANK_SNAP, false)
-- Simulate executing the generated swap/move steps on STATE.gbankTabs[1].slots
local slots = STATE.gbankTabs[1].slots
for _, st in ipairs(GBANK_PLAN.steps or {}) do
    local a, b = slots[st.srcSlot], slots[st.dstSlot]
    slots[st.dstSlot], slots[st.srcSlot] = a, b
end
""")
check(lua.eval("_G.WOWEngine.GuildBankSorter:ClassifyItem(MakeLink(11404, 0), nil).isTrashOrSell") is False, "Evil Bat Eye ClassifyItem.isTrashOrSell must be false")
check(lua.eval("_G.WOWEngine.GuildBankSorter:ClassifyItem(MakeLink(11404, 0), nil).candidates[1]") == "Quest / Rep Turn-Ins", "Evil Bat Eye must classify as Quest / Rep Turn-Ins")
slot_98_link = lua.eval("STATE.gbankTabs[1].slots[98] and STATE.gbankTabs[1].slots[98].link or ''")
slot_1_link = lua.eval("STATE.gbankTabs[1].slots[1] and STATE.gbankTabs[1].slots[1].link or ''")
slot_8_link = lua.eval("STATE.gbankTabs[1].slots[8] and STATE.gbankTabs[1].slots[8].link or ''")
check("7073:" in slot_98_link, f"Genuine grey Broken Fang must pack at bottom-right Slot 98, got {slot_98_link!r}")
check(("11404:" in slot_1_link and "5117:" in slot_8_link) or ("5117:" in slot_1_link and "11404:" in slot_8_link),
      f"Grey DMF Evil Bat Eye & Vibrant Plume must pack in Top-Left Row 1 (Slots 1 & 8), got ({slot_1_link!r}, {slot_8_link!r})")

# Tickets, Classic Cards/Decks, Forever Custom Cards/Decks & Sayge's Fortunes
dmf_other_cases = [
    (19182,  "DMF TIX"),  # Darkmoon Faire Prize Ticket
    (19227,  "DMF CARD"), # Ace of Beasts
    (19228,  "DMF DECK"), # Beasts Deck
    (250030, "DMF CARD"), # Custom Forever Three of Shadows ("Combine the Ace through Eight...")
    (250031, "DMF DECK"), # Custom Forever Shadows Deck ("Bring the deck to the Darkmoon Faire...")
    (250032, "DMF"),      # Sayge's Dark Fortune of Damage
]
for iid, exp_tag in dmf_other_cases:
    tag, _, _, cat, _ = lua.eval(f"_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({iid}, 0), {iid}, nil)")
    check(tag == exp_tag and cat == "darkmoon", f"DMF item {iid}: expected ({exp_tag}, 'darkmoon'), got ({tag}, {cat})")
print("[PASS 4] All 21 DMF Rep Turn-Ins, Grey-Trash & Guild Bank Immunity, Tickets, Classic/Forever Cards & Decks, and Sayge Fortunes verified")


# ============================================================================
# 5. Hard Negative / Zero-False-Positive Guard (Combat Trinkets, Potions, BoE Recipes, Cloth)
# ============================================================================
negative_ids = [
    18820,  # Talisman of Ephemeral Power (Use: Spell Damage)
    21180,  # Earthstrike (Use: Attack Power)
    19341,  # Lifegiving Gem (Use: Max Health)
    23558,  # The Burrower's Shell (Use: Damage Absorb)
    250040, # Frostbite Cleaver (Equip: Attack Speed + Enemy Movement Snare!)
    8827,   # Elixir of Water Walking (Stackable Consumable)
    5996,   # Elixir of Water Breathing (Stackable Consumable)
    6372,   # Swim Speed Potion (Stackable Consumable)
    14468,  # Pattern: Runecloth Bag (Unbound BoE Recipe)
    2592,   # Wool Cloth (Trade Goods)
    7073,   # Broken Fang (Plain Grey Junk)
]
for iid in negative_ids:
    tag = lua.eval(f"(_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({iid}, 0), {iid}, nil))")
    check(tag is None, f"NEGATIVE GUARD FAILED: Item {iid} MUST NOT be false-tagged, but got {tag!r}!")
print(f"[PASS 5] All {len(negative_ids)} Combat Trinkets, Enemy-Snare Weapons, Stackable Potions, BoE Recipes & Trade Goods returned nil (0 false positives!)")


# ============================================================================
# 6. Category Filter Toggles, Slash Commands & Dual-Theme 0-Overlap Layout Audit
# ============================================================================
toggle_matrix = [
    ("water", 250001, "WWalk"),
    ("use",   18986,  "Port"),
    ("bop",   14511,  "BoP-Tail"),
    ("dmf",   11404,  "DMF REP"),
    ("speed", 7189,   "Speed+"),
]
for subcmd, sample_id, sample_tag in toggle_matrix:
    lua.execute(f'_G.WOWEngine.SpecialtyGearGuard:HandleSlash("{subcmd} off")')
    check(lua.eval(f"(_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({sample_id}, 0), {sample_id}, nil))") is None,
          f"/he specialty {subcmd} off must disable {sample_tag}")
    lua.execute(f'_G.WOWEngine.SpecialtyGearGuard:HandleSlash("{subcmd} on")')
    check(lua.eval(f"(_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({sample_id}, 0), {sample_id}, nil))") == sample_tag,
          f"/he specialty {subcmd} on must re-enable {sample_tag}")

# Populate mixed items in bag, open Manager Window, Tag Dialog & Settings Sub-Panel in BOTH IllusoryBias ("default") & Standard WoW ("wow") Questie themes!
lua.execute("""
STATE.bags[0] = {
    numSlots = 16,
    [1] = { itemID = 250001, link = MakeLink(250001, 0), count = 1 },
    [2] = { itemID = 14511,  link = MakeLink(14511, 0),  count = 1, isBound = true },
    [3] = { itemID = 18986,  link = MakeLink(18986, 0),  count = 1 },
    [4] = { itemID = 11404,  link = MakeLink(11404, 0),  count = 5 },
    [5] = { itemID = 7189,   link = MakeLink(7189, 0),   count = 1 },
    [6] = { itemID = 19022,  link = MakeLink(19022, 0),  count = 1 },
}
_G.WOWEngine.SpecialtyGearGuard:ToggleManagerWindow()
_G.WOWEngine.SpecialtyGearGuard:OpenTagDialog(MakeLink(250001, 0), 250001, "Tidewalker's Striders")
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
    for cat_key in ("all", "prof", "speed", "aquatic", "use", "bop_recipe", "darkmoon", "custom"):
        lua.execute(f'_G.WOWEngine.SpecialtyGearGuard:SetManagerCategoryFilter("{cat_key}")')
        ov_mgr = list(lua.eval("ResolveFrameRects(_G.WOWEngineSpecialtyManagerFrame)").values())
        check(len(ov_mgr) == 0, f"2D Overlap in WOWEngineSpecialtyManagerFrame (theme={theme_mode}, cat={cat_key}): {ov_mgr}")
    ov_dlg = list(lua.eval("ResolveFrameRects(_G.WOWEngineSpecialtyTagDialog)").values())
    check(len(ov_dlg) == 0, f"2D Overlap in WOWEngineSpecialtyTagDialog (theme={theme_mode}): {ov_dlg}")
    if lua.eval("_G.WOWEngineOptSubMail ~= nil"):
        ov_opt = list(lua.eval("ResolveFrameRects(_G.WOWEngineOptSubMail)").values())
        check(len(ov_opt) == 0, f"2D Overlap in WOWEngineOptSubMail (theme={theme_mode}): {ov_opt}")

print("[PASS 6] All 5 category toggles, 8 Manager filter tabs, Tag Dialog & Settings panel verified with 0 2D overlaps in both themes!")
print(f"\nALL {PASS_COUNT}/{PASS_COUNT} WOWENGINE v1.72.4 (FU-129) VERIFICATION GATES PASSED!")
