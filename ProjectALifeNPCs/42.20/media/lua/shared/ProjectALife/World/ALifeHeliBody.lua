require "ProjectALife/World/ALifeHeliModels"
require "ProjectALife/World/ALifeHeliRope"
require "ProjectALife/World/ALifeHeliVisual"

ProjectALife = ProjectALife or {}

local Body = {
    adapters = {},
    metresPerFloor = 2.44949,
    bankMaxDeg = 8,
    pitchMaxDeg = 4,
    failBankMaxDeg = 25,
    failPitchMaxDeg = 16,
    driftTiles = 2,
    driftLogAt = 30,
    driftLimit = 180,
    spinRefreshMs = 5000,
    spoolMs = 12000,
    groundMs = 3000,
    stopAnim = "Stop",
    parkAnim = "Park",
    rotors = {
        { solid = "ALifeHeliMainRotor", blur = "ALifeHeliMainBlur" },
        { solid = "ALifeHeliTailRotor", blur = "ALifeHeliTailBlur" },
    },
    ropes = { "ALifeHeliRopes" },
    last = {},
    drift = {},
    slip = {},
    spun = {},
    roped = {},
    stalled = {},
    spool = {},
    kinds = {},
    verdict = {},
    verdictAt = {},
    noted = {},
    notes = {},
    narrowRetryMs = 1500,
    stillBad = {},
    quietBad = {},
    plowAt = {},
    quietOps = 0,
    plowRe = { "plow", "blade", "bulldoz", "scraper" },
    plowEveryMs = 30000,
    metrics = { placed = 0, refused = 0, spins = 0, drifted = 0, shown = 0, still = 0 },
}
ProjectALife.HeliBody = Body

function Body.reset()
    Body.last = {}
    Body.drift = {}
    Body.slip = {}
    Body.spun = {}
    Body.roped = {}
    Body.stalled = {}
    Body.spool = {}
    Body.kinds = {}
    Body.verdict = {}
    Body.verdictAt = {}
    Body.noted = {}
    Body.notes = {}
    Body.stillBad = {}
    Body.quietBad = {}
    Body.plowAt = {}
    Body.quietOps = 0
    Body.here = nil
    Body.pose = nil
    Body.metrics = { placed = 0, refused = 0, spins = 0, drifted = 0, shown = 0, still = 0 }
end

function Body.log(line)
    if type(Body.adapters.log) == "function" then return Body.adapters.log(line) end
    print("[ALIFE-HELI] " .. tostring(line))
end

function Body.finite(value)
    return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function Body.angles(flight)
    local pitch = tonumber(type(flight) == "table" and flight.pitch or nil)
    local heading = tonumber(type(flight) == "table" and flight.heading or nil)
    local tilt = tonumber(type(flight) == "table" and flight.tilt or nil)
    if not Body.finite(heading) then heading = 0 end
    if not Body.finite(tilt) then tilt = 0 end
    if not Body.finite(pitch) then pitch = 0 end
    local degrees = 180 / math.pi
    pitch, tilt = pitch * degrees, tilt * degrees
    local phase = type(flight) == "table" and flight.phase or nil
    if phase ~= "crashing" and phase ~= "crashed" then
        local failing = type(flight) == "table" and flight.damage == 2
        pitch = Body.clampDeg(pitch, failing and Body.failPitchMaxDeg or Body.pitchMaxDeg)
        tilt = Body.clampDeg(tilt, failing and Body.failBankMaxDeg or Body.bankMaxDeg)
    end
    return pitch, 90 - heading * degrees, tilt
end

function Body.clampDeg(value, limit)
    if value > limit then return limit end
    if value < -limit then return -limit end
    return value
end

function Body.probe(car, flight)
    local function call(name)
        if type(car[name]) ~= "function" then return nil end
        return car[name](car)
    end
    local cur, sq = call("getCurrentSquare"), call("getSquare")
    local floorZ = math.floor(Body.floors(flight))
    local line = string.format("body z=%.2f floor=%d curSqZ=%s sqZ=%s gap=%s roll=%s pitch=%s onScreen=%s",
        Body.floors(flight), floorZ, cur ~= nil and tostring(cur:getZ()) or "nil", sq ~= nil and tostring(sq:getZ()) or "nil",
        cur ~= nil and tostring(floorZ - cur:getZ()) or "?", tostring(call("getAngleZ")), tostring(call("getAngleX")),
        tostring(call("isOnScreen")))
    local seat = type(car.getCharacter) == "function" and car:getCharacter(0) or nil
    local crewSq = seat ~= nil and type(seat.getCurrentSquare) == "function" and seat:getCurrentSquare() or nil
    return line .. string.format(" crewSqZ=%s", crewSq ~= nil and tostring(crewSq:getZ()) or "nil")
