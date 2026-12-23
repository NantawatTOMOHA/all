require "WolfBond/WolfBond_DialogueExtension"

-- TDDUP v1.1.38: read-only shared rest, TV and radio conversations.
-- Animation and household command ownership are never changed.
-- Build 42.21: IsoGameCharacter:isSitOnGround(), isSittingOnFurniture(),
-- getSitOnFurnitureObject(); IsoWaveSignal:getDeviceData().
-- EveryOneMinute only, no new OnTick or OnPlayerUpdate hooks.
WolfBond = WolfBond or {}
WolfBond.SharedRestMediaChatter = WolfBond.SharedRestMediaChatter or {}
local SR = WolfBond.SharedRestMediaChatter
SR.version = "1.1.38-B42.21"
SR.enabled = SR.enabled ~= false
SR.debug = SR.debug == true
SR.state = SR.state or {}
local S = SR.state
local MEMORY_KEY = "TDDUPSharedRestMediaDialogueV1"
local GLOBAL_COOLDOWN = 1.25 -- in-game hours
local REST_COOLDOWN = 3.0
local MEDIA_COOLDOWN = 2.0
local CATEGORY_COOLDOWN = 5.0
local MIN_STABLE_MINUTES = 2
local SEATING_DISTANCE_SQUARED = 25
local MEDIA_SCAN_RADIUS = 4 -- scan once per game minute, only when pair is close
local MEDIA_DISTANCE_SQUARED = 17 -- each spouse must be within sqrt(17) tiles
local ZOMBIE_DISTANCE_SQUARED = 100
local DECKS = {
    floor_both = {
        female = {
            {"The floor is not glamorous, but I like having you right here.", "I can work with a floor and good company.", "Then this is a surprisingly nice evening."},
            {"Look at us, making a living room out of absolutely nothing.", "We have each other and a patch of floor.", "Fine. I admit the company improves the decor."},
            {"If I lean on you, are we calling that furniture?", "Only if you promise not to squeak.", "I make no promises."},
            {"I didn't expect sitting on the floor to feel like a break.", "It's easier when we both actually stop.", "I might remember that next time."},
            {"My legs are folded in a way I may regret.", "We can stretch before we stand.", "Good. You're in charge of getting us upright."},
            {"This is quiet. The good kind, for once.", "No one needs anything from us this minute.", "Except maybe another minute together."},
        },
        male = {
            {"Not much of a chair, this floor.", "You picked the spot.", "I picked it because you were here."},
            {"We can rest here a while. No hurry.", "I thought you'd say we should get moving.", "I can make an exception for you."},
            {"The floor's cold. You're warm, though.", "That sounds suspiciously like an excuse.", "It's a practical observation."},
            {"Hard to believe this counts as a date.", "We're together and nobody's interrupting.", "Then I'll call it a good one."},
            {"I'm going to need a hand getting up later.", "I'll be charging a rescue fee.", "Put it on our household account."},
            {"You can hear the house settle from down here.", "And I can hear you finally relax.", "That's probably the better sound."},
        },
    },
    bed_both = {
        female = {
            {"We made it all the way to a bed. That's a luxury now.", "We don't have to rush off it.", "Good, because I like you right beside me."},
            {"Is it unreasonable to claim five more minutes here?", "Only five?", "Don't tempt me. I'll take ten."},
            {"Even sitting on the edge of the bed feels civilized.", "Especially after the day we've had.", "And especially with you here."},
            {"I like that we can share a bed without needing to say much.", "Quiet's allowed.", "Then stay quiet with me a little longer."},
            {"For the record, this side is officially my side.", "You've moved the border twice.", "Marriage involves negotiation."},
            {"I'm glad we have somewhere soft to stop together.", "We earned a little rest.", "Let's remember that before the next crisis."},
        },
        male = {
            {"This bed is a sight better than the floor.", "That's your idea of romance?", "No. Having you here is."},
            {"We should take a minute before we get back up.", "You aren't planning the next chore already?", "Not until this minute is over."},
            {"I like knowing we're both here and safe.", "Safe enough to sit for a while.", "That will do."},
            {"I could sit here and listen to you all evening.", "That's a dangerous offer. I have stories.", "I know. I married you."},
            {"The mattress may be old, but it's still a mattress.", "And you still inspect everything like a mechanic.", "Some habits keep us comfortable."},
            {"No need to fill every quiet moment with a plan.", "You really mean that?", "I do. Come sit closer."},
        },
    },
    sofa_both = {
        female = {
            {"A sofa. An actual sofa. I could cry a little.", "Let's not get the cushions wet.", "Then scoot over and distract me."},
            {"I missed doing absolutely nothing next to you.", "We are excellent at it when we try.", "Then let's practice."},
            {"You take up a surprising amount of couch.", "It's called a strategic position.", "I'm about to renegotiate the territory."},
            {"This couch squeaks every time we move.", "Then let's sit still.", "That may be my favorite idea today."},
            {"I think this is the first normal moment we've had all day.", "Sitting on a sofa together?", "Exactly. That's why it matters."},
            {"Could we stay here until the world becomes sensible?", "That might be a long wait.", "I brought good company."},
        },
        male = {
            {"This sofa's seen better days.", "It's still comfortable enough.", "Then we might as well enjoy it."},
            {"I used to take sitting on a couch together for granted.", "I don't think we will again.", "No. I don't think so either."},
            {"There's room if you want to lean against me.", "I was waiting for an invitation.", "Didn't think you needed one."},
            {"This couch is uneven on my side.", "Want to switch?", "No. You're settled. I'll manage."},
            {"For once, I don't have anything useful to say.", "That's a rare event.", "I knew you'd appreciate it."},
            {"Nice to have a proper place to rest together.", "Nice to have you admit we're resting.", "Don't make a headline out of it."},
        },
    },
    chair_both = {
        female = {
            {"Two chairs and a moment to ourselves. Look at us.", "Almost like a normal afternoon.", "I missed those more than I expected."},
            {"These chairs aren't matching, but we're coordinated.", "You've got an interesting definition of coordinated.", "We're sitting together. It counts."},
            {"I like looking across at you instead of over my shoulder.", "I can see your face better too.", "That's the whole point."},
            {"If we find coffee, these chairs become a cafe.", "I can look for a kettle.", "I married a resourceful man."},
            {"This chair makes a suspicious noise.", "It seems sturdy enough.", "Then you'll catch me if it isn't."},
            {"We should do this more. Sit down before we're exhausted.", "I'll remind you next time.", "And I'll pretend I didn't need reminding."},
        },
        male = {
            {"A couple of chairs and nobody chasing us. I'll take it.", "You're setting a low bar.", "It's a comfortable one."},
            {"It's good seeing you sit down for a change.", "I could say the same about you.", "Then we're both improving."},
            {"How's that chair holding up?", "Better than the last one.", "Good. I was about to offer mine."},
            {"We could have a conversation like ordinary people.", "What's the first topic?", "How glad I am you're here."},
            {"These chairs have seen a lot of years.", "And somehow they're still useful.", "I respect that."},
            {"No reason to stand when we can sit together.", "Coming from you, that's a declaration.", "You heard me."},
        },
    },
    floor_bed = {
        female = {
            {"One of us found the bed and the other found the floor.", "It's an interesting arrangement.", "I care more that we're resting together."},
            {"That mattress makes this feel almost civilized.", "The floor keeps us humble.", "I suppose we need a bit of both."},
            {"Is the floor getting uncomfortable yet?", "Not too bad so far.", "Then let's trade if either of us needs to."},
            {"I like having you nearby, even on different levels.", "It's not a big gap.", "Not when you're right there."},
            {"One of us has a mattress and one has determination.", "Which one is winning?", "The two of us, for taking a break."},
            {"We're a step apart but still sharing the same quiet minute.", "That sounds about right.", "I like this arrangement more than I expected."},
        },
        male = {
            {"One of us has the bed and one has the floor.", "Want to trade?", "I'm fine as long as we're together."},
            {"The mattress and the floor both have their advantages.", "That's generous to the floor.", "It's easier with your company."},
            {"We can switch if anyone gets stiff.", "We're okay for now.", "Good. Then let's enjoy the quiet."},
            {"Not exactly sitting shoulder to shoulder, are we?", "We're still right here together.", "That's what matters."},
            {"The height difference makes this feel like an interview.", "Then answer honestly. Are you staying?", "For as long as you'd like."},
            {"A bed nearby makes this a pretty good resting spot.", "Even with one of us on the floor?", "Especially since we're both here."},
        },
    },
    floor_sofa = {
        female = {
            {"One of us claimed the sofa and one claimed the floor.", "We've always been good at improvising.", "I mostly like having you here."},
            {"We can talk like this without rushing anywhere.", "Even with the mismatched seating?", "Especially with the mismatched seating."},
            {"The sofa has the high ground, apparently.", "Is that a tactical advantage?", "Only when we argue about the cushions."},
            {"We should trade if the floor gets too cold.", "I can manage a little longer.", "Then promise you'll tell me."},
            {"If we had a blanket, this would be perfect.", "We could look for one later.", "Later. I like the company now."},
            {"A couch and a floor somehow count as a cozy evening.", "It's not a fancy arrangement.", "It's ours for now."},
        },
        male = {
            {"The couch and the floor are both occupied.", "That sounds like a good sign.", "Means we've both stopped to rest."},
            {"It's nice to talk without standing guard every second.", "I thought you'd never say that.", "I meant it."},
            {"That sofa looks decent from here.", "We can take turns.", "As long as we stay here together."},
            {"It feels good to stop in the same room.", "Even with different seats?", "That's not what makes it good."},
            {"One comfortable seat, one patch of floor.", "We could swap in a bit.", "Fair arrangement."},
            {"No need to be side by side to feel close.", "We're only a step apart.", "That's close enough for now."},
        },
    },
    floor_chair = {
        female = {
            {"A chair and a floor. We certainly found different ways to rest.", "Neither of us is standing.", "That is genuine progress."},
            {"We've got the whole high-and-low seating arrangement going.", "Does that make us fancy?", "Only in a very creative sense."},
            {"Should we switch places for a while?", "Only if someone needs a break.", "Let's both speak up if we do."},
            {"We're having a proper conversation at two different heights.", "Keeps things interesting.", "You'd find a way regardless."},
            {"I know that floor can't be comfortable forever.", "It isn't forever.", "Good. I don't want either of us aching tomorrow."},
            {"This reminds me of sitting around talking before all this.", "The furniture was probably better.", "The company wasn't."},
        },
        male = {
            {"We've got one chair and one stretch of floor.", "Want me to find another chair?", "I'd rather stay and talk with you."},
            {"At least we both managed to sit down.", "I'm impressed you noticed.", "Small victories count."},
            {"It's easier to see the doorway from here.", "You don't have to watch every second.", "I know. That's why I'm talking to you."},
            {"We can trade places if the chair gets uncomfortable.", "What about the floor?", "We can trade for that reason too."},
            {"Not exactly a matching set, are we?", "You never cared about matching.", "No. Just about being here."},
            {"We found room for both of us to rest.", "Not exactly a matching arrangement.", "I think it works."},
        },
    },
    floor_furniture = {
        female = {
            {"We found one seat and one stretch of floor.", "Both seem to be working.", "And I like that we're close enough to talk."},
            {"Let's trade places if either of us gets stiff.", "Deal.", "Good. Stay and tell me about your day."},
            {"We're making do with whatever this room offers.", "That's been our talent lately.", "That and keeping each other company."},
            {"I didn't expect a little rest to feel this good.", "Maybe because we stopped together.", "That's probably it."},
            {"The floor isn't comfortable forever, you know.", "We can always swap.", "Then let's remember that."},
            {"Sitting nearby counts, even if the seats don't match.", "I wasn't keeping score.", "Neither am I. I just like you here."},
        },
        male = {
            {"One of us has a seat and the other has the floor.", "It's not exactly fair.", "Fair enough if we're both resting."},
            {"It's nice not to have to be on our feet.", "We always find another task.", "For once, let's not."},
            {"We made a quiet corner out of almost nothing.", "That might be our best trick.", "Works better when you're with me."},
            {"We can change places before anyone gets sore.", "That sounds sensible.", "Even I can manage sensible now and then."},
            {"There's something good about taking a break together.", "Even in a strange room?", "Especially with you here."},
            {"No need for a perfect setup.", "You're settling for this?", "I'm choosing the company."},
        },
    },
    furniture_mix = {
        female = {
            {"We managed to sit together without finding matching seats.", "That's a rare skill.", "We've had a lot of practice improvising."},
            {"Your seat looks comfortable from here.", "Yours isn't bad either.", "Then we're both winning."},
            {"We don't even need the same furniture to feel at home.", "Just the same room.", "And a little time together."},
            {"You look so serious for someone taking a break.", "Habit. I'm working on it.", "I can help with that."},
            {"I could stay here talking to you for ages.", "I'm listening.", "Careful. I'll take you up on that."},
            {"I like this little pause, mismatched seats and all.", "It feels almost normal.", "The good kind of normal."},
        },
        male = {
            {"Different seats, same idea. We're resting.", "That sounded like an official order.", "It's a recommendation."},
            {"You look comfortable over there.", "You could come sit closer.", "I might, once we finish this thought."},
            {"Funny how being in the same room is enough sometimes.", "Some days, more than enough.", "I'm glad this is one of them."},
            {"We didn't plan this break, but I'll take it.", "You plan enough for both of us.", "Fair point."},
            {"The furniture doesn't match. We do.", "Did you just say something sweet?", "Don't get used to it."},
            {"This is a good place to stop for a minute.", "Because it's quiet?", "Because you're here."},
        },
    },
    radio = {
        female = {
            {"Hear that? A real voice coming through the radio.", "Reception isn't perfect, but it's something.", "I like listening with you."},
            {"Do you think they'll play music after this?", "Hard to say. The signal keeps fading.", "Then stay with me and we'll find out."},
            {"I'd forgotten how comforting a radio can sound.", "Even with all that static?", "Especially when you're here to complain about it."},
            {"We should listen a little longer before moving on.", "I'll keep an ear on the outside.", "And I'll keep an ear on the broadcast."},
            {"It's strange hearing normal voices in a world like this.", "Makes the house feel less empty.", "You do that better than any radio."},
            {"If the station cuts out, I'm blaming your antenna skills.", "I haven't touched the antenna.", "Details. I still like listening with you."},
        },
        male = {
            {"That's a decent radio signal for once.", "Don't jinx it.", "Then I'll be quiet and listen with you."},
            {"I missed hearing other voices in the room.", "I'm right here.", "You're the one I was hoping would answer."},
            {"Maybe there's something useful on this frequency.", "Or just something worth hearing.", "Either way, I'm glad we're listening together."},
            {"The reception has a lot of static.", "I can make out some of it.", "Then let's stay a minute and listen."},
            {"It feels almost like an ordinary evening with the radio on.", "Almost.", "The company makes up the difference."},
            {"We don't need to talk over every broadcast.", "You can manage silence?", "With you beside me, yes."},
        },
    },
    tv = {
        female = {
            {"A television that's actually on. That's almost a miracle.", "The picture isn't exactly sharp.", "It'll do. Sit with me a while."},
            {"I remember arguing over what to watch.", "Now we take whatever comes on.", "Still better than watching alone."},
            {"The screen's flickering, but I can't look away.", "Want me to check the antenna?", "Later. I like this little moment."},
            {"We should pretend this is a normal evening at home.", "What are we watching?", "Whatever the signal gives us."},
            {"It's nice having someone to exchange looks with when TV gets odd.", "I saw that too.", "Good. I needed a witness."},
            {"I didn't think I'd miss sitting in front of a television.", "You missed the quiet, too.", "And having you beside me."},
        },
        male = {
            {"The television's on. We could sit for a minute.", "You're not going to ask me to fix it first?", "Only if the picture disappears."},
            {"The signal's rough, but it's something to watch.", "I'm not complaining.", "Neither am I. Not with you here."},
            {"It's good to have an evening that feels a little familiar.", "Even with that screen?", "Even with that screen."},
            {"I used to spend too much time watching TV.", "And now?", "Now I'm just glad we're watching together."},
            {"That picture is a little crooked.", "Don't you dare get up to adjust it.", "All right. I'll stay."},
            {"You can tell me what I missed while I wasn't looking.", "You weren't paying attention?", "I was paying attention to you."},
        },
    },
}
local function safe(fn, fallback)
    local ok, result = pcall(fn)
    if ok then return result end
    if SR.debug then print("[TDDUP SharedRest] read_error=" .. tostring(result)) end
    return fallback
