require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Driving/ALifeVehicleList"
require "ProjectALife/Driving/ALifeCarOffline"

ProjectALife = ProjectALife or {}
if ProjectALife.CarSweep then return ProjectALife.CarSweep end

-- Removes empty NPC-spawned cars nobody uses: stale ones (stopped staleHours) and the oldest over the area cap.
-- Server or SP host only; state lives in car ModData (ProjectALifeSweep stamp, ProjectALifePlayerTouched flag).
local Sweep = {
    settings = { tickMs = 3000, staleHours = 12, farTiles = 50, viewTiles = 120, viewCos = 0.34, capCount = 8, capTiles = 150,
        capMinHours = 1, movedTiles = 3, baseMarginTiles = 5, perTick = 2, rowCap = 256, partsSlack = 5, summaryMs = 600000 },
    adapters = {},
    rows = {},
    nextTickMs = 0,
    nextSummaryMs = 0,
    metrics = { scans = 0, seen = 0, free = 0, swept = 0, capped = 0, squads = 0, protected = 0, held = 0, flagged = 0,
        released = 0, refused = 0, overflow = 0, errors = 0, kept = 0 },
    protectedBy = {},
    keptBy = {},
    heldBy = {},
    summaryMark = "",
    last = "none",
}
ProjectALife.CarSweep = Sweep

Sweep.reasons = { "flag", "entered", "hotwired", "towing", "claimed", "player_at", "player_seated", "player_mode", "repaired",
    "seated", "driving", "sleeping", "drive_off", "journey", "car_action", "squad", "crew_near", "camp", "origin", "base", "outpost",
    "key_held", "contents", "door_open" }
Sweep.holds = { "young", "near", "seen" }
Sweep.npcUse = { seated = true, driving = true, sleeping = true, drive_off = true, journey = true, car_action = true, squad = true,
    crew_near = true }

function Sweep.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Sweep.active()
    return Sweep.on("carsweep_stale") or Sweep.on("carsweep_cap") or Sweep.on("carsweep_touch_flag")
end

function Sweep.serverSide()
    local client = type(isClient) == "function" and isClient() == true
    local server = type(isServer) == "function" and isServer() == true
    return not client or server
end

function Sweep.use(name, ...)
    local fn = Sweep.adapters[name]
    if type(fn) == "function" then return fn(...) end
    fn = Sweep.defaults[name]
    if type(fn) == "function" then return fn(...) end
    return nil
end

Sweep.defaults = {}

function Sweep.defaults.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Sweep.defaults.hours()
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours) or 0
end

function Sweep.defaults.players()
    local CO = ProjectALife.CarOffline
    if CO == nil or type(CO.world) ~= "table" or type(CO.world.players) ~= "function" then return {} end
    return CO.world.players() or {}
end

function Sweep.defaults.cars(fn)
    local list = ProjectALife.VehicleList
    if list == nil or type(getCell) ~= "function" then return 0 end
    return list.each(getCell(), fn)
end

function Sweep.defaults.owner()
    local CO = ProjectALife.CarOffline
    if CO == nil or type(CO.world) ~= "table" or type(CO.world.owner) ~= "function" then return nil end
    local ok, owner = pcall(CO.world.owner)
    if ok then return owner end
    return nil
end

function Sweep.defaults.ledger()
    return ProjectALife.SquadLedger
end

function Sweep.defaults.crewState(spec)
    local CO = ProjectALife.CarOffline
    if CO == nil or type(CO.world) ~= "table" or type(CO.world.crewState) ~= "function" then return "ok" end
    return CO.world.crewState(spec)
end

function Sweep.defaults.arrivalCrew(car, crew)
    local arrival = ProjectALife.VehicleArrivalVehicle
    if arrival == nil or type(arrival.crewState) ~= "function" then return "away" end
    return arrival.crewState(car, crew)
end

function Sweep.defaults.bases()
    local policy = ProjectALife.SpawnPolicy
    if policy == nil or type(policy.playerBases) ~= "function" then return {} end
    local ok, list = pcall(policy.playerBases)
    if ok and type(list) == "table" then return list end
    return {}
end

function Sweep.defaults.campKnown(tag)
    local camps = ProjectALife.Cars2Server
    if camps == nil or type(camps.store) ~= "function" then return true end
    local store = camps.store()
    return type(store) == "table" and type(store.cars) == "table" and store.cars[tag] ~= nil
