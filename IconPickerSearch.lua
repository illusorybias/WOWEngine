local addonName, NS = ...
NS.IconPickerSearch = NS.IconPickerSearch or {}
local IPS = NS.IconPickerSearch
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

-- ============================================================
-- FU-119: SEARCHABLE & SORTABLE ICON PICKER (Interface 16001)
-- Attaches a zero-taint, dual-theme companion Search & Sort panel to:
--   1. MacroPopupFrame (Macro creation / edit)
--   2. GuildBankPopupFrame (Guild Bank Tab name & icon editor)
--   3. BankPanel.TabSettingsMenu / AccountBankPanel.TabSettingsMenu (Personal / Warband Bank Tabs)
--   4. GearManagerPopupFrame (Equipment Manager Set icons)
--   5. Any IconSelectorPopupFrameTemplateMixin popup + standalone /he icons browser
-- ============================================================

IPS.SORT_MODES = {
    { id = "default",   label = "Sort: Default" },
    { id = "name_asc",  label = "Sort: Name (A-Z)" },
    { id = "name_desc", label = "Sort: Name (Z-A)" },
    { id = "category",  label = "Sort: Prof & Category" },
    { id = "id_asc",    label = "Sort: Icon ID" },
}

IPS.CATEGORIES = {
    { id = "all",    label = "All",    fullLabel = "All Icons",          rank = 0, width = 44 },
    { id = "prof",   label = "Profs",  fullLabel = "Professions",        rank = 1, width = 52 },
    { id = "mats",   label = "Mats",   fullLabel = "Mats & Potions",     rank = 2, width = 52 },
    { id = "bags",   label = "Bags",   fullLabel = "Bags & Gold",        rank = 3, width = 52 },
    { id = "gear",   label = "Gear",   fullLabel = "Gear & Weapons",     rank = 4, width = 52 },
    { id = "spells", label = "Spells", fullLabel = "Spells & Abilities", rank = 5, width = 64 },
}

local CAT_RANK = {
    prof   = 1,
    mats   = 2,
    bags   = 3,
    gear   = 4,
    spells = 5,
    misc   = 6,
}

local CAT_DISPLAY = {
    prof   = "Professions",
    mats   = "Mats & Potions",
    bags   = "Bags & Gold",
    gear   = "Gear & Weapons",
    spells = "Spells & Abilities",
    misc   = "Miscellaneous",
}

local TOKEN_SYNONYMS = {
    engraving    = "enchanting enchant enchanter disenchant",
    blacksmithing = "blacksmith bs smithing anvil forge hammer",
    alchemy      = "alch potion elixir flask transmute",
    herbalism    = "herb herbs plant flower lotus",
    mining       = "mine ore bar ingot stone pickaxe smelting",
    tailoring    = "tailor cloth bolt weave silk",
    leatherworking = "lw leather hide scale kit",
    engineering  = "eng gadget wrench gear bomb",
    fishing      = "fish angler pole lure",
    ingot        = "bar metal smelting mining blacksmith",
    ore          = "mining metal stone",
    stone        = "mining rock grinding",
    potion       = "alchemy alch first aid heal mana pot flask elixir",
    flask        = "alchemy potion elixir",
    elixir       = "alchemy potion flask",
    herb         = "herbalism alchemy flower leaf lotus",
    flower       = "herbalism herb plant",
    fabric       = "cloth tailoring bolt linen wool silk mageweave runecloth",
    pelt         = "skinning leatherworking hide leather fur wolf",
    leatherscrap = "skinning leatherworking leather hide",
    armorkit     = "leatherworking leather armor kit",
    food         = "cooking cook meat feast",
    fish         = "fishing cooking seafood",
    bag          = "container pouch sack storage bank",
    coin         = "gold money silver copper wealth bank",
    gem          = "jewelcrafting jc stone jewel",
    scroll       = "recipe inscription formula plans pattern manual",
    pick         = "mining pickaxe gather",
    hammer       = "blacksmithing smith mace tool",
    sword        = "weapon blade melee gear",
    blade        = "sword weapon dagger melee gear",
    blades       = "sword weapon dagger melee gear",
    flameblades  = "fire flame sword blade weapon",
    enchantweapon = "enchant enchanting weapon sword",
    flame        = "fire burn",
    fire         = "flame burn",
    frost        = "ice cold",
    ice          = "frost cold",
    holy         = "light sacred",
    shadow       = "dark",
    axe          = "weapon cleave melee gear",
    mace         = "weapon hammer blunt gear",
    staff        = "weapon caster pole gear",
    wand         = "weapon caster ranged gear",
    shield       = "armor tank block crest gear",
    bow          = "weapon ranged hunter gear",
    helmet       = "armor head helm crown gear",
    boots        = "armor feet shoes gear",
    gauntlets    = "armor hands gloves gear",
}

IPS.indexReady = false
IPS.clientEnriched = false
IPS.byKey = {}
IPS.staticKeysOrdered = {}
IPS.hookedPopups = {}
IPS.activePopup = nil
IPS.activePopupKind = nil
IPS.selectedIconValue = nil
IPS.sortModeIdx = 1
IPS.activeCategory = "all"
IPS.searchQuery = ""
IPS.scrollRowOffset = 0
IPS.filteredList = {}
IPS.popupNativeList = {}
IPS.popupNativeIndexMap = {}
IPS.panel = nil
IPS.reopenBtn = nil
IPS.collapsedByUser = false

local GRID_COLS = 8
local GRID_ROWS = 7
local GRID_VISIBLE = GRID_COLS * GRID_ROWS -- 56 icons visible at once
local CELL_SIZE = 36
local CELL_GAP = 4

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

function IPS:IsEnabled()
    if type(WOWEngineDB) == "table" and WOWEngineDB.enableIconPickerSearch == false then
        return false
    end
    return true
end

function IPS:SetEnabled(val)
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    WOWEngineDB.enableIconPickerSearch = (val ~= false)
    if not WOWEngineDB.enableIconPickerSearch and IPS.panel and SafeIsShown(IPS.panel) then
        IPS.panel:Hide()
    end
end