end
local function log(message, always)
    if always or SR.debug then
        local writer = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
        writer("[TDDUP SharedRest v1.1.38] " .. tostring(message))
    end
end
local function activePlayer()
    local player = type(getPlayer) == "function" and safe(function() return getPlayer() end, nil) or nil
    if not player and type(getSpecificPlayer) == "function" then
        player = safe(function() return getSpecificPlayer(0) end, nil)
    end
    return player
end
local function worldHours()
    local gt = type(getGameTime) == "function"
        and safe(function() return getGameTime() end, nil) or nil
    if gt and gt.getWorldAgeHours then
        local value = tonumber(safe(function() return gt:getWorldAgeHours() end, nil))
        if value then return value end
    end
    return (tonumber(S.minuteCounter) or 0) / 60
end
local function getMemory()
    local root = ModData and type(ModData.getOrCreate) == "function"
        and safe(function() return ModData.getOrCreate(MEMORY_KEY) end, nil) or nil
    if type(root) ~= "table" then
        SR.fallbackMemory = SR.fallbackMemory or {}
        root = SR.fallbackMemory
    end
    root.pairs = type(root.pairs) == "table" and root.pairs or {}
    return root
end
local function transmit()
    if ModData and type(ModData.transmit) == "function" then
        safe(function() ModData.transmit(MEMORY_KEY) end, nil)
    end