end

function Sweep.defaults.dropBinding(id)
    local CO = ProjectALife.CarOffline
    if CO ~= nil and type(CO.world) == "table" and type(CO.world.dropBinding) == "function" then CO.world.dropBinding(id) end
end

function Sweep.defaults.removeCar(car)
    local CO = ProjectALife.CarOffline
    if CO == nil or type(CO.world) ~= "table" or type(CO.world.removeCar) ~= "function" then return false end
    return CO.world.removeCar(car) == true
end

function Sweep.defaults.log(line)
    print("[ALIFE-CARSWEEP] " .. tostring(line))
end

function Sweep.log(line)
    Sweep.use("log", line)
end

function Sweep.reset()
    Sweep.rows, Sweep.nextTickMs, Sweep.nextSummaryMs, Sweep.summaryMark, Sweep.last = {}, 0, 0, "", "none"
    for key in pairs(Sweep.metrics) do Sweep.metrics[key] = 0 end
    Sweep.protectedBy, Sweep.heldBy, Sweep.keptBy = {}, {}, {}
    Sweep.keep.at = -1
end

function Sweep.dataOf(car)
    if car == nil or type(car.getModData) ~= "function" then return nil end
    if type(car.hasModData) == "function" and car:hasModData() ~= true then return nil end
    local ok, data = pcall(car.getModData, car)
    if ok and type(data) == "table" then return data end
    return nil
end

-- true when the engine or A-Life saw a player use this car; every signal is a real field.
-- keysInIgnition is not one: an NPC engine start moves the crew key into the ignition and a parked car keeps it
function Sweep.touchedWhy(car, data, id, near)
    if data.ProjectALifePlayerTouched == true then return "flag" end
    if type(car.isPreviouslyEntered) == "function" and car:isPreviouslyEntered() == true then return "entered" end
    if type(car.isHotwired) == "function" and car:isHotwired() == true then return "hotwired" end
    if type(car.getVehicleTowing) == "function" and car:getVehicleTowing() ~= nil then return "towing" end
    if type(car.getVehicleTowedBy) == "function" and car:getVehicleTowedBy() ~= nil then return "towing" end
    if data.ProjectALifeCarClaimed == true then return "claimed" end
    if data.ProjectALifePlayerAt ~= nil then return "player_at" end
    if Sweep.playerSeated(car) then return "player_seated" end
    local mode = ProjectALife.DrivingCarMode
    if mode ~= nil and type(mode.player) == "function" and mode.player(id) == true then return "player_mode" end
    return Sweep.playerWhy(car, data, near)
end

function Sweep.playerSeated(car)
    if type(car.getMaxPassengers) ~= "function" or type(instanceof) ~= "function" then return false end
    for seat = 0, car:getMaxPassengers() - 1 do
        local who = car:getCharacter(seat)
        if who ~= nil and instanceof(who, "IsoPlayer") then return true end
    end
    return false
end

function Sweep.anySeated(car)
    if type(car.getMaxPassengers) ~= "function" then return false end
    for seat = 0, car:getMaxPassengers() - 1 do
        if car:getCharacter(seat) ~= nil then return true end
    end
    return false
end

function Sweep.markTouched(data, why)
    if not Sweep.on("carsweep_touch_flag") or data.ProjectALifePlayerTouched == true then return end
    data.ProjectALifePlayerTouched = true
    Sweep.metrics.flagged = Sweep.metrics.flagged + 1
end

function Sweep.useWhy(car, id, owner)
    if Sweep.anySeated(car) then return "seated" end
    if type(owner) == "table" then
        if type(owner.sessions) == "table" and owner.sessions[id] ~= nil then return "driving" end
        if type(owner.sleeping) == "table" and owner.sleeping[id] ~= nil then return "sleeping" end
    end
    local leave = ProjectALife.CarLeaveServer
    if leave ~= nil and type(leave.entries) == "table" and leave.entries[id] ~= nil then return "drive_off" end
    local arrivals = ProjectALife.VehicleArrivals
    if arrivals ~= nil and type(arrivals.active) == "table" and arrivals.active[id] ~= nil then return "journey" end
    local action = ProjectALife.CarActionServer
    local record = action ~= nil and type(action.records) == "table" and action.records[id] or nil
    if type(record) == "table" and record.phase ~= "done" then return "car_action" end
    return nil
