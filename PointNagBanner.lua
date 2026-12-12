local addonName, NS = ...
NS.PointNagBanner = {}
local PNB = NS.PointNagBanner
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068 / OPT-5)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

PNB.frame = nil
PNB.legacyToastFrame = nil
PNB.ticker = nil
PNB.legacyFallbackTicker = nil
PNB.lastRoastIdx = 0
PNB.lastDismissIdx = 0
PNB.NAG_INTERVAL = 60            -- 60 seconds (1 minute) unspent talent / Legacy point reminder threshold
PNB.TICK_SECONDS = 5             -- Safe periodic check interval (5s) for talent nag banner
PNB.LEGACY_FALLBACK_SECONDS = 12 -- Lightweight non-combat fallback poll (12s) for Legacy Points
PNB.SNOOZE_SECONDS = 900         -- 15 minutes
PNB.LEGACY_SNOOZE_SECONDS = 1800 -- 30 minutes
PNB.MUTE_24H_SECONDS = 86400     -- 24 hours

-- Dedicated 60-second Legacy Point Toast state machine (C_Timer.NewTimer(60, ...))
PNB.legacyToastState = {
    lastUnspentCount = 0,
    timerHandle = nil,
    timerStartedAt = nil,
    timerTargetAt = nil,
    dismissedForCount = 0,
    sessionMuted = false,
    snoozeUntil = 0,
    lastSource = "none",
}

-- Known WoW: Forever (1.60.1) Legacy Tree IDs (Professions / Adventure / Resourcefulness)
PNB.FOREVER_LEGACY_TREE_IDS = { 1118, 1187 }

-- Session-scoped (GetTime-based) unspent-point tracking; always cleared on spend, 0 unspent, or logout/reload
PNB.session = {
    talentUnspentSince = nil,
    talentReminded = false,
    talentLastPts = 0,
    talentLastSpent = nil,
    legacyUnspentSince = nil,
    legacyReminded = false,
    legacyLastPts = 0,
}

local function SafeGetTime()
    if type(GetTime) == "function" then
        local ok, t = pcall(GetTime)
        if ok and type(t) == "number" then return t end
    end
    if type(time) == "function" then
        local ok, t = pcall(time)
        if ok and type(t) == "number" then return t end
    end
    return 0
end

local function SafeGetWallTime()
    if type(time) == "function" then
        local ok, t = pcall(time)
        if ok and type(t) == "number" then return t end
    end
    return 0
end

local function GetLiveSpentClassPointsSafe()
    if NS and type(NS.TalentAdvisor) == "table" and type(NS.TalentAdvisor.GetLiveTotalSpentClassPoints) == "function" then
        local ok, spent = pcall(NS.TalentAdvisor.GetLiveTotalSpentClassPoints, NS.TalentAdvisor)
        if ok and type(spent) == "number" and spent >= 0 then
            return spent
        end
    end
    return nil
end

-- 100 unique, clean, WoW-humored sarcastic roasts from a friendly guildie
PNB.ROASTS = {
    "Saving those talent points for World of Warcraft 2, or just hoping Hogger takes pity on you?",
    "Bold strategy leaving points unspent—are we speedrunning a grey parse today?",
    "Even Leeroy Jenkins spent his talent points before running into the whelp room.",
    "Fun fact: unspent talent points do NOT gain interest at the Stormwind Bank.",
    "You have unspent points sitting there like a hunter rolling Need on a healing mace.",
    "Are you hoarding those points for retirement, or did you forget what the 'N' key does?",
    "Your raid leader can sense unspent talent points from two continents away.",
    "Standing in fire AND holding unspent points? Truly a pioneer of Hard Mode.",
    "Mankrik's wife was found faster than you spend your talent points.",
    "Legend says if you save enough unspent points, Barrens chat finally becomes helpful. Spoiler: it won't.",
    "Spending those points is free—unlike the repair bill you're about to rack up.",
    "A level 5 Kobold just offered to take your candle AND your unspent points.",
    "Your DPS meter just filed a missing persons report on your talent tree.",
    "Did you also forget to train your new spell ranks, or is this an intentional self-nerf?",
    "Unspent points don't count as bonus stamina, no matter how hard you believe.",
    "Somewhere in Elwynn Forest, a Defias Pillager is laughing at your unspent talent points.",
    "Even a broken hearthstone works harder than those unspent points right now.",
    "Your guild's healers asked me to tell you that spending points reduces incoming embarrassment.",
    "Press 'N'. I promise the talent tree doesn't bite—unlike the boss you're about to pull.",
    "If hoarding unspent points were a profession, you'd already be 300/300 Artisan.",
    "You're basically fighting with one hand tied behind your back and a fishing pole equipped.",
    "Reminder: talent points expire never, but your party's patience expires in about 30 seconds.",
    "Plot twist: the real raid boss was your unopened talent window all along.",
    "That unspent point has been sitting in your tree longer than a DPS waiting in dungeon queue.",
    "Are you doing an 'Ironman No-Talents Challenge', or did you genuinely forget?",
    "Your gear score says 'hero of Azeroth,' your unspent points say 'just left Northshire Abbey.'",
    "Even Peons say 'Work, work' faster than you click a talent node.",
    "Not spending your points is bold—almost as bold as pulling Aggro before the tank lands a Sunder.",
    "The Spirit Healer wants to thank you personally for keeping her business booming.",
    "News flash: unspent points do not unlock the secret cow level.",
    "You've been holding those points for 2 minutes. Did your mouse run out of mana?",
    "Your spellbook called—it's worried you forgot how buttons work.",
    "Leaving points unspent is like bringing Rank 1 Frostbolt to Onyxia's Lair.",
    "At this rate, the Zeppelins will arrive on time before you spend a single point.",
    "Your talent tree looks emptier than the Auction House five minutes before server maintenance.",
    "You know you don't get a refund on unused talent points when you hit level 60, right?",
    "A Murloc just yelled 'Mrglgrgl!' which roughly translates to 'Spend your points, noob!'",
    "Friendly guildie check-in: those shiny points aren't decorative.",
    "If you wait any longer to spend those points, they'll turn grey and stop giving skill-ups.",
    "You're leaving free stats on the table—Auctionator would never approve of this inefficiency.",
    "Just checked Warcraft Logs: turns out unspent talent points don't boost your parse.",
    "You've got more unspent points than a Mage has excuses for not making conjured water.",
    "Stop admiring the unspent point counter and actually click a talent, champion.",
    "Even a Rogue in Stealth can't hide those unspent points from this banner.",
    "Did a Warlock cast Curse of Procrastination on your talent tree?",
    "Spend your points before the tank pulls—oh wait, the Hunter's pet already pulled.",
    "Your unspent points are collecting more dust than a Level 12 Enchanter's bank alt.",
    "Not even a Blessing of Wisdom can fix forgetting to spend your points.",
    "You're playing WoW Forever on Nightmare difficulty purely by ignoring your talent window.",
    "The Flight Master flies faster than you click your talent tree.",
    "Think of it this way: every minute those points sit unspent, a Gnome gets punted.",
    "Your talents are crying in the corner like a Paladin whose bubble just expired.",
    "Are those points Soulbound to your procrastination, or can we spend them today?",
    "Even Thrall and Varian agree on one thing: spend your unspent points already.",
    "You've held onto those points longer than someone refusing to vendor grey trash in a full bag.",
    "Pro tip from top guilds: allocating talent points is considered an advanced DPS increase.",
    "Your unspent points have officially gone AFK longer than the raid's off-tank.",
    "Clicking a talent node takes 0.5 seconds and costs 0 copper. Treat yourself.",
    "Did you forget to bind 'N', or are you just testing whether this addon actually works?",
    "At least you're consistent—consistently leaving free character power untouched.",
    "Your damage meter just whispered me: 'Please tell them to open their talent tree.'",
    "Unspent points are like unused health potions—great in theory, useless when you're on the floor.",
    "Somewhere, a Stitches abomination just smelled your unspent points and sped up.",
    "Even a Druid stuck in travel form gets to their talents faster than this.",
    "You're one unspent point away from getting out-DPS'd by a Battle Chicken.",
    "If this were a Raid Ready Check, your talent tree would have clicked 'Not Ready.'",
    "Two whole minutes! You could have run halfway across the Barrens in that time—almost.",
    "The Lich King isn't worried about your threat meter while those points stay unspent.",
    "Your class trainer is shaking their head from across the capital city.",
    "Don't make me summon a Warlock closet just to drag you to your talent tree.",
    "You're saving those points so hard a Goblin in Booty Bay wants to hire you as an accountant.",
    "Check your pulse AND your talent tree—one of them clearly hasn't moved in 2 minutes.",
    "Every time you ignore unspent points, an Engineer's Goblin Jumper Cables fail to rez.",
    "You've got unspent points glowing brighter than a Tier 2 Paladin in Ironforge.",
    "Are you waiting for a 50% off sale on talent points? Because they're already free.",
    "Even Goldshire innkeepers think you've been idling on those points for too long.",
    "Fun fact: spending points increases survival rates against sudden Fel Reaver footsteps.",
    "Your party thinks you're AFK-inspecting gear; little do they know you're hoarding talent points.",
    "A Level 1 Boar in Durotar just looked at your build and felt pretty confident.",
    "Remember that time you forgot to spend your points for 2 minutes? Oh wait, that's right now.",
    "Your talents have more unfulfilled potential than a Shaman begging for a 2H Windfury proc.",
    "Spend your points now and receive a 100% free upgrade from 'Noob' to 'Slightly Less Noob.'",
    "Not spending points is technically a pacifist run, right?",
    "Your keyboard has an 'N' key. It misses you. Give it a quick tap.",
    "Two minutes with unspent points—at this pace, Ahn'Qiraj gates will open twice first.",
    "Even a Priest out of mana has more active output than those unspent points.",
    "Warning: prolonged exposure to unspent points may result in getting roasted by your guild.",
    "You've been sitting on those points so long they're about to hatch into Onyxia whelps.",
    "Don't be shy—put those points to work before the next boss emote calls you out.",
    "Your alt army is judging you silently from the character select screen.",
    "Spending your points won't fix standing in void zones, but hey, it's a solid start.",
    "The Innkeeper says you're well-rested, so you have zero excuses for those unspent points.",
    "If hesitation dealt damage, you'd be top of the meter right now.",
    "Your talent tree just sent an in-game mail titled: 'Hello? Anybody home?'",
    "Two minutes without spending points—bold of you to handicap yourself for the content.",
    "Even a freshly tamed Hunter pet remembers to spend its points faster than this.",
    "Open the talent panel, pick a shiny icon, and pretend this friendly roast never happened.",
    "You have unspent points! Spend them before someone screenshots your build for guild Discord.",
    "Legend foretold of a hero who refused to click their talent tree... please don't be that hero.",
    "Last warning before I announce your unspent points in Trade Chat. Just kidding—go spend them!",
}

