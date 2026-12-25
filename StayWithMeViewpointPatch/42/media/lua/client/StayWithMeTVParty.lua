--[[
    Stay With Me: Sim Life - works with "Viewpoint - Working TVs".
      * While a real video plays on a TV, our pretend TV sounds, reactions and TV switching stay out of it.
      * At home, when you put a video on near them, they get up and dance (Lifestyle dance moves),
        or clap along now and then. Quiet: just the odd line, no noise, so you can watch in peace.
      * Video off: back to their normal routine.
]]
require "StayWithMeChill"

local C = SWMChill
local P = { tv = nil, dancing = false, nextLine = 0, nextMove = 0 }
SWMTVParty = P

local function body() if Bridge and Bridge.alive and Bridge.alive() then return Bridge.body end end
local function now() return (Bridge and Bridge.time) or 0 end
local function secs(s) return math.floor(s * 60) end
local function pick(t) return t[1 + ZombRand(#t)] end
local function say(t) if C.say then C.say(t) end end

-- ------------------------------------------------------------- which TV is playing a video
local function hookWTV()
    if not ViewpointTV_Client or ViewpointTV_Client.SWMHooked then return ViewpointTV_Client ~= nil end
    ViewpointTV_Client.SWMHooked = true
    local baseSync, baseStop = ViewpointTV_Client.onSyncTV, ViewpointTV_Client.onStopTV
    ViewpointTV_Client.onSyncTV = function(rec, ...)
        local r = baseSync(rec, ...)
        pcall(function()
            if rec and rec.x then
                if rec.isPlaying ~= false then P.tv = { x = math.floor(rec.x), y = math.floor(rec.y), z = math.floor(rec.z) }
                elseif P.tv and P.tv.x == math.floor(rec.x) and P.tv.y == math.floor(rec.y) then P.tv = nil end
            end
        end)
        return r
    end
    ViewpointTV_Client.onStopTV = function(args, ...)
        local r = baseStop(args, ...)
        pcall(function()
            if args and P.tv and P.tv.x == math.floor(args.x) and P.tv.y == math.floor(args.y) then P.tv = nil end
        end)
        return r
    end
    return true
end
if not hookWTV() then Events.OnGameStart.Add(hookWTV) end

-- is a video playing (on this TV, or on any TV if none given)?
function C.wtvBusy(tvObj)
    local t = P.tv
    if not t then return false end
    -- double-check with Working TVs itself
    local rec = nil
    pcall(function() rec = ViewpointTV_Client.getTVRecord(t.x, t.y, t.z) end)
    if not rec or rec.isPlaying == false then P.tv = nil return false end
    if tvObj then
        local sq = nil pcall(function() sq = tvObj:getSquare() end)
        if not sq then return true end
        return sq:getX() == t.x and sq:getY() == t.y and sq:getZ() == t.z
    end
    return true
end

-- ------------------------------------------------------------- dance party at home
local START = { "Ooh, I love this one!", "Music! Finally.", "Okay, okay, I'm dancing.", "Is this your playlist? Not bad.",
                "Turn it up! ...Actually, don't. Zombies." }
local DURING = { "Come on, dance with me!", "I've got moves, you know.", "Woo!", "This bit's the best.", "Don't laugh at me." }
local CLAPS = { "Haha, yes!", "Love it." }
local STOP = { "Aw, that was fun.", "Again? No? Okay.", "Best night in ages.", "Phew. I needed that." }
local DANCES = { "SWMDance1", "SWMDance2", "SWMDance3", "SWMDance4", "SWMDance5", "SWMDance6" }

local function canParty(b)
    if not C.on or C.alarm or C.patrol or C.tvRun or C.react then return false end
    if C.act == "sleep" or C.stripped or C.phase == "wash" then return false end
    if SWMWorkout and SWMWorkout.on then return false end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then return false end
    local t = P.tv
    if not t or math.abs(b:getZ() - t.z) > 0.5 then return false end
    return (b:getX() - t.x) ^ 2 + (b:getY() - t.y) ^ 2 < 14 * 14
end

local nextMove
nextMove = function()
    if not P.dancing then return end
    if not C.hasLifestyle or not C.hasLifestyle() then
        -- no dance moves without Lifestyle: she stands and enjoys it, with the odd comment
        C.phase, C.untilT = "pose", now() + secs(20)
    else
        local anim = ZombRand(5) == 0 and "SWMClap" or pick(DANCES)
        if C.forceStand and C.sittingNow and C.sittingNow(body()) then pcall(C.forceStand) end
        pcall(function() C.poseFor(anim, 12 + ZombRand(10)) end)
        if anim == "SWMClap" and ZombRand(2) == 0 then say(pick(CLAPS)) end
    end
    C.act = "dance"
    C.after = nextMove   -- when this move ends, the next one starts (until the music stops)
end

local function startParty()
    P.dancing = true
    pcall(function() C.endActivity() end)
    C.act, C.lastAct = "dance", "dance"
    say(pick(START))
    P.nextLine = now() + secs(60 + ZombRand(60))
    -- walk over near the TV first (a step or two away from it), then dance
    local t = P.tv
    local spot = nil
    pcall(function()
        local cell = getCell()
        for _, d in ipairs({ { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 1, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 } }) do
            local q = cell:getGridSquare(t.x + d[1], t.y + d[2], t.z)
            if q and q:isFree(false) and q:getRoom() ~= nil then spot = q break end
        end
    end)
    if spot and C.walkThen then
        C.walkThenAny(spot, function()
            pcall(function() if C.faceXY then C.faceXY(t.x + 0.5, t.y + 0.5) end end)
            nextMove()
        end)
    else
        nextMove()
    end
end

local function stopParty(quiet)
    P.dancing = false
    if C.act == "dance" then pcall(function() C.endActivity() end) end
    if not quiet then say(pick(STOP)) end
end

-- is the player close to the playing TV, and sat down?
local function youNear()
    local p, t = getPlayer(), P.tv
    if not p or not t or math.abs(p:getZ() - t.z) > 0.5 then return false end
    -- in the same room as the TV (or right by it): walk out of the room and the party's over
    local d2 = (p:getX() - t.x) ^ 2 + (p:getY() - t.y) ^ 2
    if d2 < 4 * 4 then return true end
    local same = false
    pcall(function()
        local tsq, psq = getCell():getGridSquare(t.x, t.y, t.z), p:getSquare()
        if not (tsq and psq) then return end   -- TV's square not loaded (you're far away)
        local tvRoom = tsq:getRoom()
        same = tvRoom ~= nil and psq:getRoom() == tvRoom
    end)
    return same and d2 < 12 * 12
end
local function youSat()
    local p = getPlayer() if not p then return false end
    local sat = false
    pcall(function() sat = p:isSittingOnFurniture() == true end)
    if not sat then pcall(function() sat = p:isSitOnGround() == true end) end
    return sat
end

-- you sat down to watch: they come and sit with you, like a film night
local FILM = { "Movie night? Scoot over.", "Ooh, what are we watching?", "I'll sit with you." }
local function seatNearYou()
    local p = getPlayer() if not p then return nil end
    local seat, bestD = nil, 1e9
    pcall(function()
        local cell, px, py, pz = getCell(), math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
        local mine = p:getCurrentSquare()
        for x = px - 4, px + 4 do for y = py - 4, py + 4 do
            local sq = cell:getGridSquare(x, y, pz)
            -- same room as you only (never through a wall), and not the seat you're on
            if sq and sq ~= mine and mine and sq:getRoom() == mine:getRoom() then
                local objs = sq:getObjects()
                for i = 0, objs:size() - 1 do
                    local o = objs:get(i)
                    if C.isSeat and C.isSeat(o) then
                        local d = (x - px) ^ 2 + (y - py) ^ 2
                        if d < bestD then seat, bestD = o, d end
                    end
                end
            end
        end end
    end)
    return seat
end
local function startFilm()
    P.dancing, P.film = false, true
    pcall(function() C.endActivity() end)
    -- the seat next to you first (that's the point of film night), else the sofa
    local seat = seatNearYou()
    if seat and C.sitOn then
        local ok, started = pcall(C.sitOn, seat)
        if ok and started then
            C.act, C.lastAct = "couch", "couch"
            C.phase, C.untilT, C.sitting = "sit", now() + secs(60), true
            C.couchSeat = seat
            say(pick(FILM))
            return
        end
    end
    -- no free seat near you: on the floor right next to you (never off to a sofa somewhere else)
    local p = getPlayer()
    local spot = nil
    pcall(function()
        local cell, px, py, pz = getCell(), math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
        local mine = p:getCurrentSquare()
        local room = mine and mine:getRoom()
        local bd = 1e9
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }) do
            local q = cell:getGridSquare(px + d[1], py + d[2], pz)
            if q and q:isFree(false) and q:getRoom() == room and not mine:isBlockedTo(q) then
                local b = body()
                local k = b and ((q:getX() - b:getX()) ^ 2 + (q:getY() - b:getY()) ^ 2) or 0
                if k < bd then spot, bd = q, k end
            end
        end
    end)
    if spot and C.walkThen then
        C.act, C.lastAct = "couch", "couch"
        C.walkThenAny(spot, function()
            if C.pinHere then C.pinHere() end
            pcall(function() local b = body() b:faceLocationF(p:getX(), p:getY()) end)
            pcall(function() Bridge.setPose("Sit", nil) end)
            C.phase, C.untilT = "sit", now() + secs(60)
        end)
        say(pick(FILM))
        return
    end
    P.film = false
