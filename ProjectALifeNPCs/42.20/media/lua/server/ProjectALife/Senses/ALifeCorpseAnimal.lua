require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local CA = {
    settings = { ambientMs = 45000, animalTickMs = 1000, animalTiles = 10, animalMax = 96 },
    animals = setmetatable({}, { __mode = "k" }),
    nextAnimalMs = 0,
    metrics = { corpseRows = 0, deadSounds = 0, ambientSkips = 0, deadSources = 0, barricadeRefused = 0,
        corpseFights = 0, calmed = 0, companionSkips = 0 },
}
ProjectALife.CorpseAnimal = CA

function CA.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function CA.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function CA.call(object, method)
    if object == nil then return nil end
    local fn = object[method]
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, object)
    if ok then return value end
    return nil
end

function CA.corpse(body)
    if body == nil then return false end
    if CA.call(body, "isDead") == true then return true end
    return CA.call(body, "isReanimatedForGrappleOnly") == true
end

function CA.corpseRows()
    return CA.on("corpseanimal_corpse")
end

function CA.skipRow(body)
    local dead = body.isDead
    local skip = type(dead) == "function" and dead(body) == true
    if not skip then
        local grapple = body.isReanimatedForGrappleOnly
        skip = type(grapple) == "function" and grapple(body) == true
    end
    if not skip then return false end
    CA.metrics.corpseRows = CA.metrics.corpseRows + 1
    return true
end

function CA.skipTarget(body)
    if not CA.on("corpseanimal_corpse") or not CA.corpse(body) then return false end
    CA.metrics.companionSkips = CA.metrics.companionSkips + 1
    return true
end

function CA.deadSource(source)
    if source == nil or not CA.on("corpseanimal_corpse") or not CA.corpse(source) then return false end
    CA.metrics.deadSounds = CA.metrics.deadSounds + 1
    return true
end

function CA.deadRecord(record)
    if type(record) ~= "table" or record.lifecycle ~= "dead" or not CA.on("corpseanimal_corpse") then return false end
    CA.metrics.deadSources = CA.metrics.deadSources + 1
    return true
end

function CA.ambient(mark, now)
    if type(mark) ~= "table" or mark.kind ~= "noise" or mark.group ~= nil or mark.source ~= nil then return false end
    local first = tonumber(mark.firstAtMs)
    if first == nil then return false end
    if (tonumber(now) or CA.nowMs()) - first < CA.settings.ambientMs then return false end
    if not CA.on("corpseanimal_noise") then return false end
    CA.metrics.ambientSkips = CA.metrics.ambientSkips + 1
    return true
end

function CA.corpseFight(actor)
    local decisions = ProjectALife.DecisionLoop
    local states = decisions ~= nil and decisions.states or nil
    local state = type(states) == "table" and states[actor.uid] or nil
    if type(state) ~= "table" or state.kind ~= "combat" or state.threat == nil then return false end
    return CA.corpse(state.threat)
end

function CA.atBase(policy, object)
    if type(policy.pointOf) ~= "function" or type(policy.baseOwners) ~= "function" then return false end
    local x, y = policy.pointOf(object)
    if x == nil then return false end
    local ok, owners = pcall(policy.baseOwners, x, y)
    return ok and owners ~= nil
end

function CA.refuse(shell, kind)
    local traversal = ProjectALife.ObstacleTraversal
    if traversal ~= nil and type(traversal.refuseCourteously) == "function" then
        pcall(traversal.refuseCourteously, shell)
    end
    CA.metrics.barricadeRefused = CA.metrics.barricadeRefused + 1
    if kind == "fight" then CA.metrics.corpseFights = CA.metrics.corpseFights + 1 end
    return "breach_no_motive_reroute"
end