-- Sarcastic dismissal replies when the user mutes the graphical banner
PNB.DISMISS_REPLIES = {
    "Fine, hide the banner. Hogger sends his regards.",
    "Banner hidden. Don't come crying to me when a Kobold takes your candle.",
    "Alright, alright—banner silenced. I'll just silently judge your parse from chat.",
    "Banner dismissed. May your unspent points bring you warmth on the spirit healer run.",
    "Okay, Mr. 'I Don't Need Talents.' Chat reminders will keep the guild roast alive.",
    "Hiding the banner doesn't spend the points, champion. Just saying.",
    "Banner muted! Leeroy Jenkins approves of this reckless decision.",
    "Poof, banner gone. Your talent tree is still crying in the corner though.",
}

local function GetNagDB()
    if NS and NS.EnsureDB then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    if type(WOWEngineDB.pointNag) ~= "table" then
        WOWEngineDB.pointNag = {
            bannerMutedUntil = 0,
            bannerPermOff = false,
            chatMuted = false,
            legacyPermOff = false,
            legacyMutedUntil = 0,
            byChar = {},
        }
    end
    local db = WOWEngineDB.pointNag
    if db.bannerMutedUntil == nil then db.bannerMutedUntil = 0 end
    if db.bannerPermOff == nil then db.bannerPermOff = false end
    if db.chatMuted == nil then db.chatMuted = false end
    if db.legacyPermOff == nil then db.legacyPermOff = false end
    if db.legacyMutedUntil == nil then db.legacyMutedUntil = 0 end
    if type(db.byChar) ~= "table" then db.byChar = {} end
    return db
end

local function GetCharNagState()
    local db = GetNagDB()
    local cKey = C.CanonicalCharKey(C.GetPlayerName() or "Player") or "player"
    if type(db.byChar[cKey]) ~= "table" then
        db.byChar[cKey] = {
            talentFirstUnspentAt = nil,
            talentLastWarnAt = 0,
            legacyFirstUnspentAt = nil,
            legacyLastWarnAt = 0,
            snoozeUntil = 0,
        }
    end
    local st = db.byChar[cKey]
    if st.talentLastWarnAt == nil then st.talentLastWarnAt = st.lastWarnAt or 0 end
    if st.legacyLastWarnAt == nil then st.legacyLastWarnAt = 0 end
    if st.snoozeUntil == nil then st.snoozeUntil = 0 end
    return st, db
end

local function PickRandomRoast()
    local n = #PNB.ROASTS
    if n == 0 then return "You have unspent points waiting!" end
    local idx = math.random(1, n)
    if n > 1 and idx == PNB.lastRoastIdx then
        idx = (idx % n) + 1
    end
    PNB.lastRoastIdx = idx
    return PNB.ROASTS[idx]
end

local function PickDismissReply()
    local n = #PNB.DISMISS_REPLIES
    if n == 0 then return "Fine, hide the banner. Hogger sends his regards." end
    local idx = math.random(1, n)
    if n > 1 and idx == PNB.lastDismissIdx then
        idx = (idx % n) + 1
    end
    PNB.lastDismissIdx = idx
    return PNB.DISMISS_REPLIES[idx]
end

-- Cached dynamic scan of any WoW Forever Legacy API globals (scanned once after login, re-scannable via /he nag debug)
PNB.discoveredLegacyAPIs = nil
PNB.lastDetectInfo = { talentSource = "none", legacySource = "none", talentPts = 0, legacyPts = 0 }

local function SafeNotSecretString(val)
    if type(val) ~= "string" or val == "" then return nil end
    if C and C.IsSecret and C.IsSecret(val) then return nil end
    return val
end

local function DiscoverLegacyGlobals(forceRescan)
    if PNB.discoveredLegacyAPIs and not forceRescan then
        return PNB.discoveredLegacyAPIs
    end
    local found = {}
    local seen = {}
    local function addFn(label, fn)
        if type(fn) == "function" and not seen[label] then
            seen[label] = true
            table.insert(found, { label = label, fn = fn })
        end
    end

    -- Known explicit candidate APIs
    local explicitTables = { "C_Legacy", "C_LegacyTree", "C_LegacyTalents", "C_LegacyProgression", "C_LegacyPoints", "C_AccountLegacy" }
    local explicitMethods = { "GetUnspentPoints", "GetAvailablePoints", "GetLegacyPoints", "GetUnspentLegacyPoints", "GetAvailableLegacyPoints", "GetPoints" }
    for _, tName in ipairs(explicitTables) do
        local tbl = rawget(_G, tName)
        if type(tbl) == "table" then
            for _, mName in ipairs(explicitMethods) do
                if type(tbl[mName]) == "function" then
                    addFn(tName .. "." .. mName, tbl[mName])
                end
            end
        end
    end
    for _, gName in ipairs({ "GetUnspentLegacyPoints", "GetAvailableLegacyPoints", "GetLegacyPoints" }) do
        local fn = rawget(_G, gName)
        if type(fn) == "function" then
            addFn(gName, fn)
        end
    end

    -- Dynamic one-time discovery across _G for any C_*Legacy* namespaces or *Legacy*Point* getters
    pcall(function()
        for k, v in pairs(_G) do
            if type(k) == "string" then
                local low = string.lower(k)
                if string.find(low, "legacy", 1, true) then
                    if type(v) == "table" and string.sub(k, 1, 2) == "C_" then
                        for mk, mv in pairs(v) do
                            if type(mk) == "string" and type(mv) == "function" then
                                local mlow = string.lower(mk)
                                if (string.find(mlow, "unspent", 1, true) or string.find(mlow, "available", 1, true)
                                    or string.find(mlow, "point", 1, true) or string.find(mlow, "currency", 1, true))
                                    and string.sub(mlow, 1, 3) == "get" then
                                    addFn(k .. "." .. mk, mv)
                                end
                            end
                        end
                    elseif type(v) == "function" and string.sub(low, 1, 3) == "get"
                        and (string.find(low, "point", 1, true) or string.find(low, "unspent", 1, true)) then
                        addFn(k, v)
                    end
                end
            end
        end
    end)

    PNB.discoveredLegacyAPIs = found
    return found
end

local function InspectTraitCurrencyName(traitCurrencyID)
    if not traitCurrencyID or not C_Traits or not C_Traits.GetTraitCurrencyInfo then return nil end
    local ok, flags, curType, currencyTypesID = pcall(C_Traits.GetTraitCurrencyInfo, traitCurrencyID)
    if ok and type(currencyTypesID) == "number" and currencyTypesID > 0 and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local okC, cInfo = pcall(C_CurrencyInfo.GetCurrencyInfo, currencyTypesID)
        if okC and type(cInfo) == "table" then
            return SafeNotSecretString(cInfo.name)
        end
    end
    return nil
end

local function SafeIsUsableFrame(fr)
    if type(fr) ~= "table" then return false end
    if type(fr.IsForbidden) == "function" then
        local okF, forb = pcall(fr.IsForbidden, fr)
        if okF and forb then return false end
    end
    return true
end

