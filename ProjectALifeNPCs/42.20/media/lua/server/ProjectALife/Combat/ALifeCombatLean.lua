require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeCombatPack"
require "ProjectALife/Combat/ALifeLineOfFire"
require "ProjectALife/Combat/ALifeCoverAct"

ProjectALife = ProjectALife or {}

local Lean = {
    states = setmetatable({}, { __mode = "k" }),
    probe = {},
    adapters = {},
    nextAtMs = 0,
    sweepId = 0,
    settings = { sweepMs = 250, minTiles = 3, maxTiles = 40, enterMs = 400, exitMs = 400,
        holdMinMs = 2200, holdSpanMs = 2200, coolMinMs = 1800, coolSpanMs = 2400, retryMs = 1500,
        blockedExitMs = 600, budget = 6, axis = 0.38, rackPauseMs = 1600 },
    busyPhases = { reload = true, reload_rack = true, switch = true, draw = true, draw_reach = true, unjam = true,
        jammed = true, cycle_action = true, land = true },
    readyPhases = { aim = true, windup = true, cover = true, recovery = true },
    metrics = { sweeps = 0, tried = 0, started = 0, holds = 0, shots = 0, exits = 0, aborted = 0, byStance = {},
        refusals = {}, exitsBy = {}, paused = 0, resumed = 0, zombies = 0, faults = 0, lowCrouch = 0 },
}
ProjectALife.CombatLean = Lean

