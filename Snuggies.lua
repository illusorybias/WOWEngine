local addonName, NS = ...

-- ============================================================
-- Snuggies — WoW: Forever (1.60.1 / Interface 16001)
-- Standalone CurseForge Addon + Zero-Conflict WOWEngine Module
-- By IllusoryBias
-- 100% Blizzard TOS & Hardware-Event Compliant:
--   * Zero /run or /script macros (native slash commands only)
--   * Zero runtime HTTP calls in Lua
--   * Open-world /say triggered strictly via user click or macro
--   * Automated replies use WHISPER / PARTY + strict anti-spam cooldowns
-- ============================================================

-- Single-instance guard so running standalone Snuggies + WOWEngine never conflicts
if _G.SnuggiesLoaded and type(_G.Snuggies) == "table" then
    if type(NS) == "table" then
        NS.Snuggies = _G.Snuggies
        if _G.Snuggies.AttachWOWEngine then
            pcall(_G.Snuggies.AttachWOWEngine, _G.Snuggies, NS)
        end
    end
    return
end

_G.SnuggiesLoaded = true

-- Localized hot Lua stdlib & WoW API globals (FU-068 performance pass)
local pairs = pairs
local ipairs = ipairs
local type = type
local tostring = tostring
local tonumber = tonumber
local pcall = pcall
local math_floor = math.floor
local math_ceil = math.ceil
local math_max = math.max
local math_min = math.min
local math_abs = math.abs
local math_random = math.random
local str_lower = string.lower
local str_find = string.find
local str_gmatch = string.gmatch
local str_gsub = string.gsub
local str_format = string.format
local str_sub = string.sub
local tinsert = table.insert
local tsort = table.sort
local wipe = wipe or function(t)
    for k in pairs(t) do t[k] = nil end
    return t
end
local time = time
local GetTime = GetTime
local InCombatLockdown = InCombatLockdown

local S = {}
_G.Snuggies = S
if type(NS) == "table" then
    NS.Snuggies = S
end

S.VERSION = "1.0.1-beta.2"
S.PREFIX = "SNUGGIES"
S.CHANNEL_NAME = "SnuggiesNet"
S.BAG_DOWN_DURATION = 300        -- 5 minutes after placing Sleeping Bag
S.REDIRECT_COOLDOWN = 300        -- 5 minutes per player anti-spam cooldown
S.CLAIM_WINDOW = 10              -- 10s multi-host deduplication window
S.TOAST_COOLDOWN = 90            -- Minimum seconds between automatic refresh toasts
S.REFRESH_WARN_SECS = 3600       -- Warn when 3/3 Sleeping Bag buff < 60 minutes remaining (and no Bonus XP buff)

-- Runtime state
S.bagDownUntil = 0
S.snoozeUntil = 0
S.lastToastAt = 0
S.lastStackCount = 0
S.turnoverNotified = false
S._lastBagPlacedAt = 0
S._lastBagCooldownStart = 0
S._cachedBagSpellID = nil
S._cachedBagSpellName = nil
S._wasInGroup = false
S._inSnuggiesParty = false
S._lastAskClickedAt = 0
S._lastSnuggiesWhisperAt = 0
S._justLeftViaSnuggiesAt = 0
S._auraEvalPending = false
S._askShuffleBag = nil
S._askShuffleIdx = 0
S._lastAskIdx = 0
S._thankShuffleBag = nil
S._thankShuffleIdx = 0
S._lastThankIdx = 0
S._leaveShuffleBag = nil
S._leaveShuffleIdx = 0
S._lastLeaveIdx = 0
S._buffScanTip = nil
S._buffInfoCache = {}
S.redirectCooldowns = {}
S.claimedRequests = {}
S.pendingInvites = {}
S.recentInvited = {}
S.activeTab = "Horde"
S.wowEngineNS = nil

local HUMOROUS_TOASTS = {
    "Your toes are turning into frostbolts! Refresh your Snuggies buff before the coyotes get you!",
    "Campfire warm, Snuggies cold -- click below to politely beg for Snuggies!",
    "Warning: Critically low coziness detected. Ask for a Snuggies invite immediately!",
    "A nearby campfire crackles... and judges your lack of a 3/3 Sleeping Bag buff.",
    "Don't grind cold! Grab a Snuggies invite and level in maximum blanket luxury.",
    "Scientifically proven: Azeroth heroes with fresh Snuggies crit 100% harder (citation needed).",
    "Your Sleeping Bag XP buff is fading fast -- deploy emergency Snuggies protocol!",
    "Smells like marshmallows and bonus XP nearby. Time to ask for Snuggies!",
    "No Sleeping Bag? No problem. One click below and the Snuggies Squad has your back.",
    "Rumor has it the Supreme Snuggle Lord is nearby. Ask for Snuggies!",
}

-- FU-069: 100 unique WoW: Forever (1.60.1 / Azeroth) humorous /say ways to ask for a Snuggies / Sleeping Bag invite
local HUMOROUS_ASK_LINES = {
    "Looking for a snuggies invite before my toes turn into rank 1 Frostbolts!",
    "You no take candle, but can I borrow a cozy sleeping bag invite?",
    "Mrglgrgl! (Roughly translates to: please invite me for snuggies!)",
    "Barrens chat told me Mankrik's wife is hiding in a cozy sleeping bag -- invite please?",
    "Hogger beat me up and stole my blanket -- spare a snuggies invite?",
    "Defias Pillagers fireballed my eyebrows off, anyone got room for snuggies?",
    "Stitches is chasing me through Duskwood, let me hide in your sleeping bag!",
    "My Hearthstone is on cooldown and I need emergency snuggies!",
    "Will trade Crossroads gossip for a warm sleeping bag invite!",
    "Even Molten Core isn't as toasty as a good snuggies party -- got a spot?",
    "More dots? No, more snuggies! Invite me to the cozy campfire please!",
    "Onyxia wiped my raid and my rested XP bar -- can I get a sleeping bag invite?",
    "Roll me up like the coziest burrito in Azeroth -- snuggies invite please!",
    "Is there room in the bedroll for one more chilly adventurer?",
    "My rested XP bar has severe envy -- anyone sharing a cozy sleeping bag?",
    "Sailed back from Zephras Isle with wet boots, desperately need snuggies!",
    "Could a kind hero adopt me into their sleeping bag cuddle puddle?",
    "Elwynn wolves ate my tent, can I squeeze into your snuggies group?",
    "Durotar sun went down and now I'm shivering -- sleeping bag invite please!",
    "Westfall dust got in my eyes, need a nap in someone's cozy sleeping bag!",
    "Stranglethorn gankers ruined my vibe, prescribe me one snuggies invite!",
    "Winterspring frostbite is creeping in -- thaw me out with a sleeping bag invite!",
    "Even the Dwarves of Dun Morogh think I look cold -- spare a cuddle invite?",
    "Ironforge forge is too loud for napping, got a quiet sleeping bag spot?",
    "Orgrimmar Auction House stressed me out -- need emergency snuggle time!",
    "Stormwind guards told me to stop sleeping on the cobbles -- snuggies invite?",
    "Thunder Bluff breeze is chilly tonight, anyone sharing a warm blanket?",
    "Undercity slime ruined my pajamas -- looking for a fresh sleeping bag group!",
    "Darnassus wisps won't stop glowing while I try to nap -- snuggies invite please!",
    "Goldshire inn has no vacancies, can I crash in your cozy sleeping bag?",
    "Booty Bay goblins tried to charge 50g for a pillow -- got any snuggies to spare?",
    "Gadgetzan desert nights are freezing! Can I hop in for a sleeping bag buff?",
    "Ashenvale owls keep hooting at me -- invite me for a cozy slumber party!",
    "Climbed all of Stonetalon and forgot my bedroll -- snuggies invite please!",
    "Jumped off Loch Modan dam and soaked my socks -- need campfire snuggies!",
    "Still haven't climbed Thoradin's Wall for my own bag -- share a snuggies invite?",
    "My Mage forgot to conjure blankets -- anyone got a sleeping bag invite?",
    "Ran out of Conjured Water and coziness -- looking for a snuggies party!",
    "My Warlock's Imp refuses to be a space heater -- need a cozy sleeping bag!",
    "Hunter pet hogged the whole campfire -- got room for snuggies?",
    "Tried bear form for warmth, still want a cozy sleeping bag invite!",
    "Paladin Bubble won't block this chill -- rescue me with snuggies!",
    "Rogue stealthing around the campfire hoping for a sneaky cuddle invite!",
    "Priest casting Power Word: Blanket -- anyone got a sleeping bag spot?",
    "Shaman dropped Searing Totem but it burned my marshmallows -- snuggies invite?",
    "Warrior rage is decaying from cold toes -- charge me into a sleeping bag group!",
    "Looking for a cozy sleeping bag to refresh my Well-Rested stacks please!",
    "Can I tuck into someone's sleeping bag for that sweet bonus XP buff?",
    "Begging for snuggies like a level 12 begging a Mage for portals!",
    "Got marshmallows and zero shame -- invite me for campfire snuggies!",
    "Ready for a tactical Azeroth nap -- anyone sharing a sleeping bag?",
    "My quest log is heavy and my eyelids are heavier -- snuggies invite please!",
    "Don't make me sleep on a cold Kodo -- spare a cozy sleeping bag spot?",
    "Even a Kobold's candle looks warm right now -- invite me for snuggies!",
    "Escaped the Murloc tide in Redridge -- need a dry blanket and snuggies!",
    "Gnomeregan troggs stole my slippers -- can I join your sleeping bag party?",
    "Darkshore rain soaked my cloak -- defrost me with a snuggies invite!",
    "Swamp of Sorrows is way too soggy for camping solo -- share a sleeping bag?",
    "Tanaris sand got in my bedroll -- looking for a clean snuggies invite!",
    "Felwood vibes are gloomy -- brighten my day with a cozy cuddle invite!",
    "Un'Goro Devilsaur stomped my tent -- rescue me into your sleeping bag!",
    "Plaguelands gave me the shivers -- need blessed campfire snuggies!",
    "Silithus bugs ate my quilt -- anyone got room in a sleeping bag?",
    "Badlands rocks make terrible pillows -- snuggies invite please!",
    "Searing Gorge is somehow still less cozy than a sleeping bag -- invite?",
    "Arathi Highlands wind knocked my campfire out -- spare a snuggies spot?",
    "Hillsbrad yeti stole my cocoa -- warm me up with a sleeping bag invite!",
    "Silverpine Worgen are howling, let me hide under your cozy blanket!",
    "Tirisfal fog is damp and spooky -- invite me for a snuggle buff!",
    "Mulgore plains are chilly after dusk -- anyone sharing a cozy bedroll?",
    "Teldrassil branches are pokey -- looking for a soft sleeping bag group!",
    "Loch Modan troggs laughed at my lack of Well-Rested stacks -- snuggies please!",
    "Wetlands crocolisks chomped my sleeping bag -- can I share yours?",
    "Thousand Needles elevator scared me awake -- need calming snuggies!",
    "Desolace is living up to its name without a sleeping bag -- invite please!",
    "Feralas rain won't stop -- any hero got room under a cozy canopy or bag?",
    "Dustwallow Marsh mosquitoes hate campfires -- invite me for snuggies!",
    "Azshara cliffs are freezing -- throw a chilly hero a sleeping bag invite!",
    "Hinterlands trolls won't share their fire -- looking for a snuggies party!",
    "Alterac snow is up to my knees -- emergency cuddle invite needed!",
    "Blasted Lands scorched my boots -- need a cozy sleeping bag rest!",
    "Burning Steppes lava is too spicy, I prefer mild campfire snuggies -- invite?",
    "Deadwind Pass is creepy -- can I join a cozy sleeping bag slumber party?",
    "Redridge gnolls stole my smores -- spare a snuggies invite?",
    "Barrens zebras took 40 kills for 4 hooves, I earned a sleeping bag nap -- invite?",
    "My repair bill made me cry, comfort me with a snuggies invite!",
    "Lost a loot roll by 1 point -- heal my soul with a cozy cuddle invite!",
    "Missed the zeppelin by half a second -- anyone got snuggies while I wait?",
    "Missed the Menethil boat again -- might as well nap in a sleeping bag! Invite?",
    "Waiting on a flight path with cold feet -- spare a snuggies spot?",
    "Seeking certified Snuggle Lord for immediate Well-Rested buff refresh!",
    "Apply directly to campfire: one chilly hero needing a sleeping bag invite!",
    "Professional blanket burrito seeking cozy sleeping bag group!",
    "Will bring positive vibes and zero aggro for a snuggies invite!",
    "Doctor's orders: 3 minutes of cozy sleeping bag rest -- can I join?",
    "My XP bar is begging for that sweet sleeping bag bonus -- invite please!",
    "Deploying emergency puppy eyes for a warm cuddle and sleeping bag invite!",
    "Anyone got a spare pillow and a spot in the snuggies squad?",
    "Too tired to fight boars without my Well-Rested buff -- sleeping bag invite?",
    "Don't forget to bring a sleeping bag... I forgot mine! Snuggies invite please!",
}

local CLASSIC_ASK_LINE = "Snuggies invite please!"

function S:NextHumorousAskLine()
    local total = #HUMOROUS_ASK_LINES
    if total == 0 then return CLASSIC_ASK_LINE end
    if not self._askShuffleBag or self._askShuffleIdx < 1 or self._askShuffleIdx > total then
        if not self._askShuffleBag then
            self._askShuffleBag = {}
            for i = 1, total do
                self._askShuffleBag[i] = i
            end
        end
        -- Fisher-Yates in-place shuffle (zero extra allocations)
        local bag = self._askShuffleBag
        for i = total, 2, -1 do
            local j = math_random(1, i)
            bag[i], bag[j] = bag[j], bag[i]
        end
        -- Avoid back-to-back repeat across shuffle boundary
        if total > 1 and bag[1] == self._lastAskIdx then
            bag[1], bag[total] = bag[total], bag[1]
        end
        self._askShuffleIdx = 1
    end
    local idx = self._askShuffleBag[self._askShuffleIdx]
    self._askShuffleIdx = self._askShuffleIdx + 1
    self._lastAskIdx = idx
    return HUMOROUS_ASK_LINES[idx] or CLASSIC_ASK_LINE
end

function S:GetAskLine()
    local db = self:EnsureDB()
    if db.settings.useHumorousAskLines == false then
        return CLASSIC_ASK_LINE
    end
    return self:NextHumorousAskLine()
end

function S:GetAskMacroText()
    return "/say " .. self:GetAskLine()
end

