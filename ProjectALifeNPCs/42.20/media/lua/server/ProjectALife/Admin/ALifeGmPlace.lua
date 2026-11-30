require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Admin/ALifeGmData"
require "ProjectALife/Admin/ALifeGmOrders"
require "ProjectALife/Outposts/ALifeOutpostBuilder"

ProjectALife = ProjectALife or {}

if ProjectALife.GmPlace ~= nil then return ProjectALife.GmPlace end

local Place = {
    nextRunMs = 0,
    registered = false,
    adapters = {},
    names = { gmPlace = true, gmPlaceRemove = true },
    metrics = { placed = 0, refused = 0, props = 0, skipped = 0, crews = 0, patched = 0, removed = 0, partial = 0 },
}
ProjectALife.GmPlace = Place

function Place.on()
    if Place.force == true then return true end
    return ProjectALife.Experiments.enabled("gmtools") and ProjectALife.Experiments.enabled("gmtools_place")
        and ProjectALife.Experiments.enabled("gmtools_execute")
end

function Place.refusal()
    local experiments = ProjectALife.Experiments
    if not experiments.enabled("gmtools") or not experiments.enabled("gmtools_place") then return "gm_off" end
    if not experiments.enabled("gmtools_execute") then return "gm_execute_off" end
    return nil
end

function Place.gm()
    return ProjectALife.GmOrders
end

function Place.atan2(y, x)
    if type(math.atan2) == "function" then return math.atan2(y, x) end
    return math.atan(y, x)
end

function Place.dirOf(args, x, y)
    local data = ProjectALife.GmData
    if type(args.dir) == "string" and data.dirs[args.dir] ~= nil then return args.dir end
    local fx, fy = tonumber(args.faceX), tonumber(args.faceY)
    if fx ~= nil and fy ~= nil then
        local dx, dy = fx - x, fy - y
        if math.abs(dx) >= math.abs(dy) then return dx >= 0 and "E" or "W" end
        return dy >= 0 and "S" or "N"
    end
    return "N"
end

function Place.layout(def, x, y, dir, length)
    local data = ProjectALife.GmData
    local vector = data.dirs[dir]
    local fx, fy = vector[1], vector[2]
    local rx, ry = -fy, fx
    local listed = def.props
    if listed == nil and def.line ~= nil then
        listed = {}
        local half = math.floor(length / 2)
        for side = -half, length - half - 1 do
            listed[#listed + 1] = { piece = def.line.piece, run = def.line.run, fwd = 0, side = side }
        end
    end
    local rows = {}
    local acrossX = fy ~= 0
    for _, prop in ipairs(listed or {}) do
        local px = x + fx * prop.fwd + rx * prop.side
        local py = y + fy * prop.fwd + ry * prop.side
        local alongX = (prop.run == "side") == acrossX
        local piece = data.pieces[prop.piece]
        rows[#rows + 1] = { x = px, y = py, sprite = alongX and piece.x or piece.y }
    end
    return rows
end

function Place.crewSlots(def, x, y, dir)
    local crew = def.crew
    if crew == nil then return {} end
    local vector = ProjectALife.GmData.dirs[dir]
    local fx, fy = vector[1], vector[2]
    local rx, ry = -fy, fx
    local slots = {}
    for _, slot in ipairs(crew.slots) do
        slots[#slots + 1] = { x = x + fx * slot[1] + rx * slot[2] + 0.5, y = y + fy * slot[1] + ry * slot[2] + 0.5 }
    end
    return slots
end

function Place.squareAt(x, y, z)
    local square
    pcall(function() square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0)) end)
    return square
end

function Place.usable(x, y, z)
    if type(Place.adapters.usable) == "function" then return Place.adapters.usable(x, y, z) == true end
    local square = Place.squareAt(x, y, z)
    if square == nil then return false end
    local usable = true
    local ok = pcall(function()
        if square:isSolid() or square:isSolidTrans() or square:getVehicleContainer() ~= nil or square:isFree(false) ~= true then
            usable = false
        end
        if usable and SafeHouse ~= nil and SafeHouse.isSafeHouse ~= nil and SafeHouse.isSafeHouse(square, nil, true) then
            usable = false
        end
    end)
    return ok and usable
end

function Place.clean(args)
    local data = ProjectALife.GmData
    local def = type(args.id) == "string" and data.places[args.id] or nil
    if def == nil then return nil, "gm_place_unknown" end
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z) or 0
    if x == nil or y == nil or x ~= x or y ~= y or math.abs(x) > data.caps.coordinate or math.abs(y) > data.caps.coordinate then
        return nil, "gm_target_invalid"
    end
    x, y, z = math.floor(x), math.floor(y), math.floor(z)
    local length = tonumber(args.length) or def.defaultLength
    if def.lengths ~= nil then
        length = math.max(data.caps.barricadeMin, math.min(data.caps.barricadeMax, math.floor(length or 9)))
    end
    local faction = type(args.factionId) == "string" and args.factionId ~= "" and #args.factionId <= 80
        and args.factionId or data.defaultFaction
    return { def = def, id = args.id, x = x, y = y, z = z, dir = Place.dirOf(args, x, y), length = length, faction = faction }