function Lean.nowMs()
    if type(Lean.adapters.nowMs) == "function" then return tonumber(Lean.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Lean.roll(span)
    if span <= 0 or type(ZombRand) ~= "function" then return 0 end
    return ZombRand(span + 1)
end

function Lean.count(map, key)
    map[key] = (map[key] or 0) + 1
end

function Lean.on()
    local pack = ProjectALife.CombatPack
    return pack ~= nil and pack.assets() and pack.on("animlean_peek")
end

function Lean.drives(shell)
    if type(Lean.adapters.drives) == "function" then return Lean.adapters.drives(shell) == true end
    local fence = ProjectALife.AIFence
    return fence ~= nil and type(fence.drivesBody) == "function" and fence.drivesBody(shell) == true
end

function Lean.dataOf(shell)
    if shell == nil or type(shell.hasModData) ~= "function" or shell:hasModData() ~= true then return nil end
    return shell:getModData()
end

function Lean.klassOf(data)
    if type(data) ~= "table" or data.ProjectALifeWeaponHeld ~= true then return nil end
    local class = ProjectALife.Animations.weaponClassOf(data)
    if class == "rifle" or class == "handgun" then return class end
    return nil
end

function Lean.stanceOf(shell)
    local pose = ProjectALife.CoverAct.stanceOf(shell)
    if pose == "stand" then return "stand" end
    if pose == "crouch" or pose == "kneel" or pose == "sneak" then return "crouch" end
    return nil
end

function Lean.engagement(uid)
    local perception = ProjectALife.Perception
    local held = perception ~= nil and type(perception.engagements) == "table" and perception.engagements[uid] or nil
    if type(held) ~= "table" or held.target == nil then return nil, nil end
    return held.target, held.kind
end

function Lean.heavy(data)
    if type(data) ~= "table" or data.ProjectALifeJuggernaut ~= true then return false end
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("juggfix_anims") == true
end

function Lean.blocked(shell, data, now)
    if type(shell.isDead) == "function" and shell:isDead() then return "dead" end
    if type(shell.getVehicle) == "function" and shell:getVehicle() ~= nil then return "vehicle" end
    local animations = ProjectALife.Animations
    if animations.bodyDown(shell) then return "down" end
    if animations.dragLocked(shell) then return "dragging" end
    local traversal = ProjectALife.ObstacleTraversal
    if traversal ~= nil and type(traversal.inClip) == "function" and traversal.inClip(shell) then return "climbing" end
    if data.ProjectALifeInjured ~= nil or (tonumber(data.ProjectALifeDownedUntilMs) or 0) > now then return "injured" end
    if (tonumber(data.ProjectALifeHoldFireUntilMs) or 0) > now or (tonumber(data.ProjectALifeTalkHoldUntilMs) or 0) > now then
        return "hold_fire"
    end
    if data.ProjectALifeConduct == "sniper" then return "sniper" end
    if Lean.heavy(data) then return "heavy" end
    if (type(shell.isMoving) == "function" and shell:isMoving() == true) or data.ProjectALifePathActive == true then
        return "moving"
    end
    local phase = tostring(data.ProjectALifeCombatPhase or "")
    if Lean.busyPhases[phase] == true then return "busy" end
    if Lean.readyPhases[phase] ~= true
            and not (ProjectALife.CombatBeh ~= nil and ProjectALife.CombatBeh.peeking(shell, phase, now)) then
        return "phase"
    end
    if Lean.klassOf(data) == nil then return "weapon" end
    return nil
end

function Lean.stepOf(ux, uy)
    local axis = Lean.settings.axis
    local sx, sy = 0, 0
    if ux > axis then sx = 1 elseif ux < -axis then sx = -1 end
    if uy > axis then sy = 1 elseif uy < -axis then sy = -1 end
    return sx, sy
end

function Lean.unit(x, y)
    local length = math.sqrt(x * x + y * y)
    if length < 0.0001 then return 0, 0, 0 end
    return x / length, y / length, length
end

function Lean.edgeOpen(a, b)
    if a == nil or b == nil then return false end
    if a:isBlockedTo(b) == true or b:isBlockedTo(a) == true then return false end
    if a:isWallTo(b) == true or b:isWallTo(a) == true then return false end
    if a:isWindowTo(b) == true or b:isWindowTo(a) == true then return false end
    if a:isHoppableTo(b) == true or b:isHoppableTo(a) == true then return false end
    return true
end

function Lean.pathOpen(cell, x, y, dx, dy, z)
    local here = cell:getGridSquare(x, y, z)
    local there = cell:getGridSquare(x + dx, y + dy, z)
    if here == nil or there == nil then return false end
    if dx == 0 or dy == 0 then return Lean.edgeOpen(here, there) end
    local viaX = cell:getGridSquare(x + dx, y, z)
    local viaY = cell:getGridSquare(x, y + dy, z)
    return (Lean.edgeOpen(here, viaX) and Lean.edgeOpen(viaX, there))
        or (Lean.edgeOpen(here, viaY) and Lean.edgeOpen(viaY, there))
end

function Lean.solidAt(square)
    if square == nil then return true end
    if square:isSolid() == true or square:isSolidTrans() == true then return true end
    if square:getTree() ~= nil then return true end
    return square:getVehicleContainer() ~= nil
end

function Lean.coverAt(cell, x, y, dx, dy, z)
    if dx == 0 and dy == 0 then return false end
    if not Lean.pathOpen(cell, x, y, dx, dy, z) then return true end
    return Lean.solidAt(cell:getGridSquare(x + dx, y + dy, z))
end

function Lean.edgeHigh(a, b)
    if a == nil or b == nil then return true end
    return a:isWallTo(b) == true or b:isWallTo(a) == true or a:isWindowTo(b) == true or b:isWindowTo(a) == true
end

function Lean.highAt(cell, x, y, dx, dy, z)
    local there = cell:getGridSquare(x + dx, y + dy, z)
    if there == nil or there:isSolid() == true or there:getTree() ~= nil then return true end
    local here = cell:getGridSquare(x, y, z)
    if dx == 0 or dy == 0 then return Lean.edgeHigh(here, there) end
    local viaX, viaY = cell:getGridSquare(x + dx, y, z), cell:getGridSquare(x, y + dy, z)
    return (Lean.edgeHigh(here, viaX) or Lean.edgeHigh(viaX, there)) and (Lean.edgeHigh(here, viaY) or Lean.edgeHigh(viaY, there))
end

function Lean.lowCover(cell, x, y, z, offsets)
    local any = false
    for index = 1, #offsets, 2 do
        local dx, dy = offsets[index], offsets[index + 1]
        if Lean.coverAt(cell, x, y, dx, dy, z) then
            if Lean.highAt(cell, x, y, dx, dy, z) then return false end
            any = true
        end
    end
    return any
end

function Lean.lineFrom(shell, target, ox, oy)
    local probe = Lean.probe
    probe.shell, probe.x, probe.y = shell, ox, oy
    local clear = ProjectALife.LineOfFire.plainBoundary(shell, target, false)
    probe.shell, probe.x, probe.y = nil, nil, nil
    return clear == true
end

function Lean.sideOrder(uid, coverLeft, coverRight)
    if coverLeft and not coverRight then return "right", "left" end
    if coverRight and not coverLeft then return "left", "right" end
    local text, sum = tostring(uid or ""), 0
    for index = 1, #text do sum = sum + string.byte(text, index) end
    if sum % 2 == 0 then return "left", "right" end
    return "right", "left"
end

function Lean.pick(shell, target, uid)
    if type(getCell) ~= "function" or type(target.getX) ~= "function" then return nil, "no_cell" end
    local cell = getCell()
    if cell == nil then return nil, "no_cell" end
    local sx, sy = shell:getX(), shell:getY()
    local fx, fy, distance = Lean.unit(target:getX() - sx, target:getY() - sy)
    local settings = Lean.settings
    if distance < settings.minTiles or distance > settings.maxTiles then return nil, "range" end
    local x, y, z = math.floor(sx), math.floor(sy), math.floor(shell:getZ())
    local frontX, frontY = Lean.stepOf(fx, fy)
    local steps = {
        left = { Lean.stepOf(fy, -fx) },
        right = { Lean.stepOf(-fy, fx) },
    }
    local lx, ly = Lean.unit(fx + fy, fy - fx)
    local rx, ry = Lean.unit(fx - fy, fy + fx)
    local frontLeftX, frontLeftY = Lean.stepOf(lx, ly)
    local frontRightX, frontRightY = Lean.stepOf(rx, ry)
    local coverFront = Lean.coverAt(cell, x, y, frontX, frontY, z)
    local coverLeft = Lean.coverAt(cell, x, y, frontLeftX, frontLeftY, z)
        or Lean.coverAt(cell, x, y, steps.left[1], steps.left[2], z)
    local coverRight = Lean.coverAt(cell, x, y, frontRightX, frontRightY, z)
        or Lean.coverAt(cell, x, y, steps.right[1], steps.right[2], z)
    if not (coverFront or coverLeft or coverRight) then return nil, "no_cover" end
    local first, second = Lean.sideOrder(uid, coverLeft, coverRight)
    for _, side in ipairs({ first, second }) do
        local dx, dy = steps[side][1], steps[side][2]
        if (dx ~= 0 or dy ~= 0) and Lean.pathOpen(cell, x, y, dx, dy, z)
                and not Lean.solidAt(cell:getGridSquare(x + dx, y + dy, z)) then
            local ox, oy = x + dx + 0.5, y + dy + 0.5
            if Lean.lineFrom(shell, target, ox, oy) then
                local low = Lean.lowCover(cell, x, y, z, { frontX, frontY, frontLeftX, frontLeftY, frontRightX, frontRightY,
                    steps.left[1], steps.left[2], steps.right[1], steps.right[2] })
                return { side = side, x = ox, y = oy, low = low }
            end
        end
    end
    return nil, "no_side"
end

function Lean.origin(shell, forSight)
    if shell == nil or forSight == true or forSight == "melee" then return nil end
    local probe = Lean.probe
    if probe.shell ~= nil and probe.shell == shell then return probe.x, probe.y end
    local st = Lean.states[shell]
    if st == nil or (st.phase ~= "enter" and st.phase ~= "hold") or not Lean.on() then return nil end
    return st.ox, st.oy
end

function Lean.idOf(st, phase)
    return ProjectALife.CombatPack.leanId(st.stance, st.klass, st.side, phase)
end

function Lean.active(shell)
    local st = shell ~= nil and Lean.states[shell] or nil
    return st ~= nil and st.phase ~= nil
end

function Lean.readyPreset(shell)
    local st = shell ~= nil and Lean.states[shell] or nil
    if st == nil or (st.phase ~= "enter" and st.phase ~= "hold") or not Lean.on() then
        local knee = ProjectALife.CombatKnee
        if knee ~= nil then return knee.readyPreset(shell) end
        return nil
    end
    return Lean.idOf(st, "hold")
end

function Lean.shotPreset(shell)
    local st = shell ~= nil and Lean.states[shell] or nil
    if st == nil or (st.phase ~= "enter" and st.phase ~= "hold") or not Lean.on() then
        local knee = ProjectALife.CombatKnee
        if knee ~= nil then return knee.shotPreset(shell) end
        return nil
    end
    Lean.metrics.shots = Lean.metrics.shots + 1
    return Lean.idOf(st, "shot")
end

function Lean.readyFor(shell, target)
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.readyPresetFor) ~= "function" or type(shell.getPrimaryHandItem) ~= "function" then
        return nil
    end
    local ok, preset = pcall(combat.readyPresetFor, shell, shell:getPrimaryHandItem(), target)
    if ok and type(preset) == "string" then return preset end
    return nil