end

function Sweep.crewGone(q)
    local count = 0
    for _, spec in ipairs(q.crew or {}) do
        count = count + 1
        if Sweep.use("crewState", spec) == "ok" then return false end
        if Sweep.crewKept(spec) then return false end
    end
    return true
end

-- kind and the ownership answer for one tagged car; nil kind = not an NPC-spawned car this sweep handles
function Sweep.kindOf(car, data)
    local tag = data.ProjectALifeCarOffline
    if type(tag) == "table" and tag.squad ~= nil then
        local ledger = Sweep.use("ledger")
        local q = ledger ~= nil and type(ledger.peek) == "function" and ledger.peek(tag.squad) or nil
        if q ~= nil then
            if type(q.cs) ~= "table" and type(q.natural) ~= "table" then return "traffic", "origin" end
            local lock = type(q.lock) == "table" and q.lock or {}
            if lock.state ~= "live" or q.stage ~= nil or not Sweep.crewGone(q) then return "traffic", "squad" end
            if not Sweep.on("carsweep_dead_crew") then return "traffic", "squad" end
            return "traffic", nil, q
        end
        if data.ProjectALifeVehicleArrival == nil then return "traffic", "origin" end
    end
    if data.ProjectALifeVehicleArrival ~= nil then
        return "arrival", nil, nil, type(data.ProjectALifeArrivalCrew) == "table" and data.ProjectALifeArrivalCrew or {}
    end
    if data.ProjectALifeCars2Car ~= nil then
        if Sweep.use("campKnown", data.ProjectALifeCars2Car) == true then return "camp", "camp" end
        return "camp", nil
    end
    return nil
end

function Sweep.partSum(car)
    local sum = 0
    if type(car.getPartCount) ~= "function" then return sum end
    for index = 0, car:getPartCount() - 1 do
        local part = car:getPartByIndex(index)
        if part ~= nil then sum = sum + (tonumber(part:getCondition()) or 0) end
    end
    return sum
end

-- stop clock in car ModData: restarts when the car moves or an NPC uses it; parts baseline taken when NPC use ends
function Sweep.stamp(car, data, x, y, hours, npcUse)
    local s = data.ProjectALifeSweep
    if type(s) ~= "table" then
        s = { x = x, y = y, at = hours, born = hours, parts = Sweep.partSum(car) }
        data.ProjectALifeSweep = s
    end
    local moved = math.abs(x - (tonumber(s.x) or x)) > Sweep.settings.movedTiles or math.abs(y - (tonumber(s.y) or y)) > Sweep.settings.movedTiles
    if npcUse then
        s.use = true
    elseif moved or s.use == true then
        s.x, s.y, s.at, s.use, s.parts = x, y, hours, nil, Sweep.partSum(car)
    end
    if tonumber(s.born) == nil then s.born = hours end
    return s
end

function Sweep.facing(p)
    local player = p.player
    if player == nil or type(player.getForwardDirection) ~= "function" then return nil end
    local forward = player:getForwardDirection()
    if forward == nil or type(forward.getX) ~= "function" then return nil end
    return forward:getX(), forward:getY()
end

-- nearest player distance and whether any player looks toward the car within viewTiles
function Sweep.sight(players, x, y)
    local s = Sweep.settings
    local nearest, seen = math.huge, false
    for _, p in ipairs(players) do
        local dx, dy = x - p.x, y - p.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d < nearest then nearest = d end
        if d <= s.viewTiles and not seen then
            local fx, fy = Sweep.facing(p)
            if fx == nil or d < 0.01 then
                seen = true
            else
                local flen = math.sqrt(fx * fx + fy * fy)
                seen = flen < 0.01 or (dx * fx + dy * fy) / (d * flen) >= s.viewCos
            end
        end
    end
    return nearest, seen
end

function Sweep.count(map, key)
    map[key] = (map[key] or 0) + 1
end

function Sweep.inBase(x, y, bases)
    local policy = ProjectALife.SpawnPolicy
    if policy ~= nil and type(policy.baseAt) == "function" then
        return policy.baseAt({ x = x, y = y }, Sweep.settings.baseMarginTiles, bases) ~= nil
    end
    return false
