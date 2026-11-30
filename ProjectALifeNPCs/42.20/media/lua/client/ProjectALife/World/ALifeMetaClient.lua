require "ProjectALife/Audio/ALifeSoundVolume"
require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/World/ALifeMetaEvents"
require "ProjectALife/Audio/ALifeAudioWire"
require "ProjectALife/Audio/ALifeAudioPolicy"
require "ProjectALife/World/ALifeMetaMeme"

ProjectALife = ProjectALife or {}

local MetaClient = {
    seen = {},
    active = {},
    metrics = { received = 0, played = 0, dropped = 0 },
}
ProjectALife.MetaClient = MetaClient

local function nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

local function seeded(seed)
    local value = math.floor(tonumber(seed) or 1) % 2147483647
    if value == 0 then value = 1 end
    return function()
        value = (value * 48271) % 2147483647
        return value / 2147483647
    end
end

local function emitterAt(x, y, z)
    local emitter
    pcall(function() emitter = getWorld():getFreeEmitter(x, y, z or 0) end)
    return emitter
end

local function play(emitter, name, volume)
    if emitter == nil or not ProjectALife.MetaEvents.soundAllowed(name) then return nil end
    return ProjectALife.AudioPolicy.playLocal(emitter, name, volume)
end

local function stop(event)
    pcall(function()
        ProjectALife.AudioPolicy.stopNamed(event.emitter, event.loop, event.loopName)
        ProjectALife.AudioPolicy.forgetLoop(event.emitter, event.loopName)
        ProjectALife.AudioPolicy.stopOwned(event.emitter, event.voice, event.voiceName)
    end)
end