end

function Body.floors(flight)
    local metres = tonumber(type(flight) == "table" and flight.heightM or nil)
    if not Body.finite(metres) or metres < 0 then metres = 0 end
    return metres / Body.metresPerFloor
end

function Body.vector()
    if type(Body.adapters.vector) == "function" then return Body.adapters.vector() end
    return Vector3f.new()
end

function Body.transform()
    if type(Body.adapters.transform) == "function" then return Body.adapters.transform() end
    return Transform.new()
end

function Body.keyOf(car)
    if type(car.getId) == "function" then return car:getId() end
    return car
end

function Body.usable(car)
    if car == nil then return false end
    return type(car.setWorldTransform) == "function" and type(car.getWorldTransform) == "function"
        and type(car.getWorldPos) == "function" and type(car.setAngles) == "function"
end

function Body.calm(car, still)
    if type(car.setPhysicsActive) ~= "function" then return end
    car:setPhysicsActive(false)
    if still == true then return end
    car:setPhysicsActive(true)
end

function Body.stillOn(car, flight)
    if flight.kind ~= "ending" then return false end
    local rules = ProjectALife.EndingRules
    if rules == nil or not rules.on("ending5_still") then return false end
    return Body.stillBad[Body.keyOf(car)] ~= true
end

function Body.stillCheck(car, here)
    local key = Body.keyOf(car)
    local last = Body.last[key]
    local five = ProjectALife.EndingFive
    if last == nil or five == nil then return end
    local fx, fy = here:x(), here:y()
    if type(car.getX) == "function" and type(car.getY) == "function" then
        local rx, ry = car:getX(), car:getY()
        if not five.stillOk(last.x, last.y, rx, ry, ProjectALife.EndingData.n5) then fx, fy = rx, ry end
    end
    if five.stillOk(last.x, last.y, fx, fy, ProjectALife.EndingData.n5) then return end
    Body.stillBad[key] = true
    if type(car.setPhysicsActive) == "function" then car:setPhysicsActive(true) end
    Body.log(string.format("still mode rejected: car=%s asked=%.1f,%.1f found=%.1f,%.1f, the active mode is back", tostring(key), last.x, last.y, fx, fy))
end

function Body.takeSlip(key)
    if key == nil then return { xy = 0, z = 0 } end
    local seen = Body.slip[key]
    Body.slip[key] = nil
    if seen == nil then return { xy = 0, z = 0 } end
    return seen
end

function Body.noteDrift(car, here, now)
    local key = Body.keyOf(car)
    local last = Body.last[key]
    if last == nil then return 0 end
    local miss = math.sqrt((here:x() - last.x) ^ 2 + (here:y() - last.y) ^ 2)
    local up = last.z ~= nil and math.abs(here:z() - last.z) * Body.metresPerFloor or 0
    local seen = Body.slip[key] or { xy = 0, z = 0 }
    if miss > seen.xy then seen.xy = miss end
    if up > seen.z then seen.z = up end
    Body.slip[key] = seen
    if miss > Body.driftTiles then
        local count = (Body.drift[key] or 0) + 1
        Body.drift[key] = count
        Body.metrics.drifted = Body.metrics.drifted + 1
        if count == Body.driftLogAt then
            Body.log(string.format("body does not stay where it is put: car=%s asked=%.1f,%.1f found=%.1f,%.1f after %d ticks",
                tostring(key), last.x, last.y, here:x(), here:y(), count))
        end
    else
        Body.drift[key] = 0
    end
    return Body.drift[key] or 0
end

function Body.drifting(car)
    return (Body.drift[Body.keyOf(car)] or 0) >= Body.driftLimit
end