local function SumTraitConfigCurrencies(configID, isClassConfig, treatGenericAsLegacy)
    if not configID or not C_Traits or not C_Traits.GetConfigInfo or not C_Traits.GetTreeCurrencyInfo then
        return 0, 0, nil
    end
    local okInfo, cfgInfo = pcall(C_Traits.GetConfigInfo, configID)
    if not okInfo or type(cfgInfo) ~= "table" or type(cfgInfo.treeIDs) ~= "table" then
        return 0, 0, nil
    end
    local professionType = (Enum and Enum.TraitConfigType and Enum.TraitConfigType.Profession) or 2
    local combatType = (Enum and Enum.TraitConfigType and Enum.TraitConfigType.Combat) or 1
    if (not isClassConfig) and (cfgInfo.type == professionType or cfgInfo.type == combatType) then
        return 0, 0, cfgInfo
    end

    local cfgName = SafeNotSecretString(cfgInfo.name) or ""
    local isLegacyConfig = (not isClassConfig) and (treatGenericAsLegacy == true or (string.find(string.lower(cfgName), "legacy", 1, true) ~= nil))
    local regularByCurrency = {}
    local legacyByCurrency = {}

    for _, treeID in ipairs(cfgInfo.treeIDs) do
        local okCur, curList = pcall(C_Traits.GetTreeCurrencyInfo, configID, treeID, true)
        if (not okCur) or type(curList) ~= "table" or #curList == 0 then
            okCur, curList = pcall(C_Traits.GetTreeCurrencyInfo, configID, treeID, false)
        end
        if okCur and type(curList) == "table" then
            for idx, cur in ipairs(curList) do
                if type(cur) == "table" and type(cur.quantity) == "number" and cur.quantity > 0 then
                    local cidKey = tostring(cur.traitCurrencyID or ("tree_" .. tostring(treeID) .. "_" .. tostring(idx)))
                    local cName = InspectTraitCurrencyName(cur.traitCurrencyID)
                    local isLegacyCurrency = cName and (string.find(string.lower(cName), "legacy", 1, true) ~= nil)
                    -- Never misclassify class-tree bonus currencies (e.g. Legacy Talented 5/5) as unspent Legacy Tree points
                    if (not isClassConfig) and (isLegacyConfig or isLegacyCurrency) then
                        if cur.quantity > (legacyByCurrency[cidKey] or 0) then
                            legacyByCurrency[cidKey] = cur.quantity
                        end
                    else
                        if cur.quantity > (regularByCurrency[cidKey] or 0) then
                            regularByCurrency[cidKey] = cur.quantity
                        end
                    end
                end
            end
        end
    end

    local regularSum, legacySum = 0, 0
    for _, q in pairs(regularByCurrency) do regularSum = regularSum + q end
    for _, q in pairs(legacyByCurrency) do legacySum = legacySum + q end
    return regularSum, legacySum, cfgInfo
end

-- Safe direct FontString reader on a known native Legacy frame (never walks UIParent!)
local function ReadDirectCounterField(fr, fieldNames)
    if not SafeIsUsableFrame(fr) then return 0, nil end
    for _, fName in ipairs(fieldNames) do
        local obj = rawget(fr, fName)
        if type(obj) == "number" and obj > 0 then
            return obj, fName
        elseif SafeIsUsableFrame(obj) then
            if type(obj.GetText) == "function" then
                local okT, txt = pcall(obj.GetText, obj)
                local clean = okT and SafeNotSecretString(txt) or nil
                if clean then
                    local num = tonumber(string.match(clean, "%d+"))
                    if num and num > 0 then
                        return num, fName
                    end
                end
            end
            for _, subName in ipairs({ "CurrencyAmount", "Amount", "Count", "Text", "Value" }) do
                local subObj = rawget(obj, subName)
                if SafeIsUsableFrame(subObj) and type(subObj.GetText) == "function" then
                    local okS, sTxt = pcall(subObj.GetText, subObj)
                    local sClean = okS and SafeNotSecretString(sTxt) or nil
                    if sClean then
                        local num = tonumber(string.match(sClean, "%d+"))
                        if num and num > 0 then
                            return num, fName .. "." .. subName
                        end
                    end
                end
            end
        end
    end
    return 0, nil
end

-- Nil-safe query of TalentAdvisor's standard 51-point build & Legacy Talented 5/5 status
local function GetStandard51BuildGuard()
    if NS.TalentAdvisor and type(NS.TalentAdvisor.GetStandard51BuildStatus) == "function" then
        local ok, status = pcall(NS.TalentAdvisor.GetStandard51BuildStatus, NS.TalentAdvisor)
        if ok and type(status) == "table" then
            return status
        end
    end
    return nil
end

-- Nil-safe detection of WoW: Forever (1.60.1) unspent Legacy Points across:
--   1. Forever Legacy Tree C_Traits configs (GetConfigIDByTreeID for 1118/1187 + Generic configs)
--   2. Direct & discovered Legacy global APIs (C_Legacy*, GetUnspentLegacyPoints, etc.)
--   3. C_CurrencyInfo Legacy Point currency entries
--   4. Safe direct references to native Forever Legacy UI frames/counters (ZERO recursive UIParent walks)
function PNB:GetUnspentLegacyPoints(classConfigID, alreadyFoundLegacy)
    local legacyPts = 0
    local source = "none"
    local std51 = GetStandard51BuildGuard()

    -- Resolve active class configID if caller omitted it so class talent points are never miscounted as Legacy Points
    if not classConfigID and type(C_ClassTalents) == "table" and type(C_ClassTalents.GetActiveConfigID) == "function" then
        local okCfg, cid = pcall(C_ClassTalents.GetActiveConfigID)
        if okCfg and type(cid) == "number" and cid > 0 then
            classConfigID = cid
        end
    end

    -- 1. Direct & dynamically discovered Forever Legacy API getters
    for _, entry in ipairs(DiscoverLegacyGlobals(false)) do
        local ok, val = pcall(entry.fn)
        if ok and type(val) == "number" and val > legacyPts then
            legacyPts = val
            source = entry.label
        end
    end

    -- 2. Known WoW: Forever (1.60.1) Legacy Tree IDs via C_Traits.GetConfigIDByTreeID (deduplicated per currency)
    if type(C_Traits) == "table" and type(C_Traits.GetConfigIDByTreeID) == "function" then
        local seenLegacyConfigs = {}
        for _, treeID in ipairs(PNB.FOREVER_LEGACY_TREE_IDS or { 1118, 1187 }) do
            local okCfg, cfgID = pcall(C_Traits.GetConfigIDByTreeID, treeID)
            if okCfg and type(cfgID) == "number" and cfgID > 0 and cfgID ~= classConfigID and not seenLegacyConfigs[cfgID] then
                seenLegacyConfigs[cfgID] = true
                local _, legSum = SumTraitConfigCurrencies(cfgID, false, true)
                if legSum > legacyPts then
                    legacyPts = legSum
                    source = string.format("C_Traits.LegacyTree(%d/cfg:%d)", treeID, cfgID)
                end
            end
        end
    end

    -- 3. C_Traits Generic configs (non-combat, non-profession) — treat Generic trait currencies as Legacy Tree points
    if type(C_Traits) == "table" and type(C_Traits.GetConfigsByType) == "function" then
        local genericType = (Enum and Enum.TraitConfigType and Enum.TraitConfigType.Generic) or 3
        local professionType = (Enum and Enum.TraitConfigType and Enum.TraitConfigType.Profession) or 2
        local combatType = (Enum and Enum.TraitConfigType and Enum.TraitConfigType.Combat) or 1
        local okList, cfgIDs = pcall(C_Traits.GetConfigsByType, genericType)
        if okList and type(cfgIDs) == "table" then
            for _, cfgID in ipairs(cfgIDs) do
                if type(cfgID) == "number" and cfgID > 0 and cfgID ~= classConfigID then
                    local _, legSum, cfgInfo = SumTraitConfigCurrencies(cfgID, false, true)
                    local cfgType = cfgInfo and cfgInfo.type
                    if cfgType ~= professionType and cfgType ~= combatType and legSum > legacyPts then
                        legacyPts = legSum
                        source = "C_Traits.Generic(" .. tostring(cfgID) .. ")"
                    end
                end
            end
        end
    end

    -- 4. C_CurrencyInfo list scan for any explicit "Legacy Point" currency
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyListSize and C_CurrencyInfo.GetCurrencyListInfo then
        local okSize, listSize = pcall(C_CurrencyInfo.GetCurrencyListSize)
        if okSize and type(listSize) == "number" and listSize > 0 then
            for i = 1, listSize do
                local okInfo, info = pcall(C_CurrencyInfo.GetCurrencyListInfo, i)
                if okInfo and type(info) == "table" and not info.isHeader then
                    local name = SafeNotSecretString(info.name)
                    if name then
                        local low = string.lower(name)
                        if string.find(low, "legacy", 1, true) and (string.find(low, "point", 1, true) or low == "legacy") then
                            local qty = tonumber(info.quantity) or 0
                            if qty > legacyPts then
                                legacyPts = qty
                                source = "C_CurrencyInfo(" .. name .. ")"
                            end
                        end
                    end
                end
            end
        end
    end

    -- 5. Safe direct read-only inspection of native Forever Legacy UI frames (never walks UIParent or mutates frames)
    local psf = rawget(_G, "PlayerSpellsFrame")
    local candidateFrames = {
        { name = "LegacyFrame", frame = rawget(_G, "LegacyFrame"), explicitLegacyOnly = false },
        { name = "LegacyTreeFrame", frame = rawget(_G, "LegacyTreeFrame"), explicitLegacyOnly = false },
        { name = "LegacyTalentFrame", frame = rawget(_G, "LegacyTalentFrame"), explicitLegacyOnly = false },
        { name = "LegacyProgressionFrame", frame = rawget(_G, "LegacyProgressionFrame"), explicitLegacyOnly = false },
        { name = "PlayerLegacyFrame", frame = rawget(_G, "PlayerLegacyFrame"), explicitLegacyOnly = false },
        { name = "PlayerSpellsFrame.LegacyFrame", frame = SafeIsUsableFrame(psf) and rawget(psf, "LegacyFrame") or nil, explicitLegacyOnly = false },
        { name = "PlayerSpellsFrame.LegacyTalentsFrame", frame = SafeIsUsableFrame(psf) and rawget(psf, "LegacyTalentsFrame") or nil, explicitLegacyOnly = false },
        { name = "GenericTraitFrame", frame = rawget(_G, "GenericTraitFrame"), explicitLegacyOnly = true },
    }
    local directCounterFields = {
        "unspentPoints", "PointsRemaining", "UnspentPoints", "UnspentPointsText",
        "LegacyPointsText", "CurrencyDisplay", "CurrencyFrame", "AvailablePoints",
    }
    for _, cf in ipairs(candidateFrames) do
        local fr = cf.frame
        if SafeIsUsableFrame(fr) then
            local fCfgID = nil
            if type(fr.GetConfigID) == "function" then
                local okC, cid = pcall(fr.GetConfigID, fr)
                if okC and type(cid) == "number" and cid > 0 then fCfgID = cid end
            elseif type(fr.configID) == "number" and fr.configID > 0 then
                fCfgID = fr.configID
            end
            if fCfgID and fCfgID ~= classConfigID then
                local regSum, legSum = SumTraitConfigCurrencies(fCfgID, false, not cf.explicitLegacyOnly)
                local candidate = cf.explicitLegacyOnly and legSum or ((legSum > 0) and legSum or regSum)
                if candidate > legacyPts then
                    legacyPts = candidate
                    source = cf.name .. ":Config(" .. tostring(fCfgID) .. ")"
                end
            end
            if not cf.explicitLegacyOnly then
                if type(fr.GetUnspentPoints) == "function" then
                    local okU, uPts = pcall(fr.GetUnspentPoints, fr)
                    if okU and type(uPts) == "number" and uPts > legacyPts then
                        legacyPts = uPts
                        source = cf.name .. ":GetUnspentPoints"
                    end
                end
                local cntVal, cntField = ReadDirectCounterField(fr, directCounterFields)
                if cntVal > legacyPts then
                    legacyPts = cntVal
                    source = cf.name .. "." .. tostring(cntField)
                end
            end
        end
    end

    -- Fallback only if explicitly passed from a non-51pt class-config currency
    if legacyPts == 0 and tonumber(alreadyFoundLegacy) and tonumber(alreadyFoundLegacy) > 0 and not (std51 and std51.isStandard51) then
        legacyPts = tonumber(alreadyFoundLegacy) or 0
        source = "C_Traits(ClassConfig)"
    end

    return legacyPts, source