end

function Lean.settle(shell, target)
    local animations = ProjectALife.Animations
    local pack = ProjectALife.CombatPack
    if animations.fallback[shell] ~= nil and pack.isLean(animations.fallback[shell]) then animations.fallback[shell] = nil end
    if not pack.isLean(animations.current[shell]) then return false end
    local ready = Lean.readyFor(shell, target)
    if ready ~= nil and not pack.isLean(ready) and animations.apply(shell, ready) == true then return true end
    return animations.clear(shell)
end

function Lean.cool(st, now)
    st.phase, st.pausedSince = nil, nil
    st.nextAtMs = now + Lean.settings.coolMinMs + Lean.roll(Lean.settings.coolSpanMs)
end

function Lean.abort(shell, st, reason, now)
    Lean.metrics.aborted = Lean.metrics.aborted + 1
    Lean.count(Lean.metrics.exitsBy, reason)
    Lean.cool(st, now)
    Lean.settle(shell, st.target)
end

function Lean.exit(shell, st, reason, now)
    local animations = ProjectALife.Animations
    Lean.metrics.exits = Lean.metrics.exits + 1
    Lean.count(Lean.metrics.exitsBy, reason)
    st.phase = "exit"
    st.untilMs = now + Lean.settings.exitMs
    local ready = Lean.readyFor(shell, st.target)
    if animations.apply(shell, Lean.idOf(st, "exit")) == true then
        if ready ~= nil and not ProjectALife.CombatPack.isLean(ready) then
            animations.fallback[shell] = ready
        else
            animations.fallback[shell] = nil
        end
        return true
    end
    Lean.cool(st, now)
    Lean.settle(shell, st.target)
    return false
