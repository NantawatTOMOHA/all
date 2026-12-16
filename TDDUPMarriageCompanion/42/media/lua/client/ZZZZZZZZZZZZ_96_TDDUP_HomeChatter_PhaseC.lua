require "WolfBond/WolfBond_DialogueExtension"
-- Till Death Do Us Part B42.21 v1.1.26 | Relationship-aware Phase C home conversations.
-- Content migrated from the retired v1.0.1 Relax home-dialogue DECKS ONLY.
-- No Relax AI, pathing, animation, timed actions, inventory changes, or order ownership.
-- Existing WolfBond.PairedDialogue owns surface, speaker identity, line spacing and leases.

WolfBond = WolfBond or {}
WolfBond.HomeChatter = WolfBond.HomeChatter or {}
local HC = WolfBond.HomeChatter
if HC._registered == true then return end

HC.version = "v1.1.26-relationship-aware-home-persistent-variety"
HC.enabled = HC.enabled ~= false
HC.state = HC.state or {}
local S = HC.state
S.tick = tonumber(S.tick) or 0
S.nextAmbientTick = tonumber(S.nextAmbientTick) or 0
S.lastSpokenTick = tonumber(S.lastSpokenTick) or -99999
S.recent = S.recent or {}
S.lastEntryByCategory = S.lastEntryByCategory or {}
S.lastTogether = S.lastTogether
S.separatedSinceHours = tonumber(S.separatedSinceHours)
S.activeHouseholdCommand = S.activeHouseholdCommand
S.pendingHousehold = S.pendingHousehold