end
local function stopFilm(quiet)
    P.film = false
    if C.act == "couch" then pcall(function() C.endActivity() end) end
    if not quiet then say(pick(STOP)) end
end

-- the game's own TV or radio switched on near you (no video needed): film / music night too
local function deviceOn(o)
    local on = false
    pcall(function() on = o:getDeviceData():getIsTurnedOn() == true end)
    return on
end
-- on AND actually showing something (a channel with a signal), not just static / the test card
local function devicePlaying(o)
    if not deviceOn(o) then return false end
    local sig = false
    pcall(function() sig = o:getDeviceData():isReceivingSignal() == true end)
    return sig
end
local function gameTVNear()
    local p = getPlayer() if not p then return nil end
    local found = nil
    pcall(function()
        local cell, px, py, pz = getCell(), math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
        local myRoom = p:getCurrentSquare() and p:getCurrentSquare():getRoom()
        if not myRoom then return end   -- only a TV in the room you're sat in (not one through the wall)
        for x = px - 8, px + 8 do for y = py - 8, py + 8 do
            local sq = cell:getGridSquare(x, y, pz)
            local objs = sq and sq:getObjects()
            for i = 0, (objs and objs:size() or 0) - 1 do
                local o = objs:get(i)
                if (instanceof(o, "IsoTelevision") or instanceof(o, "IsoRadio")) and sq:getRoom() == myRoom and devicePlaying(o) then found = o return end
            end
        end end
    end)
    return found
