require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Combat/ALifeHordeRelations"
require "ProjectALife/Core/ALifeLeakSweep"
require "ProjectALife/Core/ALifeDiagGate"

ProjectALife = ProjectALife or {}

local Dir = {
    data = {
        sampleMs = 500,
        maxWindowMs = 1500,
        minMoveTiles = 0.25,
        awayCos = -0.5,
        nearTiles = 20,
        contactTiles = 1.6,
        fastTilesPerSecond = 0.8,
        streakNeeded = 2,
        steerCooldownMs = 1500,
        steerPerSecond = 6,
        goalSlackTiles = 5,
        shoveQuietMs = 800,
        flipCos = -0.3,
        flipRatio = 1.6,
        ringSize = 8,
        liveMs = 3000,
        lineRows = 6,
    },
    steerable = { walktoward = true, pathfind = true, idle = true, [""] = true },
    last = setmetatable({}, { __mode = "k" }),
    ring = {},
    ringCount = 0,
    window = { atMs = nil, count = 0 },
}
ProjectALife.ZombieDir = Dir
if ProjectALife.LeakSweep ~= nil then ProjectALife.LeakSweep.add(Dir, "last") end

function Dir.on(name)
    local lab = ProjectALife.Experiments
    if name == "zombiedir_probe" and not (ProjectALife.DiagGate == nil or ProjectALife.DiagGate.on() == true) then return false end
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Dir.count(field, by)
    local metrics = ProjectALife.HordeRelations.metrics
    metrics[field] = (metrics[field] or 0) + (by or 1)
end

function Dir.faceDot(zombie, tx, ty, gap)
    local forward = zombie:getForwardDirection()
    local fx, fy = forward:getX(), forward:getY()
    local length = math.sqrt(fx * fx + fy * fy)
    if length < 0.0001 or gap < 0.0001 then return nil end
    return (fx * tx + fy * ty) / (length * gap)
end

function Dir.nativeKind(zombie, horde)
    local ok, target = pcall(zombie.getTarget, zombie)
    if not ok or target == nil then return "none" end
    if horde.isPlayer(target) then return "player" end
    if horde.markedOurs(target) then return "npc" end
    return "other"
end

function Dir.goalCause(zombie, horde, px, py)
    local data = horde.dataOf(zombie)
    if data == nil or data.ALifeChasePathX == nil then return "no_path" end
    local finder = zombie:getPathFindBehavior2()
    if finder == nil or type(finder.getTargetX) ~= "function" or type(finder.getTargetY) ~= "function" then
        return "no_finder"
    end
    local dx, dy = finder:getTargetX() - px, finder:getTargetY() - py
    local reach = horde.settings.pathGoalTiles + Dir.data.goalSlackTiles
    if dx * dx + dy * dy > reach * reach then return "stale_goal" end
    return "path_ok"
end

function Dir.quiet(zombie, horde, state, now)
    if horde.bites[zombie] ~= nil then return "bite" end
    if horde.protectsNativeState(state) or state == "bumped" then return "native" end
    if horde.isDownState(state) then return "down" end
    if horde.shoves[zombie] ~= nil then return "shove" end
    local data = horde.dataOf(zombie)
    if data ~= nil and now - (tonumber(data.ALifeUnstackAtMs) or -1e12) < Dir.data.shoveQuietMs then return "unstack" end
    if horde.stunned(zombie, now) then return "stun" end
    return nil
end

function Dir.record(zombie, prey, row)
    local ring = Dir.ring
    local size = Dir.data.ringSize
    Dir.ringCount = Dir.ringCount + 1
    local at = ((Dir.ringCount - 1) % size) + 1
    local data = prey:getModData()
    ring[at] = {
        atMs = row.atMs,
        zid = zombie:getID(),
        prey = type(data) == "table" and data.ProjectALifeUID or "?",
        gap = row.gap,
        move = row.moveDot,
        face = row.faceDot,
        speed = row.speed,
        state = row.state,
        cause = row.cause,
        native = row.native,
        steered = row.steered == true,
    }
end

