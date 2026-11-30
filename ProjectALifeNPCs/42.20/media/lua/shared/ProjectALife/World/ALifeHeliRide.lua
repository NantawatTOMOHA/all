require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

if ProjectALife.HeliRide ~= nil then return ProjectALife.HeliRide end

local Ride = {
    adapters = {},
    data = {
        metresPerFloor = 2.44949,
        airborneM = 2.5,
        holdMaxMs = 45000,
        landRateMs = 2.5,
        landHoldMs = 3000,
        landClearM = 0.3,
        landGlideTs = 3,
        landProbeMs = 1000,
        spotRadius = 30,
        spotStep = 3,
        spotBearings = 16,
        spotHalf = 1,
        spotReach = 0.4,
        spotHoverM = 6,
        spotLookUp = 6,
        isoRideM = 26,
        isoClimbMs = 3,
        viewFreshMs = 5000,
        logGapMs = 5000,
        gear = {
            Hat = "Base.Hat_Army", Mask = "Base.Hat_GasMask", Vest = "Base.Vest_BulletArmy",
            LeftKnee = "Base.Kneepad_Left_Military", RightKnee = "Base.Kneepad_Right_Military",
            LeftThigh = "Base.ThighBodyArmour_L_Army", RightThigh = "Base.ThighBodyArmour_R_Army",
        },
        gearPairs = { LeftKnee = "knees", RightKnee = "knees", LeftThigh = "thighs", RightThigh = "thighs" },
        gearChance = { Hat = 1, Mask = 1, Vest = 1, knees = 1, thighs = 1, rifle = 1, scope = 1, laser = 0.75 },
        gearDrops = { Eyes = true, FullSuit = true },
        rifle = "Base.AssaultRifle",
        scope = "Base.x4Scope",
        laser = "Base.Laser",
    },
    lastLog = {},
    views = {},
    metrics = { held = 0, landings = 0, landed = 0, adopted = 0, recovered = 0, softJumps = 0, kept = 0,
        crewKept = 0, geared = 0, iso = 0 },
}
ProjectALife.HeliRide = Ride

function Ride.reset()
    Ride.lastLog = {}
    Ride.views = {}
    Ride.metrics = { held = 0, landings = 0, landed = 0, adopted = 0, recovered = 0, softJumps = 0, kept = 0,
        crewKept = 0, geared = 0, iso = 0 }
end

function Ride.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Ride.nowMs()
    if type(Ride.adapters.now) == "function" then return Ride.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Ride.log(key, text, now)
    now = tonumber(now) or Ride.nowMs()
    local last = Ride.lastLog[key]
    if last ~= nil and now - last < Ride.data.logGapMs then return false end
    Ride.lastLog[key] = now
    local line = "[ALIFE-HELIRIDE] " .. tostring(text)
    if type(Ride.adapters.log) == "function" then Ride.adapters.log(line) else print(line) end
    return true
end

function Ride.isPlayer(character)
    if character == nil then return false end
    if type(Ride.adapters.isPlayer) == "function" then return Ride.adapters.isPlayer(character) == true end
    return type(instanceof) == "function" and instanceof(character, "IsoPlayer") == true
end

function Ride.vehicle(flight)
    local Body = ProjectALife.HeliBody
    if type(flight) ~= "table" or flight.vehicleId == nil or Body == nil then return nil end
    return Body.vehicle(flight.vehicleId)
end