local function ClassifySlugCategory(slug, fid)
    local profAlias = (NS.ICON_SEARCH_PROF_ALIASES and fid and NS.ICON_SEARCH_PROF_ALIASES[fid]) or nil
    if profAlias and profAlias.cat then
        return profAlias.cat
    end
    if type(slug) ~= "string" or slug == "" then
        return "misc"
    end
    if string.sub(slug, 1, 6) == "trade_"
        or string.sub(slug, 1, 12) == "professions_"
        or string.sub(slug, 1, 13) == "ui_profession"
        or string.find(slug, "fishingpole", 1, true)
        or string.find(slug, "inv_pick_", 1, true)
        or string.find(slug, "tradeskill", 1, true) then
        return "prof"
    end
    if string.find(slug, "inv_misc_bag", 1, true)
        or string.find(slug, "inv_misc_coin", 1, true)
        or string.find(slug, "inv_box_", 1, true)
        or string.find(slug, "inv_crate_", 1, true)
        or string.find(slug, "inv_misc_pouch", 1, true)
        or string.find(slug, "inv_misc_quiver", 1, true)
        or string.find(slug, "inv_misc_ammo", 1, true)
        or string.find(slug, "inv_misc_key", 1, true) then
        return "bags"
    end
    if string.find(slug, "inv_ingot", 1, true)
        or string.find(slug, "inv_ore", 1, true)
        or string.find(slug, "inv_stone", 1, true)
        or string.find(slug, "inv_potion", 1, true)
        or string.find(slug, "inv_elixir", 1, true)
        or string.find(slug, "inv_flask", 1, true)
        or string.find(slug, "inv_alchemy", 1, true)
        or string.find(slug, "inv_enchant", 1, true)
        or string.find(slug, "inv_fabric", 1, true)
        or string.find(slug, "inv_misc_herb", 1, true)
        or string.find(slug, "inv_misc_flower", 1, true)
        or string.find(slug, "inv_misc_leatherscrap", 1, true)
        or string.find(slug, "inv_misc_pelt", 1, true)
        or string.find(slug, "inv_misc_armorkit", 1, true)
        or string.find(slug, "inv_misc_food", 1, true)
        or string.find(slug, "inv_misc_fish", 1, true)
        or string.find(slug, "inv_misc_gem", 1, true)
        or string.find(slug, "inv_jewelcrafting", 1, true)
        or string.find(slug, "inv_inscription", 1, true)
        or string.find(slug, "inv_scroll", 1, true)
        or string.find(slug, "inv_elemental", 1, true)
        or string.find(slug, "inv_misc_dust", 1, true) then
        return "mats"
    end
    if string.sub(slug, 1, 6) == "spell_"
        or string.sub(slug, 1, 8) == "ability_"
        or string.sub(slug, 1, 10) == "classicon_"
        or string.sub(slug, 1, 7) == "racial_"
        or string.sub(slug, 1, 4) == "pet_"
        or string.sub(slug, 1, 6) == "mount_" then
        return "spells"
    end
    if string.find(slug, "inv_sword", 1, true)
        or string.find(slug, "inv_axe", 1, true)
        or string.find(slug, "inv_mace", 1, true)
        or string.find(slug, "inv_hammer", 1, true)
        or string.find(slug, "inv_weapon", 1, true)
        or string.find(slug, "inv_staff", 1, true)
        or string.find(slug, "inv_wand", 1, true)
        or string.find(slug, "inv_shield", 1, true)
        or string.find(slug, "inv_spear", 1, true)
        or string.find(slug, "inv_throwing", 1, true)
        or string.find(slug, "inv_helmet", 1, true)
        or string.find(slug, "inv_crown", 1, true)
        or string.find(slug, "inv_shoulder", 1, true)
        or string.find(slug, "inv_chest", 1, true)
        or string.find(slug, "inv_bracer", 1, true)
        or string.find(slug, "inv_gauntlets", 1, true)
        or string.find(slug, "inv_glove", 1, true)
        or string.find(slug, "inv_belt", 1, true)
        or string.find(slug, "inv_pants", 1, true)
        or string.find(slug, "inv_boots", 1, true)
        or string.find(slug, "inv_shirt", 1, true)
        or string.find(slug, "inv_misc_cape", 1, true)
        or string.find(slug, "inv_jewelry", 1, true)
        or string.find(slug, "inv_trinket", 1, true)
        or string.find(slug, "inv_offhand", 1, true)
        or string.find(slug, "inv_tabard", 1, true) then
        return "gear"
    end
    return "misc"
end

