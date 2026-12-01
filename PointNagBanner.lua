local addonName, NS = ...
NS.PointNagBanner = {}
local PNB = NS.PointNagBanner
local C = NS.Compat

PNB.frame = nil
PNB.ticker = nil
PNB.lastRoastIdx = 0
PNB.lastDismissIdx = 0
PNB.NAG_INTERVAL = 60        -- 60 seconds (1 minute) unspent talent / Legacy point reminder threshold
PNB.TICK_SECONDS = 5         -- Safe periodic check interval (5s) for timely 60-second trigger
PNB.SNOOZE_SECONDS = 900     -- 15 minutes
PNB.MUTE_24H_SECONDS = 86400 -- 24 hours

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
            byChar = {},
        }
    end
    local db = WOWEngineDB.pointNag
    if db.bannerMutedUntil == nil then db.bannerMutedUntil = 0 end
    if db.bannerPermOff == nil then db.bannerPermOff = false end
    if db.chatMuted == nil then db.chatMuted = false end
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

local function SumTraitConfigCurrencies(configID, isClassConfig)
    if not configID or not C_Traits or not C_Traits.GetConfigInfo or not C_Traits.GetTreeCurrencyInfo then
        return 0, 0, nil
    end
    local okInfo, cfgInfo = pcall(C_Traits.GetConfigInfo, configID)
    if not okInfo or type(cfgInfo) ~= "table" or type(cfgInfo.treeIDs) ~= "table" then
        return 0, 0, nil
    end
    local cfgName = SafeNotSecretString(cfgInfo.name) or ""
    local isLegacyConfig = (not isClassConfig) and (string.find(string.lower(cfgName), "legacy", 1, true) ~= nil)
    local regularSum, legacySum = 0, 0

    for _, treeID in ipairs(cfgInfo.treeIDs) do
        local okCur, curList = pcall(C_Traits.GetTreeCurrencyInfo, configID, treeID, true)
        if okCur and type(curList) == "table" then
            for _, cur in ipairs(curList) do
                if type(cur) == "table" and type(cur.quantity) == "number" and cur.quantity > 0 then
                    local cName = InspectTraitCurrencyName(cur.traitCurrencyID)
                    local isLegacyCurrency = cName and (string.find(string.lower(cName), "legacy", 1, true) ~= nil)
                    -- Never misclassify class-tree bonus currencies (e.g. Legacy Talented 5/5) as unspent Legacy Tree points
                    if (not isClassConfig) and (isLegacyConfig or isLegacyCurrency) then
                        legacySum = legacySum + cur.quantity
                    else
                        regularSum = regularSum + cur.quantity
                    end
                end
            end
        end
    end
    return regularSum, legacySum, cfgInfo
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

