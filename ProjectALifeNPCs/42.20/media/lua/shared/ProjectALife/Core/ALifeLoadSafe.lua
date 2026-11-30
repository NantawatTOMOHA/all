require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeSquareLoad"

ProjectALife = ProjectALife or {}

if ProjectALife.LoadSafe ~= nil then return ProjectALife.LoadSafe end

local Safe = {
    numbers = {
        graceMs = 3000,
        holdMs = 3000,
        clearMs = 4000,
        clearTiles = 1.5,
        ringTiles = 3,
        overlapTiles = 0.9,
        clearEveryMs = 400,
        clearPerTick = 6,
        watchCap = 64,
        chunkTiles = 8,
        chunkKeep = 1024,
        lineStep = 4,
        voidCap = 3,
        voidWindowMs = 1800000,
        corpseMs = 10000,
        seenKeep = 256,
        seenTtlMs = 60000,
        logCap = 120,
    },
    watch = {},
    watchCount = 0,
    chunks = {},
    chunkCount = 0,
    seen = {},
    seenCount = 0,
    voids = {},
    corpses = {},
    logged = 0,
    metrics = { hydrates = 0, falls = 0, cleared = 0, clearedLate = 0, keptWalkers = 0, heldFresh = 0,
        heldChunk = 0, graceHits = 0, voided = 0, voidCapped = 0, staleDeaths = 0, earlyDeaths = 0,
        corpsesRemoved = 0, corpsesLost = 0 },
}
ProjectALife.LoadSafe = Safe

function Safe.on(name)
    return ProjectALife.Experiments.enabled(name)
end

function Safe.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Safe.say(line)
    if Safe.logged >= Safe.numbers.logCap then return end
    Safe.logged = Safe.logged + 1
    print("[ALIFE-LOADSAFE] " .. line)
end

function Safe.emit(category, fields)
    local telemetry = ProjectALife.Telemetry
    if telemetry ~= nil and type(telemetry.emit) == "function" then pcall(telemetry.emit, category, fields) end
end

function Safe.dataOf(shell)
    if shell == nil or type(shell.getModData) ~= "function" then return nil end
    if type(shell.hasModData) == "function" and shell:hasModData() ~= true then return nil end
    local data = shell:getModData()
    if type(data) ~= "table" then return nil end
    return data
end

function Safe.stampAt(data)
    if type(data) ~= "table" then return nil end
    return tonumber(data.ProjectALifeLoadSafeAtMs)
end

function Safe.within(at, now, span)
    return at ~= nil and now >= at and now - at < span
end

function Safe.identityKey(shell, data)
    local uid, generation
    if type(data) == "table" then uid, generation = data.ProjectALifeUID, data.ProjectALifeGeneration end
    if uid == nil and type(shell.GetVariable) == "function" then
        uid, generation = shell:GetVariable("ALifeUID"), shell:GetVariable("ALifeGeneration")
    end
    if uid == nil or uid == "" then return nil end
    return tostring(uid) .. ":" .. tostring(generation)
end

function Safe.firstSeen(shell, data, now)
    local key = Safe.identityKey(shell, data)
    if key == nil then return nil end
    local at = Safe.seen[key]
    if at ~= nil then return at end
    if Safe.seenCount >= Safe.numbers.seenKeep then
        local kept, count = {}, 0
        for name, when in pairs(Safe.seen) do
            if now - when < Safe.numbers.seenTtlMs then
                kept[name] = when
                count = count + 1
            end
        end
        if count >= Safe.numbers.seenKeep then kept, count = {}, 0 end
        Safe.seen, Safe.seenCount = kept, count
    end
    Safe.seen[key] = now
    Safe.seenCount = Safe.seenCount + 1
    return now
end

