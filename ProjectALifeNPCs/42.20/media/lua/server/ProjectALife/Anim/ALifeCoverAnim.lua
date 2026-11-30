require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Anim/ALifeAnimManifest"
require "ProjectALife/Anim/ALifeCoverPack"
require "ProjectALife/Anim/ALifeAnimDrivers"

ProjectALife = ProjectALife or {}

local Cover = {
    settings = ProjectALife.CoverAnimData.settings,
    pack = ProjectALife.CoverPack,
    states = setmetatable({}, { __mode = "k" }),
    adapters = {},
    transient = { enter = true, rise = true, drop = true, exit = true, duck = true, recover = true,
        pin_in = true, pin_out = true },
    metrics = { steps = 0, queries = 0, classified = 0, entered = 0, peeks = 0, blinds = 0, ducks = 0, duckIgnored = 0,
        pins = 0, releases = 0, dives = 0, hides = 0, shuffles = 0, shots = 0, kept = 0, yielded = 0, left = 0,
        applies = 0, applyFailed = 0, overlapped = 0, scatter = 0, moved = 0, dry = 0, lastKind = "-" },
}
ProjectALife.CoverAnim = Cover

function Cover.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_cover") == true
end

function Cover.dry()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_dry") == true
end

function Cover.nowMs()
    if type(Cover.adapters.nowMs) == "function" then return tonumber(Cover.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Cover.roll(span)
    if type(Cover.adapters.roll) == "function" then return Cover.adapters.roll(span) end
    if span <= 0 or type(ZombRand) ~= "function" then return 0 end
    return ZombRand(span + 1)
end

function Cover.note(tag)
    local drivers = ProjectALife.AnimDrivers
    Cover.metrics.dry = Cover.metrics.dry + 1
    if drivers ~= nil and type(drivers.note) == "function" then drivers.note("cover", tag) end
end

function Cover.state(shell)
    local st = Cover.states[shell]
    if st == nil then
        st = { nextAt = 0, shots = 0, shotUntil = 0, duckAt = -100000, diveAt = -100000, nmCount = 0, nmFirst = 0 }
        Cover.states[shell] = st
    end
    return st
end

function Cover.dataOf(shell)
    local data
    pcall(function() data = shell:getModData() end)
    return type(data) == "table" and data or nil
end

function Cover.classOf(data)
    if data == nil or data.ProjectALifeWeaponHeld ~= true then return nil end
    local class = ProjectALife.Animations.weaponClassOf(data)
    if class == "rifle" or class == "handgun" then return class end
    return nil
end

function Cover.human(target)
    if type(Cover.adapters.human) == "function" then return Cover.adapters.human(target) == true end
    if target == nil then return false end
    local data
    pcall(function() data = target:getModData() end)
    if type(data) == "table" and data.ProjectALifeUID ~= nil then return true end
    return type(instanceof) == "function" and instanceof(target, "IsoPlayer") == true
end

function Cover.targetOf(uid)
    if type(Cover.adapters.target) == "function" then return Cover.adapters.target(uid) end
    local lean = ProjectALife.CombatLean
    if lean == nil or type(lean.engagement) ~= "function" then return nil end
    local target = lean.engagement(uid)
    return target
end

function Cover.blocked(shell, data, now)
    if type(Cover.adapters.blocked) == "function" then return Cover.adapters.blocked(shell, data, now) end
    local lean = ProjectALife.CombatLean
    if lean == nil or type(lean.blocked) ~= "function" then return "no_lean" end
    local ok, reason = pcall(lean.blocked, shell, data, now)
    if not ok then return "fault" end
    return reason
end

function Cover.overlapped(shell)
    local lean = ProjectALife.CombatLean
    if lean ~= nil and type(lean.active) == "function" and lean.active(shell) == true then return true end
    local knee = ProjectALife.CombatKnee
    if knee ~= nil and type(knee.active) == "function" and knee.active(shell) == true then return true end
    return false
end

function Cover.probe(shell, target, uid)
    if type(Cover.adapters.probe) == "function" then return Cover.adapters.probe(shell, target, uid) end
    local lean = ProjectALife.CombatLean
    if lean == nil or type(getCell) ~= "function" or type(target.getX) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    local settings = Cover.settings
    local sx, sy = shell:getX(), shell:getY()
    local fx, fy, distance = lean.unit(target:getX() - sx, target:getY() - sy)
    if distance < settings.minTiles or distance > settings.maxTiles then return nil end
    local x, y, z = math.floor(sx), math.floor(sy), math.floor(shell:getZ())
    local frontX, frontY = lean.stepOf(fx, fy)
    if frontX == 0 and frontY == 0 then return nil end
    local leftX, leftY = lean.stepOf(fy, -fx)
    local rightX, rightY = lean.stepOf(-fy, fx)
    local lx, ly = lean.unit(fx + fy, fy - fx)
    local rx, ry = lean.unit(fx - fy, fy + fx)
    local flX, flY = lean.stepOf(lx, ly)
    local frX, frY = lean.stepOf(rx, ry)
    local coverLeft = lean.coverAt(cell, x, y, flX, flY, z) or lean.coverAt(cell, x, y, leftX, leftY, z)
    local coverRight = lean.coverAt(cell, x, y, frX, frY, z) or lean.coverAt(cell, x, y, rightX, rightY, z)
    local first = lean.sideOrder(uid, coverLeft, coverRight)
    if lean.coverAt(cell, x, y, frontX, frontY, z) then
        local here = cell:getGridSquare(x, y, z)
        local there = cell:getGridSquare(x + frontX, y + frontY, z)
        if (frontX == 0 or frontY == 0) and here ~= nil and there ~= nil
                and (here:isHoppableTo(there) == true or there:isHoppableTo(here) == true)
                and not lean.edgeHigh(here, there) then
            return "fence", first, false
        end
        if lean.highAt(cell, x, y, frontX, frontY, z) then return "high", first, false end
        return "low", first, true
    end
    if coverLeft ~= coverRight then
        if distance < (settings.cornerMinTiles or 0) then return nil end
        local low = lean.lowCover(cell, x, y, z, { flX, flY, frX, frY, leftX, leftY, rightX, rightY })
        return "corner", first, low == true
    end
    return nil
end

function Cover.retreating(data)
    if Cover.settings.cornerOnRetreat == true or data == nil then return false end
    return data.ProjectALifeTacticalRole == "fall_back" or data.ProjectALifeCombatPhase == "kite"
end

function Cover.classify(shell, target, st, uid, now)
    if st.cAt ~= nil and st.cTarget == target and now - st.cAt < Cover.settings.classifyMs then
        return st.cKind, st.cSide, st.cLow
    end
    st.cAt, st.cTarget = now, target
    Cover.metrics.queries = Cover.metrics.queries + 1
    local ok, kind, side, low = pcall(Cover.probe, shell, target, uid)
    if not ok then kind, side, low = nil, nil, nil end
    st.cKind, st.cSide, st.cLow = kind, side, low == true
    if kind ~= nil then
        Cover.metrics.classified = Cover.metrics.classified + 1
        Cover.metrics.lastKind = kind
    end
    return st.cKind, st.cSide, st.cLow
end

function Cover.apply(shell, id)
    local ok, applied = pcall(ProjectALife.Animations.apply, shell, id)
    if ok and applied == true then
        Cover.metrics.applies = Cover.metrics.applies + 1
        return true
    end
    Cover.metrics.applyFailed = Cover.metrics.applyFailed + 1
    return false
end

function Cover.clipOf(id)
    local clip = ProjectALife.AnimManifest.clipMs(id)
    return clip or 600
end

function Cover.setVars(shell, kind, side, fire, now)
    local vars = ProjectALife.AnimVars
    vars.set(shell, "ALifeCover", kind, { now = now })
    vars.set(shell, "ALifeCoverSide", kind == "corner" and side or "over", { now = now })
    if fire ~= nil then vars.set(shell, "ALifeCoverFire", fire, { now = now }) end
end

function Cover.clearVars(shell, fireOnly)
    local vars = ProjectALife.AnimVars
    if fireOnly == true then
        vars.clear(shell, { "ALifeCoverFire" })
        return
    end
    vars.clear(shell, { "ALifeCover", "ALifeCoverSide", "ALifeCoverFire" })
end

function Cover.readyId(shell, target)
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.readyPresetFor) ~= "function" or type(shell.getPrimaryHandItem) ~= "function" then return nil end
    local ok, preset = pcall(combat.readyPresetFor, shell, shell:getPrimaryHandItem(), target)
    if ok and type(preset) == "string" and ProjectALife.Animations.presetOf(preset) ~= nil then return preset end
    return nil
