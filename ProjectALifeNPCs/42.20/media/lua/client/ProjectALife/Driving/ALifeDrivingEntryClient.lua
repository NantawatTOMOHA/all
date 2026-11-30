require "ProjectALife/Driving/ALifeDrivingDemoClient"
require "ProjectALife/Driving/ALifeDrivingDemo"
require "ProjectALife/Driving/ALifeDrivingEntry"
require "ProjectALife/Driving/ALifeDrivingCrew"
require "ProjectALife/Driving/ALifeDrivingEngine"
local Client = ProjectALife.DrivingDemoClient
local Demo = ProjectALife.DrivingDemo
local Entry = ProjectALife.DrivingEntry
local Crew, Engine = ProjectALife.DrivingCrew, ProjectALife.DrivingEngine

function Client.doorSound(s, name, entrance)
    local ok, err = pcall(function()
        if entrance==nil then
            local point,seat=Entry.point(s.vehicle,s.seat or 0)
            entrance=seat
        end
        local part = s.vehicle:getPassengerDoor(entrance or s.seat or 0)
        local player = getSpecificPlayer(0)
        if part and player then s.vehicle:playPartSound(part, player, name) end
    end)
    if not ok then print("[ALifeDrivingDemo] door sound unavailable: " .. tostring(err)) end
end

function Client.fail(reason)
    Client.finish(reason, true)
    return false
end

function Client.entryRequest(s, command)
    s.waitAt = getTimestampMs()
    s.ack = nil
    if isClient() then
        local args={token=s.token}
        if command=="board" then args.arrivals=Entry.report(s) end
        if command=="exit" then
            local v=s.vehicle
            local f=v:getForwardVector(Vector3f.new())
            args.vehiclePosition={x=v:getX(),y=v:getY(),z=v:getZ(),heading=math.atan2(f:z(),f:x())}
            if type(v.updatePhysicsNetwork)=="function" then v:updatePhysicsNetwork() end
        end
        Client.send(command,args)
        return
    end
    if command == "board" then s.ack = "boarded"
    elseif command == "ready" then
        local err = Engine.start(s)
        if err then return err end
        s.localEngineAt = getTimestampMs()
        if s.vehicle:isEngineRunning() then s.ack = "ready" end
    elseif command == "exit" then s.ack = "exited"
    elseif command == "away" then s.ack = "away" end
end

