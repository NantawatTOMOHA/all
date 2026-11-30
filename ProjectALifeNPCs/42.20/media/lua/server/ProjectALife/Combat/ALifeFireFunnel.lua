require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Combat/ALifeCombatCore"
require "ProjectALife/Combat/ALifeWeapons"
require "ProjectALife/Combat/ALifeCombatFire"
require "ProjectALife/Combat/ALifeCombatStrike"
require "ProjectALife/Combat/ALifeCombatDiscipline"
require "ProjectALife/Combat/ALifeAimAlign"
require "ProjectALife/Combat/ALifeCombatBeh"
require "ProjectALife/Combat/ALifeFireFace"

ProjectALife = ProjectALife or {}

if ProjectALife.FireFunnel ~= nil then return ProjectALife.FireFunnel end

local Funnel = {
    row = "firefunnel_fix",
    settings = {
        closeTiles = 6,
        minTiles = 0.4,
        wideDeg = 45,
        snapDeg = 45,
        graceMs = 250,
        stallMs = 1500,
        windowMs = 60000,
        ringMax = 3000,
        autoGapMs = 90,
        autoPaceMs = 75,
        autoCloseTiles = 8,
        autoMidTiles = 20,
        autoCloseMin = 5, autoCloseMax = 10,
        autoMidMin = 3, autoMidMax = 5,
        autoFarMin = 1, autoFarMax = 2,
        autoRestClose = 300, autoRestMid = 450, autoRestFar = 700,
        pistolGapMs = 460,
        pistolMin = 2, pistolMax = 4, pistolFarMin = 1, pistolFarMax = 2,
        pistolFarTiles = 8, pistolStringTiles = 12,
        pistolRestMs = 600,
        semiFollowMs = 600,
        rackFollowMs = 1000,
        meleeTiles = 1.2,
        meleeDeg = 60,
        busy = { reload = true, reload_rack = true, jammed = true, unjam = true, switch = true, draw = true,
            draw_reach = true, land = true, cycle_action = true, windup = true },
        opportunity = { ready = true, ally = true, vehicle = true },
    },
    rows = setmetatable({}, { __mode = "k" }),
    ring = {},
    head = 0,
    count = 0,
    base = {},
    wraps = {},
    current = nil,
    metrics = { guardShots = 0, guardRefused = 0, guardTurns = 0, guardBursts = 0, guardRounds = 0,
        wideAccepts = 0, holdBypass = 0, kiteRefused = 0, meleeAccepts = 0, meleeSnaps = 0,
        autoClose = 0, autoMid = 0, autoFar = 0, pistolStrings = 0, skipped = {} },
}
ProjectALife.FireFunnel = Funnel

function Funnel.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(Funnel.row) == true
end

function Funnel.nowMs()
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.nowMs) == "function" then return tonumber(combat.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Funnel.reset()
    Funnel.rows = setmetatable({}, { __mode = "k" })
    Funnel.ring, Funnel.head, Funnel.count = {}, 0, 0
    for key, value in pairs(Funnel.metrics) do
        if type(value) == "number" then Funnel.metrics[key] = 0 end
    end
    Funnel.metrics.skipped = {}
end

function Funnel.roll(low, high)
    if high <= low or type(ZombRand) ~= "function" then return low end
    return low + ZombRand(high - low + 1)
end

function Funnel.dataOf(body)
    if body == nil or type(body.getModData) ~= "function" then return nil end
    local ok, data = pcall(body.getModData, body)
    if ok and type(data) == "table" then return data end
    return nil
end

function Funnel.short(uid)
    local text = tostring(uid or "?")
    local a, b = string.match(text, "(%d%d):(%d+)$")
    if a ~= nil then return a .. ":" .. b end
    return text
end

function Funnel.rowFor(shell, now)
    local rec = Funnel.rows[shell]
    if rec == nil then
        local data = Funnel.dataOf(shell)
        rec = { uid = data ~= nil and data.ProjectALifeUID or nil, lastShotAt = nil, oppSince = nil, oppShots = 0,
            burstLeft = 0, nextRoundAt = 0, restUntil = 0, blocks = {}, seenAt = now }
        Funnel.rows[shell] = rec
    end
    return rec
end

function Funnel.event(uid, kind, ms, reason, now)
    local s = Funnel.settings
    Funnel.head = Funnel.head % s.ringMax + 1
    if Funnel.count < s.ringMax then Funnel.count = Funnel.count + 1 end
    Funnel.ring[Funnel.head] = { at = now, uid = uid, kind = kind, ms = ms, reason = reason }
end

function Funnel.skip(reason)
    local map = Funnel.metrics.skipped
    map[reason] = (map[reason] or 0) + 1
    return nil
end

function Funnel.facingError(shell, target)
    local align = ProjectALife.AimAlign
    if align ~= nil and type(align.errorTo) == "function" and target ~= nil and type(target.getX) == "function" then
        local ok, err = pcall(align.errorTo, shell, target:getX(), target:getY())
        if ok then return err end
    end
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.facingErrorDegrees) == "function" then
        local ok, err = pcall(combat.facingErrorDegrees, shell, target)
        if ok then return err end
    end
    return nil