end

function Cover.reset(st, now, gap)
    st.phase, st.kind, st.side, st.low, st.cls = nil, nil, nil, nil, nil
    st.baseId, st.heldId, st.exitId, st.cycle, st.fire = nil, nil, nil, nil, nil
    st.holdUntil, st.untilMs, st.coverSince, st.lostAt, st.upUntil = nil, nil, nil, nil, nil
    st.shots, st.shotUntil, st.pinLow = 0, 0, nil
    st.nextAt = now + (gap or 0)
end

function Cover.yield(st, now)
    Cover.metrics.yielded = Cover.metrics.yielded + 1
    Cover.reset(st, now, 900)
end

function Cover.leave(shell, st, now, dry, target)
    if st.phase == nil then
        Cover.clearVars(shell)
        st.coverSince, st.lostAt = nil, nil
        return false
    end
    local animations = ProjectALife.Animations
    local current = animations.current[shell]
    local exitId = st.exitId
    Cover.metrics.left = Cover.metrics.left + 1
    Cover.reset(st, now, 600)
    Cover.clearVars(shell)
    if dry or current == nil or not Cover.pack.isOurs(current) then return true end
    if exitId ~= nil and Cover.pack.eligible(exitId, false) and Cover.apply(shell, exitId) then
        animations.fallback[shell] = Cover.readyId(shell, target)
        st.phase, st.untilMs = "exit", now + Cover.clipOf(exitId) + 150
        st.heldId = nil
        return true
    end
    local ready = Cover.readyId(shell, target)
    if ready ~= nil then Cover.apply(shell, ready) else animations.clear(shell) end
    return true
