require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Behaviours/ALifeModuleBreach"
require "ProjectALife/Companions/ALifeCompanions"

ProjectALife = ProjectALife or {}

local Cqb = {
    settings = { beatMs = 300, teamRadius = 40, maxMs = 240000, sweepMinMs = 1500, approachReach = 2.5, hopTimeoutMs = 12000, floorAttempts = 3, stairGapMs = 1400,
        faceReach = 1.2, adoptMs = 2000, refusalsBeforeApproach = 2, poseHoldMs = 1500 },
    sessions = {},
    orphans = {},
    lastBeat = 0,
    metrics = { started = 0, refused = 0, held = 0, finished = 0, failed = 0, rooms = 0, floors = 0, calls = 0, migrated = 0,
        autoStarted = 0, autoReleased = 0, presetUsed = 0, ownerDoor = 0 },
    auto = { gapMs = 600, holdMs = 5000, sneakHoldMs = 2500, moveEps = 0.6, reach = 2, leaveTiles = 8, teamTiles = 25,
        idleMs = 3000, suppressMs = 45000, seen = {}, idle = {}, suppress = {}, lastMs = 0 },
}
ProjectALife.CompanionCqb = Cqb

Cqb.NEAR = { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 },
    { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } }

Cqb.STAMPS = { "ProjectALifeStackX", "ProjectALifeStackY", "ProjectALifeStackZ", "ProjectALifeStackSlot",
    "ProjectALifeStackUntilMs", "ProjectALifeStackGoAtMs", "ProjectALifeStackEntry", "ProjectALifeFanX",
    "ProjectALifeFanY", "ProjectALifeFanZ", "ProjectALifeHoldFireUntilMs" }

function Cqb.breach()
    return ProjectALife.ModuleBreach
end

function Cqb.registry()
    return ProjectALife.ActorRegistry
end

function Cqb.companions()
    return ProjectALife.Companions
end

function Cqb.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Cqb.distance(ax, ay, bx, by)
    local dx, dy = (tonumber(ax) or 0) - (tonumber(bx) or 0), (tonumber(ay) or 0) - (tonumber(by) or 0)
    return math.sqrt(dx * dx + dy * dy)
end

function Cqb.squareAt(x, y, z)
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    return cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0))
end