function Dir.steer(zombie, prey, row, now)
    local horde = ProjectALife.HordeRelations
    local numbers = Dir.data
    if now < (row.steerAtMs or 0) then return false end
    local window = Dir.window
    if window.atMs == nil or now < window.atMs or now - window.atMs >= 1000 then
        window.atMs, window.count = now, 0
    end
    if window.count >= numbers.steerPerSecond then
        Dir.count("dirSteerBudget")
        return false
    end
    window.count = window.count + 1
    row.steerAtMs = now + numbers.steerCooldownMs
    horde.hold(zombie, now)
    horde.endChase(zombie)
    local data = horde.dataOf(zombie)
    if data ~= nil then
        data.ALifeChaseTargetId = nil
        data.ALifeChaseGoalX, data.ALifeChaseGoalY = nil, nil
    end
    if WalkTowardState ~= nil and ZombieIdleState ~= nil and type(zombie.getCurrentState) == "function"
            and zombie:getCurrentState() == WalkTowardState.instance() then
        zombie:changeState(ZombieIdleState.instance())
        horde.tkState(zombie)
    end
    pcall(horde.turnToward, zombie, prey)
    row.streak = 0
    Dir.count("dirSteered")
    return true
end

function Dir.sample(zombie, now, state)
    local probe, steer = Dir.on("zombiedir_probe"), Dir.on("zombiedir_steer")
    if not probe and not steer then return false end
    local horde = ProjectALife.HordeRelations
    local memory = horde.chaseOf(zombie)
    local prey = memory ~= nil and memory.kind == "actor" and memory.prey or nil
    if prey == nil then
        Dir.last[zombie] = nil
        return false
    end
    local zx, zy = horde.positionOf(zombie)
    local px, py
    if horde.tk.zombie == zombie then px, py = horde.preyPos(prey) else px, py = horde.positionOf(prey) end
    if zx == nil or px == nil then return false end
    local row = Dir.last[zombie]
    if row == nil or row.prey ~= prey or now < row.atMs then
        Dir.last[zombie] = { prey = prey, atMs = now, x = zx, y = zy, streak = 0 }
        return false
    end
    if state == "turnalerted" then
        if row.alerting ~= true then
            row.alerting = true
            Dir.count("dirAlerts")
            horde.noteReason("dirAlertNative", Dir.nativeKind(zombie, horde))
        end
    else
        row.alerting = nil
    end
    local span = now - row.atMs
    if span < Dir.data.sampleMs then return false end
    local fromX, fromY = row.x, row.y
    row.atMs, row.x, row.y = now, zx, zy
    if span > Dir.data.maxWindowMs then
        row.streak = 0
        return false
    end
    local numbers = Dir.data
    local tx, ty = px - fromX, py - fromY
    local gap = math.sqrt(tx * tx + ty * ty)
    if gap > numbers.nearTiles or gap < numbers.contactTiles then
        row.streak = 0
        return false
    end
    local skip = Dir.quiet(zombie, horde, state, now)
    if skip ~= nil then
        row.streak = 0
        horde.noteReason("dirSkipped", skip)
        return false
    end
    Dir.count("dirSamples")
    local mx, my = zx - fromX, zy - fromY
    local moved = math.sqrt(mx * mx + my * my)
    local moveDot = nil
    if moved >= numbers.minMoveTiles then moveDot = (mx * tx + my * ty) / (moved * gap) end
    local okFace, faceDot = pcall(Dir.faceDot, zombie, tx, ty, gap)
    if not okFace then faceDot = nil end
    row.faceNow, row.faceAtMs = faceDot, now
    local awayMove = moveDot ~= nil and moveDot < numbers.awayCos
    local awayFace = faceDot ~= nil and faceDot < numbers.awayCos
    if awayFace then Dir.count("dirAwayFace") end
    if not awayMove then
        row.streak = 0
        return false
    end
    local speed = moved / (span / 1000)
    Dir.count("dirAwayMove")
    if speed >= numbers.fastTilesPerSecond then Dir.count("dirAwayFast") end
    if not row.everAway then
        row.everAway = true
        Dir.count("dirAwayZombies")
    end
    row.streak = row.streak + 1
    row.gap, row.moveDot, row.faceDot, row.speed, row.state = gap, moveDot, faceDot, speed, state
    row.cause = Dir.goalCause(zombie, horde, px, py)
    row.native = Dir.nativeKind(zombie, horde)
    row.awayAtMs, row.atMs = now, now
    horde.noteReason("dirAwayCause", row.cause)
    horde.noteReason("dirAwayState", state ~= "" and state or "none")
    horde.noteReason("dirAwayNative", row.native)
    row.steered = false
    if steer and row.streak >= numbers.streakNeeded and row.cause ~= "path_ok" and Dir.steerable[state] == true then
        row.steered = Dir.steer(zombie, prey, row, now)
    end
    if probe then Dir.record(zombie, prey, row) end
    return true
