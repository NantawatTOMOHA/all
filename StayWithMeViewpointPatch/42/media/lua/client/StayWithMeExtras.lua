--[[
    Stay With Me: Sim Life - little life extras.
      * Good morning / good night when you wake up and go to bed.
      * Reads on the sofa when the TV is off (page turns, the odd comment).
      * Pets: at home they go and fuss over your animals now and then.
      * Comfort: they check on you when you're sad, stressed, scared or in pain.
    All chit-chat follows the "Chatty" option. Works for he / she / they.
]]
require "StayWithMeChill"

local C = SWMChill
local X = {}
SWMExtras = X

local function body() if Bridge and Bridge.alive and Bridge.alive() then return Bridge.body end end
local function now() return (Bridge and Bridge.time) or 0 end
local function secs(s) return math.floor(s * 60) end
local function pick(t) return t[1 + ZombRand(#t)] end
local function chatty() return not (SWMChatty and not SWMChatty()) end
local function say(t) if not chatty() then return end if C.say then C.say(t) end end
local function joined() return not (SWMLife and SWMLife.met and not SWMLife.met()) end
local function near(p, b, r)
    return math.abs(p:getZ() - b:getZ()) < 1 and (p:getX() - b:getX()) ^ 2 + (p:getY() - b:getY()) ^ 2 < r * r
end
local function hours() local h = 0 pcall(function() h = getGameTime():getWorldAgeHours() end) return h end
local function danger(b) local d = false pcall(function() d = BridgeTask.dangerNear(b) end) return d end

-- ------------------------------------------------------------- good morning / good night
local NIGHT = { "Night night.", "Sleep tight. I'll keep an ear out.", "Goodnight. Don't let the zombies bite.",
                "Sweet dreams.", "Night. See you in the morning.", "Finally, bed. Goodnight." }
local MORNING = { "Morning, sleepyhead!", "Good morning! Sleep okay?", "Rise and shine!", "Morning. Still alive, then.",
                  "Morning! I'll get the kettle on. ...If we had a kettle.", "You snore, you know that?" }
local LATE = { "Afternoon, more like!", "Wow, you slept forever.", "Look who's finally up!" }
-- when you're together
local NIGHT_T = { "Night, love.", "Come here, you. Night.", "Sleep well, gorgeous.", "Night. I'm right here." }
local MORNING_T = { "Morning, love.", "Morning, gorgeous.", "Hey you. Sleep well?", "Five more minutes together?" }
local function together() return C.relationship and C.relationship() == "together" end
local wasAsleep, sleptAt = nil, 0
local sleepTick = 0
Events.OnTick.Add(function()
    sleepTick = sleepTick + 1
    if (sleepTick + 345) % 60 ~= 0 then return end
    local p, b = getPlayer(), body()
    if not p then return end
    local asleep = false pcall(function() asleep = p:isAsleep() end)
    if wasAsleep == nil then wasAsleep = asleep return end
    if asleep ~= wasAsleep and b and joined() and near(p, b, 15) and not danger(b) then
        if asleep then
            sleptAt = hours()
            say(pick((together() and ZombRand(2) == 0) and NIGHT_T or NIGHT))
        else
            local h = 8 pcall(function() h = getGameTime():getHour() end)
            say(pick(h >= 12 and LATE or ((together() and ZombRand(2) == 0) and MORNING_T or MORNING)))
        end
    end
    wasAsleep = asleep
end)

-- ------------------------------------------------------------- reading on the sofa (TV off)
local READ = { "This book's actually good.", "Ooh, plot twist.", "Shh, I'm at a good bit.", "Who reads the last page first? ...Me.",
               "This author really hates zombies.", "One more chapter." }
local readTick, nextPage, nextLine = 0, 0, 0
Events.OnTick.Add(function()
    readTick = readTick + 1
    if (readTick + 358) % 30 ~= 0 then return end
    -- sat on the sofa, or sat down for a rest anywhere (a chair, the edge of a bed): a book, not just staring
    local inBed = C.act == "rest" and now() < (C.inBedUntil or 0)
    if not C.on or (C.act ~= "couch" and C.act ~= "rest") or not (C.sitting or inBed) or C.tvSit or C.tvMine then return end
    -- only when they're really sat down (not stood about somewhere)
    local b = body()
    if not b or not (C.sittingNow and C.sittingNow(b)) then return end
    local t = now()
    if t >= nextPage then
        nextPage = t + secs(12 + ZombRand(15))
        if C.sfx then C.sfx(ZombRand(3) == 0 and "PageFlipMagazine" or "PageFlipBook") end   -- C.sfx is silent on "Keep it down"
    end
    if t >= nextLine then
        nextLine = t + secs(90 + ZombRand(90))
        if ZombRand(3) == 0 then say(pick(READ)) end
    end
end)

-- ------------------------------------------------------------- pets (an activity at home)
local PET = { "Who's a good one? You are!", "Hello, little friend.", "Aww, look at you.", "You're the best thing in this whole apocalypse.",
              "Did you miss me?", "Don't tell the others, but you're my favourite." }
-- lines for each kind of animal
local PETS = {
    { keys = { "chick", "hen", "rooster", "chicken" }, lines = { "Bawk bawk! ...Did I say that right?", "Any eggs for us today?",
        "Look at those little feet.", "You're a fluffy little dinosaur, you know that?", "Who's the best hen? You are." } },
    { keys = { "turkey", "gobbler" }, lines = { "Gobble gobble to you too.", "You're not getting eaten. Promise. ...Probably.", "Fancy feathers!" } },
    { keys = { "cow", "bull", "calf", "heifer", "steer" }, lines = { "Moo! Hello, big girl.", "Who's a good cow?", "Got any milk for us?",
        "You're so gentle for someone so big.", "Look at those eyelashes." } },
    { keys = { "pig", "sow", "boar", "piglet", "hog" }, lines = { "Oink oink! Hello, piggy.", "Who's a muddy one? You are!",
        "You're smarter than half the people I knew.", "Snout boops for everyone." } },
    { keys = { "sheep", "ewe", "ram", "lamb" }, lines = { "Baa! Look at all that wool.", "You're like a walking cloud.",
        "Soft. So soft.", "We'll get you a haircut soon." } },
    { keys = { "rab", "bunny", "hare" }, lines = { "Hello, little bunny.", "Look at those ears!", "Nose wiggles! Do it again.", "Don't hop off now." } },
    { keys = { "goat", "kid", "billy", "nanny" }, lines = { "Don't eat my shirt.", "You're a little troublemaker, aren't you?", "Maa! Hello." } },
    { keys = { "deer", "doe", "stag", "fawn", "buck" }, lines = { "Easy... easy... aren't you beautiful.", "Shh, don't run off." } },
    { keys = { "mouse", "rat" }, lines = { "Okay, you're kind of cute. Kind of.", "Little whiskers!" } },
    { keys = { "dog", "puppy", "cat", "kitten" }, lines = { "Who's a good boy? Who's a good girl?", "Belly rubs!", "You're the best." } },
}
local function petLines(a)
    local ty = ""
    pcall(function() ty = tostring(a:getAnimalType() or "") end)
    if ty == "" then pcall(function() ty = tostring(a:getBreed():getName() or "") end) end
    ty = ty:lower()
    for _, e in ipairs(PETS) do
        for _, k in ipairs(e.keys) do if ty:find(k, 1, true) then return e.lines end end
    end
    return PET
end
local function animalsNear(cx, cy, cz, r)
    local list = {}
    local cell = getCell()
    for z = math.max(0, cz - 1), cz + 1 do
        for x = cx - r, cx + r do
            for y = cy - r, cy + r do
                local sq = cell:getGridSquare(x, y, z)
                if sq then
                    pcall(function()
                        local an = sq:getAnimals()
                        if an then for i = 0, an:size() - 1 do list[#list + 1] = an:get(i) end end
                    end)
                end
            end
        end
    end
    return list
end
X.animalsNear = animalsNear

local function petActivity()
    if not C.cx or not C.A then return false end
    local list = animalsNear(C.cx, C.cy, C.cz, 20)
    if #list == 0 then return false end
    local a = pick(list)
    local sq = nil pcall(function() sq = a:getSquare() end)
    if not sq then return false end
    -- a free square beside the animal
    local cell, spot = getCell(), nil
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, -1 } }) do
        local s2 = cell:getGridSquare(sq:getX() + d[1], sq:getY() + d[2], sq:getZ())
        if s2 and s2:isFree(false) and not sq:isBlockedTo(s2) then spot = s2 break end
    end
    if not spot then return false end
    return C.walkThen(spot, function()
        pcall(function() C.faceXY(a:getX(), a:getY()) end)
        local lines = petLines(a)
        say(pick(lines))
        C.poseFor("LootLow", 6 + ZombRand(6))
        C.after = function()
            if ZombRand(2) == 0 then say(pick(lines)) end
            C.poseFor("Stand", 1)
        end
    end)