end

function Cover.lose(shell, st, now, dry, target)
    if st.phase == "exit" then
        if st.untilMs ~= nil and now >= st.untilMs then Cover.reset(st, now, 600) end
        return
    end
    if st.lostAt == nil then st.lostAt = now end
    st.coverSince = nil
    if now - st.lostAt >= Cover.settings.clearMs then
        Cover.leave(shell, st, now, dry, target)
        st.lostAt = nil
    end
end

function Cover.blindMode(shell, data, now)
    local suppression = ProjectALife.Suppression
    if suppression ~= nil and type(suppression.level) == "function" then
        local level = suppression.level(shell, now)
        if level >= suppression.settings.aware then return true end
    end
    local hitAt = tonumber(data.ProjectALifeLastHitAtMs)
    return hitAt ~= nil and now - hitAt >= 0 and now - hitAt <= Cover.settings.blindWindowMs
end

function Cover.enter(shell, st, cls, kind, side, low, now, dry)
    local pack = Cover.pack
    local base = pack.baseFor(cls, kind, low)
    if base == nil then return false end
    if not pack.eligible(base.hold, dry) then return false end
    if dry then
        Cover.note("enter")
        st.kind, st.side, st.low, st.cls = kind, side, low, cls
        st.phase, st.baseId, st.holdUntil = "base", base.hold, nil
        return false
    end
    local animations = ProjectALife.Animations
    st.kind, st.side, st.low, st.cls = kind, side, low, cls
    st.baseId, st.heldId, st.exitId = base.hold, base.hold, base.exit
    if base.enter ~= nil and pack.eligible(base.enter, false) and Cover.apply(shell, base.enter) then
        animations.fallback[shell] = base.hold
        st.phase, st.untilMs = "enter", now + Cover.clipOf(base.enter) + 150
    elseif Cover.apply(shell, base.hold) then
        st.phase = "base"
    else
        Cover.reset(st, now, 900)
        return false
    end
    st.holdUntil = nil
    Cover.metrics.entered = Cover.metrics.entered + 1
    return true
end

function Cover.maybeCycle(shell, data, st, now, dry)
    local kind = st.kind
    if kind ~= "low" and kind ~= "corner" then return false end
    if st.holdUntil == nil then
        st.holdUntil = now + Cover.settings.holdMinMs + Cover.roll(Cover.settings.holdSpanMs)
    end
    if now < st.holdUntil or now < st.nextAt then return false end
    local pack = Cover.pack
    local blind = Cover.blindMode(shell, data, now)
    local cycle = pack.cycleFor(st.cls, kind, st.low, st.side, blind)
    if cycle == nil or not pack.eligible(cycle.open, dry) or not pack.eligible(cycle.mid, dry) then
        st.holdUntil = now + 1000
        return false
    end
    if dry then
        Cover.note(blind and "blind" or "peek")
        st.holdUntil = nil
        st.nextAt = now + Cover.settings.coolMinMs
        return false
    end
    if not Cover.apply(shell, cycle.open) then
        st.holdUntil = now + 1000
        return false
    end
    ProjectALife.Animations.fallback[shell] = cycle.mid
    st.cycle, st.fire = cycle, blind and "blind" or "peek"
    st.phase, st.untilMs, st.heldId, st.shots = "rise", now + Cover.clipOf(cycle.open) + 150, cycle.mid, 0
    if blind then Cover.metrics.blinds = Cover.metrics.blinds + 1 else Cover.metrics.peeks = Cover.metrics.peeks + 1 end
    Cover.setVars(shell, st.kind, st.side, st.fire, now)
    if blind then data.ProjectALifeBlindScatter = Cover.settings.blindScatterTiles end
    return true
