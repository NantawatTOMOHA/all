require "ProjectALife/Driving/ALifeCarLife"
require "ProjectALife/Driving/ALifeCarLifeServer"

ProjectALife = ProjectALife or {}

local CL = ProjectALife.CarLife
local S = ProjectALife.CarLifeServer
local D = S.defaults

function S.unlockAll(car)
    for index = 0, car:getPartCount() - 1 do
        local part = car:getPartByIndex(index)
        local door = part:getDoor()
        if door ~= nil and door:isLocked() then
            door:setLocked(false)
            car:transmitPartDoor(part)
        end
    end
end

function S.smashWindow(car, row)
    local door = car:getPassengerDoor(0)
    local part = door ~= nil and door:getChildWindow() or nil
    local window = part ~= nil and part:getWindow() or nil
    if window == nil or window:isDestroyed() or row == nil or row.shell == nil then return false end
    window:hit(row.shell)
    car:transmitPartWindow(part)
    return true
end

function D.applyEntry(car, method, verdict, row)
    if method == "force" or method == "smash" then
        if verdict == "done" or verdict == "cut" then
            if method == "smash" then S.smashWindow(car, row) end
            S.unlockAll(car)
        end
    elseif method == "hotwire" then
        if verdict == "done" then car:setHotwired(true) end
        if verdict == "burn" then car:setHotwiredBroken(true) end
    end
end

function D.carriesTyre(trip)
    return false
end

function D.batteryDonor(car, trip)
    return false
end

function S.findPump(car)
    local tank = car:getPartById("GasTank")
    if tank == nil or type(getCell) ~= "function" then return nil end
    local cell = getCell()
    local cx, cy, z = math.floor(car:getX()), math.floor(car:getY()), math.floor(car:getZ())
    local r = S.settings.pumpScan
    local capacity = tank:getContainerCapacity()
    local litresPerUnit = (type(Vehicles) == "table" and Vehicles.JerryCanLitres or 20) / 8
    for dx = -r, r do
        for dy = -r, r do
            local square = cell:getGridSquare(cx + dx, cy + dy, z)
            local objects = square ~= nil and square:getObjects() or nil
            if objects ~= nil then
                for index = 0, objects:size() - 1 do
                    local object = objects:get(index)
                    local units = object:getPipedFuelAmount()
                    if units > 0 then
                        local powered = square:hasGridPower() or (SandboxVars.AllowExteriorGenerator and square:haveElectricity())
                        return { distance = math.sqrt(dx * dx + dy * dy), powered = powered == true, object = object, litresPerUnit = litresPerUnit,
                            pct = math.min(100, units * litresPerUnit / math.max(1, capacity) * 100) }
                    end
                end
            end
        end
    end
    return nil
end

function S.findDonor(car, info)
    local best
    for _, row in ipairs(S.carRows) do
        if row.id ~= info.id then
            local gap = S.dist(info.x, info.y, row.x, row.y)
            if gap <= CL.sources.siphon.reach then
                local other = S.use("car", row.id)
                if other ~= nil and other:getDriver() == nil and not other:hasModData() then
                    local pct = other:getRemainingFuelPercentage()
                    if best == nil or pct > best.fuelPct then best = { id = row.id, distance = gap, fuelPct = pct } end
                end
            end
        end
    end
    return best
end

function D.fuelSources(car, trip, info)
    return { canPct = S.use("canPct", trip) or 0, pump = S.findPump(car), donor = S.findDonor(car, info) }
end

function D.applyFix(car, fix, plan, info)
    if fix ~= "refuel" then return false end
    local tank = car:getPartById("GasTank")
    if tank == nil then return false end
    local capacity = tank:getContainerCapacity()
    local have = tank:getContainerContentAmount()
    local add = capacity * plan.addPct / 100
    if plan.source == "siphon" then
        local donor = S.use("car", plan.donorId)
        local donorTank = donor ~= nil and donor:getPartById("GasTank") or nil
        if donorTank == nil then return false end
        local floor = donorTank:getContainerCapacity() * CL.settings.carryDonorKeepPct / 100
        add = math.min(add, donorTank:getContainerContentAmount() - floor)
        if add <= 0 then return false end
        donorTank:setContainerContentAmount(donorTank:getContainerContentAmount() - add)
        donor:transmitPartModData(donorTank)
    elseif plan.source == "pump" then
        local pump = S.findPump(car)
        if pump == nil or pump.powered ~= true then return false end
        add = math.min(add, pump.object:getPipedFuelAmount() * pump.litresPerUnit)
        pump.object:setPipedFuelAmount(math.max(0, pump.object:getPipedFuelAmount() - add / pump.litresPerUnit))
    end
    tank:setContainerContentAmount(math.min(capacity, have + add))
    car:transmitPartModData(tank)
    return true
