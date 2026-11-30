require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeFireAvoidData"

ProjectALife = ProjectALife or {}

local FireAvoid = {
    data = ProjectALife.FireAvoidData,
    states = setmetatable({}, { __mode = "k" }),
    memo = setmetatable({}, { __mode = "k" }),
    metrics = { pats = 0, extinguished = 0, fled = 0, noClip = 0, goalsMoved = 0, burnSteps = 0, gaveUp = 0 },
}
ProjectALife.FireAvoid = FireAvoid

function FireAvoid.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function FireAvoid.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function FireAvoid.burning(square)
    if square == nil or IsoFlagType == nil or IsoFlagType.burning == nil or type(square.has) ~= "function" then
        return false
    end
    if square:has(IsoFlagType.burning) ~= true then return false end
    local campfires = ProjectALife.Campfires
    if campfires ~= nil and type(campfires.litSquare) == "function" and campfires.litSquare(square) then return false end
    return true
end

function FireAvoid.scan(cell, square, pad)
    if FireAvoid.burning(square) then return true end
    if pad <= 0 then return false end
    local x, y, z = square:getX(), square:getY(), square:getZ()
    for dx = -pad, pad do
        for dy = -pad, pad do
            if (dx ~= 0 or dy ~= 0) and FireAvoid.burning(cell:getGridSquare(x + dx, y + dy, z)) then return true end
        end
    end
    return false
end

FireAvoid.memoCap = 512
FireAvoid.memoCount = 0