end

function Cover.closeCycle(shell, data, st, now)
    local animations = ProjectALife.Animations
    local cycle = st.cycle
    data.ProjectALifeBlindScatter = nil
    Cover.clearVars(shell, true)
    if cycle ~= nil and Cover.pack.eligible(cycle.close, false) and Cover.apply(shell, cycle.close) then
        animations.fallback[shell] = st.baseId
        st.phase, st.untilMs, st.heldId = "drop", now + Cover.clipOf(cycle.close) + 150, st.baseId
    else
        Cover.apply(shell, st.baseId)
        st.phase, st.heldId = "base", st.baseId
        st.holdUntil, st.cycle, st.fire = nil, nil, nil
        st.nextAt = now + Cover.settings.rePeekMs
    end
end

function Cover.advance(shell, data, st, now, dry)
    local animations = ProjectALife.Animations
    local phase = st.phase
    if dry then
        if phase == "base" then Cover.maybeCycle(shell, data, st, now, true) end
        return
    end
    local current = animations.current[shell]
    if phase == "enter" or phase == "drop" or phase == "recover" then
        if now < st.untilMs then return end
        if current ~= st.baseId then
            Cover.yield(st, now)
            return
        end
        st.phase, st.holdUntil, st.cycle, st.fire = "base", nil, nil, nil
        st.heldId = st.baseId
        if phase ~= "enter" then
            local gap = Cover.settings.coolMinMs + Cover.roll(Cover.settings.coolSpanMs)
            st.nextAt = now + math.max(Cover.settings.rePeekMs, gap)
            st.holdUntil = st.nextAt
        end
        return
    end
    if current == nil or not Cover.pack.isOurs(current) then
        Cover.yield(st, now)
        return
    end
    if phase == "base" then
        Cover.maybeCycle(shell, data, st, now, dry)
    elseif phase == "rise" then
        if now < st.untilMs then return end
        st.phase = "up"
        st.upUntil = now + Cover.settings.upMinMs + Cover.roll(Cover.settings.upSpanMs)
        st.shotUntil = 0
    elseif phase == "up" then
        local spent = st.shots >= Cover.settings.shotsPerPeek and now >= st.shotUntil
        if spent or now >= st.upUntil then Cover.closeCycle(shell, data, st, now) end
    elseif phase == "duck" then
        if now < st.untilMs then return end
        st.phase, st.untilMs = "duckhold", now + Cover.settings.pinHoldMs
        st.heldId = Cover.pack.idsOf(st.cls).duck.hold
    elseif phase == "duckhold" then
        if now < st.untilMs then return end
        local ids = Cover.pack.idsOf(st.cls).duck
        if Cover.pack.eligible(ids.recover, false) and Cover.apply(shell, ids.recover) then
            animations.fallback[shell] = st.baseId
            st.phase, st.untilMs, st.heldId = "recover", now + Cover.clipOf(ids.recover) + 150, st.baseId
        else
            Cover.yield(st, now)
        end
    elseif phase == "shuffle" then
        local shuffleStop = Cover.settings.shuffleStopMs
        if now - (st.shuffleAt or now) >= Cover.settings.shuffleMaxMs or now - (st.moveAt or 0) >= shuffleStop then
            if Cover.apply(shell, st.baseId) then
                st.phase, st.heldId, st.holdUntil = "base", st.baseId, nil
            else
                Cover.yield(st, now)
            end
        end
    end
end

