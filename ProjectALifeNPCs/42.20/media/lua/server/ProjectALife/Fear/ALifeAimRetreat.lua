require "ProjectALife/Audio/ALifeSoundVolume"
require "ProjectALife/Compat/ALifeFeatureGate"
require "ProjectALife/Fear/ALifeAimWatch"
require "ProjectALife/Decisions/ALifeHostileAct"

ProjectALife = ProjectALife or {}

local Retreat = {
    option = "Combat_AimRetreatEscalates",
    settings = {
        tickMs = 100,
        graceMs = 900,
        logGapMs = 4000,
        pruneMs = 30000,
        soundVolume = 60,
    },
    crews = {},
    loggedAt = {},
    lastTickAtMs = 0,
    nextPruneAtMs = 0,
    metrics = { ticks = 0, tracked = 0, retreats = 0, warnings = 0, fires = 0, covered = 0, byKind = {} },
}
ProjectALife.AimRetreat = Retreat

function Retreat.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Retreat.enabled()
    local gate = ProjectALife.FeatureGate
    if gate == nil or type(gate.flag) ~= "function" then return true end
    return gate.flag(Retreat.option, true)
end

function Retreat.holdMs()
    local gate = ProjectALife.FeatureGate
    local seconds = 1.0
    if gate ~= nil and type(gate.number) == "function" then seconds = gate.number("Combat_AimRetreatHoldSeconds", 1.0, 0.3, 5) end
    return math.floor(seconds * 1000)
end

function Retreat.stepMs()
    local gate = ProjectALife.FeatureGate
    local seconds = 1.5
    if gate ~= nil and type(gate.number) == "function" then seconds = gate.number("Combat_AimRetreatStepSeconds", 1.5, 0.5, 6) end
    return math.floor(seconds * 1000)
end

function Retreat.tiles()
    local gate = ProjectALife.FeatureGate
    local tiles = 1
    if gate ~= nil and type(gate.number) == "function" then tiles = gate.number("Combat_AimRetreatTiles", 1, 1, 6) end
    return tiles
end

function Retreat.reset()
    Retreat.crews, Retreat.loggedAt = {}, {}
    Retreat.lastTickAtMs, Retreat.nextPruneAtMs = 0, 0
    Retreat.metrics = { ticks = 0, tracked = 0, retreats = 0, warnings = 0, fires = 0, covered = 0, byKind = {} }
end

function Retreat.recordOf(uid)
    local registry = ProjectALife.ActorRegistry
    if registry == nil then return nil end
    local look = registry.peek or registry.read
    if type(look) ~= "function" then return nil end
    return look(uid)
end

function Retreat.stance(record, player)
    local aim = ProjectALife.AimWatch
    if aim == nil or type(aim.stanceOf) ~= "function" then return "neutral" end
    return aim.stanceOf(record, player)
end

function Retreat.consider(row, player, rkey, skey, px, py, seen, now)
    local aim, act, watch = ProjectALife.AimWatch, ProjectALife.HostileAct, ProjectALife.ThreatWatch
    local record = Retreat.recordOf(row.uid)
    if type(record) ~= "table" or record.lifecycle ~= "active" then return end
    local shell = act.shellFor(record.uid)
    if shell == nil or not aim.alive(shell) then return end
    local memory = type(record.memory) == "table" and record.memory or {}
    if act.live(memory, rkey, now) then return end
    if aim.trusted(record, player) then return end
    if skey ~= nil and watch ~= nil and type(watch.fightingOther) == "function"
            and watch.fightingOther(record, skey, now) == true then
        return
    end
    if act.scope(record, player, rkey, now) == nil then return end
    if act.covered(record, shell, player, rkey, now) == true then
        Retreat.metrics.covered = Retreat.metrics.covered + 1
        return
    end
    local sx, sy = act.xy(shell)
    if sx == nil then return end
    local distance = math.sqrt((sx - px) ^ 2 + (sy - py) ^ 2)
    local crew = (act.groupKeyOf(record) or ("u:" .. tostring(record.uid))) .. "|" .. tostring(rkey)
    local hit = seen[crew]
    if hit == nil then
        hit = { record = record, shell = shell, distance = distance, hostile = false }
        seen[crew] = hit
    elseif distance < hit.distance then
        hit.record, hit.shell, hit.distance = record, shell, distance
    end
    if Retreat.stance(record, player) == "hostile" then hit.hostile = true end