function Client.entryTick(s, now, localPhysics)
    local phase = s.phase
    if phase == "driving" then return true end
    if s.distributedCrew and ProjectALife.DrivingDistributed.exitTick(s,now) then return false end
    if s.releaseAt and (phase=="boardwait" or phase=="readywait") and not localPhysics then return Client.fail("Vehicle physics authority was lost during entry.") end
    if s.exitAt and s.vehicle:getDriver() and s.vehicle:getDriver()~=s.npc then
        Client.finish("Player took over the car; NPC control released.",false) return false
    end
    if s.braking and not s.entryComplete then
        if s.seated then
            Engine.cancel(s)
            s.entryComplete = true
            s.finishReason = "Demo cancelled before driving."
            Client.exitBegin(s, now)
        else Client.finish("Demo cancelled before driving.", false) end
        return false
    end
    if not s.entryComplete then
        if now - s.created > (s.entryTimeout or Entry.timeout) then return Client.fail("NPC could not finish approaching the assigned car in time.") end
        if Demo.speed(s.vehicle) > 0.15 then return Client.fail("Car moved during NPC entry.") end
    elseif s.exitAt and now - s.exitAt > Entry.exitTimeout then
        return Client.fail("NPC exit or walk-away timed out.")
    end
    if phase == "approach" and s.manual then
        local ticked, tickReason = ProjectALife.DrivingBoarding.tick(s,now,localPhysics)
        if ticked == false then return Client.fail(tickReason) end
    elseif phase == "approach" then
        Entry.crowd(Demo.members(s))
        if not s.walkAction then
            local walkIssue = Entry.walkIssue(s)
            if walkIssue then return Client.fail(walkIssue) end
            Entry.walk(s, Entry.point(s.vehicle))
            if s.walkAction.status ~= "failed" then Client.message("NPC walking to the driver door...") end
        end
        local arrived, walkError = Entry.walked(s)
        if walkError then Client.finish(walkError, true) return false end
        local crewReady, crewError = Crew.walk(s, false)
        if crewError then Client.finish(crewError,true) return false end
        if arrived and not crewReady and now>=(s.crewStatusAt or 0) then
            s.crewStatusAt=now+500
            for _,rider in ipairs(s.riders or {}) do
                if not rider.walkDone then
                    local p=rider.walkTarget
                    local d=math.sqrt((rider.npc:getX()-p.x)^2+(rider.npc:getY()-p.y)^2)
                    Client.status=string.format("Driver at door; waiting for teammate %s (seat %d), %.1f tiles from its door.",rider.uid,rider.seat,d)
                    break
                end
            end
        end
        if arrived and crewReady then
            local reason = Entry.check(s.npc, s.vehicle)
            if reason then return Client.fail(reason) end
            ProjectALife.DrivingLog.add("Door reached: " .. ProjectALife.DrivingLog.safeSnapshot(s))
            s.phase = "boardwait"
            Client.entryRequest(s, "board")
        end
    elseif phase == "boardwait" and s.ack == "boarded" then
        if localPhysics and not s.releaseAt then
            Client.doorSound(s, "Open")
            for _, rider in ipairs(s.riders or {}) do Client.doorSound(rider,"Open") end
        end
        if localPhysics and Client.prepare(s, now) then
            Client.doorSound(s, "Close")
            for _, rider in ipairs(s.riders or {}) do Client.doorSound(rider,"Close") end
            if s.manual then
                s.phase,s.entryComplete="seated",true
                Crew.phase(s,"seated")
                if isClient() then Client.send("seated",{token=s.token}) end
                Client.message("Crew is seated. Add a route and press Start drive when ready.")
            else
                s.phase = "readywait"
                local readyError = Client.entryRequest(s, "ready")
                if readyError then return Client.fail(readyError) end
            end
        end
    elseif phase == "readywait" then
        local engineError
        if not isClient() and s.localEngineAt then
            engineError=Engine.poll(s,now)
            if s.vehicle:isEngineRunning() then s.ack = "ready" end
        end
        if s.ack ~= "ready" or not s.vehicle:isEngineRunning() then
            if engineError or now-s.waitAt > 12000 then
                engineError=engineError or "Engine did not start. Check fuel, battery and keys."
                if s.systemArrival and not isClient() then
                    Engine.park(s,engineError)
                    Client.message(s.stopReason)
                else return Client.fail(engineError) end
            end
            return false
        end
        Entry.seated(s.npc)
        s.vehicle:setBraking(false)
        s.phase, s.entryComplete = "driving", true
        Crew.phase(s,"driving")
        return true
    elseif phase == "exitwait" and s.ack == "exited" then
        Client.doorSound(s, "Open")
        for _, rider in ipairs(s.riders or {}) do Client.doorSound(rider,"Open") end
        Demo.release(s)
        Engine.shutDown(s)
        s.phase, s.parkedAt = "parking", now
        Crew.phase(s,"parking")
        Demo.hold(s)
        Client.message("NPC outside; settling the parked car...")
    elseif phase == "parking" then
        if Demo.speed(s.vehicle) < 0.05 then
            s.stillSince = s.stillSince or now
            if now - s.stillSince >= 750 then
                Client.doorSound(s, "Close")
                for _, rider in ipairs(s.riders or {}) do Client.doorSound(rider,"Close") end
                s.phase = "awaywait"
                Client.entryRequest(s, "away")
            end
        else s.stillSince = nil end
        if now - s.parkedAt > 4000 then return Client.fail("Parking did not settle; NPC walk-away cancelled.") end
    elseif phase == "awaywait" and s.ack == "away" then
        local awayPoint, awayReason = Entry.awayPoint(s)
        if awayPoint == nil then return Client.fail(awayReason) end
        s.phase = "walkaway"
        Crew.phase(s,"walkaway")
        Entry.walk(s, awayPoint)
        if s.walkAction.status ~= "failed" then Client.message("NPC stepping away from the car...") end
    elseif phase == "walkaway" then
        local arrived, walkError = Entry.walked(s)
        if walkError then Client.finish(walkError, true) return false end
        local crewDone, crewError = Crew.walk(s, true)
        if crewError then Client.finish(crewError,true) return false end
        if arrived and crewDone then Client.finish(s.finishReason .. " Crew walked clear of the car.", false) end
    end
    if Client.active and s.phase:find("wait") and s.waitAt and now - s.waitAt > 5000 then
        return Client.fail("Timed out waiting for entry/exit authority.")
    end
    return false
end

function Client.exitBegin(s, now)
    Demo.restoreBrakes(s)
    s.phase, s.exitAt = "exitwait", now
    Client.entryRequest(s, "exit")
    Client.message("Car stopped; NPC getting out...")
end