end

-- Nil-safe detection of unspent Talent/Skill Points + WoW Forever Legacy Points
function PNB:GetUnspentPoints()
    local talentPts = 0
    local talentSource = "none"
    local legacyFromClassConfig = 0
    local classConfigID = nil

    -- 1. Classic / WoW Forever UnitCharacterPoints("player")
    if UnitCharacterPoints then
        local ok, pts = pcall(UnitCharacterPoints, "player")
        if ok and type(pts) == "number" and pts > talentPts then
            talentPts = pts
            talentSource = "UnitCharacterPoints"
        end
    end

    -- 2. GetUnspentTalentPoints fallback (supports both 2-arg and 0-arg client variants)
    if talentPts == 0 and type(GetUnspentTalentPoints) == "function" then
        local ok, pts = pcall(GetUnspentTalentPoints, false, false)
        if ok and type(pts) == "number" and pts > talentPts then
            talentPts = pts
            talentSource = "GetUnspentTalentPoints"
        else
            local ok0, pts0 = pcall(GetUnspentTalentPoints)
            if ok0 and type(pts0) == "number" and pts0 > talentPts then
                talentPts = pts0
                talentSource = "GetUnspentTalentPoints()"
            end
        end
    end

    -- 3. WoW Forever C_ClassTalents + C_Traits (classConfigID treated strictly as class talent pool)
    if type(C_ClassTalents) == "table" then
        if type(C_Traits) == "table" and type(C_ClassTalents.GetActiveConfigID) == "function" then
            local okCfg, configID = pcall(C_ClassTalents.GetActiveConfigID)
            if okCfg and configID then
                classConfigID = configID
                local regSum, legSum = SumTraitConfigCurrencies(configID, true)
                if regSum > talentPts then
                    talentPts = regSum
                    talentSource = "C_Traits.Class(" .. tostring(configID) .. ")"
                end
                if legSum > legacyFromClassConfig then
                    legacyFromClassConfig = legSum
                end
            end
        end
        if talentPts == 0 and type(C_ClassTalents.HasUnspentTalentPoints) == "function" then
            local okHas, hasPts = pcall(C_ClassTalents.HasUnspentTalentPoints)
            if okHas and hasPts then
                talentPts = 1
                talentSource = "HasUnspentTalentPoints"
            end
        end
        if talentPts == 0 and type(C_ClassTalents.HasUnspentHeroTalentPoints) == "function" then
            local okH, hasH = pcall(C_ClassTalents.HasUnspentHeroTalentPoints)
            if okH and hasH then
                talentPts = 1
                talentSource = "HasUnspentHeroTalentPoints"
            end
        end
    end

    -- 4. WoW Forever Legacy Points (independent multi-source probe with standard 51-pt Legacy Talented guard)
    local legacyPts, legacySource = PNB:GetUnspentLegacyPoints(classConfigID, legacyFromClassConfig)

    -- 5. Standard 51-point build cap guard: if 51/51 standard build is complete and remaining points are solely
    -- Legacy Talented 5/5 overflow points (<= legacyShift), do not nag about completed 51-point build overflow.
    local std51 = GetStandard51BuildGuard()
    if std51 and std51.isComplete51 and (std51.legacyShift or 0) > 0 and talentPts > 0 and talentPts <= std51.legacyShift then
        talentPts = 0
        talentSource = "suppressed(51/51_complete_LegacyBonus)"
    end

    PNB.lastDetectInfo = {
        talentPts = talentPts,
        talentSource = talentSource,
        legacyPts = legacyPts,
        legacySource = legacySource,
        std51Bracket = std51 and std51.bracketLabel or "Lv 10-60",
        std51Complete = std51 and std51.isComplete51 or false,
    }

    return talentPts, legacyPts
end

function PNB:FormatPointSummary(talentPts, legacyPts)
    local parts = {}
    if talentPts and talentPts > 0 then
        table.insert(parts, string.format("%d Talent %s", talentPts, (talentPts == 1) and "Point" or "Points"))
    end
    if legacyPts and legacyPts > 0 then
        table.insert(parts, string.format("%d Legacy %s", legacyPts, (legacyPts == 1) and "Point" or "Points"))
    end
    if #parts == 0 then
        return "Unspent Points"
    end
    return table.concat(parts, " | ")
end

local function PlayRaidAlertSound()
    if not PlaySound then return end
    local soundID = (SOUNDKIT and (SOUNDKIT.RAID_WARNING or SOUNDKIT.READY_CHECK or SOUNDKIT.TELL_MESSAGE)) or 8959
    pcall(PlaySound, soundID, "Master")
end

local function SetSolidColor(tex, r, g, b, a)
    if tex.SetColorTexture then
        tex:SetColorTexture(r, g, b, a)
    else
        tex:SetTexture("Interface\\Buttons\\WHITE8x8")
        tex:SetVertexColor(r, g, b, a)
    end
end

function PNB:SendChatFallbackReminder(summaryText, roastText)
    local db = GetNagDB()
    if db.chatMuted then return end
    local msg = string.format(
        "|cffff2020[WOWEngine]|r |cffffd100UNSPENT POINTS (%s):|r |cffffffff%s|r |cff00aeff(Type /he nag off to silence chat alerts too)|r",
        tostring(summaryText or "Unspent Points"),
        tostring(roastText or PickRandomRoast())
    )
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(msg)
    elseif NS and NS.Print then
        NS:Print(msg)
    end
end