end

function Lean.racking(data, st, reason)
    if not ProjectALife.CombatPack.on("leanfix_rack_hold") then return false end
    local phase = data.ProjectALifeCombatPhase
    if reason == "busy" then return phase == "cycle_action" end
    return reason == "phase" and phase == "approach" and st.pausedSince ~= nil
        and ProjectALife.CombatPack.on("leanfix2_rack_approach")
end

function Lean.pause(shell, st, now)
    if st.pausedSince == nil then
        st.pausedSince = now
        Lean.metrics.paused = Lean.metrics.paused + 1
    elseif now - st.pausedSince > Lean.settings.rackPauseMs then
        return Lean.abort(shell, st, "busy", now)
    end
    return false
end

function Lean.resume(shell, st, now)
    if st.phase == "enter" then
        st.untilMs = now + st.holdMs
        Lean.metrics.holds = Lean.metrics.holds + 1
    else
        st.untilMs = st.untilMs + (now - st.pausedSince)
    end
    st.phase, st.pausedSince = "hold", nil
    if ProjectALife.Animations.apply(shell, Lean.idOf(st, "hold")) ~= true then return "apply" end
    ProjectALife.Animations.fallback[shell] = Lean.idOf(st, "hold")
    Lean.metrics.resumed = Lean.metrics.resumed + 1
    return nil
end