end

function Retreat.warningNoise(shell, x, y, z, radius, volume)
    local lab = ProjectALife.Experiments
    if lab == nil or lab.enabled("ghsync2_warning_noise") ~= true then
        addSound(shell, x, y, z, radius, volume)
        return
    end
    local investigation = ProjectALife.Investigation
    if investigation ~= nil and type(investigation.noteShot) == "function" then
        pcall(investigation.noteShot, shell, x, y, z, radius, volume)
    end
    addSound(nil, x, y, z, radius, volume)
end

function Retreat.warningShot(hit, player, now)
    local act = ProjectALife.HostileAct
    local members = act.crewOf(hit.record, hit.shell)
    if #members == 0 then members[1] = { record = hit.record, shell = hit.shell } end
    table.sort(members, function(a, b) return tostring(a.record.uid) < tostring(b.record.uid) end)
    local order = { { record = hit.record, shell = hit.shell } }
    for index = 1, #members do order[#order + 1] = members[index] end
    for index = 1, #order do
        local shell = order[index].shell
        local fired = false
        if shell ~= nil then
            pcall(function()
                local weapon = shell:getPrimaryHandItem()
                if weapon == nil or weapon:isRanged() ~= true then return end
                local sound = weapon:getSwingSound()
                if sound ~= nil and sound ~= "" then
                    if type(isServer) == "function" and isServer() and type(sendPlaySound) == "function" then
                        sendPlaySound(sound, false, shell)
                    elseif type(shell.getEmitter) == "function" then
                        ProjectALife.SoundVolume.playEmitter("combat", shell:getEmitter(), sound)
                    end
                end
                if type(addSound) == "function" then
                    Retreat.warningNoise(shell, math.floor(shell:getX()), math.floor(shell:getY()), math.floor(shell:getZ()),
                        Retreat.settings.soundVolume, Retreat.settings.soundVolume)
                end
                fired = true
            end)
        end
        if fired then return true end
    end
    return false
end

function Retreat.say(record, kind, step, distance, now)
    local id = tostring(record.uid)
    local last = Retreat.loggedAt[id]
    if last ~= nil and now >= last and now - last < Retreat.settings.logGapMs then return end
    Retreat.loggedAt[id] = now
    pcall(print, "[ALIFE] aimretreat uid=" .. id .. " kind=" .. tostring(kind) .. " step=" .. tostring(step)
        .. " dist=" .. string.format("%.1f", distance))
end

function Retreat.fire(hit, player, rkey, now)
    local act, ask = ProjectALife.HostileAct, ProjectALife.GroupAsk
    local done = act.turn(hit.record, hit.shell, player, "retreat", now)
    if ask ~= nil and type(ask.escalate) == "function" then
        pcall(ask.escalate, hit.record, hit.shell, player, rkey, now, "aim_retreat")
    end
    Retreat.metrics.fires = Retreat.metrics.fires + 1
    return done == true
end