function CA.barricadeRefusal(shell, object)
    if shell == nil or object == nil or not CA.on("corpseanimal_corpse") then return nil end
    local policy = ProjectALife.DoorPolicy
    if policy == nil or type(policy.actorOf) ~= "function" then return nil end
    local actor = policy.actorOf(shell)
    if type(actor) ~= "table" then return nil end
    if CA.corpseFight(actor) then return CA.refuse(shell, "fight") end
    local breaching = ProjectALife.Breaching
    local motive
    if breaching ~= nil and type(breaching.motive) == "function" then
        local ok, value = pcall(breaching.motive, actor, CA.nowMs())
        if ok then motive = value end
    end
    if motive == "raid" or motive == "order" or motive == "breach_axe" or motive == "fight" then return nil end
    if motive == "loot" then
        local relations = ProjectALife.Relations
        if relations ~= nil and type(relations.hostileToPlayer) == "function" then
            local ok, hostile = pcall(relations.hostileToPlayer, actor, nil)
            if ok and hostile == true then return nil end
        end
    end
    if not CA.atBase(policy, object) then return nil end
    return CA.refuse(shell, "base")
end

function CA.nearAny(rows, x, y, z, limit)
    for index = 1, #rows do
        local row = rows[index]
        if row ~= nil and row.x ~= nil and math.abs((row.z or 0) - z) <= 1
                and (row.x - x) * (row.x - x) + (row.y - y) * (row.y - y) <= limit then
            return true
        end
    end
    return false
end

-- Use ProjectALife's existing exact spatial-cell query to shortlist zombie bodies
-- near an animal. The final distance and floor checks below are unchanged. Returning
-- nil means the index is unavailable/unsafe and asks the caller to use the legacy scan.
function CA.nearAnyIndexed(snapshot, x, y, z, limit, perception)
    if type(snapshot) ~= "table" or type(snapshot.bodies) ~= "table"
            or type(perception) ~= "table" or type(perception.cellOrder) ~= "function" then
        return nil
    end
    local maximumDistance = math.sqrt(math.max(0, tonumber(limit) or 0))
    local ok, order = pcall(perception.cellOrder, snapshot, x, y, z, maximumDistance)
    if not ok or type(order) ~= "table" then return nil end

    local bodies = snapshot.bodies
    for cellIndex = 1, #order do
        local entry = order[cellIndex]
        local indices = type(entry) == "table" and entry.indices or nil
        if type(indices) == "table" then
            for slot = 1, #indices do
                local row = bodies[indices[slot]]
                if row ~= nil and row.x ~= nil and math.abs((row.z or 0) - z) <= 1
                        and (row.x - x) * (row.x - x) + (row.y - y) * (row.y - y) <= limit then
                    return true
                end
            end
        end
    end
    return false
end

function CA.calmAnimal(animal, actors, bodies, limit, now, snapshot, perception)
    if CA.call(animal, "isWild") == true or CA.call(animal, "isDead") == true then return false end
    local x, y, z = CA.call(animal, "getX"), CA.call(animal, "getY"), CA.call(animal, "getZ")
    if tonumber(x) == nil or tonumber(y) == nil then return false end
    z = tonumber(z) or 0
    local state = CA.animals[animal]
    local nearBodies = nil
    if snapshot ~= nil then nearBodies = CA.nearAnyIndexed(snapshot, x, y, z, limit, perception) end
    if nearBodies == nil then nearBodies = CA.nearAny(bodies, x, y, z, limit) end
    if not CA.nearAny(actors, x, y, z, limit) or nearBodies then
        if state ~= nil then CA.animals[animal] = nil end
        return false
    end
    local stress = tonumber(CA.call(animal, "getStress"))
    if stress == nil then return false end
    local calmed = false
    if state ~= nil and now - state.atMs <= 3 * CA.settings.animalTickMs and stress > state.stress
            and type(animal.setDebugStress) == "function" then
        animal:setDebugStress(state.stress)
        stress = state.stress
        calmed = true
        CA.metrics.calmed = CA.metrics.calmed + 1
    end
    if state == nil then
        state = {}
        CA.animals[animal] = state
    end
    state.stress, state.atMs = stress, now
    return calmed
end