end

local tick = 0
Events.OnTick.Add(function()
    tick = tick + 1
    if (tick + 211) % 60 ~= 0 then return end
    local b = body()
    if not b then P.dancing, P.film = false, false return end
    local playing = C.wtvBusy()
    local near = playing and youNear()
    -- the game's own TV / radio: film night works with that too
    if not playing and P.film and P.gameTV then
        local p = getPlayer()
        local stillOn = devicePlaying(P.gameTV)
        local close = false
        pcall(function() local q = P.gameTV:getSquare() close = q and math.abs(p:getZ() - q:getZ()) < 0.5 and (p:getX() - q:getX()) ^ 2 + (p:getY() - q:getY()) ^ 2 < 10 * 10 end)
        if not stillOn or not close or not youSat() or not C.on or C.act ~= "couch" then P.gameTV = nil stopFilm(stillOn) return end
        if C.phase == "sit" then C.untilT = math.max(C.untilT or 0, now() + secs(30)) end
        return
    end
    if not playing and not P.film and C.on and youSat() and now() >= (P.restUntil or 0)
        and not (C.tvRun or C.react or C.alarm or C.act == "sleep" or C.phase == "wash") then
        local tv = gameTVNear()
        if tv then
            P.gameTV = tv
            startFilm()
            if P.film then print("[SWMTVParty] you sat down with the TV on: film night") return end
            P.gameTV = nil
            P.restUntil = now() + secs(60)
        end
    end
    -- film night: sat with you until the video stops, you get up, or you leave
    if P.film then
        if not playing then stopFilm(false) return end
        if not near or not canParty(b) or C.act ~= "couch" then stopFilm(true) return end
        if not youSat() then stopFilm(true) return end   -- you got up: maybe dance next
        if C.phase == "sit" then C.untilT = math.max(C.untilT or 0, now() + secs(30)) end   -- stays sat till it ends
        return
    end
    if P.dancing then
        if not playing then stopParty(false) return end
        -- you left the music on and wandered off: she stops and gets on with her day
        if not near or not canParty(b) or C.act ~= "dance" then stopParty(true) return end
        local p = getPlayer()
        local farFromHer = p and ((p:getX() - b:getX()) ^ 2 + (p:getY() - b:getY()) ^ 2 > 12 * 12 or math.abs(p:getZ() - b:getZ()) > 0.5)
        if farFromHer or now() - (P.partySince or now()) > secs(300) then stopParty(false) P.restUntil = now() + secs(240) return end
        if youSat() then stopParty(true) startFilm() return end
        -- keep dancing: a new move when the last one ends
        if C.phase ~= "walk" and (C.phase ~= "pose" or now() >= (C.untilT or 0)) then nextMove() end
        if now() >= P.nextLine then
            P.nextLine = now() + secs(90 + ZombRand(90))
            if ZombRand(2) == 0 then say(pick(DURING)) end
        end
        return
    end
    if near and canParty(b) and now() >= (P.restUntil or 0) then
        if youSat() then startFilm() else P.partySince = now() startParty() end
    end
end)