-- Nil-safe detection of WoW Forever Legacy Points across APIs, C_Traits Generic configs, C_CurrencyInfo, and Legacy UI frames
function PNB:GetUnspentLegacyPoints(classConfigID, alreadyFoundLegacy)
    local legacyPts = 0
    local source = "none"
    local std51 = GetStandard51BuildGuard()

    -- Note: Ignore class-config bonus currencies (Legacy Talented 5/5 shifts Lv 10-60 -> Lv 5-55 in class trees,
    -- and must never fire false Legacy Tree unspent-point warnings when a standard 51-point build is active).
    if tonumber(alreadyFoundLegacy) and tonumber(alreadyFoundLegacy) > 0 and not (std51 and std51.isStandard51) then
        legacyPts = tonumber(alreadyFoundLegacy) or 0
        source = "C_Traits(ClassConfig)"
    end

    -- 1. Direct & dynamically discovered Legacy API getters
    for _, entry in ipairs(DiscoverLegacyGlobals(false)) do
        local ok, val = pcall(entry.fn)
        if ok and type(val) == "number" and val > legacyPts then
            legacyPts = val
            source = entry.label
        end
    end

    -- 2. C_Traits Generic / Non-Combat configs explicitly identified as Legacy Tree configs
    if C_Traits and C_Traits.GetConfigsByType then
        local genericType = (Enum and Enum.TraitConfigType and Enum.TraitConfigType.Generic) or 3
        local professionType = (Enum and Enum.TraitConfigType and Enum.TraitConfigType.Profession) or 2
        local okList, cfgIDs = pcall(C_Traits.GetConfigsByType, genericType)
        if okList and type(cfgIDs) == "table" then
            for _, cfgID in ipairs(cfgIDs) do
                if cfgID and cfgID ~= classConfigID then
                    local _, legSum, cfgInfo = SumTraitConfigCurrencies(cfgID, false)
                    local cfgType = cfgInfo and cfgInfo.type
                    if cfgType ~= professionType and legSum > legacyPts then
                        legacyPts = legSum
                        source = "C_Traits.Generic(" .. tostring(cfgID) .. ")"
                    end
                end
            end
        end
    end

    -- 3. C_CurrencyInfo list scan for any explicit "Legacy Point" currency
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

    -- 4. Read-only inspection of WoW Forever Legacy UI frames if loaded (never shows or mutates frames)
    local candidateFrames = {
        { name = "LegacyFrame", frame = rawget(_G, "LegacyFrame"), explicitLegacyOnly = false },
        { name = "LegacyTreeFrame", frame = rawget(_G, "LegacyTreeFrame"), explicitLegacyOnly = false },
        { name = "PlayerLegacyFrame", frame = rawget(_G, "PlayerLegacyFrame"), explicitLegacyOnly = false },
        { name = "PlayerSpellsFrame.LegacyFrame", frame = _G.PlayerSpellsFrame and _G.PlayerSpellsFrame.LegacyFrame, explicitLegacyOnly = false },
        { name = "GenericTraitFrame", frame = rawget(_G, "GenericTraitFrame"), explicitLegacyOnly = true },
    }
    for _, cf in ipairs(candidateFrames) do
        local fr = cf.frame
        if type(fr) == "table" then
            local fCfgID = nil
            if fr.GetConfigID then
                local okC, cid = pcall(fr.GetConfigID, fr)
                if okC and type(cid) == "number" and cid > 0 then fCfgID = cid end
            elseif type(fr.configID) == "number" and fr.configID > 0 then
                fCfgID = fr.configID
            end
            if fCfgID and fCfgID ~= classConfigID then
                local regSum, legSum = SumTraitConfigCurrencies(fCfgID, false)
                local candidate = cf.explicitLegacyOnly and legSum or ((legSum > 0) and legSum or regSum)
                if candidate > legacyPts then
                    legacyPts = candidate
                    source = cf.name .. ":Config(" .. tostring(fCfgID) .. ")"
                end
            end
            if not cf.explicitLegacyOnly then
                if fr.GetUnspentPoints then
                    local okU, uPts = pcall(fr.GetUnspentPoints, fr)
                    if okU and type(uPts) == "number" and uPts > legacyPts then
                        legacyPts = uPts
                        source = cf.name .. ":GetUnspentPoints"
                    end
                elseif type(fr.unspentPoints) == "number" and fr.unspentPoints > legacyPts then
                    legacyPts = fr.unspentPoints
                    source = cf.name .. ".unspentPoints"
                end
            end
        end
    end

    -- Guard: if a standard 51-point WoW: Forever build is active and Legacy Talented 5/5 bonus points exist,
    -- never let a matching bonus-point count from an ambiguous source trigger a false Legacy Point nag warning.
    if std51 and std51.isStandard51 and (std51.legacyShift or 0) > 0 and legacyPts > 0 then
        local isExplicitLegacyAPI = string.find(source, "C_Legacy", 1, true)
            or string.find(source, "LegacyFrame", 1, true)
            or string.find(source, "C_CurrencyInfo", 1, true)
        if not isExplicitLegacyAPI and legacyPts <= std51.legacyShift then
            legacyPts = 0
            source = "suppressed(LegacyTalented_51pt)"
        end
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
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(170)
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
        sess.legacyUnspentSince = nil
        sess.legacyReminded = false
        sess.legacyLastPts = 0
        if type(charState) == "table" then
            charState.legacyFirstUnspentAt = nil
            charState.legacyLastWarnAt = 0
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

    -- 2. Track Legacy Tree Points independently using monotonic GetTime()
    local legacyPointSpent = ((tonumber(sess.legacyLastPts) or 0) > 0 and legacyPts < (tonumber(sess.legacyLastPts) or 0))
    if legacyPts <= 0 then
        sess.legacyUnspentSince = nil
        sess.legacyReminded = false
    elseif legacyPointSpent then
        sess.legacyUnspentSince = nil
        sess.legacyReminded = false
        if PNB.frame and PNB.frame.IsShown and PNB.frame:IsShown() and not PNB.frame.isPreview then
            pcall(PNB.frame.Hide, PNB.frame)
        end
        sess.legacyUnspentSince = now
    else
        sess.legacyUnspentSince = sess.legacyUnspentSince or now
    end
    sess.legacyLastPts = legacyPts

    -- Hide active non-preview banner immediately once both pools reach 0
    if talentPts <= 0 and legacyPts <= 0 then
        if PNB.frame and PNB.frame.IsShown and PNB.frame:IsShown() and not PNB.frame.isPreview then
            pcall(PNB.frame.Hide, PNB.frame)
        end
        return
    end

    if wallNow < (tonumber(charState.snoozeUntil) or 0) then
        return
    end

    -- Trigger cleanly once GetTime() - unspentSince >= 60 and reminder has not yet fired for this unspent-point window
    local talentDue = (talentPts > 0)
        and (type(sess.talentUnspentSince) == "number")
        and (not sess.talentReminded)
        and ((now - sess.talentUnspentSince) >= interval)

    local legacyDue = (legacyPts > 0)
        and (type(sess.legacyUnspentSince) == "number")
        and (not sess.legacyReminded)
        and ((now - sess.legacyUnspentSince) >= interval)

    if talentDue or legacyDue then
        if talentDue then sess.talentReminded = true end
        if legacyDue then sess.legacyReminded = true end
        local summary = PNB:FormatPointSummary(talentPts, legacyPts)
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
    elseif sub == "debug" or sub == "diag" or sub == "probe" then
        PNB:PrintDebugDiagnostics()
    elseif sub == "off" or sub == "mute" or sub == "disable" then
        db.bannerPermOff = true
        db.chatMuted = true
        if PNB.frame then PNB.frame:Hide() end
        NS:Print("|cffffd100Point Nag Banner AND chat reminders are now completely silenced.|r Type |cff00ff00/he nag on|r anytime to re-enable.")
    elseif sub == "on" or sub == "enable" or sub == "reset" then
        db.bannerPermOff = false
        db.bannerMutedUntil = 0
        db.chatMuted = false
        charState.snoozeUntil = 0
        PNB:ResetSessionTimers(true, true)
        NS:Print("|cff00ff00Point Nag Banner & chat reminders re-enabled!|r (60-second unspent point watchdog active)")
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
        NS:Print(string.format("Point Nag Watchdog (%ds) — Banner: %s | Chat Fallback: %s%s",
            PNB.NAG_INTERVAL, bannerState, chatState, snoozeNote))
        NS:Print(string.format("  Talent/Skill Points: |cffffd100%d|r (%s) — %s",
            tPts, tostring(dInfo.talentSource or "none"),
            FormatPoolTimer(tPts, sess.talentUnspentSince, sess.talentReminded, now, PNB.NAG_INTERVAL)))
        NS:Print(string.format("  Legacy Points: |cffffd100%d|r (%s) — %s",
            lPts, tostring(dInfo.legacySource or "none"),
            FormatPoolTimer(lPts, sess.legacyUnspentSince, sess.legacyReminded, now, PNB.NAG_INTERVAL)))
        NS:Print(string.format("  Active Build Bracket: |cff88ccff%s|r | 51/51 Guard: %s",
            tostring(dInfo.std51Bracket or "Lv 10-60"),
            dInfo.std51Complete and "|cff00ff00Active (51/51 Complete)|r" or "|cffaaaaaaLeveling|r"))
        NS:Print("Usage: |cffffd100/he nag test|r | |cffffd100/he nag debug|r | |cffffd100/he nag off|r | |cffffd100/he nag on|r")
    end
