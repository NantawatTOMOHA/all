require "ProjectALife/Driving/ALifeCarAction"
require "ProjectALife/Driving/ALifeCarActionServer"

ProjectALife = ProjectALife or {}

local Car = ProjectALife.CarAction

local Pull = {
    adapters = {},
    defaults = {},
    settings = {
        slotGap = 3.2,
        slotSpread = 1.7,
        coverTiles = 1.8,
        walkTimeoutMs = 9000,
        objectiveMs = 300000,
        bailTiles = 14,
        hurtPoints = 4,
        stoppedMs = 2500,
        stoppedKmh = 2.5,
        movedKmh = 8,
    },
    metrics = { arrived = 0, covered = 0, outcomes = 0, byOutcome = {} },
}
ProjectALife.CarPullUpServer = Pull

function Pull.use(name)
    local adapter = Pull.adapters[name]
    if type(adapter) == "function" then return adapter end
    return Pull.defaults[name]
end

function Pull.reset()
    Pull.adapters = {}
    Pull.metrics = { arrived = 0, covered = 0, outcomes = 0, byOutcome = {} }
end

function Pull.defaults.server()
    return ProjectALife.CarActionServer
end

function Pull.defaults.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Pull.defaults.log(line)
    print("[ALIFE-CAR] " .. tostring(line))
end

function Pull.defaults.move(actor, shell, target)
    local movement = ProjectALife.Movement
    if movement == nil or type(movement.begin) ~= "function" then return nil, "movement_unavailable" end
    return movement.begin(actor, shell, target, { pace = "run", tolerance = 1.0, timeoutMs = Pull.settings.walkTimeoutMs,
        entranceClaim = false, doorsOnly = false })
end

function Pull.defaults.standable(x, y, z)
    if type(getCell) ~= "function" then return true end
    local ok, square = pcall(function() return getCell():getGridSquare(math.floor(x), math.floor(y), z or 0) end)
    return not ok or square ~= nil
end