end

function Funnel.distance(shell, target)
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.distanceSquared) ~= "function" then return nil end
    local ok, squared = pcall(combat.distanceSquared, shell, target)
    if not ok or tonumber(squared) == nil or squared == math.huge then return nil end
    return math.sqrt(squared)
end

function Funnel.human(target)
    local combat = ProjectALife.Combat
    return target ~= nil and combat ~= nil and combat.kindOf(target) == "actor"
end

function Funnel.closeHuman(shell, target, tiles)
    if not Funnel.human(target) then return nil end
    local distance = Funnel.distance(shell, target)
    if distance == nil or distance > (tiles or Funnel.settings.closeTiles) then return nil end
    return distance
end

function Funnel.wideLimit()
    local face = ProjectALife.FireFace
    if face ~= nil and face.on() then return math.min(Funnel.settings.wideDeg, face.cone()) end
    return Funnel.settings.wideDeg
end

function Funnel.nilBad(shell, target)
    local face = ProjectALife.FireFace
    return face ~= nil and face.nilBad(shell, target) == true
end

function Funnel.wideError(shell, target)
    if Funnel.closeHuman(shell, target) == nil then return nil end
    local err = Funnel.facingError(shell, target)
    if err == nil and Funnel.nilBad(shell, target) then return nil end
    return err or 0
end

function Funnel.snap(shell, target, now)
    if target == nil or type(target.getX) ~= "function" then return false end
    local align = ProjectALife.AimAlign
    if align ~= nil and type(align.snap) == "function" then
        local ok, snapped = pcall(align.snap, shell, target:getX(), target:getY(), now)
        if ok and snapped == true then return true end
    end
    if type(shell.faceThisObject) == "function" then
        return pcall(shell.faceThisObject, shell, target) == true
    end
    return false
end

function Funnel.fireKind(shell, weapon)
    local weapons = ProjectALife.Weapons
    if weapon == nil or weapons == nil then return "semi" end
    if weapons.racksAfterShot(weapon) == true then return "rack" end
    if weapons.isAutomatic(weapon) == true then return "auto" end
    local data = Funnel.dataOf(shell)
    if data ~= nil and tostring(data.ProjectALifeWeaponClass or "") == "handgun" then return "pistol" end
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.variable) == "function" then
        local ok, class = pcall(combat.variable, shell, "ALifeWeaponClass")
        if ok and tostring(class) == "handgun" then return "pistol" end
    end
    return "semi"
end

