require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Combat/ALifeStancePolicy"
require "ProjectALife/Combat/ALifeSuppression"
require "ProjectALife/Combat/ALifeLineOfFire"
require "ProjectALife/Combat/ALifeCoverAct"
require "ProjectALife/Experimental/ALifeAnimationLab"

ProjectALife = ProjectALife or {}

local Driver = {
    states = setmetatable({}, { __mode = "k" }),
    classes = {},
    ctx = {},
    sweepId = 0,
    nextAtMs = 0,
    adapters = {},
    busyPhases = { reload = true, reload_rack = true, switch = true, draw = true, draw_reach = true, unjam = true,
        jammed = true, cycle_action = true, land = true },
    firingPhases = { aim = true, windup = true },
    restPhases = { recovery = true, cover = true },
    metrics = { sweeps = 0, bodies = 0, enters = 0, changes = 0, releases = 0, refused = 0, forcedDown = 0, forcedUp = 0,
        lowMs = 0, byGroup = {}, byReason = {}, blockedBy = {}, refusals = {}, why = {}, byClass = {} },
}
ProjectALife.StanceDriver = Driver

local Policy = ProjectALife.StancePolicy

function Driver.nowMs()
    if type(Driver.adapters.nowMs) == "function" then return tonumber(Driver.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Driver.active()
    local lab = ProjectALife.AnimationLab
    if lab == nil or not lab.enabled() then return false end
    return Policy.on("stance_combat") or Policy.on("stance_prone_range") or Policy.on("stance_bound") or Policy.on("stance_cover")
        or Policy.on("stance2_engage") or Policy.on("stance2_melee") or Policy.on("stance2_handgun")
end

function Driver.reset()
    Driver.states = setmetatable({}, { __mode = "k" })
    Driver.classes = {}
    Driver.nextAtMs = 0
    for key in pairs(Driver.metrics) do
        if type(Driver.metrics[key]) == "table" then Driver.metrics[key] = {} else Driver.metrics[key] = 0 end
    end
end

function Driver.count(map, key)
    map[key] = (map[key] or 0) + 1
end

function Driver.dataOf(shell)
    local kinds = ProjectALife.BodyKind
    if kinds ~= nil and kinds.on == true and kinds.stamp ~= nil and shell ~= nil and type(shell.hasModData) == "function" then return kinds.data(shell) end
    if shell == nil or type(shell.hasModData) ~= "function" or shell:hasModData() ~= true then return nil end
    return shell:getModData()
end

function Driver.recordOf(uid)
    local registry = ProjectALife.ActorRegistry
    if registry == nil then return nil end
    local look = registry.peek or registry.read
    if type(look) ~= "function" then return nil end
    return look(uid)
end

function Driver.groupFor(uid, now)
    local held = Driver.classes[uid]
    if held ~= nil and now < held.untilMs then return held.group, held.record end
    local record = Driver.recordOf(uid)
    local group = "default"
    if type(Driver.adapters.group) == "function" then
        group = Driver.adapters.group(uid, record) or group
    elseif record ~= nil then
        local fear = ProjectALife.ModuleFear
        if fear ~= nil and type(fear.memberClass) == "function" then
            local ok, class = pcall(fear.memberClass, record)
            if ok then group = Policy.groupOf(class) end
        end
    end
    held = held or {}
    held.group, held.record, held.untilMs = group, record, now + 30000
    held.lowGroup = Policy.lowMoveGroup(record, group)
    Driver.classes[uid] = held
    return group, record
end

function Driver.engagement(uid)
    local perception = ProjectALife.Perception
    local held = perception ~= nil and type(perception.engagements) == "table" and perception.engagements[uid] or nil
    if type(held) ~= "table" or held.target == nil then return nil end
    return held
end

function Driver.distanceTo(shell, target)
    if shell == nil or target == nil or type(target.getX) ~= "function" then return nil end
    local dx, dy = shell:getX() - target:getX(), shell:getY() - target:getY()
    return math.sqrt(dx * dx + dy * dy)
end

function Driver.inDoorway(shell)
    local square = type(shell.getCurrentSquare) == "function" and shell:getCurrentSquare() or nil
    if square == nil or type(square.getRoom) ~= "function" or square:getRoom() == nil then return false end
    if type(getCell) ~= "function" or type(square.getDoorTo) ~= "function" then return false end
    local cell = getCell()
    if cell == nil then return false end
    local x, y, z = square:getX(), square:getY(), square:getZ()
    local steps = Driver.steps or { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    Driver.steps = steps
    for index = 1, 4 do
        local other = cell:getGridSquare(x + steps[index][1], y + steps[index][2], z)
        if other ~= nil and square:getDoorTo(other) ~= nil then return true end
    end
    return false
end

function Driver.blocked(shell, data, st, now)
    if type(shell.isDead) == "function" and shell:isDead() then return "dead" end
    if type(shell.getVehicle) == "function" and shell:getVehicle() ~= nil then return "vehicle" end
    if type(shell.isOnFloor) == "function" and shell:isOnFloor() then return "floor" end
    local traversal = ProjectALife.ObstacleTraversal
    if traversal ~= nil and type(traversal.inClip) == "function" and traversal.inClip(shell) then return "climbing" end
    local animations = ProjectALife.Animations
    if animations ~= nil and type(animations.dragLocked) == "function" and animations.dragLocked(shell) then return "dragging" end
    if (tonumber(data.ProjectALifeDownedUntilMs) or 0) > now then return "downed" end
    if (tonumber(data.ProjectALifeHoldFireUntilMs) or 0) > now or (tonumber(data.ProjectALifeTalkHoldUntilMs) or 0) > now then
        return "standoff"
    end
    if st.pose == nil and Driver.inDoorway(shell) then return "doorway" end
    return nil
end

function Driver.lowBarrier(shell, target, cells)
    local lof = ProjectALife.LineOfFire
    if lof == nil or type(lof.cells) ~= "function" or type(getCell) ~= "function" then return false end
    local cell = getCell()
    if cell == nil then return false end
    local z = math.floor(shell:getZ())
    local blocked = false
    lof.cells(shell:getX(), shell:getY(), target:getX(), target:getY(), cells, function(x1, y1, x2, y2)
        local a, b = cell:getGridSquare(x1, y1, z), cell:getGridSquare(x2, y2, z)
        if a ~= nil and b ~= nil and lof.hoppableEdge(a, b) then
            blocked = true
            return true
        end
        return nil
    end)
    return blocked
end

function Driver.lineClear(ctx, pose)
    if type(Driver.adapters.lineClear) == "function" then return Driver.adapters.lineClear(ctx, pose) ~= false end
    local shell, target = ctx.shell, ctx.target
    if shell == nil or target == nil then return true end
    if ProjectALife.CoverAct.on("coveract_shot_height") then return ProjectALife.CoverAct.lineClear(shell, target, pose) end
    local cells = pose == "prone" and Policy.limits.lineCells or 1
    return not Driver.lowBarrier(shell, target, cells)
end
Policy.adapters.lineClear = Driver.lineClear
Policy.adapters.ranges = ProjectALife.CoverAct.ranges
Policy.adapters.lowered = ProjectALife.CoverAct.lowered

function Driver.coverFor(st, shell, target, now)
    if now < (st.coverAt or 0) then return st.cover end
    st.coverAt = now + Policy.limits.coverCheckMs
    st.cover = nil
    if target ~= nil and type(Driver.adapters.cover) == "function" then
        st.cover = Driver.adapters.cover(shell, target)
    elseif target ~= nil and Driver.lowBarrier(shell, target, 1) then
        st.cover = "low"
    end
    return st.cover
end

function Driver.track(st, shell, now)
    local x, y = shell:getX(), shell:getY()
    local moved = false
    if st.lastX ~= nil then
        local dx, dy = x - st.lastX, y - st.lastY
        local step = math.sqrt(dx * dx + dy * dy)
        if step > 0.04 then
            moved = true
            if st.moves == nil or (st.stillSince ~= nil and now - st.stillSince >= Policy.limits.settleMs) then st.moves = (st.moves or 0) + 1 end
            st.moved = (st.moved or 0) + step
            st.stillSince = nil
        elseif st.stillSince == nil then
            st.stillSince = now
        elseif now - st.stillSince > 1500 then
            st.moved = 0
        end
    end
    st.lastX, st.lastY = x, y
    st.moving = moved
end

function Driver.sneakSet(shell, on)
    if shell == nil or type(shell.hasModData) ~= "function" or shell:hasModData() ~= true then return false end
    local data = shell:getModData()
    if on then data.ProjectALifeStanceSneak = true else data.ProjectALifeStanceSneak = nil end
    local setter = shell.SetVariable or shell.setVariable
    if type(setter) == "function" then
        local low = on or data.ProjectALifeSneakActive == true
        pcall(setter, shell, "ALifeSneak", low and "true" or "false")
    end
    return true
end

function Driver.traceTag(shell)
    local st = Driver.states[shell]
    if st == nil then return nil end
    return (st.pose or "stand") .. "/" .. tostring(st.lastReason or "-") .. "/" .. tostring(st.group or "-") .. "/" .. tostring(st.klass or "-")
end

function Driver.execute(st, shell, action, pose, reason, hold, now, profile, group)
    local lab = ProjectALife.AnimationLab
    local metrics = Driver.metrics
    if action == "release" then
        local done
        if st.pose == "sneak" then done = Driver.sneakSet(shell, false) else done = lab.release(shell) end
        if done then
            Policy.applied(st, "release", nil, reason, 0, now, profile)
            metrics.releases = metrics.releases + 1
            Driver.count(metrics.byReason, "release:" .. tostring(reason))
        end
        return true
    end
    if pose ~= "sneak" and ProjectALife.Experiments.customAnimsOn() ~= true then pose = "sneak" end
    local ok, why
    if pose == "sneak" then
        if lab.poseOf(shell) ~= nil then lab.dropDynamic(shell) end
        ok, why = Driver.sneakSet(shell, true), "no_data"
    else
        if st.pose == "sneak" then Driver.sneakSet(shell, false) end
        ok, why = lab.setPose(shell, pose)
    end
    if not ok then
        metrics.refused = metrics.refused + 1
        Driver.count(metrics.refusals, tostring(why))
        st.nextChangeAt = now + 2000
        return false
    end
    Policy.applied(st, action, pose, reason, hold, now, profile)
    st.anchorX, st.anchorY = shell:getX(), shell:getY()
    if action == "enter" then metrics.enters = metrics.enters + 1 else metrics.changes = metrics.changes + 1 end
    Driver.count(metrics.byGroup, group .. ":" .. pose)
    Driver.count(metrics.byClass, tostring(st.klass) .. ":" .. pose)
    Driver.count(metrics.byReason, tostring(reason))
    return true
end

function Driver.fill(ctx, uid, shell, data, st, group, now)
    local phase = data.ProjectALifeCombatPhase
    local held = Driver.engagement(uid)
    local target = held ~= nil and held.target or nil
    local kind = held ~= nil and held.kind or nil
    ctx.uid, ctx.group, ctx.shell, ctx.target = uid, group, shell, target
    ctx.supp = ProjectALife.Suppression.value(uid, now)
    local class = ProjectALife.Animations.weaponClassOf(data)
    if data.ProjectALifeWeaponHeld == true then
        ctx.klass = class
    elseif class == nil or class == "melee" or class == "spear" then
        ctx.klass = "unarmed"
    else
        ctx.klass = nil
    end
    ctx.rifle = ctx.klass == "rifle"
    ctx.kind, ctx.phase = kind, phase
    ctx.away = now < (tonumber(data.ProjectALifeAwayRunUntilMs) or 0)
    if not ctx.away and ProjectALife.CombatKite ~= nil then ctx.away = ProjectALife.CombatKite.standUp(shell, data, now) end
    local hitAt = tonumber(data.ProjectALifeLastHitAtMs)
    ctx.hitRecent = hitAt ~= nil and now >= hitAt and now - hitAt <= Policy.stance2.hitMs
    ctx.human = kind ~= nil and kind ~= "zombie" and kind ~= "animal"
    ctx.distance = target ~= nil and Driver.distanceTo(shell, target) or nil
    local nearTiles = Policy.on("stance2_engage") and Policy.stance2.zombieMin or Policy.limits.zombieStand
    ctx.zombieNear = kind == "zombie" and ctx.distance ~= nil and ctx.distance < nearTiles
    local active = phase ~= nil and phase ~= "idle" and phase ~= "aborted" and phase ~= ""
    ctx.inPosition = active and (Driver.firingPhases[phase] == true or Driver.restPhases[phase] == true)
    ctx.firing = active and Driver.firingPhases[phase] == true
    ctx.keepLow = active and Driver.busyPhases[phase] == true
    ctx.cover = nil
    if ctx.inPosition and ctx.human then ctx.cover = Driver.coverFor(st, shell, target, now) end
    ctx.terrain = ProjectALife.CoverAct.terrainOf(shell, st, now)
    ctx.settled = st.stillSince ~= nil and now - st.stillSince >= Policy.limits.settleMs
    ctx.noProne = now < (st.noProneUntil or 0)
    ctx.moving, ctx.pace, ctx.grip = st.moving == true, data.ProjectALifePace, data.ProjectALifeGrip
    ctx.juggernaut = data.ProjectALifeJuggernaut == true
    local cached = Driver.classes[uid]
    ctx.lowGroup = cached ~= nil and cached.lowGroup or group
    ctx.boundRole, ctx.boundUntil = nil, nil
    local bound = ProjectALife.StanceBound
    if bound ~= nil and type(bound.roleOf) == "function" then ctx.boundRole, ctx.boundUntil = bound.roleOf(uid, now) end
    return ctx
end

function Driver.movementRule(st, ctx, profile, now)
    if ctx.away == true and st.moving and st.pose ~= nil then return "stand" end
    if not st.moving or st.pose == nil or st.pose == "sneak" then return nil end
    local limits = Policy.limits
    if st.pose == "prone" then
        local allowed = (profile.crawl or ProjectALife.CoverAct.crawlOk(ctx)) and Policy.on("stance_crawl") and ctx.supp >= limits.pinned
            and (st.moved or 0) <= limits.crawlMaxTiles
        if not allowed then
            if Policy.dwellOn() and (ctx.anchorDist or 0) <= Policy.dwellCfg.proneLeaveTiles then return nil end
            return "crouch"
        end
    elseif (st.moved or 0) > limits.crouchMoveMaxTiles then
        if Policy.lowMoveKeeps(st, ctx) then return nil end
        return "stand"
    end
    return nil
end

function Driver.lostHold(st, now)
    Driver.metrics.lost = (Driver.metrics.lost or 0) + 1
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled("stutter_hold") ~= true then return end
    st.nextChangeAt = math.max(st.nextChangeAt or 0, now + 3000)
end

function Driver.anchorDist(st, shell)
    if st.pose == nil or st.anchorX == nil then return nil end
    local dx, dy = shell:getX() - st.anchorX, shell:getY() - st.anchorY
    return math.sqrt(dx * dx + dy * dy)
end

function Driver.peekBreak(st, ctx, shell, profile, group, now)
    if not Policy.dwellOn() or st.pose == nil then return false end
    if not ProjectALife.CoverAct.peek(st, ctx, shell) then
        st.peekSince = nil
        return true
    end
    st.peekSince = st.peekSince or now
    if now - st.peekSince >= Policy.dwellCfg.blockedMs then
        st.peekSince = now
        Policy.noteBreak("peek")
        if st.pose == "prone" then
            Driver.execute(st, shell, "change", "crouch", "peek_line", 0, now, profile, group)
        else
            Driver.execute(st, shell, "release", nil, "peek_line", 0, now, profile, group)
        end
        return true, true
    end
    return true
end

function Driver.step(uid, shell, data, st, now)
    local ctx = Driver.ctx
    local group, record = Driver.groupFor(uid, now)
    Driver.track(st, shell, now)
    Driver.fill(ctx, uid, shell, data, st, group, now)
    st.dwellGroup = ctx.lowGroup
    ctx.anchorDist = Driver.anchorDist(st, shell)
    ctx.blocked = Driver.blocked(shell, data, st, now)
    if ctx.blocked ~= nil then Driver.count(Driver.metrics.blockedBy, ctx.blocked) end
    local profile = Policy.profile(group)
    st.group, st.klass = group, ctx.klass
    if st.pose ~= nil then
        Driver.metrics.lowMs = Driver.metrics.lowMs + Policy.limits.sweepMs
        st.lowMs = (st.lowMs or 0) + Policy.limits.sweepMs
        local forced = Driver.movementRule(st, ctx, profile, now)
        if forced == "crouch" then
            Driver.metrics.forcedDown = Driver.metrics.forcedDown + 1
            st.noProneUntil = now + Policy.limits.noProneMs
            Driver.execute(st, shell, "change", "crouch", "crawl_limit", profile.holdMs, now, profile, group)
            return
        elseif forced == "stand" then
            Driver.metrics.forcedUp = Driver.metrics.forcedUp + 1
            Driver.execute(st, shell, "release", nil, "move_limit", 0, now, profile, group)
            return
        end
        if st.pose ~= nil and st.pose ~= "sneak" and ProjectALife.AnimationLab.poseOf(shell) == nil then
            Policy.applied(st, "release", nil, "lost", 0, now, profile)
            Driver.lostHold(st, now)
        end
    end
    local dwellPeek, peeked = Driver.peekBreak(st, ctx, shell, profile, group, now)
    if peeked then return end
    if not dwellPeek and st.pose ~= nil and now >= st.nextChangeAt and ProjectALife.CoverAct.peek(st, ctx, shell) then
        Driver.execute(st, shell, "release", nil, "peek_line", 0, now, profile, group)
        return
    end
    local action, pose, reason, hold = Policy.step(st, ctx, now)
    Driver.count(Driver.metrics.why, tostring(st.lastReason))
    if action ~= nil then Driver.execute(st, shell, action, pose, reason, hold, now, profile, group) end
end

function Driver.forget(shell)
    local st = Driver.states[shell]
    Driver.states[shell] = nil
    local lab = ProjectALife.AnimationLab
    if st ~= nil and st.pose == "sneak" then Driver.sneakSet(shell, false) end
    if st ~= nil and lab ~= nil and lab.poseOf(shell) ~= nil then lab.dropDynamic(shell) end
end

function Driver.orphans(id)
    for shell, st in pairs(Driver.states) do
        if st.seen ~= id then Driver.forget(shell) end
    end
end

function Driver.sweep(now)
    now = tonumber(now) or Driver.nowMs()
    if now < Driver.nextAtMs then return 0 end
    Driver.nextAtMs = now + Policy.limits.sweepMs
    local lab = ProjectALife.AnimationLab
    if lab == nil or not lab.enabled() or not Driver.active() then
        Driver.orphans(-1)
        return 0
    end
    local watchdog = ProjectALife.Watchdog
    if watchdog == nil or type(watchdog.bindings) ~= "table" then return 0 end
    Driver.sweepId = Driver.sweepId + 1
    local id = Driver.sweepId
    local suppression = ProjectALife.Suppression
    local work = 0
    for uid, binding in pairs(watchdog.bindings) do
        local shell = type(binding) == "table" and binding.shell or nil
        local data = shell ~= nil and Driver.dataOf(shell) or nil
        if data ~= nil and data.ProjectALifeFactionId ~= lab.factionId then
            local st = Driver.states[shell]
            local phase = data.ProjectALifeCombatPhase
            local engaged = phase ~= nil and phase ~= "idle" and phase ~= "aborted" and phase ~= ""
            if st ~= nil or engaged or suppression.value(uid, now) >= Policy.limits.aware then
                if st == nil then
                    st = Policy.newState(uid)
                    Driver.states[shell] = st
                end
                st.seen = id
                work = work + 1
                Driver.step(uid, shell, data, st, now)
                if st.pose == nil and st.calmSince == nil and not engaged and st.nextChangeAt <= now then
                    Driver.states[shell] = nil
                end
            end
        end
    end
    Driver.metrics.sweeps = Driver.metrics.sweeps + 1
    Driver.metrics.bodies = Driver.metrics.bodies + work
    Driver.orphans(id)
    if now >= (Driver.pruneAtMs or 0) then
        Driver.pruneAtMs = now + 60000
        for key, held in pairs(Driver.classes) do
            if now > held.untilMs + 60000 then Driver.classes[key] = nil end
        end
    end
    return work
end

function Driver.onTick()
    Driver.sweep(Driver.nowMs())
end

function Driver.flat(map, limit)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        if map[a] ~= map[b] then return map[a] > map[b] end
        return a < b
    end)
    local parts = {}
    for index = 1, math.min(#keys, limit) do parts[index] = keys[index] .. "=" .. map[keys[index]] end
    return #parts > 0 and table.concat(parts, ",") or "-"
end

function Driver.qaLine()
    local m = Driver.metrics
    local live = 0
    for _, st in pairs(Driver.states) do
        if st.pose ~= nil then live = live + 1 end
    end
    return "[ALIFE-QA] Stance: sweeps=" .. m.sweeps .. " bodies=" .. m.bodies .. " low=" .. live .. " enters=" .. m.enters
        .. " changes=" .. m.changes .. " releases=" .. m.releases .. " refused=" .. m.refused
        .. " forcedDown=" .. m.forcedDown .. " forcedUp=" .. m.forcedUp .. " lost=" .. (m.lost or 0) .. " lowMs=" .. m.lowMs
        .. " locked=" .. (Policy.metrics.locked or 0) .. " kept=" .. (Policy.metrics.kept or 0) .. " staged=" .. (Policy.metrics.staged or 0) .. " breaks=" .. Driver.flat(Policy.metrics.breaks or {}, 6)
        .. " why=" .. Driver.flat(m.why, 8) .. " byClass=" .. Driver.flat(m.byClass, 6)
        .. " byGroup=" .. Driver.flat(m.byGroup, 8) .. " blocked=" .. Driver.flat(m.blockedBy, 5)
end

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeStanceDriver", Driver.onTick) else Events.OnTick.Add(Driver.onTick) end
end

return Driver