function Cover.duck(shell, data, st, now, dry)
    local cls = st.cls
    if cls == nil or st.phase == nil then return false end
    if now - st.duckAt < Cover.settings.duckCooldownMs then
        Cover.metrics.duckIgnored = Cover.metrics.duckIgnored + 1
        return false
    end
    if st.phase ~= "base" and st.phase ~= "rise" and st.phase ~= "up" then return false end
    local ids = Cover.pack.idsOf(cls).duck
    local from = (st.phase == "rise" or st.phase == "up") and ids.fromPeek or ids.fromHold
    if not Cover.pack.eligible(from, dry) or not Cover.pack.eligible(ids.hold, dry) then return false end
    st.duckAt = now
    if dry then
        Cover.note("duck")
        return false
    end
    if not Cover.apply(shell, from) then return false end
    ProjectALife.Animations.fallback[shell] = ids.hold
    data.ProjectALifeBlindScatter = nil
    Cover.clearVars(shell, true)
    st.phase, st.untilMs, st.heldId, st.cycle, st.fire = "duck", now + Cover.clipOf(from) + 150, ids.hold, nil, nil
    Cover.metrics.ducks = Cover.metrics.ducks + 1
    return true
end

function Cover.suppress(shell, data, st, now, dry, target)
    local suppression = ProjectALife.Suppression
    local cls = Cover.classOf(data)
    local vars = ProjectALife.AnimVars
    if suppression == nil or cls == nil or type(suppression.level) ~= "function" then return false end
    local level = suppression.level(shell, now)
    local settings = suppression.settings
    local ids = Cover.pack.idsOf(cls).suppressed
    local pinned = st.phase == "pin_in" or st.phase == "pin"
    if level >= settings.pinned then
        local value = level >= settings.broken and "ducked" or "pinned"
        if dry then
            if st.pinNoted ~= true then
                st.pinNoted = true
                Cover.note("pin")
            end
            return false
        end
        st.pinLow = nil
        vars.hold(shell, "ALifeSuppressed", value, Cover.settings.pinHoldMs, now)
        if pinned then return true end
        if not (Cover.pack.eligible(ids.enter, false) and Cover.pack.eligible(ids.hold, false)) then return false end
        local animations = ProjectALife.Animations
        local current = animations.current[shell]
        if current ~= nil and not Cover.pack.isOurs(current) then
            local preset = animations.presetOf(current)
            if not (preset ~= nil and preset.combat == true) then return false end
        end
        if not Cover.apply(shell, ids.enter) then return false end
        animations.fallback[shell] = ids.hold
        st.cls = cls
        st.phase, st.untilMs, st.heldId = "pin_in", now + Cover.clipOf(ids.enter) + 150, ids.hold
        st.cycle, st.fire = nil, nil
        data.ProjectALifeBlindScatter = nil
        Cover.metrics.pins = Cover.metrics.pins + 1
        return true
    end
    st.pinNoted = nil
    if pinned then
        if st.phase == "pin_in" and now >= st.untilMs then st.phase = "pin" end
        local idle = target == nil and Cover.idleRelease()
        if level < settings.aware or idle then
            if st.pinLow == nil then st.pinLow = now end
            if idle or now - st.pinLow >= Cover.settings.pinReleaseMs then
                vars.clear(shell, { "ALifeSuppressed" })
                Cover.metrics.releases = Cover.metrics.releases + 1
                local animations = ProjectALife.Animations
                local ready = (not idle) and Cover.readyId(shell, target) or nil
                Cover.reset(st, now, 600)
                if Cover.pack.eligible(ids.exit, false) and Cover.apply(shell, ids.exit) then
                    animations.fallback[shell] = ready
                    st.phase, st.untilMs = "pin_out", now + Cover.clipOf(ids.exit) + 150
                elseif ready ~= nil then
                    Cover.apply(shell, ready)
                else
                    animations.clear(shell)
                end
                return true
            end
        else
            st.pinLow = nil
        end
        return true
    end
    if st.phase == "pin_out" then
        if now >= st.untilMs then Cover.reset(st, now, 0) end
        return true
    end
    if vars.get(shell, "ALifeSuppressed") ~= nil then vars.clear(shell, { "ALifeSuppressed" }) end
    return false
end

function Cover.track(shell, st, now)
    local x, y = tonumber(shell:getX()), tonumber(shell:getY())
    local dx, dy = 0, 0
    if st.px ~= nil and x ~= nil and y ~= nil then dx, dy = x - st.px, y - st.py end
    st.px, st.py = x, y
    if dx * dx + dy * dy > 0.0064 then st.moveAt = now end
    return dx, dy
end