end
local function hookPets()
    if not (C.A and C.rawWeights) or C.SWMPetsHooked then return C.A ~= nil end
    C.SWMPetsHooked = true
    C.A.pet = petActivity
    local base = C.rawWeights
    C.rawWeights = function(...)
        local list = base(...)
        local any = C.cx and #animalsNear(C.cx, C.cy, C.cz, 20) > 0
        list[#list + 1] = { "pet", any and 10 or 0 }
        return list
    end
    return true
end
if not hookPets() then Events.OnGameStart.Add(hookPets) end

-- ------------------------------------------------------------- comfort you
local COMFORT = {
    sad    = { "Hey. You okay? You've gone quiet.", "Come here. It's going to be alright.", "I know. It's a lot. I'm here.",
               "We've still got each other, yeah?" },
    stress = { "Breathe. In... and out. We're okay.", "You look wound up. Sit with me a minute?", "One thing at a time. We've got this." },
    scared = { "Hey, hey. Look at me. You're safe.", "I've got your back. Always.", "It's okay. They're gone. I'm right here." },
    pain   = { "You're hurting. Let me help.", "Easy, easy. Take it slow.", "Does it hurt much? Don't be a hero." },
}
local function level(p, name)
    local v = 0
    pcall(function() v = p:getMoodles():getMoodleLevel(MoodleType[name]) end)
    return v or 0
end
local cTick, cool = 0, {}
Events.OnTick.Add(function()
    cTick = cTick + 1
    if (cTick + 371) % 120 ~= 0 then return end
    local p, b = getPlayer(), body()
    if not p or not b or not joined() or not chatty() then return end
    if not near(p, b, 12) or danger(b) or p:getVehicle() then return end
    local asleep = false pcall(function() asleep = p:isAsleep() end)
    if asleep or (SWMWorkout and SWMWorkout.on) then return end
    local kind = nil
    if level(p, "PANIC") >= 2 then kind = "scared"
    elseif level(p, "PAIN") >= 2 then kind = "pain"
    elseif level(p, "UNHAPPY") >= 2 then kind = "sad"
    elseif level(p, "STRESS") >= 2 then kind = "stress" end
    if not kind then return end
    local h = hours()
    if h < (cool[kind] or 0) then return end
    cool[kind] = h + 2 + ZombRand(3)          -- not nagging: every few hours at most
    -- at home: they stop what they're doing and come over
    if C.on and not C.tvRun and not C.alarm and C.walkThen then
        local cell, spot = getCell(), nil
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local s2 = cell:getGridSquare(math.floor(p:getX()) + d[1], math.floor(p:getY()) + d[2], math.floor(p:getZ()))
            if s2 and s2:isFree(false) then spot = s2 break end
        end
        if spot then
            pcall(C.endActivity)
            C.act = "comfort"
            C.walkThenAny(spot, function()
                pcall(function() C.faceXY(p:getX(), p:getY()) end)
                say(pick(COMFORT[kind]))
                pcall(function() if C.voiceAny then C.voiceAny({ "CheereeSigh", "AgreeableUHU", "LikeHMM", "CuriousOH" }) end end)
                C.poseFor("Stand", 4)
            end)
            return
        end
    end
    say(pick(COMFORT[kind]))
end)

-- an animal turns up while they're sat down: they notice it and stay put
local seenAnimals, aTick = {}, 0
Events.OnTick.Add(function()
    aTick = aTick + 1
    if (aTick + 384) % 90 ~= 0 then return end
    local b = body()
    if not b or not C.on or not C.sitting or not (C.sittingNow and C.sittingNow(b)) then return end
    for _, a in ipairs(animalsNear(math.floor(b:getX()), math.floor(b:getY()), math.floor(b:getZ()), 6)) do
        if not seenAnimals[a] then
            seenAnimals[a] = true
            say(pick(petLines(a)))
            return
        end
    end
end)

print("[SWMExtras] ready: morning/night, reading, pets, comfort")

-- ------------------------------------------------------------- under the hood
-- You open a car's mechanics (hood up): they wander over in words, then give their take on it.
X.hood = {
    look  = { "What's wrong with it?", "Is it any good?", "Can you fix it?", "Ooh, what are we looking at?",
              "Please tell me it runs.", "Well? Is it a goer?" },
    good  = { "Looks alright to me. Let's take it!", "That engine looks pretty healthy.", "Nice. This one's a keeper.",
              "Not bad at all. I call shotgun." },
    fix   = { "Bit rough, but fixable, right?", "It's seen better days. You can sort that, can't you?",
              "Needs some love. Got any parts?", "Bit of work and it'll be fine." },
    bad   = { "That engine's a wreck.", "Yeah... I wouldn't trust that to get us home.", "Is that smoke? That's not good.",
              "Honestly? Scrap it." },
    none  = { "There's no engine in it. We're not going anywhere.", "Uh... where's the engine?" },
    gas   = { "Tank's empty too.", "No fuel, by the way." },
    batt  = { "Battery's flat as well.", "Battery's dead. Great." },
}
local hoodSaidAt = -1e9
local function hoodNear(char)
    if not joined() or char ~= getPlayer() then return nil end
    local inCar = false pcall(function() inCar = char:getVehicle() ~= nil end)
    if inCar then return nil end   -- mechanics from the driver's seat: she's not looking under the hood
    local b = body() if not b or danger(b) then return nil end
    if not near(char, b, 10) then return nil end
    return b
end
local function hoodVerdict(v)
    local H = X.hood
    local eng, gas, batt = nil, nil, nil
    pcall(function() local p = v:getPartById("Engine") if p and p:getInventoryItem() then eng = p:getCondition() end end)
    pcall(function() local p = v:getPartById("GasTank") if p then gas = p:getContainerContentAmount() end end)
    pcall(function() local p = v:getPartById("Battery") local it = p and p:getInventoryItem() batt = it and it:getCurrentUsesFloat() or 0 end)
    local line
    if eng == nil or eng <= 0 then line = pick(H.none)
    elseif eng < 35 then line = pick(H.bad)
    elseif eng < 70 then line = pick(H.fix)
    else line = pick(H.good) end
    if eng and eng > 0 then
        if gas ~= nil and gas <= 0 and ZombRand(2) == 0 then line = line .. " " .. pick(H.gas)
        elseif batt ~= nil and batt < 0.1 and ZombRand(2) == 0 then line = line .. " " .. pick(H.batt) end
    end
    return line
end
local function hookHood()
    if not ISOpenMechanicsUIAction or ISOpenMechanicsUIAction.SWMHooked then return ISOpenMechanicsUIAction ~= nil end
    ISOpenMechanicsUIAction.SWMHooked = true
    local baseStart, basePerform = ISOpenMechanicsUIAction.start, ISOpenMechanicsUIAction.perform
    function ISOpenMechanicsUIAction:start(...)
        pcall(function()
            if hoodNear(self.character) and now() - hoodSaidAt > secs(90) then say(pick(X.hood.look)) end
        end)
        return baseStart(self, ...)
    end
    function ISOpenMechanicsUIAction:perform(...)
        local v, char = self.vehicle, self.character
        local r = basePerform(self, ...)
        pcall(function()
            if v and hoodNear(char) and now() - hoodSaidAt > secs(90) then
                hoodSaidAt = now()
                say(hoodVerdict(v))
            end
        end)
        return r
    end
    return true
end
if not hookHood() then Events.OnGameStart.Add(hookHood) end