local function HumanizeSlug(slug, fid)
    local profAlias = (NS.ICON_SEARCH_PROF_ALIASES and fid and NS.ICON_SEARCH_PROF_ALIASES[fid]) or nil
    if profAlias and type(profAlias.title) == "string" and profAlias.title ~= "" then
        return profAlias.title
    end
    if type(slug) ~= "string" or slug == "" then
        return "Icon #" .. tostring(fid or "?")
    end
    local clean = slug
    local prefix = nil
    if string.sub(clean, 1, 6) == "trade_" then
        prefix = "Trade"
        clean = string.sub(clean, 7)
    elseif string.sub(clean, 1, 12) == "professions_" then
        prefix = "Profession"
        clean = string.sub(clean, 13)
    elseif string.sub(clean, 1, 9) == "inv_misc_" then
        prefix = "Item"
        clean = string.sub(clean, 10)
    elseif string.sub(clean, 1, 4) == "inv_" then
        prefix = "Item"
        clean = string.sub(clean, 5)
    elseif string.sub(clean, 1, 6) == "spell_" then
        prefix = "Spell"
        clean = string.sub(clean, 7)
    elseif string.sub(clean, 1, 8) == "ability_" then
        prefix = "Ability"
        clean = string.sub(clean, 9)
    elseif string.sub(clean, 1, 10) == "classicon_" then
        prefix = "Class"
        clean = string.sub(clean, 11)
    end
    local words = {}
    for tok in string.gmatch(clean, "[^_%-]+") do
        if tok ~= "" then
            local cap = string.upper(string.sub(tok, 1, 1)) .. string.sub(tok, 2)
            table.insert(words, cap)
        end
    end
    local body = (#words > 0) and table.concat(words, " ") or slug
    if prefix then
        return prefix .. ": " .. body
    end
    return body
end

local function BuildSearchBlob(fid, slug, title, cat, extraTags)
    local parts = {
        tostring(fid or ""),
        tostring(slug or ""),
        string.gsub(tostring(slug or ""), "_", " "),
        string.lower(tostring(title or "")),
        string.lower(tostring(CAT_DISPLAY[cat] or cat or "")),
    }
    if extraTags and extraTags ~= "" then
        table.insert(parts, string.lower(extraTags))
    end
    if type(slug) == "string" and slug ~= "" then
        for tok in string.gmatch(slug, "[a-z]+") do
            local syn = TOKEN_SYNONYMS[tok]
            if syn then
                table.insert(parts, syn)
            end
        end
    end
    return table.concat(parts, " ")
end

local function NormalizeIconKey(iconVal)
    if iconVal == nil then return nil, nil, nil end
    local num = tonumber(iconVal)
    if num and num > 0 then
        return num, num, nil
    end
    if type(iconVal) == "string" and iconVal ~= "" and not (C and C.IsSecret and C.IsSecret(iconVal)) then
        local s = string.gsub(string.lower(iconVal), "\\", "/")
        s = string.gsub(s, "^interface/icons/", "")
        s = string.gsub(s, "%.blp$", "")
        return iconVal, nil, s
    end
    return nil, nil, nil
end

function IPS:GetOrCreateEntry(iconVal)
    local key, fid, strSlug = NormalizeIconKey(iconVal)
    if not key then return nil end
    local existing = IPS.byKey[key]
    if existing then return existing end

    local slug = strSlug or ""
    local profAlias = (NS.ICON_SEARCH_PROF_ALIASES and fid and NS.ICON_SEARCH_PROF_ALIASES[fid]) or nil
    local cat = ClassifySlugCategory(slug, fid)
    local title = HumanizeSlug(slug, fid)
    local sortKey = (slug ~= "" and slug) or string.lower(title)
    if profAlias and profAlias.title then
        -- Sort clean human title without prefix noise while keeping deterministic order
        sortKey = string.lower(string.gsub(profAlias.title, "^[A-Za-z]+:%s*", ""))
    elseif slug ~= "" then
        local strippedSlug = string.gsub(slug, "^inv_misc_", "")
        strippedSlug = string.gsub(strippedSlug, "^inv_", "")
        strippedSlug = string.gsub(strippedSlug, "^trade_", "")
        strippedSlug = string.gsub(strippedSlug, "^spell_", "")
        strippedSlug = string.gsub(strippedSlug, "^ability_", "")
        sortKey = strippedSlug .. "_" .. slug
    end

    local entry = {
        key = key,
        icon = iconVal,
        fid = fid or 0,
        slug = slug,
        title = title,
        sortName = string.lower(title),
        sortSlug = sortKey,
        cat = cat,
        catRank = CAT_RANK[cat] or 6,
        matchedNames = {},
        matchedSet = {},
        searchBlob = BuildSearchBlob(fid or key, slug, title, cat, profAlias and profAlias.tags or nil),
    }
    IPS.byKey[key] = entry
    return entry
end

function IPS:AttachMatchedName(iconVal, rawName, catHint)
    if type(rawName) ~= "string" or rawName == "" then return end
    if C and C.IsSecret and C.IsSecret(rawName) then return end
    local entry = IPS:GetOrCreateEntry(iconVal)
    if not entry then return end
    local clean = (C and C.Trim and C.Trim(rawName)) or rawName
    if clean == "" then return end
    local low = string.lower(clean)
    if entry.matchedSet[low] then return end
    entry.matchedSet[low] = true
    if #entry.matchedNames < 5 then
        table.insert(entry.matchedNames, clean)
    end
    -- Upgrade generic fallback title ("Icon #...") if runtime discovered a real spell/item name!
    if entry.slug == "" and string.sub(entry.title, 1, 6) == "Icon #" then
        entry.title = clean
        entry.sortName = low
        entry.sortSlug = low
    end
    if catHint and entry.cat == "misc" and CAT_RANK[catHint] then
        entry.cat = catHint
        entry.catRank = CAT_RANK[catHint]
    end
    entry.searchBlob = entry.searchBlob .. " " .. low
end

function IPS:EnsureIndex()
    if not IPS.indexReady then
        IPS.indexReady = true
        local packed = NS.ICON_SEARCH_PACKED
        if type(packed) == "table" then
            for _, chunk in ipairs(packed) do
                if type(chunk) == "string" then
                    for pairStr in string.gmatch(chunk, "[^|]+") do
                        local fidStr, slug = string.match(pairStr, "^(%d+):(.+)$")
                        local fid = tonumber(fidStr)
                        if fid and slug and slug ~= "" then
                            local profAlias = NS.ICON_SEARCH_PROF_ALIASES and NS.ICON_SEARCH_PROF_ALIASES[fid] or nil
                            local cat = ClassifySlugCategory(slug, fid)
                            local title = HumanizeSlug(slug, fid)
                            local strippedSlug = string.gsub(slug, "^inv_misc_", "")
                            strippedSlug = string.gsub(strippedSlug, "^inv_", "")
                            strippedSlug = string.gsub(strippedSlug, "^trade_", "")
                            strippedSlug = string.gsub(strippedSlug, "^spell_", "")
                            strippedSlug = string.gsub(strippedSlug, "^ability_", "")
                            local entry = {
                                key = fid,
                                icon = fid,
                                fid = fid,
                                slug = slug,
                                title = title,
                                sortName = string.lower(title),
                                sortSlug = strippedSlug .. "_" .. slug,
                                cat = cat,
                                catRank = CAT_RANK[cat] or 6,
                                matchedNames = {},
                                matchedSet = {},
                                searchBlob = BuildSearchBlob(fid, slug, title, cat, profAlias and profAlias.tags or nil),
                            }
                            IPS.byKey[fid] = entry
                            table.insert(IPS.staticKeysOrdered, fid)
                        end
                    end
                end
            end
        end
        -- Guarantee all alias entries exist even if packed table was omitted in minimal tests
        if type(NS.ICON_SEARCH_PROF_ALIASES) == "table" then
            for fid, info in pairs(NS.ICON_SEARCH_PROF_ALIASES) do
                if not IPS.byKey[fid] then
                    local e = IPS:GetOrCreateEntry(fid)
                    if e and info then
                        e.title = info.title or e.title
                        e.sortName = string.lower(e.title)
                        e.cat = info.cat or e.cat
                        e.catRank = CAT_RANK[e.cat] or 6
                        e.searchBlob = e.searchBlob .. " " .. string.lower(tostring(info.tags or ""))
                        table.insert(IPS.staticKeysOrdered, fid)
                    end
                end
            end
        end
    end
    if not IPS.clientEnriched then
        IPS.clientEnriched = true
        pcall(IPS.EnrichFromClientData, IPS)
    end
end

local function SafeQuerySpellNameAndIcon(spellID)
    if not spellID then return nil, nil end
    if type(C_Spell) == "table" and type(C_Spell.GetSpellInfo) == "function" then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" then
            local nm = info.name
            local ic = info.iconID or info.originalIconID
            if type(nm) == "string" and nm ~= "" and not (C and C.IsSecret and C.IsSecret(nm)) and ic then
                return nm, ic
            end
        end
    end
    if type(GetSpellInfo) == "function" then
        local ok, nm, _, ic = pcall(GetSpellInfo, spellID)
        if ok and type(nm) == "string" and nm ~= "" and not (C and C.IsSecret and C.IsSecret(nm)) and ic then
            return nm, ic
        end
    end
    return nil, nil
end

local function SafeQueryItemNameAndIcon(itemID, fallbackName)
    local numID = tonumber(itemID)
    if not numID or numID <= 0 then return nil, nil end
    local icon = nil
    if C and type(C.GetItemInfoInstant) == "function" then
        local _, _, _, _, instIcon = C.GetItemInfoInstant(numID)
        icon = instIcon
    end
    if not icon and type(C_Item) == "table" and type(C_Item.GetItemIconByID) == "function" then
        local ok, ic = pcall(C_Item.GetItemIconByID, numID)
        if ok and ic then icon = ic end
    end
    local nm = fallbackName
    if (not nm or nm == "") and C and type(C.GetItemInfo) == "function" then
        local iName, _, _, _, _, _, _, _, _, iTex = C.GetItemInfo(numID)
        if type(iName) == "string" and iName ~= "" and not (C.IsSecret and C.IsSecret(iName)) then
            nm = iName
        end
        icon = icon or iTex
    end
    return nm, icon
end

function IPS:EnrichFromClientData()
    -- 1. Active character professions
    if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local okP, p1, p2, arch, fish, cook, fa = pcall(GetProfessions)
        if okP then
            for _, idx in ipairs({ p1, p2, arch, fish, cook, fa }) do
                if idx then
                    local okI, nm, ic = pcall(GetProfessionInfo, idx)
                    if okI and nm and ic then
                        IPS:AttachMatchedName(ic, nm, "prof")
                    end
                end
            end
        end
    end

    -- 2. WOWEngine verified Forever 1.60.1 catalogs (VendorRecipeAlert, ProfessionMatrices, FavorCatalogData)
    local VRA = NS and NS.VendorRecipeAlert
    if type(VRA) == "table" and type(VRA.VENDOR_RECIPES) == "table" then
        for _, rec in ipairs(VRA.VENDOR_RECIPES) do
            if type(rec) == "table" then
                if rec.itemID then
                    local nm, ic = SafeQueryItemNameAndIcon(rec.itemID, rec.name)
                    if nm and ic then IPS:AttachMatchedName(ic, nm, "mats") end
                end
                if rec.spellID then
                    local snm, sic = SafeQuerySpellNameAndIcon(rec.spellID)
                    if snm and sic then IPS:AttachMatchedName(sic, snm, "prof") end
                end
            end
        end
    end

    local PM = NS and NS.ProfessionMatrices
    if type(PM) == "table" then
        for _, tblKey in ipairs({ "QUEST_RECIPES", "DROP_RECIPES", "REPUTATION_RECIPES", "CAMP_RECIPES", "FOREVER_MATS_ECONOMY_CATALOG" }) do
            local tbl = PM[tblKey]
            if type(tbl) == "table" then
                for _, entry in ipairs(tbl) do
                    if type(entry) == "table" then
                        local iid = entry.itemID or entry.matID
                        if iid then
                            local nm, ic = SafeQueryItemNameAndIcon(iid, entry.name)
                            if nm and ic then IPS:AttachMatchedName(ic, nm, "mats") end
                        end
                        if entry.spellID then
                            local snm, sic = SafeQuerySpellNameAndIcon(entry.spellID)
                            if snm and sic then IPS:AttachMatchedName(sic, snm, "spells") end
                        end
                    end
                end
            end
        end
    end

    -- 3. Player Bags (0..5) so any custom Forever item in bags is immediately searchable by item name!
    if C and type(C.GetContainerNumSlots) == "function" and type(C.GetContainerItemDetails) == "function" then
        for bag = 0, 5 do
            local numSlots = C.GetContainerNumSlots(bag) or 0
            for slot = 1, numSlots do
                local tex, _, _, _, link, itemID = C.GetContainerItemDetails(bag, slot)
                if itemID or link then
                    local nm = (link and C.ExtractItemName and C.ExtractItemName(link)) or nil
                    local qNm, qIc = SafeQueryItemNameAndIcon(itemID, nm)
                    local finalIc = tex or qIc
                    local finalNm = qNm or nm
                    if finalIc and finalNm then
                        IPS:AttachMatchedName(finalIc, finalNm)
                    end
                end
            end
        end
    end

    -- 4. Open Guild Bank slots (if Guild Bank is open when editing a Guild Bank tab icon!)
    if type(GetNumGuildBankTabs) == "function" and type(GetGuildBankItemInfo) == "function" and type(GetGuildBankItemLink) == "function" then
        local okT, nTabs = pcall(GetNumGuildBankTabs)
        if okT and tonumber(nTabs) and tonumber(nTabs) > 0 then
            for tab = 1, math.min(8, tonumber(nTabs)) do
                for slot = 1, 98 do
                    local okI, tex = pcall(GetGuildBankItemInfo, tab, slot)
                    if okI and tex then
                        local okL, link = pcall(GetGuildBankItemLink, tab, slot)
                        local nm = (okL and link and C and C.ExtractItemName and C.ExtractItemName(link)) or nil
                        if nm and nm ~= "" then
                            IPS:AttachMatchedName(tex, nm)
                        end
                    end
                end
            end
        end
    end
end

-- Extract the native icon list from a Blizzard IconSelectorPopupFrame (or fallback to full catalog)
function IPS:HarvestPopupIcons(popup)
    IPS:EnsureIndex()
    local list = {}
    local idxMap = {}
    local seen = {}

    local function addNative(iconVal, nativeIdx)
        if iconVal == nil then return end
        local entry = IPS:GetOrCreateEntry(iconVal)
        if not entry then return end
        if nativeIdx and not idxMap[entry.key] then
            idxMap[entry.key] = nativeIdx
        end
        if not seen[entry.key] then
            seen[entry.key] = true
            table.insert(list, {
                entry = entry,
                nativeIdx = nativeIdx or (#list + 1),
                inProvider = (nativeIdx ~= nil),
            })
        end
    end

    if type(popup) == "table" and not SafeIsForbiddenFrame(popup) then
        -- 1. popup.IconSelector (selections data provider functions)
        local sel = popup.IconSelector
        if type(sel) == "table" and type(sel.getNumSelections) == "function" and type(sel.getSelection) == "function" then
            local okN, n = pcall(sel.getNumSelections)
            if okN and type(n) == "number" and n > 0 then
                for i = 1, n do
                    local okS, ic = pcall(sel.getSelection, i)
                    if okS and ic ~= nil then
                        addNative(ic, i)
                    end
                end
            end
        end

        -- 2. popup.iconDataProvider:GetNumIcons() / GetIconByIndex(i)
        if #list == 0 and type(popup.iconDataProvider) == "table" then
            local dp = popup.iconDataProvider
            if type(dp.GetNumIcons) == "function" and type(dp.GetIconByIndex) == "function" then
                local okN, n = pcall(dp.GetNumIcons, dp)
                if okN and type(n) == "number" and n > 0 then
                    for i = 1, n do
                        local okI, ic = pcall(dp.GetIconByIndex, dp, i)
                        if okI and ic ~= nil then
                            addNative(ic, i)
                        end
                    end
                end
            end
        end

        -- 3. popup:GetNumIcons() / popup:GetIconByIndex(i)
        if #list == 0 and type(popup.GetNumIcons) == "function" and type(popup.GetIconByIndex) == "function" then
            local okN, n = pcall(popup.GetNumIcons, popup)
            if okN and type(n) == "number" and n > 0 then
                for i = 1, n do
                    local okI, ic = pcall(popup.GetIconByIndex, popup, i)
                    if okI and ic ~= nil then
                        addNative(ic, i)
                    end
                end
            end
        end
    end

    -- 4. Append all static dictionary icons not already in popup provider so every Classic/Forever icon is searchable!
    if #list == 0 then
        -- Question Mark first by default
        if IPS.byKey[134400] then
            addNative(134400, 1)
        end
    end
    for _, fid in ipairs(IPS.staticKeysOrdered) do
        if not seen[fid] then
            local entry = IPS.byKey[fid]
            if entry then
                seen[fid] = true
                table.insert(list, {
                    entry = entry,
                    nativeIdx = nil,
                    inProvider = false,
                })
            end
        end
    end

    IPS.popupNativeList = list
    IPS.popupNativeIndexMap = idxMap
    return list
end

local function SplitQueryTokens(rawQuery)
    local out = {}
    if type(rawQuery) ~= "string" then return out end
    local low = string.lower((C and C.Trim and C.Trim(rawQuery)) or rawQuery)
    for tok in string.gmatch(low, "%S+") do
        if tok ~= "" then
            table.insert(out, tok)
        end
    end
    return out
end

function IPS:RebuildFilteredIcons()
    IPS:EnsureIndex()
    if #IPS.popupNativeList == 0 then
        IPS:HarvestPopupIcons(IPS.activePopup)
    end

    local tokens = SplitQueryTokens(IPS.searchQuery)
    local wantCat = IPS.activeCategory or "all"
    local hasPopupProvider = false
    for _, rec in ipairs(IPS.popupNativeList) do
        if rec.inProvider then
            hasPopupProvider = true
            break
        end
    end

    local out = {}
    for pos, rec in ipairs(IPS.popupNativeList) do
        local e = rec.entry
        -- When no search/filter is active and a Blizzard popup supplied its own provider list,
        -- show the popup's exact provider icons (plus static icons whenever searching/filtering or standalone!).
        local allowSource = (not hasPopupProvider) or rec.inProvider or (#tokens > 0) or (wantCat ~= "all")
        if allowSource then
            local catOk = (wantCat == "all") or (e.cat == wantCat)
            if catOk then
                local matchOk = true
                for i = 1, #tokens do
                    if not string.find(e.searchBlob, tokens[i], 1, true) then
                        matchOk = false
                        break
                    end
                end
                if matchOk then
                    table.insert(out, {
                        entry = e,
                        nativeIdx = rec.nativeIdx,
                        inProvider = rec.inProvider,
                        orderPos = pos,
                    })
                end
            end
        end
    end

    local mode = (IPS.SORT_MODES[IPS.sortModeIdx] and IPS.SORT_MODES[IPS.sortModeIdx].id) or "default"
    if mode == "name_asc" then
        table.sort(out, function(a, b)
            if a.entry.sortSlug ~= b.entry.sortSlug then
                return a.entry.sortSlug < b.entry.sortSlug
            end
            return (a.entry.fid or 0) < (b.entry.fid or 0)
        end)
    elseif mode == "name_desc" then
        table.sort(out, function(a, b)
            if a.entry.sortSlug ~= b.entry.sortSlug then
                return a.entry.sortSlug > b.entry.sortSlug
            end
            return (a.entry.fid or 0) < (b.entry.fid or 0)
        end)
    elseif mode == "category" then
        table.sort(out, function(a, b)
            if a.entry.catRank ~= b.entry.catRank then
                return a.entry.catRank < b.entry.catRank
            end
            if a.entry.sortSlug ~= b.entry.sortSlug then
                return a.entry.sortSlug < b.entry.sortSlug
            end
            return (a.entry.fid or 0) < (b.entry.fid or 0)
        end)
    elseif mode == "id_asc" then
        table.sort(out, function(a, b)
            local af, bf = a.entry.fid or 0, b.entry.fid or 0
            if af ~= bf then return af < bf end
            return tostring(a.entry.key) < tostring(b.entry.key)
        end)
    else
        -- Default order: native provider order first, then static order
        table.sort(out, function(a, b)
            local ap = a.inProvider and 0 or 1
            local bp = b.inProvider and 0 or 1
            if ap ~= bp then return ap < bp end
            return a.orderPos < b.orderPos
        end)
    end

    IPS.filteredList = out
    local totalRows = math.max(1, math.ceil(#out / GRID_COLS))
    local maxRowOffset = math.max(0, totalRows - GRID_ROWS)
    if IPS.scrollRowOffset > maxRowOffset then
        IPS.scrollRowOffset = maxRowOffset
    end
    if IPS.scrollRowOffset < 0 then
        IPS.scrollRowOffset = 0
    end
    return out
end

-- Apply chosen icon onto the active Blizzard IconSelectorPopupFrame cleanly (zero taint, zero nil errors)
function IPS:SelectIconInBlizzardPopup(popup, iconVal)
    IPS.selectedIconValue = iconVal
    if type(popup) ~= "table" or SafeIsForbiddenFrame(popup) then
        return false
    end

    local key = NormalizeIconKey(iconVal)
    local nativeIdx = key and IPS.popupNativeIndexMap[key] or nil

    -- Resolve SelectedIconButton on modern IconSelectorPopupFrameTemplateMixin
    local selBtn = (popup.BorderBox and popup.BorderBox.SelectedIconArea and popup.BorderBox.SelectedIconArea.SelectedIconButton)
        or (popup.SelectedIconArea and popup.SelectedIconArea.SelectedIconButton)
        or popup.SelectedIconButton
        or nil

    local iconSelector = popup.IconSelector
    if type(iconSelector) == "table" then
        if nativeIdx then
            if type(iconSelector.SetSelectedIndex) == "function" then
                pcall(iconSelector.SetSelectedIndex, iconSelector, nativeIdx)
            else
                iconSelector.selectedIndex = nativeIdx
            end
            if type(iconSelector.ScrollToSelectedIndex) == "function" then
                pcall(iconSelector.ScrollToSelectedIndex, iconSelector)
            end
        else
            -- Prevent MacroPopupFrame from mistaking index 1 (QuestionMark) as still active when an unindexed icon is chosen
            if tonumber(iconVal) ~= 134400 then
                local curIdx = (type(iconSelector.GetSelectedIndex) == "function" and iconSelector:GetSelectedIndex()) or iconSelector.selectedIndex
                if curIdx == 1 then
                    if type(iconSelector.SetSelectedIndex) == "function" then
                        pcall(iconSelector.SetSelectedIndex, iconSelector, nil)
                    else
                        iconSelector.selectedIndex = nil
                    end
                end
            end
        end

        if type(iconSelector.selectedCallback) == "function" then
            pcall(iconSelector.selectedCallback, nativeIdx or 2, iconVal)
        end

        if type(selBtn) == "table" and not SafeIsForbiddenFrame(selBtn) then
            if type(selBtn.SetIconTexture) == "function" then
                pcall(selBtn.SetIconTexture, selBtn, iconVal)
            elseif selBtn.Icon and type(selBtn.Icon.SetTexture) == "function" then
                pcall(selBtn.Icon.SetTexture, selBtn.Icon, iconVal)
            end
        end

        popup.selectedIconTexture = iconVal
        -- BankPanel.TabSettingsMenu & AccountBankPanel.TabSettingsMenu store the chosen fileDataID on self.selectedIcon
        if popup.selectedIcon == nil or type(popup.selectedIcon) ~= "number" or popup.selectedIcon > 10000
            or IPS.activePopupKind == "banktab" then
            popup.selectedIcon = iconVal
        end
        if type(popup.selectedTabData) == "table" then
            popup.selectedTabData.icon = iconVal
        end
    else
        -- Legacy Classic popup fallback (no popup.IconSelector)
        popup.selectedIcon = nativeIdx or iconVal
        popup.selectedIconTexture = iconVal
        if type(selBtn) == "table" and not SafeIsForbiddenFrame(selBtn) and type(selBtn.SetIconTexture) == "function" then
            pcall(selBtn.SetIconTexture, selBtn, iconVal)
        end
        if popup == _G.MacroPopupFrame and type(_G.MacroPopupFrame_Update) == "function" then
            pcall(_G.MacroPopupFrame_Update)
            popup.selectedIconTexture = iconVal
        elseif popup == _G.GuildBankPopupFrame and type(_G.GuildBankPopupFrame_Update) == "function" then
            pcall(_G.GuildBankPopupFrame_Update)
            popup.selectedIconTexture = iconVal
        elseif popup == _G.GearManagerPopupFrame and type(_G.GearManagerPopupFrame_Update) == "function" then
            pcall(_G.GearManagerPopupFrame_Update)
            popup.selectedIconTexture = iconVal
        end
    end

    -- Trigger Blizzard's own EditBox / OkayButton validation so Okay enables immediately when name is already filled
    local eb = (popup.BorderBox and popup.BorderBox.IconSelectorEditBox)
        or popup.EditBox
        or _G.MacroPopupEditBox
        or _G.GuildBankPopupEditBox
        or nil
    if type(eb) == "table" and not SafeIsForbiddenFrame(eb) then
        if type(eb.GetScript) == "function" then
            local okS, fn = pcall(eb.GetScript, eb, "OnTextChanged")
            if okS and type(fn) == "function" then
                pcall(fn, eb, false)
            end
        end
    end
    if type(popup.ValidateInfo) == "function" then
        pcall(popup.ValidateInfo, popup)
    end
    return true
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

function IPS:CycleSortMode(reverse)
    local n = #IPS.SORT_MODES
    if reverse then
        IPS.sortModeIdx = ((IPS.sortModeIdx - 2) % n) + 1
    else
        IPS.sortModeIdx = (IPS.sortModeIdx % n) + 1
    end
    IPS.scrollRowOffset = 0
    IPS:RefreshUI()
end

function IPS:SetSortMode(modeId)
    for idx, m in ipairs(IPS.SORT_MODES) do
        if m.id == modeId then
            IPS.sortModeIdx = idx
            IPS.scrollRowOffset = 0
            IPS:RefreshUI()
            return true
        end
    end
    return false
end

function IPS:SetCategoryFilter(catId)
    IPS.activeCategory = catId or "all"
    IPS.scrollRowOffset = 0
    IPS:RefreshUI()
end

function IPS:SetSearchQuery(query)
    IPS.searchQuery = tostring(query or "")
    IPS.scrollRowOffset = 0
    if IPS.panel and IPS.panel.searchBox and IPS.panel.searchBox:GetText() ~= IPS.searchQuery then
        IPS.panel.searchBox:SetText(IPS.searchQuery)
    end
    IPS:RefreshUI()
end

function IPS:CreatePanel()
    if IPS.panel then return IPS.panel end

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineIconPickerPanel", UIParent, template)
    f:SetSize(364, 446)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(120)
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:Hide()

    local headerBg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    headerBg:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    headerBg:SetHeight(32)
    if headerBg.SetColorTexture then
        headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.98)
    end

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    titleFS:SetPoint("RIGHT", f, "TOPRIGHT", -42, -12)
    titleFS:SetJustifyH("LEFT")
    if titleFS.SetWordWrap then titleFS:SetWordWrap(false) end
    if titleFS.SetMaxLines then titleFS:SetMaxLines(1) end
    titleFS:SetText("|cff00aeffWOWEngine|r Icon Search & Sort")
    f.titleFS = titleFS

    local closeBtn = CreateFrame("Button", "WOWEngineIconPickerCloseBtn", f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function()
        IPS.collapsedByUser = (IPS.activePopup ~= nil and SafeIsShown(IPS.activePopup))
        f:Hide()
        IPS:UpdateReopenTab()
    end)
    f.closeBtn = closeBtn

    -- Row 1: Search EditBox + Clear Button (y = -44, h = 24; 14px left/right margins)
    local searchWrap = CreateFrame("Frame", nil, f, template)
    searchWrap:SetSize(272, 24)
    searchWrap:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -44)
    f.searchWrap = searchWrap

    local searchBox = CreateFrame("EditBox", "WOWEngineIconPickerSearchBox", searchWrap)
    searchBox:SetPoint("TOPLEFT", searchWrap, "TOPLEFT", 8, -2)
    searchBox:SetPoint("BOTTOMRIGHT", searchWrap, "BOTTOMRIGHT", -8, 2)
    searchBox:SetAutoFocus(false)
    if searchBox.SetFontObject then
        searchBox:SetFontObject("ChatFontNormal")
    elseif searchBox.SetFont and STANDARD_TEXT_FONT then
        searchBox:SetFont(STANDARD_TEXT_FONT, 12, "")
    end
    if searchBox.SetTextInsets then searchBox:SetTextInsets(2, 2, 0, 0) end

    local placeholderFS = searchWrap:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    placeholderFS:SetPoint("LEFT", searchWrap, "LEFT", 10, 0)
    placeholderFS:SetPoint("RIGHT", searchWrap, "RIGHT", -8, 0)
    placeholderFS:SetJustifyH("LEFT")
    if placeholderFS.SetWordWrap then placeholderFS:SetWordWrap(false) end
    if placeholderFS.SetMaxLines then placeholderFS:SetMaxLines(1) end
    placeholderFS:SetText("Search name, prof, spell, item, or ID...")
    f.placeholderFS = placeholderFS

    searchBox:SetScript("OnEditFocusGained", function()
        placeholderFS:Hide()
    end)
    searchBox:SetScript("OnEditFocusLost", function(self)
        local txt = self:GetText() or ""
        if txt == "" then placeholderFS:Show() end
    end)
    searchBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    searchBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    searchBox:SetScript("OnTextChanged", function(self)
        local txt = self:GetText() or ""
        if txt == "" and not (self.HasFocus and self:HasFocus()) then
            placeholderFS:Show()
        else
            placeholderFS:Hide()
        end
        if IPS.searchQuery ~= txt then
            IPS.searchQuery = txt
            IPS.scrollRowOffset = 0
            IPS:RefreshUI()
        end
    end)
    f.searchBox = searchBox

    local clearBtn = CreateFrame("Button", "WOWEngineIconPickerClearBtn", f, "UIPanelButtonTemplate")
    clearBtn:SetSize(58, 24)
    clearBtn:SetPoint("LEFT", searchWrap, "RIGHT", 6, 0)
    FitSingleLineBtn(clearBtn, "Clear")
    clearBtn:SetScript("OnClick", function()
        IPS.searchQuery = ""
        IPS.activeCategory = "all"
        IPS.scrollRowOffset = 0
        searchBox:SetText("")
        searchBox:ClearFocus()
        placeholderFS:Show()
        IPS:RefreshUI()
    end)
    f.clearBtn = clearBtn

    -- Row 2: Sort Selector Button + Match Count (y = -72, h = 22)
    local sortBtn = CreateFrame("Button", "WOWEngineIconPickerSortBtn", f, "UIPanelButtonTemplate")
    sortBtn:SetSize(188, 22)
    sortBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -72)
    if sortBtn.RegisterForClicks then
        sortBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    sortBtn:SetScript("OnClick", function(_, mouseBtn)
        IPS:CycleSortMode(mouseBtn == "RightButton")
    end)
    sortBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Sort Icon Order|r")
        GameTooltip:AddLine("Left-Click: Cycle next sort mode\nRight-Click: Cycle previous sort mode", 0.9, 0.95, 1.0, true)
        GameTooltip:AddLine("Modes: Default -> Name (A-Z) -> Name (Z-A) -> Prof & Category -> Icon ID", 0.75, 0.85, 0.95, true)
        GameTooltip:Show()
    end)
    sortBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    f.sortBtn = sortBtn

    local countFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countFS:SetPoint("LEFT", sortBtn, "RIGHT", 8, 0)
    countFS:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    countFS:SetJustifyH("RIGHT")
    if countFS.SetWordWrap then countFS:SetWordWrap(false) end
    if countFS.SetMaxLines then countFS:SetMaxLines(1) end
    f.countFS = countFS

    -- Row 3: 6 Category Quick-Filter Pills (y = -98, h = 20; 44+52+52+52+52+64 + 5*4 = 336px exact!)
    f.catButtons = {}
    local prevCatBtn = nil
    for idx, catDef in ipairs(IPS.CATEGORIES) do
        local cb = CreateFrame("Button", "WOWEngineIconPickerCatBtn" .. idx, f, "UIPanelButtonTemplate")
        cb:SetSize(catDef.width, 20)
        if not prevCatBtn then
            cb:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -98)
        else
            cb:SetPoint("LEFT", prevCatBtn, "RIGHT", 4, 0)
        end
        cb.catId = catDef.id
        cb.baseLabel = catDef.label
        cb.fullLabel = catDef.fullLabel
        FitSingleLineBtn(cb, catDef.label)
        cb:SetScript("OnClick", function()
            IPS:SetCategoryFilter(catDef.id)
        end)
        cb:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cffffd100Filter: " .. tostring(catDef.fullLabel) .. "|r")
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        f.catButtons[idx] = cb
        prevCatBtn = cb
    end

    -- Virtualized 8x7 Icon Grid (y = -124, 316x276) + MouseWheel scrolling + Right Scroll Track
    local gridFrame = CreateFrame("Frame", "WOWEngineIconPickerGrid", f)
    gridFrame:SetSize(GRID_COLS * CELL_SIZE + (GRID_COLS - 1) * CELL_GAP, GRID_ROWS * CELL_SIZE + (GRID_ROWS - 1) * CELL_GAP)
    gridFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -124)
    gridFrame:EnableMouseWheel(true)
    gridFrame:SetScript("OnMouseWheel", function(_, delta)
        local step = IsShiftKeyDown and IsShiftKeyDown() and GRID_ROWS or 2
        IPS.scrollRowOffset = IPS.scrollRowOffset - (delta > 0 and step or -step)
        IPS:RefreshGridOnly()
    end)
    f.gridFrame = gridFrame

    local scrollSlider = CreateFrame("Slider", "WOWEngineIconPickerSlider", f, "OptionsSliderTemplate")
    scrollSlider:SetOrientation("VERTICAL")
    scrollSlider:SetSize(14, 276)
    scrollSlider:SetPoint("TOPLEFT", gridFrame, "TOPRIGHT", 6, 0)
    scrollSlider:SetMinMaxValues(0, 0)
    scrollSlider:SetValueStep(1)
    if scrollSlider.SetObeyStepOnDrag then scrollSlider:SetObeyStepOnDrag(true) end
    local lowFS = _G["WOWEngineIconPickerSliderLow"] or scrollSlider.Low
    local highFS = _G["WOWEngineIconPickerSliderHigh"] or scrollSlider.High
    local txtFS = _G["WOWEngineIconPickerSliderText"] or scrollSlider.Text
    if lowFS and lowFS.SetText then lowFS:SetText("") end
    if highFS and highFS.SetText then highFS:SetText("") end
    if txtFS and txtFS.SetText then txtFS:SetText("") end
    scrollSlider:SetScript("OnValueChanged", function(_, value)
        local rowVal = math.floor((tonumber(value) or 0) + 0.5)
        if rowVal ~= IPS.scrollRowOffset then
            IPS.scrollRowOffset = rowVal
            IPS:RefreshGridOnly(true)
        end
    end)
    f.scrollSlider = scrollSlider

    f.iconButtons = {}
    for idx = 1, GRID_VISIBLE do
        local r = math.floor((idx - 1) / GRID_COLS)
        local c = (idx - 1) % GRID_COLS
        local btn = CreateFrame("Button", "WOWEngineIconPickerCell" .. idx, gridFrame)
        btn:SetSize(CELL_SIZE, CELL_SIZE)
        btn:SetPoint("TOPLEFT", gridFrame, "TOPLEFT", c * (CELL_SIZE + CELL_GAP), -r * (CELL_SIZE + CELL_GAP))

        local slotBg = btn:CreateTexture(nil, "BACKGROUND")
        slotBg:SetAllPoints(btn)
        if slotBg.SetColorTexture then
            slotBg:SetColorTexture(0.05, 0.08, 0.14, 0.92)
        end
        btn.slotBg = slotBg

        local tex = btn:CreateTexture(nil, "ARTWORK")
        tex:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
        tex:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
        btn.iconTex = tex

        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(btn)
        hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
        if hl.SetBlendMode then hl:SetBlendMode("ADD") end

        local selBorder = btn:CreateTexture(nil, "OVERLAY")
        selBorder:SetAllPoints(btn)
        selBorder:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        if selBorder.SetBlendMode then selBorder:SetBlendMode("ADD") end
        selBorder:Hide()
        btn.selBorder = selBorder

        btn:SetScript("OnClick", function(self)
            local rec = self.iconRec
            if not rec or not rec.entry then return end
            IPS:SelectIconInBlizzardPopup(IPS.activePopup, rec.entry.icon)
            IPS:RefreshGridOnly()
            if f.selectedFS then
                f.selectedFS:SetText("|cff00ff88" .. tostring(rec.entry.title) .. "|r")
            end
        end)

        btn:SetScript("OnEnter", function(self)
            local rec = self.iconRec
            if not rec or not rec.entry or not GameTooltip then return end
            local e = rec.entry
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cffffd100" .. tostring(e.title) .. "|r")
            if e.slug and e.slug ~= "" then
                GameTooltip:AddLine("Texture: |cff88ccff" .. tostring(e.slug) .. "|r", 0.85, 0.9, 1.0)
            end
            if #e.matchedNames > 0 then
                GameTooltip:AddLine("Used by: |cff00ff88" .. table.concat(e.matchedNames, ", ") .. "|r", 0.85, 1.0, 0.9, true)
            end
            GameTooltip:AddLine(string.format("Category: |cffffffff%s|r   |   ID: |cffffd100%s|r",
                tostring(CAT_DISPLAY[e.cat] or e.cat), tostring(e.fid and e.fid > 0 and e.fid or e.key)), 0.75, 0.8, 0.88)
            if IPS.activePopup and SafeIsShown(IPS.activePopup) then
                GameTooltip:AddLine("Click to select this icon in the open Blizzard picker.", 0.65, 0.95, 0.65)
            end
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        f.iconButtons[idx] = btn
    end

    -- Row 4: Footer Navigation & Selected Icon Label (y = -408, h = 22)
    local prevBtn = CreateFrame("Button", "WOWEngineIconPickerPrevBtn", f, "UIPanelButtonTemplate")
    prevBtn:SetSize(56, 22)
    prevBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -408)
    FitSingleLineBtn(prevBtn, "< Prev")
    prevBtn:SetScript("OnClick", function()
        IPS.scrollRowOffset = math.max(0, IPS.scrollRowOffset - GRID_ROWS)
        IPS:RefreshGridOnly()
    end)
    f.prevBtn = prevBtn

    local nextBtn = CreateFrame("Button", "WOWEngineIconPickerNextBtn", f, "UIPanelButtonTemplate")
    nextBtn:SetSize(56, 22)
    nextBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -408)
    FitSingleLineBtn(nextBtn, "Next >")
    nextBtn:SetScript("OnClick", function()
        local totalRows = math.max(1, math.ceil(#IPS.filteredList / GRID_COLS))
        local maxOff = math.max(0, totalRows - GRID_ROWS)
        IPS.scrollRowOffset = math.min(maxOff, IPS.scrollRowOffset + GRID_ROWS)
        IPS:RefreshGridOnly()
    end)
    f.nextBtn = nextBtn

    local selectedFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    selectedFS:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
    selectedFS:SetPoint("RIGHT", nextBtn, "LEFT", -6, 0)
    selectedFS:SetJustifyH("CENTER")
    if selectedFS.SetWordWrap then selectedFS:SetWordWrap(false) end
    if selectedFS.SetMaxLines then selectedFS:SetMaxLines(1) end
    selectedFS:SetText("|cffbbbbbbClick any icon to select|r")
    f.selectedFS = selectedFS

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "window",
            headerBg = headerBg,
            headerHeight = 32,
            closeBtn = closeBtn,
            titleFS = titleFS,
            subPanels = { searchWrap },
        })
    end

    IPS.panel = f
    return f