function PNB:EnsureBanner()
    if PNB.frame then return PNB.frame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEnginePointNagBanner", UIParent, template)
    f:SetSize(540, 154)
    f:SetPoint("TOP", UIParent, "TOP", 0, -135)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, { kind = "hud" })
    elseif f.SetBackdrop then
        pcall(function()
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 16,
                insets = { left = 4, right = 4, top = 4, bottom = 4 },
            })
            f:SetBackdropColor(0.04, 0.09, 0.19, 0.97)
            f:SetBackdropBorderColor(1.0, 0.82, 0.12, 1.0)
        end)
    else
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(f)
        SetSolidColor(bg, 0.04, 0.09, 0.19, 0.97)
    end

    -- Glowing gold inner accent rails (top & bottom) for dramatic Raid-Warning feel
    local topGlow = f:CreateTexture(nil, "BORDER")
    SetSolidColor(topGlow, 1.0, 0.84, 0.10, 0.92)
    topGlow:SetPoint("TOPLEFT", 6, -5)
    topGlow:SetPoint("TOPRIGHT", -6, -5)
    topGlow:SetHeight(2)

    local botGlow = f:CreateTexture(nil, "BORDER")
    SetSolidColor(botGlow, 1.0, 0.84, 0.10, 0.70)
    botGlow:SetPoint("BOTTOMLEFT", 6, 44)
    botGlow:SetPoint("BOTTOMRIGHT", -6, 44)
    botGlow:SetHeight(1)

    local headerBg = f:CreateTexture(nil, "ARTWORK")
    SetSolidColor(headerBg, 0.08, 0.19, 0.40, 0.92)
    headerBg:SetPoint("TOPLEFT", 6, -7)
    headerBg:SetPoint("TOPRIGHT", -6, -7)
    headerBg:SetHeight(42)

    if UISpecialFrames then
        table.insert(UISpecialFrames, "WOWEnginePointNagBanner")
    end

    -- Alert Icon
    local alertIcon = f:CreateTexture(nil, "OVERLAY")
    alertIcon:SetSize(32, 32)
    alertIcon:SetPoint("TOPLEFT", 16, -12)
    alertIcon:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
    f.alertIcon = alertIcon

    -- Bold THICKOUTLINE Raid Header
    local headerTxt = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    local fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    pcall(headerTxt.SetFont, headerTxt, fontPath, 17, "THICKOUTLINE")
    headerTxt:SetTextColor(1.0, 0.85, 0.10, 1.0)
    headerTxt:SetPoint("TOP", f, "TOP", 6, -11)
    headerTxt:SetText("UNSPENT POINTS DETECTED!")
    f.headerTxt = headerTxt

    -- Unspent Point Type Summary
    local pointsTxt = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pointsTxt:SetPoint("TOP", headerTxt, "BOTTOM", 0, -2)
    pointsTxt:SetTextColor(0.20, 1.0, 0.45, 1.0)
    f.pointsTxt = pointsTxt

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- Sarcastic Guildie Roast Body
    local roastTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    roastTxt:SetPoint("TOPLEFT", 18, -56)
    roastTxt:SetPoint("TOPRIGHT", -18, -56)
    roastTxt:SetJustifyH("CENTER")
    roastTxt:SetJustifyV("MIDDLE")
    roastTxt:SetHeight(48)
    f.roastTxt = roastTxt

    -- Button 1: Snooze (15m)
    local snoozeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    snoozeBtn:SetSize(148, 26)
    snoozeBtn:SetPoint("BOTTOMLEFT", 18, 12)
    snoozeBtn:SetText("Snooze (15m)")
    snoozeBtn:SetScript("OnClick", function()
        local charState = GetCharNagState()
        charState.snoozeUntil = SafeGetWallTime() + PNB.SNOOZE_SECONDS
        if type(PNB.session) == "table" then
            PNB.session.talentReminded = false
            PNB.session.legacyReminded = false
        end
        f:Hide()
        NS:Print("|cffffd100Point Nag Banner snoozed for 15 minutes.|r Good luck in there—try not to stand in fire!")
    end)

    -- Button 2: Off for 24h
    local mute24Btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    mute24Btn:SetSize(148, 26)
    mute24Btn:SetPoint("BOTTOM", f, "BOTTOM", 0, 12)
    mute24Btn:SetText("Off for 24h")
    mute24Btn:SetScript("OnClick", function()
        local db = GetNagDB()
        db.bannerMutedUntil = SafeGetWallTime() + PNB.MUTE_24H_SECONDS
        f:Hide()
        local reply = PickDismissReply()
        if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff2020[WOWEngine]|r |cffffd100" .. reply .. "|r |cff00aeff(Banner muted 24h — 60s chat reminders remain active; type /he nag off to silence chat too)|r")
        else
            NS:Print(reply)
        end
    end)

    -- Button 3: Turn Off (Permanent)
    local permOffBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    permOffBtn:SetSize(148, 26)
    permOffBtn:SetPoint("BOTTOMRIGHT", -18, 12)
    permOffBtn:SetText("Turn Off")
    permOffBtn:SetScript("OnClick", function()
        local db = GetNagDB()
        db.bannerPermOff = true
        f:Hide()
        local reply = PickDismissReply()
        if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff2020[WOWEngine]|r |cffffd100" .. reply .. "|r |cff00aeff(Banner permanently disabled — 60s chat reminders remain active; type /he nag off to silence chat too)|r")
        else
            NS:Print(reply)
        end
    end)

    f:Hide()
    PNB.frame = f
    return f
end

function PNB:ShowBanner(summaryText, roastText, isPreview)
    if (not isPreview) and NS and type(NS.ShouldYieldToDeathOrResPopup) == "function" and NS:ShouldYieldToDeathOrResPopup() then
        return
    end
    local f = PNB:EnsureBanner()
    f.isPreview = isPreview and true or false
    f.pointsTxt:SetText(tostring(summaryText or "Unspent Points"))
    f.roastTxt:SetText('"' .. tostring(roastText or PickRandomRoast()) .. '"')
    PlayRaidAlertSound()
    f:Show()
    f:Raise()
end

function PNB:TestBanner()
    local talentPts, legacyPts = PNB:GetUnspentPoints()
    local summary = nil
    if (talentPts + legacyPts) > 0 then
        summary = PNB:FormatPointSummary(talentPts, legacyPts) .. "  |cffaaaaaa(Preview)|r"
    else
        summary = "2 Talent Points | 1 Legacy Point  |cffaaaaaa(Preview)|r"
    end
    PNB:ShowBanner(summary, PickRandomRoast(), true)
end

-- ============================================================
-- DEDICATED UNSPENT LEGACY POINTS 1-MINUTE TOAST & STATE MACHINE
-- WoW: Forever (1.60.1 / Interface 16001) — Dual-Theme Parity
-- ============================================================

local function CancelLegacyTimer()
    local st = PNB.legacyToastState
    if type(st) ~= "table" then return end
    if st.timerHandle and type(st.timerHandle.Cancel) == "function" then
        pcall(st.timerHandle.Cancel, st.timerHandle)
    end
    st.timerHandle = nil
    st.timerStartedAt = nil
    st.timerTargetAt = nil
end

local function ApplyLegacyToastTheme(f, spec)
    if not SafeIsUsableFrame(f) then return end
    local isWoW = (NS and NS.Theme and type(NS.Theme.GetMode) == "function" and NS.Theme:GetMode() == "wow")
    if f.SetBackdrop then
        pcall(function()
            if isWoW then
                f:SetBackdrop({
                    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
                    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                    tile = true, tileSize = 32, edgeSize = 24,
                    insets = { left = 6, right = 6, top = 6, bottom = 6 },
                })
                f:SetBackdropColor(0.08, 0.06, 0.04, 0.96)
                f:SetBackdropBorderColor(0.95, 0.80, 0.25, 1.0)
            else
                f:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 14,
                    insets = { left = 4, right = 4, top = 4, bottom = 4 },
                })
                -- IllusoryBias Navy & Gold (#0A192F / #F5A623)
                f:SetBackdropColor(0.039, 0.098, 0.184, 0.97)
                f:SetBackdropBorderColor(0.961, 0.651, 0.137, 1.0)
            end
        end)
    end
    if f.headerBg then
        if isWoW then
            SetSolidColor(f.headerBg, 0.18, 0.13, 0.06, 0.94)
        else
            SetSolidColor(f.headerBg, 0.06, 0.16, 0.32, 0.95)
        end
    end
    if f.accentRail then
        if isWoW then
            SetSolidColor(f.accentRail, 0.95, 0.80, 0.25, 0.90)
        else
            SetSolidColor(f.accentRail, 0.961, 0.651, 0.137, 0.96) -- #F5A623
        end
    end
    if f.titleTxt then
        local fPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        if isWoW then
            pcall(f.titleTxt.SetFont, f.titleTxt, fPath, 14, "OUTLINE")
            f.titleTxt:SetTextColor(1.0, 0.82, 0.0, 1.0)
        else
            pcall(f.titleTxt.SetFont, f.titleTxt, fPath, 14, "THICKOUTLINE")
            f.titleTxt:SetTextColor(0.961, 0.651, 0.137, 1.0) -- #F5A623
        end
    end
    if f.bodyTxt then
        f.bodyTxt:SetTextColor(0.96, 0.97, 1.0, 1.0)
    end
end