-- FU-070: 100 distinct cheeky WoW: Forever / campfire / sleeping-bag / Towelie-vibe invite thank-you lines
-- Kept concise (<= 115 chars) so appending live detected/missing buff status always fits WoW's 255-byte chat limit.
local CHEEKY_THANK_LINES = {
    "Thanks for the snuggies! Don't forget to bring a towel... or a sleeping bag!",
    "Ty for the invite! Sliding into this bedroll faster than a Rogue vanishing from repairs!",
    "Bless your cozy soul! My toes are finally thawing out from Frostbolt status!",
    "Thanks for the snuggies! Five-star Azeroth glamping right here!",
    "Much obliged! Rolling myself into a certified XP burrito as we speak!",
    "Ty for the cuddle puddle invite! Zero aggro, maximum blanket velocity!",
    "Thanks! You are officially promoted to Supreme Snuggle Lord in my heart!",
    "Cheers for the invite! Even Ragnaros can't compete with this campfire hospitality!",
    "Thank you! I promise not to hog the marshmallows or pull extra boars!",
    "Tyvm for the snuggies! My rested XP bar just shed a single happy tear!",
    "Appreciate the invite! Tucking in tighter than a Gnome inside a heavy silk sack!",
    "Thanks for adopting a chilly adventurer! I brought good vibes and zero repair bills!",
    "Ty for the cozy invite! This beats sleeping on the cold cobbles of Stormwind!",
    "Much thanks! Barrens chat never told me campfires could be this luxurious!",
    "Thanks for the snuggies! Don't forget to bring a sleeping bag... luckily you did!",
    "Ty! Officially upgrading from Chilly Initiate to Toasty Blanket Burrito!",
    "Big thanks for the invite! May your loot rolls always beat everyone by 1!",
    "Thanks for the warm spot! Even the Kobolds wouldn't dare take this candle!",
    "Ty for letting me crash the slumber party! Dibs on the marshmallow stick!",
    "Appreciate the snuggies! My Hearthstone is jealous of how comfy this camp is!",
    "Thanks! You just saved me from freezing solid in Dun Morogh vibes!",
    "Ty for the invite! Deploying tactical nap mode for maximum bonus XP!",
    "Cheers! If coziness gave a World Buff, you'd be handing out Rallying Cry of the Bedroll!",
    "Thanks for the snuggies! Way warmer than a Warlock's grumpy Imp!",
    "Tyvm! My Mage refused to conjure blankets, so you're the real MVP!",
    "Thank you kindly! Entering full hibernation protocol at this campfire!",
    "Thanks for the invite! Mrglgrgl! (That's Murloc for 'you are a legend!')",
    "Ty! Sliding into the sleeping bag smoother than a Druid shifting into cat form!",
    "Appreciate the cozy rescue! Stitches can wait while I top off these stacks!",
    "Thanks for the snuggies! Hogger himself couldn't drag me out of this blanket!",
    "Ty for the warm welcome! Certified 10/10 campfire concierge service!",
    "Big thanks! I swear my crit chance goes up 10% when I'm this toasty!",
    "Thanks for the invite! Skipping the Goldshire Inn rent thanks to you!",
    "Ty for the bedroll spot! Booty Bay goblins would've charged 50g for this!",
    "Much obliged! Getting cozier than a Bear tank during a pull timer!",
    "Thanks for the snuggies! Wanna get high... on bonus rested XP?",
    "Ty! You just single-handedly carried my leveling morale!",
    "Appreciate the invite! My cold boots thank you from the bottom of their soles!",
    "Thanks for the cozy vibes! Even Onyxia's deep breath isn't this warm!",
    "Tyvm! Snuggling up like a Hunter pet right next to the fire!",
    "Thank you! Leaving a 5-star review on the Azeroth Campfire Yelp page!",
    "Thanks for the invite! Finally a group that doesn't ask for my gearscore!",
    "Ty for the snuggies! Best loot drop I've gotten all day is this warm spot!",
    "Cheers for the bedroll! Way better than waiting on the Menethil boat in the rain!",
    "Thanks! My quest log is heavy, my eyelids are heavier, and this bag is heaven!",
    "Ty for the cozy hookup! No WTB spam, just pure wholesome campfire energy!",
    "Appreciate the snuggies! May your bags never be full when an epic drops!",
    "Thanks for the invite! I'm basically a toasted marshmallow in plate armor now!",
    "Ty! Power Word: Blanket successfully applied to my chilly soul!",
    "Much thanks! If there's a Snuggies Hall of Fame, your name is carved in gold!",
    "Thanks for the warm spot! My Warrior rage is officially replaced by pure zen!",
    "Ty for the cuddle invite! Zero wipes, 100% nap efficiency!",
    "Big thanks! You're nicer than a Priest handing out free Fortitude buffs at the crossroads!",
    "Thanks for the snuggies! Even the zeppelin goblins wish they ran a ship this smooth!",
    "Tyvm! Rolling for Need on maximum coziness right now!",
    "Thank you! This campfire just cured my post-dungeon repair bill depression!",
    "Thanks for the invite! Searing Totem wishes it could bring warmth like this!",
    "Ty for sharing the bedroll! I promise my boots are mostly mud-free!",
    "Appreciate the cozy spot! Best slumber party this side of the Great Sea!",
    "Thanks for the snuggies! My Shaman totems couldn't keep me this toasty!",
    "Ty! Currently achieving peak Azeroth couch-potato enlightenment!",
    "Cheers for the invite! May your flight paths always feel twice as fast!",
    "Thanks! Forget Molten Core -- this sleeping bag is the real endgame heat!",
    "Ty for the warm rescue! Defias Pillagers had nothing on how cold I was!",
    "Much obliged! Tucking in faster than a Paladin hitting Divine Shield!",
    "Thanks for the snuggies! Don't mind me, just farming artisanal XP naps!",
    "Tyvm for the spot! Even Thunder Bluff's breeze can't touch this blanket fort!",
    "Thank you! My rested bar is purring louder than a Winterspring Frostsaber!",
    "Thanks for the invite! Who needs a Mage portal when paradise is right here?",
    "Ty for the cozy hookup! You're the undisputed monarch of Azeroth hospitality!",
    "Big thanks! Dropping all combat readiness to focus on elite-tier lounging!",
    "Thanks for the snuggies! My Stealth broke just from how good this fire smells!",
    "Ty! Officially nominating this campfire for Azeroth's Seventh Wonder!",
    "Appreciate the bedroll invite! Zero drama, maximum marshmallow synergy!",
    "Thanks for letting me in! Way comfier than riding a Kodo across Desolace!",
    "Ty for the warm invite! My Warlock would trade three Soul Shards for this!",
    "Cheers! You just boosted my leveling speed and my cozy-meter to 11!",
    "Thanks for the snuggies! I came for the XP buff and stayed for the vibes!",
    "Tyvm! This sleeping bag hits harder than a Windfury crit!",
    "Thank you kindly! May every quest drop rate be 100% on your first mob!",
    "Thanks for the invite! Finally somewhere warm where the Murlocs can't reach me!",
    "Ty for the cuddle spot! Applying emergency cocoa and maximum relaxation!",
    "Much thanks! This is peak WoW: Forever social engineering right here!",
    "Thanks for the snuggies! Even Stranglethorn gankers would respect this nap!",
    "Ty! My Paladin aura couldn't radiate half the warmth of this camp!",
    "Appreciate the invite! Turning my grind session into a luxury spa retreat!",
    "Thanks for the cozy welcome! No DKP required, just pure sleepy bliss!",
    "Ty for the sleeping bag spot! My toes have officially signed a peace treaty!",
    "Big thanks! If snuggies were a profession, you'd be 300/300 Grand Master!",
    "Thanks for the invite! Cozy fire crackling, XP stacking, life is good!",
    "Tyvm! I brought zero aggro and a PhD in tactical napping!",
    "Thank you! You're the reason Azeroth campfires beat every tavern inn!",
    "Thanks for the snuggies! Don't tell my raid leader I'm napping on the clock!",
    "Ty for the warm spot! Smooth invite, zero lag, elite cuddle logistics!",
    "Cheers for the bedroll! Even Mankrik would stop searching to admire this camp!",
    "Thanks! Getting wrapped up tighter than a freshly looted linen bandage!",
    "Ty for the invite! May your hearthstone always land you right by the mailbox!",
    "Appreciate the snuggies! Best 3 minutes of standing still in World of Warcraft!",
    "Thanks for the cozy invite! Towelie approves -- never forget your sleeping bag!",
    "Ty! Stacking rested vibes and ready to level like a freshly toasted legend!",
}

local CLASSIC_THANK_LINE = "Thanks for the snuggies invite!"

-- FU-070: 30 distinct cheeky WoW: Forever / campfire / sleeping-bag / Towelie-vibe party-leave lines
local CHEEKY_LEAVE_LINES = {
    "3/3 and maximally toasted! Rolling out of the bedroll so the next chilly hero can hop in -- stay cozy!",
    "Fully snuggled and XP-charged! Leaving the camp spot open -- don't forget to bring a sleeping bag!",
    "My blanket burrito is officially cooked to perfection! Thanks all, freeing up a spot!",
    "All buffed up and too cozy to function! Catch you in Azeroth -- stay toasty, Snuggies Squad!",
    "3/3 cozy achieved! Unrolling myself back into the wild to bully some boars -- thanks for the camp!",
    "Nap time complete! Passing the marshmallow stick to the next adventurer -- ty all!",
    "Warmth meters at 100%! Making room in the cuddle puddle -- may your crits be big and your toes warm!",
    "Topped off and ready to grind! Thanks for the five-star glamping -- see ya out there!",
    "Leaving my warm dent in the sleeping bag for the next traveler! Thanks for the snuggies!",
    "Officially over-caffeinated on Well-Rested XP! Freeing up my slot -- stay snug, legends!",
    "My frostbite is cured and my XP bar is glowing! Thanks for the invite, rolling out!",
    "Maximum coziness unlocked! Scooting out so someone else can get their snuggies -- cheers!",
    "Time to trade this luxury bedroll for questionable quest drop rates! Thanks everyone!",
    "Towelie says stay warm out there! Freeing up the camp spot -- appreciate the snuggies!",
    "I'm so well-rested I might actually read a quest text! Ty all, hopping out!",
    "Campfire hospitality rated 11/10! Making room for the next chilly soul -- stay toasty!",
    "Fully thawed and mildly dangerous again! Thanks for the cozy group, catch ya later!",
    "Slumber party mission accomplished! Yielding my pillow to the next hero -- thanks!",
    "Buffs fresh, socks dry, morale sky-high! Heading back to the grind -- stay cozy!",
    "Thanks for adopting my chilly toes! Freeing up the party slot for the next snuggler!",
    "XP burrito status: COMPLETE! Thanks for the camp vibes -- may your loot rolls stay blessed!",
    "Leaving before I fall asleep for real at this campfire! Ty for the snuggies, legends!",
    "Peak blanket synergy reached! Stepping out to share the warmth -- see you in Azeroth!",
    "All charged up on campfire magic! Thanks for the invite, making room for the next camper!",
    "Don't forget to bring a towel... and a sleeping bag! Thanks all, heading back out!",
    "Too cozy to stay, too buffed to fail! Freeing up my spot -- stay warm, friends!",
    "From Chilly Initiate to Toasty Champion in 3 minutes flat! Ty for the snuggies, peace out!",
    "Wrapping up my tactical Azeroth nap! Spot's open for the next adventurer -- cheers!",
    "My Hearthstone couldn't bring me this much comfort! Thanks for the cozy camp -- later!",
    "Fully snuggled, zero regrets! Rotating out so the camp keeps humming -- stay toasty!",
}

local function NextFromShuffleBag(owner, list, bagKey, idxKey, lastKey, fallback)
    local total = #list
    if total == 0 then return fallback end
    local bag = owner[bagKey]
    local idx = owner[idxKey] or 0
    if not bag or idx < 1 or idx > total then
        if not bag then
            bag = {}
            for i = 1, total do
                bag[i] = i
            end
            owner[bagKey] = bag
        end
        for i = total, 2, -1 do
            local j = math_random(1, i)
            bag[i], bag[j] = bag[j], bag[i]
        end
        if total > 1 and bag[1] == owner[lastKey] then
            bag[1], bag[total] = bag[total], bag[1]
        end
        idx = 1
    end
    local picked = bag[idx]
    owner[idxKey] = idx + 1
    owner[lastKey] = picked
    return list[picked] or fallback
end

function S:NextCheekyThankLine()
    return NextFromShuffleBag(self, CHEEKY_THANK_LINES, "_thankShuffleBag", "_thankShuffleIdx", "_lastThankIdx", CLASSIC_THANK_LINE)
end

function S:GetBaseThankLine()
    local db = self:EnsureDB()
    if db.settings.useCheekyThankLines == false then
        return CLASSIC_THANK_LINE
    end
    return self:NextCheekyThankLine()
end

function S:NextCheekyLeaveLine()
    return NextFromShuffleBag(self, CHEEKY_LEAVE_LINES, "_leaveShuffleBag", "_leaveShuffleIdx", "_lastLeaveIdx", "Thanks for the snuggies, freeing up a spot -- stay cozy!")
end

function S:GetLeaveLine()
    return self:NextCheekyLeaveLine()
end

function S:GetLeaveMacroText()
    return "/say " .. self:GetLeaveLine()
end