end

function IPS:UpdateReopenTab()
    local popup = IPS.activePopup
    if not popup or not SafeIsShown(popup) or not IPS.collapsedByUser or not IPS:IsEnabled() then
        if IPS.reopenBtn then IPS.reopenBtn:Hide() end
        return
    end
    if not IPS.reopenBtn then
        local btn = CreateFrame("Button", "WOWEngineIconPickerReopenBtn", UIParent, "UIPanelButtonTemplate")
        btn:SetSize(108, 22)
        btn:SetFrameStrata("DIALOG")
        btn:SetFrameLevel(125)
        FitSingleLineBtn(btn, "Icon Search")
        btn:SetScript("OnClick", function()
            IPS.collapsedByUser = false
            btn:Hide()
            if IPS.activePopup and SafeIsShown(IPS.activePopup) then
                IPS:AttachToPopup(IPS.activePopup, IPS.activePopupKind)
            end
        end)
        IPS.reopenBtn = btn
    end
    IPS.reopenBtn:ClearAllPoints()
    IPS.reopenBtn:SetPoint("BOTTOMRIGHT", popup, "TOPRIGHT", -4, 2)
    IPS.reopenBtn:Show()
end

function IPS:DockBesidePopup(popup)
    local f = IPS:CreatePanel()
    f:ClearAllPoints()
    if type(popup) ~= "table" or SafeIsForbiddenFrame(popup) or not SafeIsShown(popup) then
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        return
    end

    -- Match strata/level just above the active Blizzard popup
    if type(popup.GetFrameStrata) == "function" then
        local okS, st = pcall(popup.GetFrameStrata, popup)
        if okS and type(st) == "string" and st ~= "" then
            pcall(f.SetFrameStrata, f, st)
        end
    end
    if type(popup.GetFrameLevel) == "function" then
        local okL, lvl = pcall(popup.GetFrameLevel, popup)
        if okL and type(lvl) == "number" then
            pcall(f.SetFrameLevel, f, lvl + 10)
        end
    end

    -- Prefer docking to the RIGHT of popup; automatically flip to LEFT if near right screen edge
    local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1600
    local popRight = (type(popup.GetRight) == "function" and popup:GetRight()) or nil
    if popRight and (popRight + 372 > uiW) then
        f:SetPoint("TOPRIGHT", popup, "TOPLEFT", -6, 0)
    else
        f:SetPoint("TOPLEFT", popup, "TOPRIGHT", 6, 0)
    end