function Cover.shuffle(shell, st, target, dx, dy, now, dry)
    if st.phase ~= "base" or st.kind ~= "low" then return false end
    local sx, sy = tonumber(shell:getX()), tonumber(shell:getY())
    local tx, ty = tonumber(target:getX()), tonumber(target:getY())
    if sx == nil or tx == nil then return false end
    local ux, uy = tx - sx, ty - sy
    local length = math.sqrt(ux * ux + uy * uy)
    local step = math.sqrt(dx * dx + dy * dy)
    if length < 0.5 or step < 0.08 then return false end
    ux, uy = ux / length, uy / length
    local dot = ux * dx + uy * dy
    local cross = ux * dy - uy * dx
    if math.abs(cross) <= math.abs(dot) then return false end
    local id = Cover.pack.idsOf(st.cls).shuffle[cross > 0 and "right" or "left"]
    if not Cover.pack.eligible(id, dry) then return false end
    if dry then
        Cover.note("shuffle")
        return false
    end
    if not Cover.apply(shell, id) then return false end
    st.phase, st.heldId, st.shuffleAt, st.moveAt = "shuffle", id, now, now
    Cover.metrics.shuffles = Cover.metrics.shuffles + 1
    return true
end

function Cover.idleRelease()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("bentpose_fix") == true
end

function Cover.releaseIdle(shell)
    if shell == nil or not Cover.idleRelease() then return false end
    local st = Cover.states[shell]
    if st == nil or st.cls == nil or (st.phase ~= "pin_in" and st.phase ~= "pin") then return false end
    local suppression = ProjectALife.Suppression
    local now = Cover.nowMs()
    if suppression ~= nil and type(suppression.level) == "function" and suppression.settings ~= nil
            and suppression.level(shell, now) >= suppression.settings.pinned then return false end
    local ids = Cover.pack.idsOf(st.cls).suppressed
    local animations = ProjectALife.Animations
    ProjectALife.AnimVars.clear(shell, { "ALifeSuppressed" })
    Cover.metrics.releases = Cover.metrics.releases + 1
    Cover.reset(st, now, 600)
    animations.fallback[shell] = nil
    if Cover.pack.eligible(ids.exit, false) and Cover.apply(shell, ids.exit) then
        st.phase, st.untilMs = "pin_out", now + Cover.clipOf(ids.exit) + 150
    else
        animations.clear(shell)
    end
    return true
end

function Cover.stepArmed(shell, data, st, now, dry)
    local settings = Cover.settings
    local uid = data.ProjectALifeUID
    local dx, dy = Cover.track(shell, st, now)
    local target = Cover.targetOf(uid)
    if Cover.suppress(shell, data, st, now, dry, target) then return end
    local reason = Cover.blocked(shell, data, now)
    if reason == "moving" and target ~= nil and st.phase ~= nil then
        if st.phase == "shuffle" then
            Cover.advance(shell, data, st, now, dry)
        elseif not Cover.shuffle(shell, st, target, dx, dy, now, dry) then
            Cover.lose(shell, st, now, dry, target)
        end
        return
    end
    if reason == "busy" then
        if st.phase ~= nil then
            local current = ProjectALife.Animations.current[shell]
            if current == nil or not Cover.pack.isOurs(current) then Cover.yield(st, now) end
        end
        return
    end
    if reason ~= nil or target == nil or not Cover.human(target) then
        Cover.lose(shell, st, now, dry, target)
        return
    end
    local kind, side, low = Cover.classify(shell, target, st, uid, now)
    if kind == "corner" and Cover.retreating(data) then kind = nil end
    if kind == nil then
        Cover.lose(shell, st, now, dry, target)
        return
    end
    st.lostAt = nil
    if st.coverSince == nil then st.coverSince = now end
    if st.noted ~= kind then
        st.noted = kind
        if dry then Cover.note("kind:" .. kind) end
    end
    Cover.setVars(shell, kind, side, nil, now)
    if Cover.overlapped(shell) then
        Cover.metrics.overlapped = Cover.metrics.overlapped + 1
        return
    end
    if st.phase == nil then
        if now < st.nextAt or now - st.coverSince < settings.enterMs then return end
        Cover.enter(shell, st, Cover.classOf(data), kind, side, low, now, dry)
        return
    end
    if st.kind ~= kind and st.phase ~= "exit" then
        Cover.leave(shell, st, now, dry, target)
        return
    end
    st.side, st.low = side, low
    if st.phase == "exit" then
        if now >= st.untilMs then Cover.reset(st, now, 0) end
        return
    end
    Cover.advance(shell, data, st, now, dry)
end