function S:BuildSmartBuffSuffix(buffInfo)
    if type(buffInfo) ~= "table" then
        local _, _, _, _, _, info = self:ScanUnitBuffs("player")
        buffInfo = info
    end
    if type(buffInfo) ~= "table" then
        return ""
    end

    local detected = {}
    local missing = {}

    if buffInfo.hasCampfire then
        tinsert(detected, "Campfire")
    else
        tinsert(missing, "campfire")
    end

    if buffInfo.hasSleepingBag then
        if (buffInfo.bagStacks or 0) > 0 then
            tinsert(detected, str_format("Sleeping Bag (%d/3)", buffInfo.bagStacks))
        else
            tinsert(detected, "Sleeping Bag")
        end
    else
        tinsert(missing, "sleeping bag")
    end

    if buffInfo.hasTent then
        if (buffInfo.tentXPPercent or 0) > 0 then
            tinsert(detected, str_format("Tent (+%d%% XP)", buffInfo.tentXPPercent))
        else
            tinsert(detected, "Tent XP")
        end
    else
        tinsert(missing, "tent")
    end

    local openSlots = tonumber(buffInfo.openSlots) or 0
    local detStr = (#detected > 0) and table.concat(detected, " + ") or nil

    if #missing == 0 then
        return "Full cozy combo active (" .. (detStr or "Campfire + Sleeping Bag + Tent") .. ")!"
    end

    -- Prioritize asking naturally for "a tent" (exact requested prompt: "anyone got a tent?")
    local askPart
    if #missing == 1 then
        askPart = "anyone got a " .. missing[1] .. "?"
    elseif #missing == 2 then
        -- Put tent first if tent is missing so "anyone got a tent or ..." reads naturally
        if missing[2] == "tent" then
            askPart = "anyone got a tent or " .. missing[1] .. "?"
        else
            askPart = "anyone got a " .. missing[1] .. " or " .. missing[2] .. "?"
        end
    else
        askPart = "anyone got a tent, campfire, or sleeping bag?"
    end

    local slotTag = ""
    if openSlots > 0 then
        slotTag = str_format(" (%d open %s!)", openSlots, (openSlots == 1) and "slot" or "slots")
    end

    if detStr then
        return "Got " .. detStr .. " -- " .. askPart .. slotTag
    end
    -- Capitalize first char when no buffs detected yet
    return str_sub(askPart, 1, 1):upper() .. str_sub(askPart, 2) .. slotTag
end

function S:GetThankYouMessage(buffInfo)
    local db = self:EnsureDB()
    local base = self:GetBaseThankLine()
    if db.settings.smartBuffAskOnThanks == false then
        return base
    end
    local suffix = self:BuildSmartBuffSuffix(buffInfo)
    if suffix == "" then
        return base
    end
    local combined = base .. " " .. suffix
    if #combined <= 248 then
        return combined
    end
    -- Keep the smart buff ask intact if a long line would approach WoW's 255-byte chat limit
    local fallback = CLASSIC_THANK_LINE .. " " .. suffix
    if #fallback <= 248 then
        return fallback
    end
    return str_sub(fallback, 1, 248)
end

function S:GetThankYouMacroText(buffInfo)
    return "/say " .. self:GetThankYouMessage(buffInfo)
end

function S:PerformLeaveParty()
    self._justLeftViaSnuggiesAt = time()
    self._inSnuggiesParty = false
    if C_PartyInfo and C_PartyInfo.LeaveParty then
        pcall(C_PartyInfo.LeaveParty)
    elseif type(LeaveParty) == "function" then
        pcall(LeaveParty)
    end
end

local THEMES = {
    default = {
        id = "default",
        label = "IllusoryBias",
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        bgColor = { 0.039, 0.098, 0.184, 0.98 },
        panelColor = { 0.059, 0.137, 0.259, 0.96 },
        headerColor = { 0.06, 0.16, 0.34, 0.98 },
        borderColor = { 0.961, 0.651, 0.137, 0.98 },
        barTrack = { 0.07, 0.12, 0.22, 0.96 },
        rowEven = { 0.04, 0.09, 0.19, 0.90 },
        rowOdd = { 0.06, 0.13, 0.24, 0.90 },
        titleColor = { 0.961, 0.651, 0.137, 1.0 },
        accentHex = "|cfff5a623",
        brandHex = "|cff00aeff",
    },
    wow = {
        id = "wow",
        label = "Standard WoW",
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        edgeSize = 24,
        bgColor = { 0.14, 0.11, 0.08, 0.98 },
        panelColor = { 0.18, 0.14, 0.10, 0.96 },
        headerColor = { 0.22, 0.17, 0.11, 0.96 },
        borderColor = { 0.85, 0.72, 0.45, 0.98 },
        barTrack = { 0.12, 0.10, 0.08, 0.96 },
        rowEven = { 0.14, 0.11, 0.08, 0.90 },
        rowOdd = { 0.19, 0.15, 0.11, 0.90 },
        titleColor = { 1.0, 0.82, 0.0, 1.0 },
        accentHex = "|cffffd100",
        brandHex = "|cffffd100",
    },
}

-- ============================================================
-- Helpers & Safe API Wrappers
-- ============================================================

local function Trim(str)
    if type(str) ~= "string" then return "" end
    return (str:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function StripRealm(name)
    if type(name) ~= "string" then return "" end
    local short = name:match("^([^%-]+)")
    return short or name
end

local function GetPlayerKey()
    local name = UnitName("player") or "Unknown"
    local realm = (GetRealmName and GetRealmName()) or "Forever"
    return name .. "-" .. realm, name, realm
end

local function GetPlayerFaction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if f == "Horde" or f == "Alliance" then
        return f
    end
    return "Neutral"
end

local function GetTodayKey()
    if type(date) == "function" then
        return date("%Y-%m-%d")
    end
    return "today"
end

local function GetCurrentHour()
    if type(date) == "function" then
        local h = tonumber(date("%H"))
        if h and h >= 0 and h <= 23 then
            return h
        end
    end
    return 12
end

function S:Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00aeff[Snuggies]|r " .. tostring(msg or ""))
    end
end

function S:EnsureDB()
    -- Use standalone SnuggiesDB when available; otherwise attach cleanly under WOWEngineDB
    local root
    if addonName == "Snuggies" or type(_G.SnuggiesDB) == "table" then
        if type(_G.SnuggiesDB) ~= "table" then
            _G.SnuggiesDB = {}
        end
        root = _G.SnuggiesDB
    elseif type(_G.WOWEngineDB) == "table" then
        if type(_G.WOWEngineDB.snuggies) ~= "table" then
            _G.WOWEngineDB.snuggies = {}
        end
        root = _G.WOWEngineDB.snuggies
    else
        if type(_G.SnuggiesDB) ~= "table" then
            _G.SnuggiesDB = {}
        end
        root = _G.SnuggiesDB
    end

    if type(root.settings) ~= "table" then root.settings = {} end
    local cfg = root.settings
    if cfg.hostEnabled == nil then cfg.hostEnabled = false end
    if cfg.autoArmOnBagCast == nil then cfg.autoArmOnBagCast = true end
    if cfg.autoInviteAllRequests == nil then cfg.autoInviteAllRequests = true end
    if cfg.useHumorousAskLines == nil then cfg.useHumorousAskLines = true end
    if cfg.thankYouToast == nil then cfg.thankYouToast = true end
    if cfg.useCheekyThankLines == nil then cfg.useCheekyThankLines = true end
    if cfg.smartBuffAskOnThanks == nil then cfg.smartBuffAskOnThanks = true end
    if cfg.cheekyLeaveMessage == nil then cfg.cheekyLeaveMessage = true end
    if cfg.redirectDerivatives == nil then cfg.redirectDerivatives = true end
    if cfg.refreshToasts == nil then cfg.refreshToasts = true end
    if cfg.hostSayButtonToast == nil then cfg.hostSayButtonToast = true end
    if cfg.turnoverToast == nil then cfg.turnoverToast = true end
    if cfg.channelSync == nil then cfg.channelSync = false end
    if cfg.theme ~= "wow" and cfg.theme ~= "default" then cfg.theme = "default" end
    if (cfg.settingsRev or 0) < 2 then
        if cfg.refreshWarnMins == nil or cfg.refreshWarnMins == 10 then
            cfg.refreshWarnMins = 60
        end
        cfg.settingsRev = 2
    end
    if type(cfg.refreshWarnMins) ~= "number" or cfg.refreshWarnMins < 1 then cfg.refreshWarnMins = 60 end

    if type(root.leaderboard) ~= "table" then root.leaderboard = {} end
    if type(root.leaderboard.Horde) ~= "table" then root.leaderboard.Horde = {} end
    if type(root.leaderboard.Alliance) ~= "table" then root.leaderboard.Alliance = {} end

    if type(root.stats) ~= "table" then root.stats = {} end
    if type(root.stats.daily) ~= "table" then root.stats.daily = {} end
    if type(root.stats.hourly) ~= "table" then root.stats.hourly = {} end
    if type(root.stats.totals) ~= "table" then
        root.stats.totals = {
            hosted = 0,
            invitesSent = 0,
            redirects = 0,
            buffRefreshes = 0,
            snuggiesJoined = 0,
        }
    end

    if type(root.toastPos) ~= "table" then
        root.toastPos = { point = "TOP", x = 0, y = -245 }
    elseif not root.toastPosCustom
        and (root.toastPos.point == "TOP" or root.toastPos.point == nil)
        and (root.toastPos.x == 0 or root.toastPos.x == nil)
        and root.toastPos.y == -135
    then
        -- Migrate legacy default TOP, 0, -135 (which overlapped WOWEngine Sleeping Bag Tracker) to TOP, 0, -245
        root.toastPos.point = "TOP"
        root.toastPos.x = 0
        root.toastPos.y = -245
    end

    self.db = root
    return root
end

function S:GetThemeSpec()
    local db = self:EnsureDB()
    local mode = db.settings.theme or "default"
    if self.wowEngineNS and self.wowEngineNS.Theme and self.wowEngineNS.Theme.GetMode then
        local ok, m = pcall(self.wowEngineNS.Theme.GetMode, self.wowEngineNS.Theme)
        if ok and (m == "wow" or m == "default") then
            mode = m
        end
    end
    return THEMES[mode] or THEMES.default
end

local BACKDROP_CACHE = {}

local function GetCachedBackdrop(spec, kind)
    local key = spec.id .. ":" .. (kind or "window")
    local bd = BACKDROP_CACHE[key]
    if not bd then
        local edgeSz = (kind == "panel") and 12 or spec.edgeSize
        local inset = (edgeSz >= 20) and 6 or 4
        bd = {
            bgFile = spec.bgFile,
            edgeFile = spec.edgeFile,
            tile = true,
            tileSize = (edgeSz >= 20) and 32 or 16,
            edgeSize = edgeSz,
            insets = { left = inset, right = inset, top = inset, bottom = inset },
        }
        BACKDROP_CACHE[key] = bd
    end
    return bd
end

function S:ApplyBackdrop(frame, kind, force)
    if not frame then return end
    local spec = self:GetThemeSpec()
    local kindKey = kind or "window"
    if (not force) and frame._snuggiesThemeId == spec.id and frame._snuggiesBackdropKind == kindKey then
        return
    end
    if type(frame.SetBackdrop) ~= "function" and type(Mixin) == "function" and type(BackdropTemplateMixin) == "table" then
        pcall(Mixin, frame, BackdropTemplateMixin)
    end
    if type(frame.SetBackdrop) ~= "function" then return end
    local bgCol = (kindKey == "panel") and spec.panelColor or spec.bgColor
    pcall(frame.SetBackdrop, frame, GetCachedBackdrop(spec, kindKey))
    if frame.SetBackdropColor then
        pcall(frame.SetBackdropColor, frame, bgCol[1], bgCol[2], bgCol[3], bgCol[4])
    end
    if frame.SetBackdropBorderColor then
        pcall(frame.SetBackdropBorderColor, frame, spec.borderColor[1], spec.borderColor[2], spec.borderColor[3], spec.borderColor[4])
    end
    frame._snuggiesThemeId = spec.id
    frame._snuggiesBackdropKind = kindKey
end

function S:AttachWOWEngine(weNS)
    if type(weNS) ~= "table" then return end
    self.wowEngineNS = weNS
    if weNS.Theme and type(weNS.Theme.listeners) == "table" then
        local already = false
        for _, fn in ipairs(weNS.Theme.listeners) do
            if fn == self._themeListener then
                already = true
                break
            end
        end
        if not already then
            self._themeListener = function()
                S:RefreshAllThemes()
            end
            table.insert(weNS.Theme.listeners, self._themeListener)
        end
    end
    self:RefreshAllThemes()
end

function S:RefreshAllThemes()
    if self.mainFrame then
        self:ApplyBackdrop(self.mainFrame, "window")
        local spec = self:GetThemeSpec()
        if self.mainFrame.headerBg then
            self.mainFrame.headerBg:SetColorTexture(spec.headerColor[1], spec.headerColor[2], spec.headerColor[3], spec.headerColor[4])
        end
        if self.mainFrame.titleText then
            self.mainFrame.titleText:SetTextColor(spec.titleColor[1], spec.titleColor[2], spec.titleColor[3], 1)
        end
        if self.mainFrame.contentBg then
            self:ApplyBackdrop(self.mainFrame.contentBg, "panel")
        end
        if self.mainFrame:IsShown() then
            self:RefreshMainUI()
        end
    end
    if self.toastFrame then
        self:ApplyBackdrop(self.toastFrame, "window")
    end
end

-- ============================================================
-- Blizzard State Guards (Combat, LFG, Instance, Party, Auras)
-- ============================================================

function S:IsInLFGOrQueue()
    if C_LFGList and C_LFGList.HasActiveEntryInfo then
        local ok, active = pcall(C_LFGList.HasActiveEntryInfo)
        if ok and active then return true end
    end
    if type(GetLFGMode) == "function" then
        local cats = { 1, 2, 3, 4 }
        for _, cat in ipairs(cats) do
            local ok, mode = pcall(GetLFGMode, cat)
            if ok and mode and mode ~= "" then
                return true
            end
        end
    end
    return false
end

function S:IsAutoPaused()
    if InCombatLockdown and InCombatLockdown() then
        return true, "in combat"
    end
    if IsInInstance then
        local ok, inInst = pcall(IsInInstance)
        if ok and inInst then
            return true, "in instance"
        end
    end
    if UnitIsAFK then
        local ok, afk = pcall(UnitIsAFK, "player")
        if ok and afk then return true, "AFK" end
    end
    if UnitIsDND then
        local ok, dnd = pcall(UnitIsDND, "player")
        if ok and dnd then return true, "DND" end
    end
    if self:IsInLFGOrQueue() then
        return true, "searching for group (LFG)"
    end
    return false, nil
end

function S:HasOpenPartySlot()
    if IsInRaid and IsInRaid() then
        return false
    end
    local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    if count == 0 then
        return true
    end
    if count >= 5 then
        return false
    end
    if UnitIsGroupLeader and not UnitIsGroupLeader("player") then
        return false
    end
    return true
end

function S:HasSleepingBagInBags()
    local count = 0
    if C_Item and C_Item.GetItemCount then
        local okId, cId = pcall(C_Item.GetItemCount, 211527)
        if okId and type(cId) == "number" and cId > 0 then count = cId end
        if count == 0 then
            local ok, c = pcall(C_Item.GetItemCount, "Cozy Sleeping Bag")
            if ok and type(c) == "number" then count = c end
        end
    elseif type(GetItemCount) == "function" then
        local okId, cId = pcall(GetItemCount, 211527)
        if okId and type(cId) == "number" and cId > 0 then count = cId end
        if count == 0 then
            local ok, c = pcall(GetItemCount, "Cozy Sleeping Bag")
            if ok and type(c) == "number" then count = c end
        end
    end
    if count > 0 then return true end

    -- Bridge with WOWEngine FU-048 Sleeping Bag ownership tracker if present
    if self.wowEngineNS and type(self.wowEngineNS.GetSleepingBagDB) == "function" then
        local ok, sbdb = pcall(self.wowEngineNS.GetSleepingBagDB, self.wowEngineNS)
        if ok and type(sbdb) == "table" then
            local _, name = GetPlayerKey()
            local rec = sbdb[name]
            if type(rec) == "table" and rec.owned then
                return true
            end
        end
    end
    return false
end

function S:IsHostActive()
    local db = self:EnsureDB()
    if not db.settings.hostEnabled then
        return false
    end
    local paused = self:IsAutoPaused()
    if paused then
        return false
    end
    if not self:HasOpenPartySlot() then
        return false
    end
    -- Host must either have bag actively down OR own a Cozy Sleeping Bag in bags
    if time() <= (self.bagDownUntil or 0) then
        return true
    end
    if self:HasSleepingBagInBags() then
        return true
    end
    return false
end

-- Known WoW: Forever (1.60.1) / Classic Cozy Sleeping Bag (Item 211527) spell IDs
local SLEEPING_BAG_ITEM_ID = 211527

local SLEEPING_BAG_BUFF_SPELL_IDS = {
    [429959] = true, -- Well-Rested (+1%..+3% XP stacking buff)
    [439879] = true, -- Cozy Sleeping Bag / Well-Rested (alt)
    [439880] = true,
    [439881] = true,
}

local SLEEPING_BAG_AURA_SPELL_IDS = {
    [429960] = true, -- Well-Rested Tracking Aura (actively inside sleeping bag)
}

local SLEEPING_BAG_CAST_SPELL_IDS = {
    [429958] = true, -- Cozy Sleeping Bag cast/family
    [429961] = true, -- Unroll Bag (Item 211527 Use spell)
    [439879] = true,
    [439880] = true,
    [439881] = true,
}

function S:GetSleepingBagItemSpell()
    if self._cachedBagSpellID or self._cachedBagSpellName then
        return self._cachedBagSpellName, self._cachedBagSpellID
    end
    local sName, sID
    if C_Item and C_Item.GetItemSpell then
        local ok, n, id = pcall(C_Item.GetItemSpell, SLEEPING_BAG_ITEM_ID)
        if ok then sName, sID = n, id end
    elseif type(GetItemSpell) == "function" then
        local ok, n, id = pcall(GetItemSpell, SLEEPING_BAG_ITEM_ID)
        if ok then sName, sID = n, id end
    end
    if type(sName) == "string" and sName ~= "" then
        self._cachedBagSpellName = string.lower(sName)
    end
    if type(sID) == "number" and sID > 0 then
        self._cachedBagSpellID = sID
    end
    return self._cachedBagSpellName, self._cachedBagSpellID
end

function S:IsSleepingBagCastSpell(spellID, spellName)
    if spellID and SLEEPING_BAG_CAST_SPELL_IDS[spellID] then
        return true
    end
    local cachedName, cachedID = self:GetSleepingBagItemSpell()
    if spellID and cachedID and spellID == cachedID then
        return true
    end
    local low = string.lower(spellName or "")
    if low ~= "" then
        if cachedName and cachedName ~= "" and low == cachedName then
            return true
        end
        if low:find("sleeping bag", 1, true)
            or low:find("unroll bag", 1, true)
            or low:find("unfurl", 1, true)
            or low:find("cozy sleeping", 1, true)
        then
            return true
        end
    end
    return false
end

function S:CheckSleepingBagCooldown()
    local start, duration, enable
    if C_Container and C_Container.GetItemCooldown then
        local ok, s, d, e = pcall(C_Container.GetItemCooldown, SLEEPING_BAG_ITEM_ID)
        if ok then start, duration, enable = s, d, e end
    elseif type(GetItemCooldown) == "function" then
        local ok, s, d, e = pcall(GetItemCooldown, SLEEPING_BAG_ITEM_ID)
        if ok then start, duration, enable = s, d, e end
    end
    if not start or start <= 0 or not duration or duration < 10 then
        return
    end
    if enable ~= nil and enable == 0 then
        return
    end
    local now = (GetTime and GetTime()) or 0
    -- Only trigger when the Cozy Sleeping Bag cooldown JUST started (within last 3 seconds)
    if math.abs(start - (self._lastBagCooldownStart or 0)) > 1 and (now - start) >= -0.5 and (now - start) <= 3 then
        self._lastBagCooldownStart = start
        self:OnSleepingBagPlaced()
    end
end

function S:GetPartyLeaderName()
    if not (IsInGroup and IsInGroup()) then return nil end
    if UnitIsGroupLeader and UnitIsGroupLeader("player") then
        local key = GetPlayerKey()
        return key
    end
    for i = 1, 4 do
        local unit = "party" .. i
        if UnitExists and UnitExists(unit) and UnitIsGroupLeader and UnitIsGroupLeader(unit) then
            local name, realm = UnitName(unit)
            if name and name ~= "" then
                if realm and realm ~= "" then
                    return name .. "-" .. realm, name
                end
                return name, name
            end
        end
    end
    return nil
end

function S:HasPartyRoom()
    if IsInRaid and IsInRaid() then return false end
    local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    return count < 5
end

function S:GetAuraTooltipText(unit, index, auraInstanceID)
    if C_TooltipInfo and C_TooltipInfo.GetUnitBuffByAuraInstanceID and auraInstanceID then
        local ok, info = pcall(C_TooltipInfo.GetUnitBuffByAuraInstanceID, unit, auraInstanceID)
        if ok and type(info) == "table" and type(info.lines) == "table" then
            local parts = {}
            for li = 1, math_min(4, #info.lines) do
                local line = info.lines[li]
                if type(line) == "table" and type(line.leftText) == "string" and line.leftText ~= "" then
                    tinsert(parts, line.leftText)
                end
            end
            if #parts > 0 then
                return str_lower(table.concat(parts, " "))
            end
        end
    end

    if type(CreateFrame) ~= "function" or not WorldFrame then
        return ""
    end
    local tip = self._buffScanTip
    if not tip then
        local ok, created = pcall(CreateFrame, "GameTooltip", "SnuggiesBuffScanTip", nil, "GameTooltipTemplate")
        if ok and created then
            tip = created
            self._buffScanTip = tip
        else
            return ""
        end
    end
    pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE")
    pcall(tip.ClearLines, tip)
    local okSet = pcall(tip.SetUnitBuff, tip, unit, index)
    if not okSet then return "" end
    local parts = {}
    for li = 1, 4 do
        local fs = _G["SnuggiesBuffScanTipTextLeft" .. li]
        if fs and fs.GetText then
            local okTxt, txt = pcall(fs.GetText, fs)
            if okTxt and type(txt) == "string" and txt ~= "" then
                tinsert(parts, txt)
            end
        end
    end
    if #parts > 0 then
        return str_lower(table.concat(parts, " "))
    end
    return ""
end

local function ExtractPercentFromText(text)
    if type(text) ~= "string" or text == "" then return 0 end
    -- Prefer a percentage explicitly tied to XP / experience / rested wording
    local pct = text:match("(%d+)%%[^%.]-experience")
        or text:match("experience[^%.]-(%d+)%%")
        or text:match("(%d+)%%[^%.]-xp")
        or text:match("xp[^%.]-(%d+)%%")
        or text:match("(%d+)%%[^%.]-rested")
        or text:match("rested[^%.]-(%d+)%%")
        or text:match("(%d+)%%")
    return tonumber(pct) or 0
end

function S:ScanUnitBuffs(unit)
    local hasCampfire = false
    local hasTent = false
    local tentXPPercent = 0
    local tentName = nil
    local bagStacks = 0
    local bagRemaining = 0
    local inSleepingBag = false
    local hasBonusXP = false
    local now = (GetTime and GetTime()) or 0
    local getAuraByIdx = (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) or nil
    local unitBuffFn = (not getAuraByIdx and type(UnitBuff) == "function") and UnitBuff or nil

    local rawGroupCount = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    local isRaid = (IsInRaid and IsInRaid()) and true or false
    local partySize = (rawGroupCount == 0) and 1 or rawGroupCount
    local openSlots = isRaid and 0 or math_max(0, 5 - partySize)

    local info = self._buffInfoCache
    if type(info) ~= "table" then
        info = {}
        self._buffInfoCache = info
    end

    if not getAuraByIdx and not unitBuffFn then
        info.hasCampfire = false
        info.hasTent = false
        info.tentXPPercent = 0
        info.tentName = nil
        info.bagStacks = 0
        info.bagRemaining = 0
        info.inSleepingBag = false
        info.hasSleepingBag = false
        info.hasBonusXP = false
        info.partySize = partySize
        info.openSlots = openSlots
        return false, 0, 0, false, false, info
    end

    for i = 1, 40 do
        local name, applications, expirationTime, spellID, auraInstanceID, auraPoints
        if getAuraByIdx then
            local ok, aura = pcall(getAuraByIdx, unit, i, "HELPFUL")
            if not ok or not aura then break end
            name = aura.name
            applications = aura.applications or 0
            expirationTime = aura.expirationTime or 0
            spellID = aura.spellId
            auraInstanceID = aura.auraInstanceID
            auraPoints = aura.points
        else
            local ok, bName, _, bCount, _, _, bExp, _, _, _, bSpellID = pcall(unitBuffFn, unit, i)
            if not ok or not bName then break end
            name = bName
            applications = bCount or 0
            expirationTime = bExp or 0
            spellID = bSpellID
        end

        if type(name) == "string" then
            local low = str_lower(name)
            if str_find(low, "-", 1, true) or str_find(low, "_", 1, true) then
                low = str_gsub(low, "[%-_]+", " ")
            end
            local isBagBuffSpell = spellID and SLEEPING_BAG_BUFF_SPELL_IDS[spellID] or false
            local isBagTrackAura = spellID and SLEEPING_BAG_AURA_SPELL_IDS[spellID] or false

            if str_find(low, "cozy fire", 1, true) or str_find(low, "campfire", 1, true) or str_find(low, "camp fire", 1, true) then
                hasCampfire = true
            end

            -- Tent XP% detection via safe name + hidden scan-tooltip text (zero hardcoded unverified spell IDs)
            local nameLooksTent = str_find(low, "tent", 1, true)
                or str_find(low, "canopy", 1, true)
                or str_find(low, "sheltered", 1, true)
                or str_find(low, "shelter", 1, true)
            local nameLooksCozyOrXP = nameLooksTent
                or str_find(low, "camp", 1, true)
                or str_find(low, "rested", 1, true)
                or str_find(low, "experience", 1, true)
                or str_find(low, "xp", 1, true)
                or str_find(low, "cozy", 1, true)

            if nameLooksTent then
                hasTent = true
                tentName = tentName or name
                local pct = ExtractPercentFromText(low)
                if pct == 0 then
                    local tipText = self:GetAuraTooltipText(unit, i, auraInstanceID)
                    pct = ExtractPercentFromText(tipText)
                end
                if pct == 0 and type(auraPoints) == "table" then
                    for pi = 1, #auraPoints do
                        local pv = tonumber(auraPoints[pi])
                        if pv and pv > 0 and pv <= 500 then
                            pct = math_floor(pv + 0.5)
                            break
                        end
                    end
                end
                if pct > tentXPPercent then
                    tentXPPercent = pct
                end
            elseif nameLooksCozyOrXP and (not isBagBuffSpell) and (not isBagTrackAura) then
                local tipText = self:GetAuraTooltipText(unit, i, auraInstanceID)
                if tipText ~= "" and str_find(tipText, "tent", 1, true) then
                    hasTent = true
                    tentName = tentName or name
                    local pct = ExtractPercentFromText(tipText)
                    if pct > tentXPPercent then
                        tentXPPercent = pct
                    end
                end
            end

            if isBagTrackAura or str_find(low, "sleeping bag", 1, true) or str_find(low, "cozy sleeping", 1, true) then
                inSleepingBag = true
            end
            if str_find(low, "bonus experience", 1, true) or str_find(low, "bonus xp", 1, true) or str_find(low, "student fodder", 1, true) or str_find(low, "discoverer", 1, true) then
                hasBonusXP = true
            end
            if (not isBagTrackAura) and (isBagBuffSpell or str_find(low, "well rested", 1, true) or str_find(low, "sleeping bag", 1, true) or str_find(low, "cozy sleeping", 1, true)) then
                local st = tonumber(applications) or 0
                if st < 1 then st = 1 end
                local rem = (expirationTime and expirationTime > now) and (expirationTime - now) or 0
                if st > bagStacks or (st == bagStacks and rem > bagRemaining) then
                    bagStacks = st
                    bagRemaining = rem
                end
            end
        end
    end

    local nearCamp = hasCampfire or hasTent
    info.hasCampfire = hasCampfire
    info.hasTent = hasTent
    info.tentXPPercent = tentXPPercent
    info.tentName = tentName
    info.bagStacks = bagStacks
    info.bagRemaining = bagRemaining
    info.inSleepingBag = inSleepingBag
    info.hasSleepingBag = (bagStacks > 0) or inSleepingBag
    info.hasBonusXP = hasBonusXP
    info.partySize = partySize
    info.openSlots = openSlots

    return nearCamp, bagStacks, bagRemaining, inSleepingBag, hasBonusXP, info
end

-- ============================================================
-- Leaderboard, Ranks, Stats & Peer Addon-Comm Sync
-- ============================================================

function S:GetRankTitle(score)
    score = tonumber(score) or 0
    if score >= 100 then
        return "Supreme Snuggle Lord"
    elseif score >= 40 then
        return "Master of Warmth"
    elseif score >= 15 then
        return "Campfire Cuddler"
    elseif score >= 5 then
        return "Blanket Squire"
    end
    return "Chilly Initiate"
end

function S:GetOrCreateLeaderEntry(faction, playerKey, displayName, realm)
    local db = self:EnsureDB()
    if faction ~= "Horde" and faction ~= "Alliance" then
        faction = GetPlayerFaction()
    end
    if faction ~= "Horde" and faction ~= "Alliance" then
        faction = "Horde"
    end
    local bucket = db.leaderboard[faction]
    local entry = bucket[playerKey]
    if type(entry) ~= "table" then
        entry = {
            key = playerKey,
            name = displayName or StripRealm(playerKey),
            realm = realm or "Forever",
            faction = faction,
            hosted = 0,
            invitesSent = 0,
            redirects = 0,
            buffRefreshes = 0,
            lastSeen = time(),
        }
        bucket[playerKey] = entry
    else
        entry.lastSeen = time()
    end
    return entry
end

function S:RecordStat(statType, amount)
    amount = tonumber(amount) or 1
    local db = self:EnsureDB()
    local playerKey, displayName, realm = GetPlayerKey()
    local faction = GetPlayerFaction()
    local entry = self:GetOrCreateLeaderEntry(faction, playerKey, displayName, realm)

    if statType == "invite" then
        entry.invitesSent = (entry.invitesSent or 0) + amount
        entry.hosted = (entry.hosted or 0) + amount
        db.stats.totals.invitesSent = (db.stats.totals.invitesSent or 0) + amount
        db.stats.totals.hosted = (db.stats.totals.hosted or 0) + amount
    elseif statType == "redirect" then
        entry.redirects = (entry.redirects or 0) + amount
        db.stats.totals.redirects = (db.stats.totals.redirects or 0) + amount
    elseif statType == "refresh" then
        entry.buffRefreshes = (entry.buffRefreshes or 0) + amount
        db.stats.totals.buffRefreshes = (db.stats.totals.buffRefreshes or 0) + amount
    elseif statType == "joined" then
        db.stats.totals.snuggiesJoined = (db.stats.totals.snuggiesJoined or 0) + amount
    end

    local today = GetTodayKey()
    db.stats.daily[today] = (db.stats.daily[today] or 0) + amount
    local hr = tostring(GetCurrentHour())
    db.stats.hourly[hr] = (db.stats.hourly[hr] or 0) + amount

    self:BroadcastSelfStats()
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
end

function S:SendAddonMsg(payload, channel, target)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    pcall(C_ChatInfo.SendAddonMessage, self.PREFIX, payload, channel, target)
end

function S:BroadcastSelfStats(whisperTarget)
    local db = self:EnsureDB()
    local playerKey, displayName, realm = GetPlayerKey()
    local faction = GetPlayerFaction()
    if faction ~= "Horde" and faction ~= "Alliance" then return end
    local entry = self:GetOrCreateLeaderEntry(faction, playerKey, displayName, realm)
    local payload = string.format(
        "STAT|%s|%s|%s|%d|%d|%d|%d",
        faction,
        displayName,
        realm,
        tonumber(entry.hosted) or 0,
        tonumber(entry.invitesSent) or 0,
        tonumber(entry.redirects) or 0,
        tonumber(entry.buffRefreshes) or 0
    )
    if whisperTarget then
        self:SendAddonMsg(payload, "WHISPER", whisperTarget)
        return
    end
    if IsInGroup and IsInGroup() then
        self:SendAddonMsg(payload, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
    end
    if IsInGuild and IsInGuild() then
        self:SendAddonMsg(payload, "GUILD")
    end
    if db.settings.channelSync and type(GetChannelName) == "function" then
        local ok, chId = pcall(GetChannelName, self.CHANNEL_NAME)
        if ok and chId and chId > 0 then
            self:SendAddonMsg(payload, "CHANNEL", chId)
        end
    end
end

function S:BroadcastClaim(targetShort)
    local db = self:EnsureDB()
    local payload = "CLAIM|" .. string.lower(targetShort or "")
    if IsInGroup and IsInGroup() then
        self:SendAddonMsg(payload, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
    end
    if IsInGuild and IsInGuild() then
        self:SendAddonMsg(payload, "GUILD")
    end
    if db.settings.channelSync and type(GetChannelName) == "function" then
        local ok, chId = pcall(GetChannelName, self.CHANNEL_NAME)
        if ok and chId and chId > 0 then
            self:SendAddonMsg(payload, "CHANNEL", chId)
        end
    end
end

function S:HandleAddonMessage(prefix, message, channel, sender)
    if prefix ~= self.PREFIX or type(message) ~= "string" then return end
    local _, myName = GetPlayerKey()
    if StripRealm(sender or "") == myName then return end

    local kind, a, b, c, d, e, f, g = strsplit("|", message)
    if kind == "STAT" then
        local faction = a
        local dispName = b
        local realm = c or "Forever"
        if (faction == "Horde" or faction == "Alliance") and dispName and dispName ~= "" then
            local key = dispName .. "-" .. realm
            local entry = self:GetOrCreateLeaderEntry(faction, key, dispName, realm)
            entry.hosted = math.max(tonumber(entry.hosted) or 0, tonumber(d) or 0)
            entry.invitesSent = math.max(tonumber(entry.invitesSent) or 0, tonumber(e) or 0)
            entry.redirects = math.max(tonumber(entry.redirects) or 0, tonumber(f) or 0)
            entry.buffRefreshes = math.max(tonumber(entry.buffRefreshes) or 0, tonumber(g) or 0)
            entry.lastSeen = time()
            if self.mainFrame and self.mainFrame:IsShown() then
                self:RefreshMainUI()
            end
        end
    elseif kind == "CLAIM" and a and a ~= "" then
        self.claimedRequests[string.lower(a)] = time() + self.CLAIM_WINDOW
    elseif kind == "SUGGEST" and a and a ~= "" then
        local targetFull = a
        local targetShort = (b and b ~= "") and b or StripRealm(targetFull)
        local suggesterShort = StripRealm(sender or "Party member")
        if UnitIsGroupLeader and UnitIsGroupLeader("player") and self:HasPartyRoom() and not self:IsAutoPaused() then
            if self:IsHostActive() then
                self:InvitePlayerForSnuggies(targetFull, targetShort)
            else
                self:ShowToast(
                    "|cff00ff00Snuggies Invite Suggested!|r",
                    suggesterShort .. " suggested inviting " .. targetShort .. " for Snuggies!",
                    "Invite " .. string.sub(targetShort, 1, 16),
                    function()
                        S:InvitePlayerForSnuggies(targetFull, targetShort, true)
                    end,
                    "Dismiss",
                    function() end
                )
            end
        end
    elseif kind == "PING" then
        self:BroadcastSelfStats(sender)
    end
end

function S:GetSortedLeaders(scope)
    local db = self:EnsureDB()
    local list = {}
    local function addBucket(bucket, fac)
        for _, entry in pairs(bucket) do
            if type(entry) == "table" then
                local score = (tonumber(entry.hosted) or 0) + (tonumber(entry.invitesSent) or 0)
                table.insert(list, {
                    name = entry.name or StripRealm(entry.key or "?"),
                    realm = entry.realm or "Forever",
                    faction = fac,
                    hosted = tonumber(entry.hosted) or 0,
                    invitesSent = tonumber(entry.invitesSent) or 0,
                    redirects = tonumber(entry.redirects) or 0,
                    buffRefreshes = tonumber(entry.buffRefreshes) or 0,
                    score = score,
                    lastSeen = tonumber(entry.lastSeen) or 0,
                })
            end
        end
    end

    if scope == "Horde" then
        addBucket(db.leaderboard.Horde, "Horde")
    elseif scope == "Alliance" then
        addBucket(db.leaderboard.Alliance, "Alliance")
    else
        addBucket(db.leaderboard.Horde, "Horde")
        addBucket(db.leaderboard.Alliance, "Alliance")
    end

    table.sort(list, function(x, y)
        if x.score ~= y.score then return x.score > y.score end
        if x.hosted ~= y.hosted then return x.hosted > y.hosted end
        return tostring(x.name) < tostring(y.name)
    end)
    return list
end

-- ============================================================
-- Humorous Toast Frame (Hardware-Click Compliant /s & Actions)
-- ============================================================

function S:PositionToastFrame(f)
    if not f or (InCombatLockdown and InCombatLockdown()) then return end
    local db = self:EnsureDB()
    f:ClearAllPoints()
    if not db.toastPosCustom then
        local sb = _G.WOWEngineSleepingBagFrame
            or (self.wowEngineNS and self.wowEngineNS.WaveTracker and self.wowEngineNS.WaveTracker.sleepingBagFrame)
        if sb and sb.IsShown and sb:IsShown() then
            local sbBottom = sb.GetBottom and sb:GetBottom()
            if sbBottom and sbBottom < 130 then
                f:SetPoint("BOTTOM", sb, "TOP", 0, 12)
            else
                f:SetPoint("TOP", sb, "BOTTOM", 0, -12)
            end
            return
        end
        f:SetPoint(db.toastPos.point or "TOP", UIParent, db.toastPos.point or "TOP", db.toastPos.x or 0, db.toastPos.y or -245)
        return
    end
    f:SetPoint(db.toastPos.point or "TOP", UIParent, db.toastPos.point or "TOP", db.toastPos.x or 0, db.toastPos.y or -245)
end

function S:EnsureToastFrame()
    if self.toastFrame then return self.toastFrame end
    local db = self:EnsureDB()
    local f = CreateFrame("Frame", "SnuggiesToastFrame", UIParent, "BackdropTemplate")
    f:SetSize(380, 108)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(80)
    if f.SetToplevel then f:SetToplevel(true) end
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        local p, _, _, x, y = selfFrame:GetPoint(1)
        db.toastPos.point = p or "TOP"
        db.toastPos.x = math.floor((x or 0) + 0.5)
        db.toastPos.y = math.floor((y or -245) + 0.5)
        db.toastPosCustom = true
    end)
    self:PositionToastFrame(f)

    self:ApplyBackdrop(f, "window")

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -10)
    title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, -10)
    title:SetJustifyH("LEFT")
    title:SetText("|cfff5a623Snuggies Camp Alert|r")
    f.titleText = title

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -28)
    body:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -28)
    body:SetHeight(38)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    body:SetWordWrap(true)
    f.bodyText = body

    local primaryBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    primaryBtn:SetSize(210, 24)
    primaryBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 12)
    f.primaryBtn = primaryBtn

    -- SecureActionButtonTemplate for open-world /say (100% Blizzard hardware-event compliant, zero ADDON_ACTION_BLOCKED)
    -- Register both AnyDown & AnyUp + useOnKeyDown=false and NEVER call SetScript("OnClick", ...) on this button.
    -- FU-062 + FU-069: Keep the toast open after clicking /s with "(Sent #N)" feedback, and rotate to the next
    -- non-repeating WoW: Forever humorous ask line out of combat so every click stays fresh.
    local securePrimaryBtn = CreateFrame("Button", "SnuggiesToastSecureBtn", f, "SecureActionButtonTemplate, UIPanelButtonTemplate")
    securePrimaryBtn:SetSize(210, 24)
    securePrimaryBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 12)
    securePrimaryBtn:RegisterForClicks("AnyDown", "AnyUp")
    securePrimaryBtn:SetAttribute("useOnKeyDown", false)
    securePrimaryBtn:SetAttribute("type", "macro")
    securePrimaryBtn:SetAttribute("type1", "macro")
    securePrimaryBtn:HookScript("PostClick", function(btn, _, down)
        if not down and f and f.titleText then
            f._sayClicks = (f._sayClicks or 0) + 1
            local baseTitle = f._baseTitle or "|cfff5a623Snuggies Alert|r"
            f.titleText:SetText(baseTitle .. " |cff10b981(Sent #" .. f._sayClicks .. ")|r")
            if f._rotateAskLine then
                S._lastAskClickedAt = time()
                if not (InCombatLockdown and InCombatLockdown()) then
                    local nextMacro = S:GetAskMacroText()
                    btn:SetAttribute("macrotext", nextMacro)
                    btn:SetAttribute("macrotext1", nextMacro)
                end
            elseif f._rotateThankLine then
                if not (InCombatLockdown and InCombatLockdown()) then
                    local nextMacro = S:GetThankYouMacroText()
                    btn:SetAttribute("macrotext", nextMacro)
                    btn:SetAttribute("macrotext1", nextMacro)
                end
            elseif f._leaveAfterSay then
                S._justLeftViaSnuggiesAt = time()
                if not (InCombatLockdown and InCombatLockdown()) then
                    f:Hide()
                end
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.05, function()
                        S:PerformLeaveParty()
                    end)
                else
                    S:PerformLeaveParty()
                end
            elseif f._hideAfterSay then
                if not (InCombatLockdown and InCombatLockdown()) then
                    f:Hide()
                end
            end
        end
    end)
    securePrimaryBtn:Hide()
    f.securePrimaryBtn = securePrimaryBtn

    local secondaryBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    secondaryBtn:SetSize(124, 24)
    secondaryBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)
    f.secondaryBtn = secondaryBtn

    f:Hide()
    self.toastFrame = f
    return f