-- Keep the original one-frame path available as a rollback switch.
function CA.animalTickWhole(now)
    now = tonumber(now) or CA.nowMs()
    if now < CA.nextAnimalMs then return 0 end
    CA.nextAnimalMs = now + CA.settings.animalTickMs
    if not CA.on("corpseanimal_animals") then return 0 end
    if type(isClient) == "function" and isClient() then return 0 end
    local cell = type(getCell) == "function" and getCell() or nil
    local perception = ProjectALife.Perception
    if cell == nil or type(cell.getAnimals) ~= "function" or perception == nil
            or type(perception.snapshotFor) ~= "function" then return 0 end
    local ok, list = pcall(cell.getAnimals, cell)
    if not ok or list == nil or type(list.size) ~= "function" then return 0 end
    local snapshot = perception.snapshotFor(now)
    local actors = type(snapshot) == "table" and snapshot.actors or nil
    if type(actors) ~= "table" or #actors == 0 then return 0 end
    local bodies = type(snapshot.bodies) == "table" and snapshot.bodies or {}
    local limit = CA.settings.animalTiles * CA.settings.animalTiles
    local size = math.min(tonumber(list:size()) or 0, CA.settings.animalMax)
    local calmed = 0
    for index = 0, size - 1 do
        local animal = list:get(index)
        if animal ~= nil and CA.calmAnimal(animal, actors, bodies, limit, now, snapshot, perception) then calmed = calmed + 1 end
    end
    return calmed
end

-- Snapshot the current animal references once per interval, then process a small batch
-- each OnTick. This spreads the Java bridge calls and proximity checks over several frames.
CA.settings.animalBatchPerFrame = 12
CA.animalBatch = CA.animalBatch or nil
function CA.animalTickSliced(now)
    now = tonumber(now) or CA.nowMs()
    if type(isClient) == "function" and isClient() then CA.animalBatch = nil; return 0 end
    if not CA.on("corpseanimal_animals") then CA.animalBatch = nil; return 0 end

    local batch = CA.animalBatch
    if batch == nil then
        if now < CA.nextAnimalMs then return 0 end
        CA.nextAnimalMs = now + CA.settings.animalTickMs
        batch = { cursor = 0, limit = CA.settings.animalTiles * CA.settings.animalTiles }
        CA.animalBatch = batch
    end

    -- Re-fetch the current list each frame. Do not retain Java animal objects across frames:
    -- animals may despawn or be replaced while a sliced pass is in progress.
    local cell = type(getCell) == "function" and getCell() or nil
    local perception = ProjectALife.Perception
    if cell == nil or type(cell.getAnimals) ~= "function" or perception == nil
            or type(perception.snapshotFor) ~= "function" then
        CA.animalBatch = nil
        return 0
    end
    local ok, list = pcall(cell.getAnimals, cell)
    if not ok or list == nil or type(list.size) ~= "function" or type(list.get) ~= "function" then
        CA.animalBatch = nil
        return 0
    end
    local size = math.min(tonumber(list:size()) or 0, CA.settings.animalMax)
    if batch.cursor >= size then CA.animalBatch = nil; return 0 end

    local snapshot = perception.snapshotFor(now)
    local actors = type(snapshot) == "table" and snapshot.actors or nil
    if type(actors) ~= "table" or #actors == 0 then CA.animalBatch = nil; return 0 end
    local bodies = type(snapshot.bodies) == "table" and snapshot.bodies or {}

    local first = batch.cursor
    local last = math.min(size - 1, first + CA.settings.animalBatchPerFrame - 1)
    local calmed = 0
    for index = first, last do
        local animal = list:get(index)
        if animal ~= nil and CA.calmAnimal(animal, actors, bodies, batch.limit, now, snapshot, perception) then
            calmed = calmed + 1
        end
    end
    batch.cursor = last + 1
    if batch.cursor >= size then CA.animalBatch = nil end
    return calmed
end

function CA.animalTick(now)
    if CA.on("corpseanimal_slice") then return CA.animalTickSliced(now) end
    CA.animalBatch = nil
    return CA.animalTickWhole(now)
end

function CA.onTick()
    pcall(CA.animalTick, CA.nowMs())
end

function CA.qaLine()
    local m = CA.metrics
    return "[ALIFE-QA] CorpseAnimal: corpseRows=" .. m.corpseRows .. " deadSounds=" .. m.deadSounds
        .. " deadSources=" .. m.deadSources .. " ambientSkips=" .. m.ambientSkips
        .. " barricadeRefused=" .. m.barricadeRefused .. " corpseFights=" .. m.corpseFights
        .. " companionSkips=" .. m.companionSkips .. " calmed=" .. m.calmed
end

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    Events.OnTick.Add(CA.onTick)
end

return CA