function Funnel.autoRounds(distance)
    local s, m = Funnel.settings, Funnel.metrics
    local d = tonumber(distance) or 0
    if d < s.autoCloseTiles then
        m.autoClose = m.autoClose + 1
        return Funnel.roll(s.autoCloseMin, s.autoCloseMax)
    end
    if d <= s.autoMidTiles then
        m.autoMid = m.autoMid + 1
        return Funnel.roll(s.autoMidMin, s.autoMidMax)
    end
    m.autoFar = m.autoFar + 1
    return Funnel.roll(s.autoFarMin, s.autoFarMax)
end

function Funnel.autoRest(distance)
    local s = Funnel.settings
    local d = tonumber(distance) or 0
    if d < s.autoCloseTiles then return s.autoRestClose end
    if d <= s.autoMidTiles then return s.autoRestMid end
    return s.autoRestFar
end

function Funnel.pistolRounds(distance)
    local s = Funnel.settings
    Funnel.metrics.pistolStrings = Funnel.metrics.pistolStrings + 1
    if (tonumber(distance) or 0) < s.pistolFarTiles then return Funnel.roll(s.pistolMin, s.pistolMax) end
    return Funnel.roll(s.pistolFarMin, s.pistolFarMax)
end

function Funnel.autoGap(weapon)
    local s = Funnel.settings
    local multiplier = 1
    local magazines = ProjectALife.MagazineState
    if magazines ~= nil and type(magazines.ask) == "function" then
        multiplier = tonumber(magazines.ask(weapon, "getCyclicRateMultiplier")) or 1
    end
    multiplier = math.max(0.5, math.min(2, multiplier))
    return math.max(70, math.min(100, math.floor(s.autoGapMs / multiplier)))
end

function Funnel.autoPace(weapon)
    return math.max(60, Funnel.autoGap(weapon) - (Funnel.settings.autoGapMs - Funnel.settings.autoPaceMs))
end

function Funnel.sustained(shell)
    local data = Funnel.dataOf(shell)
    if data == nil then return false end
    local conduct = tostring(data.ProjectALifeConduct or "")
    return conduct == "sniper" or conduct == "gunner" or data.ProjectALifeConductSecondaryGunner == true
end

function Funnel.burstFor(base, shell, weapon, distance, target)
    if not Funnel.on() or weapon == nil or target == nil or Funnel.sustained(shell) then
        return base(shell, weapon, distance, target)
    end
    local combat = ProjectALife.Combat
    local human = type(combat.targetIsHuman) == "function" and combat.targetIsHuman(target) == true
    if not human then return base(shell, weapon, distance, target) end
    local kind = Funnel.fireKind(shell, weapon)
    if kind == "auto" then
        local weapons = ProjectALife.Weapons
        if weapons.isBurst ~= nil and weapons.isBurst(weapon) then return base(shell, weapon, distance, target) end
        pcall(weapons.applyFiringDoctrine, shell, weapon)
        return Funnel.autoRounds(distance)
    end
    if kind == "pistol" and (tonumber(distance) or 99) < Funnel.settings.pistolStringTiles then
        return Funnel.pistolRounds(distance)
    end
    return base(shell, weapon, distance, target)
end

function Funnel.wrap(tbl, key, maker)
    if type(tbl) ~= "table" or type(tbl[key]) ~= "function" then return false end
    local id = tostring(tbl) .. "." .. key
    if tbl[key] == Funnel.wraps[id] then return true end
    local base = tbl[key]
    Funnel.base[key] = base
    local wrapped = maker(base)
    Funnel.wraps[id] = wrapped
    tbl[key] = wrapped
    return true
end