end

function S:HideToastIfKind(kind)
    if self.toastFrame and self.toastFrame.IsShown and self.toastFrame:IsShown() then
        if (not kind) or (self._toastKind == kind) then
            if not (InCombatLockdown and InCombatLockdown()) then
                self.toastFrame:Hide()
            end
        end
    end
end

function S:ShowToast(titleText, bodyText, primaryLabel, primaryAction, secondaryLabel, secondaryFn, toastOpts)
    if InCombatLockdown and InCombatLockdown() then return end
    local f = self:EnsureToastFrame()
    self:ApplyBackdrop(f, "window")
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(80)
    self:PositionToastFrame(f)
    if f.Raise then f:Raise() end
    f._baseTitle = titleText or "|cfff5a623Snuggies Alert|r"
    f._sayClicks = 0
    if type(toastOpts) == "table" then
        f._rotateAskLine = toastOpts.rotateAskLine and true or false
        f._rotateThankLine = toastOpts.rotateThankLine and true or false
        f._leaveAfterSay = toastOpts.leaveAfterSay and true or false
        f._hideAfterSay = toastOpts.hideAfterSay and true or false
    else
        f._rotateAskLine = toastOpts and true or false
        f._rotateThankLine = false
        f._leaveAfterSay = false
        f._hideAfterSay = false
    end
    f.titleText:SetText(f._baseTitle)
    f.bodyText:SetText(bodyText or "")

    if type(primaryAction) == "string" and primaryAction ~= "" then
        f.primaryBtn:Hide()
        f.securePrimaryBtn:SetText(primaryLabel or "OK")
        f.securePrimaryBtn:SetAttribute("useOnKeyDown", false)
        f.securePrimaryBtn:SetAttribute("type", "macro")
        f.securePrimaryBtn:SetAttribute("type1", "macro")
        f.securePrimaryBtn:SetAttribute("macrotext", primaryAction)
        f.securePrimaryBtn:SetAttribute("macrotext1", primaryAction)
        f.securePrimaryBtn:Show()
    else
        f.securePrimaryBtn:Hide()
        f.primaryBtn:SetText(primaryLabel or "OK")
        f.primaryBtn:SetScript("OnClick", function()
            if not (InCombatLockdown and InCombatLockdown()) then
                f:Hide()
            end
            if type(primaryAction) == "function" then
                pcall(primaryAction)
            end
        end)
        f.primaryBtn:Show()
    end

    f.secondaryBtn:SetText(secondaryLabel or "Snooze 15m")
    f.secondaryBtn:SetScript("OnClick", function()
        if not (InCombatLockdown and InCombatLockdown()) then
            f:Hide()
        end
        if type(secondaryFn) == "function" then
            pcall(secondaryFn)
        else
            S.snoozeUntil = time() + 900
            S:Print("Snuggies alerts snoozed for 15 minutes.")
        end
    end)

    f:Show()
