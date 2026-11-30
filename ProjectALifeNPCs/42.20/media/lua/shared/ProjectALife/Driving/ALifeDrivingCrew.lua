local Seats=require "ProjectALife/Driving/ALifeDrivingSeats"
ProjectALife = ProjectALife or {}

local Crew = {}
ProjectALife.DrivingCrew = Crew

function Crew.team(npc)
    local registry = ProjectALife.ActorRegistry
    local record = registry and registry.read(npc:getModData().ProjectALifeUID)
    local memory = record and record.memory or {}
    for _, field in ipairs({ "outpostSquadId", "squadId", "groupId" }) do
        if type(memory[field]) == "string" and memory[field] ~= "" then return field .. ":" .. memory[field] end
    end
end

function Crew.choose(driver, vehicle, player, include)
    local D, E = ProjectALife.DrivingDemo, ProjectALife.DrivingEntry
    local team = include and Crew.team(driver)
    local candidates, seats, out = {}, {}, {}
    if not team then return out, 0 end
    for seat=1,math.min(vehicle:getMaxPassengers()-1, 15) do
        if vehicle:isSeatInstalled(seat) and not vehicle:getCharacter(seat) and E.point(vehicle, seat) then seats[#seats+1]=seat end
    end
    local list = getCell():getZombieList()
    for i=0,list:size()-1 do
        local npc = list:get(i)
        local data = npc:getModData()
        if npc ~= driver and data.ProjectALifeOwned == true and not npc:isDead() and not Seats.vehicle(npc)
                and math.abs(npc:getZ()-vehicle:getZ()) < 0.2 and D.distance(npc, vehicle) <= 12 and Crew.team(npc) == team then
            local owner = (isClient() or isServer()) and npc:getOwnerPlayer() or player
            if owner and owner:getOnlineID() == player:getOnlineID() then candidates[#candidates+1] = npc end
        end
    end
    table.sort(candidates, function(a,b)
        local da, db = D.distance(a,vehicle), D.distance(b,vehicle)
        if da ~= db then return da < db end
        return a:getModData().ProjectALifeUID < b:getModData().ProjectALifeUID
    end)
    for i=1,math.min(#seats,#candidates) do
        local data = candidates[i]:getModData()
        out[i] = {uid=data.ProjectALifeUID,generation=data.ProjectALifeGeneration,seat=seats[i]}
    end
    return out, #candidates-#out
end

function Crew.attach(s, specs)
    s.riders = {}
    local seats, ids = {[0]=true}, {[s.uid]=true}
    if type(specs) ~= "table" or #specs > 15 then error("Invalid passenger list.") end
    for _, spec in ipairs(specs) do
        local seat = spec.seat
        if type(seat) ~= "number" or seat ~= math.floor(seat) or seat < 1 or seat >= s.vehicle:getMaxPassengers()
                or seats[seat] or ids[spec.uid] then error("Invalid or duplicate passenger seat.") end
        local npc = ProjectALife.DrivingDemo.findNpc(spec.uid, spec.generation)
        if not npc then error("A teammate is no longer loaded.") end
        seats[seat], ids[spec.uid] = true, true
        s.riders[#s.riders+1] = {npc=npc, vehicle=s.vehicle, uid=spec.uid, generation=spec.generation, seat=seat, phase="approach",manual=s.manual}
    end
    if s.manual then
        local far=0
        for _,member in ipairs(ProjectALife.DrivingDemo.members(s)) do far=math.max(far,ProjectALife.DrivingDemo.distance(member.npc,s.vehicle)) end
        s.entryTimeout=math.max(ProjectALife.DrivingEntry.timeout,(far/0.8+30)*1000)
    end
end

function Crew.phase(s, phase)
    for _, rider in ipairs(s.riders or {}) do rider.phase = phase end
end

function Crew.walk(s, away)
    local E = ProjectALife.DrivingEntry
    local done = true
    for _, rider in ipairs(s.riders or {}) do
        if not rider.walkDone or E.climbWaiting(rider) or not E.near(rider,rider.walkTarget,away and 0.6 or E.holdReach) then
            if not rider.walkAction then E.walk(rider, away and E.away(rider) or E.point(s.vehicle, rider.seat)) end
            local arrived, err = E.walked(rider)
            if err then return false, "Teammate " .. rider.uid .. " (seat " .. rider.seat .. "): " .. err
                .. " Move that teammate into the open, or attach a smaller crew after everyone has exited." end
            rider.walkDone = arrived
            if not arrived then done = false end
        end
    end
    return done
end

function Crew.near(s)
    local E = ProjectALife.DrivingEntry
    for _, rider in ipairs(s.riders or {}) do
        if not E.near(rider, E.point(s.vehicle,rider.seat), E.serverBoardReach) then return false end
    end
    return true
end

-- A dead passenger leaves the crew: its seat is released and the driver and the surviving
-- passengers carry on. Only the driver's death ends the trip.
-- The host can learn of a death from the registry or a client report before its own copy of
-- the body is dead, so the body's own flag is not the only evidence.
function Crew.fallen(rider, dead)
    if type(dead) == "table" and dead[rider.uid] == rider.generation then return true end
    if rider.npc and rider.npc:isDead() then return true end
    local registry = ProjectALife.ActorRegistry
    local read = registry and (registry.peek or registry.read)
    local record = read and read(rider.uid)
    if record and record.generation == rider.generation and record.lifecycle == "dead" then return true end
    local executor = ProjectALife.Executor
    local fact = executor and executor.serverDied and executor.serverDied[rider.uid]
    return fact ~= nil and fact.generation == rider.generation
end

function Crew.dropDead(s, dead)
    local dropped = 0
    if type(s) ~= "table" or type(s.riders) ~= "table" then return dropped end
    for i = #s.riders, 1, -1 do
        local rider = s.riders[i]
        local npc = rider.npc
        if Crew.fallen(rider, dead) then
            pcall(function()
                local car = rider.vehicle or s.vehicle
                if npc and car and car:getCharacter(rider.seat) == npc then Seats.exit(car, npc) end
                local protection = ProjectALife.DrivingProtection
                if protection then protection.clearObserver(rider) end
                ProjectALife.DrivingEntry.clear(npc)
                npc:setCollidable(true)
            end)
            table.remove(s.riders, i)
            dropped = dropped + 1
        end
    end
    return dropped
end

function Crew.valid(s, player, seated)
    Crew.dropDead(s)
    for _, rider in ipairs(s.riders or {}) do
        if rider.npc:isDead() then return "A teammate died." end
        local data = rider.npc:getModData()
        if data.ProjectALifeUID ~= rider.uid or data.ProjectALifeGeneration ~= rider.generation then return "A teammate binding changed." end
        if rider.phase == "approach" and Seats.vehicle(rider.npc)
                and not (s.distributedCrew and Seats.vehicle(rider.npc)==s.vehicle and s.vehicle:getCharacter(rider.seat)==rider.npc) then
            return "A teammate entered another vehicle."
        end
        if (isClient() or isServer()) and not s.distributedCrew then
            local owner = rider.npc:getOwnerPlayer()
            if not owner or owner:getOnlineID() ~= player:getOnlineID() then return "A teammate changed simulation owner." end
        end
        if seated and (Seats.vehicle(rider.npc) ~= s.vehicle or s.vehicle:getCharacter(rider.seat) ~= rider.npc) then
            local handoff=ProjectALife.DrivingHandoff
            if not handoff or not handoff.carried(s,rider) then return "A passenger seat changed." end
        end
    end
end

return Crew