end

function Dir.noteSwitch(zombie, oldPrey, newPrey, heldMs)
    if not Dir.on("zombiedir_probe") then return false end
    local horde = ProjectALife.HordeRelations
    local zx, zy = horde.positionOf(zombie)
    local ax, ay = horde.positionOf(oldPrey)
    local bx, by = horde.positionOf(newPrey)
    if zx == nil or ax == nil or bx == nil then return false end
    Dir.count("dirSwitches")
    local dax, day, dbx, dby = ax - zx, ay - zy, bx - zx, by - zy
    local la, lb = math.sqrt(dax * dax + day * day), math.sqrt(dbx * dbx + dby * dby)
    if la < 0.05 or lb < 0.05 then return false end
    if (dax * dbx + day * dby) / (la * lb) < Dir.data.flipCos then
        Dir.count("dirFlips")
        if heldMs < 3000 then Dir.count("dirFlipsFast") end
        return true
    end
    return false
end

function Dir.flipHeld(look, prey, pick)
    if not Dir.on("zombiedir_flip") then return false end
    if prey == nil or pick == nil or pick.hit == true or look.freshHit == true then return false end
    if prey.kind ~= "actor" or pick.kind ~= "actor" then return false end
    local held, score = prey.score, pick.score
    if held == nil or score == nil or held <= 0 then return false end
    local ax, ay, bx, by = prey.x - look.zx, prey.y - look.zy, pick.x - look.zx, pick.y - look.zy
    local la, lb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
    if la < 0.05 or lb < 0.05 then return false end
    if (ax * bx + ay * by) / (la * lb) >= Dir.data.flipCos then return false end
    if score >= held * Dir.data.flipRatio then return false end
    Dir.count("dirFlipHeld")
    return true
end

function Dir.liveCounts(now)
    local tracked, moving, facing = 0, 0, 0
    local window = Dir.data.liveMs
    for _, row in pairs(Dir.last) do
        tracked = tracked + 1
        if row.awayAtMs ~= nil and now - row.awayAtMs <= window then moving = moving + 1 end
        if row.faceNow ~= nil and row.faceNow < Dir.data.awayCos and row.faceAtMs ~= nil
                and now - row.faceAtMs <= window then
            facing = facing + 1
        end
    end
    return tracked, moving, facing
end

function Dir.lines(now, lines)
    if not Dir.on("zombiedir_probe") and not Dir.on("zombiedir_steer") then return end
    local metrics = ProjectALife.HordeRelations.metrics
    local tracked, moving, facing = Dir.liveCounts(now)
    lines[#lines + 1] = string.format(
        "[ALIFE-ZFIGHT] zombiedir samples=%d awayMove=%d awayFace=%d awayFast=%d zombies=%d steered=%d alerts=%d flips=%d flipHeld=%d live tracked=%d movingAway=%d facingAway=%d",
        metrics.dirSamples or 0, metrics.dirAwayMove or 0, metrics.dirAwayFace or 0, metrics.dirAwayFast or 0,
        metrics.dirAwayZombies or 0, metrics.dirSteered or 0, metrics.dirAlerts or 0, metrics.dirFlips or 0,
        metrics.dirFlipHeld or 0,
        tracked, moving, facing)
    local total = math.min(Dir.ringCount, Dir.data.ringSize)
    local shown = 0
    for back = 0, total - 1 do
        if shown >= Dir.data.lineRows then break end
        local at = ((Dir.ringCount - 1 - back) % Dir.data.ringSize) + 1
        local event = Dir.ring[at]
        if event ~= nil then
            shown = shown + 1
            lines[#lines + 1] = string.format(
                "[ALIFE-ZFIGHT] zombiedir ev -%dms zid=%s prey=%s gap=%.1f move=%.2f face=%s speed=%.2f state=%s cause=%s native=%s steered=%s",
                math.max(0, now - event.atMs), tostring(event.zid), tostring(event.prey), event.gap or 0, event.move or 0,
                event.face ~= nil and string.format("%.2f", event.face) or "?", event.speed or 0,
                event.state ~= "" and tostring(event.state) or "none", tostring(event.cause), tostring(event.native),
                tostring(event.steered))
        end
    end
end

function Dir.reset()
    Dir.last = setmetatable({}, { __mode = "k" })
    Dir.ring, Dir.ringCount = {}, 0
    Dir.window = { atMs = nil, count = 0 }
end

return Dir