function Lean.start(uid, shell, data, st, now)
    local metrics = Lean.metrics
    local target, kind = Lean.engagement(uid)
    if kind == "zombie" then
        metrics.zombies = metrics.zombies + 1
        if ProjectALife.CombatPack.on("leanfix_zombies") then kind = "zombie_row" end
    end
    if target == nil or kind == "zombie" or kind == "animal" then return "no_target" end
    local knee = ProjectALife.CombatKnee
    if knee ~= nil and knee.active(shell) then return "kneeling" end
    local stance = Lean.stanceOf(shell)
    if stance == nil then return "stance" end
    metrics.tried = metrics.tried + 1
    local spot, why = Lean.pick(shell, target, uid)
    if spot == nil then return why end
    if spot.low == true and stance == "stand" and ProjectALife.CombatPack.on("leanfix2_low_crouch") then
        stance = "crouch"
        metrics.lowCrouch = metrics.lowCrouch + 1
    end
    st.stance, st.klass, st.side, st.ox, st.oy, st.target = stance, Lean.klassOf(data), spot.side, spot.x, spot.y, target
    local animations = ProjectALife.Animations
    if animations.apply(shell, Lean.idOf(st, "enter")) ~= true then return "apply" end
    animations.fallback[shell] = Lean.idOf(st, "hold")
    st.phase = "enter"
    st.untilMs = now + Lean.settings.enterMs
    st.holdMs = Lean.settings.holdMinMs + Lean.roll(Lean.settings.holdSpanMs)
    st.blockedSince, st.pausedSince = nil, nil
    metrics.started = metrics.started + 1
    Lean.count(metrics.byStance, stance .. "_" .. st.klass .. "_" .. spot.side)
    return nil
end

function Lean.live(shell, data, st, now)
    local pack = ProjectALife.CombatPack
    local animations = ProjectALife.Animations
    local reason = Lean.blocked(shell, data, now)
    if reason ~= nil and Lean.racking(data, st, reason) then return Lean.pause(shell, st, now) end
    if reason == nil and st.pausedSince ~= nil then reason = Lean.resume(shell, st, now) end
    if reason == nil and not pack.isLean(animations.current[shell]) then reason = "replaced" end
    local target = Lean.engagement(st.uid)
    if reason == nil and (target == nil or target ~= st.target) then reason = "target" end
    if reason ~= nil then
        if reason == "target" or reason == "phase" then return Lean.exit(shell, st, reason, now) end
        return Lean.abort(shell, st, reason, now)
    end
    if st.phase == "enter" then
        if now < st.untilMs then return false end
        if animations.apply(shell, Lean.idOf(st, "hold")) ~= true then return Lean.abort(shell, st, "apply", now) end
        st.phase = "hold"
        st.untilMs = now + st.holdMs
        Lean.metrics.holds = Lean.metrics.holds + 1
        return true
    end
    if not ProjectALife.LineOfFire.plainBoundary(shell, st.target, false) then
        st.blockedSince = st.blockedSince or now
        if now - st.blockedSince >= Lean.settings.blockedExitMs then return Lean.exit(shell, st, "blocked", now) end
    else
        st.blockedSince = nil
    end
    if now >= st.untilMs then return Lean.exit(shell, st, "done", now) end
    return false
end

function Lean.step(uid, shell, data, st, now, budget)
    if st.phase == "enter" or st.phase == "hold" then return Lean.live(shell, data, st, now) end
    local animations = ProjectALife.Animations
    local pack = ProjectALife.CombatPack
    if st.phase == "exit" then
        if now < st.untilMs then return false end
        Lean.cool(st, now)
        if pack.isLean(animations.current[shell]) then Lean.settle(shell, st.target) end
        return true
    end
    if pack.isLean(animations.current[shell]) then Lean.settle(shell, st.target) end
    local held = data.ProjectALifeHeldBump
    if type(held) == "string" and string.sub(held, 1, 15) == "ALifeCombatLean" and not pack.isLean(animations.current[shell]) then
        data.ProjectALifeHeldBump = nil
    end
    if now < (st.nextAtMs or 0) or budget.left <= 0 then return false end
    local reason = Lean.blocked(shell, data, now)
    if reason == nil then
        budget.left = budget.left - 1
        reason = Lean.start(uid, shell, data, st, now)
    end
    if reason ~= nil then
        Lean.count(Lean.metrics.refusals, reason)
        st.nextAtMs = now + Lean.settings.retryMs
        return false
    end
    return true