function Ride.riders(car)
    local list = {}
    if car == nil or type(car.getMaxPassengers) ~= "function" or type(car.getCharacter) ~= "function" then return list end
    for seat = 0, car:getMaxPassengers() - 1 do
        local rider = car:getCharacter(seat)
        if Ride.isPlayer(rider) then list[#list + 1] = rider end
    end
    return list
end

function Ride.aboard(flight)
    return #Ride.riders(Ride.vehicle(flight)) > 0
end

function Ride.airborne(flight)
    if type(flight) ~= "table" then return false end
    local phase = flight.phase
    if phase == "landed" or phase == "crashed" or phase == "done" then return false end
    return (tonumber(flight.heightM) or 0) >= Ride.data.airborneM
end

function Ride.carrying(flight)
    return Ride.on("heliride_no_eject") and Ride.aboard(flight)
end

function Ride.groundM(flight, lookUp)
    if type(Ride.adapters.groundM) == "function" then return Ride.adapters.groundM(flight) end
    local level = 0
    if type(getCell) == "function" then
        local cell = getCell()
        local top = math.floor((tonumber(flight.heightM) or 0) / Ride.data.metresPerFloor) + (tonumber(lookUp) or 0)
        if top > 31 then top = 31 end
        for z = top, 1, -1 do
            local square = cell ~= nil and cell:getGridSquare(math.floor(flight.x), math.floor(flight.y), z) or nil
            if square ~= nil and type(square.TreatAsSolidFloor) == "function" and square:TreatAsSolidFloor() then
                level = z
                break
            end
        end
    end
    return level * Ride.data.metresPerFloor
end

function Ride.beginLand(flight, reason, now)
    if flight.rideLand ~= nil then return false end
    flight.rideLand = { reason = tostring(reason), since = now, groundM = Ride.groundM(flight) }
    if Ride.on("helisq_land_spot") then flight.rideLand.spot = Ride.landSpot(flight) end
    flight.finished = nil
    flight.rope = nil
    Ride.metrics.landings = Ride.metrics.landings + 1
    Ride.log("land:" .. tostring(flight.id), string.format("flight %s lands with the player aboard (%s) from %.1f m to %.1f m",
        tostring(flight.id), tostring(reason), tonumber(flight.heightM) or 0, flight.rideLand.groundM), now)
    return true
end

function Ride.holdGone(flight, gone, now)
    if gone == nil or type(flight) ~= "table" or not Ride.on("heliride_no_eject") then return false end
    if flight.rideLand ~= nil then return true end
    if not Ride.aboard(flight) then return false end
    flight.rideHeld = flight.rideHeld or now
    Ride.metrics.held = Ride.metrics.held + 1
    Ride.log("hold:" .. tostring(flight.id), string.format("flight %s kept: %s while the player is aboard (held %.0f s)",
        tostring(flight.id), tostring(gone), (now - flight.rideHeld) / 1000), now)
    if now - flight.rideHeld >= Ride.data.holdMaxMs then Ride.beginLand(flight, gone, now) end
    return true
end

function Ride.keepRelease(flight, reason, director)
    if type(flight) ~= "table" or not Ride.on("heliride_no_eject") then return false end
    if reason == "ride_landed" or flight.phase == "crashed" or flight.phase == "crashing" then return false end
    if not Ride.aboard(flight) then return false end
    local now = Ride.nowMs()
    local airborne = (tonumber(flight.heightM) or 0) >= Ride.data.airborneM
    if not airborne and flight.rideLand == nil then
        Ride.log("exit:" .. tostring(flight.id), "flight " .. tostring(flight.id) .. " ends on the ground (" .. tostring(reason) .. "), the player gets out", now)
        return false
    end
    Ride.beginLand(flight, reason, now)
    if type(director) == "table" and type(director.flights) == "table" then director.flights[flight.id] = flight end
    Ride.metrics.kept = Ride.metrics.kept + 1
    return true
end

function Ride.landStep(flight, dt, now)
    local land = flight.rideLand
    local d = Ride.data
    dt = tonumber(dt) or 0
    flight.tilt = 0
    flight.pitch = 0
    local height = tonumber(flight.heightM) or 0
    if (height > land.groundM + d.landClearM or land.spot ~= nil) and now - (land.probeAt or 0) >= d.landProbeMs then
        land.probeAt = now
        land.groundM = Ride.groundM(flight, (land.spot ~= nil and not land.spot.reached) and d.spotLookUp or 0)
    end
    local floor = land.groundM + d.landClearM
    local fall = d.landRateMs * dt
    local share = Ride.steer(flight, land, dt)
    local low = floor
    if land.spot ~= nil and share > 0 then low = math.max(land.groundM, land.spot.groundM) + d.spotHoverM end
    if height > floor or (land.spot ~= nil and share > 0) then
        flight.speed = d.landGlideTs * share
        dt = dt * share
        local heading = tonumber(flight.heading) or 0
        flight.x = flight.x + math.cos(heading) * d.landGlideTs * dt
        flight.y = flight.y + math.sin(heading) * d.landGlideTs * dt
        if height < low then
            flight.heightM = math.min(low, height + fall)
        else
            flight.heightM = math.max(low, height - fall)
        end
        flight.phase = "ride_land"
        return "ride_land"
    end
    flight.heightM = floor
    flight.speed = 0
    land.downAt = land.downAt or now
    if now - land.downAt < d.landHoldMs then
        flight.phase = "ride_land"
        return "ride_land"
    end
    flight.phase = "done"
    flight.leaveReason = "ride_landed"
    Ride.metrics.landed = Ride.metrics.landed + 1
    Ride.log("landed:" .. tostring(flight.id), "flight " .. tostring(flight.id) .. " landed (" .. tostring(land.reason) .. "), the player gets out on the ground", now)
    return "done"
end

function Ride.steer(flight, land, dt)
    local spot = land.spot
    if spot == nil then return 1 end
    if spot.reached == true then return 0 end
    local dx, dy = spot.x - flight.x, spot.y - flight.y
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist <= Ride.data.spotReach then
        spot.reached = true
        flight.x, flight.y = spot.x, spot.y
        return 0
    end
    flight.heading = math.atan2(dy, dx)
    local stride = Ride.data.landGlideTs * (tonumber(dt) or 0)
    if stride > dist then return dist / stride end
    return 1
end

function Ride.square(x, y, z)
    if type(Ride.adapters.square) == "function" then return Ride.adapters.square(x, y, z) end
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    return cell:getGridSquare(math.floor(x), math.floor(y), z)
end

function Ride.ask(object, name)
    if object == nil or type(object[name]) ~= "function" then return nil end
    return object[name](object)
end

function Ride.wet(square)
    local fishing = ProjectALife.ActivityFishing
    if fishing ~= nil and type(fishing.waterSquare) == "function" then return fishing.waterSquare(square) == true end
    if IsoFlagType == nil or IsoFlagType.water == nil then return false end
    local props = Ride.ask(square, "getProperties")
    return props ~= nil and type(props.has) == "function" and props:has(IsoFlagType.water) == true
end

function Ride.tileOk(square, z)
    if square == nil then return false end
    if Ride.ask(square, "isSolid") == true or Ride.ask(square, "isSolidTrans") == true or Ride.ask(square, "HasTree") == true then return false end
    if Ride.ask(square, "getVehicleContainer") ~= nil then return false end
    if z > 0 then return Ride.ask(square, "TreatAsSolidFloor") == true end
    if Ride.ask(square, "isOutside") == false then return false end
    return not Ride.wet(square)
end

function Ride.levelAt(x, y, top)
    for z = top, 1, -1 do
        local square = Ride.square(x, y, z)
        if square ~= nil and Ride.ask(square, "TreatAsSolidFloor") == true then return z end
    end
    return 0
end

function Ride.spotOk(x, y, top)
    local z = Ride.levelAt(x, y, top)
    local half = Ride.data.spotHalf
    for ox = -half, half do
        for oy = -half, half do
            if not Ride.tileOk(Ride.square(x + ox, y + oy, z), z) then return nil end
            local above = Ride.square(x + ox, y + oy, z + 1)
            if above ~= nil and Ride.ask(above, "TreatAsSolidFloor") == true then return nil end
        end
    end
    return z
end

function Ride.landSpot(flight)
    local d = Ride.data
    local fx, fy = tonumber(flight.x), tonumber(flight.y)
    if fx == nil or fy == nil then return nil end
    local top = math.floor((tonumber(flight.heightM) or 0) / d.metresPerFloor) + d.spotLookUp
    if top > 31 then top = 31 end
    local heading = tonumber(flight.heading) or 0
    for ring = 0, math.floor(d.spotRadius / d.spotStep) do
        local reach = ring * d.spotStep
        local count = ring == 0 and 1 or d.spotBearings
        for step = 0, count - 1 do
            local bearing = heading + step * math.pi * 2 / count
            local x = math.floor(fx + math.cos(bearing) * reach) + 0.5
            local y = math.floor(fy + math.sin(bearing) * reach) + 0.5
            local z = Ride.spotOk(x, y, top)
            if z ~= nil then
                Ride.log("spot:" .. tostring(flight.id), string.format("flight %s lands on clear ground at %.1f,%.1f z=%d (%.0f tiles away)",
                    tostring(flight.id), x, y, z, reach))
                return { x = x, y = y, z = z, groundM = z * d.metresPerFloor }
            end
        end
    end
    Ride.log("spot:" .. tostring(flight.id), "flight " .. tostring(flight.id) .. " found no clear ground within " .. d.spotRadius .. " tiles, it lands straight ahead")
    return nil
end

function Ride.recover(flight)
    if not Ride.on("heliride_no_eject") or type(flight) ~= "table" then return nil end
    local players = {}
    if type(Ride.adapters.players) == "function" then
        players = Ride.adapters.players()
    elseif type(getOnlinePlayers) == "function" and getOnlinePlayers() ~= nil then
        local online = getOnlinePlayers()
        for index = 0, online:size() - 1 do players[#players + 1] = online:get(index) end
    elseif type(getPlayer) == "function" and getPlayer() ~= nil then
        players[1] = getPlayer()
    end
    for _, player in ipairs(players) do
        local car = type(player.getVehicle) == "function" and player:getVehicle() or nil
        local data = car ~= nil and type(car.getModData) == "function" and car:getModData() or nil
        if data ~= nil and data.ProjectALifeAircraft ~= nil and type(car.getId) == "function"
                and (data.ProjectALifeAircraft == flight.id or "heli:" .. tostring(data.ProjectALifeAircraft) == flight.id
                    or flight.kind == "ending") then
            local old = flight.vehicleId
            flight.vehicleId = car:getId()
            Ride.metrics.recovered = Ride.metrics.recovered + 1
            Ride.log("recover:" .. tostring(flight.id), "flight " .. tostring(flight.id) .. " found its body again through the rider: "
                .. tostring(old) .. " -> " .. tostring(flight.vehicleId))
            return car
        end
    end
    return nil
end

function Ride.adopt(flight, car)
    if not Ride.on("heliride_no_eject") or car == nil or not Ride.aboard(flight) then return false end
    if type(car.getX) ~= "function" or type(car.getY) ~= "function" then return false end
    local Body = ProjectALife.HeliBody
    local x, y = car:getX(), car:getY()
    local dx, dy = x - flight.x, y - flight.y
    local spec = flight.ending
    local leg = type(spec) == "table" and type(spec.legs) == "table" and spec.legs[flight.leg or 0] or nil
    if leg ~= nil and leg.from ~= nil and leg.to ~= nil then
        leg.from = { x = leg.from.x + dx, y = leg.from.y + dy }
        leg.to = { x = leg.to.x + dx, y = leg.to.y + dy }
    end
    flight.x, flight.y = x, y
    if Body ~= nil then
        local key = Body.keyOf(car)
        Body.drift[key] = 0
        Body.last[key] = nil
    end
    Ride.metrics.adopted = Ride.metrics.adopted + 1
    Ride.log("adopt:" .. tostring(flight.id), string.format("flight %s follows the body the engine kept at %.1f,%.1f (moved %.1f tiles) instead of dropping it",
        tostring(flight.id), x, y, math.sqrt(dx * dx + dy * dy)))
    return true
end

function Ride.softJump(flight, spec, seg)
    local nextLeg = type(spec) == "table" and type(spec.legs) == "table" and spec.legs[seg.index + 1] or nil
    if nextLeg == nil or nextLeg.to == nil or nextLeg.from == nil then return false end
    local fx, fy = nextLeg.from.x, nextLeg.from.y
    local length = tonumber(nextLeg.len) or math.sqrt((nextLeg.to.x - fx) ^ 2 + (nextLeg.to.y - fy) ^ 2)
    local dx, dy = nextLeg.to.x - flight.x, nextLeg.to.y - flight.y
    local span = math.sqrt(dx * dx + dy * dy)
    if span < 1 then
        dx, dy, span = math.cos(flight.heading or 0), math.sin(flight.heading or 0), 1
    end
    nextLeg.from = { x = flight.x, y = flight.y }
    nextLeg.to = { x = flight.x + dx / span * length, y = flight.y + dy / span * length }
    nextLeg.heading = math.atan2(dy, dx)
    flight.heading = nextLeg.heading
    Ride.metrics.softJumps = Ride.metrics.softJumps + 1
    Ride.log("jump:" .. tostring(flight.id), string.format("leg %d starts where the helicopter is (%.0f,%.0f) instead of a %.0f tile jump with the player aboard",
        seg.index + 1, flight.x, flight.y, math.sqrt((fx - flight.x) ^ 2 + (fy - flight.y) ^ 2)))
    return true
end

function Ride.noteView(key, iso, now)
    if key == nil then return end
    Ride.views[tostring(key)] = { iso = iso == true, at = tonumber(now) or Ride.nowMs() }
end

function Ride.riderIso(flight, now)
    for _, rider in ipairs(Ride.riders(Ride.vehicle(flight))) do
        local key = type(rider.getUsername) == "function" and rider:getUsername() or nil
        local view = key ~= nil and Ride.views[tostring(key)] or nil
        if view ~= nil and view.iso and now - view.at <= Ride.data.viewFreshMs then return true end
    end
    return false
end

function Ride.heightStep(flight, dt, now)
    if type(flight) ~= "table" or flight.kind ~= "ending" or flight.rideLand ~= nil then return false end
    if flight.phase ~= "cutscene" and flight.phase ~= "talk" then return false end
    local spec = flight.ending
    local cruise = type(spec) == "table" and tonumber(spec.liftTo or spec.cruiseM) or nil
    if cruise == nil then return false end
    local step = Ride.data.isoClimbMs * (tonumber(dt) or 0)
    local height = tonumber(flight.heightM) or 0
    if Ride.on("heliride_camera") and Ride.riderIso(flight, now) then
        local target = math.min(cruise, Ride.data.isoRideM)
        if height > target then flight.heightM = math.max(target, height - step) end
        flight.rideLow = true
        Ride.metrics.iso = Ride.metrics.iso + 1
        return true
    end
    if flight.rideLow == true then
        if height < cruise then
            flight.heightM = math.min(cruise, height + step)
        else
            flight.rideLow = nil
        end
        return true
    end
    return false
end

function Ride.liveFlightOf(car)
    local director = ProjectALife.HeliOrbitDirector
    if car == nil or director == nil or type(director.flights) ~= "table" or type(car.getId) ~= "function" then return nil end
    local id = car:getId()
    for _, flight in pairs(director.flights) do
        if flight.vehicleId == id then return flight end
    end
    return nil
end

function Ride.holdsShell(shell)
    if shell == nil or not Ride.on("heliride_crew_stay") or type(shell.getVehicle) ~= "function" then return false end
    local car = shell:getVehicle()
    if car == nil or type(car.getModData) ~= "function" then return false end
    local data = car:getModData()
    if data == nil or data.ProjectALifeAircraft == nil then return false end
    local flight = Ride.liveFlightOf(car)
    if flight == nil or not Ride.airborne(flight) then return false end
    Ride.metrics.crewKept = Ride.metrics.crewKept + 1
    Ride.log("crew:" .. tostring(flight.id), "crew of flight " .. tostring(flight.id) .. " stays seated while it flies")
    return true
end

function Ride.roll(seed, key)
    local text = tostring(seed) .. ":" .. tostring(key)
    local sum = 7
    for index = 1, #text do sum = (sum * 31 + string.byte(text, index)) % 1000003 end
    return (sum % 1000) / 1000
end

function Ride.gearPlan(plan, profile, actor)
    if type(plan) ~= "table" or type(plan.clothing) ~= "table" or not Ride.on("heliride_crew_gear") then return false end
    local memory = type(actor) == "table" and actor.memory or nil
    if type(memory) ~= "table" then return false end
    if memory.heliCrew ~= true and not (memory.endingCrew == true and Ride.on("helisq_crew_gear")) then return false end
    local d = Ride.data
    local seed = tostring(actor.uid or plan.actorUid or "crew")
    local want = {}
    for slot, item in pairs(d.gear) do
        local key = d.gearPairs[slot] or slot
        if Ride.roll(seed, key) < (tonumber(d.gearChance[key]) or 0) then want[slot] = item end
    end
    local kept = {}
    for _, entry in ipairs(plan.clothing) do
        local slot = type(entry) == "table" and entry.slot or nil
        if slot == nil or (want[slot] == nil and not (d.gearDrops[slot] == true and want.Mask ~= nil)) then kept[#kept + 1] = entry end
    end
    local slots = {}
    for slot in pairs(want) do slots[#slots + 1] = slot end
    table.sort(slots)
    for _, slot in ipairs(slots) do kept[#kept + 1] = { slot = slot, itemType = want[slot] } end
    plan.clothing = kept
    local hydrator = ProjectALife.ProfileHydrator
    if hydrator ~= nil and type(hydrator.renderOrder) == "function" then pcall(hydrator.renderOrder, plan.clothing) end
    if Ride.roll(seed, "rifle") < d.gearChance.rifle then
        plan.weapons = type(plan.weapons) == "table" and plan.weapons or {}
        plan.weapons.primary = d.rifle
        local parts = {}
        if Ride.roll(seed, "scope") < d.gearChance.scope then parts[#parts + 1] = d.scope end
        if Ride.roll(seed, "laser") < d.gearChance.laser then parts[#parts + 1] = d.laser end
        plan.weaponAttachments = type(plan.weaponAttachments) == "table" and plan.weaponAttachments or {}
        plan.weaponAttachments[d.rifle] = table.concat(parts, "|")
    end
    plan.heliGear = true
    Ride.metrics.geared = Ride.metrics.geared + 1
    return true
end

function Ride.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "alifeHeliRideView" or player == nil then return end
    Ride.noteView(player:getUsername(), type(args) == "table" and args.iso == true, Ride.nowMs())
end

if type(Events) == "table" and Events.OnClientCommand ~= nil and type(isServer) == "function" and isServer() then
    Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:Ride.onClientCommand", Ride.onClientCommand) or Ride.onClientCommand)
end

return Ride