function MetaClient.plan(kind, seed, startedAt, town)
    local random = seeded(seed)
    local event = {
        kind = tostring(kind or ""),
        startedAt = tonumber(startedAt) or 0,
        nextAt = tonumber(startedAt) or 0,
        random = random,
        shots = 0,
    }

    local day
    pcall(function() day = getGameTime():getWorldAgeHours() / 24 end)
    if event.kind == "gunfire" then
        local custom = ProjectALife.MetaEvents.sounds.distantFire
        local share = tonumber(ProjectALife.MetaEvents.settings.customFireShare) or 0
        if type(custom) == "table" and #custom > 0 and random() < share then
            event.oneShot = custom[1 + math.floor(random() * #custom) % #custom]
            event.oneShotVolume = 1
            event.durationMs = 45000
        else
            event.remaining = 4 + math.floor(random() * 6)
            event.durationMs = 20000 + math.floor(random() * 20001)
        end
    elseif event.kind == "heli" then
        event.durationMs = 60000 + math.floor(random() * 30001)
        event.bearing = random() * math.pi * 2

        local passes = ProjectALife.MetaEvents.sounds.heliPass
        if type(passes) == "table" and #passes > 0 and random() < 0.66 then
            event.pass = passes[1 + math.floor(random() * #passes) % #passes]
        end
    elseif event.kind == "military" then
        event.durationMs = 60000 + math.floor(random() * 60001)
        event.remaining = 18 + math.floor(random() * 19)
        event.bearing = random() * math.pi * 2
    elseif event.kind == "crash" then

        event.oneShot = ProjectALife.MetaEvents.crashForRoll(random())

        event.oneShotVolume = 1
        event.followUp = ProjectALife.MetaEvents.sounds.crashAftermath
        event.followUpAt = (tonumber(startedAt) or 0) + 3000 + math.floor(random() * 3001)
        event.durationMs = 45000
    elseif event.kind == "ambience" then
        event.oneShot = ProjectALife.MetaEvents.ambienceForRoll(random(), day, town)
        event.oneShotVolume = 1
        event.durationMs = 45000

        if random() < 0.5 then
            local second = ProjectALife.MetaEvents.ambienceForRoll(random(), day, town)
            if second ~= nil and second ~= event.oneShot then
                event.followUps = { { at = (tonumber(startedAt) or 0)
                    + 3000 + math.floor(random() * 5001), name = second } }
            end
        end

        if type(event.oneShot) == "string" and string.sub(event.oneShot, 1, 13) == "PALWorldEerie" then
            local eerie = {}
            for _, name in ipairs(ProjectALife.MetaEvents.sounds.ambience) do
                if string.sub(name, 1, 13) == "PALWorldEerie" and name ~= event.oneShot then eerie[#eerie + 1] = name end
            end
            local count = 1 + math.floor(random() * 2)
            local at = tonumber(startedAt) or 0
            event.followUps = {}
            for step = 1, math.min(count, #eerie) do
                at = at + 4000 + math.floor(random() * 6001)
                event.followUps[#event.followUps + 1] = { at = at, name = table.remove(eerie, 1 + math.floor(random() * #eerie)) }
            end
        end
        ProjectALife.MetaMeme.apply(event, day, random)
    elseif event.kind == "trainer" then
        if ProjectALife.MetaMeme.planForced(event) == nil then return nil end
    else
        return nil
    end
    return event
end

function MetaClient.heliMuted()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("heli_off_total") == true and not MetaClient.helicoptersAllowed()
end

function MetaClient.onEvent(payload)
    if type(payload) ~= "table" or payload.eventId == nil then return false end
    MetaClient.metrics.received = MetaClient.metrics.received + 1
    local id = tostring(payload.eventId)
    if MetaClient.seen[id] then
        MetaClient.metrics.dropped = MetaClient.metrics.dropped + 1
        return false
    end
    if payload.kind == "opener" then
        MetaClient.seen[id] = true
        return MetaClient.openerArm("debug", true, payload.seed)
    end
    local now = nowMs()
    local event = MetaClient.plan(payload.kind, payload.seed, now, payload.town)
    if event == nil then return false end
    if event.kind == "heli" and MetaClient.heliMuted() then return false end
    event.id = id
    event.x, event.y, event.z = tonumber(payload.x) or 0,
        tonumber(payload.y) or 0, tonumber(payload.z) or 0
    event.emitter = emitterAt(event.x, event.y, event.z)
    if event.emitter == nil then return false end
    if (event.kind == "heli" or event.kind == "military") and not MetaClient.heliMuted() then

        if event.pass ~= nil then
            event.voice, event.voiceName = play(event.emitter, event.pass, 1)
        else
            event.loop, event.loopName = play(event.emitter, ProjectALife.MetaEvents.sounds.heli, 0.5)
        end

        if event.loop ~= nil then
            pcall(function()
                ProjectALife.AudioPolicy.watchLoop(event.emitter, event.loop, event.loopName,
                    now + event.durationMs + 5000, now)
            end)
        end
    end
    if type(event.oneShot) == "string" and string.sub(event.oneShot, 1, 13) == "PALWorldEerie" then

        local until_ = tonumber(MetaClient.eerieCooldownUntilMs)
        if until_ ~= nil and now < until_ then
            event.followUps = nil
            event.oneShot = "PALWorldCarAlarm"
        else
            MetaClient.eerieCooldownUntilMs = now + MetaClient.eerieCooldownMs
        end
    end
    if event.oneShot ~= nil then
        event.voice, event.voiceName = play(event.emitter, event.oneShot, event.oneShotVolume or 0.9)
    end
    MetaClient.seen[id] = true
    MetaClient.active[#MetaClient.active + 1] = event
    MetaClient.metrics.played = MetaClient.metrics.played + 1
    return true
end

local function gunshot(event, now)
    if event.remaining == nil or event.remaining <= 0 or now < event.nextAt then return end
    local bank = ProjectALife.MetaEvents.sounds.gunfire
    local index = 1 + math.floor(event.random() * #bank) % #bank
    play(event.emitter, bank[index], event.kind == "military" and 0.65 or 0.45)
    event.remaining = event.remaining - 1
    event.shots = event.shots + 1
    local left = math.max(1, event.remaining)
    local untilDone = math.max(250, event.startedAt + event.durationMs - now)
    event.nextAt = now + math.max(250, math.floor(untilDone / left
        * (0.55 + event.random() * 0.9)))
end

local function moveHeli(event, now)
    if event.kind ~= "heli" and event.kind ~= "military" then return end

    local policy = ProjectALife.AudioPolicy
    if policy == nil or not policy.stillPlaying(event.emitter,
            event.loopName or event.voiceName) then return end
    local elapsedSeconds = math.max(0, now - event.startedAt) / 1000
    local x = event.x + math.cos(event.bearing) * elapsedSeconds * 8
    local y = event.y + math.sin(event.bearing) * elapsedSeconds * 8
    pcall(function() event.emitter:setPos(x, y, event.z) end)
end

function MetaClient.busy(event, now)
    if event.voice == nil then return false end
    now = tonumber(now) or nowMs()
    if event.voiceWaitSinceMs == nil then event.voiceWaitSinceMs = now end
    if now - event.voiceWaitSinceMs > 20000 then
        event.voiceWaitSinceMs = nil
        return false
    end

    local policy = ProjectALife.AudioPolicy
    local playing = policy ~= nil and policy.stillPlaying(event.emitter, event.voiceName)
    if not playing then event.voiceWaitSinceMs = nil end
    return playing
end

local function tick()
    local now, index = nowMs(), 1
    MetaClient.openerTick()

    ProjectALife.AudioPolicy.sweepLoops(now)
    while index <= #MetaClient.active do
        local event = MetaClient.active[index]
        if now >= event.startedAt + event.durationMs then
            stop(event)
            table.remove(MetaClient.active, index)
        else
            if event.kind == "gunfire" or event.kind == "military" then gunshot(event, now) end
            if event.followUp ~= nil and event.followUpAt ~= nil and now >= event.followUpAt
                    and not MetaClient.busy(event, now) then
                event.voice, event.voiceName = play(event.emitter, event.followUp, 0.7)
                event.followUp = nil
            end
            if type(event.followUps) == "table" and event.followUps[1] ~= nil and now >= event.followUps[1].at
                    and not MetaClient.busy(event, now) then
                local next_ = table.remove(event.followUps, 1)
                event.voice, event.voiceName = play(event.emitter, next_.name, event.oneShotVolume or 0.75)
            end
            moveHeli(event, now)
            index = index + 1
        end
    end
end

MetaClient.eerieCooldownMs = 1200000
function MetaClient.debugPlay(kind)
    local x, y, z = 0, 0, 0
    pcall(function()
        local player = getSpecificPlayer(0)
        x, y, z = player:getX() + 42, player:getY() - 42, player:getZ()
    end)
    MetaClient.debugSequence = (MetaClient.debugSequence or 0) + 1
    return MetaClient.onEvent({ eventId = "debug:" .. tostring(MetaClient.debugSequence),
        kind = tostring(kind or "ambience"), x = x, y = y, z = z,
        seed = math.floor(nowMs() % 2147483646) + 1 })
end

MetaClient.firstDay = {
    untilHours = 24,
    minGapMinutes = 360,
    maxGapMinutes = 720,
    chancePercent = 5,
    minDistance = 60,
    maxDistance = 150,
    sounds = { "PALWorldPoliceSiren", "PALWorldCarAlarm", "PALWorldDistress1",
        "PALWorldDistress2", "PALWorldScream" },
    nextAtHours = nil,
}

function MetaClient.firstDayNextHours(hours, roll)
    local settings = MetaClient.firstDay
    local span = settings.maxGapMinutes - settings.minGapMinutes
    return (tonumber(hours) or 0)
        + (settings.minGapMinutes + span * math.max(0, math.min(1, tonumber(roll) or 0))) / 60
end

function MetaClient.firstDayBeat(hours, roll, pick)
    local settings = MetaClient.firstDay
    hours = tonumber(hours)
    if hours == nil or hours > settings.untilHours then return nil end
    if settings.nextAtHours == nil then
        local memory = MetaClient.airRaidMemory()
        local saved = memory ~= nil and tonumber(memory.beatNext) or nil
        if saved ~= nil and saved > hours - 2 then
            settings.nextAtHours = saved
        else
            settings.nextAtHours = MetaClient.firstDayNextHours(hours, roll)
            if memory ~= nil then memory.beatNext = settings.nextAtHours end
        end
        return nil
    end
    if hours < settings.nextAtHours then return nil end
    settings.nextAtHours = MetaClient.firstDayNextHours(hours, roll)
    do
        local memory = MetaClient.airRaidMemory()
        if memory ~= nil then memory.beatNext = settings.nextAtHours end
    end
    if (tonumber(roll) or 0) * 100 >= settings.chancePercent then return nil end
    local bank = settings.sounds
    local index = 1 + math.floor((tonumber(pick) or 0) * #bank) % #bank
    return bank[index]
end

local function roll()
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return math.random()
end

MetaClient.openingFired = {}

function MetaClient.openingDone(slot)
    local memory = MetaClient.airRaidMemory()
    return memory ~= nil and memory["opening:" .. tostring(slot)] == true
end

function MetaClient.markOpening(slot)
    local memory = MetaClient.airRaidMemory()
    if memory ~= nil then memory["opening:" .. tostring(slot)] = true end
end

function MetaClient.quietCue(name)
    local policy = ProjectALife.AudioPolicy
    return policy ~= nil and type(policy.heliQuiet) == "function" and policy.heliQuiet(name) == true
end

function MetaClient.helicoptersAllowed()
    local calm = ProjectALife.HeliCalm
    if calm ~= nil and calm.off() then return false end
    local settings = ProjectALife.Settings
    if settings ~= nil and type(settings.helicoptersAllowed) == "function" then
        return settings.helicoptersAllowed() == true
    end
    local flag
    pcall(function() flag = SandboxVars.ALife.Raid_Helicopter end)
    return flag ~= false
end

function MetaClient.openingDue(elapsedMs, spent)
    local minutes = (tonumber(elapsedMs) or 0) / 60000
    for _, cue in ipairs(ProjectALife.MetaEvents.openingCues()) do
        if (spent == nil or spent[cue.slot] ~= true)
                and minutes >= (tonumber(cue.minutes) or 0) then
            return cue
        end
    end
    return nil
end

function MetaClient.openingBeat(now)
    local meta = ProjectALife.MetaEvents
    local opening = meta ~= nil and meta.opening or nil
    if opening == nil or opening.enabled ~= true then return false end
    if meta.settings.enabled ~= true then return false end
    now = tonumber(now) or nowMs()

    if MetaClient.openingStartedMs == nil then
        local present = false
        pcall(function() present = getSpecificPlayer(0) ~= nil end)
        if not present then return false end
        MetaClient.openingStartedMs = now
        return false
    end
    if now < (MetaClient.openingQuietUntilMs or -1e12) then return false end
    local hours
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    hours = tonumber(hours) or 0
    if hours >= (tonumber(opening.untilHours) or 168) then return false end
    local cue = MetaClient.openingDue(now - MetaClient.openingStartedMs, MetaClient.openingFired)
    if cue == nil then return false end

    if MetaClient.openingDone(cue.slot)
            or (cue.heli == true and not MetaClient.helicoptersAllowed())
            or (cue.heli == true and not meta.sirenAircraftAllowed())
            or (cue.heli == true and MetaClient.quietCue(cue.name))
            or not meta.raidSoundAllowed(cue.name)
            or not meta.soundAllowed(cue.name)
            or not meta.soundAllowedOnDay(cue.name, hours / 24) then
        MetaClient.openingFired[cue.slot] = true
        return false
    end
    local played = false
    pcall(function()
        local player = getSpecificPlayer(0)
        if player == nil then return end
        local angle = roll() * math.pi * 2
        local near = tonumber(cue.near) or 0
        local distance = near + math.max(0, (tonumber(cue.far) or near) - near) * roll()
        local x, y = MetaClient.distantXY(player, math.cos(angle) * distance, math.sin(angle) * distance)
        local emitter = emitterAt(math.floor(x), math.floor(y), player:getZ())
        if emitter ~= nil and play(emitter, cue.name, tonumber(opening.volume) or 1) ~= nil then
            played = true
        end
    end)
    if not played then

        local late = (now - MetaClient.openingStartedMs) / 60000
            - (tonumber(cue.minutes) or 0)
        if late > (tonumber(opening.graceMinutes) or 3) then
            MetaClient.openingFired[cue.slot] = true
        end
        return false
    end
    MetaClient.markOpening(cue.slot)
    MetaClient.openingFired[cue.slot] = true
    MetaClient.openingQuietUntilMs = now + (tonumber(opening.minGapMinutes) or 1) * 60000
    return true
end

function MetaClient.firstDayTick()
    if ProjectALife.MetaEvents.settings.enabled ~= true then return end

    local now = nowMs()
    local support = ProjectALife.SupportClient
    local flying = support ~= nil and support.heli ~= nil

    if #MetaClient.active == 0 and not flying and MetaClient.openingBeat(now) then
        MetaClient.firstDayQuietUntilMs = now + 600000
        return
    end
    if MetaClient.firstDay.untilHours <= 0 then return end
    if now < (MetaClient.firstDayQuietUntilMs or -1e12) or #MetaClient.active > 0 then return end
    if flying then return end

    if MetaClient.airRaidRepeats() then
        MetaClient.firstDayQuietUntilMs = now + 600000
        return
    end
    local hours
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    local name = MetaClient.firstDayBeat(hours, roll(), roll())
    if name == nil then return end
    MetaClient.firstDayQuietUntilMs = now + 600000
    pcall(function()
        local player = getSpecificPlayer(0)
        if player == nil then return end
        local settings = MetaClient.firstDay
        local angle = roll() * math.pi * 2
        local distance = settings.minDistance
            + (settings.maxDistance - settings.minDistance) * roll()
        local x, y = MetaClient.distantXY(player, math.cos(angle) * distance, math.sin(angle) * distance)
        local emitter = emitterAt(math.floor(x), math.floor(y), player:getZ())
        if emitter ~= nil then play(emitter, name, 0.85) end
    end)
end

function MetaClient.silence()
    MetaClient.openerCancel("silenced")
    for _, event in ipairs(MetaClient.active) do stop(event) end
    MetaClient.active = {}
    ProjectALife.AudioPolicy.stopAllLoops()
end

function MetaClient.reset()
    MetaClient.silence()
    MetaClient.seen = {}
    MetaClient.firstDay.nextAtHours, MetaClient.firstDayQuietUntilMs = nil, nil
    MetaClient.sessionAlarmPlayed = nil
    MetaClient.openingFired = {}
    MetaClient.openingStartedMs, MetaClient.openingQuietUntilMs = nil, nil
    MetaClient.openerRun, MetaClient.openerLatched, MetaClient.openerProbe = nil, false, false
    MetaClient.openerMetrics = MetaClient.openerFresh()
    ProjectALife.MetaOpener.metrics = MetaClient.openerMetrics
end

function MetaClient.distantXY(player, dx, dy)
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    local source = ProjectALife.AudioSource
    if source == nil then return px + dx, py + dy end
    local point = source.distant({ x = px, y = py }, { x = px + dx, y = py + dy, z = pz }, false)
    return point.x, point.y
end

function MetaClient.worldFirstDay()
    local hours
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return (tonumber(hours) or 0) < 24
end

MetaClient.airRaidFired = {}

function MetaClient.airRaidMemory()
    local memory
    pcall(function()
        local player = getSpecificPlayer(0)
        if player == nil then return end
        local data = player:getModData()
        if data == nil then return end
        if type(data.ProjectALifeAirRaid) ~= "table" then data.ProjectALifeAirRaid = {} end
        memory = data.ProjectALifeAirRaid
    end)
    return memory
end

function MetaClient.airRaidDone(slot)
    local memory = MetaClient.airRaidMemory()
    return memory ~= nil and memory[tostring(slot)] == true
end

function MetaClient.markAirRaid(slot)
    local memory = MetaClient.airRaidMemory()
    if memory ~= nil then memory[tostring(slot)] = true end
end

function MetaClient.airRaidRepeats()
    local hours
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    hours = tonumber(hours)
    if hours == nil or hours >= 24 then return false end
    local slot = hours >= 16 and 2 or hours >= 8 and 1 or nil
    if slot == nil or MetaClient.airRaidFired[slot] then return false end

    if MetaClient.airRaidDone(slot) then
        MetaClient.airRaidFired[slot] = true
        return false
    end
    MetaClient.airRaidFired[slot] = true
    local settings = ProjectALife.MetaEvents and ProjectALife.MetaEvents.settings or {}
    if settings.enabled == false then return false end
    local siren = ProjectALife.AudioWire ~= nil and ProjectALife.AudioWire.airRaidName() or "PALWorldAirRaidSiren"
    if not ProjectALife.MetaEvents.soundAllowed(siren) then return false end
    if not ProjectALife.MetaEvents.raidSoundAllowed(siren) then return false end
    local played = false
    pcall(function()
        local player = getSpecificPlayer(0)
        if player == nil then return end
        local x, y = MetaClient.distantXY(player, 8, -8)
        local emitter = emitterAt(x, y, player:getZ())
        if emitter ~= nil and play(emitter, siren, 0.45) ~= nil then played = true end
    end)
    if played then MetaClient.markAirRaid(slot) end
    return played
end

function MetaClient.sessionAlarm(force)
    if MetaClient.sessionAlarmPlayed == true then return false end
    MetaClient.sessionAlarmPlayed = true
    local settings = ProjectALife.MetaEvents and ProjectALife.MetaEvents.settings or {}
    if settings.enabled == false then return false end
    local name = ProjectALife.MetaEvents.sounds.sessionAlarm

    local firstDaySiren = MetaClient.worldFirstDay()
    if firstDaySiren then
        name = ProjectALife.AudioWire ~= nil and ProjectALife.AudioWire.airRaidName() or "PALWorldAirRaidSiren"

        if force ~= true and MetaClient.airRaidDone(0) then return false end
    elseif force ~= true then
        MetaClient.markAirRaid("over")
        return false
    end
    if not ProjectALife.MetaEvents.soundAllowed(name) then return false end
    if force ~= true and not ProjectALife.MetaEvents.raidSoundAllowed(name) then return false end

    local played = false
    pcall(function()
        local player = getSpecificPlayer(0)
        if player == nil then return end
        local x, y = MetaClient.distantXY(player, 8, -8)
        local emitter = emitterAt(x, y, player:getZ())
        if emitter == nil then return end
        if play(emitter, name, ProjectALife.MetaEvents.isSiren(name) and 0.45 or 1) ~= nil then played = true end
    end)
    if not played then
        pcall(function()
            ProjectALife.SoundVolume.playUI(ProjectALife.SoundVolume.categoryOf(name, nil, "meta"), name)
            played = true
        end)
    end
    if played and firstDaySiren then MetaClient.markAirRaid(0) end
    return played
end

function MetaClient.openerFresh()
    return { armed = 0, started = 0, finished = 0, aborted = 0, refused = 0, replays = 0,
        stepsPlayed = 0, stepsSkipped = 0, shots = 0, lastReason = "none", steps = {} }
end

MetaClient.openerMetrics = MetaClient.openerFresh()
MetaClient.openerRun = nil
MetaClient.openerLatched = false
MetaClient.openerProbe = false
ProjectALife.MetaOpener = { metrics = MetaClient.openerMetrics }

function MetaClient.openerLog(text)
    print("[ALIFE-QA] MetaOpener " .. text)
end

function MetaClient.openerQaLine()
    local metrics = MetaClient.openerMetrics
    local rows = {}
    for _, step in ipairs(ProjectALife.MetaEvents.opener.steps) do
        rows[#rows + 1] = step.slot .. ":" .. tostring(metrics.steps[step.slot] or "-")
    end
    return "[ALIFE-QA] MetaOpener: armed=" .. tostring(metrics.armed) .. " started=" .. tostring(metrics.started)
        .. " finished=" .. tostring(metrics.finished) .. " aborted=" .. tostring(metrics.aborted)
        .. " refused=" .. tostring(metrics.refused) .. " replays=" .. tostring(metrics.replays)
        .. " stepsPlayed=" .. tostring(metrics.stepsPlayed) .. " stepsSkipped=" .. tostring(metrics.stepsSkipped)
        .. " shots=" .. tostring(metrics.shots) .. " last=" .. tostring(metrics.lastReason)
        .. " steps=" .. table.concat(rows, ",")
end

function MetaClient.openerPlayer()
    if type(getSpecificPlayer) ~= "function" then return nil end
    return getSpecificPlayer(0)
end

function MetaClient.openerHours()
    if type(getGameTime) ~= "function" then return nil end
    local gameTime = getGameTime()
    if gameTime == nil or type(gameTime.getWorldAgeHours) ~= "function" then return nil end
    return tonumber(gameTime:getWorldAgeHours())
end

function MetaClient.openerDone()
    local memory = MetaClient.airRaidMemory()
    return memory ~= nil and memory.opener == true
end

function MetaClient.openerMark()
    local memory = MetaClient.airRaidMemory()
    if memory ~= nil then memory.opener = true end
end

function MetaClient.openerRefuse(why, reason)
    local metrics = MetaClient.openerMetrics
    metrics.refused = metrics.refused + 1
    metrics.lastReason = reason
    MetaClient.openerLog("refused why=" .. tostring(why) .. " reason=" .. reason)
    return false, reason
end

function MetaClient.openerArm(why, forced, seed)
    local meta = ProjectALife.MetaEvents
    local opener = meta.opener
    if type(opener) ~= "table" or opener.enabled ~= true then
        return MetaClient.openerRefuse(why, "opener_disabled")
    end
    if meta.settings.enabled ~= true then return MetaClient.openerRefuse(why, "meta_disabled") end
    local hours = MetaClient.openerHours()
    if forced ~= true then
        if MetaClient.openerRun ~= nil or MetaClient.openerLatched == true then
            return MetaClient.openerRefuse(why, "already_this_session")
        end
        if MetaClient.openerDone() then return MetaClient.openerRefuse(why, "already_played") end
        if hours == nil then return MetaClient.openerRefuse(why, "no_world_clock") end
        if hours >= (tonumber(opener.untilWorldHours) or 24) then
            return MetaClient.openerRefuse(why, "world_not_new")
        end
        MetaClient.openerLatched = true
    end
    local now = nowMs()
    local random = seeded(tonumber(seed) or (now % 2147483646) + 1)
    local run = { why = why, forced = forced == true, phase = "waiting", armedMs = now, lastMs = now,
        settledMs = 0, elapsedMs = 0, random = random, hours0 = hours or 0, fired = {}, plans = {},
        queue = {}, movers = {}, played = 0, skipped = 0, shots = 0 }
    run.cityBearing = random() * math.pi * 2
    MetaClient.openerRun = run
    local metrics = MetaClient.openerMetrics
    if run.forced then metrics.replays = metrics.replays + 1 else metrics.armed = metrics.armed + 1 end
    MetaClient.openerLog("armed why=" .. tostring(why) .. " forced=" .. tostring(run.forced)
        .. " world_hours=" .. string.format("%.2f", run.hours0))
    return true
end

function MetaClient.openerOnNewGame()
    return MetaClient.openerArm("new_game", false, nil)
end

function MetaClient.openerProbeFresh()
    if MetaClient.openerRun ~= nil or MetaClient.openerLatched == true then
        MetaClient.openerProbe = false
        return false
    end
    local player = MetaClient.openerPlayer()
    if player == nil then return false end
    MetaClient.openerProbe = false
    if type(player.getHoursSurvived) ~= "function" then return false end
    local survived = tonumber(player:getHoursSurvived())
    local limit = tonumber(ProjectALife.MetaEvents.opener.freshCharacterHours) or 0.1
    if survived == nil or survived >= limit then return false end
    return MetaClient.openerArm("fresh_character", false, nil)
end

function MetaClient.openerRegisterQa()
    local window = ALifeDebugSpawnerWindow
    if type(window) ~= "table" or type(window.clientQANames) ~= "table" then return false end
    for _, name in ipairs(window.clientQANames) do
        if name == "MetaOpener" then return true end
    end
    window.clientQANames[#window.clientQANames + 1] = "MetaOpener"
    return true
end

function MetaClient.openerOnGameStart()
    MetaClient.openerRegisterQa()
    MetaClient.openerProbe = true
    return MetaClient.openerProbeFresh()
end

function MetaClient.openerReady(player)
    if player == nil then return false, "no_player" end
    if type(player.isDead) == "function" and player:isDead() then return false, "dead" end
    if type(player.getCurrentSquare) ~= "function" or player:getCurrentSquare() == nil then
        return false, "no_square"
    end
    if type(isGamePaused) == "function" and isGamePaused() then return false, "paused" end
    if type(player.isAsleep) == "function" and player:isAsleep() then return false, "asleep" end
    if type(player.isBlockMovement) == "function" and player:isBlockMovement() then return false, "blocked" end
    return true
end

function MetaClient.openerHold(emitter, handle, name)
    local now = nowMs()
    ProjectALife.AudioPolicy.watchLoop(emitter, handle, name, now + 90000, now)
end

function MetaClient.openerChoose(run, step)
    local meta = ProjectALife.MetaEvents
    local name = step.name
    if type(name) ~= "string" then
        local bank = meta.sounds[step.bank]
        if type(bank) ~= "table" or #bank == 0 then return nil, "bank_empty" end
        if step.bank == "crash" then
            name = meta.crashForRoll(run.random())
        else
            name = bank[1 + math.floor(run.random() * #bank) % #bank]
        end
    end
    if not meta.soundAllowed(name) then return nil, "not_whitelisted" end
    if not meta.raidSoundAllowed(name) then return nil, "siren_aircraft_off" end
    if (step.gate == "siren" or step.gate == "heli") and not meta.sirenAircraftAllowed() then
        return nil, "siren_aircraft_off"
    end
    if step.gate == "heli" and not MetaClient.helicoptersAllowed() then return nil, "helicopters_off" end
    if step.gate == "heli" and MetaClient.quietCue(name) then return nil, "heli_quiet" end
    if not run.forced and not meta.soundAllowedOnDay(name, run.hours0 / 24) then return nil, "day_gate" end
    return name
end

function MetaClient.openerPlace(run, step, player)
    if player == nil then return nil end
    local random = run.random
    local bearing
    if step.cluster == true then
        bearing = run.cityBearing + (random() * 2 - 1) * (tonumber(step.spread) or 0.5)
    else
        bearing = random() * math.pi * 2
    end
    local minimum = tonumber(ProjectALife.MetaEvents.opener.minimumDistance) or 60
    local near = math.max(minimum, tonumber(step.near) or minimum)
    local far = math.max(near, tonumber(step.far) or near)
    local distance = near + (far - near) * random()
    local x = player:getX() + math.cos(bearing) * distance
    local y = player:getY() + math.sin(bearing) * distance
    local z = player:getZ()
    local speed = tonumber(step.speed)
    if speed == nil then return x, y, z, distance, bearing end
    local sign = 1
    if random() < 0.5 then sign = -1 end
    local hx, hy = -math.sin(bearing) * sign, math.cos(bearing) * sign
    local half = (tonumber(step.moveSeconds) or 12) / 2
    return x - hx * speed * half, y - hy * speed * half, z, distance, bearing, hx * speed, hy * speed
end

function MetaClient.openerSettle(run, step, result, reason, name, distance, bearing)
    run.fired[step.slot] = true
    local metrics = MetaClient.openerMetrics
    local line = "step=" .. step.slot .. " result=" .. result
    if result == "played" then
        run.played = run.played + 1
        metrics.stepsPlayed = metrics.stepsPlayed + 1
        metrics.steps[step.slot] = "played"
        line = line .. " sound=" .. tostring(name) .. " dist=" .. string.format("%.0f", distance)
            .. " bearing=" .. string.format("%.0f", bearing * 180 / math.pi)
    else
        run.skipped = run.skipped + 1
        metrics.stepsSkipped = metrics.stepsSkipped + 1
        metrics.steps[step.slot] = "skipped_" .. tostring(reason)
        metrics.lastReason = tostring(reason)
        line = line .. " reason=" .. tostring(reason)
    end
    MetaClient.openerLog(line .. " t=" .. string.format("%.1f", run.elapsedMs / 1000) .. "s")
    return result == "played"
end

function MetaClient.openerQueueShots(run, step, emitter)
    local low = math.max(1, math.floor(tonumber(step.shotsMin) or 1))
    local high = math.max(low, math.floor(tonumber(step.shotsMax) or low))
    local shots = math.min(high, low + math.floor(run.random() * (high - low + 1)))
    local gapLow = tonumber(step.gapMinMs) or 2000
    local gapSpan = math.max(0, (tonumber(step.gapMaxMs) or 4000) - gapLow)
    local bank = ProjectALife.MetaEvents.sounds[step.bank]
    local at = run.elapsedMs
    for _ = 2, shots do
        at = at + gapLow + math.floor(run.random() * gapSpan)
        run.queue[#run.queue + 1] = { at = at, emitter = emitter, tag = "shot", slot = step.slot,
            name = bank[1 + math.floor(run.random() * #bank) % #bank], volume = tonumber(step.volume) or 1 }
    end
end

function MetaClient.openerQueueAftermath(run, step, emitter, name)
    local meta = ProjectALife.MetaEvents
    local alarm = meta.sounds.crashAftermath
    if type(alarm) ~= "string" then return end
    local opener = meta.opener
    local low = tonumber(opener.aftermathMinMs) or 3000
    local span = math.max(0, (tonumber(opener.aftermathMaxMs) or 6000) - low)
    run.queue[#run.queue + 1] = { at = run.elapsedMs + low + math.floor(run.random() * span),
        emitter = emitter, name = alarm, tag = "aftermath", slot = step.slot,
        volume = tonumber(opener.aftermathVolume) or 0.7, waitName = name,
        waitUntil = run.elapsedMs + (tonumber(opener.aftermathWaitMs) or 20000) }
end

function MetaClient.openerFire(run, step)
    local opener = ProjectALife.MetaEvents.opener
    local plan = run.plans[step.slot]
    if plan == nil then
        local name, reason = MetaClient.openerChoose(run, step)
        if name == nil then return MetaClient.openerSettle(run, step, "skipped", reason) end
        plan = { name = name }
        run.plans[step.slot] = plan
    end
    local x, y, z, distance, bearing, vx, vy = MetaClient.openerPlace(run, step, MetaClient.openerPlayer())
    if x == nil then return MetaClient.openerSettle(run, step, "skipped", "no_position") end
    local emitter = emitterAt(x, y, z)
    local handle
    if emitter ~= nil then handle = play(emitter, plan.name, tonumber(step.volume) or 1) end
    if handle == nil then
        if run.elapsedMs - step.atMs < (tonumber(opener.graceMs) or 3000) then return false end
        local reason = "play_failed"
        if emitter == nil then reason = "no_emitter" end
        return MetaClient.openerSettle(run, step, "skipped", reason)
    end
    MetaClient.openerHold(emitter, handle, plan.name)
    if vx ~= nil then
        run.movers[#run.movers + 1] = { emitter = emitter, name = plan.name, x = x, y = y, z = z,
            vx = vx, vy = vy, startMs = run.elapsedMs,
            untilMs = run.elapsedMs + (tonumber(step.moveSeconds) or 12) * 1000 }
    end
    if tonumber(step.shotsMax) ~= nil then
        run.shots = run.shots + 1
        MetaClient.openerMetrics.shots = MetaClient.openerMetrics.shots + 1
        MetaClient.openerQueueShots(run, step, emitter)
    end
    if step.aftermath == true then MetaClient.openerQueueAftermath(run, step, emitter, plan.name) end
    return MetaClient.openerSettle(run, step, "played", nil, plan.name, distance, bearing)
end

function MetaClient.openerExtra(run, item)
    local reason
    local handle
    if not ProjectALife.MetaEvents.soundAllowed(item.name) then
        reason = "not_whitelisted"
    else
        handle = play(item.emitter, item.name, item.volume)
        if handle == nil then reason = "play_failed" end
    end
    local line = "step=" .. item.slot .. " extra=" .. item.tag
    local stamp = " t=" .. string.format("%.1f", run.elapsedMs / 1000) .. "s"
    if handle == nil then
        MetaClient.openerLog(line .. " result=skipped reason=" .. tostring(reason) .. stamp)
        return false
    end
    MetaClient.openerHold(item.emitter, handle, item.name)
    if item.tag == "shot" then
        run.shots = run.shots + 1
        MetaClient.openerMetrics.shots = MetaClient.openerMetrics.shots + 1
    end
    MetaClient.openerLog(line .. " result=played sound=" .. item.name .. stamp)
    return true
end

function MetaClient.openerMove(run)
    local movers = run.movers
    local index = 1
    while index <= #movers do
        local mover = movers[index]
        local age = (run.elapsedMs - mover.startMs) / 1000
        local gone = run.elapsedMs >= mover.untilMs
        if not gone and age > 0.5 and not ProjectALife.AudioPolicy.stillPlaying(mover.emitter, mover.name) then
            gone = true
        end
        if gone then
            table.remove(movers, index)
        else
            if type(mover.emitter.setPos) == "function" then
                mover.emitter:setPos(mover.x + mover.vx * age, mover.y + mover.vy * age, mover.z)
            end
            index = index + 1
        end
    end
end

function MetaClient.openerDrain(run)
    local queue = run.queue
    local index = 1
    while index <= #queue do
        local item = queue[index]
        local due = run.elapsedMs >= item.at
        if due and item.waitName ~= nil and run.elapsedMs < item.waitUntil
                and ProjectALife.AudioPolicy.stillPlaying(item.emitter, item.waitName) then
            due = false
        end
        if due then
            table.remove(queue, index)
            MetaClient.openerExtra(run, item)
        else
            index = index + 1
        end
    end
    MetaClient.openerMove(run)
end

function MetaClient.openerAdvance(run)
    local steps = ProjectALife.MetaEvents.opener.steps
    for index = 1, #steps do
        local step = steps[index]
        if run.fired[step.slot] == nil and run.elapsedMs >= (tonumber(step.atMs) or 0) then
            MetaClient.openerFire(run, step)
        end
    end
end

function MetaClient.openerComplete(run)
    local steps = ProjectALife.MetaEvents.opener.steps
    for index = 1, #steps do
        if run.fired[steps[index].slot] == nil then return false end
    end
    return #run.queue == 0 and #run.movers == 0
end

function MetaClient.openerEnd(run, key, reason)
    local metrics = MetaClient.openerMetrics
    metrics[key] = metrics[key] + 1
    if key == "aborted" then metrics.lastReason = tostring(reason) end
    MetaClient.openerLog(tostring(key) .. " reason=" .. tostring(reason) .. " played=" .. tostring(run.played)
        .. " skipped=" .. tostring(run.skipped) .. " shots=" .. tostring(run.shots)
        .. " t=" .. string.format("%.1f", run.elapsedMs / 1000) .. "s")
    if MetaClient.openerRun == run then MetaClient.openerRun = nil end
end

function MetaClient.openerCancel(reason)
    local run = MetaClient.openerRun
    if run == nil then return false end
    MetaClient.openerEnd(run, "aborted", reason)
    return true
end

function MetaClient.openerBegin(run, now)
    run.phase = "running"
    run.elapsedMs = 0
    run.startedMs = now
    local metrics = MetaClient.openerMetrics
    metrics.started = metrics.started + 1
    if not run.forced then MetaClient.openerMark() end
    MetaClient.openerLog("started why=" .. tostring(run.why) .. " forced=" .. tostring(run.forced)
        .. " world_hours=" .. string.format("%.2f", run.hours0)
        .. " waited_ms=" .. string.format("%.0f", now - run.armedMs))
end

function MetaClient.openerTick()
    if MetaClient.openerProbe == true then MetaClient.openerProbeFresh() end
    local run = MetaClient.openerRun
    if run == nil then return end
    local opener = ProjectALife.MetaEvents.opener
    local now = nowMs()
    local delta = now - run.lastMs
    run.lastMs = now
    if delta < 0 then delta = 0 end
    local hitch = tonumber(opener.hitchMs) or 1000
    if delta > hitch then delta = hitch end
    local player = MetaClient.openerPlayer()
    if run.phase == "waiting" then
        local ready, reason = MetaClient.openerReady(player)
        if not ready then
            run.settledMs = 0
            if now - run.armedMs > (tonumber(opener.readyTimeoutMs) or 180000) then
                MetaClient.openerEnd(run, "aborted", "never_ready_" .. tostring(reason))
            end
            return
        end
        run.settledMs = run.settledMs + delta
        local settle = 0
        if not run.forced then settle = tonumber(opener.settleMs) or 2000 end
        if run.settledMs < settle then return end
        MetaClient.openerBegin(run, now)
    else
        if player == nil then return MetaClient.openerEnd(run, "aborted", "player_gone") end
        if type(player.isDead) == "function" and player:isDead() then
            return MetaClient.openerEnd(run, "aborted", "player_dead")
        end
        if type(isGamePaused) == "function" and isGamePaused() then delta = 0 end
        run.elapsedMs = run.elapsedMs + delta
    end
    MetaClient.openerAdvance(run)
    MetaClient.openerDrain(run)
    if run.elapsedMs > 120000 then return MetaClient.openerEnd(run, "aborted", "overrun") end
    if MetaClient.openerComplete(run) then MetaClient.openerEnd(run, "finished", "complete") end
end

local function onServerCommand(module, command, payload)
    if module == "ProjectALife" and command == "MetaEvent" then
        MetaClient.onEvent(payload)
    end
end

if type(Events) == "table" then
    if Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(onServerCommand) end
    if Events.EveryOneMinute ~= nil then Events.EveryOneMinute.Add(MetaClient.firstDayTick) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(MetaClient.sessionAlarm) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(MetaClient.openerOnGameStart) end
    if Events.OnNewGame ~= nil then Events.OnNewGame.Add(MetaClient.openerOnNewGame) end
    if Events.OnTick ~= nil then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeMetaClient", tick) else Events.OnTick.Add(tick) end end
    if Events.OnMainMenuEnter ~= nil then Events.OnMainMenuEnter.Add(MetaClient.reset) end

    if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(MetaClient.silence)) end
    if Events.OnDisconnect ~= nil then Events.OnDisconnect.Add(MetaClient.silence) end
end

return MetaClient