function Cover.stepUnarmed(shell, data, st, now, dry)
    local phase = st.unarmed
    if phase == nil then return end
    local animations = ProjectALife.Animations
    local ids = Cover.pack.data.unarmed
    if phase == "dive" then
        if st.diveMoved ~= true and st.divePoint ~= nil and now >= st.diveAt then
            st.diveMoved = true
            local fence = ProjectALife.AIFence
            if fence ~= nil and type(fence.moveBody) == "function"
                    and fence.moveBody(shell, st.divePoint.x, st.divePoint.y, "CoverAnim.dive") == true then
                Cover.metrics.moved = Cover.metrics.moved + 1
                ProjectALife.AnimVars.set(shell, "ALifeCover", "low", { now = now })
            end
        end
        if now >= st.hideAt then st.unarmed = "hide" end
        return
    end
    if phase == "hide" then
        local current = animations.current[shell]
        if current ~= nil and not Cover.pack.isOurs(current) then
            st.unarmed = nil
            Cover.clearVars(shell)
            return
        end
        if now < st.hideUntil then return end
        st.unarmed = nil
        Cover.clearVars(shell)
        if current ~= nil and Cover.pack.eligible(ids.exit, false) and Cover.apply(shell, ids.exit) then
            animations.fallback[shell] = nil
        elseif current ~= nil then
            animations.clear(shell)
        end
    end
end

function Cover.step(shell, data, st0, ctx, now)
    local dry = Cover.dry()
    if not dry and not Cover.on() then return end
    Cover.metrics.steps = Cover.metrics.steps + 1
    local st = Cover.state(shell)
    if Cover.classOf(data) == nil then
        Cover.stepUnarmed(shell, data, st, now, dry)
        return
    end
    Cover.stepArmed(shell, data, st, now, dry)
end

function Cover.findPoint(shell, round)
    if type(Cover.adapters.findCover) == "function" then return Cover.adapters.findCover(shell, round) end
    local module = ProjectALife.ModuleCover
    if module == nil or type(module.find) ~= "function" or round == nil or round.shooter == nil then return nil end
    local ok, point = pcall(module.find, shell, round.shooter, { range = Cover.settings.diveMaxTiles })
    if ok and type(point) == "table" and tonumber(point.x) ~= nil and tonumber(point.y) ~= nil then return point end
    return nil
end

function Cover.dive(shell, data, st, round, now, dry)
    local ids = Cover.pack.data.unarmed
    local animations = ProjectALife.Animations
    local point = Cover.findPoint(shell, round)
    local sx, sy = tonumber(shell:getX()), tonumber(shell:getY())
    if point ~= nil and sx ~= nil then
        local px, py = tonumber(point.x), tonumber(point.y)
        local gap = math.sqrt((px - sx) ^ 2 + (py - sy) ^ 2)
        if gap > Cover.settings.diveMaxTiles then point = nil end
    end
    local first = point ~= nil and ids.dive or ids.enter
    if not (Cover.pack.eligible(first, dry) and Cover.pack.eligible(ids.idle, dry)) then return false end
    if dry then
        Cover.note(point ~= nil and "dive" or "hide")
        return false
    end
    local current = animations.current[shell]
    if current ~= nil and animations.reactions[current] == true then return false end
    if not Cover.apply(shell, first) then return false end
    local span = Cover.clipOf(first) + 150
    if point ~= nil then
        animations.fallback[shell] = ids.land
        span = span + Cover.clipOf(ids.land) + 150 + Cover.clipOf(ids.enter) + 150
        st.unarmed, st.dive, st.diveMoved = "dive", true, false
        st.divePoint = { x = tonumber(point.x), y = tonumber(point.y) }
        st.diveAt = now + math.floor(Cover.clipOf(ids.dive) * Cover.settings.diveAtFraction)
        Cover.metrics.dives = Cover.metrics.dives + 1
    else
        animations.fallback[shell] = ids.idle
        st.unarmed, st.dive, st.divePoint = "hide", nil, nil
        Cover.metrics.hides = Cover.metrics.hides + 1
    end
    st.hideAt = now + span
    st.hideUntil = now + span + Cover.settings.hideMs
    st.diveStartAt = now
    return true
end