end

function D.brake(car, mode)
    if (mode == "coast" or mode == "brake") and car:isEngineRunning() then car:shutOff() end
end

function D.park(trip, car, ditch)
    car:setHeadlightsOn(false)
end

function D.threatSide(trip, car)
    return nil
end

function D.takeover(trip, car, uid)
    return false
end

function D.kill(uid, cause)
    local registry = S.use("registry")
    local actor = registry ~= nil and registry.read(uid) or nil
    local shell = actor ~= nil and S.use("shell", uid, actor.generation) or nil
    if shell ~= nil then shell:setHealth(0) end
end

function S.sidePoint(car, side)
    local x, y = car:getX(), car:getY()
    local forward = car:getForwardVector(Vector3f.new())
    local fx, fy = forward:x(), forward:z()
    local length = math.max(0.01, math.sqrt(fx * fx + fy * fy))
    fx, fy = fx / length, fy / length
    local reach = 2.6
    if side == "left" then return x + fy * reach, y - fx * reach end
    if side == "right" then return x - fy * reach, y + fx * reach end
    return x - fx * 3.2, y - fy * 3.2
end

function D.coverTask(trip, entry, row, car)
    if row == nil or row.shell == nil then return end
    local x, y = S.sidePoint(car, entry.side)
    S.use("walk", row, x, y, "run")
end

function S.memberFor(session, uid)
    local demo = ProjectALife.DrivingDemo
    if session == nil or demo == nil then return nil end
    for _, member in ipairs(demo.members(session)) do
        if member.uid == uid then return member end
    end
    return nil
end

function D.dismount(trip, car, plan, now)
    local owner = S.use("owner")
    local demo, lifecycle = ProjectALife.DrivingDemo, ProjectALife.DrivingLifecycle
    local id = car:getId()
    local session = owner ~= nil and owner.sessions ~= nil and owner.sessions[id] or nil
    local state = trip.exitState
    if state == nil then
        state = { next = 1, at = now, forceAt = now + 8000 }
        trip.exitState = state
    end
    if now < state.at then return false end
    local fast = trip.exitMode == "bail_fast" or trip.exitMode == "bail"
    if state.next == 1 and not fast and now < state.forceAt and math.abs(car:getCurrentSpeedKmHour()) > 4 then return false end
    local rows = {}
    for _, row in ipairs(S.members(trip)) do rows[row.uid] = row end
    local first = plan[state.next]
    while first ~= nil do
        local entry = plan[state.next]
        if entry == nil or entry.order ~= first.order then break end
        local member = S.memberFor(session, entry.uid)
        if member ~= nil and demo ~= nil then
            demo.release(member)
            if lifecycle ~= nil then lifecycle.forget(member) end
        elseif rows[entry.uid] ~= nil and rows[entry.uid].shell ~= nil then
            local npc, seats = rows[entry.uid].shell, ProjectALife.DrivingSeats
            if (seats and seats.vehicle(npc) or npc:getVehicle()) == car then
                if seats then seats.exit(car, npc) else car:exitRSync(npc) end
            end
        end
        D.coverTask(trip, entry, rows[entry.uid], car)
        state.next = state.next + 1
        state.at = now + 450
    end
    if plan[state.next] ~= nil then return false end
    if owner ~= nil then
        local fleet = ProjectALife.DrivingFleet
        if session ~= nil and fleet ~= nil and type(fleet.focus) == "function" and type(owner.finish) == "function" then
            fleet.focus(owner, session, owner.finish, "CarLife exit")
        elseif owner.sessions ~= nil then
            owner.sessions[id] = nil
        end
        if owner.bindings ~= nil then owner.bindings[id] = nil end
    end
    car:setHeadlightsOn(false)
    if car:isEngineRunning() then car:shutOff() end
    trip.exitState = nil
    return true