function Cqb.rowOn(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function Cqb.fixOn()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled("companionfix_stack") == true
end

Cqb.SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

function Cqb.doorNear(point, building, radius)
    local cell = type(getCell) == "function" and getCell() or nil
    if cell == nil or type(point) ~= "table" then return nil, nil end
    local z = math.floor(tonumber(point.z) or 0)
    local cx, cy = math.floor(point.x), math.floor(point.y)
    local best, bestD, bestBuilding
    for dx = -radius, radius do
        for dy = -radius, radius do
            local ox, oy = cx + dx, cy + dy
            local outside = cell:getGridSquare(ox, oy, z)
            if outside ~= nil and outside:getBuilding() == nil then
                for _, side in ipairs(Cqb.SIDES) do
                    local inside = cell:getGridSquare(ox + side[1], oy + side[2], z)
                    local found = inside ~= nil and inside:getBuilding() or nil
                    if found ~= nil and (building == nil or found == building) and outside:getDoorTo(inside) ~= nil then
                        local d = Cqb.distance(point.x, point.y, ox + 0.5, oy + 0.5)
                        if bestD == nil or d < bestD then
                            best = { key = ox .. "," .. oy .. "," .. z, ox = ox + 0.5, oy = oy + 0.5, oz = z,
                                ix = ox + side[1] + 0.5, iy = oy + side[2] + 0.5, cost = 0 }
                            bestD, bestBuilding = d, found
                        end
                    end
                end
            end
        end
    end
    return best, bestBuilding
end

function Cqb.locate(point, now, owner)
    local building = nil
    for _, step in ipairs(Cqb.NEAR) do
        local square = Cqb.squareAt(point.x + step[1], point.y + step[2], point.z)
        local found = square ~= nil and square:getBuilding() or nil
        if found ~= nil then building = found break end
    end
    local fix = Cqb.fixOn()
    if building == nil and not fix then return nil, "no_building", nil end
    local door = nil
    if building ~= nil then door = Cqb.breach().findDoor(building, point.x, point.y, point.z, nil, now) end
    if fix and door == nil and building ~= nil then door = Cqb.doorNear(point, building, 2) end
    if fix and door == nil and owner ~= nil then
        local ok, found, other = pcall(function()
            local spot = { x = owner:getX(), y = owner:getY(), z = owner:getZ() }
            return Cqb.doorNear(spot, nil, Cqb.auto.reach + 1)
        end)
        if ok and found ~= nil then
            door, building = found, other
            door.ownerFallback = true
        end
    end
    if door == nil then return nil, building == nil and "no_building" or "no_door", building end
    return door, nil, building
end

function Cqb.persist(uid, machine)
    local registry = Cqb.registry()
    local current = registry ~= nil and registry.read(uid) or nil
    if current == nil then return false end
    local updated = registry.updateTransient(current.uid, current.revision, function(record)
        record.memory = record.memory or {}
        record.memory.breach = machine
    end)
    return updated ~= nil
end

function Cqb.machineOf(uid)
    local registry = Cqb.registry()
    local record = registry ~= nil and registry.read(uid) or nil
    local machine = record ~= nil and type(record.memory) == "table" and record.memory.breach or nil
    if type(machine) ~= "table" then return nil, record end
    return machine, record
end

function Cqb.readRecord(registry, uid)
    local lab = ProjectALife.Experiments
    if type(registry.peek) == "function" and lab ~= nil and lab.enabled("audfix_a15_peek") == true then return registry.peek(uid) end
    return registry.read(uid)
end

function Cqb.team(session)
    local C = Cqb.companions()
    local registry = Cqb.registry()
    local out = {}
    local door = session.door
    for _, uid in ipairs(C.roster(session.key)) do
        local record = Cqb.readRecord(registry, uid)
        local entry = C.entry(record)
        local state = entry ~= nil and entry.state or nil
        if type(state) == "table" and type(state.cqb) == "table" and state.cqb.ms == session.ms then
            local shell = C.shellOf(uid)
            if shell ~= nil and Cqb.distance(shell:getX(), shell:getY(), door.ox, door.oy) <= Cqb.settings.teamRadius
                    and math.abs(shell:getZ() - (tonumber(door.oz) or 0)) <= (session.phase == "sweep" and 8 or 1.5) then
                out[#out + 1] = { uid = uid, shell = shell }
            end
        end
    end
    return out
end

function Cqb.pickLead(session, team)
    for _, member in ipairs(team) do
        if member.uid == session.leadUid then return member, false end
    end
    local best, bestD
    for _, member in ipairs(team) do
        local d = Cqb.distance(member.shell:getX(), member.shell:getY(), session.door.ox, session.door.oy)
        if bestD == nil or d < bestD or (d == bestD and member.uid < best.uid) then best, bestD = member, d end
    end
    return best, true
end

function Cqb.migrate(session, oldUid, lead)
    local machine = Cqb.machineOf(oldUid)
    if type(machine) == "table" and machine.state ~= "none" and machine.state ~= "done" and Cqb.persist(lead.uid, machine) then
        Cqb.metrics.migrated = Cqb.metrics.migrated + 1
        return true
    end
    session.armed = false
    return false
end

function Cqb.arm(session, lead, now)
    local skip = {}
    local entrances = ProjectALife.Entrances
    if entrances ~= nil and type(entrances.openings) == "function" and session.building ~= nil then
        local ok, list = pcall(entrances.openings, session.building, session.door.ox, session.door.oy, session.door.oz)
        if ok and type(list) == "table" then
            for _, opening in ipairs(list) do
                if opening.key ~= session.door.key then skip[opening.key] = now + 3600000 end
            end
        end
    end
    local preset = nil
    if Cqb.fixOn() then
        preset = session.door
        Cqb.metrics.presetUsed = Cqb.metrics.presetUsed + 1
    end
    session.armed = Cqb.persist(lead.uid, { state = "detect", proposedAtMs = now, targetX = session.door.ix,
        targetY = session.door.iy, targetZ = session.door.oz, attempts = 0, doorRetryAt = skip, presetDoor = preset })
    return session.armed
end

function Cqb.ready(machine, team)
    local tolerance = tonumber(Cqb.breach().settings.stackTolerance) or 0.8
    if type(machine.slots) ~= "table" then return false end
    local lined, count = {}, 0
    for _, uid in ipairs(machine.order or {}) do lined[uid] = true end
    for _, member in ipairs(team) do
        if lined[member.uid] == true then
            local slot = machine.slots[member.uid]
            if slot == nil then return false end
            local gap = Cqb.distance(member.shell:getX(), member.shell:getY(), slot.x, slot.y)
            if gap > tolerance then
                local reach = tonumber(Cqb.breach().settings.settleReach) or tolerance
                if not (slot.readyAtMs ~= nil and gap <= reach and Cqb.rowOn("doorstack_settle")) then return false end
            end
            count = count + 1
        end
    end
    return count > 0
end

function Cqb.unpose(shell, data)
    if data.ProjectALifeCqbPoseUntilMs == nil then return false end
    data.ProjectALifeCqbPoseUntilMs = nil
    if data.ProjectALifeCqbAimX ~= nil then
        if data.ProjectALifeAimAtX == data.ProjectALifeCqbAimX and data.ProjectALifeAimAtY == data.ProjectALifeCqbAimY then
            data.ProjectALifeAimAtX, data.ProjectALifeAimAtY = nil, nil
        end
        data.ProjectALifeCqbAimX, data.ProjectALifeCqbAimY = nil, nil
    end
    local animations = ProjectALife.Animations
    if data.ProjectALifeCqbCarry == true then
        data.ProjectALifeCqbCarry = nil
        if animations ~= nil and type(animations.setReadyCarry) == "function" then pcall(animations.setReadyCarry, shell, false) end
    end
    local governor = ProjectALife.PoseGovernor
    if governor ~= nil and type(governor.release) == "function" then pcall(governor.release, shell) end
    return true
end

function Cqb.clearStamps(members)
    for _, member in ipairs(members or {}) do
        pcall(function()
            local data = member.shell:getModData()
            for _, key in ipairs(Cqb.STAMPS) do data[key] = nil end
            Cqb.unpose(member.shell, data)
        end)
    end
end

function Cqb.pose(shell, now, aimX, aimY)
    if shell == nil or not Cqb.rowOn("doorstack_aim") then return false end
    local data = nil
    pcall(function() data = shell:getModData() end)
    if type(data) ~= "table" then return false end
    local class = data.ProjectALifeWeaponClass
    if class ~= "rifle" and class ~= "handgun" then return false end
    local barred = false
    pcall(function()
        local weapons = ProjectALife.Weapons
        if weapons ~= nil and type(weapons.litHandBars) == "function" and type(weapons.current) == "function" then
            barred = weapons.litHandBars(shell, weapons.current(shell)) == true
        end
    end)
    if barred then return false end
    local animations = ProjectALife.Animations
    if animations ~= nil and type(animations.setReadyCarry) == "function" and data.ProjectALifeReadyCarry ~= true then
        pcall(animations.setReadyCarry, shell, true)
        data.ProjectALifeCqbCarry = true
    end
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.setAimWalk) == "function" then pcall(combat.setAimWalk, shell, true, "cqb") end
    data.ProjectALifeCqbPoseUntilMs = now + Cqb.settings.poseHoldMs
    if aimX == nil and data.ProjectALifeCqbAimX ~= nil then
        if data.ProjectALifeAimAtX == data.ProjectALifeCqbAimX and data.ProjectALifeAimAtY == data.ProjectALifeCqbAimY then
            data.ProjectALifeAimAtX, data.ProjectALifeAimAtY = nil, nil
        end
        data.ProjectALifeCqbAimX, data.ProjectALifeCqbAimY = nil, nil
    end
    if aimX ~= nil and aimY ~= nil then
        data.ProjectALifeAimAtX, data.ProjectALifeAimAtY = aimX, aimY
        data.ProjectALifeCqbAimX, data.ProjectALifeCqbAimY = aimX, aimY
    end
    return true
end

function Cqb.failKind(session)
    if not Cqb.rowOn("doorstack_bark") then return "cant_stack" end
    local why = session.failWhy
    if why == "locked" or why == "stuck" then return "door_stuck" end
    if why == "no_door" then return "no_door" end
    return "cant_stack"
end

function Cqb.roomName(shell, key)
    local name = nil
    pcall(function()
        local building = shell:getCurrentSquare():getBuilding()
        local rooms = building:getDef():getRooms()
        for index = 0, rooms:size() - 1 do
            local room = rooms:get(index)
            if tostring(room:getID()) == tostring(key) then name = room:getName() return end
        end
    end)
    return name
end

function Cqb.callout(session, member, kind, room)
    local C = Cqb.companions()
    local text = C.rules().callText(kind, room)
    Cqb.metrics.calls = Cqb.metrics.calls + 1
    if member ~= nil and member.shell ~= nil then
        local speech = ProjectALife.Speech
        if speech ~= nil and type(speech.sayLine) == "function" then pcall(speech.sayLine, member.shell, text, "directed") end
    end
    local player = C.playerByKey(session.key)
    if player ~= nil and member ~= nil then
        C.reply(player, "companionCallout", { uid = member.uid, kind = kind, room = room, text = text })
    end
    return text
end

function Cqb.sessionFor(key, ms)
    for _, session in pairs(Cqb.sessions) do
        if session.key == key and session.ms == ms then return session end
    end
    return nil
end

function Cqb.members(key, ms)
    local C = Cqb.companions()
    local registry = Cqb.registry()
    local count = 0
    for _, uid in ipairs(C.roster(key)) do
        local entry = C.entry(Cqb.readRecord(registry, uid))
        local cqb = entry ~= nil and type(entry.state) == "table" and entry.state.cqb or nil
        if type(cqb) == "table" and cqb.ms == ms then count = count + 1 end
    end
    return count
end

function Cqb.retire(key, now)
    local stale = {}
    for _, session in pairs(Cqb.sessions) do
        if session.key == key and Cqb.members(key, session.ms) == 0 then stale[#stale + 1] = session end
    end
    for _, session in ipairs(stale) do Cqb.finish(session, "replaced", now) end
end

function Cqb.join(key, ms, session)
    local C = Cqb.companions()
    for _, uid in ipairs(C.roster(key)) do
        C.write(uid, function(record)
            local entry = record.memory.companion
            local state = type(entry) == "table" and entry.state or nil
            if type(state) == "table" and type(state.cqb) == "table" and state.cqb.ms == ms then state.cqb.ms = session.ms end
        end)
    end
end

function Cqb.start(key, cqb, now)
    local existing = Cqb.sessionFor(key, cqb.ms)
    if existing ~= nil then return existing end
    local C = Cqb.companions()
    local player = C.playerByKey(key)
    if cqb.kind ~= "stack" then
        for _, held in pairs(Cqb.sessions) do
            if held.key == key and held.held == true and Cqb.distance(held.door.ox, held.door.oy, cqb.x, cqb.y) <= 6 then
                held.kind, held.ms, held.held, held.auto = cqb.kind, cqb.ms, nil, nil
                return held
            end
        end
    end
    for _, other in pairs(Cqb.sessions) do
        if other.key == key and other.phase == "stack" and Cqb.distance(other.door.ox, other.door.oy, cqb.x, cqb.y) <= 2.5 then
            Cqb.join(key, cqb.ms, other)
            if cqb.kind ~= "stack" then other.kind, other.held, other.auto = cqb.kind, nil, nil end
            Cqb.retire(key, now)
            return other
        end
    end
    Cqb.retire(key, now)
    local door, why, building = Cqb.locate({ x = cqb.x, y = cqb.y, z = cqb.z }, now, player)
    if door == nil then
        Cqb.metrics.refused = Cqb.metrics.refused + 1
        Cqb.drop(key, cqb.ms)
        if player ~= nil then C.refuse(player, why) end
        return nil, why
    end
    local session = { key = key, kind = cqb.kind, ms = cqb.ms, door = door, building = building, phase = "stack",
        startedMs = now, cleared = {}, called = {}, idle = {}, tried = {}, look = {}, team = {}, refused = {},
        auto = cqb.auto == true or nil }
    if door.ownerFallback == true then Cqb.metrics.ownerDoor = Cqb.metrics.ownerDoor + 1 end
    session.id = Cqb.sessions[key] == nil and key or (key .. "#" .. tostring(cqb.ms))
    Cqb.sessions[session.id] = session
    Cqb.metrics.started = Cqb.metrics.started + 1
    return session
end

function Cqb.drop(key, ms)
    local C = Cqb.companions()
    for _, uid in ipairs(C.roster(key)) do
        C.write(uid, function(record)
            local entry = record.memory.companion
            local state = type(entry) == "table" and entry.state or nil
            if type(state) == "table" and type(state.cqb) == "table" and state.cqb.ms == ms then state.cqb = nil end
        end)
    end
end

function Cqb.finish(session, reason, now)
    if Cqb.sessions[session.id or session.key] == session then Cqb.sessions[session.id or session.key] = nil end
    Cqb.clearStamps(session.team)
    local lead = session.leadUid
    if lead ~= nil then Cqb.persist(lead, nil) end
    local C = Cqb.companions()
    for _, uid in ipairs(C.roster(session.key)) do
        C.write(uid, function(record)
            local entry = record.memory.companion
            local state = type(entry) == "table" and entry.state or nil
            if type(state) == "table" and type(state.cqb) == "table" and state.cqb.ms == session.ms then
                state.cqb = nil
                if reason == "clear" or reason == "stack_failed" or reason == "timeout" or reason == "go" or reason == "away" then state.order = C.rules().orderForMove(state) end
            end
        end)
    end
    local member = session.team[1]
    if reason == "clear" then
        Cqb.metrics.finished = Cqb.metrics.finished + 1
        Cqb.callout(session, member, "clear")
    elseif reason == "stack_failed" then
        Cqb.metrics.failed = Cqb.metrics.failed + 1
        Cqb.callout(session, member, Cqb.failKind(session))
    elseif reason == "go" then
        Cqb.metrics.autoReleased = Cqb.metrics.autoReleased + 1
        Cqb.callout(session, member, "go")
    elseif reason == "away" then
        Cqb.metrics.autoReleased = Cqb.metrics.autoReleased + 1
    end
    return nil
end

function Cqb.enterSweep(session, team, now)
    session.phase, session.sweepAtMs, session.idle = "sweep", now, {}
    session.team = team
    return nil
end

function Cqb.runStack(session, team, lead, now)
    local Breach = Cqb.breach()
    if session.kind == "building" and not session.checkedInside then
        session.checkedInside = true
        local inside = false
        pcall(function() inside = lead.shell:getCurrentSquare():getBuilding() == session.building end)
        if inside then return Cqb.enterSweep(session, team, now) end
    end
    if session.armed ~= true and not Cqb.arm(session, lead, now) then return Cqb.finish(session, "stack_failed", now) end
    local machine, record = Cqb.machineOf(lead.uid)
    if machine == nil then session.armed = false return nil end
    if session.kind == "stack" and machine.state == "stack" and Cqb.ready(machine, team) then
        if session.held ~= true then
            session.held = true
            Cqb.metrics.held = Cqb.metrics.held + 1
            Cqb.callout(session, lead, "in_position")
        end
        session.slots = machine.slots
        return nil
    end
    local others = {}
    for _, member in ipairs(team) do
        if member.uid ~= lead.uid then others[#others + 1] = { uid = member.uid, shell = member.shell } end
    end
    local entries = Breach.settings.maxEntrances
    Breach.settings.maxEntrances = 1
    local ran, ok = pcall(Breach.leaderBeat, record, lead.shell, session.key, others, now, true)
    Breach.settings.maxEntrances = entries
    if not ran then error(ok) end
    local after = Cqb.machineOf(lead.uid)
    if ok ~= true or type(after) ~= "table" or after.state == "none" then
        if type(after) == "table" then session.failWhy = after.lastFail or after.endWhy end
        return Cqb.finish(session, "stack_failed", now)
    end
    session.slots = after.slots
    session.machineState = after.state
    if after.state == "done" then return Cqb.enterSweep(session, team, now) end
    return nil
end

function Cqb.runSweep(session, team, now)
    local lead = team[1]
    for _, member in ipairs(team) do
        if member.uid == session.leadUid then lead = member end
    end
    for roomKey, _ in pairs(session.cleared) do
        if session.called[roomKey] == nil then
            session.called[roomKey] = now
            Cqb.metrics.rooms = Cqb.metrics.rooms + 1
            Cqb.callout(session, lead, "room_clear", Cqb.roomName(lead.shell, roomKey))
        end
    end
    if session.floor ~= nil then
        Cqb.floorBeat(session, team, now)
        return nil
    end
    for _, member in ipairs(team) do
        if session.idle[member.uid] ~= true then return nil end
    end
    if now - (session.sweepAtMs or now) < Cqb.settings.sweepMinMs then return nil end
    local plan = Cqb.floorPlan(session, team, lead, now)
    if plan ~= nil then
        session.floor = plan
        return nil
    end
    return Cqb.finish(session, "clear", now)
end

function Cqb.autoWatch(session, now)
    local player = Cqb.companions().playerByKey(session.key)
    if player == nil then
        Cqb.finish(session, "away", now)
        return true
    end
    local inside = false
    pcall(function() inside = player:getCurrentSquare():getBuilding() == session.building end)
    if inside then
        Cqb.finish(session, "go", now)
        return true
    end
    if Cqb.distance(player:getX(), player:getY(), session.door.ox, session.door.oy) > Cqb.auto.leaveTiles then
        Cqb.finish(session, "away", now)
        return true
    end
    return false
end

function Cqb.autoStill(key, player, now)
    local auto = Cqb.auto
    local x, y, z = player:getX(), player:getY(), math.floor(player:getZ())
    local seen = auto.seen[key]
    if seen == nil or seen.z ~= z or Cqb.distance(seen.x, seen.y, x, y) > auto.moveEps then
        auto.seen[key] = { x = x, y = y, z = z, sinceMs = now }
        return 0
    end
    return now - seen.sinceMs
end

function Cqb.autoStart(key, door, now)
    local C = Cqb.companions()
    local rules = C.rules()
    local point = { x = door.ox, y = door.oy, z = door.oz }
    local reach = Cqb.auto.teamTiles * Cqb.auto.teamTiles
    local started = 0
    for _, uid in ipairs(C.roster(key)) do
        local shell = C.shellOf(uid)
        if shell ~= nil and Cqb.distance(shell:getX(), shell:getY(), door.ox, door.oy) ^ 2 <= reach
                and math.abs(shell:getZ() - door.oz) <= 1.5 then
            C.write(uid, function(record)
                local entry = record.memory.companion
                if type(entry) ~= "table" or entry.owner ~= key then return end
                entry.state = rules.sanitize(type(entry.state) == "table" and entry.state or rules.fresh(nil))
                local state = entry.state
                if state.cqb ~= nil or (state.move ~= "follow" and state.move ~= "come") then return end
                if rules.applyOrder(state, "stack_door", point, now) and type(state.cqb) == "table" then
                    state.cqb.auto = true
                    started = started + 1
                end
            end)
        end
    end
    Cqb.auto.suppress[key] = { door = door.key, untilMs = now + Cqb.auto.suppressMs }
    if started > 0 then
        Cqb.metrics.autoStarted = Cqb.metrics.autoStarted + 1
        Cqb.onOrder(key, now)
    end
    return started
end

function Cqb.autoPlayer(key, player, now)
    local auto = Cqb.auto
    if (auto.idle[key] or 0) > now then return false end
    if type(player.isDead) == "function" and player:isDead() then return false end
    local still = Cqb.autoStill(key, player, now)
    if still < auto.sneakHoldMs then return false end
    if still < auto.holdMs then
        local sneaking = false
        pcall(function() sneaking = player:isSneaking() == true end)
        if not sneaking then return false end
    end
    for _, session in pairs(Cqb.sessions) do
        if session.key == key then return false end
    end
    local driving = false
    pcall(function() driving = player:getVehicle() ~= nil end)
    if driving then return false end
    local square = nil
    pcall(function() square = player:getCurrentSquare() end)
    if square == nil or square:getBuilding() ~= nil then return false end
    local base = false
    pcall(function() base = type(SafeHouse) == "table" and type(SafeHouse.getSafeHouse) == "function" and SafeHouse.getSafeHouse(square) ~= nil end)
    if base then return false end
    local door = Cqb.doorNear({ x = player:getX(), y = player:getY(), z = player:getZ() }, nil, auto.reach)
    if door == nil then
        auto.idle[key] = now + 1500
        return false
    end
    local held = auto.suppress[key]
    if held ~= nil and held.door == door.key and now < held.untilMs then return false end
    auto.idle[key] = now + auto.idleMs
    return Cqb.autoStart(key, door, now) > 0
end

function Cqb.autoBeat(now)
    local C = Cqb.companions()
    for _, player in ipairs(C.players()) do
        local key = C.playerKey(player)
        if key ~= nil then pcall(Cqb.autoPlayer, key, player, now) end
    end
end

function Cqb.run(session, now)
    if now - session.startedMs > Cqb.settings.maxMs then return Cqb.finish(session, "timeout", now) end
    if session.auto == true and Cqb.fixOn() and Cqb.autoWatch(session, now) then return nil end
    local team = Cqb.team(session)
    if #team == 0 then return Cqb.finish(session, "empty", now) end
    local present = {}
    for _, member in ipairs(team) do present[member.uid] = true end
    for _, old in ipairs(session.team or {}) do
        if not present[old.uid] then Cqb.orphans[old.uid] = true end
    end
    local lead, changed = Cqb.pickLead(session, team)
    if changed and session.leadUid ~= nil and session.phase == "stack" then Cqb.migrate(session, session.leadUid, lead) end
    session.leadUid = lead.uid
    session.team = team
    if session.phase == "stack" then return Cqb.runStack(session, team, lead, now) end
    if session.phase == "sweep" then return Cqb.runSweep(session, team, now) end
    return nil
end

function Cqb.beat(now)
    now = tonumber(now) or Cqb.nowMs()
    local keys = {}
    for key, _ in pairs(Cqb.sessions) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do
        local session = Cqb.sessions[key]
        if session ~= nil then
            local ok = pcall(Cqb.run, session, now)
            if not ok then
                Cqb.metrics.faults = (Cqb.metrics.faults or 0) + 1
                Cqb.finish(session, "fault", now)
            end
        end
    end
    Cqb.releaseOrphans()
    if Cqb.fixOn() and now - Cqb.auto.lastMs >= Cqb.auto.gapMs then
        Cqb.auto.lastMs = now
        Cqb.autoBeat(now)
    end
    return #keys
end

function Cqb.releaseOrphans()
    local C = Cqb.companions()
    local uids = {}
    for uid, _ in pairs(Cqb.orphans) do uids[#uids + 1] = uid end
    Cqb.orphans = {}
    for _, uid in ipairs(uids) do
        local leads = false
        for _, session in pairs(Cqb.sessions) do
            if session.leadUid == uid then leads = true end
        end
        if not leads then
            Cqb.persist(uid, nil)
            local entry = C.entry(Cqb.registry().read(uid))
            local state = entry ~= nil and entry.state or nil
            local shell = C.shellOf(uid)
            if shell ~= nil and (type(state) ~= "table" or type(state.cqb) ~= "table") then Cqb.clearStamps({ { shell = shell } }) end
        end
    end
end

function Cqb.onTick()
    local C = Cqb.companions()
    if C == nil or not C.enabled() then return end
    if type(isClient) == "function" and isClient() then return end
    local now = Cqb.nowMs()
    if now - Cqb.lastBeat < Cqb.settings.beatMs then return end
    Cqb.lastBeat = now
    Cqb.beat(now)
end

function Cqb.onOrder(key, now)
    local C = Cqb.companions()
    local registry = Cqb.registry()
    local newest = nil
    for _, uid in ipairs(C.roster(key)) do
        local entry = C.entry(Cqb.readRecord(registry, uid))
        local cqb = entry ~= nil and entry.state ~= nil and entry.state.cqb or nil
        if type(cqb) == "table" and (newest == nil or (tonumber(cqb.ms) or 0) > (tonumber(newest.ms) or 0)) then newest = cqb end
    end
    if newest == nil then return nil end
    return Cqb.start(key, newest, now)
end

function Cqb.ensure(key, cqb, now)
    if type(cqb) ~= "table" or Cqb.sessionFor(key, cqb.ms) ~= nil then return nil end
    if now - (tonumber(cqb.ms) or 0) > Cqb.settings.maxMs then
        Cqb.drop(key, cqb.ms)
        return nil
    end
    return Cqb.start(key, cqb, now)
end

function Cqb.wait(actor, context, intent)
    if type(context.setActivity) == "function" then context.setActivity(actor, "idle", intent) end
    return { kind = "idle", intent = intent, cooldownUntilMs = context.now + 400 }
end

function Cqb.face(shell, x, y, now)
    local guard = ProjectALife.AIFence
    if guard ~= nil and type(guard.faceAimPoint) == "function" then
        pcall(guard.faceAimPoint, shell, x, y, now)
        return true
    end
    pcall(function() shell:faceLocationF(x, y) end)
    return true
end

function Cqb.stackFor(actor, shell, context, session)
    local Breach = Cqb.breach()
    local now = context.now
    local door = session.door
    local dest, pace, tactic, reach = nil, "walk", "stack", tonumber(Breach.settings.holdReach) or 0.6
    local override = Breach.approachOverride(actor, shell, now)
    if override ~= nil then
        dest, pace, tactic = override.destination, override.pace or "walk", override.tactic
    elseif session.held == true and type(session.slots) == "table" and session.slots[actor.uid] ~= nil then
        local slot = session.slots[actor.uid]
        dest = { x = slot.x, y = slot.y, z = slot.z or door.oz }
    end
    if dest == nil then
        dest, tactic, reach = { x = door.ox, y = door.oy, z = door.oz }, "approach", Cqb.settings.approachReach
    end
    local x, y = shell:getX(), shell:getY()
    local near = Cqb.distance(x, y, dest.x, dest.y)
    local settle = tactic == "stack" and math.max(reach, tonumber(Breach.settings.stackTolerance) or 0.8) or reach
    if (tactic == "stack" or tactic == "approach") and near <= settle then
        Cqb.face(shell, door.ix, door.iy, now)
        return Cqb.wait(actor, context, "cqb_stack_hold")
    end
    if (tactic == "flow" or tactic == "flank") and near <= Cqb.settings.faceReach then
        local slot = 0
        pcall(function() slot = tonumber(shell:getModData().ProjectALifeStackSlot) or 0 end)
        local lx, ly = Cqb.companions().rules().fanLook(door, slot)
        Cqb.face(shell, lx, ly, now)
        return Cqb.wait(actor, context, "cqb_cover")
    end
    local moved = context.startMovement(actor, shell, { x = dest.x, y = dest.y, z = dest.z or door.oz }, "cqb_" .. tostring(tactic),
        { pace = pace, timeoutMs = 9000, tolerance = tactic == "approach" and reach or 0.4 })
    session.refused = session.refused or {}
    if moved ~= nil then
        session.refused[actor.uid] = nil
        return moved
    end
    local refusals = (session.refused[actor.uid] or 0) + 1
    session.refused[actor.uid] = refusals
    Cqb.metrics.moveRefused = (Cqb.metrics.moveRefused or 0) + 1
    if tactic == "stack" and refusals >= Cqb.settings.refusalsBeforeApproach then
        local fallback = context.startMovement(actor, shell, { x = door.ox, y = door.oy, z = door.oz }, "cqb_approach",
            { pace = pace, timeoutMs = 9000, tolerance = Cqb.settings.approachReach })
        if fallback ~= nil then return fallback end
    end
    return Cqb.wait(actor, context, "cqb_stack_wait")
end

function Cqb.active(actor, state)
    local entry = Cqb.companions().entry(actor)
    if entry == nil or type(state) ~= "table" or type(state.cqb) ~= "table" then return false end
    return Cqb.sessionFor(entry.owner, state.cqb.ms) ~= nil
end

function Cqb.floorPlan(session, team, lead, now)
    local building = nil
    pcall(function() building = lead.shell:getCurrentSquare():getBuilding() end)
    if building == nil then return nil end
    local floorZ = math.floor(lead.shell:getZ())
    local best, bestGap, bestRoom = nil, nil, nil
    pcall(function()
        local rooms = building:getDef():getRooms()
        for index = 0, rooms:size() - 1 do
            local room = rooms:get(index)
            local z = math.floor(room:getZ())
            if z ~= floorZ and session.cleared[tostring(room:getID())] == nil and session.tried[z] == nil then
                local gap = math.abs(z - floorZ)
                if bestGap == nil or gap < bestGap then best, bestGap, bestRoom = z, gap, room end
            end
        end
    end)
    if best == nil then return nil end
    session.tried[best] = true
    local squares = {}
    pcall(function()
        local list = bestRoom:getIsoRoom():getSquares()
        for index = 0, list:size() - 1 do
            local square = list:get(index)
            if square ~= nil and square:isFree(false) then
                squares[#squares + 1] = { x = square:getX() + 0.5, y = square:getY() + 0.5, z = best }
            end
        end
    end)
    if #squares == 0 then return nil end
    local order = { lead.uid }
    for _, member in ipairs(team) do
        if member.uid ~= lead.uid then order[#order + 1] = member.uid end
    end
    Cqb.metrics.floors = Cqb.metrics.floors + 1
    return { z = best, squares = squares, order = order, attempt = 0, startedMs = now, arrived = {} }
end

function Cqb.floorTarget(plan, uid)
    local place = 1
    for index, member in ipairs(plan.order) do
        if member == uid then place = index end
    end
    local count = #plan.squares
    return plan.squares[((place - 1) * 2 + plan.attempt * 5) % count + 1], place
end

function Cqb.floorBeat(session, team, now)
    local plan = session.floor
    if plan == nil then return false end
    local waiting = false
    for _, member in ipairs(team) do
        if plan.arrived[member.uid] ~= true then
            local target = Cqb.floorTarget(plan, member.uid)
            if math.floor(member.shell:getZ()) == plan.z and Cqb.distance(member.shell:getX(), member.shell:getY(), target.x, target.y) <= 2.5 then
                plan.arrived[member.uid] = true
            else
                waiting = true
            end
        end
    end
    if not waiting then
        session.floor, session.idle, session.floorsDone = nil, {}, (session.floorsDone or 0) + 1
        return true
    end
    if now - plan.startedMs > Cqb.settings.hopTimeoutMs then
        plan.attempt = plan.attempt + 1
        plan.startedMs = now
        Cqb.metrics.floorRetries = (Cqb.metrics.floorRetries or 0) + 1
        if plan.attempt >= Cqb.settings.floorAttempts then
            session.floor, session.idle = nil, {}
            Cqb.metrics.floorsLost = (Cqb.metrics.floorsLost or 0) + 1
        end
    end
    return false
end

function Cqb.climbStep(actor, shell, context, session)
    local plan = session.floor
    local target, place = Cqb.floorTarget(plan, actor.uid)
    local now = context.now
    if plan.arrived[actor.uid] == true then
        Cqb.face(shell, target.x + 3, target.y, now)
        return Cqb.wait(actor, context, "cqb_stair_top")
    end
    if now < plan.startedMs + (place - 1) * Cqb.settings.stairGapMs then
        return Cqb.wait(actor, context, "cqb_stair_stack")
    end
    return context.startMovement(actor, shell, { x = target.x, y = target.y, z = target.z }, "cqb_floor",
        { pace = "walk", timeoutMs = Cqb.settings.hopTimeoutMs, tolerance = 1.5 })
end

function Cqb.sweepFor(actor, shell, context, session)
    local Breach = Cqb.breach()
    local memory = actor.memory
    local now = context.now
    Breach.groupCleared[memory.groupId or actor.uid] = session.cleared
    if session.floor ~= nil then
        session.idle[actor.uid] = nil
        return Cqb.climbStep(actor, shell, context, session)
    end
    local result = Breach.sweepStep(actor, shell, context)
    if result ~= nil then
        session.idle[actor.uid] = nil
        return result
    end
    local rooms, hereKey = Breach.readRooms(shell)
    local here = { x = shell:getX(), y = shell:getY(), z = shell:getZ(), roomKey = hereKey }
    local open = Breach.openRooms(rooms, here, memory.cqbCleared, session.cleared, now)
    if #open > 0 then
        session.idle[actor.uid] = nil
        return Cqb.wait(actor, context, "cqb_wait")
    end
    local looking = Cqb.lookHere(actor, shell, context, session, rooms, hereKey)
    if looking ~= nil then
        session.idle[actor.uid] = nil
        return looking
    end
    session.idle[actor.uid] = true
    return Cqb.wait(actor, context, "cqb_done")
end

function Cqb.lookHere(actor, shell, context, session, rooms, hereKey)
    if hereKey == nil or session.cleared[hereKey] ~= nil then return nil end
    local Breach = Cqb.breach()
    local now = context.now
    local plan = session.look[actor.uid]
    if plan == nil or plan.key ~= hereKey then
        local size = 6
        for _, room in ipairs(rooms) do
            if room.key == hereKey then size = room.size end
        end
        plan = { key = hereKey, untilMs = now + Breach.roomCheckMs(size) }
        session.look[actor.uid] = plan
    end
    if now < plan.untilMs then return Cqb.wait(actor, context, "cqb_look") end
    session.look[actor.uid] = nil
    session.cleared[hereKey] = now
    return Cqb.wait(actor, context, "cqb_look")
end

function Cqb.step(actor, shell, context, state)
    local C = Cqb.companions()
    local entry = C.entry(actor)
    local session = nil
    if entry ~= nil and type(state.cqb) == "table" then session = Cqb.sessionFor(entry.owner, state.cqb.ms) end
    if session == nil then return nil end
    local member = false
    for _, candidate in ipairs(session.team) do
        if candidate.uid == actor.uid then member = true end
    end
    if not member then return nil end
    if session.phase == "stack" then
        Cqb.pose(shell, context.now, session.door.ix, session.door.iy)
        return Cqb.stackFor(actor, shell, context, session)
    end
    if session.phase == "sweep" then
        Cqb.pose(shell, context.now)
        return Cqb.sweepFor(actor, shell, context, session)
    end
    return nil
end

function Cqb.qaLine()
    local m = Cqb.metrics
    local live = 0
    for _, _ in pairs(Cqb.sessions) do live = live + 1 end
    return "[ALIFE-QA] CompanionCqb: live=" .. live .. " started=" .. m.started .. " refused=" .. m.refused .. " held=" .. m.held
        .. " finished=" .. m.finished .. " failed=" .. m.failed .. " rooms=" .. m.rooms .. " floors=" .. m.floors
        .. " moveRefused=" .. tostring(m.moveRefused or 0) .. " calls=" .. m.calls .. " migrated=" .. m.migrated .. " faults=" .. tostring(m.faults or 0)
        .. " preset=" .. m.presetUsed .. " ownerDoor=" .. m.ownerDoor .. " auto=" .. m.autoStarted .. "/" .. m.autoReleased
end

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeCompanionCqb", Cqb.onTick) else Events.OnTick.Add(Cqb.onTick) end
end

return Cqb