end

function S:ShowRefreshToast(forceDemo, remainingSecs)
    local db = self:EnsureDB()
    if not forceDemo then
        if not db.settings.refreshToasts then return end
        if time() < (self.snoozeUntil or 0) then return end
        if (time() - (self.lastToastAt or 0)) < self.TOAST_COOLDOWN then return end
        if self:IsAutoPaused() then return end
    end
    self.lastToastAt = time()
    self._toastKind = "refresh"
    local line = HUMOROUS_TOASTS[math_random(1, #HUMOROUS_TOASTS)]
    if type(remainingSecs) == "number" and remainingSecs > 0 then
        local minsLeft = math_max(1, math_ceil(remainingSecs / 60))
        line = str_format("Only %dm left on your 3/3 Well-Rested buff (no Bonus XP)! %s", minsLeft, line)
    end
    self:ShowToast(
        "|cfff5a623Snuggies Refresh Check!|r",
        line,
        "Ask for Snuggies (/s)",
        self:GetAskMacroText(),
        "Snooze 15m",
        function()
            S.snoozeUntil = time() + 900
            S:Print("Snuggies refresh toasts snoozed for 15 minutes.")
        end,
        true
    )
end

function S:ShowHostInviteToast(forceShow)
    if InCombatLockdown and InCombatLockdown() then return end
    local db = self:EnsureDB()
    if not self:HasOpenPartySlot() then return end
    if not forceShow then
        if not db.settings.refreshToasts then return end
        if time() < (self.snoozeUntil or 0) then return end
        if (time() - (self.lastToastAt or 0)) < self.TOAST_COOLDOWN then return end
        if self:IsAutoPaused() then return end
    else
        -- Even when forced by placing a Cozy Sleeping Bag, respect combat/instance/LFG safety
        local paused = self:IsAutoPaused()
        if paused then return end
    end

    self.lastToastAt = time()
    self._toastKind = "host"
    local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    local partySize = (count == 0) and 1 or count
    local bodyMsg = db.settings.hostEnabled
        and "Your Cozy Sleeping Bag is down & Host Mode is ON! Shout in /s to invite nearby campers for Snuggies."
        or "Your Cozy Sleeping Bag is down! Shout in /s to invite nearby campers, or click Host Mode ON."

    self:ShowToast(
        "|cff00ff00Cozy Sleeping Bag Down! (" .. partySize .. "/5)|r",
        bodyMsg,
        "Invite for Snuggies (/s)",
        "/say Join me for some snuggies!!!",
        db.settings.hostEnabled and "Dismiss" or "Host Mode ON",
        function()
            if not db.settings.hostEnabled then
                S:ToggleHostMode(true)
            end
        end
    )
end

function S:OnSleepingBagPlaced()
    local now = time()
    if (now - (self._lastBagPlacedAt or 0)) < 10 then
        return
    end
    self._lastBagPlacedAt = now

    local db = self:EnsureDB()
    if db.settings.autoArmOnBagCast then
        self:ArmBagDown(5)
        return
    end

    self.bagDownUntil = now + (5 * 60)
    if self:HasOpenPartySlot() then
        self:ShowHostInviteToast(true)
    elseif IsInGroup and IsInGroup() and self:HasPartyRoom() then
        self:Print("Cozy Sleeping Bag down! You're not party leader, so Snuggies will offer 1-click Suggest Invite for nearby campers.")
    end
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
end

function S:ShowThankYouToast(forceDemo)
    if InCombatLockdown and InCombatLockdown() then return end
    local db = self:EnsureDB()
    if not forceDemo then
        if db.settings.thankYouToast == false then return end
        if self:IsAutoPaused() then return end
    end

    local _, _, _, _, _, buffInfo = self:ScanUnitBuffs("player")
    local thankMsg = self:GetThankYouMessage(buffInfo)
    local smartSummary = self:BuildSmartBuffSuffix(buffInfo)
    local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())

    local bodyLine
    if db.settings.smartBuffAskOnThanks ~= false and smartSummary ~= "" then
        bodyLine = smartSummary .. " Click below for 1 of 100 cheeky thank-you lines!"
    else
        bodyLine = "Welcome to the Snuggies camp! Click below to send a cheeky thank-you in /s."
    end

    self._toastKind = "thanks"
    self:ShowToast(
        "|cff10b981Joined Snuggies Party!|r",
        bodyLine,
        "Say Thanks (/s)",
        "/say " .. thankMsg,
        inParty and "Thanks in /p" or "Dismiss",
        function()
            if inParty and type(SendChatMessage) == "function" then
                pcall(SendChatMessage, thankMsg, "PARTY")
            end
        end,
        { rotateThankLine = true }
    )
end

function S:ShowLeavePartyToast(fromTurnover)
    if InCombatLockdown and InCombatLockdown() then return end
    local db = self:EnsureDB()
    local title = fromTurnover and "|cff10b9813/3 Snuggies Stacks Reached!|r" or "|cfff5a623Leaving Snuggies Party?|r"
    local body = fromTurnover
        and "You're maximally cozy (3/3 stacks)! Wave a cheeky goodbye in /s and free up a camp spot?"
        or "Ready to roll out of the cuddle puddle? Click below to send a cheeky farewell in /s and leave party!"

    self._toastKind = "turnover"
    if db.settings.cheekyLeaveMessage ~= false then
        self:ShowToast(
            title,
            body,
            "Wave Bye & Leave (/s)",
            self:GetLeaveMacroText(),
            "Stay Cozy",
            function() end,
            { leaveAfterSay = true }
        )
    else
        self:ShowToast(
            title,
            "You're maximally cozy (3/3 stacks)! Ready to free up a camp spot for the next adventurer?",
            "Leave Party",
            function()
                S:PerformLeaveParty()
            end,
            "Stay Cozy",
            function() end
        )
    end
end

function S:ShowFarewellToast(forceDemo)
    if InCombatLockdown and InCombatLockdown() then return end
    local db = self:EnsureDB()
    if not forceDemo then
        if db.settings.cheekyLeaveMessage == false then return end
        if self:IsAutoPaused() then return end
    end
    self._toastKind = "farewell"
    self:ShowToast(
        "|cfff5a623Snuggies Farewell!|r",
        "Left the Snuggies camp! Click below to drop a cheeky goodbye in /s (100% hardware-safe, zero taint).",
        "Say Goodbye (/s)",
        self:GetLeaveMacroText(),
        "Dismiss",
        function() end,
        { hideAfterSay = true }
    )
end

function S:SayThankYouForSnuggies()
    local inInst = false
    if IsInInstance then
        local ok, res = pcall(IsInInstance)
        if ok and res then inInst = true end
    end
    if inInst and type(SendChatMessage) == "function" then
        pcall(SendChatMessage, self:GetThankYouMessage(), "SAY")
        return
    end
    self:ShowThankYouToast(true)
    self:Print("Click |cff10b981'Say Thanks (/s)'|r on the toast (100 cheeky lines + live Campfire/Bag/Tent XP% buff ask!).")
end

function S:LeaveSnuggiesPartyWithFarewell()
    local db = self:EnsureDB()
    if IsInGroup and IsInGroup() then
        if db.settings.cheekyLeaveMessage == false then
            self:PerformLeaveParty()
            return
        end
        self:ShowLeavePartyToast(false)
        self:Print("Click |cfff5a623'Wave Bye & Leave (/s)'|r on the toast to send a cheeky farewell and leave cleanly!")
    else
        self:ShowFarewellToast(true)
        self:Print("Previewing cheeky Snuggies farewell toast (click |cfff5a623'Say Goodbye (/s)'|r to test in /s).")
    end
end

-- Open-world Blizzard API blocks addon SendChatMessage(..., "SAY") outside instances;
-- route /snuggies ask safely to the 1-click SecureActionButtonTemplate toast when outdoors.
function S:SayLookingForSnuggies()
    self._lastAskClickedAt = time()
    local inInst = false
    if IsInInstance then
        local ok, res = pcall(IsInInstance)
        if ok and res then inInst = true end
    end
    if inInst and type(SendChatMessage) == "function" then
        pcall(SendChatMessage, self:GetAskLine(), "SAY")
        return
    end
    self:ShowRefreshToast(true)
    self:Print("Click |cfff5a623'Ask for Snuggies (/s)'|r on the toast (rotates 100 WoW: Forever lines, or use a native macro: |cff00ff00/s Snuggies invite please!|r).")
end

-- ============================================================
-- Chat Matching (FU-061 + FU-068 + FU-069 O(1) Dictionary &
-- Thesaurus Token Classifier), Host Auto-Invite & Deduplication
-- ============================================================

local function MakeWordSet(list)
    local t = {}
    for i = 1, #list do
        t[list[i]] = true
    end
    return t
end

-- Pre-compiled O(1) False-Positive Exclusion Dictionaries (Host, Trade/LFG, Post-Buff Exits)
local HOST_EXCLUSION_WORD_SET = MakeWordSet({
    "hosting",
})

local HOST_EXCLUSION_BIGRAM_SET = MakeWordSet({
    "join me",
    "bag down",
    "putting bag",
    "dropping bag",
    "free snuggies",
    "giving snuggies",
    "whisper for",
    "pst for",
    "whisper me",
    "pst me",
    "inviting for",
})

local HOST_EXCLUSION_TRIGRAM_SET = MakeWordSet({
    "ask for snuggies",
    "bag is down",
    "dropped a bag",
    "dropped my bag",
    "put bag down",
    "putting down bag",
    "dropping a bag",
    "drop my bag",
    "i have bag",
    "have a bag", -- only excluded when preceded by i/we via 4-gram check below? Kept strictly i/we below!
})
HOST_EXCLUSION_TRIGRAM_SET["have a bag"] = nil -- allow seeker asks like "anyone have a bag?"

local HOST_EXCLUSION_PHRASE_FALLBACK = {
    "i have a bag",
    "we have a bag",
    "putting down a bag",
}

local TRADE_LFG_WORD_SET = MakeWordSet({
    "wtb", "wts", "wtt", "selling", "buying", "lfm",
    "rfc", "wc", "dm", "vc", "sfk", "bfd", "gnomer", "sm",
    "rfk", "rfd", "ulda", "zf", "mara", "brd", "lbrs", "ubrs",
    "strat", "scholo", "mc", "ony", "bwl", "zg", "aq20", "aq40", "naxx",
})

local TRADE_LFG_BIGRAM_SET = MakeWordSet({
    "lf tank", "lf heal", "lf healer", "lf heals", "lf dps",
    "need tank", "need heal", "need healer", "need dps",
})

local EXIT_EXCLUSION_WORD_SET = MakeWordSet({
    "thanks", "thx", "ty", "tyvm", "leaving", "nvm", "full",
})

local EXIT_EXCLUSION_BIGRAM_SET = MakeWordSet({
    "thank you", "already got", "already have",
    "no thanks", "all set", "good now",
})

local EXIT_EXCLUSION_TRIGRAM_SET = MakeWordSet({
    "have 3 3", "got 3 3",
})

-- Pre-compiled O(1) Tier 1 Dictionary & Thesaurus (Direct Snuggies / Cuddle / Sleep Synonyms)
local TIER1_WORD_SET = MakeWordSet({
    "snuggies", "snuggie", "snuggy", "snuggs", "snug", "snugs",
    "snuggle", "snuggles", "snuggling", "snuggled", "snuggly",
    "cuddle", "cuddles", "cuddling", "cuddled", "cuddly",
    "hug", "hugs", "hugging",
    "spoon", "spooning", "spoons",
    "nuzzle", "nuzzling", "nestle", "nestling",
    "bedroll", "bedrolls", "blanket", "blankets", "blankie", "blankies",
    "quilt", "quilts", "pillow", "pillows",
    "sleepingbag", "slumber", "slumberparty", "sleepover",
    "naptime", "snooze", "snoozing", "doze", "dozing", "siesta",
    "zzzz", "zzz",
    "pajamas", "pjs", "onesie", "cocoon", "burrito",
    "hibernate", "hibernating", "tuck", "tucked",
    "smores", "marshmallow", "marshmallows", "cocoa", "coziness",
})

local TIER1_BIGRAM_SET = MakeWordSet({
    "nap time", "slumber party", "cuddle puddle", "snuggle time",
})

-- O(1) Collapsed-repeat Tier 1 stems (catches "cuuuddlesss", "snugggiesss", "snugggle", "zzzzzz")
local TIER1_DEDUP_WORD_SET = MakeWordSet({
    "snugies", "snugie", "snugy", "snugs", "snug",
    "snugle", "snugles", "snugling", "snugled", "snugly",
    "cudle", "cudles", "cudling", "cudled", "cudly",
    "spon", "spons", "sponing", "nuzle", "nuzling",
    "blankie", "blankies", "pilow", "pilows",
    "snoze", "snozing", "z", "zz", "pajamas", "burito",
})

local EXACT_SNUGGIES_WORD_SET = MakeWordSet({
    "snuggies", "snuggie", "snuggy", "snuggs", "snug", "snugs",
})

local EXACT_SNUGGIES_DEDUP_SET = MakeWordSet({
    "snugies", "snugie", "snugy", "snugs", "snug",
})

-- Pre-compiled O(1) Tier 2 Dictionary & Thesaurus (Camp / Bag / Tent / Rested / Warmth Topics)
local TIER2_WORD_SET = MakeWordSet({
    "sleepingbag", "cozy", "coziest", "comfy", "toasty", "warm", "warmth", "roasty",
    "campfire", "campfires", "bonfire", "firepit", "tent", "canopy", "camp", "camping",
    "bunk", "cot", "hammock", "mattress", "nap", "napping", "sleep", "sleeping", "sleepy",
    "rest", "rested", "wellrested", "buff", "stack", "stacks", "refresh",
    "frostbite", "frostbolts", "freezing", "chilly", "shivering", "shivers", "candle",
})

local TIER2_BIGRAM_SET = MakeWordSet({
    "sleeping bag", "sleep bag", "cozy bag", "cozy fire",
    "bag buff", "bag inv", "bag invite", "bag group", "bag party", "bag refresh",
    "camp buff", "camp inv", "camp invite", "camp fire",
    "tent buff", "tent inv", "tent invite",
    "xp buff", "exp buff", "bonus xp", "xp bonus", "sleeping bag",
    "well rested", "rested buff", "rested xp", "rested exp",
    "buff inv", "buff invite", "buff group", "buff party", "buff refresh",
    "sleeping buff",
})

-- Pre-compiled O(1) Request / Join / Invite Intent Dictionary
local REQUEST_INTENT_WORD_SET = MakeWordSet({
    "inv", "invite", "invites", "inviting", "join", "group", "grp", "party", "pt",
    "lf", "lfg", "need", "needs", "needing", "want", "wants",
    "share", "sharing", "room", "spot", "spots", "slot", "slots", "space",
    "pls", "plz", "please", "beg", "begging", "spare", "lend", "borrow",
    "adopt", "rescue", "save", "warm", "thaw", "defrost", "comfort", "heal",
    "hook", "squeeze", "hop", "pop", "tag", "crash", "hide", "charge", "throw",
    "anyone", "anybody", "any", "where", "who", "trade", "translate", "translates",
    "seeking", "apply", "refresh", "mind",
})

local REQUEST_INTENT_BIGRAM_SET = MakeWordSet({
    "can i", "could i", "may i", "got room", "have room", "got a", "have a",
    "is there", "who has", "looking for", "hop in", "get in", "pop in",
    "tag along", "buff me", "open spot", "any room", "any spot",
    "let me", "prescribe me", "warm me", "thaw me",
})

local REQUEST_INTENT_TRIGRAM_SET = MakeWordSet({
    "hook me up", "let me in", "let me hide", "can i join", "can i share",
})

local CASUAL_COMMENT_WORD_SET = MakeWordSet({
    "nice", "cool", "awesome", "neat", "love", "pretty", "sick",
})

local WHISPER_SHORT_WORD_SET = MakeWordSet({
    "inv", "invite", "bag", "buff", "cuddle", "cuddles", "snug", "snuggies",
    "snuggle", "tent", "camp", "rested", "cozy", "xp", "refresh", "join", "spot", "room",
})

-- Single-pass zero-table-allocation O(1) token classifier
function S:ClassifySnuggiesChat(msg, event)
    if type(msg) ~= "string" or msg == "" then
        return "IGNORE", "none", "empty"
    end
    local rawLow = str_lower(Trim(msg))
    if rawLow == "" then
        return "IGNORE", "none", "empty"
    end
    if str_find(rawLow, "3/3", 1, true) then
        return "IGNORE", "excluded", "exit(3/3)"
    end

    local hasQuestion = (str_find(rawLow, "?", 1, true) ~= nil)
    local norm = Trim(str_gsub(str_gsub(rawLow, "[%p]+", " "), "%s+", " "))
    if norm == "" then
        return "IGNORE", "none", "empty"
    end

    -- Check the 3 rare 4-word host exclusion phrases once
    local padded = " " .. norm .. " "
    for i = 1, #HOST_EXCLUSION_PHRASE_FALLBACK do
        local ph = HOST_EXCLUSION_PHRASE_FALLBACK[i]
        if str_find(padded, " " .. ph .. " ", 1, true) then
            return "IGNORE", "excluded", "host(" .. ph .. ")"
        end
    end

    local wordCount = 0
    local prevTok = nil
    local prev2Tok = nil
    local exactSnuggies = false
    local tier1Reason = nil
    local tier2Topic = nil
    local intentReason = hasQuestion and "?" or nil
    local hasCasual = false
    local whisperWord = nil

    for tok in str_gmatch(norm, "%S+") do
        wordCount = wordCount + 1
        local bigram = prevTok and (prevTok .. " " .. tok) or nil
        local trigram = (prev2Tok and bigram) and (prev2Tok .. " " .. bigram) or nil

        -- 1. O(1) False-positive exclusion checks (abort immediately!)
        if HOST_EXCLUSION_WORD_SET[tok] then
            return "IGNORE", "excluded", "host(" .. tok .. ")"
        end
        if bigram and HOST_EXCLUSION_BIGRAM_SET[bigram] then
            return "IGNORE", "excluded", "host(" .. bigram .. ")"
        end
        if trigram and HOST_EXCLUSION_TRIGRAM_SET[trigram] then
            return "IGNORE", "excluded", "host(" .. trigram .. ")"
        end
        if TRADE_LFG_WORD_SET[tok] then
            return "IGNORE", "excluded", "lfg/trade(" .. tok .. ")"
        end
        if bigram and TRADE_LFG_BIGRAM_SET[bigram] then
            return "IGNORE", "excluded", "lfg(" .. bigram .. ")"
        end
        if EXIT_EXCLUSION_WORD_SET[tok] then
            return "IGNORE", "excluded", "exit(" .. tok .. ")"
        end
        if bigram and EXIT_EXCLUSION_BIGRAM_SET[bigram] then
            return "IGNORE", "excluded", "exit(" .. bigram .. ")"
        end
        if trigram and EXIT_EXCLUSION_TRIGRAM_SET[trigram] then
            return "IGNORE", "excluded", "exit(" .. trigram .. ")"
        end

        -- 2. O(1) Exact snuggies word & Tier 1 dictionary/thesaurus checks
        if not exactSnuggies then
            if EXACT_SNUGGIES_WORD_SET[tok] then
                exactSnuggies = true
            end
        end
        if not tier1Reason then
            if TIER1_WORD_SET[tok] then
                tier1Reason = "tier1:" .. tok
            elseif bigram and TIER1_BIGRAM_SET[bigram] then
                tier1Reason = "tier1:" .. bigram
            elseif #tok >= 4 then
                local dtok = str_gsub(tok, "(%a)%1+", "%1")
                if EXACT_SNUGGIES_DEDUP_SET[dtok] then
                    exactSnuggies = true
                    tier1Reason = "tier1:" .. dtok
                elseif TIER1_DEDUP_WORD_SET[dtok] then
                    tier1Reason = "tier1:" .. dtok
                elseif str_find(dtok, "snugie", 1, true) or str_find(dtok, "snugy", 1, true) then
                    exactSnuggies = true
                    tier1Reason = "tier1:" .. dtok
                elseif str_find(dtok, "snugl", 1, true) or str_find(dtok, "cudl", 1, true) then
                    tier1Reason = "tier1:" .. dtok
                end
            end
        end

        -- 3. O(1) Tier 2 topic & request-intent dictionary checks
        if not tier2Topic then
            if bigram and TIER2_BIGRAM_SET[bigram] then
                tier2Topic = bigram
            elseif TIER2_WORD_SET[tok] then
                tier2Topic = tok
            end
        end
        if not intentReason then
            if trigram and REQUEST_INTENT_TRIGRAM_SET[trigram] then
                intentReason = trigram
            elseif bigram and REQUEST_INTENT_BIGRAM_SET[bigram] then
                intentReason = bigram
            elseif REQUEST_INTENT_WORD_SET[tok] then
                intentReason = tok
            end
        end

        if (not hasCasual) and CASUAL_COMMENT_WORD_SET[tok] then
            hasCasual = true
        end
        if (not whisperWord) and WHISPER_SHORT_WORD_SET[tok] then
            whisperWord = tok
        end

        prev2Tok = prevTok
        prevTok = tok
    end

    local db = self:EnsureDB()
    local inviteAll = (db.settings.autoInviteAllRequests ~= false)

    local function resolveAction(tier, reason)
        if inviteAll or exactSnuggies then
            return "INVITE", tier, reason
        end
        if db.settings.redirectDerivatives then
            return "REDIRECT", tier, reason .. " (strict-snuggies redirect)"
        end
        return "IGNORE", tier, reason .. " (strict-snuggies ignored)"
    end

    if tier1Reason then
        return resolveAction("tier1", tier1Reason)
    end

    if tier2Topic then
        if intentReason then
            return resolveAction("tier2", "tier2:" .. tier2Topic .. "+" .. intentReason)
        end
        if wordCount <= 5 and not hasCasual then
            return resolveAction("tier2", "tier2:" .. tier2Topic .. "+short")
        end
    end

    if event == "CHAT_MSG_WHISPER" and wordCount <= 4 and whisperWord then
        return resolveAction("whisper", "whisper:" .. whisperWord)
    end

    return "IGNORE", "none", "no-match"
end

function S:InvitePlayerForSnuggies(senderFull, senderShort, manualClick)
    if not manualClick and not self:IsHostActive() then return end
    if manualClick then
        if self:IsAutoPaused() or not self:HasOpenPartySlot() then return end
    end
    local claimExp = self.claimedRequests[string.lower(senderShort)] or 0
    if not manualClick and time() < claimExp then
        return
    end

    self.claimedRequests[string.lower(senderShort)] = time() + self.CLAIM_WINDOW
    self.recentInvited[string.lower(senderShort)] = time()
    self:BroadcastClaim(senderShort)

    -- 1. Invite to party
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        pcall(C_PartyInfo.InviteUnit, senderFull)
    elseif type(InviteUnit) == "function" then
        pcall(InviteUnit, senderFull)
    end

    -- 2. Immediate TOS-compliant Whisper reply (works automatically in open world)
    if type(SendChatMessage) == "function" then
        pcall(SendChatMessage, "Join me for some snuggies!!!", "WHISPER", nil, senderFull)
    end

    self:RecordStat("invite", 1)
    self:Print("Invited |cff00ff00" .. senderShort .. "|r for Snuggies! (Whispered welcome)")

    -- 3. Optional 1-click /s shout button so host can say it in /s cleanly via hardware click
    local db = self:EnsureDB()
    if db.settings.hostSayButtonToast then
        self._toastKind = "host"
        self:ShowToast(
            "|cff00ff00Snuggies Invite Sent!|r",
            "Invited " .. senderShort .. " and whispered welcome. Click below to shout it in /s too!",
            "Say 'Join me for some snuggies!!!'",
            "/say Join me for some snuggies!!!",
            "Dismiss",
            function() end
        )
    end
end

function S:SuggestInviteToLeader(targetFull, targetShort)
    if not (IsInGroup and IsInGroup()) then return end
    local payload = "SUGGEST|" .. tostring(targetFull or targetShort or "") .. "|" .. tostring(targetShort or "")
    self:SendAddonMsg(payload, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")

    local leaderFull, leaderShort = self:GetPartyLeaderName()
    if type(SendChatMessage) == "function" then
        pcall(SendChatMessage, "Snuggies: Suggesting invite for " .. tostring(targetShort) .. " (asking for snuggies)!", "PARTY")
        if leaderFull and leaderFull ~= "" then
            pcall(SendChatMessage, "Snuggies: Please invite " .. tostring(targetShort) .. " for snuggies!", "WHISPER", nil, leaderFull)
        end
    end
    self:Print("Suggested |cff00ff00" .. tostring(targetShort) .. "|r to " .. tostring(leaderShort or "party leader") .. " for Snuggies!")
end

function S:HandleChatMessage(event, msg, sender)
    if type(msg) ~= "string" or type(sender) ~= "string" or sender == "" then return end

    -- Track incoming Snuggies host welcome whispers (even when player isn't hosting) so joining pops the Thank-You toast
    if event == "CHAT_MSG_WHISPER" then
        local lowMsg = str_lower(msg)
        if str_find(lowMsg, "snuggies", 1, true) or str_find(lowMsg, "sleeping bag", 1, true) or str_find(lowMsg, "cuddle", 1, true) then
            self._lastSnuggiesWhisperAt = time()
        end
    end

    -- FU-068 O(1) Early-Exit: skip all text processing & allocations if neither Host Mode nor Group Suggest is active
    local hostActive = self:IsHostActive()
    local canSuggest = (not hostActive) and (IsInGroup and IsInGroup()) and self:HasPartyRoom() and not self:IsAutoPaused()
    if (not hostActive) and (not canSuggest) then return end

    local _, myName = GetPlayerKey()
    local senderShort = StripRealm(sender)
    if str_lower(senderShort) == str_lower(myName or "") then return end
    if UnitInParty and UnitInParty(senderShort) then return end

    local lowSender = str_lower(senderShort)
    local action, tier, reason = self:ClassifySnuggiesChat(msg, event)
    if action == "IGNORE" then return end

    -- If Host Mode is ON and active, handle full auto-invite & optional strict redirect
    if hostActive then
        if action == "INVITE" then
            -- Avoid re-inviting the same player within 20 seconds
            if (time() - (self.recentInvited[lowSender] or 0)) < 20 then return end
            local jitter = 0.25 + (math.random() * 0.85)
            if C_Timer and C_Timer.After then
                C_Timer.After(jitter, function()
                    S:InvitePlayerForSnuggies(sender, senderShort)
                end)
            else
                self:InvitePlayerForSnuggies(sender, senderShort)
            end
        elseif action == "REDIRECT" then
            local db = self:EnsureDB()
            if not db.settings.redirectDerivatives then return end
            local lastRedir = self.redirectCooldowns[lowSender] or 0
            if (time() - lastRedir) < self.REDIRECT_COOLDOWN then return end
            local claimExp = self.claimedRequests[lowSender] or 0
            if time() < claimExp then return end

            self.redirectCooldowns[lowSender] = time()
            self.claimedRequests[lowSender] = time() + self.CLAIM_WINDOW
            self:BroadcastClaim(senderShort)

            if type(SendChatMessage) == "function" then
                pcall(SendChatMessage, "Ask for snuggies if you want an invite! ;)", "WHISPER", nil, sender)
            end
            self:RecordStat("redirect", 1)
            self:Print("Playfully nudged |cffffd100" .. senderShort .. "|r to ask for Snuggies! (" .. tostring(reason) .. ")")

            if db.settings.hostSayButtonToast then
                self._toastKind = "host"
                self:ShowToast(
                    "|cfff5a623Sleeping Bag Request Spotted|r",
                    senderShort .. " asked for a camp/bag invite without saying 'snuggies'! Whisper sent -- click below to reply in /s too.",
                    "Say 'Ask for snuggies...'",
                    "/say Ask for snuggies if you want an invite!",
                    "Dismiss",
                    function() end
                )
            end
        end
        return
    end

    -- In a party at a camp/sleeping bag with open spots: switch to manual Invite (Leader) or Suggest Invite (Non-Leader)
    if (action == "INVITE" or action == "REDIRECT") and IsInGroup and IsInGroup() and self:HasPartyRoom() and not self:IsAutoPaused() then
        local hasFire, stacks, _, inBag = self:ScanUnitBuffs("player")
        if not (hasFire or inBag or stacks > 0 or time() <= (self.bagDownUntil or 0)) then return end
        if (time() - (self.recentInvited[lowSender] or 0)) < 20 then return end
        self.recentInvited[lowSender] = time()

        if UnitIsGroupLeader and UnitIsGroupLeader("player") then
            self:ShowToast(
                "|cff00ff00Snuggies Seeker Nearby!|r",
                senderShort .. " is asking for Snuggies/camp buff! Click below to invite them to your camp.",
                "Invite " .. string.sub(senderShort, 1, 16),
                function()
                    S:InvitePlayerForSnuggies(sender, senderShort, true)
                end,
                "Dismiss",
                function() end
            )
        else
            local _, leaderShort = self:GetPartyLeaderName()
            self:ShowToast(
                "|cfff5a623Suggest Snuggies Invite|r",
                senderShort .. " asked for Snuggies/camp buff! Suggest inviting them to " .. tostring(leaderShort or "your party leader") .. "?",
                "Suggest " .. string.sub(senderShort, 1, 15),
                function()
                    S:SuggestInviteToLeader(sender, senderShort)
                end,
                "Dismiss",
                function() end
            )
        end
    end
end

-- ============================================================
-- Campfire, Buff Refresh & 3/3 Stack Turnover Monitoring
-- ============================================================

function S:EvaluatePlayerBuffs()
    local db = self:EnsureDB()
    local hasCampfire, stacks, rem, inBag, hasBonusXP = self:ScanUnitBuffs("player")

    -- Track buff refresh gains
    if stacks > (self.lastStackCount or 0) then
        self:RecordStat("refresh", 1)
    end
    self.lastStackCount = stacks

    local warnSecs = (tonumber(db.settings.refreshWarnMins) or 60) * 60
    -- No refresh needed if:
    --   (1) 3/3 stacks AND Bonus XP buff is active, OR
    --   (2) 3/3 stacks AND >= 60 minutes (warnSecs) remaining (or permanent/0 duration).
    -- If Bonus XP buff is NOT present and 3-stack buff has < 60 minutes left, allow refresh toast!
    local needsRefreshByDuration = (stacks >= 3) and (not hasBonusXP) and (rem > 0 and rem < warnSecs)
    local isFullyCovered = (stacks >= 3) and (not needsRefreshByDuration)

    -- Auto-dismiss Host Invite toast if party is now full (5/5) or player is no longer eligible to invite
    if not self:HasOpenPartySlot() then
        self:HideToastIfKind("host")
    end

    if isFullyCovered then
        self:HideToastIfKind("refresh")
        if db.settings.turnoverToast and not self.turnoverNotified and IsInGroup and IsInGroup() and not (UnitIsGroupLeader and UnitIsGroupLeader("player")) and not self:IsAutoPaused() then
            self.turnoverNotified = true
            self._inSnuggiesParty = true
            self:ShowLeavePartyToast(true)
        end
        return
    else
        self.turnoverNotified = false
    end

    -- Entering a Cozy Sleeping Bag (solo or in group) means you're already refreshing -> dismiss Ask/Refresh toast
    if inBag then
        self:HideToastIfKind("refresh")
    end

    -- In a group and already in a sleeping bag / campfire:
    --   * Group leader with open spots -> Host Invite toast
    --   * Non-leader inside sleeping bag -> stay quiet (already refreshing)
    --   * Non-leader NOT inside sleeping bag with expiring 3/3 stacks -> fall through to refresh toast!
    local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())
    if inParty and (inBag or hasCampfire) then
        self._inSnuggiesParty = true
        if UnitIsGroupLeader and UnitIsGroupLeader("player") and self:HasPartyRoom() and not self:IsAutoPaused() then
            self:ShowHostInviteToast(false)
            return
        end
        if inBag or not needsRefreshByDuration then
            return
        end
    end

    -- Expiring 3/3 Well-Rested buff (< refreshWarnMins, default 60m) with NO Bonus XP buff:
    -- Warn reliably anywhere out of combat/instances (even if not right next to a Cozy Fire or if Host Mode is ON),
    -- unless actively sitting inside a sleeping bag or own bag was just dropped.
    if needsRefreshByDuration and not inBag and time() > (self.bagDownUntil or 0) then
        self:ShowRefreshToast(false, rem)
        return
    end

    -- Solo / not yet in a bag group: campfire/tent detected + missing or partial (< 3) stacks
    if hasCampfire and (stacks < 3) and not inBag and not self:IsHostActive() then
        self:ShowRefreshToast(false)
    end
end

function S:ArmBagDown(mins)
    mins = tonumber(mins) or 5
    local db = self:EnsureDB()
    db.settings.hostEnabled = true
    self.bagDownUntil = time() + (mins * 60)
    self:Print("|cff00ff00Snuggies Host Mode ARMED|r for " .. mins .. " minutes! Responding to nearby snuggies requests.")
    if self:HasOpenPartySlot() then
        self:ShowHostInviteToast(true)
    elseif IsInGroup and IsInGroup() and self:HasPartyRoom() then
        self:Print("You're in a group as a non-leader — Snuggies will offer 1-click Suggest Invite when nearby players ask for snuggies.")
    end
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
end

function S:ToggleHostMode(explicitState)
    local db = self:EnsureDB()
    if explicitState == true then
        db.settings.hostEnabled = true
    elseif explicitState == false then
        db.settings.hostEnabled = false
        self.bagDownUntil = 0
    else
        db.settings.hostEnabled = not db.settings.hostEnabled
        if not db.settings.hostEnabled then
            self.bagDownUntil = 0
        end
    end

    local status = db.settings.hostEnabled and "|cff00ff00ON|r" or "|cffff5555OFF|r"
    self:Print("Snuggies Auto-Invite Host Mode: " .. status)
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
end

-- ============================================================
-- Main UI: Horde & Alliance Leaderboard + Pure-Lua Stats Graph
-- ============================================================

function S:CreateMainFrame()
    if self.mainFrame then return self.mainFrame end
    local db = self:EnsureDB()

    local f = CreateFrame("Frame", "SnuggiesMainFrame", UIParent, "BackdropTemplate")
    f:SetSize(640, 504)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame) selfFrame:StopMovingOrSizing() end)
    self:ApplyBackdrop(f, "window")

    -- Header Bar
    local hbg = f:CreateTexture(nil, "ARTWORK")
    hbg:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -6)
    hbg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    hbg:SetHeight(44)
    f.headerBg = hbg

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    title:SetText("Snuggies — WoW: Forever Campfire & Leaderboard Hub")
    f.titleText = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -34)
    sub:SetText("100% Free & Blizzard TOS-Compliant | v" .. self.VERSION)
    f.subText = sub

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- Status Strip
    local statusText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -56)
    statusText:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -56)
    statusText:SetJustifyH("LEFT")
    f.statusText = statusText

    -- Quick Action Buttons Row
    local btnDefs = {
        { label = "Toggle Host",  w = 90, fn = function() S:ToggleHostMode() end },
        { label = "Bag Down 5m",  w = 90, fn = function() S:ArmBagDown(5) end },
        { label = "Ask (/s)",     w = 72, secureAsk = true },
        { label = "Thanks",       w = 74, fn = function() S:ShowThankYouToast(true) end },
        { label = "Test Toast",   w = 78, fn = function() S:ShowRefreshToast(true) end },
        { label = "Sync Peers",   w = 78, fn = function()
            S:BroadcastSelfStats()
            if IsInGroup and IsInGroup() then
                S:SendAddonMsg("PING", (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
            end
            if IsInGuild and IsInGuild() then
                S:SendAddonMsg("PING", "GUILD")
            end
            if db.settings.channelSync and type(GetChannelName) == "function" then
                local ok, chId = pcall(GetChannelName, S.CHANNEL_NAME)
                if ok and chId and chId > 0 then
                    S:SendAddonMsg("PING", "CHANNEL", chId)
                end
            end
            S:Print("Broadcasted Snuggies leaderboard sync to peers.")
        end },
        { label = "Theme",        w = 68, fn = function()
            if S.wowEngineNS and S.wowEngineNS.Theme and S.wowEngineNS.Theme.Toggle then
                pcall(S.wowEngineNS.Theme.Toggle, S.wowEngineNS.Theme)
            else
                db.settings.theme = (db.settings.theme == "wow") and "default" or "wow"
                S:RefreshAllThemes()
            end
        end },
    }
    local bx = 16
    for _, bd in ipairs(btnDefs) do
        local b
        if bd.secureAsk or bd.secureMacro then
            b = CreateFrame("Button", "SnuggiesHubAskSecureBtn", f, "SecureActionButtonTemplate, UIPanelButtonTemplate")
            b:RegisterForClicks("AnyDown", "AnyUp")
            b:SetAttribute("useOnKeyDown", false)
            b:SetAttribute("type", "macro")
            b:SetAttribute("type1", "macro")
            local initMacro = bd.secureAsk and S:GetAskMacroText() or bd.secureMacro
            b:SetAttribute("macrotext", initMacro)
            b:SetAttribute("macrotext1", initMacro)
            if bd.secureAsk then
                b:HookScript("PostClick", function(btn, _, down)
                    if not down then
                        S._lastAskClickedAt = time()
                        if not (InCombatLockdown and InCombatLockdown()) then
                            local nextMacro = S:GetAskMacroText()
                            btn:SetAttribute("macrotext", nextMacro)
                            btn:SetAttribute("macrotext1", nextMacro)
                        end
                    end
                end)
                f.hubAskBtn = b
            end
        else
            b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetScript("OnClick", bd.fn)
        end
        b:SetSize(bd.w, 22)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", bx, -74)
        b:SetText(bd.label)
        bx = bx + bd.w + 6
    end

    -- Tabs Row
    local tabNames = {
        { key = "Horde",    label = "Horde Leaders" },
        { key = "Alliance", label = "Alliance Leaders" },
        { key = "Combined", label = "Combined" },
        { key = "Graph",    label = "Stats Graph" },
        { key = "Settings", label = "Settings & Macros" },
    }
    f.tabButtons = {}
    local tx = 16
    for _, td in ipairs(tabNames) do
        local tb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tb:SetSize(118, 24)
        tb:SetPoint("TOPLEFT", f, "TOPLEFT", tx, -104)
        tb:SetText(td.label)
        tb:SetScript("OnClick", function()
            S.activeTab = td.key
            S:RefreshMainUI()
        end)
        f.tabButtons[td.key] = tb
        tx = tx + 122
    end

    -- Content Panel
    local contentBg = CreateFrame("Frame", nil, f, "BackdropTemplate")
    contentBg:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -134)
    contentBg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 16)
    self:ApplyBackdrop(contentBg, "panel")
    f.contentBg = contentBg

    -- Leaderboard Container (10 rows)
    local lbPanel = CreateFrame("Frame", nil, contentBg)
    lbPanel:SetAllPoints(contentBg)
    f.lbPanel = lbPanel

    local lbHeader = lbPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbHeader:SetPoint("TOPLEFT", lbPanel, "TOPLEFT", 14, -12)
    lbHeader:SetText("#    Player                           Faction     Rank                        Hosted   Invites   Nudges")
    lbPanel.header = lbHeader

    lbPanel.rows = {}
    for i = 1, 10 do
        local row = CreateFrame("Frame", nil, lbPanel)
        row:SetSize(580, 24)
        row:SetPoint("TOPLEFT", lbPanel, "TOPLEFT", 12, -32 - ((i - 1) * 26))
        local rbg = row:CreateTexture(nil, "BACKGROUND")
        rbg:SetAllPoints(row)
        row.bg = rbg

        local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("LEFT", row, "LEFT", 6, 0)
        txt:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        txt:SetJustifyH("LEFT")
        row.text = txt
        lbPanel.rows[i] = row
    end

    local lbEmpty = lbPanel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    lbEmpty:SetPoint("CENTER", lbPanel, "CENTER", 0, 0)
    lbEmpty:SetText("No Snuggies hosts recorded for this tab yet.\nEnable Host Mode or click 'Sync Peers' near fellow Snuggies users!")
    lbPanel.emptyText = lbEmpty

    -- Stats Graph Container
    local graphPanel = CreateFrame("Frame", nil, contentBg)
    graphPanel:SetAllPoints(contentBg)
    f.graphPanel = graphPanel

    local kpiText = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    kpiText:SetPoint("TOPLEFT", graphPanel, "TOPLEFT", 16, -14)
    kpiText:SetPoint("TOPRIGHT", graphPanel, "TOPRIGHT", -16, -14)
    kpiText:SetJustifyH("LEFT")
    graphPanel.kpiText = kpiText

    -- Faction Tug-of-War Progress Bar
    local facLabel = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    facLabel:SetPoint("TOPLEFT", graphPanel, "TOPLEFT", 16, -44)
    facLabel:SetText("Horde vs. Alliance Snuggies Share:")
    graphPanel.facLabel = facLabel

    local facTrack = graphPanel:CreateTexture(nil, "ARTWORK")
    facTrack:SetPoint("TOPLEFT", graphPanel, "TOPLEFT", 16, -62)
    facTrack:SetSize(572, 18)
    facTrack:SetColorTexture(0.15, 0.35, 0.78, 0.90) -- Alliance blue right side
    graphPanel.facTrack = facTrack

    local facHordeBar = graphPanel:CreateTexture(nil, "OVERLAY")
    facHordeBar:SetPoint("TOPLEFT", facTrack, "TOPLEFT", 0, 0)
    facHordeBar:SetHeight(18)
    facHordeBar:SetWidth(286)
    facHordeBar:SetColorTexture(0.82, 0.16, 0.16, 0.95) -- Horde crimson left side
    graphPanel.facHordeBar = facHordeBar

    local facPctText = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    facPctText:SetPoint("CENTER", facTrack, "CENTER", 0, 0)
    graphPanel.facPctText = facPctText

    -- 12-Bucket Activity Bar Chart (Hourly / Peak Camp Hours)
    local chartTitle = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    chartTitle:SetPoint("TOPLEFT", graphPanel, "TOPLEFT", 16, -96)
    chartTitle:SetText("Snuggies Activity by Time of Day (2-Hour Buckets, Local Time):")
    graphPanel.chartTitle = chartTitle

    graphPanel.bars = {}
    local barAreaTop = -118
    local barMaxH = 145
    local barW = 36
    local barGap = 11
    for bIdx = 1, 12 do
        local bxPos = 22 + ((bIdx - 1) * (barW + barGap))
        local track = graphPanel:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("TOPLEFT", graphPanel, "TOPLEFT", bxPos, barAreaTop)
        track:SetSize(barW, barMaxH)
        track:SetColorTexture(0.08, 0.12, 0.20, 0.75)

        local fill = graphPanel:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 2, 2)
        fill:SetSize(barW - 4, 4)
        fill:SetColorTexture(0.961, 0.651, 0.137, 0.95)

        local valLbl = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        valLbl:SetPoint("BOTTOM", fill, "TOP", 0, 2)
        valLbl:SetText("0")

        local hrLbl = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hrLbl:SetPoint("TOP", track, "BOTTOM", 0, -4)
        hrLbl:SetText(string.format("%02dh", (bIdx - 1) * 2))

        graphPanel.bars[bIdx] = { track = track, fill = fill, val = valLbl, hr = hrLbl, maxH = barMaxH - 4 }
    end

    -- Settings & Macros Panel
    local setPanel = CreateFrame("Frame", nil, contentBg)
    setPanel:SetAllPoints(contentBg)
    f.setPanel = setPanel

    local cbDefs = {
        { key = "hostEnabled",           label = "Enable Auto-Invite Host Mode (responds when party < 5, out of combat, not in LFG)" },
        { key = "autoArmOnBagCast",      label = "Auto-arm 5-minute Host Mode when you place a Cozy Sleeping Bag" },
        { key = "autoInviteAllRequests", label = "Auto-invite ALL cuddle, sleeping bag, tent & rested buff requests (uncheck for strict 'snuggies')" },
        { key = "useHumorousAskLines",   label = "Rotate 100 WoW: Forever humorous '/s' ask lines (uncheck for classic 'Snuggies invite please!')" },
        { key = "thankYouToast",         label = "Show 1-click cheeky Thank-You '/s' toast (100 non-repeating lines) on joining a Snuggies party" },
        { key = "smartBuffAskOnThanks",  label = "Include detected buffs (Campfire/Bag/Tent XP%) & ask for missing buffs ('anyone got a tent?')" },
        { key = "cheekyLeaveMessage",    label = "Send cheeky farewell '/s' on Snuggies Leave Party button (or 1-click goodbye after leaving camp)" },
        { key = "redirectDerivatives",   label = "When strict 'snuggies' mode is ON, whisper playful redirect to non-'snuggies' asks (5m CD)" },
        { key = "refreshToasts",         label = "Show humorous refresh toasts (< 3 stacks at camp, or < 60m on 3/3 without Bonus XP)" },
        { key = "hostSayButtonToast",    label = "Show 1-click '/s' shout toast for hosts after sending invite/whisper" },
        { key = "turnoverToast",         label = "Show 3/3 stack turnover reminder toast for guests to free up camp spots" },
        { key = "channelSync",           label = "Join optional 'SnuggiesNet' channel for realm-wide leaderboard sync" },
    }
    setPanel.checks = {}
    for idx, cd in ipairs(cbDefs) do
        local cb = CreateFrame("CheckButton", nil, setPanel, "UICheckButtonTemplate")
        cb:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 14, -6 - ((idx - 1) * 20))
        cb:SetSize(22, 22)
        cb.text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cb.text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
        cb.text:SetText(cd.label)
        cb:SetScript("OnClick", function(selfBtn)
            local checked = selfBtn:GetChecked() and true or false
            db.settings[cd.key] = checked
            if cd.key == "useHumorousAskLines" and f.hubAskBtn and not (InCombatLockdown and InCombatLockdown()) then
                local nextMacro = S:GetAskMacroText()
                f.hubAskBtn:SetAttribute("macrotext", nextMacro)
                f.hubAskBtn:SetAttribute("macrotext1", nextMacro)
            end
            if cd.key == "channelSync" and checked and type(JoinTemporaryChannel) == "function" then
                pcall(JoinTemporaryChannel, S.CHANNEL_NAME)
            end
            S:RefreshMainUI()
        end)
        setPanel.checks[cd.key] = cb
    end

    local macroBox = setPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    macroBox:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 18, -254)
    macroBox:SetPoint("TOPRIGHT", setPanel, "TOPRIGHT", -18, -254)
    macroBox:SetJustifyH("LEFT")
    macroBox:SetText(
        "|cfff5a623100% Blizzard TOS-Compliant Native Macros (Zero /run or /script):|r\n" ..
        "|cff00ff00Toggle Host:|r  /snuggies toggle     |cff00ff00Thank / Leave:|r  /snuggies thanks   |   /snuggies leave\n" ..
        "|cff00ff00Drop Bag & Host:|r  /use Cozy Sleeping Bag  (line 2: /snuggies down)   |   |cff00ff00Buff Check:|r /snuggies buffs\n" ..
        "|cff00ff00Open Hub:|r  /snuggies   or   /snug   (or /he snuggies inside WOWEngine)"
    )

    f:Hide()
    self.mainFrame = f
    self:RefreshAllThemes()
    return f