end

function D.burning(car)
    local square = car:getSquare()
    return square ~= nil and square:haveFire() == true
end

function D.underFire(row, now)
    local combat = ProjectALife.Combat
    return combat ~= nil and type(combat.underFire) == "function" and row.shell ~= nil and combat.underFire(row.shell, now) == true
end

function D.talking(rows)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.sessionOpenFor) ~= "function" then return false end
    for _, row in ipairs(rows) do
        if talk.sessionOpenFor(row.uid) == true then return true end
    end
    return false
end

function D.playerNear(car, reach)
    local x, y = car:getX(), car:getY()
    for _, player in ipairs(S.use("players")) do
        if not player:isDead() and S.dist(x, y, player:getX(), player:getY()) <= reach then return true end
    end
    return false
end

function D.blockedAhead(car, trip)
    local forward = car:getForwardVector(Vector3f.new())
    local fx, fz = forward:x(), forward:z()
    local length = math.max(0.01, math.sqrt(fx * fx + fz * fz))
    local x, y, id = car:getX(), car:getY(), car:getId()
    for _, row in ipairs(S.carRows) do
        if row.id ~= id then
            local dx, dy = row.x - x, row.y - y
            local ahead = (dx * fx + dy * fz) / length
            local side = math.abs(dx * fz - dy * fx) / length
            if ahead > 1 and ahead < 14 and side < 2.5 then return true end
        end
    end
    return false
end

function D.target(trip, car, range)
    local best, bestGap
    local x, y = car:getX(), car:getY()
    for _, player in ipairs(S.use("players")) do
        local relations = ProjectALife.Relations
        local hostile = relations ~= nil and type(relations.hostileToPlayer) == "function" and trip.crew[1] ~= nil
        if hostile and not player:isDead() then
            local actor = ProjectALife.ActorRegistry.read(trip.crew[1].uid)
            hostile = actor ~= nil and relations.hostileToPlayer(actor, player) == true
        end
        local gap = S.dist(x, y, player:getX(), player:getY())
        if hostile and gap <= range and (bestGap == nil or gap < bestGap) then best, bestGap = { x = player:getX(), y = player:getY(), z = player:getZ(), player = player, dist = gap }, gap end
    end
    return best
end

function D.fireFacts(trip, car, row, target)
    local facts = { weaponKind = nil, hostileScope = true }
    facts.windowOpen = true
    local weapons, fire = ProjectALife.Weapons, ProjectALife.CarFire
    local weapon = row.shell ~= nil and weapons ~= nil and weapons.current(row.shell) or nil
    if weapon ~= nil then
        facts.weaponKind = fire.weaponKind({ ranged = weapon:isRanged() == true, twoHand = weapon:isTwoHandWeapon() == true, maxRange = tonumber(weapon:getMaxRange()) })
    end
    local server = ProjectALife.CarActionServer
    if server ~= nil and type(server.targetSide) == "function" and target ~= nil then
        local want = server.targetSide(car, row.seat, target.x, target.y)
        local mine = server.seatSideName(car, row.seat)
        facts.sideOk = not (want ~= nil and mine ~= nil and (want == "ahead" or want == "behind" or want ~= mine))
    end
    return facts
end

function D.shoot(trip, car, row, target, now, penalty)
    local server = ProjectALife.CarActionServer
    if server == nil or type(server.shoot) ~= "function" or row.actor == nil then return false end
    trip.fireRecord = trip.fireRecord or { vehicleId = trip.carId, nextShotMs = {}, target = target }
    trip.fireRecord.target = target
    trip.fireRecord.penalty = penalty
    local fireServer = ProjectALife.CarFireServer
    if fireServer ~= nil and not fireServer.open(car, row.seat) then return false end
    return server.shoot(trip.fireRecord, row.actor, row.shell, target.x, target.y, target.z, now)
end

return S