end

function IPS:RefreshGridOnly(fromSlider)
    local f = IPS.panel
    if not f then return end

    local list = IPS.filteredList
    local total = #list
    local totalRows = math.max(1, math.ceil(total / GRID_COLS))
    local maxOff = math.max(0, totalRows - GRID_ROWS)
    if IPS.scrollRowOffset > maxOff then IPS.scrollRowOffset = maxOff end
    if IPS.scrollRowOffset < 0 then IPS.scrollRowOffset = 0 end

    if f.scrollSlider and not fromSlider then
        f.scrollSlider:SetMinMaxValues(0, maxOff)
        f.scrollSlider:SetValue(IPS.scrollRowOffset)
    elseif f.scrollSlider then
        f.scrollSlider:SetMinMaxValues(0, maxOff)
    end

    local startIdx = IPS.scrollRowOffset * GRID_COLS
    local selKey = NormalizeIconKey(IPS.selectedIconValue)

    for i = 1, GRID_VISIBLE do
        local btn = f.iconButtons[i]
        local rec = list[startIdx + i]
        if rec and rec.entry then
            btn.iconRec = rec
            btn.iconTex:SetTexture(rec.entry.icon)
            if selKey ~= nil and rec.entry.key == selKey then
                btn.selBorder:Show()
            else
                btn.selBorder:Hide()
            end
            btn:Show()
        else
            btn.iconRec = nil
            btn.selBorder:Hide()
            btn:Hide()
        end
    end

    if f.prevBtn then f.prevBtn:SetEnabled(IPS.scrollRowOffset > 0) end
    if f.nextBtn then f.nextBtn:SetEnabled(IPS.scrollRowOffset < maxOff) end

    local curPage = math.floor(IPS.scrollRowOffset / GRID_ROWS) + 1
    local maxPage = math.max(1, math.ceil(totalRows / GRID_ROWS))
    if f.selectedFS then
        if selKey and IPS.byKey[selKey] then
            f.selectedFS:SetText(string.format("|cff00ff88%s|r |cffaaaaaa(%d/%d)|r", tostring(IPS.byKey[selKey].title), curPage, maxPage))
        else
            f.selectedFS:SetText(string.format("|cffbbbbbbPage %d / %d|r", curPage, maxPage))
        end
    end