end

function S:RefreshMainUI(force)
    if (not force) and (not (self.mainFrame and self.mainFrame:IsShown())) then
        return
    end
    local f = self:CreateMainFrame()
    local db = self:EnsureDB()
    local spec = self:GetThemeSpec()

    -- Update top status strip
    local _, stacks, rem, _, _, buffInfo = self:ScanUnitBuffs("player")
    local paused, pauseReason = self:IsAutoPaused()
    local hostStr
    if db.settings.hostEnabled then
        if paused then
            hostStr = "|cffffaa00PAUSED (" .. tostring(pauseReason) .. ")|r"
        elseif time() <= (self.bagDownUntil or 0) then
            hostStr = "|cff00ff00HOSTING (Bag Down " .. math.max(1, math.ceil((self.bagDownUntil - time()) / 60)) .. "m)|r"
        elseif self:HasSleepingBagInBags() then
            hostStr = "|cff00ff00READY (Bag Owned)|r"
        else
            hostStr = "|cffffaa00ON (Need Sleeping Bag or /snuggies down)|r"
        end
    else
        hostStr = "|cffff5555OFF|r"
    end
    local fireStr = (buffInfo and buffInfo.hasCampfire) and "|cff00ff00Yes|r" or "|cffaaaaaaNo|r"
    local tentStr
    if buffInfo and buffInfo.hasTent then
        tentStr = (buffInfo.tentXPPercent and buffInfo.tentXPPercent > 0)
            and string.format("|cff00ff00+%d%% XP|r", buffInfo.tentXPPercent)
            or "|cff00ff00Active|r"
    else
        tentStr = "|cffaaaaaaNone|r"
    end
    local buffStr = (stacks > 0) and string.format("|cff10b981%d/3 (%dm)|r", stacks, math.floor((rem or 0) / 60)) or "|cffff5555None|r"
    f.statusText:SetText("Host: " .. hostStr .. "  |  Fire: " .. fireStr .. "  |  Tent: " .. tentStr .. "  |  Bag: " .. buffStr)

    -- Show active tab panel
    f.lbPanel:Hide()
    f.graphPanel:Hide()
    f.setPanel:Hide()

    if self.activeTab == "Horde" or self.activeTab == "Alliance" or self.activeTab == "Combined" then
        f.lbPanel:Show()
        local leaders = self:GetSortedLeaders(self.activeTab)
        local count = #leaders
        f.lbPanel.emptyText:SetShown(count == 0)
        for i = 1, 10 do
            local row = f.lbPanel.rows[i]
            local item = leaders[i]
            if item then
                row:Show()
                local col = (i % 2 == 0) and spec.rowEven or spec.rowOdd
                row.bg:SetColorTexture(col[1], col[2], col[3], col[4])
                local facCol = (item.faction == "Horde") and "|cffff4444Horde|r" or "|cff4499ffAlliance|r"
                local rankStr = (i == 1 and item.score > 0) and ("|cfff5a623[CROWN] " .. self:GetRankTitle(item.score) .. "|r") or self:GetRankTitle(item.score)
                row.text:SetText(string.format(
                    "%s%-2d|r  %-22s  %-17s  %-26s  %4d     %4d     %4d",
                    (i == 1) and "|cfff5a623" or "|cffffffff",
                    i,
                    string.sub(item.name, 1, 22),
                    facCol,
                    rankStr,
                    item.hosted,
                    item.invitesSent,
                    item.redirects
                ))
            else
                row:Hide()
            end
        end
    elseif self.activeTab == "Graph" then
        f.graphPanel:Show()
        local t = db.stats.totals
        local hordeList = self:GetSortedLeaders("Horde")
        local allyList = self:GetSortedLeaders("Alliance")
        local hordeSum, allySum = 0, 0
        for _, it in ipairs(hordeList) do hordeSum = hordeSum + it.hosted end
        for _, it in ipairs(allyList) do allySum = allySum + it.hosted end
        local totalSum = hordeSum + allySum

        local topHorde = (hordeList[1] and hordeList[1].name) or "None yet"
        local topAlly = (allyList[1] and allyList[1].name) or "None yet"

        f.graphPanel.kpiText:SetText(string.format(
            "Hosted: %s%d|r  |  Invites: %s%d|r  |  Redirects: %s%d|r  |  Refreshes: %s%d|r  |  Horde #1: |cffff4444%s|r  |  Alliance #1: |cff4499ff%s|r",
            spec.accentHex, t.hosted or 0,
            spec.accentHex, t.invitesSent or 0,
            spec.accentHex, t.redirects or 0,
            spec.accentHex, t.buffRefreshes or 0,
            topHorde, topAlly
        ))

        local hordeFrac = (totalSum > 0) and (hordeSum / totalSum) or 0.5
        local barW = math.max(8, math.min(564, math.floor(572 * hordeFrac)))
        f.graphPanel.facHordeBar:SetWidth(barW)
        f.graphPanel.facPctText:SetText(string.format("Horde %d (%.0f%%)  vs  Alliance %d (%.0f%%)", hordeSum, hordeFrac * 100, allySum, (1 - hordeFrac) * 100))

        local bucketVals = {}
        local maxVal = 1
        for bIdx = 1, 12 do
            local h1 = tostring((bIdx - 1) * 2)
            local h2 = tostring(((bIdx - 1) * 2) + 1)
            local v = (tonumber(db.stats.hourly[h1]) or 0) + (tonumber(db.stats.hourly[h2]) or 0)
            bucketVals[bIdx] = v
            if v > maxVal then maxVal = v end
        end
        for bIdx = 1, 12 do
            local bar = f.graphPanel.bars[bIdx]
            local v = bucketVals[bIdx]
            local h = (v > 0) and math.max(6, math.floor((v / maxVal) * bar.maxH)) or 3
            bar.fill:SetHeight(h)
            bar.val:SetText(tostring(v))
        end
    elseif self.activeTab == "Settings" then
        f.setPanel:Show()
        for key, cb in pairs(f.setPanel.checks) do
            cb:SetChecked(db.settings[key] and true or false)
        end
    end