function Funnel.install()
    local combat, weapons = ProjectALife.Combat, ProjectALife.Weapons
    local align, beh = ProjectALife.AimAlign, ProjectALife.CombatBeh
    if combat == nil then return false end
    Funnel.wrap(combat, "muzzleOnTarget", function(base)
        return function(shell, target, tolerance)
            if tonumber(tolerance) == nil and Funnel.on() then
                local err = Funnel.wideError(shell, target)
                if err ~= nil then
                    if err <= Funnel.wideLimit() then
                        Funnel.metrics.wideAccepts = Funnel.metrics.wideAccepts + 1
                        return true
                    end
                    return false
                end
            end
            return base(shell, target, tolerance)
        end
    end)
    Funnel.wrap(combat, "disciplineHold", function(base)
        return function(actor, shell, target, now)
            if Funnel.on() and Funnel.closeHuman(shell, target) ~= nil then
                Funnel.metrics.holdBypass = Funnel.metrics.holdBypass + 1
                return nil
            end
            return base(actor, shell, target, now)
        end
    end)
    Funnel.wrap(combat, "burstLength", function(base)
        return function(shell, weapon, distance, target)
            return Funnel.burstFor(base, shell, weapon, distance, target)
        end
    end)
    Funnel.wrap(combat, "js5GapMs", function(base)
        return function(weapon)
            if Funnel.on() and weapon ~= nil and weapons ~= nil and weapons.isAutomatic(weapon) == true then
                return Funnel.autoGap(weapon)
            end
            return base(weapon)
        end
    end)
    Funnel.wrap(combat, "faceHold", function(base)
        return function(shell, target, aim, now)
            if Funnel.on() then
                local distance = Funnel.closeHuman(shell, target, Funnel.settings.meleeTiles)
                if distance ~= nil then
                    local err = Funnel.facingError(shell, target)
                    if err == nil or err <= Funnel.settings.meleeDeg then
                        if type(aim) == "table" then aim.alignSinceMs = nil end
                        Funnel.metrics.meleeAccepts = Funnel.metrics.meleeAccepts + 1
                        return false
                    end
                    Funnel.metrics.meleeSnaps = Funnel.metrics.meleeSnaps + 1
                    Funnel.snap(shell, target, now)
                end
            end
            return base(shell, target, aim, now)
        end
    end)
    Funnel.wrap(combat, "resolveAttack", function(base)
        return function(actor, shell, target, shove, reaction, shoveFloor)
            local metrics = combat.metrics or {}
            local before = metrics.shots or 0
            Funnel.current = shell
            local hit = base(actor, shell, target, shove, reaction, shoveFloor)
            Funnel.current = nil
            if ((combat.metrics or {}).shots or 0) > before then Funnel.noteShot(shell, Funnel.nowMs()) end
            return hit
        end
    end)
    Funnel.wrap(combat, "attackRefused", function(base)
        return function(reason)
            local shell = Funnel.current
            if shell ~= nil then
                local rec = Funnel.rows[shell]
                if rec ~= nil then rec.lastRefusal, rec.lastRefusalAt = tostring(reason), Funnel.nowMs() end
            end
            return base(reason)
        end
    end)
    if weapons ~= nil then
        Funnel.wrap(weapons, "fireIntervalMs", function(base)
            return function(item)
                if Funnel.on() and item ~= nil and weapons.isAutomatic(item) == true then return Funnel.autoPace(item) end
                return base(item)
            end
        end)
        Funnel.wrap(weapons, "cycleMs", function(base)
            return function(item)
                if Funnel.on() and item ~= nil and weapons.isAutomatic(item) == true then return Funnel.autoPace(item) end
                return base(item)
            end
        end)
    end
    if align ~= nil then
        Funnel.wrap(align, "holds", function(base)
            return function(shell, target, now, px, py)
                if px == nil and Funnel.on() then
                    local err = Funnel.wideError(shell, target)
                    if err ~= nil and err <= Funnel.wideLimit() then return false end
                end
                return base(shell, target, now, px, py)
            end
        end)
    end
    if beh ~= nil then
        Funnel.wrap(beh, "kiteAt", function(base)
            return function(shell, target, weapon, aim, now, kiteAt)
                local value = base(shell, target, weapon, aim, now, kiteAt)
                if Funnel.on() and Funnel.human(target) and combat.targetIsGunman(target) == true then
                    Funnel.metrics.kiteRefused = Funnel.metrics.kiteRefused + 1
                    return 0
                end
                return value
            end
        end)
    end
    return true
end