function Pull.defaults.verdict(actor, shells, player, now)
    local facts = { warningOn = true, playerDangerous = false, robberyBloc = false, robberyReady = false }
    local warning, robbery = ProjectALife.ModuleWarning, ProjectALife.ModuleRobbery
    if warning ~= nil and type(warning.kosFor) == "function" then
        local ok, kos = pcall(warning.kosFor, actor, player)
        if ok and kos == true then facts.warningOn = false end
    end
    if robbery ~= nil and type(robbery.playerDangerous) == "function" then
        local ok, dangerous = pcall(robbery.playerDangerous, player, nil, now)
        if ok and dangerous == true then facts.playerDangerous = true end
    end
    if robbery ~= nil and type(robbery.eligible) == "function" and warning ~= nil and type(warning.playerKey) == "function" then
        local members = {}
        for _, entry in ipairs(shells) do members[#members + 1] = { record = entry.actor, shell = entry.shell } end
        local ok, eligible = pcall(robbery.eligible, { members = members }, player, warning.playerKey(player), now)
        if ok and eligible == true then facts.robberyBloc, facts.robberyReady = true, true end
    end
    return facts
end

function Pull.defaults.objective(crew, target, untilMs)
    local registry = ProjectALife.ActorRegistry
    if registry == nil then return 0 end
    local sent = 0
    for _, spec in ipairs(crew) do
        local actor = registry.read(spec.uid)
        if actor ~= nil and actor.lifecycle ~= "dead" then
            registry.updateTransient(actor.uid, actor.revision, function(record)
                record.memory.arrivalObjective = { x = target.x, y = target.y, z = target.z or 0, untilMs = untilMs }
            end)
            sent = sent + 1
        end
    end
    return sent
end

function Pull.log(line)
    Pull.use("log")(line)
end

function Pull.defaults.hurt(car, record)
    local damage = ProjectALife.CarDamage
    if damage == nil or type(damage.read) ~= "function" then return 0 end
    local ok, snapshot = pcall(damage.read, car)
    if not ok or snapshot == nil then return 0 end
    local total = damage.total(snapshot)
    if record.hurtBase == nil then record.hurtBase = total end
    return record.hurtBase - total
end

function Pull.defaults.bail(record, why, now)
    local server = Pull.use("server")()
    local session = server ~= nil and server.session(record) or nil
    local blockade = ProjectALife.DrivingBlockade
    if session == nil or blockade == nil or type(blockade.dismount) ~= "function" then return false end
    return blockade.dismount(session, "pullup_" .. tostring(why), "pull_up", now) == true
end

function Pull.bailReason(record, car, now)
    local server = Pull.use("server")()
    local settings = Pull.settings
    local speed = server.speedKmh(car)
    if speed >= settings.movedKmh then record.movedAtMs = now end
    if ProjectALife.Driveby2 ~= nil then
        local down = ProjectALife.Driveby2.pullReason(record, server, car)
        if down ~= nil then return down end
    end
    if Pull.use("hurt")(car, record) >= settings.hurtPoints then return "shot" end
    local cx, cy = server.xy(car)
    local tx, ty = server.targetPoint(record)
    local gap = (cx ~= nil and tx ~= nil) and math.sqrt((cx - tx) ^ 2 + (cy - ty) ^ 2) or nil
    if gap ~= nil and gap <= settings.bailTiles and server.refreshScope(record, now) == true then return "close" end
    if speed < settings.stoppedKmh and record.movedAtMs ~= nil and gap ~= nil and gap <= 60 then
        record.stillSinceMs = record.stillSinceMs or now
        if now - record.stillSinceMs >= settings.stoppedMs then return "stopped" end
    else
        record.stillSinceMs = nil
    end
    return nil
end

function Pull.watch(record, car)
    if record.arrived == true or record.bailed == true then return end
    local now = Pull.use("now")()
    local why = Pull.bailReason(record, car, now)
    if why == nil then return end
    if Pull.use("bail")(record, why, now) then
        record.bailed = true
        Pull.metrics.bailed = (Pull.metrics.bailed or 0) + 1
        Pull.log("pull-up bail: car=" .. tostring(record.vehicleId) .. " why=" .. tostring(why) .. " crew gets out")
    end
end

function Pull.slots(cx, cy, tx, ty, count)
    local out = {}
    if count == nil or count < 1 then return out end
    local dx, dy = cx - tx, cy - ty
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.5 then dx, dy, length = 1, 0, 1 end
    local ux, uy = dx / length, dy / length
    local px, py = -uy, ux
    for index = 1, count do
        local lateral = (index - (count + 1) / 2) * Pull.settings.slotSpread
        out[index] = { x = cx + ux * Pull.settings.slotGap + px * lateral, y = cy + uy * Pull.settings.slotGap + py * lateral }
    end
    return out
end

function Pull.arrived(vehicleId, car, crew)
    local server = Pull.use("server")()
    local record = server ~= nil and server.records[vehicleId] or nil
    if record == nil or record.kind ~= "pull_up" or record.phase == "done" then return false end
    record.arrived = true
    record.crewSpecs = crew
    Pull.metrics.arrived = Pull.metrics.arrived + 1
    Pull.log("pull-up arrived: car=" .. tostring(vehicleId) .. " crew=" .. tostring(#crew))
    return true
end

function Pull.members(record)
    local server = Pull.use("server")()
    local out = {}
    for _, spec in ipairs(record.crewSpecs or server.crewOf(record)) do
        local shell = server.shellFor(spec.uid, spec.generation)
        local dead = shell == nil
        if shell ~= nil then pcall(function() dead = shell:isDead() == true end) end
        if not dead then out[#out + 1] = { spec = spec, shell = shell, actor = server.actorFor(spec.uid) } end
    end
    return out
end

function Pull.assign(record, car, members)
    local server = Pull.use("server")()
    local cx, cy = server.xy(car)
    local tx, ty = server.targetPoint(record)
    local legacy = Pull.slots(cx, cy, tx, ty, #members)
    local slots, shape = legacy, "behind_player"
    local cover = ProjectALife.CarCover
    if cover ~= nil and tx ~= nil and type(server.hull) == "function" and server.flag("hullCover", true) then
        local hull = server.hull(car)
        local list = hull ~= nil and cover.slots(hull, { x = tx, y = ty }, #members) or {}
        if #list == #members and #list > 0 then
            slots, shape = list, cover.describe(hull, { x = tx, y = ty })
        end
    end
    local z = select(3, server.xy(car)) or 0
    local plan, kinds = {}, {}
    for index, member in ipairs(members) do
        local slot = slots[index]
        local kind = slot ~= nil and tostring(slot.kind or "behind") or "none"
        if slot ~= nil and not Pull.use("standable")(slot.x, slot.y, z) then
            slot, kind = legacy[index], "legacy"
            if slot ~= nil and not Pull.use("standable")(slot.x, slot.y, z) then slot, kind = nil, "none" end
        end
        plan[index] = { uid = member.spec.uid, generation = member.spec.generation, slot = slot, z = z }
        kinds[#kinds + 1] = kind
    end
    Pull.log("pull-up cover: car=" .. tostring(record.vehicleId) .. " shape=" .. shape .. " slots=" .. table.concat(kinds, ","))
    return plan
end

function Pull.cover(record, car, facts)
    local server = Pull.use("server")()
    local members = Pull.members(record)
    if record.cover == nil then record.cover = Pull.assign(record, car, members) end
    local covered = true
    for _, entry in ipairs(record.cover) do
        local member
        for _, candidate in ipairs(members) do
            if candidate.spec.uid == entry.uid then member = candidate end
        end
        if member ~= nil and entry.slot ~= nil then
            if not entry.begun then
                entry.begun = true
                local handle, why = Pull.use("move")(member.actor, member.shell,
                    { x = entry.slot.x, y = entry.slot.y, z = entry.z })
                if handle == nil then entry.slot = nil Pull.log("pull-up cover refused: " .. tostring(why)) end
            end
            if entry.slot ~= nil then
                local x, y = server.xy(member.shell)
                local gap = x ~= nil and math.sqrt((x - entry.slot.x) ^ 2 + (y - entry.slot.y) ^ 2) or 0
                if gap > Pull.settings.coverTiles then covered = false end
            end
        end
    end
    facts.inCover = covered
    local leader = members[1]
    local player = record.target ~= nil and record.target.player or nil
    if leader ~= nil and leader.actor ~= nil and player ~= nil then
        local verdict = Pull.use("verdict")(leader.actor, members, player, Pull.use("now")())
        for key, value in pairs(verdict) do facts[key] = value end
    end
end

function Pull.execute(record)
    local server = Pull.use("server")()
    local outcome = record.outcome or "talk"
    Pull.metrics.outcomes = Pull.metrics.outcomes + 1
    Pull.metrics.byOutcome[outcome] = (Pull.metrics.byOutcome[outcome] or 0) + 1
    if outcome ~= "combat" then
        local x, y, z = server.targetPoint(record)
        if x ~= nil then
            local sent = Pull.use("objective")(record.crewSpecs or server.crewOf(record), { x = x, y = y, z = z },
                Pull.use("now")() + Pull.settings.objectiveMs)
            Pull.log("pull-up outcome " .. outcome .. ": " .. tostring(sent) .. " man(en) walk to the target")
            return
        end
    end
    Pull.log("pull-up outcome " .. outcome .. ": crew left to its own decisions")
end

function Pull.facts(record, car)
    local server = Pull.use("server")()
    local facts = {}
    if car == nil then
        facts.abort = true
        return facts
    end
    local now = Pull.use("now")()
    if record.arrived ~= true then
        Pull.watch(record, car)
        Car.stamp(record, "phaseUntilMs", now, Car.phaseMs("pull_up", record.phase))
        return facts
    end
    facts.stopped = true
    facts.parked = true
    facts.allOut = server.seatedCount(record, car) == 0
    if record.phase == "cover" then Pull.cover(record, car, facts) end
    if record.phase == "outcome" then
        if not record.executed then
            record.executed = true
            Pull.execute(record)
        end
        facts.outcomeDone = true
    end
    return facts
end

function Pull.after(record, reason)
    local server = Pull.use("server")()
    if record.arrived == true then Pull.metrics.covered = Pull.metrics.covered + 1 end
    Pull.log("pull-up done: car=" .. tostring(record.vehicleId) .. " reason=" .. tostring(reason))
    if record.adopted == true then server.finish(record, reason) end
end

return Pull