end

function Lean.forget(shell)
    local st = Lean.states[shell]
    Lean.states[shell] = nil
    if st ~= nil and st.phase ~= nil then pcall(Lean.settle, shell, st.target) end
end

function Lean.sweep(now)
    now = tonumber(now) or Lean.nowMs()
    if now < Lean.nextAtMs then return 0 end
    Lean.nextAtMs = now + Lean.settings.sweepMs
    local watchdog = ProjectALife.Watchdog
    local on = Lean.on()
    if not on then
        for shell in pairs(Lean.states) do Lean.forget(shell) end
        return 0
    end
    if watchdog == nil or type(watchdog.bindings) ~= "table" then return 0 end
    Lean.sweepId = Lean.sweepId + 1
    local id, work = Lean.sweepId, 0
    local budget = { left = Lean.settings.budget }
    for uid, binding in pairs(watchdog.bindings) do
        local shell = type(binding) == "table" and binding.shell or nil
        local data = shell ~= nil and Lean.dataOf(shell) or nil
        if data ~= nil and Lean.drives(shell) then
            local st = Lean.states[shell]
            local phase = data.ProjectALifeCombatPhase
            local engaged = phase ~= nil and phase ~= "idle" and phase ~= "aborted" and phase ~= ""
            if st ~= nil and st.uid ~= uid then
                Lean.forget(shell)
                st = nil
            end
            if st ~= nil or engaged then
                if st == nil then
                    st = { uid = uid, nextAtMs = 0 }
                    Lean.states[shell] = st
                end
                st.seen = id
                work = work + 1
                local ok, err = pcall(Lean.step, uid, shell, data, st, now, budget)
                if not ok then
                    Lean.metrics.faults = (Lean.metrics.faults or 0) + 1
                    Lean.lastFault = tostring(err)
                end
                if st.phase == nil and not engaged and now >= (st.nextAtMs or 0) then Lean.states[shell] = nil end
            end
        end
    end
    for shell, st in pairs(Lean.states) do
        if st.seen ~= id then Lean.forget(shell) end
    end
    Lean.metrics.sweeps = Lean.metrics.sweeps + 1
    return work
end

function Lean.onTick()
    Lean.sweep(Lean.nowMs())
end

function Lean.reset()
    Lean.states = setmetatable({}, { __mode = "k" })
    Lean.nextAtMs, Lean.sweepId = 0, 0
    Lean.probe = {}
    for key, value in pairs(Lean.metrics) do
        if type(value) == "table" then Lean.metrics[key] = {} else Lean.metrics[key] = 0 end
    end
end

function Lean.flat(map)
    local parts = {}
    for key, value in pairs(map) do parts[#parts + 1] = key .. "=" .. value end
    table.sort(parts)
    if #parts == 0 then return "-" end
    return table.concat(parts, ",")
end

function Lean.qaLine()
    local m = Lean.metrics
    return "[ALIFE-QA] CombatLean: tried=" .. m.tried .. " started=" .. m.started .. " holds=" .. m.holds
        .. " shots=" .. m.shots .. " exits=" .. m.exits .. " aborted=" .. m.aborted
        .. " byStance=" .. Lean.flat(m.byStance) .. " refused=" .. Lean.flat(m.refusals) .. " exitBy=" .. Lean.flat(m.exitsBy)
        .. " paused=" .. m.paused .. " resumed=" .. m.resumed .. " zombies=" .. m.zombies .. " faults=" .. m.faults
        .. " lowCrouch=" .. m.lowCrouch .. " lastFault=" .. string.sub(tostring(Lean.lastFault or "-"), 1, 120)
end

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeCombatLean", Lean.onTick) else Events.OnTick.Add(Lean.onTick) end
end

return Lean
