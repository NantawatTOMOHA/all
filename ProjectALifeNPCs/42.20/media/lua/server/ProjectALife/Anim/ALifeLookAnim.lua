require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Anim/ALifeAnimManifest"
require "ProjectALife/Anim/ALifeCoverPack"
require "ProjectALife/Anim/ALifeAnimDrivers"
require "ProjectALife/Anim/ALifeAnimAimGate"

ProjectALife = ProjectALife or {}

local Look = {
    settings = {
        trackMinMs = 2500,
        trackSpanMs = 2500,
        minGapMs = 1200,
        trackTiles = 12,
        playerShare = 60,
        glanceCooldownMs = 20000,
        noiseCooldownMs = 8000,
        noiseTiles = 15,
        noiseMaxAgeMs = 1500,
        bigRadius = 80,
        rearTiles = 7,
        rearDot = -0.3,
        listenSpanMs = 1200,
        quantum = 4,
    },
    states = setmetatable({}, { __mode = "k" }),
    adapters = {},
    noise = { seq = 0, x = 0, y = 0, z = 0, radius = 0, at = -100000 },
    metrics = { steps = 0, tracked = 0, changes = 0, glances = 0, rifleGlances = 0, noiseSnaps = 0, scans = 0, listens = 0,
        corners = 0, cooldown = 0, busy = 0, applyFailed = 0, sounds = 0, dry = 0, cleared = 0 },
}
ProjectALife.LookAnim = Look

function Look.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_look") == true
end

function Look.dry()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_dry") == true
end