end

function IPS:RefreshUI()
    local f = IPS:CreatePanel()
    local list = IPS:RebuildFilteredIcons()

    local sortMode = IPS.SORT_MODES[IPS.sortModeIdx] or IPS.SORT_MODES[1]
    FitSingleLineBtn(f.sortBtn, sortMode.label)

    local totalAvail = #IPS.popupNativeList
    if f.countFS then
        f.countFS:SetText(string.format("|cffffd100%d|r / %d icons", #list, totalAvail))
    end

    for _, cb in ipairs(f.catButtons or {}) do
        if cb.catId == IPS.activeCategory then
            FitSingleLineBtn(cb, "|cffffd100" .. cb.baseLabel .. "|r")
        else
            FitSingleLineBtn(cb, cb.baseLabel)
        end
    end

    IPS:RefreshGridOnly()
end

function IPS:AttachToPopup(popup, kindHint)
    if not IPS:IsEnabled() then return end
    if type(popup) ~= "table" or SafeIsForbiddenFrame(popup) then return end

    IPS.activePopup = popup
    IPS.activePopupKind = kindHint or "generic"
    if IPS.collapsedByUser then
        IPS:UpdateReopenTab()
        return
    end
    if IPS.reopenBtn then IPS.reopenBtn:Hide() end

    -- Read current selection from Blizzard popup if one is already set
    local selBtn = (popup.BorderBox and popup.BorderBox.SelectedIconArea and popup.BorderBox.SelectedIconArea.SelectedIconButton)
        or (popup.SelectedIconArea and popup.SelectedIconArea.SelectedIconButton)
        or nil
    if type(selBtn) == "table" and not SafeIsForbiddenFrame(selBtn) and type(selBtn.GetIconTexture) == "function" then
        local okT, curTex = pcall(selBtn.GetIconTexture, selBtn)
        if okT and curTex ~= nil then
            IPS.selectedIconValue = curTex
        end
    elseif popup.selectedIconTexture ~= nil then
        IPS.selectedIconValue = popup.selectedIconTexture
    end

    IPS:HarvestPopupIcons(popup)
    local f = IPS:CreatePanel()
    IPS:DockBesidePopup(popup)
    IPS:RefreshUI()
    f:Show()
    if f.Raise then pcall(f.Raise, f) end

    -- Deferred re-harvest on next tick if Blizzard populates iconDataProvider after OnShow
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if IPS.activePopup == popup and SafeIsShown(popup) and not IPS.collapsedByUser then
                IPS:HarvestPopupIcons(popup)
                IPS:DockBesidePopup(popup)
                IPS:RefreshUI()
            end
        end)
    end
end

function IPS:OnPopupHidden(popup)
    if IPS.activePopup == popup then
        IPS.activePopup = nil
        IPS.activePopupKind = nil
        IPS.collapsedByUser = false
        if IPS.reopenBtn then IPS.reopenBtn:Hide() end
        if IPS.panel and SafeIsShown(IPS.panel) then
            IPS.panel:Hide()
        end
    end
end

local function InferPopupKind(popup)
    if popup == _G.MacroPopupFrame then return "macro" end
    if popup == _G.GuildBankPopupFrame then return "guildbank" end
    if popup == _G.GearManagerPopupFrame then return "gearset" end
    if (_G.BankPanel and popup == _G.BankPanel.TabSettingsMenu)
        or (_G.AccountBankPanel and popup == _G.AccountBankPanel.TabSettingsMenu)
        or (_G.BankFrame and popup == _G.BankFrame.TabSettingsMenu) then
        return "banktab"
    end
    return "generic"
end

function IPS:HookPopupFrame(popup, kindHint)
    if type(popup) ~= "table" or SafeIsForbiddenFrame(popup) then return false end
    if IPS.hookedPopups[popup] then return true end
    if type(popup.HookScript) ~= "function" then return false end

    IPS.hookedPopups[popup] = true
    local kind = kindHint or InferPopupKind(popup)
    pcall(popup.HookScript, popup, "OnShow", function(self)
        IPS:AttachToPopup(self, kind)
    end)
    pcall(popup.HookScript, popup, "OnHide", function(self)
        IPS:OnPopupHidden(self)
    end)

    if SafeIsShown(popup) then
        IPS:AttachToPopup(popup, kind)
    end
    return true
end

function IPS:DiscoverAndHookPopups()
    if _G.MacroPopupFrame then
        IPS:HookPopupFrame(_G.MacroPopupFrame, "macro")
    end
    if _G.GuildBankPopupFrame then
        IPS:HookPopupFrame(_G.GuildBankPopupFrame, "guildbank")
    end
    if _G.GearManagerPopupFrame then
        IPS:HookPopupFrame(_G.GearManagerPopupFrame, "gearset")
    end
    if type(_G.PaperDollFrame) == "table" and type(_G.PaperDollFrame.EquipmentManagerPane) == "table"
        and _G.PaperDollFrame.EquipmentManagerPane.PopupFrame then
        IPS:HookPopupFrame(_G.PaperDollFrame.EquipmentManagerPane.PopupFrame, "gearset")
    end
    if type(_G.BankPanel) == "table" and _G.BankPanel.TabSettingsMenu then
        IPS:HookPopupFrame(_G.BankPanel.TabSettingsMenu, "banktab")
    end
    if type(_G.AccountBankPanel) == "table" and _G.AccountBankPanel.TabSettingsMenu then
        IPS:HookPopupFrame(_G.AccountBankPanel.TabSettingsMenu, "banktab")
    end
    if type(_G.BankFrame) == "table" then
        if _G.BankFrame.TabSettingsMenu then
            IPS:HookPopupFrame(_G.BankFrame.TabSettingsMenu, "banktab")
        end
        if type(_G.BankFrame.BankPanel) == "table" and _G.BankFrame.BankPanel.TabSettingsMenu then
            IPS:HookPopupFrame(_G.BankFrame.BankPanel.TabSettingsMenu, "banktab")
        end
    end

    -- Universal catch-all for any modern IconSelectorPopupFrameTemplateMixin instance
    if not IPS._mixinHooked and type(_G.IconSelectorPopupFrameTemplateMixin) == "table" and type(hooksecurefunc) == "function" then
        if type(_G.IconSelectorPopupFrameTemplateMixin.OnShow) == "function" then
            IPS._mixinHooked = true
            pcall(hooksecurefunc, _G.IconSelectorPopupFrameTemplateMixin, "OnShow", function(self)
                if type(self) == "table" and not SafeIsForbiddenFrame(self) then
                    IPS:HookPopupFrame(self, InferPopupKind(self))
                    IPS:AttachToPopup(self, InferPopupKind(self))
                end
            end)
            if type(_G.IconSelectorPopupFrameTemplateMixin.OnHide) == "function" then
                pcall(hooksecurefunc, _G.IconSelectorPopupFrameTemplateMixin, "OnHide", function(self)
                    IPS:OnPopupHidden(self)
                end)
            end
        end
    end
end

function IPS:OpenStandalone(initialQuery)
    IPS.collapsedByUser = false
    IPS.activePopup = nil
    IPS.activePopupKind = "standalone"
    IPS:HarvestPopupIcons(nil)
    local f = IPS:CreatePanel()
    IPS:DockBesidePopup(nil)
    if initialQuery and initialQuery ~= "" then
        IPS:SetSearchQuery(initialQuery)
    else
        IPS:RefreshUI()
    end
    f:Show()
    if f.Raise then pcall(f.Raise, f) end
end

function IPS:ToggleStandalone(initialQuery)
    if IPS.panel and SafeIsShown(IPS.panel) and (not initialQuery or initialQuery == "") then
        IPS.panel:Hide()
    else
        IPS:OpenStandalone(initialQuery)
    end
end

function IPS:HandleSlash(rawArgs)
    local arg = (C and C.Trim and C.Trim(rawArgs or "")) or tostring(rawArgs or "")
    local low = string.lower(arg)
    if low == "on" then
        IPS:SetEnabled(true)
        NS:Print("Icon Picker Search & Sort |cff00ff00Enabled|r (attaches automatically to Macro, Bank Tab, Guild Bank Tab & Gear Set icon pickers).")
    elseif low == "off" then
        IPS:SetEnabled(false)
        NS:Print("Icon Picker Search & Sort |cffff9900Disabled|r.")
    else
        IPS:ToggleStandalone(arg)
    end
end

local ipsEventFrame = CreateFrame("Frame")
pcall(ipsEventFrame.RegisterEvent, ipsEventFrame, "PLAYER_LOGIN")
pcall(ipsEventFrame.RegisterEvent, ipsEventFrame, "ADDON_LOADED")
pcall(ipsEventFrame.RegisterEvent, ipsEventFrame, "BANKFRAME_OPENED")
pcall(ipsEventFrame.RegisterEvent, ipsEventFrame, "GUILDBANKFRAME_OPENED")
pcall(ipsEventFrame.RegisterEvent, ipsEventFrame, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
ipsEventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" or event == "ADDON_LOADED"
        or event == "BANKFRAME_OPENED" or event == "GUILDBANKFRAME_OPENED"
        or event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        pcall(IPS.DiscoverAndHookPopups, IPS)
    end
end)