function PNB:EnsureLegacyToastFrame()
    if SafeIsUsableFrame(PNB.legacyToastFrame) then
        return PNB.legacyToastFrame
    end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineLegacyPointToast", UIParent, template)
    f:SetSize(468, 128)
    f:ClearAllPoints()
    f:SetPoint("TOP", UIParent, "TOP", 0, -108)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetAlpha(1)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", 5, -5)
    headerBg:SetPoint("TOPRIGHT", -5, -5)
    headerBg:SetHeight(32)
    f.headerBg = headerBg

    local accentRail = f:CreateTexture(nil, "OVERLAY")
    accentRail:SetPoint("TOPLEFT", headerBg, "BOTTOMLEFT", 0, 0)
    accentRail:SetPoint("TOPRIGHT", headerBg, "BOTTOMRIGHT", 0, 0)
    accentRail:SetHeight(2)
    f.accentRail = accentRail

    local icon = f:CreateTexture(nil, "OVERLAY")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", headerBg, "LEFT", 10, 0)
    icon:SetTexture("Interface\\Icons\\Achievement_General_StayClassy")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.icon = icon

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -3, -3)
    closeBtn:SetScript("OnClick", function()
        PNB:DismissLegacyToast(f.isPreview)
    end)
    f.closeBtn = closeBtn

    local titleTxt = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    titleTxt:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    titleTxt:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    titleTxt:SetJustifyH("LEFT")
    if titleTxt.SetWordWrap then titleTxt:SetWordWrap(false) end
    titleTxt:SetText("Legacy Point Available")
    f.titleTxt = titleTxt

    local bodyTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bodyTxt:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -46)
    bodyTxt:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -46)
    bodyTxt:SetHeight(34)
    bodyTxt:SetJustifyH("CENTER")
    bodyTxt:SetJustifyV("MIDDLE")
    if bodyTxt.SetWordWrap then bodyTxt:SetWordWrap(true) end
    f.bodyTxt = bodyTxt

    -- Bottom Action Bar: Dismiss | Snooze (30m) | Mute Session | Mute Forever
    local dismissBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    dismissBtn:SetSize(96, 24)
    dismissBtn:SetPoint("BOTTOMLEFT", 14, 12)
    dismissBtn:SetText("Dismiss")
    dismissBtn:SetScript("OnClick", function()
        PNB:DismissLegacyToast(f.isPreview)
    end)
    f.dismissBtn = dismissBtn

    local snoozeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    snoozeBtn:SetSize(108, 24)
    snoozeBtn:SetPoint("LEFT", dismissBtn, "RIGHT", 6, 0)
    snoozeBtn:SetText("Snooze (30m)")
    snoozeBtn:SetScript("OnClick", function()
        local st = PNB.legacyToastState
        if not f.isPreview then
            st.snoozeUntil = SafeGetWallTime() + (PNB.LEGACY_SNOOZE_SECONDS or 1800)
            CancelLegacyTimer()
            NS:Print("|cffffd100Legacy Point toast snoozed for 30 minutes.|r")
        end
        f:Hide()
    end)
    f.snoozeBtn = snoozeBtn

    local muteSessBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    muteSessBtn:SetSize(112, 24)
    muteSessBtn:SetPoint("LEFT", snoozeBtn, "RIGHT", 6, 0)
    muteSessBtn:SetText("This Session")
    muteSessBtn:SetScript("OnClick", function()
        if not f.isPreview then
            PNB.legacyToastState.sessionMuted = true
            CancelLegacyTimer()
            NS:Print("|cffffd100Legacy Point toast muted for this session.|r Type |cff00ff00/we nag on|r to re-enable.")
        end
        f:Hide()
    end)
    f.muteSessBtn = muteSessBtn

    local mutePermBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    mutePermBtn:SetSize(112, 24)
    mutePermBtn:SetPoint("BOTTOMRIGHT", -14, 12)
    mutePermBtn:SetText("Mute Forever")
    mutePermBtn:SetScript("OnClick", function()
        if not f.isPreview then
            local db = GetNagDB()
            db.legacyPermOff = true
            CancelLegacyTimer()
            NS:Print("|cffffd100Legacy Point toast muted permanently.|r Type |cff00ff00/we nag on|r anytime to re-enable.")
        end
        f:Hide()
    end)
    f.mutePermBtn = mutePermBtn

    f:SetScript("OnShow", function(self)
        self:SetAlpha(1)
        self:SetFrameStrata("HIGH")
        self:SetToplevel(true)
        local curSpec = (NS and NS.Theme and type(NS.Theme.GetCurrent) == "function") and NS.Theme:GetCurrent() or nil
        ApplyLegacyToastTheme(self, curSpec)
    end)

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "window",
            headerBg = headerBg,
            headerHeight = 32,
            closeBtn = closeBtn,
            titleFS = titleTxt,
            bodyFS = bodyTxt,
            onThemeChanged = function(frame, _, spec)
                ApplyLegacyToastTheme(frame, spec)
            end,
        })
    else
        ApplyLegacyToastTheme(f, nil)
    end

    if UISpecialFrames then
        table.insert(UISpecialFrames, "WOWEngineLegacyPointToast")
    end

    f:Hide()
    PNB.legacyToastFrame = f
    return f
end

function PNB:DismissLegacyToast(isPreview)
    local st = PNB.legacyToastState
    local f = PNB.legacyToastFrame
    if not isPreview and type(st) == "table" then
        local shownCount = (SafeIsUsableFrame(f) and tonumber(f.displayedCount)) or tonumber(st.lastUnspentCount) or 0
        if shownCount > (tonumber(st.dismissedForCount) or 0) then
            st.dismissedForCount = shownCount
        end
        CancelLegacyTimer()
    end
    if SafeIsUsableFrame(f) then
        f:Hide()
    end
end

function PNB:ShowLegacyToast(unspentCount, sourceLabel, isPreview)
    if (not isPreview) and NS and type(NS.ShouldYieldToDeathOrResPopup) == "function" and NS:ShouldYieldToDeathOrResPopup() then
        return false
    end
    local count = tonumber(unspentCount) or 0
    if count <= 0 and isPreview then
        count = 1
    end
    if count <= 0 then return false end

    local f = PNB:EnsureLegacyToastFrame()
    f.isPreview = isPreview and true or false
    f.displayedCount = count

    local plural = (count == 1) and "Point" or "Points"
    local previewTag = f.isPreview and "  |cff88ccff(Test Preview)|r" or ""
    if f.titleTxt then
        f.titleTxt:SetText("Legacy Point Available" .. previewTag)
    end
    if f.bodyTxt then
        f.bodyTxt:SetText(string.format(
            "You have |cffffd100%d|r unspent Legacy %s ready to apply.",
            count, plural
        ))
    end

    f:SetAlpha(1)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    local curSpec = (NS and NS.Theme and type(NS.Theme.GetCurrent) == "function") and NS.Theme:GetCurrent() or nil
    ApplyLegacyToastTheme(f, curSpec)
    PlayRaidAlertSound()
    f:Show()
    f:Raise()
    return true
end

function PNB:GetLegacyTimerStatus()
    local st = PNB.legacyToastState or {}
    local now = SafeGetTime()
    if st.timerHandle and type(st.timerTargetAt) == "number" then
        local rem = math.max(0, math.ceil(st.timerTargetAt - now))
        return "active", rem
    end
    if (tonumber(st.lastUnspentCount) or 0) > 0 and (tonumber(st.dismissedForCount) or 0) >= (tonumber(st.lastUnspentCount) or 0) then
        return "dismissed", 0
    end
    return "idle", 0
end

-- Exact 60-second C_Timer.NewTimer state machine for unspent Legacy Points:
--   - Starts a single 60s timer on 0 -> >0, count increase, or login/reload with undismissed unspent points.
--   - NEVER overwrites/resets an already-running 60s timer on unrelated events.
--   - Cancels immediately if unspent count drops to 0 or user dismisses.
--   - Re-arms automatically if currentCount > dismissedForCount.
function PNB:UpdateLegacyPointTimer(reason)
    local db = GetNagDB()
    local st = PNB.legacyToastState
    if type(st) ~= "table" then
        PNB.legacyToastState = { lastUnspentCount = 0, dismissedForCount = 0, snoozeUntil = 0, lastSource = "none" }
        st = PNB.legacyToastState
    end

    local currentCount, source = PNB:GetUnspentLegacyPoints(nil, 0)
    currentCount = tonumber(currentCount) or 0
    st.lastSource = tostring(source or "none")
    if type(PNB.lastDetectInfo) == "table" then
        PNB.lastDetectInfo.legacyPts = currentCount
        PNB.lastDetectInfo.legacySource = st.lastSource
    end

    -- Case 1: Points dropped to 0 -> cancel timer, reset dismissal state, hide live toast immediately
    if currentCount <= 0 then
        CancelLegacyTimer()
        st.lastUnspentCount = 0
        st.dismissedForCount = 0
        local f = PNB.legacyToastFrame
        if SafeIsUsableFrame(f) and f.IsShown and f:IsShown() and not f.isPreview then
            f:Hide()
        end
        return currentCount, st.lastSource
    end

    -- Case 2: Points > 0 -> check mute/snooze state
    local wallNow = SafeGetWallTime()
    local isMuted = (db.legacyPermOff == true)
        or (st.sessionMuted == true)
        or (wallNow < (tonumber(db.legacyMutedUntil) or 0))
        or (wallNow < (tonumber(st.snoozeUntil) or 0))

    local prevCount = tonumber(st.lastUnspentCount) or 0
    st.lastUnspentCount = currentCount

    if isMuted then
        return currentCount, st.lastSource
    end

    -- If live toast is already visible for an older lower count, refresh its count cleanly
    local f = PNB.legacyToastFrame
    local liveToastVisible = SafeIsUsableFrame(f) and f.IsShown and f:IsShown() and not f.isPreview
    if liveToastVisible then
        if currentCount ~= (tonumber(f.displayedCount) or 0) then
            PNB:ShowLegacyToast(currentCount, st.lastSource, false)
        end
        return currentCount, st.lastSource
    end

    -- Only arm if unspent count exceeds any previously dismissed count for this session
    if currentCount > (tonumber(st.dismissedForCount) or 0) then
        -- Never overwrite/reset an already-running 60-second timer!
        if st.timerHandle == nil then
            local delaySec = tonumber(PNB.NAG_INTERVAL) or 60
            local now = SafeGetTime()
            st.timerStartedAt = now
            st.timerTargetAt = now + delaySec

            local function onTimerFired()
                st.timerHandle = nil
                st.timerStartedAt = nil
                st.timerTargetAt = nil

                -- Re-query live unspent Legacy Points before showing toast
                local liveCount, liveSource = PNB:GetUnspentLegacyPoints(nil, 0)
                liveCount = tonumber(liveCount) or 0
                st.lastUnspentCount = liveCount
                st.lastSource = tostring(liveSource or "none")

                local curDB = GetNagDB()
                local curWall = SafeGetWallTime()
                local mutedNow = (curDB.legacyPermOff == true)
                    or (st.sessionMuted == true)
                    or (curWall < (tonumber(curDB.legacyMutedUntil) or 0))
                    or (curWall < (tonumber(st.snoozeUntil) or 0))

                if liveCount > 0 and liveCount > (tonumber(st.dismissedForCount) or 0) and not mutedNow then
                    PNB:ShowLegacyToast(liveCount, st.lastSource, false)
                end
            end

            if C_Timer and type(C_Timer.NewTimer) == "function" then
                st.timerHandle = C_Timer.NewTimer(delaySec, onTimerFired)
            elseif C_Timer and type(C_Timer.After) == "function" then
                local cancelled = false
                st.timerHandle = { Cancel = function() cancelled = true end }
                C_Timer.After(delaySec, function()
                    if not cancelled then onTimerFired() end
                end)
            end
        end
    end

    return currentCount, st.lastSource
end