function Funnel.noteShot(shell, now)
    local rec = Funnel.rowFor(shell, now)
    local previous = rec.lastShotAt
    rec.lastShotAt = now
    rec.shots = (rec.shots or 0) + 1
    Funnel.event(rec.uid, "shot", nil, nil, now)
    if rec.oppSince == nil then return end
    if rec.oppShots == 0 then
        Funnel.event(rec.uid, "first", now - rec.oppSince, nil, now)
        Funnel.event(rec.uid, "fired", nil, nil, now)
    elseif previous ~= nil then
        Funnel.event(rec.uid, "gap", now - previous, nil, now)
    end
    rec.oppShots = rec.oppShots + 1
    rec.stallMark = now
end

function Funnel.loaded(shell, weapon)
    local combat = ProjectALife.Combat
    local magazines = ProjectALife.MagazineState
    if magazines ~= nil and type(magazines.isInfinite) == "function" and magazines.isInfinite(shell) == true then return true end
    return combat.currentAmmo(weapon) > 0
end

function Funnel.isOpp(shell, target, weapon, phase, reason, distance)
    local combat = ProjectALife.Combat
    if weapon == nil or target == nil or not combat.isRanged(weapon) then return false end
    if Funnel.settings.busy[phase] == true then return false end
    if Funnel.settings.opportunity[reason] ~= true or distance == nil then return false end
    if type(combat.targetAlive) == "function" and combat.targetAlive(target) ~= true then return false end
    return Funnel.loaded(shell, weapon)
end

function Funnel.classify(rec, actor, shell, target, weapon, aim, phase, reason, now)
    if reason == "ally" then return "ally_in_line" end
    if reason == "vehicle" then return "vehicle_in_line" end
    local combat = ProjectALife.Combat
    if rec.lastRefusal ~= nil and now - (rec.lastRefusalAt or 0) < Funnel.settings.stallMs then
        return "refused_" .. rec.lastRefusal
    end
    if combat.kindOf(target) == "player" and type(combat.strikeRefusal) == "function"
            and combat.strikeRefusal(actor, shell, target, now) ~= nil then
        return "warn_rule"
    end
    local hold = Funnel.base.disciplineHold
    if type(hold) == "function" then
        local held = hold(actor, shell, target, now)
        if held ~= nil then return "hold_" .. tostring(held) end
    end
    local data = Funnel.dataOf(shell)
    if data ~= nil and now < (tonumber(data.ProjectALifeHoldFireUntilMs) or 0) then return "hold_fire_order" end
    local stuck = ProjectALife.EdgeStuck
    local srec = stuck ~= nil and type(stuck.rows) == "table" and stuck.rows[shell] or nil
    if srec ~= nil and srec.holdSinceMs ~= nil and srec.released ~= true then return "edgestuck_hold" end
    if phase == "kite" or phase == "reposition" then return "move_" .. phase end
    if phase == "cover" then return "cover_wait" end
    if phase == "recovery" then return "recovery_rest" end
    local muzzle = Funnel.base.muzzleOnTarget
    if type(muzzle) == "function" and muzzle(shell, target) ~= true then return "aim_tolerance" end
    if phase == "aim" then
        if type(aim) == "table" and now < (tonumber(aim.readyAtMs) or 0) then return "aim_settle" end
        return "aim_hold"
    end
    if phase == "approach" then
        if type(aim) == "table" and aim.hasFired == true then return "approach_after_shot" end
        return "approach_hold"
    end
    return "other_" .. tostring(phase)
end