function Safe.graced(shell, suppliedData)
    if shell == nil or not Safe.on("loadsafe_grace") then return false end
    local data = suppliedData
    if type(data) ~= "table" then data = Safe.dataOf(shell) end
    local now = Safe.now()
    local at = Safe.stampAt(data)
    if at == nil and type(isClient) == "function" and isClient() == true then
        at = Safe.firstSeen(shell, data, now)
    end
    if not Safe.within(at, now, Safe.numbers.graceMs) then return false end
    Safe.metrics.graceHits = Safe.metrics.graceHits + 1
    return true
end

function Safe.chunkKey(x, y)
    local size = Safe.numbers.chunkTiles
    return math.floor(x / size) * 100000 + math.floor(y / size)
end

Safe.calibrateSquares = 2000
Safe.calibrated = 0
Safe.fastBad = false

function Safe.calibrate(chunk, square)
    if type(square.getZ) ~= "function" or square:getZ() ~= 0 then return end
    Safe.calibrated = Safe.calibrated + 1
    local key = Safe.chunkKey(square:getX(), square:getY())
    local seen = Safe.calibKeys[chunk]
    if seen == nil then
        Safe.calibKeys[chunk] = key
    elseif seen ~= key then
        Safe.fastBad = true
    end
end

function Safe.fastSquare(loader, square)
    if Safe.fastRound ~= loader.round then
        Safe.fastRound, Safe.fastChunk = loader.round, nil
        if Safe.calibrated < Safe.calibrateSquares or not loader.rowOn("perf26_square_round_reuse") then Safe.calibKeys = {} end
        Safe.fastMode = loader.rowOn("perfh_loadsafe_chunk") and Safe.fastBad ~= true
        Safe.fastHold = Safe.fastMode and Safe.on("loadsafe_holdfire")
    end
    if Safe.fastMode ~= true then return false end
    local chunk = loader.chunk
    if Safe.calibrated < Safe.calibrateSquares then
        Safe.calibrate(chunk, square)
        return false
    end
    if Safe.fastBad == true then return false end
    if Safe.fastChunk == chunk then return true, true end
    if type(square.getZ) ~= "function" or square:getZ() ~= 0 then return true end
    if not Safe.fastHold then return true, true end
    local key = Safe.chunkKey(square:getX(), square:getY())
    if Safe.chunks[key] == nil then Safe.chunkCount = Safe.chunkCount + 1 end
    Safe.chunks[key] = loader.stamp
    Safe.fastChunk = chunk
    return true, true
end

function Safe.onSquare(square)
    local loader = ProjectALife.SquareLoad
    if square ~= nil and loader ~= nil and loader.fast == true and loader.chunk ~= nil then
        local handled, done = Safe.fastSquare(loader, square)
        if handled then
            if done and loader.gated == true then return loader.SKIP_CHUNK end
            return
        end
    end
    if square == nil or type(square.getZ) ~= "function" or square:getZ() ~= 0 then return end
    if not Safe.on("loadsafe_holdfire") then return end
    local key = Safe.chunkKey(square:getX(), square:getY())
    if Safe.chunks[key] == nil then Safe.chunkCount = Safe.chunkCount + 1 end
    Safe.chunks[key] = Safe.now()
end

function Safe.pruneChunks(now)
    if Safe.chunkCount <= Safe.numbers.chunkKeep then return 0 end
    local kept, count = {}, 0
    for key, at in pairs(Safe.chunks) do
        if now - at < Safe.numbers.holdMs then
            kept[key] = at
            count = count + 1
        end
    end
    local dropped = Safe.chunkCount - count
    Safe.chunks, Safe.chunkCount = kept, count
    return dropped
end

function Safe.lineFresh(shell, target, now)
    if Safe.chunkCount == 0 or type(target.getX) ~= "function" or type(target.getY) ~= "function" then return false end
    local sx, sy = shell:getX(), shell:getY()
    local tx, ty = target:getX(), target:getY()
    local length = math.sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2)
    local steps = math.max(1, math.ceil(length / Safe.numbers.lineStep))
    local hold = Safe.numbers.holdMs
    for index = 0, steps do
        local x = sx + (tx - sx) * index / steps
        local y = sy + (ty - sy) * index / steps
        local at = Safe.chunks[Safe.chunkKey(x, y)]
        if Safe.within(at, now, hold) then return true end
    end
    return false