function Look.nowMs()
    if type(Look.adapters.nowMs) == "function" then return tonumber(Look.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Look.roll(span)
    if type(Look.adapters.roll) == "function" then return Look.adapters.roll(span) end
    if span <= 0 or type(ZombRand) ~= "function" then return 0 end
    return ZombRand(span + 1)
end

function Look.note(tag)
    local drivers = ProjectALife.AnimDrivers
    Look.metrics.dry = Look.metrics.dry + 1
    if drivers ~= nil and type(drivers.note) == "function" then drivers.note("look", tag) end
end

function Look.state(shell)
    local st = Look.states[shell]
    if st == nil then
        st = { nextAt = 0, glanceAt = -100000, noiseAt = -100000, noiseSeq = 0, ear = nil, arrivalSeen = false,
            lookOn = false, lastX = nil, lastY = nil }
        Look.states[shell] = st
    end
    return st
end

function Look.hookIdle()
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("perf14_sound_hooks") ~= true then return false end
    return lab.enabled("anim4_look") ~= true and lab.enabled("anim4_dry") ~= true
end

function Look.onWorldSound(x, y, z, radius, volume, source)
    if Look.hookIdle() then return false end
    if (tonumber(volume) or 0) <= 0 or tonumber(x) == nil or tonumber(y) == nil then return false end
    local noise = Look.noise
    noise.seq = noise.seq + 1
    noise.x, noise.y, noise.z = tonumber(x), tonumber(y), tonumber(z) or 0
    noise.radius = tonumber(radius) or 0
    noise.at = Look.nowMs()
    Look.metrics.sounds = Look.metrics.sounds + 1
    return true
end

function Look.facing(shell)
    local fx, fy
    pcall(function()
        local forward = shell:getForwardDirection()
        fx, fy = forward:getX(), forward:getY()
    end)
    return tonumber(fx), tonumber(fy)
end

function Look.bearing(shell, tx, ty)
    local sx, sy = tonumber(shell:getX()), tonumber(shell:getY())
    local fx, fy = Look.facing(shell)
    if sx == nil or sy == nil or fx == nil or fy == nil then return nil end
    local vx, vy = tx - sx, ty - sy
    local length = math.sqrt(vx * vx + vy * vy)
    if length < 0.05 then return nil end
    vx, vy = vx / length, vy / length
    return fx * vx + fy * vy, fx * vy - fy * vx, length
end

function Look.clamp(value)
    if value > 1 then return 1 end
    if value < -1 then return -1 end
    return value
end

function Look.quant(value)
    local q = Look.settings.quantum
    return Look.clamp(math.floor(value * q + 0.5) / q)
end

function Look.screen(dot, cross)
    if dot < 0 then
        if cross < 0 then return -1 end
        return 1
    end
    return Look.quant(cross)
end

function Look.dataOf(shell)
    local data
    pcall(function() data = shell:getModData() end)
    return type(data) == "table" and data or nil
end

function Look.relaxed(data)
    local phase = data.ProjectALifeCombatPhase
    if phase ~= nil and phase ~= "" and phase ~= "idle" and phase ~= "aborted" then return false end
    local posture = data.ProjectALifeDangerPosture
    if posture ~= nil and posture ~= "relaxed" then return false end
    if data.ProjectALifeInjured ~= nil or data.ProjectALifeDownedUntilMs ~= nil then return false end
    return true
end

function Look.armsOf(data)
    if data.ProjectALifeWeaponHeld ~= true then return "none" end
    local class = ProjectALife.Animations.weaponClassOf(data)
    if class == "rifle" or class == "handgun" then return class end
    return "melee"
end

function Look.moving(shell, data)
    local moving = false
    pcall(function() moving = shell:isMoving() == true end)
    return moving or data.ProjectALifePathActive == true
end

function Look.free(shell)
    return ProjectALife.Animations.current[shell] == nil and ProjectALife.Animations.active[shell] == nil
end

function Look.nearest(shell, tiles)
    if type(Look.adapters.nearest) == "function" then return Look.adapters.nearest(shell, tiles) end
    if type(getNumActivePlayers) ~= "function" or type(getSpecificPlayer) ~= "function" then return nil end
    local sx, sy = tonumber(shell:getX()), tonumber(shell:getY())
    if sx == nil or sy == nil then return nil end
    local best, bx, by, bd
    for index = 0, getNumActivePlayers() - 1 do
        local player = getSpecificPlayer(index)
        if player ~= nil then
            local px, py = tonumber(player:getX()), tonumber(player:getY())
            if px ~= nil and py ~= nil then
                local d = math.sqrt((px - sx) ^ 2 + (py - sy) ^ 2)
                if d <= tiles and (bd == nil or d < bd) then best, bx, by, bd = player, px, py, d end
            end
        end
    end
    return best, bx, by, bd
end

function Look.play(shell, id)
    local ok, applied = pcall(ProjectALife.Animations.apply, shell, id)
    if ok and applied == true then return true end
    Look.metrics.applyFailed = Look.metrics.applyFailed + 1
    return false
end

function Look.sideOf(cross)
    if cross > 0 then return "Right" end
    return "Left"
end

function Look.clearTrack(shell, st)
    if st.lookOn ~= true then return end
    st.lookOn, st.lastX, st.lastY = false, nil, nil
    ProjectALife.AnimVars.clear(shell, { "ALifeLook", "ALifeLookX", "ALifeLookY" })
    Look.metrics.cleared = Look.metrics.cleared + 1
end

function Look.track(shell, data, st, now, dry)
    if now < st.nextAt then return false end
    local settings = Look.settings
    local x, y, label = 0, 0, "scan"
    local player, px, py = Look.nearest(shell, settings.trackTiles)
    if player ~= nil and Look.roll(99) < settings.playerShare then
        local dot, cross = Look.bearing(shell, px, py)
        if dot ~= nil then
            x = Look.screen(dot, cross)
            local pz, sz = tonumber(player.getZ ~= nil and player:getZ() or 0) or 0, tonumber(shell:getZ()) or 0
            y = Look.quant(Look.clamp((pz - sz) * 0.25))
            label = "player"
        end
    end
    if label == "scan" then
        x = Look.quant((Look.roll(8) - 4) / 4)
        y = Look.quant((Look.roll(2) - 1) / 4)
    end
    st.nextAt = now + settings.trackMinMs + Look.roll(settings.trackSpanMs)
    Look.metrics.tracked = Look.metrics.tracked + 1
    if st.lastX == x and st.lastY == y and st.lookOn == true then return false end
    if dry then
        Look.note(label)
        return false
    end
    local vars = ProjectALife.AnimVars
    vars.set(shell, "ALifeLook", label, { now = now })
    vars.set(shell, "ALifeLookX", x, { now = now })
    vars.set(shell, "ALifeLookY", y, { now = now })
    st.lookOn, st.lastX, st.lastY = true, x, y
    Look.metrics.changes = Look.metrics.changes + 1
    return true
end

function Look.rearGlance(shell, data, st, arms, moving, now, dry)
    local settings = Look.settings
    if now - st.glanceAt < settings.glanceCooldownMs then return false end
    local player, px, py = Look.nearest(shell, settings.rearTiles)
    if player == nil then return false end
    local dot, cross = Look.bearing(shell, px, py)
    if dot == nil or dot > settings.rearDot then return false end
    local data_ = Look.pack.data.look
    local id
    if arms == "none" then
        id = cross > 0 and data_.glanceRight or data_.glanceLeft
    elseif arms == "rifle" and not moving then
        id = cross > 0 and data_.rifleGlanceRight or data_.rifleGlanceLeft
    end
    if id == nil then return false end
    if not Look.pack.eligible(id, dry) then return false end
    st.glanceAt = now
    if dry then
        Look.note("glance")
        return false
    end
    if not Look.play(shell, id) then return false end
    if arms == "none" then Look.metrics.glances = Look.metrics.glances + 1
    else Look.metrics.rifleGlances = Look.metrics.rifleGlances + 1 end
    return true
end

function Look.hearNoise(shell, data, st, arms, moving, now, dry)
    local noise = Look.noise
    if noise.seq == st.noiseSeq then return false end
    st.noiseSeq = noise.seq
    local settings = Look.settings
    if now - noise.at > settings.noiseMaxAgeMs then return false end
    if arms ~= "none" then return false end
    if now - st.noiseAt < settings.noiseCooldownMs then
        Look.metrics.cooldown = Look.metrics.cooldown + 1
        return false
    end
    local dot, cross, distance = Look.bearing(shell, noise.x, noise.y)
    if dot == nil or distance > settings.noiseTiles then
        if not (dot ~= nil and noise.radius >= settings.bigRadius) then return false end
    end
    local ids = Look.pack.data.look
    local sz = tonumber(shell:getZ()) or 0
    local up = noise.z > sz + 0.5 or noise.radius >= settings.bigRadius
    local id, tag
    if up and not moving then
        id, tag = ids.scanUp, "scan"
    elseif moving then
        if dot > settings.rearDot then return false end
        id, tag = cross > 0 and ids.glanceRight or ids.glanceLeft, "glance"
    else
        id, tag = cross > 0 and ids.noiseRight or ids.noiseLeft, "noise"
    end
    if not Look.pack.eligible(id, dry) then return false end
    st.noiseAt = now
    st.glanceAt = now
    if dry then
        Look.note(tag)
        return false
    end
    if not Look.play(shell, id) then return false end
    if tag == "scan" then Look.metrics.scans = Look.metrics.scans + 1
    elseif tag == "noise" then Look.metrics.noiseSnaps = Look.metrics.noiseSnaps + 1
    else Look.metrics.glances = Look.metrics.glances + 1 end
    return true
end

function Look.listen(shell, data, st, moving, now, dry)
    local ids = Look.pack.data.look
    local animations = ProjectALife.Animations
    local ear = st.ear
    if ear ~= nil then
        local current = animations.current[shell]
        if moving or (current ~= nil and not Look.pack.isOurs(current)) then
            st.ear = nil
            if current ~= nil and Look.pack.isOurs(current) then animations.clear(shell) end
            return true
        end
        if ear.phase == "raise" and now >= ear.untilMs then
            ear.phase, ear.untilMs = "listen", now + Look.pack.clipMs(ids.earListen) + Look.roll(Look.settings.listenSpanMs)
        elseif ear.phase == "listen" and now >= ear.untilMs then
            ear.phase = "lower"
            ear.untilMs = now + Look.pack.clipMs(ids.earLower) + 150
            if Look.pack.eligible(ids.earLower, false) and Look.play(shell, ids.earLower) then
                animations.fallback[shell] = nil
            else
                animations.clear(shell)
                st.ear = nil
            end
        elseif ear.phase == "lower" and now >= ear.untilMs then
            st.ear = nil
        end
        return true
    end
    local inv = type(data.ProjectALifeActivity) == "string" and string.sub(data.ProjectALifeActivity, 1, 11) == "investigate"
    if inv and moving then st.arrivalSeen = true end
    if not (st.arrivalSeen and not moving) then return false end
    st.arrivalSeen = false
    if not (Look.pack.eligible(ids.earRaise, dry) and Look.pack.eligible(ids.earListen, dry)) then return false end
    if dry then
        Look.note("listen")
        return false
    end
    if not Look.free(shell) then return false end
    if not Look.play(shell, ids.earRaise) then return false end
    animations.fallback[shell] = ids.earListen
    st.ear = { phase = "raise", untilMs = now + Look.pack.clipMs(ids.earRaise) + 150 }
    Look.metrics.listens = Look.metrics.listens + 1
    return true
end

function Look.cornerCheck(shell, data, corner, key, now)
    local dry = Look.dry()
    if not dry and not Look.on() then return false end
    if shell == nil or type(corner) ~= "table" or data == nil then return false end
    local st = Look.state(shell)
    if st.roomKey == key then return false end
    local arms = Look.armsOf(data)
    if arms ~= "rifle" and arms ~= "handgun" then return false end
    if not Look.relaxed(data) then return false end
    if Look.aimBlocks(shell, data) then return false end
    now = tonumber(now) or Look.nowMs()
    local dot, cross = Look.bearing(shell, tonumber(corner.x) or 0, tonumber(corner.y) or 0)
    if dot == nil then return false end
    local ids = Look.pack.data.look
    local id = string.format(cross > 0 and ids.cornerRight or ids.cornerLeft, arms)
    if not Look.pack.eligible(id, dry) then return false end
    st.roomKey = key
    if dry then
        Look.note("corner")
        return false
    end
    if not Look.play(shell, id) then return false end
    Look.metrics.corners = Look.metrics.corners + 1
    return true
end

function Look.step(shell, data, st0, ctx, now)
    local dry = Look.dry()
    if not dry and not Look.on() then return end
    Look.metrics.steps = Look.metrics.steps + 1
    local st = Look.state(shell)
    if Look.aimBlocks(shell, data) then
        ProjectALife.AnimAimGate.cancel(shell)
        return
    end
    if not Look.relaxed(data) then
        Look.clearTrack(shell, st)
        st.ear = nil
        return
    end
    local moving = Look.moving(shell, data)
    local arms = Look.armsOf(data)
    if Look.listen(shell, data, st, moving, now, dry) then return end
    if not Look.free(shell) then
        Look.metrics.busy = Look.metrics.busy + 1
        return
    end
    if Look.hearNoise(shell, data, st, arms, moving, now, dry) then return end
    if Look.rearGlance(shell, data, st, arms, moving, now, dry) then return end
    if moving then
        Look.clearTrack(shell, st)
        return
    end
    Look.track(shell, data, st, now, dry)
end

function Look.aimBlocks(shell, data)
    local gate = ProjectALife.AnimAimGate
    return gate ~= nil and gate.blocks(shell, data) == true
end

function Look.calmDown(shell)
    local st = Look.states[shell]
    if st == nil then return false end
    local was = st.lookOn == true or st.ear ~= nil
    st.ear, st.arrivalSeen = nil, false
    Look.clearTrack(shell, st)
    local ids = Look.pack ~= nil and Look.pack.data ~= nil and Look.pack.data.look or nil
    local animations = ProjectALife.Animations
    if ids ~= nil and animations.fallback[shell] ~= nil and animations.fallback[shell] == ids.earListen then
        animations.fallback[shell] = nil
        was = true
    end
    return was
end

function Look.qaLine()
    local m = Look.metrics
    return "[ALIFE-QA] LookAnim: steps=" .. m.steps .. " tracked=" .. m.tracked .. " changes=" .. m.changes
        .. " glances=" .. m.glances .. " rifle=" .. m.rifleGlances .. " noise=" .. m.noiseSnaps .. " scans=" .. m.scans
        .. " listens=" .. m.listens .. " corners=" .. m.corners .. " cooldown=" .. m.cooldown .. " busy=" .. m.busy
        .. " sounds=" .. m.sounds .. " failed=" .. m.applyFailed
end

function Look.install()
    Look.pack = ProjectALife.CoverPack
    local ids = Look.pack.data.look
    local animations = ProjectALife.Animations
    if Look.pack.owned[ids.earRaise] == true and Look.pack.owned[ids.earListen] == true then
        animations.chains[ids.earRaise] = ids.earListen
        animations.chains[ids.earListen] = false
    end
    if type(Events) == "table" and Events.OnWorldSound ~= nil and type(Events.OnWorldSound.Add) == "function" then
        Events.OnWorldSound.Add(Look.onWorldSound)
    end
end

Look.pack = ProjectALife.CoverPack
Look.install()

return Look