function Body.shown(car, now)
    local models = ProjectALife.HeliModels
    if models == nil or type(models.carVerdict) ~= "function" then return true end
    local narrow = type(models.narrowOn) == "function" and models.narrowOn() == true
    if not models.guardOn() and not narrow and not (type(models.wrongOn) == "function" and models.wrongOn()) then return true end
    local key = Body.keyOf(car)
    now = tonumber(now) or 0
    local known = Body.verdict[key]
    if known ~= nil then
        if known == true or not narrow then return known end
        local age = now - (Body.verdictAt[key] or now)
        if age >= 0 and age < Body.narrowRetryMs then return false end
    end
    local ok, why = models.carVerdict(car)
    if ok and narrow and type(models.scriptResolved) == "function" and not models.scriptResolved(car) then
        ok, why = false, "script_unresolved"
    end
    Body.verdict[key] = ok == true
    Body.verdictAt[key] = now
    if not ok then models.fallback("body:" .. tostring(key), why) end
    return ok == true
end

-- Row heli_no_push: BaseVehicle.update treats an aircraft with no floor square at its altitude as z 0 and
-- pushes or hits ground zombies inside its 2D footprint once its Bullet speed passes the threshold. A body kept
-- physics-inactive and engine-off is never integrated by Bullet, so it is never driven into that branch.
function Body.noPush()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("heli_no_push") == true
end

function Body.quietOn(car, flight)
    if flight.kind == "ending" or not Body.noPush() then return false end
    return Body.quietBad[Body.keyOf(car)] ~= true
end

function Body.quiet(car)
    if type(car.setPhysicsActive) == "function" then car:setPhysicsActive(false) end
    if type(car.isEngineRunning) == "function" and type(car.shutOff) == "function" and car:isEngineRunning() == true then
        car:shutOff()
    end
    Body.quietOps = Body.quietOps + 1
end

-- the position the engine reports must follow the asked one; otherwise the old active mode comes back
function Body.quietCheck(car, key)
    local last = Body.last[key]
    if last == nil or type(car.getX) ~= "function" or type(car.getY) ~= "function" then return end
    local rx, ry = car:getX(), car:getY()
    if not Body.finite(rx) or not Body.finite(ry) then return end
    if math.sqrt((rx - last.x) ^ 2 + (ry - last.y) ^ 2) <= Body.driftTiles then return end
    Body.quietBad[key] = true
    if type(car.setPhysicsActive) == "function" then car:setPhysicsActive(true) end
    Body.log(string.format("no-push mode rejected: car=%s asked=%.1f,%.1f found=%.1f,%.1f, the active mode is back",
        tostring(key), last.x, last.y, rx, ry))
end

function Body.plowName(name)
    name = string.lower(tostring(name or ""))
    for _, word in ipairs(Body.plowRe) do
        if string.find(name, word, 1, true) ~= nil then return true end
    end
    return false
end

-- a part from another mod whose id says plow or blade is removed from an aircraft
function Body.plowStrip(car, now)
    local key = Body.keyOf(car)
    local seen = Body.plowAt[key]
    if seen ~= nil and now - seen < Body.plowEveryMs then return 0 end
    Body.plowAt[key] = now
    if type(car.getPartCount) ~= "function" or type(car.getPartByIndex) ~= "function" then return 0 end
    local stripped = 0
    for index = 0, car:getPartCount() - 1 do
        local part = car:getPartByIndex(index)
        if part ~= nil and type(part.getId) == "function" and Body.plowName(part:getId())
                and type(part.getInventoryItem) == "function" and part:getInventoryItem() ~= nil
                and type(part.setInventoryItem) == "function" then
            part:setInventoryItem(nil)
            stripped = stripped + 1
            Body.log(string.format("removed part %s from aircraft %s", tostring(part:getId()), tostring(key)))
        end
    end
    return stripped
end