end

function Safe.holdsFire(shell, target)
    if shell == nil or not Safe.on("loadsafe_holdfire") then return false end
    local now = Safe.now()
    if Safe.within(Safe.stampAt(Safe.dataOf(shell)), now, Safe.numbers.holdMs) then
        Safe.metrics.heldFresh = Safe.metrics.heldFresh + 1
        return true
    end
    if target ~= nil and Safe.lineFresh(shell, target, now) then
        Safe.metrics.heldChunk = Safe.metrics.heldChunk + 1
        return true
    end
    return false
end

function Safe.resetFall(shell)
    local reset = false
    if type(shell.clearFallDamage) == "function" then
        shell:clearFallDamage()
        reset = true
    end
    if type(shell.setFallTime) == "function" then
        shell:setFallTime(0)
        reset = true
    end
    if reset then Safe.metrics.falls = Safe.metrics.falls + 1 end
    return reset
end

function Safe.onHydrate(actor, shell, operationId)
    if shell == nil then return false end
    local grace, hold, clear = Safe.on("loadsafe_grace"), Safe.on("loadsafe_holdfire"), Safe.on("loadsafe_clear")
    if not grace and not hold and not clear then return false end
    local now = Safe.now()
    Safe.metrics.hydrates = Safe.metrics.hydrates + 1
    if grace or hold then
        local data = shell:getModData()
        if type(data) == "table" then data.ProjectALifeLoadSafeAtMs = now end
    end
    if grace then Safe.resetFall(shell) end
    if clear then
        local entry = { shell = shell, untilMs = now + Safe.numbers.clearMs, nextMs = now + Safe.numbers.clearEveryMs,
            ring = {}, uid = type(actor) == "table" and actor.uid or nil }
        Safe.scan(entry, true)
        Safe.track(entry)
    end
    return true
end

function Safe.track(entry)
    if Safe.watchCount >= Safe.numbers.watchCap then
        table.remove(Safe.watch, 1)
        Safe.watchCount = Safe.watchCount - 1
    end
    Safe.watchCount = Safe.watchCount + 1
    Safe.watch[Safe.watchCount] = entry
end

function Safe.plainZombie(zombie, shell)
    if zombie == nil or zombie == shell or type(instanceof) ~= "function" or not instanceof(zombie, "IsoZombie") then
        return false
    end
    if type(zombie.isDead) ~= "function" or zombie:isDead() == true then return false end
    local data = Safe.dataOf(zombie)
    if type(data) == "table" and (data.ProjectALifeUID ~= nil or data.ProjectALifeOwned == true) then return false end
    if type(zombie.GetVariable) == "function" and tostring(zombie:GetVariable("ALifeActor")) == "true" then return false end
    local sim = ProjectALife.ShellSimulation
    if sim ~= nil and type(sim.grappledCorpse) == "function" and sim.grappledCorpse(zombie) == true then return false end
    return true
end

function Safe.drop(zombie)
    if type(zombie.removeFromWorld) ~= "function" or type(zombie.removeFromSquare) ~= "function" then return false end
    zombie:removeFromWorld()
    zombie:removeFromSquare()
    return true
end

function Safe.watched(zombie)
    local adapter = ProjectALife.ShellAdapter
    if adapter == nil or type(adapter.zombieWatched) ~= "function" then return true end
    return adapter.zombieWatched(zombie) == true
end

