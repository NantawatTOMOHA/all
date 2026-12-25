--[[
    Stay With Me: Sim Life - Batch 7.
      * Fill trunk: they walk to the LAST CAR YOU DROVE and put everything that isn't
        a favourite (and isn't worn or their weapon) in the trunk, until it's full.
      * Clear and loot this floor: they kill and loot every room on the floor you're on
        (through doors, never up or down stairs). They don't go to the car on their own.
      * Your shout / whisper: they copy it in text (no noise, zombies don't hear it).
      * Helicopter: they scream (in text).
    Works for he / she / they.
]]
local B = {}
SWMBatch = B
local TAG = "[SWMBatch7] "
local function log(m) print(TAG .. tostring(m)) end
local function body() if Bridge and Bridge.alive and Bridge.alive() then return Bridge.body end end
local function pick(t) return t[1 + ZombRand(#t)] end
local function say(t) if SWMChill and SWMChill.say then SWMChill.say(t) else pcall(function() Bridge.say(t) end) end end
local function joined() return not (SWMLife and SWMLife.met and not SWMLife.met()) end
local function d2(ax, ay, bx, by) return (ax - bx) ^ 2 + (ay - by) ^ 2 end
local function halo(t) pcall(function() SWMHalo(getPlayer(), t) end) end

-- ------------------------------------------------------------- remember the last car you drove
-- Every second while you're driving we note the car and where it is, so after you get out
-- we know exactly where it's parked.
local function vid(v)
    local id = nil
    pcall(function() id = v:getSqlId() end)
    if id == nil or id == -1 then pcall(function() id = "k" .. tostring(v:getKeyId()) end) end
    return id
end
local function rememberCar(p, v)
    if not p or not v then return end
    p:getModData().SWMLastCar = { x = v:getX(), y = v:getY(), z = v:getZ(), id = vid(v) }
end
local carTick = 0
Events.OnTick.Add(function()
    carTick = carTick + 1
    if (carTick + 7) % 60 ~= 0 then return end
    local p = getPlayer()
    if not p then return end
    local v = nil pcall(function() v = p:getVehicle() end)
    if v then pcall(rememberCar, p, v) end
end)
local function lastCar(p)
    local rec = p:getModData().SWMLastCar
    if not rec then return nil end
    -- look for it around where it was parked (vehicles sit on squares)
    local cell, best, bd = getCell(), nil, 1e18
    local rx, ry, rz = math.floor(rec.x), math.floor(rec.y), math.floor(rec.z or 0)
    for dx = -6, 6 do
        for dy = -6, 6 do
            local sq = cell:getGridSquare(rx + dx, ry + dy, rz)
            local v = nil
            if sq then pcall(function() v = sq:getVehicleContainer() end) end
            if v then
                if rec.id ~= nil and vid(v) == rec.id then return v end
                local d = d2(v:getX(), v:getY(), rec.x, rec.y)
                if d < bd then best, bd = v, d end
            end
        end
    end
    return best
end
local function trunkOf(v)
    local part, cont = nil, nil
    pcall(function()
        for i = 0, v:getPartCount() - 1 do
            local pt = v:getPartByIndex(i)
            local id = (pt:getId() or ""):lower()
            local c = pt:getItemContainer()
            if c and (id:find("truckbed") or id:find("trunk")) then part, cont = pt, c return end
        end
    end)
    return part, cont
end

-- ------------------------------------------------------------- trunk
-- open / shut the trunk lid (so you can see them doing it)
local function trunkDoor(v, open)
    pcall(function()
        for _, id in ipairs({ "TrunkDoor", "DoorRear", "TrunkDoorOpen" }) do
            local pt = v:getPartById(id)
            local door = pt and pt.getDoor and pt:getDoor()
            if door then
                if door:isLocked() then door:setLocked(false) end
                door:setOpen(open)
                pcall(function() v:transmitPartDoor(pt) end)
                return
            end
        end
    end)
end
local FULL = { "It's full, I can't fit any more.", "Trunk's full! No more room.", "That's it, it's packed. I can't fit any more." }
local DONE = { "All in the trunk!", "Done. Car's loaded.", "There. All packed away.", "Trunk's sorted." }
local function keepIt(b, it)
    local keep = false
    pcall(function()
        keep = it:isFavorite() or b:isEquipped(it) or b:isEquippedClothing(it)
            or (BridgeWeapon and BridgeWeapon.isAssigned and BridgeWeapon.isAssigned(b, it))
            or (BridgeInventory and BridgeInventory.keepOnHer and BridgeInventory.keepOnHer(b, it))
    end)
    return keep
end
-- everything she carries that can go: main inventory + inside her worn bags
local function looseItems(b)
    local out = {}
    local function add(inv, depth)
        if not inv then return end
        local items = inv:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it and not keepIt(b, it) then
                out[#out + 1] = { it = it, from = inv }
            elseif it and depth == 0 and it:IsInventoryContainer() then
                pcall(function() add(it:getInventory(), 1) end)   -- a bag she wears: empty it
            end
        end
    end
    pcall(function() add(b:getInventory(), 0) end)
    return out
end
local function moveAll(b, cont)
    local moved, full = 0, false
    local p = getPlayer()
    for _, e in ipairs(looseItems(b)) do
        local fits = false
        pcall(function() fits = cont:hasRoomFor(p, e.it) end)
        if not fits then
            pcall(function()
                local w = e.it:getActualWeight() or e.it:getWeight() or 0
                fits = cont:getCapacityWeight() + w <= cont:getEffectiveCapacity(p)
            end)
        end
        if fits then
            local ok = pcall(function()
                e.from:DoRemoveItem(e.it)
                if isClient() then pcall(function() sendRemoveItemFromContainer(e.from, e.it) end) end
                cont:AddItem(e.it)
                if isClient() then pcall(function() sendAddItemToContainer(cont, e.it) end) end
            end)
            if ok then moved = moved + 1 end
        else
            full = true
        end
    end
    pcall(function() if BridgeInventory and BridgeInventory.rebuild then BridgeInventory.rebuild(b) end end)
    pcall(function() ISInventoryPage.dirtyUI() end)
    return moved, full
end

B.job = nil
local function sendTo(x, y, z)
    pcall(function() Bridge.setMode("wait") end) B.ourWait = true
    local st = Bridge.store
    if st then st.waitX, st.waitY, st.waitZ = x, y, z end
    Bridge.pose = nil
    Bridge.target = { x = x, y = y, z = z }
    Bridge.targetSince = Bridge.time
end
local function backToYou()
    pcall(function() Bridge.setPose(nil) end)
    pcall(function() Bridge.setMode("follow") end)
end

function B.trunk()
    local p, b = getPlayer(), body()
    if not p then return end
    -- they're sat in the car with you: they hop out first, then fill the trunk
    if not b then
        local inside = false pcall(function() inside = BridgeCar and BridgeCar.isInside and BridgeCar.isInside() end)
        if inside then
            local car = nil pcall(function() car = BridgeCar.car or p:getVehicle() end)
            pcall(function() Bridge.setMode("wait") end) B.ourWait = true        -- so they don't climb straight back in
            pcall(function() BridgeCar.stop("fill trunk") end)
            Bridge.parked = false
            -- they appear at the back of the car, by the trunk
            local tx, ty, tz = nil, nil, nil
            pcall(function()
                local part = trunkOf(car)
                local c = car:getAreaCenter(part:getArea())
                if c then tx, ty, tz = c:getX(), c:getY(), car:getZ() end
            end)
            pcall(function() Bridge.spawnZombie(tx, ty, tz) end)
            B.trunkAfterSpawn = { untilMs = getTimestampMs() + 10000, car = car }
            log("trunk: getting out of the car first")
        end
        return
    end
    -- were they clearing a floor? put their fight style back first
    if B.job and B.job.kind == "sweep" and B.job.oldCombat then pcall(function() Bridge.setCombat(B.job.oldCombat) end) end
    -- which car: the one you're sitting in, else the one you're standing by, else the last one you drove
    local v = nil
    pcall(function() v = p:getVehicle() end)
    if not v then
        local cell, bd = getCell(), 8 * 8
        local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
        for dx = -6, 6 do
            for dy = -6, 6 do
                local sq = cell:getGridSquare(px + dx, py + dy, pz)
                local car = nil
                if sq then pcall(function() car = sq:getVehicleContainer() end) end
                if car then
                    local d = d2(car:getX(), car:getY(), p:getX(), p:getY())
                    if d < bd then v, bd = car, d end
                end
            end
        end
    end
    if not v then v = lastCar(p) end
    if not v then say("Which car? Get in it or stand by it so I know.") return end
    rememberCar(p, v)
    if d2(v:getX(), v:getY(), b:getX(), b:getY()) > 150 * 150 then say("The car's too far away.") return end
    local part, cont = trunkOf(v)
    if not cont then say("This car hasn't got a trunk.") return end
    if #looseItems(b) == 0 then say("I've got nothing to put in there.") return end
    -- stand at the back of the car
    local tx, ty = v:getX(), v:getY()
    pcall(function()
        local c = v:getAreaCenter(part:getArea())
        if c then tx, ty = c:getX(), c:getY() end
    end)
    if SWMChill and SWMChill.on and SWMChill.stop then pcall(SWMChill.stop, false) end
    say(pick({ "On it. Loading the car.", "Okay, trunk run!", "Back in a sec." }))
    sendTo(tx, ty, v:getZ())
    B.job = { kind = "trunk", v = v, cont = cont, tx = tx, ty = ty, untilMs = getTimestampMs() + 60000 }
    log("trunk: heading to the car")
end

-- unload the trunk: she goes to the car and takes what she can carry out of it (you can take it off her after)
function B.unloadTrunk()
    local p, b = getPlayer(), body()
    if not p or not b then return end
    local v = nil
    pcall(function() v = p:getVehicle() end)
    if not v then
        local cell, bd = getCell(), 8 * 8
        local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
        for dx = -6, 6 do for dy = -6, 6 do
            local sq = cell:getGridSquare(px + dx, py + dy, pz)
            local car = nil
            if sq then pcall(function() car = sq:getVehicleContainer() end) end
            if car then
                local d = d2(car:getX(), car:getY(), p:getX(), p:getY())
                if d < bd then v, bd = car, d end
            end
        end end
    end
    if not v then v = lastCar(p) end
    if not v then say("Which car? Stand by it so I know.") return end
    rememberCar(p, v)
    if d2(v:getX(), v:getY(), b:getX(), b:getY()) > 150 * 150 then say("The car's too far away.") return end
    local part, cont = trunkOf(v)
    if not cont then say("This car hasn't got a trunk.") return end
    local n = 0 pcall(function() n = cont:getItems():size() end)
    if n == 0 then say("The trunk's empty.") return end
    local tx, ty = v:getX(), v:getY()
    pcall(function() local c = v:getAreaCenter(part:getArea()) if c then tx, ty = c:getX(), c:getY() end end)
    if SWMChill and SWMChill.on and SWMChill.stop then pcall(SWMChill.stop, false) end
    say(pick({ "Unloading the car, on it.", "Okay, I'll grab what I can.", "Trunk run, the other way!" }))
    sendTo(tx, ty, v:getZ())
    B.job = { kind = "untrunk", v = v, cont = cont, tx = tx, ty = ty, untilMs = getTimestampMs() + 60000 }
end
local function takeFrom(b, cont)
    local moved, full = 0, false
    local inv = b:getInventory()
    local list = {}
    pcall(function() local items = cont:getItems() for i = 0, items:size() - 1 do list[#list + 1] = items:get(i) end end)
    for _, it in ipairs(list) do
        local load, cap = 0, 0
        pcall(function() load = BridgeInventory.mainLoad(b) cap = BridgeInventory.herCapacity() end)
        local w = 0 pcall(function() w = it:getActualWeight() or it:getWeight() or 0 end)
        if cap > 0 and load + w > cap then full = true break end
        local ok = pcall(function()
            cont:DoRemoveItem(it)
            if isClient() then pcall(function() sendRemoveItemFromContainer(cont, it) end) end
            inv:AddItem(it)
        end)
        if ok then moved = moved + 1 end
    end
    pcall(function() if BridgeInventory and BridgeInventory.rebuild then BridgeInventory.rebuild(b) end end)
    pcall(function() ISInventoryPage.dirtyUI() end)
    return moved, full
end
B.takeFrom = takeFrom

-- ------------------------------------------------------------- loot this floor
local UP = { "I hear something upstairs. This way.", "There's an upstairs. Want to check it with me?", "Stairs here. Come on, up we go?" }
local DOWN = { "There's a downstairs. I heard something down there.", "Basement this way. Come with me?", "Stairs going down here." }
local function bldOf(sq) local bl = nil pcall(function() bl = sq:getBuilding() end) return bl end
local function bounds(bld)
    local x1, y1, x2, y2
    pcall(function() local d = bld:getDef() x1, y1, x2, y2 = d:getX(), d:getY(), d:getX2(), d:getY2() end)
    return x1, y1, x2, y2
end
local function floorHasRooms(bld, z)
    local x1, y1, x2, y2 = bounds(bld)
    if not x1 then return false end
    local cell = getCell()
    for x = x1, x2, 2 do
        for y = y1, y2, 2 do
            local sq = cell:getGridSquare(x, y, z)
            if sq and sq:getRoom() and bldOf(sq) == bld then return true end
        end
    end
    return false
end
local function stairsOn(bld, z, up)
    local x1, y1, x2, y2 = bounds(bld)
    if not x1 then return nil end
    local cell = getCell()
    for x = x1, x2 do
        for y = y1, y2 do
            local sq = cell:getGridSquare(x, y, z)
            if sq and bldOf(sq) == bld then
                local has = false pcall(function() has = sq:HasStairs() end)
                if has then return sq end
            end
        end
    end
    -- going down: the stairs' bottom is on the floor below, so look there and stand at the top
    if not up then
        for x = x1, x2 do
            for y = y1, y2 do
                local sq = cell:getGridSquare(x, y, z - 1)
                local has = false pcall(function() has = sq and sq:HasStairs() end)
                if has then return cell:getGridSquare(x, y, z) or sq end
            end
        end
    end
    return nil
end
function B.showStairs(bld, z, up)
    local s = stairsOn(bld, z, up)
    say(pick(up and UP or DOWN))
    if s then
        sendTo(s:getX() + 0.5, s:getY() + 0.5, z)
        B.job = { kind = "stairs", untilMs = getTimestampMs() + 25000 }
    end
end

-- ------------------------------------------------------------- clear and loot (one key, like a squadmate)
-- They take the OTHER half of the building (on your floor), kill what's there, loot it,
-- then carry it to the last car you drove and come back. You do your half.
local SPLIT = { "On it. Clearing this floor.", "Leave it to me.", "I'll sweep this floor.", "Covering this floor!" }
local CLEAR = { "Floor's clear!", "Clear! All looted.", "That's this floor done." }
local function herHalf(bld, p)
    return bounds(bld)          -- the whole floor you're on (every room, through doors; no stairs)
end
local function sweepTargets(J)
    local targets = {}
    pcall(function() targets = BridgeWorkSelect.lootTargets({ x1 = J.x1, y1 = J.y1, x2 = J.x2, y2 = J.y2, z = J.z }) end)
    local mine = {}
    for _, t in ipairs(targets or {}) do
        local tsq = nil
        pcall(function() tsq = getCell():getGridSquare(t.x, t.y, t.z or J.z) end)
        -- shelves, cupboards and other containers only: never bodies
        if t.kind ~= "body" and (tsq == nil or bldOf(tsq) == J.bld) then mine[#mine + 1] = t end
    end
    return mine
end
function B.sweep()
    local p, b = getPlayer(), body()
    if not p or not b then return end
    local sq = p:getSquare()
    local bld = sq and bldOf(sq)
    if not bld then say("Get us inside a building first.") return end
    local x1, y1, x2, y2 = herHalf(bld, p)
    if not x1 then return end
    if SWMChill and SWMChill.on and SWMChill.stop then pcall(SWMChill.stop, true) end
    -- "wait" mode: they stay on this floor, even when you go and get the car
    pcall(function() Bridge.setMode("wait") end) B.ourWait = true
    local st = Bridge.store
    local J = { kind = "sweep", bld = bld, z = math.floor(p:getZ()), x1 = x1, y1 = y1, x2 = x2, y2 = y2,
                oldCombat = st and st.combat, started = getTimestampMs(),
                home = { x = b:getX(), y = b:getY(), z = b:getZ() } }   -- where you told them: they come back here after
    pcall(function() Bridge.setCombat("aggressive") end)   -- they kill what's on this floor
    B.job = J
    say(pick(SPLIT))
    log("sweep: this floor " .. x1 .. "," .. y1 .. " to " .. x2 .. "," .. y2)
    -- get going straight away: up off the seat, and start looting now (not on the next check)
    pcall(function() if SWMChill and SWMChill.sittingNow and SWMChill.sittingNow(b) then SWMChill.forceStand() end end)
    pcall(function() B.sweepTick(J, p, b, getTimestampMs()) end)
end
local function endSweep(J)
    if J.oldCombat then pcall(function() Bridge.setCombat(J.oldCombat) end) end
    -- stop looting right away, sounds and all
    pcall(function() if BridgeTask.active then BridgeTask.cancel("called") end end)
    pcall(function() Bridge.setPose(nil) end)
    pcall(function() local b = body() if b then b:getEmitter():stopAll() end end)
end
-- They keep at it until YOU call them ("Come with me" / any order). Getting in the car doesn't pull them away.
-- the rooms on this floor, nearest first (for clearing the floor once their bags are full)
local function floorRooms(J, b)
    local list = {}
    pcall(function()
        local rooms = J.bld:getDef():getRooms()
        for i = 0, rooms:size() - 1 do
            local r = rooms:get(i)
            if r:getZ() == J.z then
                list[#list + 1] = { x = (r:getX() + r:getX2()) / 2, y = (r:getY() + r:getY2()) / 2 }
            end
        end
    end)
    -- visit them in a sensible order: always the nearest one next
    local out, cx, cy = {}, b:getX(), b:getY()
    while #list > 0 do
        local bi, bd = 1, 1e18
        for k, r in ipairs(list) do local d = d2(r.x, r.y, cx, cy) if d < bd then bi, bd = k, d end end
        local r = table.remove(list, bi)
        out[#out + 1] = r
        cx, cy = r.x, r.y
    end
    return out
end
local function goBack(J)
    J.done = true
    J.doneAt = getTimestampMs()
    if J.home then
        Bridge.pose = nil
        Bridge.target = { x = J.home.x, y = J.home.y, z = J.home.z }
        Bridge.targetSince = Bridge.time
    end
end
B.sweepTick = function(J, p, b, t)
    -- you called them (Come with me): done
    if Bridge.mode == "follow" then
        endSweep(J) B.job = nil log("sweep: you called them")
        say(pick({ "Okay, coming!", "On my way.", "Coming, coming!" }))
        return
    end
    -- where they wait between jobs: here while working, back where you told them once done
    if not BridgeTask.active and not J.patrol then
        local st = Bridge.store
        if st then
            if J.done and J.home then st.waitX, st.waitY, st.waitZ = J.home.x, J.home.y, J.home.z
            else st.waitX, st.waitY, st.waitZ = b:getX(), b:getY(), b:getZ() end
        end
    end
    -- fight properly while you're close; when you've gone (to the car), just defend themselves
    local near = d2(p:getX(), p:getY(), b:getX(), b:getY()) < 12 * 12 and math.abs(p:getZ() - b:getZ()) < 1
    if BridgeFight then BridgeFight.guardOnly = not near end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then
        -- fighting: let them get on with it. If nobody is being fought after a moment
        -- (a zombie only they can see), let them pick it on their own eyes.
        J.fought = true
        J.dangerSince = J.dangerSince or t
        local fighting = BridgeFight and BridgeFight.target ~= nil
        J.selfFight = (not fighting and t > J.dangerSince + 1500) or (J.selfFight and fighting)
        J.nextScan = 0                                      -- back to looting the moment it's dead
        return
    end
    J.dangerSince, J.selfFight = nil, nil
    if J.done then
        -- finished: waiting for you. When you come back close, they follow you again by themselves
        local close = d2(p:getX(), p:getY(), b:getX(), b:getY()) < 4 * 4 and math.abs(p:getZ() - b:getZ()) < 1
        if close and t > (J.doneAt or 0) + 3000 then
            say(pick({ "Phew, you're back!", "There you are! Let's go.", "Finally! I was getting worried.", "Oh thank god. Lead the way." }))
            endSweep(J) B.job = nil backToYou()
            log("sweep: you came back, following again")
            return
        end
        -- every now and then, call out for you
        if t >= (J.callAt or 0) then
            J.callAt = t + 40000 + ZombRand(25000)
            if J.calledOnce then
                if J.full then say(pick({ "Hey! I'm full! Where are you?", "Come get me, my bags are heavy!", "Hello? I'm still here, bags full!" }))
                else say(pick({ "Hey! Where are you?", "I'm still waiting here!", "Come get me when you're ready!", "Hello? Anyone?" })) end
            end
            J.calledOnce = true
        end
        return
    end
    -- looting: notice quickly when the bags are full, and switch to clearing the rest of the floor
    if BridgeTask.active then
        J.seenActive = true
        if t >= (J.fullCheck or 0) then
            J.fullCheck = t + 2000
            local fits = true pcall(function() fits = BridgeTask.lootAnyFits(b) end)
            if fits == false then
                pcall(function() BridgeTask.cancel("bags full") end)
                J.full = true
                say(pick({ "My bags are full! I'll finish clearing the floor.", "Can't carry any more. Just checking the rest of the rooms.",
                           "Full up. I'll make sure the floor's clear." }))
            end
        end
        return
    end
    -- bags full: walk through every room on the floor (killing anything there), then go back
    if J.full or J.patrol then
        if not J.patrol then J.patrol = floorRooms(J, b) J.pi = 0 end
        local r = J.patrol[J.pi]
        if not r or d2(b:getX(), b:getY(), r.x, r.y) < 2 * 2 or t > (J.roomUntil or 0) then
            J.pi = J.pi + 1
            r = J.patrol[J.pi]
            if not r then
                J.patrol = nil
                goBack(J)
                say("Floor's clear. My bags are full, come get me, or say Fill trunk.")
                return
            end
            J.roomUntil = t + 20000
            local st = Bridge.store
            if st then st.waitX, st.waitY, st.waitZ = r.x, r.y, J.z end
            Bridge.pose = nil
            Bridge.target = { x = r.x, y = r.y, z = J.z }
            Bridge.targetSince = Bridge.time
        end
        return
    end
    -- not looting right now: look for more (at most every 4 seconds, scanning is heavy)
    if t < (J.nextScan or 0) then return end
    J.nextScan = t + 2000
    local list = sweepTargets(J)
    local res = "no targets"
    if #list > 0 and (J.tries or 0) <= 20 then pcall(function() res = tostring(BridgeTask.start("lootArea", list)) end) end
    if res == "started" then J.seenActive = true J.tries = 0 return end   -- only failed starts count as tries
    J.tries = (J.tries or 0) + 1
    if res == "busy" then return end
    if res == "unavailable" and #list > 0 then
        -- bags full: clear the floor first, then go back
        J.full = true
        say(pick({ "My bags are full! I'll finish clearing the floor.", "Full up. I'll make sure the floor's clear." }))
        return
    end
    if res ~= "no targets" and #list > 0 and J.tries <= 20 then return end  -- try again in a moment
    -- nothing left: back to where you told them, and wait there until you call them
    goBack(J)
    say(pick(CLEAR))
    say(pick({ "Done! I'll wait where you left me.", "Floor's clean. Heading back to wait for you.", "All done. I'll be where you told me." }))
end

B.lootFloor = function() return B.sweep() end

-- while clearing a floor: a zombie that only THEY can see (behind you, round a corner)
-- still gets fought, instead of them standing there staring at it
local function hookSelfFight()
    if not (BridgeFight and BridgeFight.update and BridgeData and BridgeData.owner) then return false end
    if BridgeFight.SWMSelfFight then return true end
    BridgeFight.SWMSelfFight = true
    local base = BridgeFight.update
    BridgeFight.update = function(b, ...)
        local J = B.job
        if not (J and J.kind == "sweep" and J.selfFight and b) then return base(b, ...) end
        local owner = BridgeData.owner
        BridgeData.owner = function() return b end
        local ok, res = pcall(base, b, ...)
        BridgeData.owner = owner
        if not ok then error(res) end
        return res
    end
    return true
end
if not hookSelfFight() then Events.OnGameStart.Add(hookSelfFight) end

-- while clearing a floor, no "zombies, I'll get back to it" line: zombies are the job
local function hookJobDanger()
    if not (Bridge and Bridge.speak) then return false end
    if Bridge.SWMNoJobDanger then return true end
    Bridge.SWMNoJobDanger = true
    local base = Bridge.speak
    Bridge.speak = function(key, ...)
        if key == "JobDanger" and B.job and B.job.kind == "sweep" then return end
        return base(key, ...)
    end
    return true
end
if not hookJobDanger() then Events.OnGameStart.Add(hookJobDanger) end   -- "Clear and loot this floor"

-- ------------------------------------------------------------- job tick
local jt = 0
Events.OnTick.Add(function()
    jt = jt + 1
    if (jt + 20) % 20 ~= 0 then return end
    local W = B.trunkAfterSpawn
    if W then
        if body() then B.trunkAfterSpawn = nil pcall(B.trunk)
        elseif getTimestampMs() > W.untilMs then B.trunkAfterSpawn = nil pcall(function() Bridge.setMode("follow") end) log("trunk: they didn't get out") end
    end
    local J = B.job
    if not J then return end
    local p, b = getPlayer(), body()
    if not p or not b then B.job = nil return end
    local t = getTimestampMs()
    if J.kind == "sweep" then B.sweepTick(J, p, b, t) return end
    if J.kind == "body" then B.bodyTick(J, p, b, t) return end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then B.job = nil backToYou() return end
    if J.kind == "trunk" then
        local close = d2(b:getX(), b:getY(), J.tx, J.ty) < 2.2 * 2.2
        if close and not J.at then
            J.at = t
            pcall(function() b:faceLocationF(J.v:getX(), J.v:getY()) end)
            pcall(function() Bridge.setPose("LootMid", 3) end)
            trunkDoor(J.v, true)
        elseif J.at and t - J.at > 2500 then
            local moved, full = moveAll(b, J.cont)
            trunkDoor(J.v, false)
            if full then say(pick(FULL)) elseif moved > 0 then say(pick(DONE)) else say("Hmm, nothing would go in.") end
            log("trunk: moved " .. moved .. (full and " (full)" or ""))
            B.job = nil
            backToYou()
        elseif t > J.untilMs then
            say("I can't get to the car.")
            B.job = nil
            backToYou()
        end
    elseif J.kind == "untrunk" then
        local close = d2(b:getX(), b:getY(), J.tx, J.ty) < 2.2 * 2.2
        if close and not J.at then
            J.at = t
            pcall(function() b:faceLocationF(J.v:getX(), J.v:getY()) end)
            pcall(function() Bridge.setPose("LootMid", 3) end)
            trunkDoor(J.v, true)
        elseif J.at and t - J.at > 2500 then
            local moved, full = B.takeFrom(b, J.cont)
            trunkDoor(J.v, false)
            if moved == 0 then say(full and "My bags are already full." or "Nothing came out.")
            elseif full then say("Got what I can carry. There's more in there.")
            else say(pick({ "Trunk's empty. It's all on me now.", "Got the lot!", "All out." })) end
            B.job = nil
            backToYou()
        elseif t > J.untilMs then
            say("I can't get to the car.")
            B.job = nil
            backToYou()
        end
    elseif J.kind == "loot" then
        if BridgeTask.active then J.seenActive = true return end
        if not J.seenActive and t - J.started < 4000 then return end
        -- done with this floor
        B.job = nil
        if J.up or J.down then B.showStairs(J.bld, J.z, J.up) else say(pick({ "Floor done!", "That's everything here.", "All done. Got some good stuff." })) backToYou() end
    elseif J.kind == "stairs" then
        local pClose = d2(p:getX(), p:getY(), b:getX(), b:getY()) < 3 * 3
        if pClose or t > J.untilMs or math.abs(p:getZ() - b:getZ()) > 0.5 then B.job = nil backToYou() end
    end
end)

-- ------------------------------------------------------------- copy your shout / whisper (text only)
local SHOUT = { "HEY! OVER HERE!", "OI!", "HELLO?!", "ANYONE THERE?!", "COME ON THEN!" }
local WHISPER = { "psst...", "shh...", "(whispers) over here...", "...quiet..." }
Events.OnKeyPressed.Add(function(key)
    local p, b = getPlayer(), body()
    if not p or not b or not joined() or p:isDead() then return end
    local k = nil pcall(function() k = getCore():getKey("Shout") end)
    if not k or key ~= k then return end
    if math.abs(p:getZ() - b:getZ()) > 1 or d2(p:getX(), p:getY(), b:getX(), b:getY()) > 30 * 30 then return end
    local sneaking = false pcall(function() sneaking = p:isSneaking() end)
    local line = sneaking and pick(WHISPER) or pick(SHOUT)
    -- nothing about? then it's a bit odd: they tease you instead of joining in
    local any = false
    pcall(function()
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z and z ~= b and z:isAlive() and d2(z:getX(), z:getY(), p:getX(), p:getY()) < 30 * 30 then any = true break end
        end
    end)
    if not any and ZombRand(2) == 0 then
        line = sneaking and pick({ "Why are we whispering? There's no one here.", "...are we playing spies now?", "Shh yourself.",
                                   "(whispers back) ...what are we whispering about?" })
            or pick({ "Did you mean to do that?", "Who are you shouting at? There's nobody here.", "Okay... you good?",
                      "Echo! ...echo... Sorry, couldn't help it.", "You know shouting brings them, right?", "Inside voice, please." })
        sneaking = true   -- said, not shouted back
    end
    -- a moment after you, like they're joining in
    B.echoAt, B.echoLine, B.echoQuiet = getTimestampMs() + 700, line, sneaking
end)
-- their voice too: a man's or a woman's shout / whisper, played only for you (zombies can't hear it)
local function voiceShout(b, whisper)
    if SWMChill and SWMChill.quiet then return end           -- "Keep it down"
    local g = nil pcall(function() g = BridgeData.genderOf(Bridge.store) end)
    if g ~= "male" and g ~= "female" then return end          -- nothing for anyone else
    local who = g == "male" and "Male" or "Female"
    local name = whisper and ("Voice" .. who .. (ZombRand(2) == 0 and "WhisperPsst" or "WhisperHey")) or ("Voice" .. who .. "ShoutHey")
    pcall(function() getWorld():getFreeEmitter(b:getX(), b:getY(), b:getZ()):playSound(name) end)
end
Events.OnTick.Add(function()
    if B.echoAt and getTimestampMs() >= B.echoAt then
        local l, q = B.echoLine, B.echoQuiet
        B.echoAt, B.echoLine, B.echoQuiet = nil, nil, nil
        say(l)
        local b = body()
        if b then voiceShout(b, q) end
    end
end)

-- ------------------------------------------------------------- helicopter: they freak out the whole time it's around
local HELI = { "AAAAH! HELICOPTER!", "IS THAT A HELICOPTER?! It's going to bring them ALL here!", "AAAH! Get inside! Get INSIDE!",
               "WHAT IS THAT?! ...Oh no. Oh no no no.", "HEY! DOWN HERE! ...No wait, don't, the zombies!" }
local HELI_MORE = { "It's STILL there!", "Why won't it go away?!", "Stay down! Stay DOWN!", "They're all coming, I can hear them!",
                    "Go away go away go away...", "Don't move. Don't. Move.", "Is it gone? ...NO IT'S NOT!", "My heart can't take this!" }
-- indoors: a bit calmer, hoping the walls hide you
local HELI_IN = { "Stay away from the windows. We might be safe in here.", "Shh... if we stay inside, maybe they'll pass us by.",
                  "Good thing we're indoors. Keep the lights low.", "Don't go out there. Not now.", "We're safe in here. We're safe in here. Right?" }
-- outside with you: it's right on top of you both
local HELI_OUT = { "It's right above us!", "It's following US! Why is it following us?!", "We need to get off the street!",
                   "Keep moving, keep moving!", "Find cover! Anywhere!" }
local HELI_FIRST_IN = { "Is that a helicopter?! Stay away from the windows!", "Oh no. Helicopter. Good thing we're inside.",
                        "Hear that? Helicopter. Nobody move." }
local HELI_GONE = { "...Is it gone? I think it's gone.", "Okay. Okay. It's gone. Breathe.", "Never. Again." }
B.heliUntil, B.heliNext, B.heliOn = 0, 0, false
local lastLoud = -1e12
if Events.OnWorldSound then
    -- Only a real helicopter: house/car alarms and far-off gunshots are loud too. A helicopter MOVES, so a loud
    -- sound has to come from a new spot (8+ tiles from the last one) within a minute. Never when helicopters are off.
    local lastX, lastY = nil, nil
    Events.OnWorldSound.Add(function(x, y, z, radius, volume, source)
        if (tonumber(radius) or 0) < 300 then return end
        local heliSetting = 2
        pcall(function() heliSetting = SandboxVars.Helicopter or 2 end)
        if heliSetting == 1 then return end   -- helicopters: never
        local t = getTimestampMs()
        if B.heliOn then B.heliSeen() lastX, lastY, lastLoud = x, y, t return end
        local moved = lastX ~= nil and t - lastLoud < 60000 and ((x - lastX) ^ 2 + (y - lastY) ^ 2) > 8 * 8
        lastX, lastY, lastLoud = x, y, t
        if moved then B.heliSeen() end
    end)
end
-- a helicopter is around: keeps them going for 30s after its last loud noise
function B.heliSeen()
    local t = getTimestampMs()
    if not B.heliOn then B.heliOn = true B.heliNext = 0 B.heliFirst = true end
    B.heliUntil = math.max(B.heliUntil, t + 75000)   -- the event goes quiet for long stretches while still overhead
end
local heliTick = 0
Events.OnTick.Add(function()
    heliTick = heliTick + 1
    if (heliTick + 33) % 30 ~= 0 or not B.heliOn then return end
    local t = getTimestampMs()
    local b = body()
    if t > B.heliUntil then
        B.heliOn = false
        if B.testSound and B.testEmitter then pcall(function() B.testEmitter:stopSound(B.testSound) end) end
        B.testSound, B.testEmitter = nil, nil
        if b and joined() then say(pick(HELI_GONE)) end
        return
    end
    if not b or not joined() or t < B.heliNext then return end
    B.heliNext = t + 8000 + ZombRand(8000)
    local inside = false
    pcall(function() local sq = b:getSquare() inside = sq ~= nil and not sq:isOutside() and sq:getRoom() ~= nil end)
    -- at home and caught outside (a smoke, the garden): drop it and get back in
    if not inside and SWMChill and SWMChill.on and SWMChill.act then
        pcall(function() SWMChill.hush() end)
        SWMChill.calmAt = nil
    end
    -- inside: indoor lines only. Outside: it's about the two of you out there (never "we're safe in here")
    if inside then say(pick(B.heliFirst and HELI_FIRST_IN or HELI_IN))
    elseif B.heliFirst then say(pick(HELI))
    else say(pick(ZombRand(2) == 0 and HELI_OUT or HELI_MORE)) end
    B.heliFirst = false
    pcall(function() if SWMChill and SWMChill.voice then SWMChill.voice(ZombRand(2) == 0 and "Frustrated" or "NegativeOOOU") end end)
end)
function B.heliScream() B.heliSeen() end
-- TEST ONLY (remove before upload): pretend a helicopter is overhead for 40 seconds, with its sound (zombies don't hear it)
function B.testHeli()
    local p = getPlayer()
    if B.testSound and B.testEmitter then pcall(function() B.testEmitter:stopSound(B.testSound) end) end
    pcall(function()
        B.testEmitter = getWorld():getFreeEmitter(p:getX() + 15, p:getY() + 15, 0)
        B.testSound = B.testEmitter:playSound("Helicopter")
    end)
    B.heliSeen()
    B.heliUntil = getTimestampMs() + 40000
    log("TEST: helicopter for 40 seconds")
end

log("ready: trunk key, loot this floor, shout copy, helicopter scream")

-- heavy bags: every few minutes they remind you to take some stuff off them
local HEAVY = { "My bags are so heavy. Can you take some of this?", "Hey, unload me a bit? I'm carrying a house here.",
                "I'm full up. Take some stuff off me?", "My back's killing me. Grab some of this stuff?",
                "Can we drop some of this off? I can barely move." }
local heavyTick, heavyAt = 0, 0
Events.OnTick.Add(function()
    heavyTick = heavyTick + 1
    if (heavyTick + 46) % 300 ~= 0 then return end
    local b, p = body(), getPlayer()
    if not b or not p then return end
    local t = getTimestampMs()
    if t < heavyAt then return end
    local load, cap = 0, 0
    pcall(function() load = BridgeInventory.mainLoad(b) cap = BridgeInventory.herCapacity() end)
    if not cap or cap <= 0 or load < cap * 0.85 then return end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then return end
    if math.abs(p:getZ() - b:getZ()) >= 1 or d2(p:getX(), p:getY(), b:getX(), b:getY()) > 15 * 15 then return end
    heavyAt = t + 180000 + ZombRand(120000)   -- every 3 to 5 minutes
    say(pick(HEAVY))
end)

-- ------------------------------------------------------------- moving bodies with you
-- You drag a body somewhere: they grab another one nearby and bring it to the same spot.
-- (Their mod has no drag moves, so the body is tucked away while they carry it and put down at the pile.)
local function grappling(p)
    local yes = false
    pcall(function() yes = p:isGrappling() == true end)
    if not yes then pcall(function() yes = p:getGrapplingTarget() ~= nil end) end
    return yes
end
-- bodies already piled up (yours or hers) are never picked up again
B.piles = B.piles or {}
function B.onPile(x, y, z)
    for _, q in ipairs(B.piles) do
        if q.z == z and d2(x, y, q.x, q.y) < 2.5 * 2.5 then return true end
    end
    return false
end
local function corpseNear(b, pile, skip)
    local best, bd = nil, 1e9
    pcall(function()
        local cell, bx, by, bz = getCell(), math.floor(b:getX()), math.floor(b:getY()), math.floor(b:getZ())
        for dx = -10, 10 do for dy = -10, 10 do
            local sq = cell:getGridSquare(bx + dx, by + dy, bz)
            local list = sq and sq:getDeadBodys()
            if list and list:size() > 0 and (not pile or d2(bx + dx, by + dy, pile.x, pile.y) > 2.5 * 2.5)
                and not B.onPile(bx + dx, by + dy, bz) then
                -- the one you're holding is skipped; any other body, even right next to you, counts
                local pickC = nil
                for i = 0, list:size() - 1 do
                    local c = list:get(i)
                    local held = skip and skip.obj ~= nil and c == skip.obj
                    local onYou = skip and skip.obj == nil and bx + dx == skip.x and by + dy == skip.y and i == 0
                    if not held and not onYou then pickC = c break end
                end
                local d = dx * dx + dy * dy
                if pickC and d < bd then best, bd = pickC, d end
            end
        end end
    end)
    return best
end
local function putDown(c, x, y, z)
    pcall(function()
        local sq = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z))
        if not sq then return end
        c:setX(x) c:setY(y) c:setZ(z)
        sq:addCorpse(c, false)
    end)
end
local function endBody(J, at)
    if J.carry then
        local b = body()
        local x, y, z = J.carry.ox, J.carry.oy, J.carry.oz
        if at == "pile" and J.pile then x, y, z = J.pile.x + 0.5, J.pile.y + 0.5, J.pile.z
        elseif b then x, y, z = b:getX(), b:getY(), b:getZ() end
        putDown(J.carry.c, x, y, z)
        J.carry = nil
    end
    B.job = nil
    backToYou()
end
local function goTo(x, y, z)
    local st = Bridge.store
    if st then st.waitX, st.waitY, st.waitZ = x, y, z end
    Bridge.pose = nil
    Bridge.target = { x = x, y = y, z = z }
    Bridge.targetSince = Bridge.time
end
B.bodyTick = function(J, p, b, t)
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger or t > J.untilMs or (Bridge.mode == "follow" and J.started + 1500 < t) then endBody(J) return end
    if J.stage == "fetch" then
        local cs = nil pcall(function() cs = J.corpse:getSquare() end)
        if not cs then endBody(J) return end
        if d2(b:getX(), b:getY(), cs:getX() + 0.5, cs:getY() + 0.5) < 1.6 * 1.6 then
            pcall(function() b:faceLocationF(cs:getX() + 0.5, cs:getY() + 0.5) end)
            pcall(function() Bridge.setPose("LootLow", 2) end)
            J.stage, J.at = "grab", t
        elseif t >= (J.nudge or 0) then
            J.nudge = t + 3000
            goTo(cs:getX() + 0.5, cs:getY() + 0.5, cs:getZ())
        end
    elseif J.stage == "grab" then
        if t - J.at < 1500 then return end
        local ok = pcall(function()
            local c, sq = J.corpse, J.corpse:getSquare()
            J.carry = { c = c, ox = c:getX(), oy = c:getY(), oz = c:getZ() }
            sq:removeCorpse(c, false)
        end)
        if not ok then J.carry = nil endBody(J) return end
        J.stage = "carry"
        if J.pile then goTo(J.pile.x + 0.5, J.pile.y + 0.5, J.pile.z) end
    elseif J.stage == "carry" then
        if not J.pile then
            -- you're still dragging yours: walk along with you until you drop it
            if t >= (J.nudge or 0) then J.nudge = t + 2000 goTo(p:getX(), p:getY(), p:getZ()) end
            return
        end
        if d2(b:getX(), b:getY(), J.pile.x + 0.5, J.pile.y + 0.5) < 1.8 * 1.8 then
            pcall(function() Bridge.setPose("LootLow", 1.5) end)
            endBody(J, "pile")
            say(pick({ "There. One less.", "Pile's getting big.", "Ugh. Got it.", "Done. I need a wash." }))
        elseif t >= (J.nudge or 0) then
            J.nudge = t + 3000
            goTo(J.pile.x + 0.5, J.pile.y + 0.5, J.pile.z)
        end
    end
end
local dragTick, wasDragging = 0, false
Events.OnTick.Add(function()
    dragTick = dragTick + 1
    if (dragTick + 11) % 20 ~= 0 then return end
    local p, b = getPlayer(), body()
    if not p or not b then wasDragging = false return end
    -- fail-safe: a job of ours left them waiting and it's over: they follow you again (your own "Wait here" is left alone)
    if Bridge.mode == "follow" then B.ourWait = nil
    elseif B.ourWait and not B.job and not B.trunkAfterSpawn and not (SWMChill and SWMChill.on) then
        B.ourWait = nil
        pcall(function() Bridge.setMode("follow") end)
    end
    local now = grappling(p)
    local J = B.job
    -- you started dragging one: they go and get another right away
    if now and not wasDragging and not J and Bridge.mode == "follow" and not (SWMChill and SWMChill.on) then
        local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
        local held = nil pcall(function() held = p:getGrapplingTarget() end)
        local mine = { x = math.floor(p:getX()), y = math.floor(p:getY()), obj = held }   -- the one you've got
        local c = (not danger) and corpseNear(p, nil, mine)   -- closest to you, not to her
        -- bags too heavy: they can't drag one as well
        local load, cap = 0, 0
        pcall(function() load = BridgeInventory.mainLoad(b) cap = BridgeInventory.herCapacity() end)
        if c and cap > 0 and load >= cap then
            say(pick({ "I'm too loaded up to drag one. Take some stuff off me?", "Can't, my bags weigh a ton." }))
            c = nil
        end
        if c then
            pcall(function() Bridge.setMode("wait") end) B.ourWait = true
            B.job = { kind = "body", stage = "fetch", corpse = c, pile = nil, started = getTimestampMs(),
                      untilMs = getTimestampMs() + 90000 }
            local cs = c:getSquare()
            goTo(cs:getX() + 0.5, cs:getY() + 0.5, cs:getZ())
            say(pick({ "I'll grab one too.", "On it. Gross.", "Bringing one over.", "Okay, I've got this one." }))
        elseif not danger and cap == 0 or (not danger and load < cap) then
            say(pick({ "I don't see another one near you.", "That's the only one round here, I think." }))
        end
    end
    -- you dropped yours: that's the pile (remembered, so nothing gets picked up off it later)
    if wasDragging and not now then
        local spot = { x = math.floor(p:getX()), y = math.floor(p:getY()), z = math.floor(p:getZ()) }
        if not B.onPile(spot.x, spot.y, spot.z) then
            table.insert(B.piles, spot)
            if #B.piles > 8 then table.remove(B.piles, 1) end
        end
    end
    if wasDragging and not now and J and J.kind == "body" and not J.pile then
        J.pile = { x = math.floor(p:getX()), y = math.floor(p:getY()), z = math.floor(p:getZ()) }
        if J.stage == "carry" then goTo(J.pile.x + 0.5, J.pile.y + 0.5, J.pile.z) end
    end
    wasDragging = now
end)

-- ------------------------------------------------------------- no leftover looting sounds
-- whenever looting stops (called away, bags full, zombies), the rummaging sounds stop with it
local function hookQuietCancel()
    if not (BridgeTask and BridgeTask.cancel) or BridgeTask.SWMQuietCancel then return BridgeTask ~= nil end
    BridgeTask.SWMQuietCancel = true
    local base = BridgeTask.cancel
    BridgeTask.cancel = function(...)
        local kind = BridgeTask.kind
        local r = base(...)
        if kind == "lootArea" or kind == "loot" then
            pcall(function() local b = body() if b then b:getEmitter():stopAll() end end)
        end
        return r
    end
    return true
end
if not hookQuietCancel() then Events.OnGameStart.Add(hookQuietCancel) end