end

function S:ToggleMainUI()
    local f = self:CreateMainFrame()
    if f:IsShown() then
        f:Hide()
    else
        self:RefreshMainUI(true)
        f:Show()
    end
end

-- ============================================================
-- Slash Commands & Addon Compartment Handler
-- ============================================================

function S:HandleSlash(msg)
    local raw = Trim(msg or "")
    local cmd = string.lower(raw)
    if cmd == "" or cmd == "ui" or cmd == "show" or cmd == "leaderboard" or cmd == "graph" then
        if cmd == "graph" then self.activeTab = "Graph" end
        self:ToggleMainUI()
    elseif cmd == "toggle" then
        self:ToggleHostMode()
    elseif cmd == "on" or cmd == "enable" then
        self:ToggleHostMode(true)
    elseif cmd == "off" or cmd == "disable" then
        self:ToggleHostMode(false)
    elseif cmd == "ask" or cmd == "lf" then
        self:SayLookingForSnuggies()
    elseif cmd == "thanks" or cmd == "thank" or cmd == "ty" or cmd == "demothanks" then
        self:SayThankYouForSnuggies()
    elseif cmd == "leave" or cmd == "bye" or cmd == "farewell" or cmd == "demoleave" then
        self:LeaveSnuggiesPartyWithFarewell()
    elseif cmd == "buffs" or cmd == "tent" then
        local _, stacks, rem, inBag, hasBonusXP, buffInfo = self:ScanUnitBuffs("player")
        local tentLabel = "No"
        if buffInfo and buffInfo.hasTent then
            tentLabel = (buffInfo.tentXPPercent and buffInfo.tentXPPercent > 0)
                and string.format("Yes (+%d%% XP)", buffInfo.tentXPPercent)
                or "Yes (Active)"
        end
        self:Print(string.format(
            "Cozy Buffs | Campfire: %s | Tent: %s | Sleeping Bag: %d/3 (%dm, InBag=%s) | BonusXP: %s | Open Slots: %d",
            (buffInfo and buffInfo.hasCampfire) and "Yes" or "No",
            tentLabel,
            stacks,
            math.floor((rem or 0) / 60),
            inBag and "Yes" or "No",
            hasBonusXP and "Yes" or "No",
            (buffInfo and buffInfo.openSlots) or 0
        ))
        self:Print("Smart Thank Preview: |cff10b981" .. self:GetThankYouMessage(buffInfo) .. "|r")
    elseif cmd == "down" or cmd == "bag" then
        self:ArmBagDown(5)
    elseif cmd == "demo" or cmd == "toast" then
        self:ShowRefreshToast(true)
    elseif cmd:sub(1, 10) == "testphrase" or cmd:sub(1, 5) == "test " or cmd == "test" then
        local sample = Trim(raw:gsub("^%S+%s*", ""))
        if sample == "" then
            self:Print("Usage: |cfff5a623/snuggies testphrase <chat message>|r (e.g., |cff00ff00/snuggies testphrase can i get a cuddle inv?|r)")
            return
        end
        local sayAct, sayTier, sayReason = self:ClassifySnuggiesChat(sample, "CHAT_MSG_SAY")
        local whAct, whTier, whReason = self:ClassifySnuggiesChat(sample, "CHAT_MSG_WHISPER")
        local actCol = (sayAct == "INVITE") and "|cff00ff00" or ((sayAct == "REDIRECT") and "|cffffd100" or "|cffaaaaaa")
        local out = string.format(
            "Phrase Test \"%s\" -> /s: %s%s|r (%s / %s)",
            sample, actCol, sayAct, tostring(sayTier), tostring(sayReason)
        )
        if whAct ~= sayAct then
            local whCol = (whAct == "INVITE") and "|cff00ff00" or ((whAct == "REDIRECT") and "|cffffd100" or "|cffaaaaaa")
            out = out .. string.format(" | /w: %s%s|r (%s / %s)", whCol, whAct, tostring(whTier), tostring(whReason))
        end
        self:Print(out)
    elseif cmd == "theme" then
        local db = self:EnsureDB()
        if self.wowEngineNS and self.wowEngineNS.Theme and self.wowEngineNS.Theme.Toggle then
            pcall(self.wowEngineNS.Theme.Toggle, self.wowEngineNS.Theme)
        else
            db.settings.theme = (db.settings.theme == "wow") and "default" or "wow"
            self:RefreshAllThemes()
            self:Print("Theme set to: |cfff5a623" .. self:GetThemeSpec().label .. "|r")
        end
    elseif cmd == "status" then
        local db = self:EnsureDB()
        local _, stacks, rem, inBag, hasBonusXP, buffInfo = self:ScanUnitBuffs("player")
        local hTop = self:GetSortedLeaders("Horde")[1]
        local aTop = self:GetSortedLeaders("Alliance")[1]
        local tentStr = "No"
        if buffInfo and buffInfo.hasTent then
            tentStr = (buffInfo.tentXPPercent and buffInfo.tentXPPercent > 0)
                and string.format("Yes (+%d%% XP)", buffInfo.tentXPPercent)
                or "Yes"
        end
        self:Print(string.format(
            "v%s | Host: %s | Campfire: %s | Tent: %s | InBag: %s | BonusXP: %s | Buff: %d/3 (%dm) | Horde #1: %s | Alliance #1: %s",
            tostring(self.VERSION),
            db.settings.hostEnabled and "ON" or "OFF",
            (buffInfo and buffInfo.hasCampfire) and "Yes" or "No",
            tentStr,
            inBag and "Yes" or "No",
            hasBonusXP and "Yes" or "No",
            stacks,
            math.floor((rem or 0) / 60),
            (hTop and hTop.name) or "None",
            (aTop and aTop.name) or "None"
        ))
    else
        self:Print("Commands: |cfff5a623/snuggies|r (UI), |cfff5a623toggle / on / off|r, |cfff5a623ask|r, |cfff5a623thanks|r, |cfff5a623leave|r, |cfff5a623buffs|r, |cfff5a623down|r, |cfff5a623status|r, |cfff5a623testphrase <msg>|r, |cfff5a623theme|r, |cfff5a623demo|r")
    end