end
local function pairMemory(pair)
    local root = getMemory()
    local id = tostring(pair and pair.pairId or "active_pair")
    if type(root.pairs[id]) ~= "table" then root.pairs[id] = {} end
    local m = root.pairs[id]
    m.bags = type(m.bags) == "table" and m.bags or {}
    m.lastIndex = type(m.lastIndex) == "table" and m.lastIndex or {}
    m.lastCategoryAt = type(m.lastCategoryAt) == "table" and m.lastCategoryAt or {}
    m.lastGlobalAt = tonumber(m.lastGlobalAt) or -100000
    m.lastRestAt = tonumber(m.lastRestAt) or -100000
    m.lastMediaAt = tonumber(m.lastMediaAt) or -100000
    return m
end
S.seed = tonumber(S.seed) or 317
local function randomIndex(n)
    if n <= 1 then return 1 end
    if type(ZombRand) == "function" then
        local r = tonumber(safe(function() return ZombRand(n) end, nil))
        if r and r >= 0 and r < n then return math.floor(r) + 1 end
    end
    -- Do not call math.random; previous game builds have omitted it.
    S.seed = (S.seed * 16807) % 2147483647
    return math.floor(S.seed % n) + 1
end
local function nextExchange(m, key, pool)
    local bag = m.bags[key]
    local seen = {}
    if type(bag) == "table" then
        for i = 1, #bag do
            local v = tonumber(bag[i])
            if not v or v ~= math.floor(v) or v < 1 or v > #pool or seen[v] then
                bag = nil
                break
            end
            seen[v] = true
        end
    end
    if type(bag) ~= "table" or #bag == 0 then
        bag = {}
        for i = 1, #pool do bag[i] = i end
        for i = #bag, 2, -1 do
            local j = randomIndex(i)
            bag[i], bag[j] = bag[j], bag[i]
        end
        local last = tonumber(m.lastIndex[key])
        if #bag > 1 and bag[1] == last then
            local position = 1 + randomIndex(#bag - 1)
            bag[1], bag[position] = bag[position], bag[1]
        end
        m.bags[key] = bag
    end
    local idx = table.remove(bag, 1)
    return idx, pool[idx], bag
end
local function pairAndRoles()
    local identity = WolfBond.BondIdentity
    local pd = WolfBond.PairedDialogue
    local pair = identity and type(identity.getActivePairRecord) == "function"
        and safe(function() return identity.getActivePairRecord() end, nil) or nil
    local player = activePlayer()
    if not pair or not player or not pd or type(pd.resolveSpeaker) ~= "function" then
        return nil, nil, nil, nil, nil
    end
    local a = safe(function() return pd.resolveSpeaker(pair, "spouseA") end, nil)
    local b = safe(function() return pd.resolveSpeaker(pair, "spouseB") end, nil)
    if not a or not b or a == b then return nil, nil, nil, nil, nil end
    if a == player then return pair, a, b, "spouseB", "spouseA" end
    if b == player then return pair, b, a, "spouseA", "spouseB" end
    return nil, nil, nil, nil, nil
end
local function coords(actor)
    return safe(function()
        return actor:getX(), actor:getY(), actor:getZ()
    end, nil)
end
local function distanceSquared(a, b)
    local info = safe(function()
        local dx, dy = a:getX() - b:getX(), a:getY() - b:getY()
        local dz = a:getZ() - b:getZ()
        return {d2 = dx * dx + dy * dy, dz = math.abs(dz)}
    end, nil)
    return info and info.d2 or 100000, info and info.dz or 1000
end
local function actorSquare(actor)
    return actor and safe(function() return actor:getSquare() end, nil) or nil
end
local function validPairActors(a, b)
    if not a or not b or a == b then return false, "missing_pair" end
    if safe(function() return a:isDead() end, true)
        or safe(function() return b:isDead() end, true) then
        return false, "dead"
    end
    if safe(function() return a:isAsleep() end, true)
        or safe(function() return b:isAsleep() end, true) then
        return false, "asleep"
    end
    if safe(function() return a:getVehicle() end, nil)
        or safe(function() return b:getVehicle() end, nil) then
        return false, "vehicle"
    end
    local d2, dz = distanceSquared(a, b)
    if dz > 0.1 or d2 > SEATING_DISTANCE_SQUARED then
        return false, "not_together"
    end
    if not actorSquare(a) or not actorSquare(b) then
        return false, "square_missing"
    end
    return true, "ready"
end
local function objectLabel(obj)
    if not obj then return "" end
    local parts = {}
    local methods = {"getName", "getObjectName", "getSpriteName"}
    for i = 1, #methods do
        local method = methods[i]
        if obj[method] then
            parts[#parts + 1] = tostring(safe(function() return obj[method](obj) end, "") or "")
        end
    end
    local prop = safe(function()
        return obj:getProperties()
    end, nil)
    if prop and prop.Val then
        for _, key in ipairs({"CustomName", "GroupName"}) do
            local value = safe(function() return prop:Val(key) end, nil)
            if value then parts[#parts + 1] = tostring(value) end
        end
    end
    return string.lower(table.concat(parts, " "))
end
local function posture(actor)
    -- Read-only flags: NEVER set or clear seated or animation state.
    if safe(function() return actor:isSitOnGround() end, false) == true then
        return "floor", "sit_on_ground"
    end
    if safe(function() return actor:isSittingOnFurniture() end, false) ~= true then
        return nil, "not_seated"
    end
    local obj = safe(function() return actor:getSitOnFurnitureObject() end, nil)
    local label = objectLabel(obj)
    if label:find("bedding", 1, true) or label:find("bed", 1, true)
        or label:find("mattress", 1, true) or label:find("bunk", 1, true) then
        return "bed", label
    end
    if label:find("sofa", 1, true) or label:find("couch", 1, true)
        or label:find("loveseat", 1, true) or label:find("settee", 1, true) then
        return "sofa", label
    end
    if label:find("chair", 1, true) or label:find("stool", 1, true)
        or label:find("armchair", 1, true) or label:find("recliner", 1, true)
        or label:find("bench", 1, true) then
        return "chair", label
    end
    -- A generic Build 42 seating tile alone is NOT proof it's a sofa.
    return "furniture", label ~= "" and label or "unlabeled_furniture"
end
local function seatingCategory(a, b)
    local ap, ad = posture(a)
    local bp, bd = posture(b)
    if not ap or not bp then return nil, ap, bp, ad, bd end
    if ap == "floor" and bp == "floor" then return "floor_both", ap, bp, ad, bd end
    if ap == "floor" or bp == "floor" then
        local item = ap == "floor" and bp or ap
        if item == "bed" then return "floor_bed", ap, bp, ad, bd end
        if item == "sofa" then return "floor_sofa", ap, bp, ad, bd end
        if item == "chair" then return "floor_chair", ap, bp, ad, bd end
        return "floor_furniture", ap, bp, ad, bd
    end
    if ap == bp and ap ~= "furniture" then
        return ap .. "_both", ap, bp, ad, bd
    end
    return "furniture_mix", ap, bp, ad, bd
end
local function safeSquareObjects(square)
    local objects = square and safe(function() return square:getObjects() end, nil) or nil
    if not objects then return nil, 0 end
    local count = tonumber(safe(function() return objects:size() end, nil))
    if not count then return nil, 0 end
    return objects, math.min(count, 100)
end
local function candidateDevice(a, b)
    -- A TV must be in the same room as BOTH spouses. Radios are also limited
    -- to the shared room to avoid reacting to a nearby unit behind a wall.
    local sqA, sqB = actorSquare(a), actorSquare(b)
    local roomA = sqA and safe(function() return sqA:getRoom() end, nil) or nil
    local roomB = sqB and safe(function() return sqB:getRoom() end, nil) or nil
    if roomA ~= roomB then return nil, "different_rooms" end
    local cell = type(getCell) == "function"
        and safe(function() return getCell() end, nil) or nil
    if not cell or not cell.getGridSquare then return nil, "cell_unavailable" end
    local center = safe(function()
        return {x=math.floor((a:getX() + b:getX()) * 0.5),
            y=math.floor((a:getY() + b:getY()) * 0.5),
            z=math.floor(a:getZ())}
    end, nil)
    if not center then return nil, "coords_unavailable" end
    local centerX, centerY, level = center.x, center.y, center.z
    local foundRadio = false
    local examined = 0
    for x = centerX - MEDIA_SCAN_RADIUS, centerX + MEDIA_SCAN_RADIUS do
        for y = centerY - MEDIA_SCAN_RADIUS, centerY + MEDIA_SCAN_RADIUS do
            local sq = safe(function() return cell:getGridSquare(x, y, level) end, nil)
            if sq then
                local room = safe(function() return sq:getRoom() end, nil)
                if room == roomA then
                    local dxA, dyA = x + 0.5 - a:getX(), y + 0.5 - a:getY()
                    local dxB, dyB = x + 0.5 - b:getX(), y + 0.5 - b:getY()
                    if dxA * dxA + dyA * dyA <= MEDIA_DISTANCE_SQUARED
                        and dxB * dxB + dyB * dyB <= MEDIA_DISTANCE_SQUARED then
                        local objects, count = safeSquareObjects(sq)
                        for i = 0, count - 1 do
                            local object = safe(function() return objects:get(i) end, nil)
                            local data = object and object.getDeviceData
                                and safe(function() return object:getDeviceData() end, nil) or nil
                            if data and data.getIsTurnedOn
                                and safe(function() return data:getIsTurnedOn() end, false) == true then
                                examined = examined + 1
                                local isTV = safe(function() return data:getIsTelevision() end, nil)
                                if isTV == nil then
                                    isTV = safe(function() return data:isTelevision() end, false)
                                end
                                if isTV == true then
                                    return "tv", "powered_tv_in_shared_room"
                                end
                                -- A muted radio is not a listening experience.
                                local volume = tonumber(safe(function() return data:getDeviceVolume() end, 1)) or 1
                                if volume > 0.01 then foundRadio = true end
                            end
                        end
                    end
                end
            end
        end
    end
    if foundRadio then return "radio", "powered_radio_in_shared_room" end
    return nil, examined > 0 and "no_listenable_device" or "no_active_device"
end
local function threatNear(actor)
    local cell = type(getCell) == "function" and safe(function() return getCell() end, nil) or nil
    local zombies = cell and cell.getZombieList
        and safe(function() return cell:getZombieList() end, nil) or nil
    if not zombies then return false end
    local size = tonumber(safe(function() return zombies:size() end, 0)) or 0
    for i = 0, size - 1 do
        local zombie = safe(function() return zombies:get(i) end, nil)
        if zombie and safe(function() return not zombie:isDead() end, false) and not WolfBond.DialogueExtension.protectedActor(zombie) then
            local near = safe(function()
                local dx, dy = zombie:getX() - actor:getX(), zombie:getY() - actor:getY()
                return math.abs(zombie:getZ() - actor:getZ()) <= 0.1
                    and dx * dx + dy * dy <= ZOMBIE_DISTANCE_SQUARED
            end, false)
            if near then return true end
        end
    end
    return false
end
local function candidate()
    local pair, controlled, spouse, spouseRole, controlledRole = pairAndRoles()
    if not pair then return nil, "no_active_pair" end
    local valid, reason = validPairActors(controlled, spouse)
    if not valid then return nil, reason end
    local moving = safe(function() return controlled:isMoving() end, false) == true
        or safe(function() return spouse:isMoving() end, false) == true
    local media, mediaReason
    if not moving then
        media, mediaReason = candidateDevice(controlled, spouse)
    end
    if media then
        return {kind=media, group="media", pair=pair,
            controlled=controlled, spouse=spouse,
            speaker=spouseRole, reply=controlledRole}, mediaReason
    end
    local kind, ap, bp, ad, bd = seatingCategory(controlled, spouse)
    if not kind then return nil, "not_both_seated:" .. tostring(ap) .. "/" .. tostring(bp) end
    return {kind=kind, group="rest", pair=pair,
        controlled=controlled, spouse=spouse,
        speaker=spouseRole, reply=controlledRole, postureA=ap,
        postureB=bp, furnitureA=ad, furnitureB=bd}, "both_seated"
end
local function canSpeak(c)
    if SR.enabled == false then return false, "disabled" end
    local cfg = WolfBond.Config or {}
    if cfg.pairedDialogueEnabled == false or cfg.chatterFrameworkEnabled == false
        or cfg.chatterTriggersEnabled == false then
        return false, "dialogue_disabled"
    end
    if not c then return false, "no_candidate" end
    local pd, cf = WolfBond.PairedDialogue, WolfBond.ChatterFramework
    if not pd or type(pd.registerScene) ~= "function" or not cf
        or type(cf.playScene) ~= "function" then
        return false, "framework_missing"
    end
    if pd.isPassiveOrderSpeechSuspended
        and safe(function() return pd.isPassiveOrderSpeechSuspended() end, true) then
        return false, "passive_order_suspended"
    end
    local care = WolfBond.PartnerCare and WolfBond.PartnerCare.state or nil
    if care and care.active == true then return false, "partner_care_active" end
    local household = TDDUPHousehold and TDDUPHousehold.state or nil
    if household and household.active == true then return false, "household_active" end
    if pd.isDialogueBusy and safe(function() return pd.isDialogueBusy() end, true) then
        return false, "dialogue_busy"
    end
    if not pd.isSceneProximityOk
        or safe(function() return pd.isSceneProximityOk(c.pair) end, false) ~= true then
        return false, "proximity_guard"
    end
    if threatNear(c.controlled) or threatNear(c.spouse) then
        return false, "threat_nearby"
    end
    return true, "ready"
end
function SR.play(kind, opts)
    opts = opts or {}
    local c = opts.candidate
    if not c and opts.manual == true then
        -- Preview still needs a real, nearby, safe married pair, but doesn't
        -- require performing a sit/TV action just to inspect a dialogue pool.
        local pair, player, spouse, speaker, reply = pairAndRoles()
        if not pair then return false, "no_active_pair" end
        local valid, why = validPairActors(player, spouse)
        if not valid then return false, why end
        c = {pair=pair, controlled=player, spouse=spouse,
            speaker=speaker, reply=reply}
    elseif not c then
        local found, reason = candidate()
        if not found then return false, reason end
        c = found
    end
    if kind then
        if not DECKS[kind] then return false, "unknown_category" end
        if opts.manual ~= true and kind ~= c.kind then return false, "context_changed" end
        if opts.manual == true then
            c = {kind=kind, group=(kind == "radio" or kind == "tv") and "media" or "rest",
                pair=c.pair, controlled=c.controlled, spouse=c.spouse,
                speaker=c.speaker, reply=c.reply}
        end
    end
    kind = c.kind
    local ready, reason = canSpeak(c)
    if not ready then return false, reason end
    local now = worldHours()
    local m = pairMemory(c.pair)
    if opts.manual ~= true then
        if now - m.lastGlobalAt < GLOBAL_COOLDOWN then return false, "global_cooldown" end
        local groupAt = c.group == "media" and m.lastMediaAt or m.lastRestAt
        local required = c.group == "media" and MEDIA_COOLDOWN or REST_COOLDOWN
        if now - groupAt < required then return false, "group_cooldown" end
        if now - (tonumber(m.lastCategoryAt[kind]) or -100000) < CATEGORY_COOLDOWN then
            return false, "category_cooldown"
        end
    end
    local woman = safe(function() return c.spouse:isFemale() end, false) == true
    local voice = woman and "female" or "male"
    local pool = DECKS[kind] and DECKS[kind][voice]
    if type(pool) ~= "table" or #pool == 0 then return false, "no_dialogue_pool" end
    local key = kind .. "::" .. voice
    local idx, lines, bag = nextExchange(m, key, pool)
    if not lines then return false, "shuffle_failed" end
    local pd, cf = WolfBond.PairedDialogue, WolfBond.ChatterFramework
    local id = "tddup_shared_rest_media_" .. kind
    local scene = {
        category = "bond",
        subcategory = "shared_rest_media_" .. kind,
        source = "TDDUP_SharedRestMedia_v1.1.38",
        severity = 1,
        adultPartnerOnly = true,
        familyCareAllowed = false,
        cooldownMinutes = 0,
        ideaCooldownMinutes = 0,
        oncePerPair = false,
        timingMode = "fixed",
        startDelayTicks = 55,
        lineSpacingTicks = 370,
        pauseAfter = 170,
        lines = {
            {speaker=c.speaker, text=lines[1]},
            {speaker=c.reply, text=lines[2]},
            {speaker=c.speaker, text=lines[3]},
        },
    }
    local registered = safe(function() return pd.registerScene(id, scene) end, false)
    if registered ~= true then
        table.insert(bag, 1, idx)
        return false, "scene_registration_failed"
    end
    local ok, played, why = pcall(cf.playScene, id, {
        pairRecord=c.pair, clearExisting=false, startDelayTicks=55,
    })
    if not ok or played ~= true then
        table.insert(bag, 1, idx)
        return false, ok and tostring(why or "rejected") or "scene_error:" .. tostring(played)
    end
    m.lastIndex[key] = idx
    if opts.manual ~= true then
        m.lastGlobalAt = now
        if c.group == "media" then m.lastMediaAt = now
        else m.lastRestAt = now end
        m.lastCategoryAt[kind] = now
    end
    transmit()
    S.played = (tonumber(S.played) or 0) + 1
    S.lastPlayed = kind
    S.lastReason = "played"
    log("EXCHANGE category=" .. kind .. " voice=" .. voice
        .. " speaker=" .. tostring(c.speaker) .. " pair="
        .. tostring(c.pair.pairId or "?"), true)
    return true, "queued"
end
function SR.observeMinute()
    S.minuteCounter = (tonumber(S.minuteCounter) or 0) + 1
    if SR.enabled == false then return end
    local c, reason = candidate()
    S.lastObservedReason = reason
    S.currentKind = c and c.kind or nil
    if not c then
        S.signature = nil
        S.stableMinutes = 0
        return
    end
    local signature = tostring(c.pair.pairId or "pair") .. ":" .. tostring(c.kind)
    if signature ~= S.signature then
        S.signature = signature
        S.stableMinutes = 1
    else
        S.stableMinutes = math.min((tonumber(S.stableMinutes) or 0) + 1, 999)
    end
    if S.stableMinutes < MIN_STABLE_MINUTES then return end
    local ok, why = SR.play(c.kind, {candidate=c})
    S.lastReason = tostring(why)
    if SR.debug and not ok and S.lastBlocked ~= (signature .. ":" .. tostring(why)) then
        S.lastBlocked = signature .. ":" .. tostring(why)
        log("DEFERRED category=" .. c.kind .. " reason=" .. tostring(why))
    end
    if ok then S.lastBlocked = nil end
end
function SR.status()
    local c, reason = candidate()
    local aPost, bPost, aDetail, bDetail
    if c then aPost, aDetail = posture(c.controlled)
        bPost, bDetail = posture(c.spouse)
    end
    local out = {
        version=SR.version, enabled=SR.enabled, detected=c and c.kind or nil,
        observationReason=reason, lastReason=S.lastReason,
        stableMinutes=S.stableMinutes or 0, played=S.played or 0,
        lastPlayed=S.lastPlayed,
        controlledPosture=aPost, spousePosture=bPost,
        controlledFurniture=aDetail, spouseFurniture=bDetail,
    }
    log("STATUS detected=" .. tostring(out.detected)
        .. " reason=" .. tostring(out.observationReason)
        .. " lastBlock=" .. tostring(out.lastReason)
        .. " stableMinutes=" .. tostring(out.stableMinutes)
        .. " played=" .. tostring(out.played)
        .. " posture=" .. tostring(out.controlledPosture)
        .. "/" .. tostring(out.spousePosture)
        .. " furniture=" .. tostring(out.controlledFurniture)
        .. "/" .. tostring(out.spouseFurniture), true)
    return out
end
_G.TDDUPSharedChatter_Status = function() return SR.status() end
_G.TDDUPSharedChatter_Test = function(category)
    return SR.play(category, {manual=true})
end
_G.TDDUPSharedChatter_Enable = function(enabled)
    SR.enabled = enabled == true
    log("enabled=" .. tostring(SR.enabled), true)
    return SR.enabled
end
if Events and Events.EveryOneMinute and Events.EveryOneMinute.Add then
    Events.EveryOneMinute.Add(SR.observeMinute)
    SR._registered = true
end
log("loaded dialogueOnly=true observer=EveryOneMinute animationWrites=false"
    .. " mediaPowerReadOnly=true categories=11")