function FireAvoid.pruneMemo(now)
    local stale, kept = {}, 0
    local ttl = FireAvoid.data.avoid.cacheMs
    for square, row in pairs(FireAvoid.memo) do
        if type(row) ~= "table" or now < row.at or now - row.at >= ttl then
            stale[#stale + 1] = square
        else
            kept = kept + 1
        end
    end
    for index = 1, #stale do FireAvoid.memo[stale[index]] = nil end
    if kept > FireAvoid.memoCap then
        for square in pairs(FireAvoid.memo) do FireAvoid.memo[square] = nil end
        kept = 0
    end
    FireAvoid.memoCount = kept
    return #stale
end

function FireAvoid.nearFire(square)
    if square == nil or not FireAvoid.on("fireavoid_path") or type(getCell) ~= "function" then return false end
    local now, d = FireAvoid.nowMs(), FireAvoid.data.avoid
    local held = FireAvoid.memo[square]
    if held ~= nil and now >= held.at and now - held.at < d.cacheMs then return held.near end
    local cell = getCell()
    if cell == nil then return false end
    local near = FireAvoid.scan(cell, square, d.margin)
    if held == nil then
        FireAvoid.memo[square] = { at = now, near = near }
        FireAvoid.memoCount = (FireAvoid.memoCount or 0) + 1
        if FireAvoid.memoCount > FireAvoid.memoCap and FireAvoid.on("perfe_fireavoid_memo_cap") then
            FireAvoid.pruneMemo(now)
        end
    else
        held.at, held.near = now, near
    end
    return near
end

function FireAvoid.standable(square)
    if square == nil or type(square.isFree) ~= "function" or type(square.TreatAsSolidFloor) ~= "function" then
        return false
    end
    return square:isFree(false) == true and square:TreatAsSolidFloor() == true
end

function FireAvoid.nearestClear(cell, x, y, z, radius)
    local bestX, bestY, bestScore
    for dx = -radius, radius do
        for dy = -radius, radius do
            if dx ~= 0 or dy ~= 0 then
                local square = cell:getGridSquare(x + dx, y + dy, z)
                if square ~= nil and FireAvoid.standable(square) and not FireAvoid.nearFire(square) then
                    local score = dx * dx + dy * dy
                    if bestScore == nil or score < bestScore then
                        bestX, bestY, bestScore = x + dx + 0.5, y + dy + 0.5, score
                    end
                end
            end
        end
    end
    return bestX, bestY
end

function FireAvoid.adjust(shell, target)
    if type(target) ~= "table" or type(getCell) ~= "function" or not FireAvoid.on("fireavoid_path") then return target end
    local tx, ty = tonumber(target.x), tonumber(target.y)
    if tx == nil or ty == nil then return target end
    local cell = getCell()
    if cell == nil then return target end
    local z = math.floor((tonumber(target.z) or 0) + 0.05)
    local x, y = math.floor(tx), math.floor(ty)
    local here = cell:getGridSquare(x, y, z)
    if here == nil or not FireAvoid.nearFire(here) then return target end
    local px, py = FireAvoid.nearestClear(cell, x, y, z, FireAvoid.data.avoid.searchRadius)
    if px == nil then return target end
    FireAvoid.metrics.goalsMoved = FireAvoid.metrics.goalsMoved + 1
    return { x = px, y = py, z = target.z }
end

function FireAvoid.burnLoss(rate, ms, pool)
    if not FireAvoid.on("fireavoid_burn") then return nil end
    rate, ms, pool = tonumber(rate) or 0, tonumber(ms) or 0, tonumber(pool) or 0
    if rate <= 0 or ms <= 0 or pool <= 0 then return 0 end
    FireAvoid.metrics.burnSteps = FireAvoid.metrics.burnSteps + 1
    return pool * ms / 1000 / math.max(1, FireAvoid.data.burn.deathSeconds)
end

function FireAvoid.unit(data, salt)
    local text = tostring(data.ProjectALifeUID) .. ":" .. tostring(salt)
    local h = 7
    for index = 1, #text do h = (h * 31 + string.byte(text, index)) % 1000003 end
    return (h % 10000) / 10000
end

function FireAvoid.escaping(shell)
    local state = FireAvoid.states[shell]
    return state ~= nil and state.phase == "flee"
end

function FireAvoid.actorOf(data)
    local registry = ProjectALife.ActorRegistry
    local uid = data.ProjectALifeUID
    if registry == nil or uid == nil then return nil end
    local look = registry.peek or registry.read
    if look == nil then return nil end
    return look(uid)
end

function FireAvoid.flee(shell, data, now)
    local movement = ProjectALife.Movement
    if movement == nil or type(movement.begin) ~= "function" or type(getCell) ~= "function" then return false end
    local actor = FireAvoid.actorOf(data)
    local cell = getCell()
    if actor == nil or cell == nil then return false end
    local z = math.floor(shell:getZ() + 0.05)
    local px, py = FireAvoid.nearestClear(cell, math.floor(shell:getX()), math.floor(shell:getY()), z,
        FireAvoid.data.pat.fleeTiles)
    if px == nil then return false end
    return movement.begin(actor, shell, { x = px, y = py, z = shell:getZ() }, { pace = "run" }) ~= nil
end

function FireAvoid.enterPat(shell, data, state, now)
    local d = FireAvoid.data.pat
    local movement = ProjectALife.Movement
    if movement ~= nil and type(movement.stop) == "function" then movement.stop(shell) end
    data.ProjectALifeFirePatUntilMs = now + d.patMs + d.holdSlackMs
    state.phase, state.patEndMs = "pat", now + d.patMs
    local animations = ProjectALife.Animations
    local played = false
    if animations ~= nil and type(animations.supports) == "function" and animations.supports("fire_pat") then
        played = animations.apply(shell, "fire_pat", true, d.patMs + 300) == true
    end
    if not played then FireAvoid.metrics.noClip = FireAvoid.metrics.noClip + 1 end
    state.played = played
    FireAvoid.metrics.pats = FireAvoid.metrics.pats + 1
end

function FireAvoid.finish(shell, data, state)
    FireAvoid.states[shell] = nil
    data.ProjectALifeFirePatUntilMs = nil
    local animations = ProjectALife.Animations
    if state ~= nil and state.played == true and animations ~= nil and animations.current ~= nil
            and animations.current[shell] == "fire_pat" and type(animations.clear) == "function" then
        animations.clear(shell)
    end
end

function FireAvoid.begin(shell, data, now)
    local d = FireAvoid.data.pat
    local state = { phase = "pat", startMs = now, pats = 0 }
    FireAvoid.states[shell] = state
    local cell = type(getCell) == "function" and getCell() or nil
    local square = cell ~= nil and shell:getCurrentSquare() or nil
    if square ~= nil and FireAvoid.nearFire(square) and FireAvoid.flee(shell, data, now) then
        state.phase, state.fleeEndMs = "flee", now + d.fleeMs
        FireAvoid.metrics.fled = FireAvoid.metrics.fled + 1
        return true
    end
    FireAvoid.enterPat(shell, data, state, now)
    return true
end

function FireAvoid.step(shell, data, state, burning, now)
    local d = FireAvoid.data.pat
    local dead = type(shell.isDead) == "function" and shell:isDead() == true
    if dead or not burning then
        FireAvoid.finish(shell, data, state)
        return false
    end
    if now < state.startMs or now - state.startMs > d.maxMs then
        FireAvoid.metrics.gaveUp = FireAvoid.metrics.gaveUp + 1
        FireAvoid.finish(shell, data, state)
        return false
    end
    if state.phase == "flee" then
        local square = shell:getCurrentSquare()
        if now >= state.fleeEndMs or square == nil or not FireAvoid.nearFire(square) then
            FireAvoid.enterPat(shell, data, state, now)
        end
        return true
    end
    if now < state.patEndMs then return true end
    state.pats = state.pats + 1
    local chance = math.min(1, d.baseChance + d.chanceStep * (state.pats - 1))
    if FireAvoid.unit(data, state.startMs + state.pats) < chance then
        if type(shell.StopBurning) == "function" then shell:StopBurning() end
        FireAvoid.metrics.extinguished = FireAvoid.metrics.extinguished + 1
        FireAvoid.finish(shell, data, state)
        return false
    end
    if state.pats >= d.maxPats then
        FireAvoid.finish(shell, data, state)
        return false
    end
    FireAvoid.enterPat(shell, data, state, now)
    return true
end

function FireAvoid.tick(shell, data, now)
    if shell == nil or type(data) ~= "table" or not FireAvoid.on("fireavoid_pat") then return false end
    local state = FireAvoid.states[shell]
    local burning = type(shell.isOnFire) == "function" and shell:isOnFire() == true
    if state == nil then
        if not burning then return false end
        if type(shell.isDead) == "function" and shell:isDead() == true then return false end
        return FireAvoid.begin(shell, data, now)
    end
    return FireAvoid.step(shell, data, state, burning, now)
end

function FireAvoid.qaLine()
    local m = FireAvoid.metrics
    return "FireAvoid: pats=" .. m.pats .. " extinguished=" .. m.extinguished .. " fled=" .. m.fled
        .. " noClip=" .. m.noClip .. " goalsMoved=" .. m.goalsMoved .. " burnSteps=" .. m.burnSteps
        .. " gaveUp=" .. m.gaveUp
end

return FireAvoid
