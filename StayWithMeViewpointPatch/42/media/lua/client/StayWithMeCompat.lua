--[[
    Stay With Me: Sim Life - fitting in with Stay With Me's own (big) update.
      * "Wash yourself" at home: a proper shower or bath (ours), not a splash at the sink.
      * "Exercise" at home: she uses the gym kit in the house (our workout). Out and about: theirs.
      * You open their menu or talk to them at home: they stop what they're doing and listen.
      * You take something out of their bags: they say something about it.
      * A ring on their left ring finger: a joke if you're just friends, "forever now" if you're together.
]]
require "StayWithMeChill"

local C = SWMChill
local X = {}
SWMCompat = X

local function body() if Bridge and Bridge.alive and Bridge.alive() then return Bridge.body end end
local function now() return (Bridge and Bridge.time) or 0 end
local function secs(s) return math.floor(s * 60) end
local function pick(t) return t[1 + ZombRand(#t)] end
local function say(t) if C.say then C.say(t) end end
local function log(m) print("[SWMCompat] " .. tostring(m)) end

-- ------------------------------------------------------------- listen when you talk to them at home
function X.listen(secsLong)
    if not C.on then return end
    local b = body() if not b then return end
    C.calmAt = math.max(C.calmAt or 0, now() + secs(secsLong or 20))
    -- stop walking off, turn to you (a seat or a pose they're in can stay)
    if C.phase == "walk" then
        pcall(function() BridgeMove.stopPath(b) end)
        pcall(function() Bridge.target = nil end)
    end
    local p = getPlayer()
    if p and not (C.sitting or C.phase == "pose") then pcall(function() b:faceLocationF(p:getX(), p:getY()) end) end
end

-- already clean (and washed in the last few hours): she says so instead of stripping off again
local CLEAN = { "I'm not dirty right now.", "Already clean, thanks!", "I literally just washed.", "Clean as a whistle." }
function C.alreadyClean()
    local b = body() if not b then return false end
    local dirty = 1 pcall(function() dirty = BridgeWash.dirtyParts(b) end)
    local p = getPlayer()
    local last = p and p:getModData().SWMLastWashH
    local hrs = 0 pcall(function() hrs = getGameTime():getWorldAgeHours() end)
    return (tonumber(dirty) or 1) == 0 and last ~= nil and hrs - last < 3
end
function C.noteWashed()
    local p = getPlayer() if not p then return end
    pcall(function() p:getModData().SWMLastWashH = getGameTime():getWorldAgeHours() end)
end

-- their look broke (no head, missing body, wrong skin): a fresh body next to you, same clothes and skin
function C.reloadLook()
    if C.on then pcall(function() C.stop(true) end) end
    if SWMWaitHold then SWMWaitHold.on = false end
    if body() then
        pcall(function() Bridge.saveOutfit() end)
        pcall(function() Bridge.despawn() end)
    end
    local ok, res = pcall(function() return Bridge.call() end)
    say(pick({ "Okay, okay, I'm back.", "Better?", "Right, where were we?" }))
    log("reload look: fresh body next to you (" .. tostring(res) .. ")")
end

local function hookMenus()
    if not BridgeMenu or BridgeMenu.SWMCompatHooked then return BridgeMenu ~= nil end
    BridgeMenu.SWMCompatHooked = true
    -- their right-click menu on them: they listen
    if BridgeMenu.fill then
        local base = BridgeMenu.fill
        BridgeMenu.fill = function(...)
            pcall(X.listen, 20)
            return base(...)
        end
    end
    -- "Wash yourself" at home: shower or bath instead of the sink
    if BridgeMenu.onWashSinkThis then
        local base = BridgeMenu.onWashSinkThis
        BridgeMenu.onWashSinkThis = function(sink, scope, ...)
            -- at home you asked for a shower: they go (the "already clean" line is for out and about)
            if scope == "self" and not C.on and C.alreadyClean() then say(pick(CLEAN)) return end
            if scope == "self" then C.noteWashed() end
            if scope == "self" and C.on and C.A and C.A.shower then
                pcall(function() C.endActivity() end)
                local ok, started = pcall(C.A.shower)
                if ok and started then C.act, C.lastAct = "shower", "shower" log("wash yourself at home: shower / bath") return end
            end
            return base(sink, scope, ...)
        end
    end
    -- their newer "Wash yourself" button (BridgeWash.start) at home: shower or bath too
    if BridgeMenu.onWash then
        local base = BridgeMenu.onWash
        BridgeMenu.onWash = function(...)
            if not C.on and C.alreadyClean() then say(pick(CLEAN)) return end
            C.noteWashed()
            if C.on and C.A and C.A.shower then
                pcall(function() C.endActivity() end)
                local ok, started = pcall(C.A.shower)
                if ok and started then C.act, C.lastAct = "shower", "shower" log("wash yourself (new button) at home: shower / bath") return end
            end
            return base(...)
        end
    end
    -- "Exercise" at home: our workout with the gym kit in the house
    if BridgeMenu.onExercise then
        local base = BridgeMenu.onExercise
        BridgeMenu.onExercise = function(...)
            if C.on and SWMWorkout then
                SWMWorkout.soloUntil = now() + secs(150 + ZombRand(90))
                pcall(function() C.endActivity() end)
                say(pick({ "Workout time. Let's see what this place has.", "Okay, okay, I'll exercise.", "Time to get sweaty." }))
                log("exercise at home: using the gym kit")
                return
            end
            return base(...)
        end
    end
    return true
end
if not hookMenus() then Events.OnGameStart.Add(hookMenus) end

-- their talk / chat options: they listen too
local function hookTalk()
    if not BridgeSocial or BridgeSocial.SWMListenHooked then return BridgeSocial ~= nil end
    BridgeSocial.SWMListenHooked = true
    for k, fn in pairs(BridgeSocial) do
        if type(fn) == "function" and type(k) == "string" and (k:find("^onTalk") or k:find("^onChat") or k:find("^onJoke")
            or k:find("^onThank") or k:find("^talk") or k:find("^chat")) then
            BridgeSocial[k] = function(...) pcall(X.listen, 25) return fn(...) end
        end
    end
    return true
end
if not hookTalk() then Events.OnGameStart.Add(hookTalk) end

-- ------------------------------------------------------------- you take something out of their bags
local TAKE = { "Hey, that's mine!", "Take what you need.", "Oi, ask first next time.", "Careful with that, it's my good one.",
               "Lighter load for me, I guess.", "Finders keepers? Fine." }
local takeSaidAt = -1e9
local function hookTake()
    if not ISInventoryTransferAction or ISInventoryTransferAction.SWMTakeHooked then return ISInventoryTransferAction ~= nil end
    ISInventoryTransferAction.SWMTakeHooked = true
    local base = ISInventoryTransferAction.new
    ISInventoryTransferAction.new = function(self, character, item, src, dest, ...)
        local o = base(self, character, item, src, dest, ...)
        pcall(function()
            if character ~= getPlayer() or not BridgeInventory or not BridgeInventory.isHers then return end
            if BridgeInventory.isHers(src) and not BridgeInventory.isHers(dest) and now() - takeSaidAt > secs(20) then
                takeSaidAt = now()
                say(pick(TAKE))
            end
        end)
        return o
    end
    return true
end
Events.OnGameStart.Add(hookTake)

-- ------------------------------------------------------------- a ring on their left ring finger
local RING_FRIENDS = { "Is this a proposal? Because I'm gonna need dinner first.", "Whoa. We're just friends, you know that... right?",
                       "A ring?! What, are we married now?", "Okay, but who's buying the cake?" }
local RING_TOGETHER = { "Guess this is forever now.", "Oh my god. Yes. Obviously yes.", "Forever, then. You and me.",
                        "I'm never taking this off." }
local ringTick = 0
Events.OnTick.Add(function()
    ringTick = ringTick + 1
    if (ringTick + 97) % 180 ~= 0 then return end
    local b, p = body(), getPlayer()
    if not b or not p then return end
    local ringId = nil
    pcall(function()
        local worn = b:getWornItems()
        for i = 0, worn:size() - 1 do
            local w = worn:get(i)
            local loc = tostring(w:getLocation() or ""):lower()
            if loc:find("left") and loc:find("ring") then ringId = w:getItem():getID() break end
        end
    end)
    local md = p:getModData()
    if not ringId or md.SWMRingSaid then return end   -- she says it once, ever
    md.SWMRingSaid = true
    md.SWMRingId = ringId
    local together = C.relationship and C.relationship() == "together"
    say(pick(together and RING_TOGETHER or RING_FRIENDS))
end)

-- ------------------------------------------------------------- one home for both mods
-- Their "Home > Set home" (a box you draw) and our "This is home" (the building you're in) are kept the same:
-- set either one and the other follows; "we're moving home" / their "Clear home" clears both.
local syncing = false
local function homeRectFor(x, y, z)
    local r = nil
    pcall(function()
        local sq = getCell():getGridSquare(x, y, z)
        local def = sq and sq:getBuilding() and sq:getBuilding():getDef()
        if not def then return end
        local bx, by, bw, bh = def:getX(), def:getY(), def:getW(), def:getH()
        local MAX = (BridgeData and BridgeData.HOME_MAX) or 40
        local MIN = (BridgeData and BridgeData.HOME_MIN) or 4
        -- a huge building: a box around the home spot instead
        if bw > MAX then bx = math.max(bx, math.floor(x - MAX / 2)) bw = MAX end
        if bh > MAX then by = math.max(by, math.floor(y - MAX / 2)) bh = MAX end
        bw, bh = math.max(bw, MIN), math.max(bh, MIN)
        r = { x = bx, y = by, z = z, w = bw, h = bh }
    end)
    return r
end
local function insideSpot(h)
    local best = nil
    pcall(function()
        local cx, cy = math.floor(h.x + h.w / 2), math.floor(h.y + h.h / 2)
        for r = 0, math.max(h.w, h.h) do
            for dx = -r, r do for dy = -r, r do
                if not best and (math.abs(dx) == r or math.abs(dy) == r) then
                    local sq = getCell():getGridSquare(cx + dx, cy + dy, h.z)
                    if sq and sq:getRoom() and sq:isFree(false) then best = sq end
                end
            end end
            if best then break end
        end
    end)
    return best
end
local lastKey = nil
local homeTick = 0
Events.OnTick.Add(function()
    homeTick = homeTick + 1
    if (homeTick + 151) % 120 ~= 0 or not (Bridge and Bridge.setHome and Bridge.store) then return end
    local p = getPlayer() if not p then return end
    local mine = p:getModData().SWMHome
    local key = mine and (mine[1] .. "," .. mine[2] .. "," .. mine[3]) or "none"
    if key == lastKey then return end
    lastKey = key
    syncing = true
    if mine then
        local theirs = BridgeHome and BridgeHome.get and BridgeHome.get()
        local inside = theirs and BridgeHome.contains(mine[1], mine[2], mine[3])
        if not inside then
            local r = homeRectFor(mine[1], mine[2], mine[3])
            if r then pcall(function() Bridge.setHome(r) end) pcall(function() BridgeHome.syncHandle() end) log("home: theirs set to match ours") end
        end
    else
        if BridgeHome and BridgeHome.get and BridgeHome.get() then
            pcall(function() Bridge.clearHome() end) pcall(function() BridgeHome.syncHandle() end) log("home: theirs cleared to match ours")
        end
    end
    syncing = false
end)
local function hookHome()
    if not (Bridge and Bridge.setHome and Bridge.clearHome) or Bridge.SWMHomeHooked then return Bridge ~= nil end
    Bridge.SWMHomeHooked = true
    local baseSet, baseClear = Bridge.setHome, Bridge.clearHome
    Bridge.setHome = function(rect, ...)
        local r = baseSet(rect, ...)
        if not syncing then
            pcall(function()
                local h = BridgeHome.get()
                local sq = h and insideSpot(h)
                if sq then
                    C.home = { sq:getX(), sq:getY(), sq:getZ() }
                    getPlayer():getModData().SWMHome = { sq:getX(), sq:getY(), sq:getZ() }
                    lastKey = sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()
                    log("home: ours set to match theirs")
                end
            end)
        end
        return r
    end
    Bridge.clearHome = function(...)
        local r = baseClear(...)
        if not syncing then
            pcall(function()
                if C.on and C.stop then C.stop(true) end
                C.home = nil
                local md = getPlayer():getModData()
                md.SWMHome, md.SWMTheirBed, md.SWMHerBed = nil, nil, nil
                lastKey = "none"
                log("home: ours cleared to match theirs")
            end)
        end
        return r
    end
    return true
end
if not hookHome() then Events.OnGameStart.Add(hookHome) end

-- ------------------------------------------------------------- you drive off: they're in the car, not stood in the road
-- Following you and you drive away while they're still outside: they go straight into your car (no body by the road).
local carTick, leftSince = 0, nil
Events.OnTick.Add(function()
    carTick = carTick + 1
    if (carTick + 23) % 30 ~= 0 then return end
    local p, b = getPlayer(), body()
    local car = p and p:getVehicle()
    if not car or not b or C.on or Bridge.mode ~= "follow" or (SWMWaitHold and SWMWaitHold.on) then leftSince = nil return end
    if BridgeCar and (BridgeCar.state == "inside" or BridgeCar.state == "exiting") then leftSince = nil return end
    local speed = 0 pcall(function() speed = math.abs(car:getCurrentSpeedKmHour()) end)
    if speed < 5 then leftSince = nil return end
    leftSince = leftSince or getTimestampMs()
    if getTimestampMs() - leftSince < 700 then return end
    leftSince = nil
    pcall(function() Bridge.saveOutfit() end)
    pcall(function() Bridge.despawn() end)
    local ok = false pcall(function() ok = BridgeCar.markInside(p, "Sim Life: you drove off") end)
    log("you drove off: they hopped in the car (" .. tostring(ok) .. ")")
end)
-- their car code leaves them behind ("car drove off") if they're more than 10 tiles from the car when it
-- pulls away (e.g. still walking over to you). Following you = never left behind: the tick above puts them in.
local function hookCarLeave()
    if not (BridgeCar and BridgeCar.drivesAway) or BridgeCar.SWMNoLeave then return BridgeCar ~= nil end
    BridgeCar.SWMNoLeave = true
    local base = BridgeCar.drivesAway
    BridgeCar.drivesAway = function(car, b, ...)
        local p = getPlayer()
        if Bridge and Bridge.mode == "follow" and not (SWMWaitHold and SWMWaitHold.on) and not C.on
            and p and p:getVehicle() == car then return false end
        return base(car, b, ...)
    end
    return true
end
if not hookCarLeave() then Events.OnGameStart.Add(hookCarLeave) end

-- ------------------------------------------------------------- out and about: you sit, they sit
-- Following you and you sit down (bench, bus stop, the ground): they sit near you too, and get up when you do.
local SITLINES = { "Good idea. My feet are killing me.", "Ahh, a break.", "Five minutes. Then we go.", "Nice spot." }
local sitTick, sitSince, sitting = 0, nil, false
Events.OnTick.Add(function()
    sitTick = sitTick + 1
    if (sitTick + 17) % 30 ~= 0 then return end
    local b, p = body(), getPlayer()
    if not b or not p then return end
    local youSit = false
    pcall(function() youSit = p:isSitOnGround() or (p.isSittingOnFurniture and p:isSittingOnFurniture()) end)
    local busy = C.on or C.buddy or Bridge.mode ~= "follow" or p:getVehicle() ~= nil
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if sitting and (not youSit or busy or danger) then
        sitting, sitSince = false, nil
        pcall(function() if Bridge.pose and Bridge.pose.anim == "Sit" then Bridge.setPose(nil) end end)
        pcall(function() if BridgeTask.active and BridgeTask.kind == "sit" then BridgeTask.sitStandUp() BridgeTask.cancel("you got up") end end)
        return
    end
    if busy or danger or not youSit then sitSince = nil return end
    sitSince = sitSince or getTimestampMs()
    if sitting or getTimestampMs() - sitSince < 3000 then return end
    local d2 = (p:getX() - b:getX()) ^ 2 + (p:getY() - b:getY()) ^ 2
    if d2 > 4 * 4 or math.abs(p:getZ() - b:getZ()) > 0.5 then return end
    sitting = true
    -- indoors (home) no "my feet are killing me": that's for after a long walk outside
    local outside = true pcall(function() outside = p:getCurrentSquare():getRoom() == nil end)
    if ZombRand(3) == 0 then say(outside and pick(SITLINES) or pick({ "Ahh, a sit down.", "Good idea.", "Comfy." })) end
    -- a real seat near you first (chair, bench, sofa): the floor only if there isn't one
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
    if seat and C.sitOn then
        local ok, started = pcall(C.sitOn, seat)
        if ok and started then log("you sat down: they took the seat next to you") return end
    end
    pcall(function() BridgeMove.stopPath(b) end)
    pcall(function() b:faceLocationF(p:getX(), p:getY()) end)
    pcall(function() Bridge.setPose("Sit", nil) end)
    log("you sat down: no seat near, they sat on the floor")
end)

log("ready: wash/exercise at home, listening, taking from bags, rings")

-- ------------------------------------------------------------- Auto All: they're not a zombie
-- Under the hood they're a zombie, so Auto All's "stop when zombies are near" stopped every job (filling mags,
-- training...) while they were in the room. Tell Auto All they're a harmless bystander, and if its own check
-- still stops for them, look again ourselves: only a real zombie near you (not them) counts.
local function isCompanion(z)
    local mine = false
    pcall(function() mine = Bridge and Bridge.body ~= nil and z == Bridge.body end)
    return mine
end
local function realZombieNear(player)
    local yes = false
    pcall(function()
        local list = getCell():getZombieList()
        local px, py, pz = player:getX(), player:getY(), player:getZ()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z and not z:isDead() and not isCompanion(z) then
                local dx, dy = z:getX() - px, z:getY() - py
                if dx * dx + dy * dy <= 30 * 30 and math.abs(z:getZ() - pz) < 1 then yes = true return end
            end
        end
    end)
    return yes
end
local function hookAutoAll()
    if not (AutoAll and AutoAll.checkSafety) or AutoAll.SWMHooked then return AutoAll ~= nil end
    AutoAll.SWMHooked = true
    AutoAll.bystanderTests = AutoAll.bystanderTests or {}
    table.insert(AutoAll.bystanderTests, function(z) if isCompanion(z) then return true end return nil end)
    local base = AutoAll.checkSafety
    AutoAll.checkSafety = function(task, ...)
        local why = base(task, ...)
        local zText = nil pcall(function() zText = getText("UI_AA_stop_zombie") end)
        if why and why == zText and task and task.player and not realZombieNear(task.player) then
            return nil   -- the only "zombie" about is your companion
        end
        return why
    end
    print("[SWMCompat] Auto All: companion is not a zombie")
    return true
end
hookAutoAll()
Events.OnGameStart.Add(hookAutoAll)

-- ---------------------------------------------------------------- door sounds where the door is
-- Their door code opens doors "as you" (the game needs a real player), so the creak played at YOUR ears, full
-- volume, even from another house. Ordinary doors are now opened quietly and the sound plays AT the door
-- (it fades with distance like any other sound). Double and garage doors keep their own code.
local function isSpecialDoor(door)
    local special = false
    pcall(function() special = IsoDoor.getDoubleDoorIndex(door) ~= -1 end)
    if not special then pcall(function() special = instanceof(door, "IsoDoor") and IsoDoor.getGarageDoorIndex(door) ~= -1 end) end
    return special
end
function SWMQuietToggleDoor(door)
    if not door then return false end
    local wasOpen = door:IsOpen()
    local ok = pcall(function()
        local square = door:getSquare()
        door:DirtySlice()
        IsoGridSquare.RecalcLightTime = -1.0
        square:InvalidateSpecialObjectPaths()
        door:ToggleDoorSilent()
        square:RecalcProperties()
        pcall(function() door:syncIsoObject(false, 1, nil, nil) end)
        pcall(function() LuaEventManager.triggerEvent("OnContainerUpdate") end)
        pcall(function() door:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_OBJECT_MODIFY) end)
    end)
    local open = door:IsOpen()
    if not ok or open == wasOpen then return false end
    pcall(function()
        local sq = door:getSquare()
        local prefix = "WoodDoor" pcall(function() prefix = door:getSoundPrefix() or "WoodDoor" end)
        getWorld():getFreeEmitter(sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ()):playSound(prefix .. (open and "Open" or "Close"))
    end)
    return true
end
local function hookDoorSound()
    if not (BridgeMove and BridgeMove.toggleDoor) or BridgeMove.SWMDoorSoundHooked then return BridgeMove ~= nil end
    BridgeMove.SWMDoorSoundHooked = true
    local base = BridgeMove.toggleDoor
    BridgeMove.toggleDoor = function(b, door, kind, ...)
        if door and kind ~= "double" and kind ~= "garage" and not isSpecialDoor(door) and door.ToggleDoorSilent then
            return SWMQuietToggleDoor(door)
        end
        return base(b, door, kind, ...)
    end
    log("door sounds now play at the door")
    return true
end
hookDoorSound()
Events.OnGameStart.Add(hookDoorSound)