local DECKS = {
    home_general = {
        { "This place is starting to feel lived in.", "Because of the clutter?", "Because of us." },
        { "I know where the floor creaks now.", "Useful for intruders.", "And midnight snacks." },
        { "Remind me tomorrow: one room, cozy enough to hide in forever.", "No windows if possible.", "And two ways out." },
        { "I caught myself thinking of this as home.", "Is that bad?", "No. Just brave." },
        { "The quiet is different with you here, {partner_soft}.", "Better?", "The best kind." },
        { "Every small routine makes the day less shapeless.", "Doors, curtains, radio.", "And checking on each other." },
        { "We have enough walls to exhale.", "Not forever.", "Long enough." },
        { "I want one shelf that isn't survival equipment.", "What goes on it?", "Something useless and beautiful." },
        { "The house sounds settled.", "Houses settle?", "Or I finally did." },
        { "We should move the loud things away from the windows.", "Good idea.", "Tomorrow's project." },
        { "The {weather} makes this place feel smaller.", "Cozy or trapped?", "Cozy while the doors hold." },
        { "Do you remember wasting whole evenings at home?", "I miss wasting time.", "We should practice." },
        { "We keep making plans for tomorrow.", "That's a good sign, {partner}.", "The best one." },
        { "I checked the supplies twice.", "Worried?", "Comforted by counting." },
        { "One day I want clean sheets and no weapons beside the bed.", "One day.", "I can wait if you are there." },
        { "This room needs something bright.", "Decoration in the apocalypse?", "Especially in the apocalypse." },
        { "I heard you moving around earlier.", "Did I worry you?", "No. It reminded me I wasn't alone." },
        { "We should keep a bag ready by the exit.", "And hope not to use it.", "Hope is not a plan. The bag is." },
        { "The smell of food stays in the walls.", "Better than mildew.", "Better than nearly everything." },
        { "I miss neighbors being an inconvenience.", "Instead of a threat.", "I would welcome borrowed sugar." },
        { "We need a place for wet coats.", "Domestic problem.", "A beautiful domestic problem." },
        { "This house has terrible taste, {partner_teasing}.", "We can improve it.", "Now that is a long-term goal." },
        { "I like the part after the evening checks.", "Even when nothing is wrong?", "Especially when the part after is you." },
        { "The floor is cold at {period}.", "We need rugs, {partner}.", "Put it on the impossible luxury list." },
        { "I keep noticing things the old owners left.", "Makes you wonder about them?", "Makes me hope they got away." },
        { "We made it through another day.", "Together, {partner}.", "That is the important part." },
        { "If this becomes permanent, I want a better chair.", "That is your demand?", "My first demand." },
        { "Feels good to be here with you, {partner_affectionate}.", "Even after all this?", "Especially after all this." },
        { "Something about this place is better with you in it.", "What, the decor?", "No, {partner_affectionate}. The company." },
        { "You know, {partner_affectionate}, I never expected to miss boring days.", "Maybe we can make one.", "Let's try." },
    },
    -- Emotional repair is NOT ordinary comfort chatter. Eligibility comes from
    -- the inactive speaker's live MoodArc axes, never proximity alone.
    connection_need = {
        { "Can we talk for a minute, {partner_soft}? We've been passing each other by.", "I didn't know you felt that way.", "I want us to find our way back." },
        { "I miss how easily we used to talk.", "We've both been distracted.", "Then let's make room for us again." },
        { "I've felt a little distant from you lately.", "I don't want that.", "Neither do I. Can we start here?" },
        { "I could use some time that's just ours, {partner}.", "No errands, no lists?", "Just a real conversation." },
        { "We haven't checked in with each other enough.", "Then tell me what's on your mind.", "I needed you to ask." },
        { "I know we're both carrying a lot, {partner_soft}.", "We don't have to carry it separately.", "That's what I wanted to hear." },
    },
    doors = {
        { "Door closed. Bugs, drafts, and worse can stay out.", "In that order?", "Depends on the size of the bug." },
        { "I don't trust an open door anymore.", "I don't think anyone does.", "Some people learn slowly." },
        { "That should stop the room leaking sound.", "And heat.", "And our luck." },
        { "Closed behind us.", "You always check twice, {partner_teasing}.", "Once for the latch, once for survival." },
        { "An open doorway makes my back itch.", "Because you can't watch it?", "Because anything can." },
        { "I heard something scrape outside earlier.", "Close it.", "Already done." },
        { "No free invitations.", "To people or zombies?", "The invitation policy is suspended." },
        { "This hinge complains louder than we do.", "Can we oil it?", "Add it to the list." },
        { "There. Door's done.", "One more boundary.", "Boundaries are precious now." },
        { "I miss when leaving a door open only meant flies.", "Now it could mean teeth.", "That is the difference." },
        { "The night air can use another entrance.", "Cold?", "Cold and full of bad ideas." },
        { "I want to hear that door before anything crosses it.", "Closing it helps.", "A latch makes noise on purpose." },
    },
    curtains = {
        { "Curtains closed. We can be people without an audience.", "I miss privacy.", "Then take some back." },
        { "I don't need the dead staring through our windows.", "They probably aren't staring.", "I still don't need it." },
        { "That makes the room feel less exposed.", "Almost normal.", "Normal enough for tonight." },
        { "No silhouettes for anything outside to follow.", "Practical and cozy.", "My favorite combination." },
        { "I was tired of looking at the world like that.", "We can leave it outside for a while.", "Just for a while." },
        { "There. This room belongs to us again.", "A sheet can do all that?", "Sometimes a boundary is enough, {partner}." },
        { "The window felt like an open eye.", "Did closing it help?", "Now it can sleep." },
        { "There. Ours again.", "Very official again.", "You like it." },
        { "Let the dark look at cloth instead of us.", "Poetic.", "Exhausted." },
        { "I don't want our light painting targets on the walls.", "Good point.", "Close curtains save ammunition." },
        { "That should keep the room warmer too.", "Every little bit helps.", "Especially at {period}." },
        { "I found enough cloth to give us a little dignity.", "Luxury.", "Apparently." },
    },
    radio = {
        { "I found a signal. Keep your voice down and listen.", "Can you make it out?", "Not yet, but it is human." },
        { "The static almost sounds like rain.", "Less comforting when it talks back.", "Still better than silence." },
        { "I wonder who else is listening right now.", "Someone, somewhere.", "I hope so." },
        { "I'll keep the volume low.", "Low enough not to carry?", "Low enough for us." },
        { "A voice on the radio makes the house feel occupied.", "It is occupied.", "You know what I mean, {partner_affectionate}." },
        { "Maybe they'll mention a safe road.", "Or a dangerous one.", "Both would help." },
        { "The broadcast is fading in and out.", "Like everything else.", "Not everything." },
        { "I miss complaining about commercials.", "I would gladly complain with you.", "Deal." },
    },
    tv = {
        { "The picture is terrible, but it moves.", "High standards are a luxury.", "Then this is excellent television." },
        { "Sit with me for a few minutes.", "Anything good on?", "Anything familiar is good." },
        { "I forgot how bright a television makes a room.", "We should close the curtains.", "Already thinking it." },
        { "These people have no idea their world ended.", "Recorded before?", "A little pocket of before." },
        { "The sound is low.", "Keep it that way.", "I intend to." },
        { "I miss arguing over what to watch.", "We can still argue, {partner_teasing}.", "That is romance now?" },
        { "Five minutes, then I turn it off.", "Responsible.", "Painfully." },
        { "The colors make the room look alive.", "It is alive.", "Because we're in it." },
    },
    lights_on = {
        { "A lit room feels almost civilized.", "Almost?", "The company improves it, {partner}." },
        { "This room needs the light while we're in it.", "And the empty rooms?", "They can stay dark." },
        { "I can see what I'm doing now.", "Better than cutting a finger.", "Or misreading a label." },
        { "That should help us see the corners.", "Harder for trouble to hide.", "And easier to find the matches." },
        { "I left this lamp for the room we use.", "Not the empty hallway?", "That hallway can fend for itself." },
        { "There, we have light to sort supplies.", "One job at a time.", "At least we can read the labels." },
    },
    lights_off = {
        { "We can save power without stumbling around.", "Selective darkness.", "Strategic lighting." },
        { "Curtains first, then light.", "So it doesn't advertise us.", "You know the routine." },
        { "The unused rooms can stay dark.", "Keep the main path clear.", "I know the route by heart." },
        { "That switch can rest for tonight.", "Save a little power.", "Every little bit counts." },
        { "I turned the light off by the window.", "Good, less glow outside.", "No reason to advertise." },
        { "There is enough light from the hall.", "Watch the loose floorboard.", "I remember where it is." },
    },
    morning = {
        { "We get another morning together.", "I'll take that.", "Me too, {partner}." },
        { "I could get used to the quiet mornings.", "Even these?", "Especially if you're here." },
        { "First thing I thought of when I woke up was you.", "Not the supplies, {partner_teasing}?", "Those were second." },
        { "What do you want to do with today?", "Get through it together.", "A plan I can keep." },
        { "Morning light is getting through the curtains.", "Time to check the doors?", "After I find my boots." },
        { "We have a full day to get through, {partner}.", "One thing at a time.", "Starting with breakfast, I hope." },
    },
    evening = {
        { "The house feels smaller when it gets dark.", "In a bad way?", "Not when you're close." },
        { "We made it through another day.", "Both of us.", "That matters more than anything, {partner_soft}." },
        { "Can we just enjoy the quiet for a minute?", "I think we've earned one.", "Stay here, then." },
        { "Even now, I like coming home to you.", "I like hearing you say that.", "Then I'll keep saying it." },
        { "I finished checking the windows.", "Anything loose?", "Nothing we cannot fix tomorrow." },
        { "The sun is down. We should keep the house quiet.", "I can do quiet for a while.", "Then we agree on one thing." },
    },
    reunion = {
        { "There you are, {partner_affectionate}. I was listening for your steps.", "You missed me?", "Every time." },
        { "I'm glad we're in the same room again.", "It wasn't that long.", "Long enough." },
        { "Now this place feels like home again.", "Because I'm back?", "Exactly." },
        { "You came back.", "I said I would.", "I know. I still needed to see you." },
        { "You found your way back.", "I kept the route simple.", "I kept the door ready." },
        { "I heard the latch and hoped it was you.", "It was. Everything all right?", "Better now that we can check together." },
    },
    rain = {
        { "Hear that rain on the roof?", "At least we're inside, {partner}.", "And together." },
        { "The rain makes it easier to forget the road.", "Just for a moment?", "A moment is enough." },
        { "We should stay dry while the rain lasts.", "For once, an easy plan.", "I'll take it." },
        { "The gutter is making that noise again.", "We should clear it when the rain stops.", "Tomorrow, if the roof holds." },
        { "It sounds heavier out there than it looks.", "Good thing we brought the bags in.", "Small victories count." },
        { "Rain on the windows makes everything blurry.", "Can you see the road?", "Only enough to know it is empty." },
    },
}

