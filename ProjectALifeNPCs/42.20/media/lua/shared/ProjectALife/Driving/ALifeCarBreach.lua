ProjectALife = ProjectALife or {}
if ProjectALife.CarBreach then return ProjectALife.CarBreach end

local B = {
    settings = { sideTiles = 1.1, biteTiles = 1.8, glassDamage = 8, walkMs = 1500, poses = { "ALifeCarThump", "ALifeCarShoulder" },
        doorFloor = 30, logGapMs = 10000, sideWaitMs = 3000 },
    walks = {},
    walkCount = 0,
    walkPruneAt = 0,
    logAt = {},
    installed = false,
    metrics = { approach = 0, strikes = 0, glassHits = 0, breaches = 0, bites = 0, blocked = 0, enclosed = 0, chase = 0, bodyStrikes = 0 },
}
ProjectALife.CarBreach = B

function B.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("cars2_breach") == true
end

function B.num(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function B.targetFix()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("zombie_npc_target_fix") == true
end

function B.crowded(f, data, now)
    if type(data) ~= "table" then return false end
    if f.atSide == true or f.moving == true or f.far == true or f.opening == "enclosed" or f.opening == "door" then
        data.ALifeCarSideSinceMs = nil
        return false
    end
    if not B.targetFix() or f.atCar ~= true then return false end
    local since = tonumber(data.ALifeCarSideSinceMs)
    if since == nil or now < since then
        data.ALifeCarSideSinceMs = now
        return false
    end
    return now - since >= B.settings.sideWaitMs
end

function B.verdict(f)
    if type(f) ~= "table" then return "chase", "no_facts" end
    if f.moving == true then return "chase", "moving" end
    if f.far == true then return "chase", "far" end
    if f.opening == "enclosed" or f.opening == "door" then
        if f.atCar ~= true then return "chase", "enclosed_far" end
        if f.capped == true then return "hold", "capped" end
        if f.poseReady ~= true then return "hold", "pose_gap" end
        return "strike", "enclosed"
    end
    if f.atSide ~= true then return "approach", "to_side" end
    if f.opening == "open" or f.opening == "broken" then
        if f.inReach == true then return "bite", "breached" end
        return "hold", "reach"
    end
    if f.capped == true then return "hold", "capped" end
    if f.poseReady ~= true then return "hold", "pose_gap" end
    return "strike", "glass"
end

function B.biteAllowed(f)
    if type(f) ~= "table" or f.inCar ~= true then return true, "not_in_car" end
    if f.opening ~= "open" and f.opening ~= "broken" then return false, "closed passenger window" end
    if f.atSide ~= true then return false, "outside passenger opening" end
    if f.inReach ~= true then return false, "out of reach" end
    return true, "breached"
end

function B.seatOf(car, actor, member)
    if type(member) == "table" and tonumber(member.seat) ~= nil then return tonumber(member.seat) end
    if type(car.getSeat) == "function" then
        local seat = car:getSeat(actor)
        if seat ~= nil and seat >= 0 then return seat end
    end
    return nil
end

function B.opening(car, seat)
    if seat == nil or type(car.getPassengerArea) ~= "function" or type(car.getPassengerDoor) ~= "function" then return "enclosed" end
    local area = car:getPassengerArea(seat)
    if area == nil then return "enclosed" end
    local part = car:getPassengerDoor(seat)
    if part == nil then return "enclosed" end
    local door = part:getDoor()
    if door == nil then return "enclosed" end
    if part:getInventoryItem() == nil or door:isOpen() then return "open" end
    local glass = type(part.getChildWindow) == "function" and part:getChildWindow() or nil
    local window = glass ~= nil and glass:getWindow() or nil
    if window == nil then return "door" end
    if window:isDestroyed() or glass:getInventoryItem() == nil then return "broken" end
    if window:isOpen() then return "open" end
    return "closed"
end

function B.sidePoint(car, seat)
    if seat == nil then return nil end
    local area = car:getPassengerArea(seat)
    if area == nil or type(car.getAreaCenter) ~= "function" then return nil end
    local center = car:getAreaCenter(area)
    if center == nil then return nil end
    return area, center:getX(), center:getY()
end

function B.atSide(car, area, x, y, zombie)
    if area ~= nil and type(car.isInArea) == "function" and car:isInArea(area, zombie) == true then return true end
    if x == nil then return false end
    local reach = B.settings.sideTiles
    return (zombie:getX() - x) ^ 2 + (zombie:getY() - y) ^ 2 <= reach * reach
end

function B.inReach(zombie, actor)
    local reach = B.settings.biteTiles
    return (zombie:getX() - actor:getX()) ^ 2 + (zombie:getY() - actor:getY()) ^ 2 <= reach * reach
end

function B.walkTo(zombie, x, y, z, now)
    local at = B.walks[zombie]
    if at ~= nil and now >= at and now - at < B.settings.walkMs then return false end
    if at == nil then B.walkCount = B.walkCount + 1 end
    B.walks[zombie] = now
    if B.walkCount > 64 or now - B.walkPruneAt > 10000 then
        B.walkPruneAt = now
        local keep, count = {}, 0
        for body, stamp in pairs(B.walks) do
            if now >= stamp and now - stamp < B.settings.walkMs * 4 then
                keep[body] = stamp
                count = count + 1
            end
        end
        B.walks, B.walkCount = keep, count
    end
    if type(zombie.pathToSound) ~= "function" then return false end
    zombie:pathToSound(math.floor(x), math.floor(y), math.floor(z))
    B.metrics.approach = B.metrics.approach + 1
    return true
end

function B.engage(zombie, actor, now)
    local Attack = ProjectALife.ZombieCarAttack
    if not B.on() then return B.original.engage(zombie, actor, now) end
    if not Attack.enabled(now) then return false end
    local car, member = Attack.carOf(actor, now)
    if car == nil then car, member = B.vehicleOf(actor), B.memberOf(actor) end
    if car == nil then return false end
    if Attack.strikes[zombie] ~= nil then return "hold", car end
    local cx, cy = car:getX(), car:getY()
    local flat = (zombie:getX() - cx) ^ 2 + (zombie:getY() - cy) ^ 2
    local tiles = Attack.optionTiles
    local contact = math.min(Attack.settings.contactTiles, tiles)
    local seat = B.seatOf(car, actor, member)
    local opening = B.opening(car, seat)
    local area, sx, sy = nil, nil, nil
    if opening ~= "enclosed" then area, sx, sy = B.sidePoint(car, seat) end
    if sx == nil and opening ~= "enclosed" then opening = "door" end
    local rec = Attack.record(car, now)
    local data = zombie:getModData()
    local nextAt = type(data) == "table" and tonumber(data.ALifeNextCarPoseAtMs) or nil
    local f = { moving = Attack.speed(car) >= Attack.settings.speedKmh, far = flat > tiles * tiles, opening = opening,
        atCar = flat <= contact * contact, atSide = B.atSide(car, area, sx, sy, zombie), inReach = B.inReach(zombie, actor),
        capped = rec.held[zombie] == nil and rec.attackers >= Attack.settings.attackerCap, poseReady = nextAt == nil or now >= nextAt }
    local verdict = B.verdict(f)
    local body = B.crowded(f, data, now)
    if body and verdict == "approach" then
        if f.capped == true or f.poseReady ~= true then verdict = "hold" else verdict = "strike" end
    else
        body = false
    end
    if type(data) == "table" then data.ALifeCarBodyStrike = body and verdict == "strike" or nil end
    if verdict == "chase" then
        B.metrics.chase = B.metrics.chase + 1
        if f.moving then Attack.metrics.fast = Attack.metrics.fast + 1 end
        return false
    end
    if rec.seen[zombie] == nil then
        Attack.metrics.engaged = Attack.metrics.engaged + 1
        rec.near = rec.near + 1
    end
    rec.seen[zombie] = now
    Attack.logNear(rec, now)
    if verdict == "bite" then return false end
    if verdict == "approach" then
        B.walkTo(zombie, sx, sy, car:getZ(), now)
        return "hold", car
    end
    if verdict == "hold" then
        if f.capped then Attack.metrics.capped = Attack.metrics.capped + 1 end
        return "hold", car
    end
    if rec.held[zombie] == nil then rec.attackers = rec.attackers + 1 end
    rec.held[zombie] = now
    if opening == "enclosed" or opening == "door" then B.metrics.enclosed = B.metrics.enclosed + 1 end
    return "strike", car, sx or cx, sy or cy, member
end

function B.began(zombie, car, actor, member, now)
    B.original.began(zombie, car, actor, member, now)
    if not B.on() then return end
    local strike = ProjectALife.ZombieCarAttack.strikes[zombie]
    if strike == nil then return end
    local seat = B.seatOf(car, actor, member)
    local opening = B.opening(car, seat)
    local data = zombie:getModData()
    local body = type(data) == "table" and data.ALifeCarBodyStrike == true
    if body then
        data.ALifeCarBodyStrike = nil
        B.metrics.bodyStrikes = B.metrics.bodyStrikes + 1
    elseif opening ~= "enclosed" and opening ~= "door" then
        strike.cars2Seat = seat
    end
    local poses = B.settings.poses
    local pick = poses[(B.metrics.strikes % #poses) + 1]
    B.metrics.strikes = B.metrics.strikes + 1
    if type(zombie.setBumpType) == "function" then zombie:setBumpType(pick) end
end

function B.hitGlass(car, seat)
    local hull = ProjectALife.CarHullHealth
    if hull ~= nil and hull.protected(car) then return false end
    local part = car:getPassengerDoor(seat)
    local glass = part ~= nil and type(part.getChildWindow) == "function" and part:getChildWindow() or nil
    local window = glass ~= nil and glass:getWindow() or nil
    if window == nil or window:isDestroyed() or window:isOpen() then return false end
    if type(window.isHittable) == "function" and window:isHittable() ~= true then return false end
    window:damage(B.settings.glassDamage)
    B.metrics.glassHits = B.metrics.glassHits + 1
    if type(car.transmitPartWindow) == "function" then car:transmitPartWindow(glass) end
    if window:isDestroyed() or (type(window.getHealth) == "function" and B.num(window:getHealth(), 1) <= 0) then
        B.metrics.breaches = B.metrics.breaches + 1
        local id = car:getId()
        local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
        if now - B.num(B.logAt[id], -1e12) >= B.settings.logGapMs then
            B.logAt[id] = now
            print("[ALIFE-CARS] window breached car=" .. tostring(id) .. " seat=" .. tostring(seat))
        end
    end
    return true
end

function B.land(zombie, strike, now)
    if not B.on() or strike == nil or strike.cars2Seat == nil then return B.original.land(zombie, strike, now) end
    local Attack = ProjectALife.ZombieCarAttack
    local car = strike.car
    if car == nil or Attack.speed(car) >= Attack.settings.speedKmh then return false end
    local actor = strike.actor
    if actor == nil or actor:isDead() then return false end
    Attack.metrics.landed = Attack.metrics.landed + 1
    if B.hitGlass(car, strike.cars2Seat) then
        Attack.metrics.windows = Attack.metrics.windows + 1
        if type(Attack.progress) == "function" then Attack.progress(zombie, now) end
    end
    Attack.notify(zombie, strike, now)
    return true
end

function B.stub(car, actor)
    local data = type(actor.getModData) == "function" and actor:getModData() or nil
    return { vehicle = car, uid = type(data) == "table" and data.ProjectALifeUID or "?", stub = true }
end

function B.memberOf(actor)
    local demo, seats = ProjectALife.DrivingDemo, ProjectALife.DrivingSeats
    local member = demo ~= nil and type(demo.member) == "function" and demo.member(actor) or nil
    if member == nil and seats ~= nil and type(seats.record) == "function" then member = seats.record(actor) end
    if type(member) == "table" and member.npc == actor then return member end
    return nil
end

function B.vehicleOf(actor)
    local seats = ProjectALife.DrivingSeats
    if seats ~= nil and type(seats.vehicle) == "function" then
        local car = seats.vehicle(actor)
        if car ~= nil then return car end
    end
    if type(actor.getVehicle) == "function" then return actor:getVehicle() end
    return nil
end

function B.cover(actor, zombie, member)
    if actor == nil or zombie == nil then return nil end
    if member == nil then member = B.memberOf(actor) end
    local car = nil
    if type(member) == "table" and member.npc == actor then car = member.vehicle end
    if car == nil then car = B.vehicleOf(actor) end
    if car == nil then return nil end
    local target = member
    if type(target) ~= "table" then target = B.stub(car, actor) end
    local seat = B.seatOf(car, actor, member)
    local opening = B.opening(car, seat)
    local area, sx, sy = nil, nil, nil
    if opening ~= "enclosed" and opening ~= "door" then area, sx, sy = B.sidePoint(car, seat) end
    local allowed, reason = B.biteAllowed({ inCar = true, opening = opening, atSide = B.atSide(car, area, sx, sy, zombie),
        inReach = B.inReach(zombie, actor) })
    if allowed then
        B.metrics.bites = B.metrics.bites + 1
        return false, reason, target
    end
    B.metrics.blocked = B.metrics.blocked + 1
    return true, reason, target
end

function B.install()
    if B.installed then return true end
    local Attack = ProjectALife.ZombieCarAttack
    if Attack == nil or type(Attack.engage) ~= "function" or type(Attack.began) ~= "function" or type(Attack.land) ~= "function" then return false end
    B.original = { engage = Attack.engage, began = Attack.began, land = Attack.land }
    Attack.engage, Attack.began, Attack.land = B.engage, B.began, B.land
    B.installed = true
    return true
end

function B.installedText()
    local lab = ProjectALife.Experiments
    local row = lab ~= nil and type(lab.enabled) == "function" and lab.enabled("mpcars_breach_shared") == true
    local server = type(isServer) == "function" and isServer() == true and not (type(isClient) == "function" and isClient() == true)
    if row and server and not B.installed and ProjectALife.ZombieCarAttack == nil then return "client_side" end
    return tostring(B.installed)
end

function B.qaLine()
    local m = B.metrics
    return "[ALIFE-QA] CarBreach: row=" .. tostring(B.on()) .. " installed=" .. B.installedText() .. " approach=" .. m.approach
        .. " strikes=" .. m.strikes .. " glassHits=" .. m.glassHits .. " breaches=" .. m.breaches .. " bites=" .. m.bites
        .. " blocked=" .. m.blocked .. " enclosed=" .. m.enclosed .. " chase=" .. m.chase .. " bodyStrikes=" .. m.bodyStrikes
end

return B