function Safe.scan(entry, first)
    local shell = entry.shell
    if shell == nil or type(shell.getX) ~= "function" or type(getCell) ~= "function" then return 0 end
    if type(shell.isDead) == "function" and shell:isDead() == true then return 0 end
    local cell = getCell()
    if cell == nil or type(cell.getGridSquare) ~= "function" then return 0 end
    local x, y, z = shell:getX(), shell:getY(), math.floor(tonumber(shell:getZ()) or 0)
    local numbers = Safe.numbers
    local reach = numbers.ringTiles
    local clear2, overlap2 = numbers.clearTiles ^ 2, numbers.overlapTiles ^ 2
    local doomed, ring = {}, {}
    for sx = math.floor(x) - reach, math.floor(x) + reach do
        for sy = math.floor(y) - reach, math.floor(y) + reach do
            local square = cell:getGridSquare(sx, sy, z)
            local moving = square ~= nil and type(square.getMovingObjects) == "function" and square:getMovingObjects() or nil
            local count = moving ~= nil and type(moving.size) == "function" and moving:size() or 0
            for index = 0, count - 1 do
                local zombie = moving:get(index)
                if Safe.plainZombie(zombie, shell) then
                    local d2 = (zombie:getX() - x) ^ 2 + (zombie:getY() - y) ^ 2
                    ring[zombie] = true
                    if d2 <= clear2 then
                        if first or d2 <= overlap2 or entry.ring[zombie] == nil or not Safe.watched(zombie) then
                            doomed[#doomed + 1] = zombie
                        else
                            Safe.metrics.keptWalkers = Safe.metrics.keptWalkers + 1
                        end
                    end
                end
            end
        end
    end
    entry.ring = ring
    local removed = 0
    for index = 1, #doomed do
        local ok, dropped = pcall(Safe.drop, doomed[index])
        if ok and dropped == true then removed = removed + 1 end
    end
    if removed > 0 then
        if first then Safe.metrics.cleared = Safe.metrics.cleared + removed
        else Safe.metrics.clearedLate = Safe.metrics.clearedLate + removed end
        Safe.emit("loadsafe_cleared", { uid = entry.uid, removed = removed, first = first == true })
    end
    return removed
end

function Safe.tickWatch(now)
    if Safe.watchCount == 0 then return 0 end
    if not Safe.on("loadsafe_clear") then
        Safe.watch, Safe.watchCount = {}, 0
        return 0
    end
    local handled, index = 0, 1
    while index <= Safe.watchCount and handled < Safe.numbers.clearPerTick do
        local entry = Safe.watch[index]
        if entry == nil or now >= entry.untilMs then
            table.remove(Safe.watch, index)
            Safe.watchCount = Safe.watchCount - 1
        else
            if now >= entry.nextMs then
                entry.nextMs = now + Safe.numbers.clearEveryMs
                pcall(Safe.scan, entry, false)
                handled = handled + 1
            end
            index = index + 1
        end
    end
    return handled
end

function Safe.credible(shell, uid)
    local kind, key
    local executor = ProjectALife.Executor
    if executor ~= nil and type(executor.reportedKiller) == "function" then
        local ok, reportedKind, reportedKey = pcall(executor.reportedKiller, shell)
        if ok and reportedKind ~= nil then kind, key = reportedKind, reportedKey end
    end
    if kind == nil then
        local attribution = ProjectALife.KillAttribution
        if attribution ~= nil and type(attribution.peek) == "function" then
            local ok, peekKind, peekKey = pcall(attribution.peek, shell)
            if ok then kind, key = peekKind, peekKey end
        end
    end
    if kind == "player" then return true, kind end
    if kind == "actor" and key ~= nil and key ~= uid then return true, kind end
    return false, kind
end

function Safe.forgetBody(shell)
    local data = Safe.dataOf(shell)
    if data ~= nil then
        local keys, count = {}, 0
        for key in pairs(data) do
            if type(key) == "string" and string.sub(key, 1, 12) == "ProjectALife" then
                count = count + 1
                keys[count] = key
            end
        end
        for index = 1, count do data[keys[index]] = nil end
    end
    if type(shell.SetVariable) == "function" then
        shell:SetVariable("ALifeUID", "")
        shell:SetVariable("ALifeGeneration", "")
        shell:SetVariable("ALifeActor", "")
    end
    local health = ProjectALife.Health
    if health ~= nil and type(health.lastAttacker) == "table" then health.lastAttacker[shell] = nil end
    return true
end

function Safe.staleBody(shell, actor, generation, binding)
    if actor.lifecycle == "dormant" then
        return binding == nil or binding.shell ~= shell
    end
    if actor.lifecycle == "active" or actor.lifecycle == "spawning" then
        return binding ~= nil and binding.generation == generation and binding.shell ~= nil and binding.shell ~= shell
    end
    return false
end

function Safe.voidAllowed(uid, now)
    local row = Safe.voids[uid]
    if row == nil or now - row.sinceMs >= Safe.numbers.voidWindowMs then
        row = { count = 0, sinceMs = now }
        Safe.voids[uid] = row
    end
    if row.count >= Safe.numbers.voidCap then return false end
    row.count = row.count + 1
    return true
end

function Safe.position(shell)
    if type(shell.getX) ~= "function" then return nil end
    return { x = shell:getX(), y = shell:getY(), z = shell:getZ() }
end

function Safe.deathLine(shell, uid, generation, kind, outcome, age)
    local state = {}
    local executor = ProjectALife.Executor
    if executor ~= nil and type(executor.corpseState) == "function" then
        local ok, found = pcall(executor.corpseState, shell)
        if ok and type(found) == "table" then state = found end
    end
    local at = Safe.position(shell) or {}
    Safe.say("early_death uid=" .. tostring(uid) .. " generation=" .. tostring(generation)
        .. " ageMs=" .. tostring(age) .. " attacker=" .. tostring(kind) .. " outcome=" .. tostring(outcome)
        .. " health=" .. tostring(state.health) .. " fall=" .. tostring(state.fall)
        .. " onFloor=" .. tostring(state.floor) .. " onFire=" .. tostring(state.fire)
        .. " at=" .. tostring(at.x) .. "," .. tostring(at.y) .. "," .. tostring(at.z))
end

function Safe.voidDeath(shell, actor, uid, generation)
    local watchdog, registry = ProjectALife.Watchdog, ProjectALife.ActorRegistry
    if watchdog == nil or registry == nil then return false end
    local unbound = watchdog.unbind(uid, generation, "spawn_death_voided")
    if not unbound then return false end
    local current = registry.read(uid)
    if current ~= nil and current.lifecycle == "active" and current.generation == generation then
        local dormant = registry.makeDormant(current.uid, current.revision, generation, current.worldPosition)
        local service = ProjectALife.SpawnService
        local adapters = service ~= nil and service.adapters or nil
        if dormant ~= nil and type(adapters) == "table" and type(adapters.onActorDormant) == "function" then
            pcall(adapters.onActorDormant, dormant, "spawn_death_voided")
        end
    end
    local at = Safe.position(shell)
    if at ~= nil then
        Safe.corpses[#Safe.corpses + 1] = { uid = uid, x = at.x, y = at.y, z = at.z or 0,
            untilMs = Safe.now() + Safe.numbers.corpseMs }
    end
    return true
end

function Safe.onDeath(shell, actor, uid, generation)
    if shell == nil or type(actor) ~= "table" then return false end
    local watchdog = ProjectALife.Watchdog
    local binding = watchdog ~= nil and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    if Safe.on("loadsafe_attrib") and Safe.staleBody(shell, actor, generation, binding) then
        Safe.metrics.staleDeaths = Safe.metrics.staleDeaths + 1
        Safe.say("stale_body_death uid=" .. tostring(uid) .. " generation=" .. tostring(generation)
            .. " lifecycle=" .. tostring(actor.lifecycle) .. " bound=" .. tostring(binding ~= nil))
        Safe.emit("loadsafe_stale_death", { uid = uid, generation = generation, lifecycle = actor.lifecycle })
        Safe.forgetBody(shell)
        return true, "stale_body_death"
    end
    if actor.lifecycle ~= "spawning" and actor.lifecycle ~= "active" then return false end
    if binding == nil or binding.shell ~= shell or binding.generation ~= generation then return false end
    local now = Safe.now()
    local at = Safe.stampAt(Safe.dataOf(shell))
    if not Safe.within(at, now, Safe.numbers.graceMs) then return false end
    Safe.metrics.earlyDeaths = Safe.metrics.earlyDeaths + 1
    local credible, kind = Safe.credible(shell, uid)
    if credible or not Safe.on("loadsafe_grace") then
        Safe.deathLine(shell, uid, generation, kind, "counted", now - at)
        return false
    end
    if not Safe.voidAllowed(uid, now) then
        Safe.metrics.voidCapped = Safe.metrics.voidCapped + 1
        Safe.deathLine(shell, uid, generation, kind, "capped", now - at)
        return false
    end
    if not Safe.voidDeath(shell, actor, uid, generation) then
        Safe.deathLine(shell, uid, generation, kind, "unbind_failed", now - at)
        return false
    end
    Safe.metrics.voided = Safe.metrics.voided + 1
    Safe.deathLine(shell, uid, generation, kind, "voided", now - at)
    Safe.emit("spawn_death_voided", { uid = uid, generation = generation })
    return true, "spawn_death_voided"
end

function Safe.tickCorpses(now)
    local list = Safe.corpses
    if #list == 0 then return 0 end
    local lifecycle = ProjectALife.Lifecycle
    if lifecycle == nil or type(lifecycle.corpseOf) ~= "function" then return 0 end
    local handled = 0
    for index = #list, 1, -1 do
        local entry = list[index]
        local ok, body = pcall(lifecycle.corpseOf, entry)
        local square = ok and body ~= nil and type(body.getSquare) == "function" and body:getSquare() or nil
        if square ~= nil and type(square.removeCorpse) == "function" then
            if pcall(square.removeCorpse, square, body, false) then
                Safe.metrics.corpsesRemoved = Safe.metrics.corpsesRemoved + 1
            end
            table.remove(list, index)
            handled = handled + 1
        elseif now >= entry.untilMs then
            Safe.metrics.corpsesLost = Safe.metrics.corpsesLost + 1
            table.remove(list, index)
        end
    end
    return handled
end

function Safe.tick()
    local now = Safe.now()
    Safe.tickWatch(now)
    Safe.tickCorpses(now)
    Safe.pruneChunks(now)
end

function Safe.reset()
    Safe.watch, Safe.watchCount = {}, 0
    Safe.chunks, Safe.chunkCount = {}, 0
    Safe.seen, Safe.seenCount = {}, 0
    Safe.voids, Safe.corpses, Safe.logged = {}, {}, 0
    for key in pairs(Safe.metrics) do Safe.metrics[key] = 0 end
end

function Safe.qaLine()
    local m = Safe.metrics
    return "[ALIFE-QA] LoadSafe: hydrates=" .. m.hydrates .. " cleared=" .. m.cleared .. " clearedLate=" .. m.clearedLate
        .. " keptWalkers=" .. m.keptWalkers .. " heldFresh=" .. m.heldFresh .. " heldChunk=" .. m.heldChunk
        .. " graceHits=" .. m.graceHits .. " earlyDeaths=" .. m.earlyDeaths .. " voided=" .. m.voided
        .. " voidCapped=" .. m.voidCapped .. " staleDeaths=" .. m.staleDeaths .. " corpses=" .. m.corpsesRemoved
        .. "/" .. m.corpsesLost
end

ProjectALife.SquareLoad.add("ALifeLoadSafe", Safe.onSquare)
local Handlers = ProjectALife.Handlers
if Handlers ~= nil then Handlers.add("OnTick", "ALifeLoadSafe", Safe.tick, { every = 6 }) end

return Safe