-- one line per aircraft body: the script's wheel count and whether Immersive Snow is active (tire track reports)
function Body.snowNote(car)
    local key = Body.keyOf(car)
    Body.noted[key] = true
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("carsheli_heli_diag") ~= true then return end
    local name, wheels, snow, side = "?", "?", false, "client"
    pcall(function()
        local script = car:getScript()
        name = tostring(script:getFullName())
        wheels = tostring(script:getWheelCount())
    end)
    pcall(function()
        local compat = ProjectALife.ModCompat
        if compat ~= nil and type(compat.isActive) == "function" and compat.isActive("ImmersiveSnow") == true then snow = true end
        if type(ISnow) == "table" then snow = true end
    end)
    if type(isServer) == "function" and isServer() == true then side = "server" end
    local text = string.format("aircraft body car=%s script=%s wheels=%s immersive_snow=%s side=%s",
        tostring(key), name, wheels, tostring(snow), side)
    Body.notes[#Body.notes + 1] = text
    if #Body.notes > 4 then table.remove(Body.notes, 1) end
    print("[ALIFE-HELI] " .. text)
end

function Body.noteLines(lines, marker)
    for _, text in ipairs(Body.notes) do lines[#lines + 1] = tostring(marker) .. " heli " .. text end
end

function Body.place(car, flight, now)
    if type(flight) ~= "table" or not Body.finite(flight.x) or not Body.finite(flight.y) or not Body.usable(car)
            or not Body.shown(car, now) then
        Body.metrics.refused = Body.metrics.refused + 1
        return false
    end
    if Body.noted[Body.keyOf(car)] == nil then Body.snowNote(car) end
    local still = Body.stillOn(car, flight)
    local quiet = not still and Body.quietOn(car, flight)
    if quiet then Body.quiet(car) else Body.calm(car, still) end
    Body.plowStrip(car, now)
    local pitch, yaw, roll = Body.angles(flight)
    local lift = 0
    local visual = ProjectALife.HeliVisual
    if visual ~= nil then
        local nose, bob = visual.motion(flight, Body.keyOf(car), now)
        pitch, lift = pitch + nose, bob
    end
    car:setAngles(pitch, yaw, roll)
    Body.here = Body.here or Body.vector()
    local here = car:getWorldPos(0, 0, 0, Body.here)
    Body.noteDrift(car, here, now)
    if still then
        Body.metrics.still = Body.metrics.still + 1
        Body.stillCheck(car, here)
    end
    local dx, dy = flight.x - here:x(), flight.y - here:y()
    local dz = Body.floors(flight) + lift - here:z()
    Body.pose = Body.pose or Body.transform()
    local pose = car:getWorldTransform(Body.pose)
    local origin = pose:getOrigin()
    origin:set(origin:x() + dx, origin:y() + dz * Body.metresPerFloor, origin:z() + dy)
    car:setWorldTransform(pose)
    if flight.phase == "crashed" and type(car.setPhysicsActive) == "function" then car:setPhysicsActive(false) end
    if quiet then Body.quietCheck(car, Body.keyOf(car)) end
    Body.last[Body.keyOf(car)] = { x = flight.x, y = flight.y, z = Body.floors(flight) + lift, at = now }
    Body.metrics.placed = Body.metrics.placed + 1
    return true
end

function Body.indexes()
    if type(Body.adapters.indexes) == "function" then return Body.adapters.indexes() end
    local count = 1
    if type(getNumActivePlayers) == "function" then count = tonumber(getNumActivePlayers()) or 1 end
    if count < 1 then count = 1 end
    if count > 4 then count = 4 end
    return count
end

function Body.show(car, alpha)
    if car == nil or type(car.setAlpha) ~= "function" or type(car.setTargetAlpha) ~= "function" then return false end
    alpha = tonumber(alpha)
    if alpha == nil or alpha ~= alpha or alpha > 1 then alpha = 1 end
    if alpha < 0 then alpha = 0 end
    local lab = ProjectALife.Experiments
    local clear = alpha > 0 and lab ~= nil and lab.enabled("helipolish_crewvis") == true
    local marker = ProjectALife.HeliFarMark
    local hidden = marker ~= nil and type(marker.hidesCrew) == "function" and marker.hidesCrew(car) == true
    local riderAlpha = hidden and 0 or alpha
    if hidden then clear = false end
    for index = 0, Body.indexes() - 1 do
        car:setAlpha(index, alpha)
        car:setTargetAlpha(index, alpha)
        if type(car.getMaxPassengers) == "function" and type(car.getCharacter) == "function" then
            for seat = 0, car:getMaxPassengers() - 1 do
                local rider = car:getCharacter(seat)
                if rider ~= nil and type(rider.setAlpha) == "function" then
                    rider:setAlpha(index, riderAlpha)
                    rider:setTargetAlpha(index, riderAlpha)
                    if clear and type(rider.isInvisible) == "function" and type(rider.setInvisible) == "function"
                            and rider:isInvisible() == true then
                        rider:setInvisible(false)
                    end
                end
            end
        end
    end
    Body.metrics.shown = Body.metrics.shown + 1
    return true
end

function Body.profileOf(car)
    if car == nil then return nil end
    local key = Body.keyOf(car)
    local known = Body.kinds[key]
    if known ~= nil then return known or nil end
    local models = ProjectALife.HeliModels
    if models == nil or type(models.forCar) ~= "function" then return nil end
    local profile = models.forCar(car)
    if profile == nil or profile.id == models.default then profile = false end
    local okScript, script = pcall(function() return car:getScript() end)
    local resolved = okScript and script ~= nil and type(script.getFullName) == "function"
    if resolved then Body.kinds[key] = profile end
    return profile or nil
end

function Body.headless()
    if type(isServer) ~= "function" or isServer() ~= true then return false end
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("ghsync2_heli_headless") == true
end

function Body.spin(car, now)
    if car == nil or type(car.getPartById) ~= "function" or type(car.playPartAnim) ~= "function" or Body.headless() then return false end
    now = tonumber(now) or 0
    local key = Body.keyOf(car)
    if Body.stalled[key] == true then return false end
    local profile = Body.profileOf(car)
    local refresh = profile ~= nil and tonumber(profile.spinRefreshMs) or Body.spinRefreshMs
    local last = Body.spun[key]
    if last ~= nil and now - last < refresh then return false end
    Body.spun[key] = now
    for _, rotor in ipairs(profile ~= nil and profile.rotors or Body.rotors) do
        local solid, blur = car:getPartById(rotor.solid), car:getPartById(rotor.blur)
        if solid ~= nil then solid:setModelVisible("Default", false) end
        if blur ~= nil then
            blur:setModelVisible("Default", true)
            car:playPartAnim(blur, profile ~= nil and profile.runAnim or "Run")
        end
    end
    Body.metrics.spins = Body.metrics.spins + 1
    return true
end

function Body.playSolid(car, profile, anim)
    if type(car.playPartAnim) ~= "function" or Body.headless() then return end
    for _, rotor in ipairs(profile ~= nil and profile.rotors or Body.rotors) do
        local solid = car:getPartById(rotor.solid)
        if solid ~= nil then car:playPartAnim(solid, anim) end
    end
end

function Body.stall(car, on, now, resting)
    if car == nil or type(car.getPartById) ~= "function" then return false end
    local key = Body.keyOf(car)
    on = on == true
    now = tonumber(now) or 0
    if (Body.stalled[key] == true) == on then return on and Body.settle(car, key, now) end
    Body.stalled[key] = on
    local profile = Body.profileOf(car)
    local parked = on and resting == true
    local anim = Body.stopAnim
    if parked then anim = Body.parkAnim end
    if profile ~= nil then
        if parked and profile.parkAnim ~= nil then anim = profile.parkAnim end
        if not parked and profile.stopAnim ~= nil then anim = profile.stopAnim end
    end
    for _, rotor in ipairs(profile ~= nil and profile.rotors or Body.rotors) do
        local solid, blur = car:getPartById(rotor.solid), car:getPartById(rotor.blur)
        if solid ~= nil then solid:setModelVisible("Default", on) end
        if blur ~= nil then blur:setModelVisible("Default", not on) end
        if on and solid ~= nil and type(car.playPartAnim) == "function" and not Body.headless() then car:playPartAnim(solid, anim) end
    end
    if on then
        local ms = Body.spoolMs
        if profile ~= nil and tonumber(profile.spoolMs) ~= nil then ms = tonumber(profile.spoolMs) end
        Body.spool[key] = { at = now, ms = ms, parked = parked }
    else
        Body.spool[key] = nil
        Body.spun[key] = nil
    end
    return true
end

function Body.crashStall(car, flight, now)
    local phase = flight.phase
    local orbit = ProjectALife.HeliOrbit
    local smooth = orbit ~= nil and type(orbit.smoothFall) == "function" and orbit.smoothFall()
    local resting = phase == "crashed" or (phase == "crashing" and not smooth)
    local done = Body.stall(car, flight.damage == 3, now, resting)
    if smooth and phase == "crashed" and car ~= nil and type(car.getPartById) == "function" then Body.brake(Body.keyOf(car), now) end
    return done
end

function Body.brake(key, now)
    local spool = Body.spool[key]
    if spool == nil or spool.parked == true or spool.brakeAt ~= nil then return false end
    now = tonumber(now) or 0
    spool.brakeFrom, spool.brakeAt = now, now + Body.groundMs
    return true
end

function Body.settle(car, key, now)
    local spool = Body.spool[key]
    if spool == nil or spool.parked == true then return false end
    local stopAt = spool.at + spool.ms
    if spool.brakeAt ~= nil and spool.brakeAt < stopAt then stopAt = spool.brakeAt end
    if now < stopAt then return false end
    spool.parked = true
    local profile = Body.profileOf(car)
    local anim = Body.parkAnim
    if profile ~= nil and profile.parkAnim ~= nil then anim = profile.parkAnim end
    Body.playSolid(car, profile, anim)
    return true
end

function Body.level(key, now)
    if Body.stalled[key] ~= true then return 1 end
    local spool = Body.spool[key]
    if spool == nil or spool.parked == true then return 0 end
    now = tonumber(now) or 0
    local level = 1 - (now - spool.at) / spool.ms
    if spool.brakeAt ~= nil then
        local left = (spool.brakeAt - now) / (spool.brakeAt - spool.brakeFrom)
        if left < level then level = left end
    end
    if level < 0 then return 0 end
    if level > 1 then return 1 end
    return level
end

function Body.rope(car, on, flight, instant)
    if car == nil or type(car.getPartById) ~= "function" then return false end
    local key = Body.keyOf(car)
    on = on == true
    local profile = Body.profileOf(car)
    local strand = ProjectALife.HeliRope
    if strand ~= nil then
        if strand.takes(profile) then
            local done = strand.drive(car, key, profile, on, flight, instant == true)
            if done ~= nil then return done end
        end
        if strand.states[key] ~= nil then strand.clear(car, key) end
    end
    if (Body.roped[key] == true) == on then return false end
    Body.roped[key] = on
    local model = profile ~= nil and profile.ropeModel or "Default"
    for _, name in ipairs(profile ~= nil and profile.ropes or Body.ropes) do
        local part = car:getPartById(name)
        if part ~= nil and type(part.setModelVisible) == "function" then part:setModelVisible(model, on) end
    end
    return true
end

function Body.fresh(car)
    if car == nil or ProjectALife.Driveby2 == nil then return false end
    return ProjectALife.Driveby2.fresh(car)
end

function Body.gun(car, side, on)
    local profile = Body.profileOf(car)
    local gunner = profile ~= nil and profile.gunner or nil
    if gunner == nil or car == nil or type(car.getPartById) ~= "function" then return false end
    local name = gunner.parts[side]
    local part = name ~= nil and car:getPartById(name) or nil
    if part == nil then return false end
    if type(part.setModelVisible) == "function" then part:setModelVisible("Default", on ~= false) end
    if on == "fire" and type(car.playPartAnim) == "function" and gunner.fireAnim ~= nil and not Body.headless() then
        car:playPartAnim(part, gunner.fireAnim)
    end
    return true
end

function Body.release(key)
    if key == nil then return end
    Body.last[key] = nil
    Body.drift[key] = nil
    Body.slip[key] = nil
end

function Body.forget(key)
    if key == nil then return end
    if ProjectALife.HeliRotors ~= nil then ProjectALife.HeliRotors.release(key) end
    Body.roped[key] = nil
    if ProjectALife.HeliRope ~= nil then ProjectALife.HeliRope.forget(key) end
    if ProjectALife.HeliVisual ~= nil then ProjectALife.HeliVisual.forget(key) end
    Body.stalled[key] = nil
    Body.spool[key] = nil
    Body.kinds[key] = nil
    Body.verdict[key] = nil
    Body.verdictAt[key] = nil
    Body.noted[key] = nil
    Body.quietBad[key] = nil
    Body.plowAt[key] = nil
    Body.last[key] = nil
    Body.drift[key] = nil
    Body.slip[key] = nil
    Body.spun[key] = nil
    local lab = ProjectALife.Experiments
    if lab ~= nil and lab.enabled("audfix_a06_stillbad") == true then Body.stillBad[key] = nil end
end

function Body.vehicle(id)
    if id == nil then return nil end
    if type(Body.adapters.vehicle) == "function" then return Body.adapters.vehicle(id) end
    if type(getVehicleById) ~= "function" then return nil end
    return getVehicleById(tonumber(id))
end

function Body.alive(car)
    if car == nil then return false end
    local okSquare, square = pcall(car.getSquare, car)
    if not okSquare or square == nil then return false end
    local okId, id = pcall(car.getId, car)
    if not okId or id == nil then return false end
    return Body.vehicle(id) == car
end

return Body