end

SLASH_SNUGGIES1 = "/snuggies"
SLASH_SNUGGIES2 = "/snug"
SlashCmdList["SNUGGIES"] = function(msg)
    pcall(S.HandleSlash, S, msg)
end

function Snuggies_OnAddonCompartmentClick()
    pcall(S.ToggleMainUI, S)
end

-- ============================================================
-- Event Wiring
-- ============================================================

local evFrame = CreateFrame("Frame")
evFrame:RegisterEvent("PLAYER_LOGIN")
evFrame:RegisterEvent("CHAT_MSG_SAY")
evFrame:RegisterEvent("CHAT_MSG_YELL")
evFrame:RegisterEvent("CHAT_MSG_WHISPER")
evFrame:RegisterEvent("CHAT_MSG_ADDON")
evFrame:RegisterEvent("UNIT_AURA")
evFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
evFrame:RegisterEvent("BAG_UPDATE_COOLDOWN")
evFrame:RegisterEvent("GROUP_ROSTER_UPDATE")

evFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        S:EnsureDB()
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, S.PREFIX)
        end
        if type(NS) == "table" and NS.Theme then
            S:AttachWOWEngine(NS)
        end
        if S.db.settings.channelSync and type(JoinTemporaryChannel) == "function" then
            pcall(JoinTemporaryChannel, S.CHANNEL_NAME)
        end
        S._wasInGroup = (IsInGroup and IsInGroup()) and true or false
        S:GetSleepingBagItemSpell()
        S:EvaluatePlayerBuffs()
        -- Periodic 15s buff-duration check so 3/3 Well-Rested ticking below 60m (no Bonus XP) triggers reliably even without UNIT_AURA
        if C_Timer and C_Timer.NewTicker then
            if not S._evalTicker then
                S._evalTicker = C_Timer.NewTicker(15, function()
                    if not (InCombatLockdown and InCombatLockdown()) then
                        pcall(S.EvaluatePlayerBuffs, S)
                    end
                end)
            end
        elseif not S._evalOnUpdateWired then
            S._evalOnUpdateWired = true
            local elapsedAcc = 0
            evFrame:SetScript("OnUpdate", function(_, elapsed)
                elapsedAcc = elapsedAcc + (elapsed or 0)
                if elapsedAcc >= 15 then
                    elapsedAcc = 0
                    if not (InCombatLockdown and InCombatLockdown()) then
                        pcall(S.EvaluatePlayerBuffs, S)
                    end
                end
            end)
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(5, function() S:BroadcastSelfStats() end)
        end
    elseif event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" or event == "CHAT_MSG_WHISPER" then
        local msg, sender = ...
        pcall(S.HandleChatMessage, S, event, msg, sender)
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, message, channel, sender = ...
        pcall(S.HandleAddonMessage, S, prefix, message, channel, sender)
    elseif event == "UNIT_AURA" then
        local unit = ...
        if unit == "player" then
            -- FU-068: Debounce player UNIT_AURA bursts (0.25s) to eliminate redundant buff scans
            if not S._auraEvalPending then
                S._auraEvalPending = true
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.25, function()
                        S._auraEvalPending = false
                        if not (InCombatLockdown and InCombatLockdown()) then
                            pcall(S.EvaluatePlayerBuffs, S)
                        end
                    end)
                else
                    S._auraEvalPending = false
                    pcall(S.EvaluatePlayerBuffs, S)
                end
            end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if unit == "player" then
            local spellName = ""
            if C_Spell and C_Spell.GetSpellName and spellID then
                local ok, n = pcall(C_Spell.GetSpellName, spellID)
                if ok and type(n) == "string" then spellName = n end
            elseif type(GetSpellInfo) == "function" and spellID then
                local ok, n = pcall(GetSpellInfo, spellID)
                if ok and type(n) == "string" then spellName = n end
            end
            if S:IsSleepingBagCastSpell(spellID, spellName) then
                pcall(S.OnSleepingBagPlaced, S)
            end
        end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        pcall(S.CheckSleepingBagCooldown, S)
    elseif event == "GROUP_ROSTER_UPDATE" then
        local nowInGroup = (IsInGroup and IsInGroup()) and true or false
        local isRaid = (IsInRaid and IsInRaid()) and true or false
        -- Joining a party cleanly dismisses any open Ask/Refresh toast & offers cheeky Thank-You + Smart Buff-Ask toast
        if nowInGroup and not S._wasInGroup then
            S:HideToastIfKind("refresh")
            if not isRaid and not S:IsAutoPaused() then
                local nearCamp, _, _, inBag = S:ScanUnitBuffs("player")
                local nowTs = time()
                local recentAsk = (nowTs - (S._lastAskClickedAt or 0)) <= 180
                local recentWhisper = (nowTs - (S._lastSnuggiesWhisperAt or 0)) <= 120
                local isOwnBagHost = (UnitIsGroupLeader and UnitIsGroupLeader("player")) and (nowTs <= (S.bagDownUntil or 0))
                if (recentAsk or recentWhisper or nearCamp or inBag) and not isOwnBagHost then
                    S._inSnuggiesParty = true
                    S:RecordStat("joined", 1)
                    if S:EnsureDB().settings.thankYouToast ~= false then
                        if C_Timer and C_Timer.After then
                            C_Timer.After(0.35, function()
                                if IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid()) and not (InCombatLockdown and InCombatLockdown()) then
                                    pcall(S.ShowThankYouToast, S, false)
                                end
                            end)
                        else
                            pcall(S.ShowThankYouToast, S, false)
                        end
                    end
                end
            end
        elseif S._wasInGroup and not nowInGroup then
            -- Left party: dismiss party-bound toasts; if leaving a Snuggies camp party via default UI, offer 1-click cheeky Farewell
            S:HideToastIfKind("thanks")
            S:HideToastIfKind("turnover")
            local wasSnuggies = S._inSnuggiesParty
            S._inSnuggiesParty = false
            local recentlyUsedSnugLeave = (time() - (S._justLeftViaSnuggiesAt or 0)) <= 10
            if wasSnuggies and (not recentlyUsedSnugLeave) and S:EnsureDB().settings.cheekyLeaveMessage ~= false and not S:IsAutoPaused() then
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.2, function()
                        if not (IsInGroup and IsInGroup()) and not (InCombatLockdown and InCombatLockdown()) then
                            pcall(S.ShowFarewellToast, S, false)
                        end
                    end)
                else
                    pcall(S.ShowFarewellToast, S, false)
                end
            end
        end
        S._wasInGroup = nowInGroup
        -- Party hitting 5/5 (or entering raid / losing leader) cleanly dismisses Host Invite toast
        if not S:HasOpenPartySlot() then
            S:HideToastIfKind("host")
        elseif S.toastFrame and S.toastFrame.IsShown and S.toastFrame:IsShown() and S._toastKind == "host" then
            local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
            local partySize = (count == 0) and 1 or count
            S.toastFrame._baseTitle = "|cff00ff00Cozy Sleeping Bag Down! (" .. partySize .. "/5)|r"
            local suffix = (S.toastFrame._sayClicks and S.toastFrame._sayClicks > 0)
                and (" |cff10b981(Sent #" .. S.toastFrame._sayClicks .. ")|r") or ""
            if S.toastFrame.titleText then
                S.toastFrame.titleText:SetText(S.toastFrame._baseTitle .. suffix)
            end
        end
        if not (InCombatLockdown and InCombatLockdown()) then
            pcall(S.EvaluatePlayerBuffs, S)
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(2, function() S:BroadcastSelfStats() end)
        end
    end
end)