function Cover.onRound(shell, round, candidate, now)
    if shell == nil then return false end
    local dry = Cover.dry()
    if not dry and not Cover.on() then return false end
    now = tonumber(now) or Cover.nowMs()
    local data = Cover.dataOf(shell)
    if data == nil then return false end
    local st = Cover.state(shell)
    if Cover.classOf(data) ~= nil then return Cover.duck(shell, data, st, now, dry) end
    if data.ProjectALifeWeaponHeld == true or st.unarmed ~= nil then return false end
    local settings = Cover.settings
    if st.nmCount == 0 or now - st.nmFirst > settings.diveWindowMs then
        st.nmCount, st.nmFirst = 1, now
    else
        st.nmCount = st.nmCount + 1
    end
    if st.nmCount < settings.diveNearMisses then return false end
    if now - st.diveAt < settings.diveCooldownMs then return false end
    st.nmCount = 0
    st.diveAt = now
    return Cover.dive(shell, data, st, round, now, dry)
end

function Cover.keeps(shell, id, preset)
    if not Cover.on() then return false end
    local st = Cover.states[shell]
    if st == nil or st.phase == nil or Cover.transient[st.phase] ~= true then return false end
    if Cover.pack.owned[id] == true or preset == nil or preset.combat ~= true then return false end
    if ProjectALife.Animations.reactions[id] == true then return false end
    if st.untilMs == nil or Cover.nowMs() > st.untilMs + 400 then return false end
    Cover.metrics.kept = Cover.metrics.kept + 1
    return true
end

function Cover.stable(st)
    local phase = st.phase
    return phase == "base" or phase == "up" or phase == "duckhold" or phase == "pin" or phase == "shuffle"
end

function Cover.readyPreset(shell, target)
    if not Cover.on() or Cover.dry() then return nil end
    local st = Cover.states[shell]
    if st == nil or st.phase == nil or not Cover.stable(st) then return nil end
    if Cover.overlapped(shell) then return nil end
    return st.heldId
end

function Cover.shotPreset(shell, target)
    if not Cover.on() or Cover.dry() then return nil end
    local st = Cover.states[shell]
    if st == nil or st.phase == nil or st.cls == nil then return nil end
    local now = Cover.nowMs()
    local phase = st.phase
    if phase ~= "base" and phase ~= "up" and phase ~= "pin" then return nil end
    if Cover.overlapped(shell) then return nil end
    if now < st.shotUntil then return st.heldId end
    local id
    if phase == "up" and st.cycle ~= nil then
        id = st.cycle.shot
    elseif phase == "pin" then
        id = Cover.pack.shotFor(st.cls, "low", true, "left", true)
    elseif st.kind == "fence" then
        id = Cover.pack.shotFor(st.cls, "fence")
    elseif st.kind == "low" or st.kind == "corner" then
        id = Cover.pack.shotFor(st.cls, st.kind, st.low, st.side, true)
    end
    if id == nil or not Cover.pack.eligible(id, false) then return nil end
    st.shotUntil = now + Cover.clipOf(id) + 50
    st.shots = st.shots + 1
    Cover.metrics.shots = Cover.metrics.shots + 1
    return id
end

function Cover.scatterFor(shell)
    if not Cover.on() then return 0 end
    local st = Cover.states[shell]
    if st == nil or st.fire ~= "blind" or st.phase ~= "up" then return 0 end
    Cover.metrics.scatter = Cover.metrics.scatter + 1
    return Cover.settings.blindScatterTiles
end

function Cover.qaLine()
    local m = Cover.metrics
    return "[ALIFE-QA] CoverAnim: steps=" .. m.steps .. " queries=" .. m.queries .. " classified=" .. m.classified
        .. " entered=" .. m.entered .. " peeks=" .. m.peeks .. " blinds=" .. m.blinds .. " ducks=" .. m.ducks
        .. " duckIgnored=" .. m.duckIgnored .. " pins=" .. m.pins .. " releases=" .. m.releases .. " dives=" .. m.dives
        .. " hides=" .. m.hides .. " shuffles=" .. m.shuffles .. " shots=" .. m.shots .. " kept=" .. m.kept
        .. " yielded=" .. m.yielded .. " left=" .. m.left .. " overlapped=" .. m.overlapped
        .. " applies=" .. m.applies .. " failed=" .. m.applyFailed .. " lastKind=" .. tostring(m.lastKind)
end

function Cover.install()
    local animations = ProjectALife.Animations
    local ids = Cover.pack.data.unarmed
    if Cover.pack.owned[ids.land] == true and Cover.pack.owned[ids.enter] == true and Cover.pack.owned[ids.idle] == true then
        animations.chains[ids.land] = ids.enter
        animations.chains[ids.enter] = ids.idle
        animations.chains[ids.idle] = false
    end
end

Cover.install()

return Cover