end

local nagFrame = CreateFrame("Frame")
pcall(nagFrame.RegisterEvent, nagFrame, "PLAYER_LOGIN")
pcall(nagFrame.RegisterEvent, nagFrame, "PLAYER_LOGOUT")
pcall(nagFrame.RegisterEvent, nagFrame, "PLAYER_ENTERING_WORLD")
pcall(nagFrame.RegisterEvent, nagFrame, "PLAYER_LEVEL_UP")
pcall(nagFrame.RegisterEvent, nagFrame, "CHARACTER_POINTS_CHANGED")
pcall(nagFrame.RegisterEvent, nagFrame, "PLAYER_TALENT_UPDATE")
pcall(nagFrame.RegisterEvent, nagFrame, "ACTIVE_TALENT_GROUP_CHANGED")
pcall(nagFrame.RegisterEvent, nagFrame, "TRAIT_CONFIG_UPDATED")
pcall(nagFrame.RegisterEvent, nagFrame, "TRAIT_TREE_CURRENCY_INFO_UPDATED")
pcall(nagFrame.RegisterEvent, nagFrame, "TRAIT_CONFIG_CREATED")
pcall(nagFrame.RegisterEvent, nagFrame, "TRAIT_CONFIG_LIST_UPDATED")
pcall(nagFrame.RegisterEvent, nagFrame, "TRAIT_NODE_CHANGED")
pcall(nagFrame.RegisterEvent, nagFrame, "CURRENCY_DISPLAY_UPDATE")
pcall(nagFrame.RegisterEvent, nagFrame, "QUEST_TURNED_IN")
pcall(nagFrame.RegisterEvent, nagFrame, "ACHIEVEMENT_EARNED")