end

-- one row per NPC-spawned car in the loaded cell; protections and holds are decided here
function Sweep.collect(ctx)
    local rows = Sweep.rows
    for index = #rows, 1, -1 do rows[index] = nil end
    Sweep.use("cars", function(car)
        local data = Sweep.dataOf(car)
        if data == nil then return end
        local kind, why, squad, crew = Sweep.kindOf(car, data)
        if kind == nil and ctx.off == "cars" and data.ProjectALifeCars4Ride ~= nil then kind, why = "ride", "ride_off" end
        if kind == nil then return end
        if #rows >= Sweep.settings.rowCap then
            Sweep.metrics.overflow = Sweep.metrics.overflow + 1
            return
        end
        local id = car:getId()
        local x, y = car:getX(), car:getY()
        local touched = Sweep.touchedWhy(car, data, id, Sweep.nearAny(ctx.players, x, y))
        if touched ~= nil then
            Sweep.markTouched(data, touched)
            why = touched
        end
        local use = Sweep.useWhy(car, id, ctx.owner)
        if why == nil and use ~= nil then why = use end
        if why == nil and Sweep.inBase(x, y, ctx.bases) then why = "base" end
        if why == nil and (data.ProjectALifeOutpostVehicleSite ~= nil or data.ProjectALifeSiteId ~= nil) then why = "outpost" end
        local hold = use
        if hold == nil and ctx.off ~= nil then hold = Sweep.offHold(why, x, y, data, ctx) end
        local old = data.ProjectALifeSweep
        if why == nil and crew ~= nil and type(old) == "table"
                and (old.use == true or ctx.hours - (tonumber(old.at) or ctx.hours) >= Sweep.settings.capMinHours)
                and Sweep.use("arrivalCrew", car, crew) == "near" then
            why = "crew_near"
        end
        local stamp = Sweep.stamp(car, data, x, y, ctx.hours, use ~= nil or (why ~= nil and Sweep.npcUse[why] == true))
        local stopped = ctx.hours - (tonumber(stamp.at) or ctx.hours)
        local dist, seen = Sweep.sight(ctx.players, x, y)
        rows[#rows + 1] = { car = car, data = data, id = id, x = x, y = y, kind = kind, why = why, squad = squad, stamp = stamp,
            stopped = stopped, dist = dist, seen = seen, hold = hold }
    end)
    return rows
end

function Sweep.holdOf(row, minHours)
    if row.stopped < minHours then return "young" end
    if row.dist < Sweep.settings.farTiles then return "near" end
    if row.seen then return "seen" end
    return nil
end

function Sweep.remove(row, why, ctx)
    if row.removed then return false end
    local s = Sweep.settings
    if Sweep.partSum(row.car) > (tonumber(row.stamp.parts) or math.huge) + s.partsSlack then
        Sweep.markTouched(row.data, "repaired")
        row.why = "repaired"
        Sweep.count(Sweep.protectedBy, "repaired")
        return false
    end
    if Sweep.anySeated(row.car) then
        row.why = "seated"
        return false
    end
    local keep = Sweep.keepWhy(row.car)
    if keep ~= nil then
        row.why = keep
        Sweep.count(Sweep.protectedBy, keep)
        return false
    end
    if row.squad ~= nil then
        local ledger = Sweep.use("ledger")
        local fresh = ledger ~= nil and ledger.read(row.squad.id) or nil
        if fresh == nil or not ledger.remove(fresh.id, fresh.revision, "carsweep_dead_crew") then
            Sweep.metrics.refused = Sweep.metrics.refused + 1
            return false
        end
        Sweep.metrics.squads = Sweep.metrics.squads + 1
    end
    Sweep.use("dropBinding", row.id)
    if Sweep.offRemove(row) ~= true then
        Sweep.metrics.refused = Sweep.metrics.refused + 1
        return false
    end
    row.removed = true
    if why == "cap" then Sweep.metrics.capped = Sweep.metrics.capped + 1 else Sweep.metrics.swept = Sweep.metrics.swept + 1 end
    Sweep.last = tostring(row.id) .. ":" .. row.kind .. ":" .. why
    local script = "?"
    pcall(function() script = row.car:getScriptName() end)
    Sweep.log("swept car=" .. tostring(row.id) .. " kind=" .. row.kind .. " why=" .. why .. " stopped=" .. string.format("%.1f", row.stopped)
        .. "h dist=" .. math.floor(row.dist) .. " at=" .. math.floor(row.x) .. "," .. math.floor(row.y) .. " script=" .. tostring(script)
        .. (row.squad ~= nil and (" squad=" .. tostring(row.squad.id)) or "") .. (why == "cap" and (" area=" .. tostring(ctx.areaCount)) or ""))
    return true