function PNB:RunLegacyTestCommand()
    DiscoverLegacyGlobals(true)
    local count, source = PNB:UpdateLegacyPointTimer("legacytest")
    local stateStr, remSec = PNB:GetLegacyTimerStatus()
    local timerDesc = (stateStr == "active")
        and string.format("|cff00ff88active|r (%ds remaining)", remSec)
        or ((stateStr == "dismissed") and string.format("|cffffd100dismissed|r (for count %d)", tonumber(PNB.legacyToastState.dismissedForCount) or 0) or "|cffaaaaaaidle|r")

    NS:Print("=== WOWEngine Legacy Points 1-Minute Toast Test ===")
    NS:Print(string.format("  Detected Unspent Legacy Points: |cffffd100%d|r  (API/Source: |cff00aeff%s|r)", tonumber(count) or 0, tostring(source or "none")))
    NS:Print(string.format("  60-Second Timer Status: %s", timerDesc))
    local previewCount = (tonumber(count) or 0) > 0 and tonumber(count) or 1
    PNB:ShowLegacyToast(previewCount, source, true)
    NS:Print(string.format("  |cff00ff00Sample Legacy Toast displayed|r (%d point%s — test preview does not alter live dismissal state).", previewCount, previewCount == 1 and "" or "s"))
end

function PNB:ResetSessionTimers(clearTalent, clearLegacy)
    if type(PNB.session) ~= "table" then
        PNB.session = {}
    end
    local sess = PNB.session
    local charState = GetCharNagState()

    if clearTalent ~= false then
        sess.talentUnspentSince = nil
        sess.talentReminded = false
        sess.talentLastPts = 0
        sess.talentLastSpent = GetLiveSpentClassPointsSafe()
        if type(charState) == "table" then
            charState.talentFirstUnspentAt = nil
            charState.talentLastWarnAt = 0
        end
    end

    if clearLegacy ~= false then
        CancelLegacyTimer()
        if type(PNB.legacyToastState) == "table" then
            PNB.legacyToastState.lastUnspentCount = 0
            PNB.legacyToastState.dismissedForCount = 0
            PNB.legacyToastState.sessionMuted = false
            PNB.legacyToastState.snoozeUntil = 0
        end
        sess.legacyUnspentSince = nil
        sess.legacyReminded = false
        sess.legacyLastPts = 0
        if type(charState) == "table" then
            charState.legacyFirstUnspentAt = nil
            charState.legacyLastWarnAt = 0
        end
        if SafeIsUsableFrame(PNB.legacyToastFrame) and PNB.legacyToastFrame.IsShown and PNB.legacyToastFrame:IsShown() and not PNB.legacyToastFrame.isPreview then
            pcall(PNB.legacyToastFrame.Hide, PNB.legacyToastFrame)
        end
    end

    if clearTalent ~= false and clearLegacy ~= false then
        if PNB.frame and PNB.frame.IsShown and PNB.frame:IsShown() and not PNB.frame.isPreview then
            pcall(PNB.frame.Hide, PNB.frame)
        end
    end
end

function PNB:CheckUnspentPoints()
    local charState, db = GetCharNagState()
    if type(PNB.session) ~= "table" then PNB:ResetSessionTimers(true, true) end
    local sess = PNB.session

    local talentPts, legacyPts = PNB:GetUnspentPoints()
    talentPts = tonumber(talentPts) or 0
    legacyPts = tonumber(legacyPts) or 0

    local now = SafeGetTime()
    local wallNow = SafeGetWallTime()
    local liveSpent = GetLiveSpentClassPointsSafe()
    local interval = tonumber(PNB.NAG_INTERVAL) or 60

    -- 1. Track Class Talent / Legacy Talented Points using monotonic GetTime()
    local talentPointSpent = (sess.talentLastSpent ~= nil and liveSpent ~= nil and liveSpent > sess.talentLastSpent)
        or ((tonumber(sess.talentLastPts) or 0) > 0 and talentPts < (tonumber(sess.talentLastPts) or 0))

    if talentPts <= 0 then
        -- Unspent points dropped to 0: clear timer and reminded state cleanly
        sess.talentUnspentSince = nil
        sess.talentReminded = false
    elseif talentPointSpent then
        -- A talent point was just spent: clear prior timer & reminded state, then begin a fresh 60s window for any remaining points
        sess.talentUnspentSince = nil
        sess.talentReminded = false
        if PNB.frame and PNB.frame.IsShown and PNB.frame:IsShown() and not PNB.frame.isPreview then
            pcall(PNB.frame.Hide, PNB.frame)
        end
        sess.talentUnspentSince = now
    else
        -- Points available and not yet spent: record first-seen timestamp once
        sess.talentUnspentSince = sess.talentUnspentSince or now
    end
    sess.talentLastPts = talentPts
    if liveSpent ~= nil then sess.talentLastSpent = liveSpent end

    -- 2. Drive the dedicated 60-second Legacy Point Toast state machine cleanly
    pcall(PNB.UpdateLegacyPointTimer, PNB, "check")

    -- Hide active non-preview talent roast banner immediately once talent pool reaches 0
    if talentPts <= 0 then
        if PNB.frame and PNB.frame.IsShown and PNB.frame:IsShown() and not PNB.frame.isPreview then
            pcall(PNB.frame.Hide, PNB.frame)
        end
        return
    end

    if wallNow < (tonumber(charState.snoozeUntil) or 0) then
        return
    end

    -- Trigger cleanly once GetTime() - unspentSince >= 60 for Class Talent Points
    local talentDue = (talentPts > 0)
        and (type(sess.talentUnspentSince) == "number")
        and (not sess.talentReminded)
        and ((now - sess.talentUnspentSince) >= interval)

    if talentDue then
        sess.talentReminded = true
        local summary = PNB:FormatPointSummary(talentPts, 0)
        local roast = PickRandomRoast()
        local bannerDisabled = (db.bannerPermOff == true) or (wallNow < (tonumber(db.bannerMutedUntil) or 0))
        if not bannerDisabled then
            PNB:ShowBanner(summary, roast, false)
        elseif not db.chatMuted then
            PNB:SendChatFallbackReminder(summary, roast)
        end
    end
end