end

function Place.start(player, args)
    local clean, why = Place.clean(args)
    if clean == nil then return false, why end
    local gm = Place.gm()
    local state = gm.state()
    local count = 0
    for _ in pairs(state.places) do count = count + 1 end
    if count >= ProjectALife.GmData.caps.places and not (args.exempt == true and Place.force == true) then return false, "gm_places_full" end
    local props = Place.layout(clean.def, clean.x, clean.y, clean.dir, clean.length)
    local queue, blocked = {}, 0
    for _, prop in ipairs(props) do
        if Place.usable(prop.x, prop.y, clean.z) then
            queue[#queue + 1] = { x = prop.x, y = prop.y, sprite = prop.sprite }
        else
            blocked = blocked + 1
        end
    end
    if #props > 0 and blocked * 5 > #props * 2 then
        Place.metrics.refused = Place.metrics.refused + 1
        return false, "gm_place_blocked"
    end
    state.seq = state.seq + 1
    local key = "gmp" .. tostring(state.seq)
    local record = { key = key, id = clean.id, x = clean.x, y = clean.y, z = clean.z, dir = clean.dir,
        faction = clean.faction, state = "building", queue = queue, squares = {}, skipped = blocked,
        slots = Place.crewSlots(clean.def, clean.x, clean.y, clean.dir), at = gm.hours(), waitedMs = 0 }
    record.crewIds = Place.crewIds(args.crewIds)
    state.places[key] = record
    Place.metrics.placed = Place.metrics.placed + 1
    Place.metrics.skipped = Place.metrics.skipped + blocked
    gm.save()
    Place.run(true, player)
    return true, nil, Place.summary(record)
end

function Place.tag(object, key)
    pcall(function()
        local data = object:getModData()
        data.ProjectALife_Setpiece = true
        data.ProjectALifeSceneKey = key
    end)
end

function Place.placeProp(record, prop)
    local builder = ProjectALife.OutpostBuilder
    local object = builder ~= nil and builder.placeObject(prop.x, prop.y, record.z, prop.sprite) or nil
    if object == nil then return false end
    Place.tag(object, record.key)
    record.squares[#record.squares + 1] = { x = prop.x, y = prop.y, z = record.z }
    Place.metrics.props = Place.metrics.props + 1
    return true
end

function Place.anyPlayer(preferred)
    if preferred ~= nil then return preferred end
    local locator = ProjectALife.PlayerLocator
    local list = locator ~= nil and type(locator.list) == "function" and locator.list() or nil
    if type(list) == "table" and list[1] ~= nil then return list[1] end
    if type(getSpecificPlayer) == "function" then return getSpecificPlayer(0) end
    return nil
end

function Place.buildingAt(record)
    local square = Place.squareAt(record.x, record.y, record.z)
    local building
    if square ~= nil then pcall(function() building = square:getBuilding() end) end
    return building ~= nil
end

function Place.crewIds(list)
    if type(list) ~= "table" then return nil end
    local out = {}
    for _, id in ipairs(list) do
        if type(id) == "string" and id ~= "" and #id <= 80 and #out < 8 then out[#out + 1] = id end
    end
    if #out == 0 then return nil end
    return out
end

function Place.spawnCrew(record, def, player)
    local console = ProjectALife.AdminConsoleService
    local service = ProjectALife.DebugService
    local crew = def.crew
    if console == nil or service == nil or type(console.spawn) ~= "function" or player == nil then return false end
    local requestId = "gm-place:" .. record.key
    local slot = record.slots[1] or { x = record.x + 0.5, y = record.y + 0.5 }
    local args = { kind = "squad", requestId = requestId, factionId = record.faction, count = crew.count, mode = "guard",
        x = math.floor(slot.x), y = math.floor(slot.y), z = record.z, persistent = true,
        awareness = crew.awareness, damageOutput = crew.damageOutput, summary = "GM " .. tostring(def.label) }
    if crew.role ~= nil and crew.role ~= "none" then args.conducts = { crew.role } end
    if type(record.crewIds) == "table" and #record.crewIds > 0 then
        local ids = {}
        for index = 1, math.max(1, math.min(8, tonumber(crew.count) or 1)) do ids[index] = record.crewIds[((index - 1) % #record.crewIds) + 1] end
        args.profileIds, args.count = ids, #ids
    end
    local ok = console.spawn(service, player, args)
    if ok ~= true then return false end
    local batch = console.batches ~= nil and console.batches[requestId] or nil
    record.requestId = requestId
    record.groupId = batch ~= nil and batch.groupId or nil
    Place.metrics.crews = Place.metrics.crews + 1
    return true
end

function Place.configureMemory(memory, record, def, index)
    local crew = def.crew
    local slot = record.slots[index] or record.slots[#record.slots] or { x = record.x + 0.5, y = record.y + 0.5 }
    local vector = ProjectALife.GmData.dirs[record.dir]
    memory.stance = crew.stance
    memory.stanceAnchor = { x = record.x + 0.5, y = record.y + 0.5, z = record.z }
    memory.stanceFace = { x = slot.x + vector[1] * 10, y = slot.y + vector[2] * 10 }
    memory.stanceHeading = Place.atan2(vector[2], vector[1])
    memory.stancePost, memory.stancePostUntilMs, memory.garrisonRest, memory.stanceRole = nil, nil, nil, nil
    if crew.stance == "blockade" then
        memory.garrisonPost = nil
    elseif crew.stance == "occupy_high" and Place.buildingAt(record) then
        memory.garrisonPost = nil
    else
        memory.garrisonPost = { x = slot.x, y = slot.y, z = record.z }
    end
    memory.holdPost = crew.hold == true and true or nil
    memory.gmPlace = record.key
end

function Place.patchCrew(record, def)
    local gm = Place.gm()
    local registry = gm.registry()
    if record.groupId == nil then return 0, 0 end
    local rows = gm.members(record.groupId)
    local patched = 0
    for index, row in ipairs(rows) do
        local memory = type(row.memory) == "table" and row.memory or {}
        if memory.gmPlace ~= record.key then
            local done = registry.updateTransient(row.uid, row.revision, function(current)
                current.memory = type(current.memory) == "table" and current.memory or {}
                Place.configureMemory(current.memory, record, def, index)
            end, true)
            if done == true then
                patched = patched + 1
                Place.metrics.patched = Place.metrics.patched + 1
            end
        else
            patched = patched + 1
        end
    end
    return patched, #rows
end

function Place.finishBuild(record, def, player)
    if def.crew == nil then
        record.state = "ready"
        return
    end
    record.state = "crew"
end

function Place.wait(record)
    record.waitedMs = record.waitedMs + ProjectALife.GmData.timing.placeCadenceMs
    if record.waitedMs >= ProjectALife.GmData.timing.crewWaitMs then
        record.state = "ready"
        record.partial = true
        Place.metrics.partial = Place.metrics.partial + 1
    end
end

function Place.runOne(record, player, budget)
    local def = ProjectALife.GmData.places[record.id]
    if def == nil then return 0 end
    local used = 0
    if record.state == "building" then
        while #record.queue > 0 and used < budget do
            local prop = table.remove(record.queue, 1)
            Place.placeProp(record, prop)
            used = used + 1
        end
        if #record.queue == 0 then Place.finishBuild(record, def, player) end
    end
    if record.state == "crew" then
        if record.requestId == nil and not Place.spawnCrew(record, def, Place.anyPlayer(player)) then
            Place.wait(record)
            return used
        end
        if record.groupId == nil then
            local console = ProjectALife.AdminConsoleService
            local batch = console ~= nil and console.batches ~= nil and console.batches[record.requestId] or nil
            record.groupId = batch ~= nil and batch.groupId or nil
        end
        if Place.patchCrew(record, def) >= def.crew.count then
            record.state = "ready"
        else
            Place.wait(record)
        end
    end
    return used
end

function Place.run(force, player)
    local gm = Place.gm()
    if not Place.on() then return 0 end
    local now = gm.nowMs()
    if not force and now < Place.nextRunMs then return 0 end
    Place.nextRunMs = now + ProjectALife.GmData.timing.placeCadenceMs
    local state = gm.state()
    local budget = ProjectALife.GmData.caps.propsPerRun
    local used, changed = 0, false
    local keys = {}
    for key in pairs(state.places) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local record = state.places[key]
        if record.state ~= "ready" then
            local before = record.state
            used = used + Place.runOne(record, player, math.max(0, budget - used))
            if record.state ~= before then changed = true end
        end
    end
    if changed or used > 0 then gm.save() end
    return used
end

function Place.removeObjects(record)
    local count = 0
    for _, location in ipairs(record.squares or {}) do
        local square = Place.squareAt(location.x, location.y, location.z)
        if square ~= nil then
            pcall(function()
                local objects = square:getObjects()
                for index = objects:size() - 1, 0, -1 do
                    local object = objects:get(index)
                    local data = object ~= nil and object:getModData() or nil
                    if data ~= nil and tostring(data.ProjectALifeSceneKey or "") == record.key then
                        local removed = pcall(function() square:transmitRemoveItemFromSquare(object) end)
                        if not removed then square:RemoveTileObject(object) end
                        count = count + 1
                    end
                end
            end)
        end
    end
    return count
end

function Place.removeCrew(record)
    local console, service = ProjectALife.AdminConsoleService, ProjectALife.DebugService
    if record.groupId == nil or console == nil or service == nil or type(console.removeActors) ~= "function" then return 0 end
    local removed = console.removeActors(service, {}, record.groupId, nil)
    return removed or 0
end

function Place.remove(key)
    local gm = Place.gm()
    local state = gm.state()
    local record = state.places[key]
    if record == nil then return false end
    Place.removeObjects(record)
    Place.removeCrew(record)
    state.places[key] = nil
    Place.metrics.removed = Place.metrics.removed + 1
    gm.save()
    return true
end

function Place.clearAll()
    local gm = Place.gm()
    local keys = {}
    for key in pairs(gm.state().places) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do Place.remove(key) end
    return #keys
end

function Place.summary(record)
    local def = ProjectALife.GmData.places[record.id] or {}
    return { key = record.key, id = record.id, label = def.label, x = record.x, y = record.y, z = record.z,
        dir = record.dir, faction = record.faction, state = record.state, groupId = record.groupId,
        props = #(record.squares or {}), pending = #(record.queue or {}), partial = record.partial }
end

function Place.summaries()
    local rows = {}
    for _, record in pairs(Place.gm().state().places) do rows[#rows + 1] = Place.summary(record) end
    table.sort(rows, function(a, b) return tostring(a.key) < tostring(b.key) end)
    return rows
end

function Place.handle(module, command, player, args)
    if module ~= "ProjectALife" or Place.names[command] ~= true then return false end
    args = type(args) == "table" and args or {}
    local gm = Place.gm()
    local result = "gmPlaceResult"
    local off = Place.refusal()
    if off == "gm_off" then
        gm.reply(player, result, { ok = false, reason = off })
        return true
    end
    if not gm.authorized(player) then
        gm.metrics.denied = gm.metrics.denied + 1
        gm.reply(player, result, { ok = false, reason = "admin_required" })
        return true
    end
    if off ~= nil then
        gm.metrics.refused = gm.metrics.refused + 1
        gm.reply(player, result, { ok = false, reason = off })
        return true
    end
    gm.metrics.commands = gm.metrics.commands + 1
    if command == "gmPlace" then
        local ok, why, summary = Place.start(player, args)
        if not ok then gm.metrics.refused = gm.metrics.refused + 1 end
        gm.reply(player, result, { ok = ok, reason = why, place = summary })
    else
        local ok = false
        if args.all == true then
            Place.clearAll()
            ok = true
        elseif type(args.key) == "string" then
            ok = Place.remove(args.key)
        end
        gm.reply(player, result, { ok = ok, reason = (not ok) and "gm_place_unknown" or nil, removed = args.key, all = args.all })
    end
    return true
end

function Place.onTick()
    if not Place.on() then return end
    local gm = Place.gm()
    local runtime = ProjectALife.Runtime
    if runtime ~= nil and runtime.started ~= true and gm.adapters.registry == nil then return end
    Place.run(false, nil)
end

function Place.register()
    if Place.registered or type(Events) ~= "table" then return false end
    Place.registered = true
    if Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function" then
        Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:Place.handle", Place.handle) or Place.handle)
    end
    if Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
        if ProjectALife.Handlers ~= nil then
            ProjectALife.Handlers.add("OnTick", "ALifeGmPlace", Place.onTick, { every = 15 })
        else
            Events.OnTick.Add(Place.onTick)
        end
    end
    return true
end

Place.register()

return Place