function Retreat.advance(crew, hit, player, rkey, now)
    local s = Retreat.settings
    local state = Retreat.crews[crew]
    if state == nil or now < state.seenMs or now - state.seenMs > s.graceMs then
        state = { sinceMs = now, seenMs = now, minDistance = hit.distance, step = 0, retreating = false }
        Retreat.crews[crew] = state
        Retreat.metrics.tracked = Retreat.metrics.tracked + 1
    end
    state.seenMs = now
    if hit.distance < state.minDistance then state.minDistance = hit.distance end
    if not state.retreating and hit.distance - state.minDistance >= Retreat.tiles() then
        state.retreating = true
        Retreat.metrics.retreats = Retreat.metrics.retreats + 1
    end
    if not state.retreating or state.step >= 3 then return 0 end
    if now - state.sinceMs < Retreat.holdMs() then return 0 end
    local kind = hit.hostile and "hostile" or "careful"
    local by = Retreat.metrics.byKind
    if state.step == 0 and not hit.hostile then
        state.step, state.stepAtMs = 1, now
        Retreat.metrics.warnings = Retreat.metrics.warnings + 1
        by.careful_warn = (by.careful_warn or 0) + 1
        Retreat.say(hit.record, kind, "warn", hit.distance, now)
        Retreat.warningShot(hit, player, now)
        return 1
    end
    if hit.hostile or now - state.stepAtMs >= Retreat.stepMs() then
        state.step = 3
        by[kind .. "_fire"] = (by[kind .. "_fire"] or 0) + 1
        Retreat.say(hit.record, kind, "fire", hit.distance, now)
        return Retreat.fire(hit, player, rkey, now) and 1 or 0
    end
    return 0
end

function Retreat.player(player, now)
    local aim, act = ProjectALife.AimWatch, ProjectALife.HostileAct
    local rkey, skey = aim.keys(player)
    if rkey == nil then return 0 end
    local px, py = act.xy(player)
    if px == nil then return 0 end
    local seen = {}
    for _, row in pairs(aim.rows) do
        if row.rkey == rkey and row.latched == true and row.kind == "ranged" and aim.latched(row.uid, rkey, now) then
            Retreat.consider(row, player, rkey, skey, px, py, seen, now)
        end
    end
    local acted = 0
    for crew, hit in pairs(seen) do
        acted = acted + Retreat.advance(crew, hit, player, rkey, now)
    end
    return acted
end

function Retreat.prune(now)
    if now < Retreat.nextPruneAtMs then return end
    Retreat.nextPruneAtMs = now + Retreat.settings.pruneMs
    for id, state in pairs(Retreat.crews) do
        if now < state.seenMs or now - state.seenMs > Retreat.settings.pruneMs then Retreat.crews[id] = nil end
    end
    for id, at in pairs(Retreat.loggedAt) do
        if now < at or now - at > Retreat.settings.pruneMs then Retreat.loggedAt[id] = nil end
    end
end

function Retreat.tick(now)
    if not Retreat.enabled() then return 0 end
    now = tonumber(now) or Retreat.now()
    if now - Retreat.lastTickAtMs < Retreat.settings.tickMs then return 0 end
    Retreat.lastTickAtMs = now
    Retreat.metrics.ticks = Retreat.metrics.ticks + 1
    Retreat.prune(now)
    local speech, aim, act = ProjectALife.Speech, ProjectALife.AimWatch, ProjectALife.HostileAct
    if speech == nil or aim == nil or act == nil or type(speech.authoritative) ~= "function" or not speech.authoritative() then
        return 0
    end
    local presence = ProjectALife.ModuleTalkPresence
    if presence == nil or type(presence.players) ~= "function" then return 0 end
    local acted = 0
    for _, player in ipairs(presence.players()) do
        if aim.alive(player) then acted = acted + Retreat.player(player, now) end
    end
    return acted
end

function Retreat.qaLine()
    local m = Retreat.metrics
    local states = {}
    for name, count in pairs(m.byKind) do states[#states + 1] = name .. "=" .. count end
    table.sort(states)
    return string.format("[ALIFE-QA] AimRetreat: ticks=%d tracked=%d retreats=%d warnings=%d fires=%d covered=%d kinds=%s",
        m.ticks, m.tracked, m.retreats, m.warnings, m.fires, m.covered, #states > 0 and table.concat(states, ",") or "-")
end

return Retreat