local fallbackElapsed = 0
local function StopNagTicker()
    if PNB.ticker and type(PNB.ticker.Cancel) == "function" then
        pcall(PNB.ticker.Cancel, PNB.ticker)
    end
    PNB.ticker = nil
    fallbackElapsed = 0
    if nagFrame and nagFrame.SetScript then
        nagFrame:SetScript("OnUpdate", nil)
    end
end

local function StartNagTicker()
    if PNB.ticker then return end
    local tickSec = tonumber(PNB.TICK_SECONDS) or 5
    if C_Timer and type(C_Timer.NewTicker) == "function" then
        PNB.ticker = C_Timer.NewTicker(tickSec, function()
            pcall(function() PNB:CheckUnspentPoints() end)
        end)
    else
        fallbackElapsed = 0
        nagFrame:SetScript("OnUpdate", function(_, elapsed)
            fallbackElapsed = fallbackElapsed + (tonumber(elapsed) or 0)
            if fallbackElapsed >= tickSec then
                fallbackElapsed = 0
                pcall(function() PNB:CheckUnspentPoints() end)
            end
        end)
    end
end

nagFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then
        StopNagTicker()
        pcall(function() PNB:ResetSessionTimers(true, true) end)
        return
    elseif event == "PLAYER_LOGIN" then
        pcall(function() PNB:ResetSessionTimers(true, true) end)
        StartNagTicker()
        pcall(function() PNB:CheckUnspentPoints() end)
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(2.0, function()
                pcall(function() PNB:CheckUnspentPoints() end)
            end)
        end
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        StartNagTicker()
    end
    pcall(function() PNB:CheckUnspentPoints() end)
end)