function PNB:PrintDebugDiagnostics()
    DiscoverLegacyGlobals(true)
    local tPts, lPts = PNB:GetUnspentPoints()
    local info = PNB.lastDetectInfo or {}
    NS:Print("=== WOWEngine Point Nag Debug Diagnostics ===")
    NS:Print(string.format("  Talent/Skill: |cffffd100%d|r (source: %s)", tPts, tostring(info.talentSource or "none")))
    NS:Print(string.format("  Legacy Points: |cffffd100%d|r (source: %s)", lPts, tostring(info.legacySource or "none")))

    local apiNames = {}
    for _, e in ipairs(PNB.discoveredLegacyAPIs or {}) do
        local ok, v = pcall(e.fn)
        table.insert(apiNames, e.label .. "=" .. (ok and tostring(v) or "err"))
    end
    NS:Print("  Legacy Globals: " .. (#apiNames > 0 and table.concat(apiNames, ", ") or "(none found)"))

    if C_Traits and C_Traits.GetConfigsByType then
        local genericType = (Enum and Enum.TraitConfigType and Enum.TraitConfigType.Generic) or 3
        local okL, cfgs = pcall(C_Traits.GetConfigsByType, genericType)
        local parts = {}
        if okL and type(cfgs) == "table" then
            for _, cid in ipairs(cfgs) do
                local regS, legS, ci = SumTraitConfigCurrencies(cid)
                table.insert(parts, string.format("id=%s(%s, reg=%d, leg=%d)", tostring(cid), tostring(ci and ci.name or "?"), regS, legS))
            end
        end
        NS:Print("  C_Traits Generic Configs: " .. (#parts > 0 and table.concat(parts, "; ") or "(none)"))
    end

    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyListSize and C_CurrencyInfo.GetCurrencyListInfo then
        local okS, sz = pcall(C_CurrencyInfo.GetCurrencyListSize)
        local matched = {}
        if okS and type(sz) == "number" then
            for i = 1, sz do
                local okI, ci = pcall(C_CurrencyInfo.GetCurrencyListInfo, i)
                if okI and type(ci) == "table" and not ci.isHeader then
                    local nm = SafeNotSecretString(ci.name)
                    if nm and string.find(string.lower(nm), "legacy", 1, true) then
                        table.insert(matched, nm .. "=" .. tostring(ci.quantity or 0))
                    end
                end
            end
        end
        NS:Print("  C_CurrencyInfo Legacy Matches: " .. (#matched > 0 and table.concat(matched, ", ") or "(none)"))
    end
end

local function FormatPoolTimer(pts, unspentSince, reminded, now, interval)
    if (tonumber(pts) or 0) <= 0 or type(unspentSince) ~= "number" then
        return "idle (0 unspent)"
    end
    local elapsed = math.max(0, math.floor(now - unspentSince))
    local rem = math.max(0, (tonumber(interval) or 60) - elapsed)
    if reminded then
        return string.format("reminded after %ds (resets when point spent)", elapsed)
    end
    return string.format("elapsed %ds / %ds (triggers in %ds)", elapsed, tonumber(interval) or 60, rem)
end

function PNB:HandleSlashCommand(arg)
    local sub = string.lower(C.Trim(arg or ""))
    local charState, db = GetCharNagState()
    if type(PNB.session) ~= "table" then PNB:ResetSessionTimers(true, true) end
    local sess = PNB.session

    if sub == "test" or sub == "preview" then
        PNB:TestBanner()
    elseif sub == "legacytest" or sub == "legacy" then
        PNB:RunLegacyTestCommand()
    elseif sub == "debug" or sub == "diag" or sub == "probe" then
        PNB:PrintDebugDiagnostics()
    elseif sub == "off" or sub == "mute" or sub == "disable" then
        db.bannerPermOff = true
        db.chatMuted = true
        db.legacyPermOff = true
        CancelLegacyTimer()
        if PNB.frame then PNB.frame:Hide() end
        if SafeIsUsableFrame(PNB.legacyToastFrame) then PNB.legacyToastFrame:Hide() end
        NS:Print("|cffffd100Point Nag Banner, Legacy Toast & chat reminders are now completely silenced.|r Type |cff00ff00/we nag on|r anytime to re-enable.")
    elseif sub == "on" or sub == "enable" or sub == "reset" then
        db.bannerPermOff = false
        db.bannerMutedUntil = 0
        db.chatMuted = false
        db.legacyPermOff = false
        db.legacyMutedUntil = 0
        charState.snoozeUntil = 0
        PNB:ResetSessionTimers(true, true)
        NS:Print("|cff00ff00Point Nag Banner, Legacy Point Toast & chat reminders re-enabled!|r (60-second unspent point watchdog active)")
        pcall(function() PNB:CheckUnspentPoints() end)
    else
        pcall(function() PNB:CheckUnspentPoints() end)
        local now = SafeGetTime()
        local wallNow = SafeGetWallTime()
        local bannerState = db.bannerPermOff and "|cffff5555OFF (Permanent)|r"
            or (wallNow < (tonumber(db.bannerMutedUntil) or 0) and "|cffff9900Muted (24h)|r" or "|cff00ff00ON|r")
        local chatState = db.chatMuted and "|cffff5555OFF|r" or "|cff00ff00ON|r"
        local snoozeNote = (wallNow < (tonumber(charState.snoozeUntil) or 0))
            and (" | Snoozed: |cffffd100" .. tostring(math.max(0, (tonumber(charState.snoozeUntil) or 0) - wallNow)) .. "s|r") or ""
        local tPts, lPts = PNB:GetUnspentPoints()
        local dInfo = PNB.lastDetectInfo or {}
        local legStateStr, legRem = PNB:GetLegacyTimerStatus()
        local legTimerDesc = (legStateStr == "active")
            and string.format("active (%ds remaining)", legRem)
            or ((legStateStr == "dismissed") and ("dismissed (count " .. tostring(PNB.legacyToastState.dismissedForCount or 0) .. ")") or "idle")
        NS:Print(string.format("Point Nag Watchdog (%ds) — Banner: %s | Chat Fallback: %s%s",
            PNB.NAG_INTERVAL, bannerState, chatState, snoozeNote))
        NS:Print(string.format("  Talent/Skill Points: |cffffd100%d|r (%s) — %s",
            tPts, tostring(dInfo.talentSource or "none"),
            FormatPoolTimer(tPts, sess.talentUnspentSince, sess.talentReminded, now, PNB.NAG_INTERVAL)))
        NS:Print(string.format("  Legacy Points: |cffffd100%d|r (%s) — %s",
            lPts, tostring(dInfo.legacySource or "none"), legTimerDesc))
        NS:Print(string.format("  Active Build Bracket: |cff88ccff%s|r | 51/51 Guard: %s",
            tostring(dInfo.std51Bracket or "Lv 10-60"),
            dInfo.std51Complete and "|cff00ff00Active (51/51 Complete)|r" or "|cffaaaaaaLeveling|r"))
        NS:Print("Usage: |cffffd100/we legacytest|r | |cffffd100/we nag test|r | |cffffd100/we nag debug|r | |cffffd100/we nag off|r | |cffffd100/we nag on|r")
    end
end

local nagFrame = CreateFrame("Frame")
pcall(nagFrame.RegisterEvent, nagFrame, "PLAYER_LOGIN")
pcall(nagFrame.RegisterEvent, nagFrame, "PLAYER_LOGOUT")
pcall(nagFrame.RegisterEvent, nagFrame, "PLAYER_ENTERING_WORLD")
pcall(nagFrame.RegisterEvent, nagFrame, "PLAYER_LEVEL_UP")
pcall(nagFrame.RegisterEvent, nagFrame, "ADDON_LOADED")
pcall(nagFrame.RegisterEvent, nagFrame, "CHARACTER_POINTS_CHANGED")
pcall(nagFrame.RegisterEvent, nagFrame, "PLAYER_TALENT_UPDATE")
pcall(nagFrame.RegisterEvent, nagFrame, "ACTIVE_TALENT_GROUP_CHANGED")
pcall(nagFrame.RegisterEvent, nagFrame, "TRAIT_CONFIG_UPDATED")
pcall(nagFrame.RegisterEvent, nagFrame, "TRAIT_TREE_CURRENCY_INFO_UPDATED")
pcall(nagFrame.RegisterEvent, nagFrame, "TRAIT_CONFIG_CREATED")
pcall(nagFrame.RegisterEvent, nagFrame, "TRAIT_CONFIG_LIST_UPDATED")
pcall(nagFrame.RegisterEvent, nagFrame, "TRAIT_NODE_CHANGED")
pcall(nagFrame.RegisterEvent, nagFrame, "TRAIT_SYSTEM_INTERACTION_STARTED")
pcall(nagFrame.RegisterEvent, nagFrame, "CURRENCY_DISPLAY_UPDATE")
pcall(nagFrame.RegisterEvent, nagFrame, "QUEST_TURNED_IN")
pcall(nagFrame.RegisterEvent, nagFrame, "ACHIEVEMENT_EARNED")
pcall(nagFrame.RegisterEvent, nagFrame, "PLAYER_XP_UPDATE")
-- WoW: Forever Legacy-specific event candidates (nil/pcall-safe so unknown event names never throw)
pcall(nagFrame.RegisterEvent, nagFrame, "LEGACY_POINTS_CHANGED")
pcall(nagFrame.RegisterEvent, nagFrame, "LEGACY_POINT_GAINED")
pcall(nagFrame.RegisterEvent, nagFrame, "LEGACY_TALENT_UPDATE")
pcall(nagFrame.RegisterEvent, nagFrame, "LEGACY_TREE_UPDATED")
pcall(nagFrame.RegisterEvent, nagFrame, "LEGACY_PROGRESSION_UPDATED")
pcall(nagFrame.RegisterEvent, nagFrame, "ACCOUNT_LEGACY_UPDATED")

local fallbackElapsed = 0
local function StopNagTicker()
    if PNB.ticker and type(PNB.ticker.Cancel) == "function" then
        pcall(PNB.ticker.Cancel, PNB.ticker)
    end
    PNB.ticker = nil
    if PNB.legacyFallbackTicker and type(PNB.legacyFallbackTicker.Cancel) == "function" then
        pcall(PNB.legacyFallbackTicker.Cancel, PNB.legacyFallbackTicker)
    end
    PNB.legacyFallbackTicker = nil
    CancelLegacyTimer()
    fallbackElapsed = 0
    if nagFrame and nagFrame.SetScript then
        nagFrame:SetScript("OnUpdate", nil)
    end
end

local function StartNagTicker()
    local tickSec = tonumber(PNB.TICK_SECONDS) or 5
    if not PNB.ticker then
        if C_Timer and type(C_Timer.NewTicker) == "function" then
            PNB.ticker = C_Timer.NewTicker(tickSec, function()
                if InCombatLockdown and InCombatLockdown() then return end
                pcall(PNB.CheckUnspentPoints, PNB)
            end)
        else
            fallbackElapsed = 0
            nagFrame:SetScript("OnUpdate", function(_, elapsed)
                fallbackElapsed = fallbackElapsed + (tonumber(elapsed) or 0)
                if fallbackElapsed >= tickSec then
                    fallbackElapsed = 0
                    if not (InCombatLockdown and InCombatLockdown()) then
                        pcall(PNB.CheckUnspentPoints, PNB)
                    end
                end
            end)
        end
    end
    -- Dedicated lightweight 12-second non-combat fallback poll for Legacy Points in case Forever updates silently
    if not PNB.legacyFallbackTicker and C_Timer and type(C_Timer.NewTicker) == "function" then
        local legPollSec = tonumber(PNB.LEGACY_FALLBACK_SECONDS) or 12
        PNB.legacyFallbackTicker = C_Timer.NewTicker(legPollSec, function()
            if InCombatLockdown and InCombatLockdown() then return end
            pcall(PNB.UpdateLegacyPointTimer, PNB, "fallback_poll")
        end)
    end
end

nagFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGOUT" then
        StopNagTicker()
        pcall(function() PNB:ResetSessionTimers(true, true) end)
        return
    elseif event == "ADDON_LOADED" then
        if type(arg1) == "string" then
            local low = string.lower(arg1)
            if string.find(low, "legacy", 1, true) or string.find(low, "talent", 1, true) or string.find(low, "spells", 1, true) then
                DiscoverLegacyGlobals(true)
                pcall(PNB.UpdateLegacyPointTimer, PNB, "addon_loaded")
            end
        end
        return
    elseif event == "PLAYER_LOGIN" then
        pcall(function() PNB:ResetSessionTimers(true, true) end)
        StartNagTicker()
        pcall(function() PNB:CheckUnspentPoints() end)
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(2.0, function()
                DiscoverLegacyGlobals(true)
                pcall(function() PNB:CheckUnspentPoints() end)
            end)
        end
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        StartNagTicker()
        pcall(PNB.UpdateLegacyPointTimer, PNB, "entering_world")
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(2.5, function()
                pcall(PNB.UpdateLegacyPointTimer, PNB, "entering_world_deferred")
            end)
        end
        return
    end
    pcall(function() PNB:CheckUnspentPoints() end)
end)