local function diagnostic(line)
    -- Honor Quiet Console for normal modules, but keep the *bounded* Phase C
    -- start/test diagnostics visible so one log can prove home chatter fired.
    local original = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
    pcall(original, tostring(line))
end

local function safe(fn, fallback)
    local ok, value = pcall(fn)
    if ok then return value end
    return fallback
end

local function rand(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 1 then return 1 end
    if type(ZombRand) == "function" then
        local result = safe(function() return ZombRand(n) end, 0)
        return math.max(1, math.min(n, (tonumber(result) or 0) + 1))
    end
    return math.random(1, n)
end

local function timeHour()
    local hour = safe(function()
        local t = getGameTime and getGameTime() or nil
        return t and t:getHour()
    end, nil)
    return tonumber(hour)
end

local function worldHours()
    return tonumber(safe(function()
        local time = getGameTime and getGameTime() or nil
        return time and time:getWorldAgeHours()
    end, nil))
end

local function periodName()
    local hour = timeHour()
    if not hour then return "evening" end
    if hour < 5 then return "before dawn" end
    if hour < 11 then return "morning" end
    if hour < 17 then return "afternoon" end
    if hour < 21 then return "evening" end
    return "night"
end

local function isRaining()
    return safe(function()
        local climate = getClimateManager and getClimateManager() or nil
        return climate and climate:isRaining() == true
    end, false) == true
end

local function getPair()
    local bond = WolfBond and WolfBond.BondIdentity or nil
    if not bond or type(bond.getActivePairRecord) ~= "function" then return nil end
    return safe(function() return bond.getActivePairRecord() end, nil)
end

local function livePair()
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    local pair = getPair()
    if not pair or not PD or type(PD.resolveSpeaker) ~= "function" then
        return pair, nil, nil
    end
    local a = safe(function() return PD.resolveSpeaker(pair, "spouseA") end, nil)
    local b = safe(function() return PD.resolveSpeaker(pair, "spouseB") end, nil)
    return pair, a, b
end

-- Keep successful dialogue picks with spouseA, the stable marriage actor.
-- A Lua-only shuffle bag restarts on every load; character modData survives saves.
local function memoryForPair(pair)
    if type(pair) ~= "table" then return nil end
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    if not PD or type(PD.resolveSpeaker) ~= "function" then return nil end
    local original = safe(function() return PD.resolveSpeaker(pair, "spouseA") end, nil)
    local md = original and safe(function() return original:getModData() end, nil) or nil
    if type(md) ~= "table" then return nil end
    md.TDDUPHomeDialogueMemoryV2 = md.TDDUPHomeDialogueMemoryV2 or {}
    local root = md.TDDUPHomeDialogueMemoryV2
    if type(root) ~= "table" then return nil end
    local key = tostring(pair.pairId or "active_pair")
    local m = root[key]
    if type(m) ~= "table" then
        m = {}
        root[key] = m
    end
    if type(m.bags) ~= "table" then m.bags = {} end
    if type(m.lastByCategory) ~= "table" then m.lastByCategory = {} end
    if type(m.recentAmbientCategories) ~= "table" then m.recentAmbientCategories = {} end
    return m
end

-- Longing alone does not imply unhappiness (spouse-stage presets can start high).
-- Allow a request for emotional closeness only when the initiating spouse's
-- existing relationship axes indicate distance, neglect, or a strained bond.
local function connectionNeed(pair, speakerRole)
    local M = TDDUP and TDDUP.MoodArc or nil
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    if not M or type(M.GetPairRoot) ~= "function"
        or not PD or type(PD.resolveSpeaker) ~= "function" then
        return false, "relationship_score_unavailable"
    end
    local otherRole = speakerRole == "spouseA" and "spouseB" or "spouseA"
    local speaker = safe(function() return PD.resolveSpeaker(pair, speakerRole) end, nil)
    local listener = safe(function() return PD.resolveSpeaker(pair, otherRole) end, nil)
    if not speaker or not listener or speaker == listener then
        return false, "relationship_actors_unavailable"
    end
    local root = safe(function() return M.GetPairRoot(speaker, listener) end, nil)
    local axes = root and root.axes or nil
    if type(axes) ~= "table" then return false, "relationship_axes_unavailable" end
    local affection = tonumber(axes.affection)
    local comfort = tonumber(axes.comfort)
    local trust = tonumber(axes.trust)
    local security = tonumber(axes.security)
    local resentment = tonumber(axes.resentment)
    local longing = tonumber(axes.longing)
    local intimacyComfort = tonumber(axes.intimacyComfort)
    if affection == nil or comfort == nil or trust == nil
        or security == nil or resentment == nil then
        return false, "relationship_axes_incomplete"
    end
    local strained = resentment >= 45 or trust < 45 or security < 40
    local neglected = affection <= 40 and comfort <= 50
    local lonely = longing ~= nil and longing >= 60
        and affection <= 55 and comfort <= 55
    local touchStarved = intimacyComfort ~= nil and intimacyComfort <= 35
        and comfort <= 45 and affection <= 55
    return strained or neglected or lonely or touchStarved,
        (strained and "strained" or neglected and "neglected"
            or lonely and "lonely" or touchStarved and "touch_starved"
            or "connected")
end

local function actorDead(actor)
    return not actor or safe(function()
        return actor.isDead and actor:isDead() == true
    end, true) == true
end

local function actorAsleep(actor)
    return actor and safe(function()
        return actor.isAsleep and actor:isAsleep() == true
    end, false) == true
end

local function actorInVehicle(actor)
    return actor and safe(function()
        return actor.getVehicle and actor:getVehicle() ~= nil
    end, false) == true
end

local function actorSquare(actor)
    return actor and safe(function() return actor:getSquare() end, nil) or nil
end

local function sameHome(a, b)
    if not a or not b or a == b then return false, "missing_pair" end
    if actorDead(a) or actorDead(b) then return false, "dead_actor" end
    if actorAsleep(a) or actorAsleep(b) then return false, "asleep" end
    if actorInVehicle(a) or actorInVehicle(b) then return false, "vehicle" end
    local sqA = actorSquare(a)
    local sqB = actorSquare(b)
    if not sqA or not sqB then return false, "square_missing" end
    local roomA = safe(function() return sqA:getRoom() end, nil)
    local roomB = safe(function() return sqB:getRoom() end, nil)
    if not roomA or not roomB then return false, "not_indoors" end
    local buildingA = safe(function() return sqA:getBuilding() end, nil)
    local buildingB = safe(function() return sqB:getBuilding() end, nil)
    if not buildingA or buildingA ~= buildingB then return false, "different_building" end
    local coords = safe(function()
        local dx = a:getX() - b:getX()
        local dy = a:getY() - b:getY()
        local dz = a:getZ() - b:getZ()
        return { d2 = dx * dx + dy * dy, z = math.abs(dz), x = a:getX(), y = a:getY(), zA = a:getZ() }
    end, nil)
    if not coords or coords.d2 > 36 or coords.z > 0.1 then
        return false, "too_far"
    end
    return true, "same_home", coords
end

local function closeZombie(coords)
    if not coords then return true end
    local cell = getCell and getCell() or nil
    if not cell or not cell.getZombieList then return true end
    local zombies = safe(function() return cell:getZombieList() end, nil)
    if not zombies or not zombies.size then return true end
    local size = safe(function() return zombies:size() end, nil)
    if size == nil then return true end
    for i = 0, size - 1 do
        local z = safe(function() return zombies:get(i) end, nil)
        if z and safe(function() return not z:isDead() end, true) and not WolfBond.DialogueExtension.protectedActor(z) then
            local near = safe(function()
                local dx = z:getX() - coords.x
                local dy = z:getY() - coords.y
                return math.abs(z:getZ() - coords.zA) <= 0.1
                    and (dx * dx + dy * dy) <= 144
            end, false)
            if near then return true end
        end
    end
    return false
end

-- Phase C coordination: admission and continuation use the same live safety
-- conditions. The continuation form deliberately omits PD.isDialogueBusy()
-- because the current home scene is itself occupying that lane.
function HC.canContinueScene()
    if HC.enabled == false then return false, "disabled" end
    local cfg = WolfBond and WolfBond.Config or nil
    if cfg and (cfg.chatterFrameworkEnabled == false or cfg.chatterTriggersEnabled == false
        or cfg.pairedDialogueEnabled == false) then return false, "chatter_config_disabled" end
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    if not PD or type(PD.playScene) ~= "function" then
        return false, "dialogue_unavailable"
    end
    if PD.isPassiveOrderSpeechSuspended
        and safe(function() return PD.isPassiveOrderSpeechSuspended() end, false) then
        return false, "passive_order_suspended"
    end
    local care = WolfBond and WolfBond.PartnerCare and WolfBond.PartnerCare.state or nil
    if care and care.active == true then return false, "partner_care_active" end
    local household = TDDUPHousehold and TDDUPHousehold.state or nil
    if household and household.active == true then return false, "household_active" end
    local core = TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    if core and core.passiveOrderSuspended == true then
        return false, "passive_order_suspended"
    end
    local pair, a, b = livePair()
    if not pair then return false, "no_pair" end
    local active = getPlayer and getPlayer() or nil
    if active ~= a and active ~= b then return false, "different_active_player" end
    local ok, reason, coords = sameHome(a, b)
    if not ok then return false, reason end
    if closeZombie(coords) then return false, "threat_nearby" end
    return true, "ready", pair
end

local function speakingAllowed()
    local allowed, reason, pair = HC.canContinueScene()
    if not allowed then return false, reason end
    local PD = WolfBond and WolfBond.PairedDialogue
    if PD and PD.isDialogueBusy
        and safe(function() return PD.isDialogueBusy() end, true) then
        return false, "dialogue_busy"
    end
    return true, "ready", pair
end

local function shuffleDeck(category, memory)
    local list = DECKS[category]
    if not list or #list == 0 then return nil end
    local bags = memory and memory.bags or S.recent
    local deck = bags[category]
    -- Old save data and future dialogue additions must not produce invalid
    -- indices or duplicate entries within a cycle.
    if type(deck) == "table" then
        local seen = {}
        for i = 1, #deck do
            local idx = tonumber(deck[i])
            if not idx or idx ~= math.floor(idx) or idx < 1 or idx > #list or seen[idx] then
                deck = nil
                break
            end
            seen[idx] = true
        end
    end
    if type(deck) ~= "table" or #deck == 0 then
        deck = {}
        for i = 1, #list do deck[i] = i end
        for i = #deck, 2, -1 do
            local j = rand(i)
            deck[i], deck[j] = deck[j], deck[i]
        end
        local last = memory and memory.lastByCategory or S.lastEntryByCategory
        local lastIndex = tonumber(last[category])
        if #deck > 1 and lastIndex and deck[1] == lastIndex then
            local swapIndex = 1 + rand(#deck - 1)
            deck[1], deck[swapIndex] = deck[swapIndex], deck[1]
        end
        bags[category] = deck
    end
    local index = table.remove(deck, 1)
    return list[index], index, deck
end

-- Phase D: the inactive partner starts the conversation, independent of
-- whether the original player or the spouse currently owns local controls.
-- Use real character objects; saved character keys must not flip the
-- dialogue direction during a Direct Control handoff.
local function homeSpeakingRoles(pairRecord)
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    if not pairRecord or not PD or type(PD.resolveSpeaker) ~= "function" then
        return nil, nil
    end
    local actorA = safe(function() return PD.resolveSpeaker(pairRecord, "spouseA") end, nil)
    local actorB = safe(function() return PD.resolveSpeaker(pairRecord, "spouseB") end, nil)
    local controlled = getPlayer and getPlayer() or nil
    if not controlled and getSpecificPlayer then
        controlled = safe(function() return getSpecificPlayer(0) end, nil)
    end
    if controlled and controlled == actorA and actorB and actorA ~= actorB then
        return "spouseB", "spouseA"
    end
    if controlled and controlled == actorB and actorA and actorA ~= actorB then
        return "spouseA", "spouseB"
    end
    return nil, nil
end

local function fillContext(str)
    str = tostring(str or "")
    str = str:gsub("{period}", periodName())
    str = str:gsub("{weather}", isRaining() and "rain" or "weather")
    return str
end

function HC.play(category, options)
    options = options or {}
    category = tostring(category or "home_general")
    if not DECKS[category] then return false, "unknown_category" end

    local ok, reason, pair = speakingAllowed()
    if not ok then return false, reason end
    if options.force ~= true and S.tick - S.lastSpokenTick < 2400 then
        return false, "speech_cooldown"
    end
    local initiatorRole, replyRole = homeSpeakingRoles(pair)
    if not initiatorRole or not replyRole then
        return false, "actor_role_unresolved"
    end
    if category == "connection_need" then
        local needsTalk, cause = connectionNeed(pair, initiatorRole)
        if not needsTalk then return false, "connection_not_needed:" .. tostring(cause) end
    end

    local memory = memoryForPair(pair)
    local entry, entryIndex, bag = shuffleDeck(category, memory)
    if not entry then return false, "no_entry" end
    local function returnEntry()
        if entryIndex and bag then table.insert(bag, 1, entryIndex) end
    end

    local PD = WolfBond.PairedDialogue
    local CF = WolfBond.ChatterFramework
    if not CF or type(CF.playScene) ~= "function" then
        returnEntry()
        return false, "chatter_framework_unavailable"
    end
    local sceneId = "tddup_phase_c_passive_" .. category
    local scene = {
        category = "bond",
        subcategory = "home_" .. category,
        source = "TDDUP_HomeChatter_PhaseC",
        severity = 1,
        adultPartnerOnly = true,
        familyCareAllowed = false,
        cooldownMinutes = 0,
        oncePerPair = false,
        timingMode = "fixed",
        startDelayTicks = 45,
        lineSpacingTicks = 390,
        pauseAfter = 180,
        lines = {
            { speaker = initiatorRole, text = fillContext(entry[1]) },
            { speaker = replyRole, text = fillContext(entry[2]) },
            { speaker = initiatorRole, text = fillContext(entry[3]) },
        },
    }
    local registered = safe(function() return PD.registerScene(sceneId, scene) end, false)
    if not registered then
        if entryIndex then returnEntry() end
        return false, "scene_register_failed"
    end
    -- Stage eligibility, the global ambient quiet gate and other Chatterbox
    -- scenes now share one admission lane; do not index dynamic deck scenes.
    local callOk, played, why = pcall(CF.playScene, sceneId, {
        pairRecord = pair,
        startDelayTicks = 45,
        clearExisting = false,
    })
    if not callOk then
        why = tostring(played)
        played = false
    end
    if played == true then
        S.lastSpokenTick = S.tick
        S.lastCategory = category
        S.lastSpeakerRole = initiatorRole
        S.lastEntryByCategory[category] = entryIndex
        if memory then
            memory.lastByCategory[category] = entryIndex
            if options.source == "ambient" then
                local recent = memory.recentAmbientCategories
                if recent[1] ~= category then
                    recent[2], recent[1] = recent[1], category
                end
            end
        end
        S.played = (tonumber(S.played) or 0) + 1
        diagnostic("[TDDUP HomeChatter v1.1.26] EXCHANGE category="
            .. category .. " lines=3 initiator=" .. tostring(initiatorRole)
            .. " reply=" .. tostring(replyRole)
            .. " pair=" .. tostring(pair.pairId or "pair")
            .. " mode=" .. tostring(WolfBond.DialogueOptions and
                WolfBond.DialogueOptions.getDisplayMode and
                safe(function() return WolfBond.DialogueOptions.getDisplayMode() end, "unknown") or "unknown"))
        return true, "started"
    end
    -- A blocked attempt must not silently burn an unused authored exchange.
    if entryIndex then returnEntry() end
    return false, tostring(why or "scene_failed")
end

local HOUSEHOLD_TO_CATEGORY = {
    close_doors = "doors",
    close_curtains = "curtains",
    lights_on = "lights_on",
    lights_off = "lights_off",
    listen_radio = "radio",
    watch_tv = "tv",
}

local function observeHousehold()
    local hs = TDDUPHousehold and TDDUPHousehold.state or nil
    if not hs then return end
    if hs.active == true then
        S.activeHouseholdCommand = tostring(hs.command or "")
        return
    end
    if S.activeHouseholdCommand and S.activeHouseholdCommand ~= "" then
        local previous = S.activeHouseholdCommand
        S.activeHouseholdCommand = nil
        local result = tostring(hs.lastReason or "")
        local success = result == "complete"
            or result:find("^listening:") ~= nil
            or result:find("^watching:") ~= nil
        local category = HOUSEHOLD_TO_CATEGORY[previous]
        if success and category then
            S.pendingHousehold = { category = category, earliest = S.tick + 720,
                latest = S.tick + 2700 }
        end
    end
end

local function scheduleAmbient()
    S.nextAmbientTick = S.tick + 3000 + rand(2700) - 1
end

-- Choose among currently meaningful topics, instead of 75-80% of rolls
-- silently falling back to the same generic category.
local function pickAmbientCategory(pair)
    local options = { { id = "home_general", weight = 2 } }
    local hour = timeHour()
    if isRaining() then
        options[#options + 1] = { id = "rain", weight = 3 }
    end
    if hour and hour >= 6 and hour < 11 then
        options[#options + 1] = { id = "morning", weight = 3 }
    elseif hour and (hour >= 18 or hour < 5) then
        options[#options + 1] = { id = "evening", weight = 3 }
    end
    local initiatorRole = homeSpeakingRoles(pair)
    if initiatorRole and connectionNeed(pair, initiatorRole) == true then
        options[#options + 1] = { id = "connection_need", weight = 1 }
    end
    local memory = memoryForPair(pair)
    local recent = memory and memory.recentAmbientCategories or nil
    local pool = {}
    for i = 1, #options do
        if #options == 1 or not recent or options[i].id ~= recent[1] then
            pool[#pool + 1] = options[i]
        end
    end
    if #pool == 0 then pool = options end
    local total = 0
    for i = 1, #pool do total = total + pool[i].weight end
    local roll = rand(total)
    for i = 1, #pool do
        roll = roll - pool[i].weight
        if roll <= 0 then return pool[i].id end
    end
    return "home_general"
end

local function genuinelySeparated(a, b)
    if not a or not b or a == b then return false end
    return safe(function()
        local dx = a:getX() - b:getX()
        local dy = a:getY() - b:getY()
        return dx * dx + dy * dy >= 144
            or math.abs(a:getZ() - b:getZ()) >= 1
    end, false) == true
end

local function onTick()
    S.tick = S.tick + 1

    -- Only read task state; never invoke the command runtime or change its order.
    if S.tick % 60 == 0 then observeHousehold() end
    if S.tick % 120 ~= 0 then return end

    local pair, a, b = livePair()
    local together = sameHome(a, b) == true
    local hours = worldHours()
    if not together and genuinelySeparated(a, b) then
        if hours then S.separatedSinceHours = S.separatedSinceHours or hours end
    elseif together then
        -- At least half an IN-GAME hour apart: crossing a room or a ten-
        -- second doorway excursion no longer counts as an emotional reunion.
        if S.separatedSinceHours and hours
            and hours - S.separatedSinceHours >= 0.5 then
            S.pendingReunion = { earliest = S.tick + 240, latest = S.tick + 2400 }
        end
        S.separatedSinceHours = nil
    else
        S.separatedSinceHours = nil
    end
    S.lastTogether = together

    if S.pendingHousehold then
        local event = S.pendingHousehold
        if S.tick > event.latest then
            S.pendingHousehold = nil
        elseif S.tick >= event.earliest then
            local ok = HC.play(event.category)
            if ok then
                S.pendingHousehold = nil
                scheduleAmbient()
                return
            end
        end
    end

    if S.pendingReunion then
        local event = S.pendingReunion
        if S.tick > event.latest then
            S.pendingReunion = nil
        elseif S.tick >= event.earliest then
            local ok = HC.play("reunion")
            if ok then
                S.pendingReunion = nil
                scheduleAmbient()
                return
            end
        end
    end

    if S.nextAmbientTick <= 0 then scheduleAmbient() end
    if S.tick >= S.nextAmbientTick then
        scheduleAmbient()
        HC.play(pickAmbientCategory(pair), { source = "ambient" })
    end
end

function HC.status()
    local pair, a, b = livePair()
    local ready, reason = speakingAllowed()
    local initiator = pair and homeSpeakingRoles(pair) or nil
    local needsConnection, needReason = false, "unavailable"
    if initiator then
        needsConnection, needReason = connectionNeed(pair, initiator)
    end
    local memory = memoryForPair(pair)
    local status = {
        connectionNeed = needsConnection, connectionReason = needReason,
        persistentMemory = memory ~= nil,
        version = HC.version, enabled = HC.enabled, tick = S.tick,
        ready = ready == true, reason = reason, hasPair = pair ~= nil,
        hasA = a ~= nil, hasB = b ~= nil,
        played = S.played or 0, lastCategory = S.lastCategory,
        lastSpeakerRole = S.lastSpeakerRole,
        nextAmbientTick = S.nextAmbientTick,
        pendingHousehold = S.pendingHousehold and S.pendingHousehold.category or nil,
        pendingReunion = S.pendingReunion ~= nil,
    }
    diagnostic("[TDDUP HomeChatter v1.1.26] STATUS"
        .. " ready=" .. tostring(status.ready)
        .. " reason=" .. tostring(status.reason)
        .. " pair=" .. tostring(status.hasPair)
        .. " A=" .. tostring(status.hasA) .. " B=" .. tostring(status.hasB)
        .. " played=" .. tostring(status.played)
        .. " last=" .. tostring(status.lastCategory)
        .. " speaker=" .. tostring(status.lastSpeakerRole)
        .. " next=" .. tostring(status.nextAmbientTick)
        .. " tick=" .. tostring(status.tick)
        .. " needConnection=" .. tostring(status.connectionNeed)
        .. " needReason=" .. tostring(status.connectionReason)
        .. " savedMemory=" .. tostring(status.persistentMemory))
    return status
end

_G.TDDUPHomeChatter_Status = function() return HC.status() end
_G.TDDUPHomeChatter_Enable = function(value)
    HC.enabled = value == true
    diagnostic("[TDDUP HomeChatter v1.1.26] enabled=" .. tostring(HC.enabled))
    return HC.enabled
end
_G.TDDUPHomeChatter_Test = function(category)
    -- Requires all safety/ownership gates even for a manual test.
    return HC.play(category or "home_general", { force = true })
end

if Events and Events.OnTick then
    Events.OnTick.Add(onTick)
    HC._registered = true
end

diagnostic("[TDDUP HomeChatter v1.1.26] loaded dialogueOnly=true"
    .. " oldRelaxLoaded=false controlsMovement=false"
    .. " commands=observe_only threeLineExchanges=true")