function Funnel.observe(rec, actor, shell, target, weapon, aim, phase, reason, distance, now)
    if rec.target ~= target then
        rec.target, rec.pickAt = target, now
        Funnel.event(rec.uid, "pick", nil, nil, now)
    end
    rec.phase, rec.reason, rec.distance, rec.seenAt = phase, reason, distance, now
    rec.weapon = weapon
    if not Funnel.isOpp(shell, target, weapon, phase, reason, distance) then
        if rec.oppSince ~= nil then
            rec.oppSince, rec.burstLeft = nil, 0
        end
        return false
    end
    if rec.oppSince == nil then
        rec.oppSince, rec.oppShots, rec.oppAimed, rec.stallMark = now, 0, false, now
        Funnel.event(rec.uid, "opp", nil, nil, now)
    end
    if not rec.oppAimed and (phase == "aim" or (type(aim) == "table" and aim.readyAtMs ~= nil)) then
        rec.oppAimed = true
        Funnel.event(rec.uid, "aimed", now - rec.oppSince, nil, now)
    end
    local since = math.max(rec.oppSince, rec.lastShotAt or 0, rec.stallMark or 0)
    if now - since >= Funnel.settings.stallMs then
        local ok, why = pcall(Funnel.classify, rec, actor, shell, target, weapon, aim, phase, reason, now)
        why = ok and why or "classify_error"
        rec.blocks[why] = (rec.blocks[why] or 0) + 1
        rec.stallMark = now
        Funnel.event(rec.uid, "block", nil, why, now)
    end
    return true
end

function Funnel.followMs(kind, distance, weapon)
    local s = Funnel.settings
    if kind == "auto" then return Funnel.autoRest(distance) end
    if kind == "pistol" then return s.pistolRestMs end
    if kind == "rack" then
        local weapons = ProjectALife.Weapons
        return math.max(s.rackFollowMs, tonumber(weapons.fireIntervalMs(weapon)) or 0)
    end
    return s.semiFollowMs
end

function Funnel.ensure(rec, actor, shell, target, weapon, aim, phase, reason, distance, now)
    local s, m = Funnel.settings, Funnel.metrics
    local combat = ProjectALife.Combat
    if rec.oppSince == nil or reason ~= "ready" then return nil end
    local kind = combat.kindOf(target)
    if kind ~= "actor" then return nil end
    if distance < s.minTiles then return Funnel.skip("too_close") end
    local close = distance <= s.closeTiles
    local traversal = ProjectALife.ObstacleTraversal
    if traversal ~= nil and type(traversal.isBusy) == "function" and traversal.isBusy(shell) then return Funnel.skip("traversal") end
    if type(shell.isRunning) == "function" and shell:isRunning() == true then return Funnel.skip("running") end
    local fire = Funnel.fireKind(shell, weapon)
    local burst = rec.burstLeft > 0 and now >= rec.nextRoundAt
    if not burst then
        if rec.burstLeft > 0 then return nil end
        local wait
        if close then
            wait = math.max(rec.oppSince + s.graceMs, (rec.lastShotAt or 0) + Funnel.followMs(fire, distance, weapon), rec.restUntil)
        else
            wait = math.max(rec.oppSince, rec.lastShotAt or 0) + s.stallMs
        end
        if now < wait then return nil end
    end
    combat.faceTarget(shell, target)
    local err = Funnel.facingError(shell, target)
    local limit = close and Funnel.wideLimit() or 20
    if (err ~= nil and err > limit) or (err == nil and Funnel.nilBad(shell, target)) then
        if ProjectALife.FireFace ~= nil and ProjectALife.FireFace.on() then rec.burstLeft = 0 end
        m.guardTurns = m.guardTurns + 1
        Funnel.snap(shell, target, now)
        return "turned"
    end
    if not burst and rec.readyShown ~= target then
        rec.readyShown = target
        local animations = ProjectALife.Animations
        if animations ~= nil and type(combat.readyPresetFor) == "function" then
            pcall(animations.apply, shell, combat.readyPresetFor(shell, weapon, target))
        end
    end
    local before = (combat.metrics or {}).shots or 0
    combat.resolveAttack(actor, shell, target, false, "Shot")
    if ((combat.metrics or {}).shots or 0) <= before then
        m.guardRefused = m.guardRefused + 1
        rec.burstLeft = 0
        rec.restUntil = now + 150
        return nil
    end
    m.guardShots = m.guardShots + 1
    if type(aim) == "table" then
        aim.hasFired = true
        aim.lifeShots = (tonumber(aim.lifeShots) or 0) + 1
    end
    if not burst then
        local rounds = 1
        if fire == "auto" then rounds = Funnel.autoRounds(distance)
        elseif fire == "pistol" then rounds = Funnel.pistolRounds(distance) end
        rounds = math.min(rounds, math.max(1, combat.currentAmmo(weapon) + 1))
        m.guardBursts = m.guardBursts + 1
        rec.burstLeft = rounds - 1
        local animations = ProjectALife.Animations
        if animations ~= nil and type(combat.shotPresetFor) == "function" then
            pcall(animations.apply, shell, combat.shotPresetFor(shell, target))
        end
    else
        rec.burstLeft = rec.burstLeft - 1
    end
    m.guardRounds = m.guardRounds + 1
    if rec.burstLeft > 0 and Funnel.loaded(shell, weapon) then
        rec.nextRoundAt = now + (fire == "auto" and Funnel.autoGap(weapon) or s.pistolGapMs)
    else
        rec.burstLeft = 0
        rec.restUntil = now + Funnel.followMs(fire, distance, weapon)
    end
    return "fired"