end

function Sweep.older(a, b)
    local at, bt = tonumber(a.stamp.at) or 0, tonumber(b.stamp.at) or 0
    if at ~= bt then return at < bt end
    local ab, bb = tonumber(a.stamp.born) or 0, tonumber(b.stamp.born) or 0
    if ab ~= bb then return ab < bb end
    return tostring(a.id) < tostring(b.id)
end

function Sweep.capPass(rows, ctx, budget)
    local s = Sweep.settings
    local done = 0
    local area = {}
    for _, p in ipairs(ctx.players) do
        if done >= budget then break end
        for index = #area, 1, -1 do area[index] = nil end
        for _, row in ipairs(rows) do
            if row.why == nil and not row.removed and row.stopped >= s.capMinHours then
                local dx, dy = row.x - p.x, row.y - p.y
                if dx * dx + dy * dy <= s.capTiles * s.capTiles then area[#area + 1] = row end
            end
        end
        local over = #area - s.capCount
        if over > 0 then
            table.sort(area, Sweep.older)
            ctx.areaCount = #area
            for _, row in ipairs(area) do
                if over <= 0 or done >= budget then break end
                if row.why == nil and Sweep.holdOf(row, s.capMinHours) == nil and Sweep.remove(row, "cap", ctx) then
                    done, over = done + 1, over - 1
                end
            end
        end
    end
    return done
end

-- with the stale pass off, a traffic car whose whole crew is dead still goes (kindOf gives it a squad row)
function Sweep.deadCrewPass(rows, ctx, budget)
    local s = Sweep.settings
    local done = 0
    for _, row in ipairs(rows) do
        if done >= budget then break end
        if row.squad ~= nil and row.why == nil and not row.removed and Sweep.holdOf(row, s.staleHours) == nil
                and Sweep.remove(row, "dead_crew", ctx) then
            done = done + 1
        end
    end
    return done
end

function Sweep.scan(now)
    local s = Sweep.settings
    local players = Sweep.use("players") or {}
    if #players == 0 then return 0 end
    local ctx = { players = players, hours = tonumber(Sweep.use("hours")) or 0, owner = Sweep.use("owner"), bases = Sweep.use("bases") or {} }
    ctx.off = Sweep.offMode()
    local rows = Sweep.collect(ctx)
    local m = Sweep.metrics
    m.scans = m.scans + 1
    m.seen = #rows
    local protectedBy, heldBy = {}, {}
    local free, protected, held = 0, 0, 0
    for _, row in ipairs(rows) do
        if row.why ~= nil then
            protected = protected + 1
            Sweep.count(protectedBy, row.why)
        else
            free = free + 1
            local hold = Sweep.holdOf(row, s.staleHours)
            if hold ~= nil then
                held = held + 1
                Sweep.count(heldBy, hold)
            end
        end
    end
    m.free, m.protected, m.held = free, protected, held
    Sweep.protectedBy, Sweep.heldBy = protectedBy, heldBy
    local done = 0
    if Sweep.on("carsweep_stale") then
        for _, row in ipairs(rows) do
            if done >= s.perTick then break end
            if row.why == nil and Sweep.holdOf(row, s.staleHours) == nil and Sweep.remove(row, "stale", ctx) then done = done + 1 end
        end
    end
    if Sweep.on("auditfix_dead_crew_pass") and not Sweep.on("carsweep_stale") and done < s.perTick then
        done = done + Sweep.deadCrewPass(rows, ctx, s.perTick - done)
    end
    if Sweep.on("carsweep_cap") and done < s.perTick then done = done + Sweep.capPass(rows, ctx, s.perTick - done) end
    if ctx.off ~= nil and done < s.perTick then done = done + Sweep.offPass(rows, ctx, s.perTick - done) end
    for index = #rows, 1, -1 do rows[index] = nil end
    return done
end

function Sweep.summary(now)
    if now < Sweep.nextSummaryMs then return end
    Sweep.nextSummaryMs = now + Sweep.settings.summaryMs
    local m = Sweep.metrics
    local mark = m.swept .. "/" .. m.capped .. "/" .. m.squads .. "/" .. m.released .. "/" .. m.refused
    if mark == Sweep.summaryMark then return end
    Sweep.summaryMark = mark
    Sweep.log("summary " .. Sweep.qaText())
end

function Sweep.tick()
    if not Sweep.serverSide() then return 0 end
    local now = tonumber(Sweep.use("now")) or 0
    if now < Sweep.nextTickMs then return 0 end
    Sweep.nextTickMs = now + Sweep.settings.tickMs
    if not Sweep.active() and Sweep.offMode() == nil then return 0 end
    local ok, done = pcall(Sweep.scan, now)
    if not ok then
        Sweep.metrics.errors = Sweep.metrics.errors + 1
        for index = #Sweep.rows, 1, -1 do Sweep.rows[index] = nil end
        Sweep.log("scan error " .. tostring(done))
        done = 0
    end
    Sweep.summary(now)
    return done
end

function Sweep.onEnter(character)
    if not Sweep.serverSide() or not Sweep.on("carsweep_touch_flag") then return end
    if character == nil or type(instanceof) ~= "function" or not instanceof(character, "IsoPlayer") then return end
    local car = type(character.getVehicle) == "function" and character:getVehicle() or nil
    if car == nil or type(car.getModData) ~= "function" then return end
    local data = car:getModData()
    if data.ProjectALifePlayerTouched ~= true then
        data.ProjectALifePlayerTouched = true
        Sweep.metrics.flagged = Sweep.metrics.flagged + 1
    end
end

Sweep.keep = { loadTiles = 8, cacheMs = 1000, itemsCap = 400, at = -1, boxes = {} }

Sweep.off = { tiles = 60, why = { origin = true, squad = true, camp = true, crew_near = true, ride_off = true } }
Sweep.metrics.retired = 0

function Sweep.carsOff()
    return Sweep.offMode() == "cars"
end

function Sweep.offMode()
    if not Sweep.on("vehoff_cleanup_all") then return nil end
    local options = ProjectALife.Options
    if options == nil then return nil end
    if type(options.carsEnabled) == "function" and options.carsEnabled() == false then return "cars" end
    if type(options.carTrafficOff) == "function" and options.carTrafficOff() == true then return "traffic" end
    return nil
end

function Sweep.trafficOwned(data)
    local tag = data.ProjectALifeCarOffline
    if type(tag) ~= "table" or tag.squad == nil then return false end
    local ledger = Sweep.use("ledger")
    local q = ledger ~= nil and type(ledger.peek) == "function" and ledger.peek(tag.squad) or nil
    if q == nil then return data.ProjectALifeVehicleArrival == nil end
    return type(q.cs) == "table"
end

function Sweep.offHold(why, x, y, data, ctx)
    if why == "base" or why == "outpost" then return why end
    if data.ProjectALifeAircraft ~= nil or data.ProjectALifeWreck == true then return "aircraft" end
    if Sweep.inBase(x, y, ctx.bases) then return "base" end
    if data.ProjectALifeOutpostVehicleSite ~= nil or data.ProjectALifeSiteId ~= nil then return "outpost" end
    return nil
end

function Sweep.offAllowed(row, mode)
    if row.removed or row.dist < Sweep.off.tiles or row.seen then return false end
    if row.hold ~= nil then return false end
    if row.why ~= nil and Sweep.off.why[row.why] ~= true then return false end
    if mode == "cars" then return true end
    return row.kind == "traffic" and Sweep.trafficOwned(row.data)
end

function Sweep.offPass(rows, ctx, budget)
    local done = 0
    local why = "traffic_off"
    if ctx.off == "cars" then why = "cars_off" end
    for _, row in ipairs(rows) do
        if done >= budget then break end
        if Sweep.offAllowed(row, ctx.off) then
            if row.kind == "camp" and row.why == "camp" then row.offCamp = row.data.ProjectALifeCars2Car end
            if Sweep.remove(row, why, ctx) then
                done = done + 1
                Sweep.metrics.retired = Sweep.metrics.retired + 1
            end
            row.offCamp = nil
        end
    end
    return done
end

function Sweep.offRemove(row)
    if row.offCamp ~= nil then
        local dropped = Sweep.use("dropCamp", row.car, row.offCamp)
        if dropped ~= nil then return dropped end
    end
    return Sweep.use("removeCar", row.car)
end

function Sweep.defaults.dropCamp(car, tag)
    local camps = ProjectALife.Cars2Server
    if camps == nil or type(camps.offDrop) ~= "function" then return nil end
    return camps.offDrop(car, tag)
end

function Sweep.crewKept(spec)
    return Sweep.on("relfix_crew_dead_only") and Sweep.use("crewState", spec) ~= "dead"
end

function Sweep.nearAny(players, x, y)
    local reach = Sweep.keep.loadTiles
    for _, p in ipairs(players) do
        if math.abs(p.x - x) <= reach and math.abs(p.y - y) <= reach then return true end
    end
    return false
end

function Sweep.nearPlayer(car)
    local players = Sweep.use("players")
    if type(players) ~= "table" or type(car.getX) ~= "function" then return false end
    return Sweep.nearAny(players, car:getX(), car:getY())
end

-- containers a carried key can sit in: each main inventory (the engine searches key rings, not bags) and each bag in it
function Sweep.keyBoxes()
    local keep = Sweep.keep
    local now = tonumber(Sweep.use("now")) or 0
    if keep.at >= 0 and now >= keep.at and now - keep.at < keep.cacheMs then return keep.boxes end
    local boxes = keep.boxes
    for index = #boxes, 1, -1 do boxes[index] = nil end
    local players = Sweep.use("players")
    if type(players) == "table" then
        for _, p in ipairs(players) do Sweep.addBoxes(boxes, p.player) end
    end
    keep.at = now
    return boxes
end

function Sweep.addBoxes(boxes, player)
    if player == nil or type(player.getInventory) ~= "function" then return end
    local inventory = player:getInventory()
    if inventory == nil then return end
    boxes[#boxes + 1] = inventory
    if type(inventory.getItems) ~= "function" or type(instanceof) ~= "function" then return end
    local items = inventory:getItems()
    if items == nil then return end
    for index = 0, math.min(items:size(), Sweep.keep.itemsCap) - 1 do
        local item = items:get(index)
        if item ~= nil and instanceof(item, "InventoryContainer") and type(item.getInventory) == "function" then
            local inner = item:getInventory()
            if inner ~= nil then boxes[#boxes + 1] = inner end
        end
    end
end

function Sweep.keyHeld(car)
    if car == nil or type(car.getKeyId) ~= "function" then return false end
    local keyId = car:getKeyId()
    if type(keyId) ~= "number" or keyId < 0 then return false end
    for _, box in ipairs(Sweep.keyBoxes()) do
        if box:haveThisKeyId(keyId) ~= nil then return true end
    end
    return false
end

-- items in every part container, and whether a door, hood or trunk stands open
function Sweep.loadOf(car)
    local count, open = 0, false
    if type(car.getPartCount) ~= "function" then return count, open end
    for index = 0, car:getPartCount() - 1 do
        local part = car:getPartByIndex(index)
        if part ~= nil then
            local box = type(part.getItemContainer) == "function" and part:getItemContainer() or nil
            if box ~= nil then count = count + box:getItems():size() end
            if not open and type(part.getDoor) == "function" then
                local door = part:getDoor()
                if door ~= nil and door:isOpen() == true then open = true end
            end
        end
    end
    return count, open
end

function Sweep.loadBase(data)
    local s = data.ProjectALifeSweep
    return type(s) == "table" and tonumber(s.items) == nil
end

-- the baseline is the lowest item count seen since the stamp; an open door counts only with a player within loadTiles
function Sweep.loadWhy(car, data, near)
    local s = data.ProjectALifeSweep
    if type(s) ~= "table" then return nil end
    local count, open = Sweep.loadOf(car)
    local base = tonumber(s.items)
    if base == nil or count < base then
        s.items = count
    elseif count > base then
        return "contents"
    end
    -- NPC looters leave trunks and hoods open; a player who opens one already sets entered
    if Sweep.on("auditfix_car_door_npc") then return nil end
    if open and (near == true or (near == nil and Sweep.nearPlayer(car))) then return "door_open" end
    return nil
end

function Sweep.playerWhy(car, data, near)
    if Sweep.on("relfix_car_key_held") and Sweep.keyHeld(car) then return "key_held" end
    if Sweep.on("relfix_car_contents") and (near ~= false or Sweep.loadBase(data)) then return Sweep.loadWhy(car, data, near) end
    return nil
end

-- the one refusal every remover asks (sweep, offline release, orphan, rollback, Cars2, Cars4): a car a player used stays
function Sweep.keepWhy(car, quiet)
    if car == nil or not Sweep.on("relfix_car_keep_shared") then return nil end
    local data = Sweep.dataOf(car)
    if data == nil then return nil end
    local id = nil
    if type(car.getId) == "function" then id = car:getId() end
    local why = Sweep.touchedWhy(car, data, id, nil)
    if why == nil then return nil end
    Sweep.markTouched(data, why)
    if quiet == true then return why end
    Sweep.metrics.kept = Sweep.metrics.kept + 1
    Sweep.count(Sweep.keptBy, why)
    return why
end

function Sweep.keptText()
    if not Sweep.on("relfix_car_keep_shared") then return "" end
    return " kept=" .. Sweep.metrics.kept .. " (" .. Sweep.textOf(Sweep.keptBy, Sweep.reasons) .. ")"
end

-- older cleanups (Cars4 rides, Cars2 camp cars) ask this before removing a car: a car a player used is handed over instead
function Sweep.keepForPlayer(car, tagKey)
    if car == nil or not Sweep.on("carsweep_protect_owned") then return false end
    local data = Sweep.dataOf(car)
    if data == nil then return false end
    local id
    pcall(function() id = car:getId() end)
    local why = Sweep.touchedWhy(car, data, id)
    if why == nil then return false end
    Sweep.markTouched(data, why)
    if tagKey ~= nil then data[tagKey] = nil end
    Sweep.metrics.released = Sweep.metrics.released + 1
    Sweep.log("kept car=" .. tostring(id) .. " for the player (" .. why .. "), released from " .. tostring(tagKey))
    return true
end

function Sweep.textOf(map, keys)
    local parts = {}
    for _, key in ipairs(keys) do
        if (map[key] or 0) > 0 then parts[#parts + 1] = key .. "=" .. map[key] end
    end
    if #parts == 0 then return "none" end
    return table.concat(parts, ",")
end

function Sweep.qaText()
    local m = Sweep.metrics
    local function flag(name) if Sweep.on(name) then return "on" end return "off" end
    local side = "server"
    if not Sweep.serverSide() then side = "client_idle" elseif not (type(isServer) == "function" and isServer() == true) then side = "host" end
    return "side=" .. side .. " rows=" .. flag("carsweep_stale") .. "/" .. flag("carsweep_cap") .. "/" .. flag("carsweep_touch_flag") .. "/"
        .. flag("carsweep_protect_owned") .. "/" .. flag("carsweep_dead_crew") .. "/" .. flag("carsweep_ride_collect")
        .. " scans=" .. m.scans .. " cars=" .. m.seen .. " free=" .. m.free .. " swept=" .. m.swept .. " capped=" .. m.capped
        .. " squads=" .. m.squads .. " protected=" .. m.protected .. " (" .. Sweep.textOf(Sweep.protectedBy, Sweep.reasons) .. ")"
        .. " held=" .. m.held .. " (" .. Sweep.textOf(Sweep.heldBy, Sweep.holds) .. ")"
        .. " flagged=" .. m.flagged .. " released=" .. m.released .. " refused=" .. m.refused .. " overflow=" .. m.overflow
        .. " errors=" .. m.errors .. " last=" .. tostring(Sweep.last)
        .. Sweep.keptText()
end

if ProjectALife.Handlers ~= nil then
    ProjectALife.Handlers.add("OnTick", "ALifeCarSweepServer", Sweep.tick, { safe = true })
elseif Events ~= nil and Events.OnTick ~= nil then
    Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:ALifeCarSweepServer", Sweep.tick) or Sweep.tick)
end
if Events ~= nil and Events.OnEnterVehicle ~= nil then
    Events.OnEnterVehicle.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnEnterVehicle:CarSweep.onEnter", Sweep.onEnter) or Sweep.onEnter)
end

return Sweep
