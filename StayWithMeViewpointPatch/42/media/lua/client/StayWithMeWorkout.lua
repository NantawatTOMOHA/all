--[[
    Stay With Me: Sim Life - work out together.
    The ONLY time they use gym kit is with you: when you work out, they drop everything and join in.
    Treadmill nearby: they run on it. Weight bench / weights: they lift. Otherwise floor work:
    sit-ups, push-ups, squats, burpees (often copying what you're doing).
    Stops when you stop. Works at home and when they're following you. He / she / they.
]]
require "StayWithMeChill"

local C = SWMChill
local W = { on = false }
SWMWorkout = W

-- a clock that runs faster when you speed time up, so exercises and water breaks keep pace
local clock, lastMs = 0, nil
local function now()
    local ms = getTimestampMs()
    if lastMs then
        local mult = 1
        pcall(function() mult = getGameTime():getTrueMultiplier() or 1 end)
        if mult < 1 then mult = 1 end
        clock = clock + math.min(ms - lastMs, 1000) * mult
    end
    lastMs = ms
    return clock
end
local function secs(s) return s * 1000 end
local function say(t)
    if SWMChatty and not SWMChatty() then return end   -- Chatty off: they work out quietly
    if C and C.say then C.say(t) elseif Bridge and Bridge.say then Bridge.say(t) end
end
local function pick(t) return t[1 + ZombRand(#t)] end
local function d2(ax, ay, bx, by) local dx, dy = ax - bx, ay - by return dx * dx + dy * dy end

-- ------------------------------------------------------------- lines
local L = {
    start = { "Workout? I'm in!", "Wait for me!", "Oh, we're doing this? Okay!", "Gym buddies!",
              "Fine, but I'm not doing leg day.", "Let's get those gains." },
    run   = { "Running from zombies is cardio, right?", "Pace yourself... or don't.", "My legs are on fire!",
              "Just pretend there's a horde behind us.", "Are we there yet?" },
    lift  = { "Nnngh... one more...", "Do I look stronger? Be honest.", "Feel the burn!", "Light weight! ...Okay, not that light.",
              "Spot me! ...Never mind, I got it." },
    situp = { "Abs of steel. Any day now.", "...nineteen... twenty... I lost count.", "Why do sit-ups hurt THIS much?" },
    pushup = { "Down... and up. Down... and... up.", "Watch the form. Perfect, right?", "Floor's nice and close. Maybe I'll stay." },
    squat = { "Squats! Everyone's favourite.", "Feel that in the legs.", "Lower... lower... ow." },
    burpee = { "Who invented burpees? I want a word.", "Up, down, jump! I hate this.", "Burpees are a crime." },
    yoga  = { "Namaste... or whatever.", "I'm a tree. A wobbly tree.", "Breathe in... breathe out.",
              "My body doesn't bend that way!", "Inner peace. In the apocalypse. Sure.", "Is this a pose or a cramp?" },
    mid   = { "Keep going, you've got this!", "Race you to the end.", "Look at us, all healthy.",
              "If the zombies saw us now...", "Sweat is just fat crying.", "You're doing great!" },
    stop  = { "Phew! Good session.", "Same time tomorrow?", "I need a shower now.", "That was fun. Sort of.",
              "Done! Snack time?", "We earned a sit-down." },
}

-- ------------------------------------------------------------- are YOU working out?
local WORDS = { "fitness", "treadmill", "bench", "workout", "exercise", "gym", "weight", "lift", "squat", "pushup", "situp",
                "dumbbell", "barbell", "yoga", "stretch", "jog", "cardio", "bike", "rowing", "punch", "boxing", "train" }
local function yourExercise(p)
    local busy, kind = false, nil
    pcall(function()
        if FitnessState and p:getCurrentState() == FitnessState.instance() then busy = true end
        local q = ISTimedActionQueue.getTimedActionQueue(p)
        local a = q and q.queue and q.queue[1]
        if a then
            local ty = tostring(a.Type or ""):lower()
            for _, w in ipairs(WORDS) do if ty:find(w, 1, true) then busy = true break end end
            -- Lifestyle: Hobbies yoga / zen wellness: look through the action's own text for it
            if not busy then
                for _, v in pairs(a) do
                    if type(v) == "string" then
                        local l = v:lower()
                        if l:find("yoga", 1, true) or l:find("zen", 1, true) or l:find("wellness", 1, true) or l:find("stretch", 1, true) then
                            busy = true kind = "yoga" break
                        end
                    end
                end
            end
            if a.exercise then kind = tostring(a.exercise):lower() end
            if ty:find("yoga", 1, true) then kind = "yoga" end
        end
        -- music / a video on (Working TVs, dancing): that's a party, not a workout
        if busy and kind ~= "yoga" and SWMChill and SWMChill.wtvBusy and SWMChill.wtvBusy() then busy = false end
        if busy and not kind then
            local v = p:getVariableString("ExerciseType")
            if v and v ~= "" then kind = v:lower() end
        end
    end)
    return busy, kind
end

-- ------------------------------------------------------------- gym kit near you
local function name(o)
    -- careful: some objects have no sprite / properties (no errors in the log)
    local n, cn = "", ""
    pcall(function()
        local sp = o.getSprite and o:getSprite() or nil
        if sp and sp.getName then n = (sp:getName() or ""):lower() end
        local pr = (o.getProperties and o:getProperties()) or (sp and sp.getProperties and sp:getProperties()) or nil
        local function pv(k) local v = nil if pr.get then v = pr:get(k) elseif pr.Val then v = pr:Val(k) end return v or "" end
        if pr then cn = (pv("CustomName") .. " " .. pv("GroupName")):lower() end
    end)
    return n .. " " .. cn
end
local function kitKind(o)
    local s = name(o)
    if s:find("treadmill") or s:find("exercise bike") or s:find("exercisebike") then return "run" end
    if s:find("yoga") then return "floor" end
    if s:find("bench press") or s:find("weight bench") or s:find("weightbench") or s:find("barbell")
        or s:find("dumbbell") or s:find("weights") or s:find("squat rack") then return "lift" end
    return nil
end
local function findKit(p)
    local cell, z = getCell(), math.floor(p:getZ())
    local px, py = math.floor(p:getX()), math.floor(p:getY())
    local list = {}
    for dx = -8, 8 do
        for dy = -8, 8 do
            local sq = cell:getGridSquare(px + dx, py + dy, z)
            if sq then
                local objs = sq:getObjects()
                for i = 0, objs:size() - 1 do
                    local o = objs:get(i)
                    local k = kitKind(o)
                    -- not the one you're using
                    if k and d2(sq:getX() + 0.5, sq:getY() + 0.5, p:getX(), p:getY()) > 1.5 * 1.5 then
                        list[#list + 1] = { o = o, sq = sq, kind = k }
                    end
                end
            end
        end
    end
    return list
end

-- a free square next to (sq) that she can stand on
local function nextTo(sq, p)
    local cell = getCell()
    local best, bd = nil, 1e9
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 } }) do
        local s2 = cell:getGridSquare(sq:getX() + d[1], sq:getY() + d[2], sq:getZ())
        if s2 and s2:isFree(false) and not sq:isBlockedTo(s2)
            and d2(s2:getX() + 0.5, s2:getY() + 0.5, p:getX(), p:getY()) > 0.8 then
            local k = d2(s2:getX(), s2:getY(), p:getX(), p:getY())
            if k < bd then best, bd = s2, k end
        end
    end
    return best
end
-- a clear bit of floor 1-2 tiles from you (for floor work)
local function floorSpot(p)
    local cell = getCell()
    local px, py, z = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local here = p:getSquare()
    for _, d in ipairs({ { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local s2 = cell:getGridSquare(px + d[1], py + d[2], z)
        if s2 and s2:isFree(false) and (not here or here:getRoom() == s2:getRoom())
            and (not C.openSpot or C.openSpot(s2) or math.abs(d[1]) + math.abs(d[2]) == 1) then
            return s2
        end
    end
    -- anywhere free within 3 tiles of you
    for r = 1, 3 do
        for dx = -r, r do
            for dy = -r, r do
                if math.abs(dx) == r or math.abs(dy) == r then
                    local s2 = cell:getGridSquare(px + dx, py + dy, z)
                    if s2 and s2:isFree(false) and not s2:isOutside() == not (here and here:isOutside()) then return s2 end
                end
            end
        end
    end
    return nil
end

-- ------------------------------------------------------------- what she does
local FLOOR = { situp = "SWMFitSitUp", pushups = "SWMFitPushUp", squats = "SWMFitSquat", burpees = "SWMFitBurpee",
                barbellcurl = "SWMFitCurl", bicepscurl = "SWMFitCurl", dumbbellpress = "SWMFitPress" }
local LINEKEY = { SWMFitSitUp = "situp", SWMFitPushUp = "pushup", SWMFitSquat = "squat", SWMFitBurpee = "burpee",
                  SWMFitCurl = "lift", SWMFitPress = "lift", SWMFitRun = "run" }
local FLOORLIST = { "SWMFitSitUp", "SWMFitPushUp", "SWMFitSquat", "SWMFitBurpee" }
-- yoga: with Lifestyle: Hobbies on they do its yoga poses with you; without it, floor exercises
local YOGALIST = { "SWMYogaTree", "SWMYogaWarrior", "SWMYogaHalfMoon", "SWMYogaPlank", "SWMYogaCobra", "SWMYogaBoat" }
for _, m in ipairs(YOGALIST) do LINEKEY[m] = "yoga" end
local function floorList() return W.yoga and YOGALIST or FLOORLIST end

local function chooseMove(kind, spot)
    if spot and spot.kind == "run" then return "SWMFitRun" end
    if spot and spot.kind == "lift" then return ZombRand(2) == 0 and "SWMFitPress" or "SWMFitCurl" end
    if W.yoga then return pick(YOGALIST) end
    -- copy you most of the time
    if kind and FLOOR[kind] and ZombRand(10) < 7 then return FLOOR[kind] end
    return pick(floorList())
end

local function stopHer(b, saidBye)
    pcall(function() Bridge.setPose(nil) end)
    pcall(function() b:setBumpType("Stand") end)
    if W.onKit and W.back then
        -- step off the treadmill
        pcall(function() b:setX(W.back.x) b:setY(W.back.y) b:setLastX(W.back.x) b:setLastY(W.back.y) end)
    end
    if not saidBye then say(pick(L.stop)) end
    pcall(function() if C.voiceAny then C.voiceAny({ "Cheer", "Woohoo", "CheereeSigh", "AgreeableUHU" }) end end)
    if W.prevMode then pcall(function() Bridge.setMode(W.prevMode) end) end
    W.on, W.phase, W.move, W.spot, W.onKit, W.back, W.prevMode = false, nil, nil, nil, nil, nil, nil
    W.yoga = nil
end

local function begin(b, p, kind)
    W.on = true
    -- drop everything
    if C.on and C.endActivity then pcall(C.endActivity) end
    pcall(function() BridgeTask.sitStandUp() end)
    C.act = "workout"
    -- where: free gym kit near you first, else floor beside you
    W.yoga = (kind == "yoga") and C.hasLifestyle and C.hasLifestyle() or false
    local kit = (kind ~= "yoga") and findKit(p) or {}
    local spot = nil
    if #kit > 0 and ZombRand(10) < 8 then
        local k = pick(kit)
        local stand = nextTo(k.sq, p)
        if stand then spot = { kind = k.kind, kit = k, sq = stand } end
    end
    if not spot then
        local f = floorSpot(p)
        if f then spot = { kind = "floor", sq = f } end
    end
    if not spot then
        -- no clear floor found: just come to you and do it right there
        spot = { kind = "floor", sq = p:getSquare(), near = 2.2 }
    end
    print("[SWMWorkout] joining you: " .. tostring(spot.kind))
    W.spot = spot
    W.move = chooseMove(kind, spot)
    W.phase = "walk"
    W.walkUntil = now() + secs(30)
    local sq = spot.sq
    local st = Bridge.store
    if st then st.waitX, st.waitY, st.waitZ = sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ() end
    Bridge.pose = nil
    Bridge.target = { x = sq:getX() + 0.5, y = sq:getY() + 0.5, z = sq:getZ() }
    Bridge.targetSince = Bridge.time            -- her mod counts in its own ticks
    if Bridge then Bridge.waitRetryAt = nil end
    say(pick(L.start))
    return true
end

local function startMove(b, p)
    local spot = W.spot
    print("[SWMWorkout] started: " .. tostring(W.move))
    -- treadmill: hop on it and run in place, facing the same way as the machine
    if spot.kind == "run" and spot.kit then
        local ks = spot.kit.sq
        W.back = { x = b:getX(), y = b:getY() }
        pcall(function()
            local x, y = ks:getX() + 0.5, ks:getY() + 0.5
            b:setX(x) b:setY(y) b:setLastX(x) b:setLastY(y)
            b:faceLocationF(x + (x - W.back.x), y + (y - W.back.y))
        end)
        W.onKit = true
    elseif spot.kit then
        pcall(function() b:faceLocationF(spot.kit.sq:getX() + 0.5, spot.kit.sq:getY() + 0.5) end)
    else
        pcall(function() b:faceLocationF(p:getX(), p:getY()) end)
    end
    pcall(function() Bridge.setPose(W.move, 600) end)
    W.phase = "go"
    W.nextLine = now() + secs(8 + ZombRand(10))
    W.switchAt = now() + secs(25 + ZombRand(20))
    W.breakAt = now() + secs(90 + ZombRand(60))
    local lk = LINEKEY[W.move]
    if lk and L[lk] then say(pick(L[lk])) end
end

-- called from her chill tick (home), and from our own tick when she's following you
function W.step(b)
    local p = getPlayer()
    if not b or not p then return false end
    local busy, kind = yourExercise(p)
    -- told to exercise (their "Exercise" order at home): she works out on her own for a while
    if not busy and W.soloUntil and now() < W.soloUntil then busy = true end
    if W.soloUntil and now() >= W.soloUntil then W.soloUntil = nil end
    if not W.on then
        if not busy or not C.on then return false end
        if p:getVehicle() then return false end
        if math.abs(p:getZ() - b:getZ()) > 0.5 and not C.on then return false end
        if d2(p:getX(), p:getY(), b:getX(), b:getY()) > 40 * 40 then return false end
        local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
        if danger then return false end
        W.lastKind = kind
        return begin(b, p, kind)
    end
    -- danger: stop at once (she'll fight)
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then stopHer(b, true) return false end
    if not busy then
        -- you stopped: give it a couple of seconds in case you're just starting the next set
        W.idleSince = W.idleSince or now()
        if now() - W.idleSince > secs(4) then stopHer(b) return false end
        return true
    end
    W.idleSince = nil
    local t = now()
    if W.phase == "walk" then
        local sq = W.spot.sq
        -- keep her heading there (something else may have cleared her target)
        if Bridge.target == nil then
            Bridge.target = { x = sq:getX() + 0.5, y = sq:getY() + 0.5, z = sq:getZ() }
            Bridge.targetSince = Bridge.time
        end
        local near = W.spot.near or 1.2
        if d2(b:getX(), b:getY(), sq:getX() + 0.5, sq:getY() + 0.5) < near * near and math.abs(b:getZ() - sq:getZ()) < 0.5 then
            startMove(b, p)
        elseif t > W.walkUntil then
            print("[SWMWorkout] couldn't reach the spot, working out where they are")
            -- couldn't get there: just do it where she is
            W.spot = { kind = "floor", sq = b:getSquare() }
            if W.move == "SWMFitRun" or W.move == "SWMFitPress" or W.move == "SWMFitCurl" then W.move = pick(floorList()) end
            startMove(b, p)
        end
        return true
    end
    -- a water break now and then: stop, have a drink, then a different exercise
    if W.phase == "break" then
        if t < (W.breakUntil or 0) then return true end
        W.phase = "go"
        local m = chooseMove(kind, W.spot)
        if W.spot.kind == "floor" then
            for _ = 1, 4 do if m ~= W.move then break end m = pick(floorList()) end
        end
        W.move = m
        pcall(function() Bridge.setPose(m, 600) end)
        W.switchAt = t + secs(25 + ZombRand(20))
        W.breakAt = t + secs(90 + ZombRand(60))
        local lk = LINEKEY[m]
        if lk and L[lk] then say(pick(L[lk])) end
        return true
    end
    if t > (W.breakAt or (t + 1)) then
        W.phase = "break"
        W.breakUntil = t + secs(6 + ZombRand(4))
        pcall(function() Bridge.setPose(nil) end)
        pcall(function() Bridge.setPose("LootMid", 3) end)
        say(pick({ "Water break!", "Hang on, need a drink.", "Phew. Hydrate!", "Two secs, I'm parched." }))
        pcall(function() if C.sfx then C.sfx("DrinkingFromBottlePlastic") end end)
        return true
    end
    -- doing it: keep the pose up, chat now and then, change exercise every half a minute or so
    if Bridge.pose == nil then pcall(function() Bridge.setPose(W.move, 600) end) end
    if t > (W.nextLine or 0) then
        W.nextLine = t + secs(15 + ZombRand(20))
        if ZombRand(2) == 0 then
            local lk = LINEKEY[W.move]
            say(pick((ZombRand(2) == 0 and lk and L[lk]) or L.mid))
        end
    end
    if t > (W.switchAt or 0) and W.spot.kind == "floor" then
        W.switchAt = t + secs(25 + ZombRand(20))
        local m = W.move
        for _ = 1, 4 do if m ~= W.move then break end m = chooseMove(kind, W.spot) end
        if m == W.move then m = pick(floorList()) end
        if m ~= W.move then
            W.move = m
            pcall(function() Bridge.setPose(m, 600) end)
            local lk = LINEKEY[m]
            if lk and L[lk] and ZombRand(2) == 0 then say(pick(L[lk])) end
        end
    end
    if t > (W.switchAt or 0) and W.spot.kind == "lift" then
        W.switchAt = t + secs(25 + ZombRand(20))
        W.move = (W.move == "SWMFitCurl") and "SWMFitPress" or "SWMFitCurl"
        pcall(function() Bridge.setPose(W.move, 600) end)
    end
    return true
end

-- home: her chill tick asks us first
C.workoutStep = function(b) return W.step(b) end

print("[SWMWorkout] ready: they work out with you")