end

function Funnel.step(actor, shell, target, weapon, aim, phase, inPosition, reason, distance, now)
    if shell == nil or target == nil then return nil end
    now = tonumber(now) or Funnel.nowMs()
    local rec = Funnel.rowFor(shell, now)
    if rec.uid == nil and type(actor) == "table" then rec.uid = actor.uid end
    local opp = Funnel.observe(rec, actor, shell, target, weapon, aim, phase, reason, distance, now)
    if not opp or not Funnel.on() then return nil end
    return Funnel.ensure(rec, actor, shell, target, weapon, aim, phase, reason, distance, now)
end

function Funnel.guard(actor, shell, target, weapon, aim, phase, inPosition, reason, distance, now)
    local ok, verdict = pcall(Funnel.step, actor, shell, target, weapon, aim, phase, inPosition, reason, distance, now)
    if ok then return verdict end
    Funnel.metrics.faults = (Funnel.metrics.faults or 0) + 1
    return nil
end

function Funnel.pct(list, share)
    if #list == 0 then return "-" end
    table.sort(list)
    local index = math.max(1, math.min(#list, math.ceil(#list * share)))
    return tostring(math.floor(list[index]))
end

function Funnel.top(map, limit)
    local list = {}
    for key, value in pairs(map) do list[#list + 1] = { key, value } end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    local parts = {}
    for index = 1, math.min(limit, #list) do parts[#parts + 1] = list[index][1] .. ":" .. list[index][2] end
    if #parts == 0 then return "-" end
    return table.concat(parts, ",")
end

function Funnel.blank()
    return { opp = 0, pick = 0, aimed = 0, fired = 0, shot = 0, block = 0, first = {}, gap = {}, aimMs = {}, why = {} }
end

function Funnel.tally(row, event)
    local kind = event.kind
    if kind == "first" then row.first[#row.first + 1] = event.ms
    elseif kind == "gap" then row.gap[#row.gap + 1] = event.ms
    elseif kind == "aimed" then
        row.aimed = row.aimed + 1
        row.aimMs[#row.aimMs + 1] = event.ms
    elseif kind == "block" then
        row.block = row.block + 1
        row.why[event.reason] = (row.why[event.reason] or 0) + 1
    elseif row[kind] ~= nil then row[kind] = row[kind] + 1 end
end

function Funnel.sectionText(now)
    now = tonumber(now) or Funnel.nowMs()
    local s, m = Funnel.settings, Funnel.metrics
    local total, per, order = Funnel.blank(), {}, {}
    for index = 1, Funnel.count do
        local event = Funnel.ring[index]
        if event ~= nil and now - event.at <= s.windowMs and now >= event.at then
            local key = tostring(event.uid or "?")
            local row = per[key]
            if row == nil then
                row = Funnel.blank()
                per[key] = row
                order[#order + 1] = key
            end
            Funnel.tally(row, event)
            Funnel.tally(total, event)
        end
    end
    local lines = {}
    lines[#lines + 1] = "[ALIFE-FUNNEL] window=" .. math.floor(s.windowMs / 1000) .. "s row=" .. (Funnel.on() and "on" or "off")
        .. " armed=" .. #order .. " opp=" .. total.opp .. " picked=" .. total.pick .. " aimed=" .. total.aimed
        .. " fired=" .. total.fired .. " shots=" .. total.shot .. " stalls=" .. total.block
    lines[#lines + 1] = "[ALIFE-FUNNEL] timing firstShot n=" .. #total.first .. " med=" .. Funnel.pct(total.first, 0.5)
        .. " p90=" .. Funnel.pct(total.first, 0.9) .. " betweenShots n=" .. #total.gap .. " med=" .. Funnel.pct(total.gap, 0.5)
        .. " p90=" .. Funnel.pct(total.gap, 0.9) .. " toAim med=" .. Funnel.pct(total.aimMs, 0.5) .. " p90=" .. Funnel.pct(total.aimMs, 0.9)
    lines[#lines + 1] = "[ALIFE-FUNNEL] blocked(no shot 1.5s) " .. Funnel.top(total.why, 12)
    lines[#lines + 1] = "[ALIFE-FUNNEL] guard shots=" .. m.guardShots .. " bursts=" .. m.guardBursts .. " rounds=" .. m.guardRounds
        .. " refused=" .. m.guardRefused .. " turns=" .. m.guardTurns .. " wide=" .. m.wideAccepts .. " holdBypass=" .. m.holdBypass
        .. " kiteRefused=" .. m.kiteRefused .. " melee60=" .. m.meleeAccepts .. " meleeSnaps=" .. m.meleeSnaps
        .. " auto close/mid/far=" .. m.autoClose .. "/" .. m.autoMid .. "/" .. m.autoFar .. " pistolStrings=" .. m.pistolStrings
        .. " skipped=" .. Funnel.top(m.skipped, 6) .. " faults=" .. tostring(m.faults or 0)
    if ProjectALife.FireFace ~= nil then lines[#lines + 1] = ProjectALife.FireFace.line() end
    local shown = 0
    for _, key in ipairs(order) do
        local row = per[key]
        if row.opp > 0 or row.shot > 0 then
            shown = shown + 1
            if shown > 16 then break end
            local wc, wn = "-", "-"
            for shell, rec in pairs(Funnel.rows) do
                if tostring(rec.uid) == key then
                    local data = Funnel.dataOf(shell)
                    wc = data ~= nil and tostring(data.ProjectALifeWeaponClass or "-") or "-"
                    if rec.weapon ~= nil and type(rec.weapon.getType) == "function" then
                        local ok, name = pcall(rec.weapon.getType, rec.weapon)
                        if ok then wn = tostring(name) end
                    end
                    break
                end
            end
            lines[#lines + 1] = "[ALIFE-FUNNEL] npc " .. Funnel.short(key) .. " wc=" .. wc .. " w=" .. wn .. " opp=" .. row.opp
                .. " aimed=" .. row.aimed .. " fired=" .. row.fired .. " shots=" .. row.shot
                .. " first=" .. Funnel.pct(row.first, 0.5) .. "/" .. Funnel.pct(row.first, 0.9)
                .. " gap=" .. Funnel.pct(row.gap, 0.5) .. "/" .. Funnel.pct(row.gap, 0.9)
                .. " stalls=" .. row.block .. " why=" .. Funnel.top(row.why, 4)
        end
    end
    return table.concat(lines, "\n")
end

function Funnel.qaLine()
    return "[ALIFE-QA] FireFunnel: " .. string.gsub(Funnel.sectionText(Funnel.nowMs()), "\n", " | ")
end

Funnel.install()

return Funnel
