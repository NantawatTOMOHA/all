require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Audio/ALifeInteractionCues"
ProjectALife = ProjectALife or {}

local Voice = {
    settings = {
        hearTiles = 50,
        speakerTiles = 20,
        speakerMinTiles = 15,
        speakerMaxTiles = 25,
        tailMs = 1000,
        offlineGraceMs = 30000,
        stepCapMs = 2000,
        lines = {
            [1] = { id = "PALRaidVoice1", seconds = 94.15 },
            [2] = { id = "PALRaidVoice2", seconds = 50.73 },
            [3] = { id = "PALRaidVoice3", seconds = 67.44 },
            [5] = { id = "PALRaidVoice5", seconds = 59.44 },
        },
    },
    adapters = {},
    fallbackStore = { stages = {} },
    sequence = 0,
    metrics = { advanced = 0, played = 0, silent = 0, failed = 0, credited = 0, released = 0, cancelled = 0,
        releaseFailed = 0 },
}
ProjectALife.RaidVoice = Voice
Voice.sessionId = tostring(type(getTimestampMs) == "function" and getTimestampMs() or os.time())

function Voice.register()
    local cues = ProjectALife.InteractionCues
    if cues == nil or type(cues.sounds) ~= "table" then return false end
    cues.kinds = cues.kinds or {}
    cues.reach = cues.reach or {}
    for stage, line in pairs(Voice.settings.lines) do
        local kind = "raid_voice_" .. tostring(stage)
        cues.sounds[line.id] = { seconds = line.seconds, kind = kind, world = true }
        cues.kinds[kind] = { line.id }
        cues.reach[kind] = Voice.settings.hearTiles
    end
    return true
end
Voice.register()

function Voice.on()
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled("raid_voice") == true
end

function Voice.store()
    if type(Voice.adapters.store) == "function" then
        local supplied = Voice.adapters.store()
        if type(supplied) == "table" then return supplied end
    end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.bucket) == "function" then
        local value = persistence.bucket("raid_voice", { stages = {} })
        if type(value) == "table" then return value end
    end
    return Voice.fallbackStore
end

function Voice.dirty()
    if type(Voice.adapters.dirty) == "function" then Voice.adapters.dirty(); return end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.touch) == "function" then persistence.touch() end
end

function Voice.random()
    if type(Voice.adapters.random) == "function" then return tonumber(Voice.adapters.random()) or 0 end
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return 0.5
end

function Voice.keyOf(player)
    if player == nil then return nil end
    if type(Voice.adapters.keyOf) == "function" then return Voice.adapters.keyOf(player) end
    local reputation = ProjectALife.Reputation
    if reputation ~= nil and type(reputation.playerKey) == "function" then
        local ok, key = pcall(reputation.playerKey, player)
        if ok and type(key) == "string" and key ~= "" then return key end
    end
    if type(player.getUsername) ~= "function" then return nil end
    local ok, name = pcall(player.getUsername, player)
    if ok and name ~= nil and tostring(name) ~= "" then return tostring(name) end
    return nil
end

function Voice.stages()
    local values = Voice.store()
    if type(values.stages) ~= "table" then values.stages = {} end
    return values.stages
end

function Voice.stageOf(key)
    if key == nil then return 0 end
    return math.max(0, math.floor(tonumber(Voice.stages()[key]) or 0))
end

function Voice.setStage(key, stage)
    if key == nil then return false end
    local value = math.max(0, math.floor(tonumber(stage) or 0))
    if value == 0 then Voice.stages()[key] = nil else Voice.stages()[key] = value end
    Voice.dirty()
    return true
end

function Voice.lineFor(stage)
    return Voice.settings.lines[math.floor(tonumber(stage) or 0)]
end

function Voice.holdMs(line)
    return math.floor((tonumber(line.seconds) or 0) * 1000 + math.max(0, tonumber(Voice.settings.tailMs) or 0))
end

function Voice.realTime()
    if type(Voice.adapters.realTime) == "function" then return Voice.adapters.realTime() == true end
    return type(isServer) == "function" and isServer() == true
end

function Voice.paused()
    if type(Voice.adapters.paused) == "function" then return Voice.adapters.paused() == true end
    if type(isGamePaused) == "function" and isGamePaused() == true then return true end
    if type(UIManager) == "table" and type(UIManager.getSpeedControls) == "function" then
        local ok, controls = pcall(UIManager.getSpeedControls)
        if ok and controls ~= nil and type(controls.getCurrentGameSpeed) == "function" then
            local good, speed = pcall(controls.getCurrentGameSpeed, controls)
            if good and tonumber(speed) == 0 then return true end
        end
    end
    return false
end

function Voice.advanceHold(pending, now)
    if Voice.realTime() then
        pending.heldMs = math.max(0, now - (tonumber(pending.startedMs) or now))
        return pending.heldMs
    end
    local last = tonumber(pending.lastMs) or now
    pending.lastMs = now
    local delta = now - last
    if delta > 0 and not Voice.paused() then
        pending.heldMs = (tonumber(pending.heldMs) or 0) + math.min(delta, math.max(1, tonumber(Voice.settings.stepCapMs) or 2000))
    end
    return tonumber(pending.heldMs) or 0
end

function Voice.pending()
    local value = Voice.store().pending
    if type(value) == "table" then return value end
    return nil
end

function Voice.clear()
    Voice.store().pending = nil
    Voice.dirty()
end

function Voice.pointOf(player)
    local cues = ProjectALife.InteractionCues
    if cues == nil or type(cues.pointOf) ~= "function" then return nil end
    local x, y, z = cues.pointOf(player)
    if x == nil then return nil end
    return { x = x, y = y, z = z or 0 }
end

function Voice.fromPoint(director, player, at, force, overrides)
    if force ~= true and type(director.approachPoint) == "function" then
        local point = director.approachPoint(player)
        if point ~= nil then return { x = point.x, y = point.y, z = point.z or 0 } end
    end
    local distance = tonumber(overrides and overrides.distance) or -1
    if distance < 0 then distance = tonumber(director.settings and director.settings.distanceTiles) or 30 end
    distance = math.max(22, math.min(60, math.floor(distance)))
    local angle = Voice.random() * math.pi * 2
    return { x = math.floor(at.x + math.cos(angle) * distance), y = math.floor(at.y + math.sin(angle) * distance), z = 0 }
end

function Voice.speakerPoint(at, from)
    local settings = Voice.settings
    local low = math.max(1, tonumber(settings.speakerMinTiles) or 15)
    local high = math.max(low, tonumber(settings.speakerMaxTiles) or 25)
    local radius = math.max(low, math.min(high, tonumber(settings.speakerTiles) or 20))
    local dx, dy = 0, 0
    if from ~= nil then dx, dy = from.x - at.x, from.y - at.y end
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.001 then
        local angle = Voice.random() * math.pi * 2
        dx, dy, length = math.cos(angle), math.sin(angle), 1
    end
    if length < radius then radius = math.max(1, length) end
    return { x = math.floor(at.x + dx / length * radius), y = math.floor(at.y + dy / length * radius), z = at.z or 0 }
end

function Voice.speaker(point)
    return { x = point.x, y = point.y, z = point.z,
        getX = function(self) return self.x end, getY = function(self) return self.y end,
        getZ = function(self) return self.z end }
end

function Voice.play(id, point)
    local cues = ProjectALife.InteractionCues
    if cues == nil or type(cues.playAt) ~= "function" then return false, {} end
    Voice.register()
    local ok = cues.playAt(Voice.speaker(point), id)
    if ok ~= true then return false, {} end
    return true, cues.audience(point.x + 0.5, point.y + 0.5, point.z or 0, id)
end

function Voice.credit(listeners, targetKey, stage)
    local credited = 0
    for _, listener in ipairs(listeners or {}) do
        local key = Voice.keyOf(listener)
        if key ~= nil and key ~= targetKey and Voice.stageOf(key) < stage then
            Voice.stages()[key] = stage
            credited = credited + 1
        end
    end
    if credited > 0 then Voice.dirty() end
    Voice.metrics.credited = Voice.metrics.credited + credited
    return credited
end

function Voice.copyOverrides(overrides)
    local copy = {}
    for key, value in pairs(type(overrides) == "table" and overrides or {}) do
        local kind = type(value)
        if kind == "string" or kind == "number" or kind == "boolean" then copy[key] = value end
    end
    return copy
end

function Voice.hold(director, player, overrides, force, factionId, name, now)
    local key = Voice.keyOf(player)
    if key == nil then return false end
    local stage = Voice.stageOf(key) + 1
    Voice.setStage(key, stage)
    Voice.metrics.advanced = Voice.metrics.advanced + 1
    local line = Voice.lineFor(stage)
    if line == nil then
        Voice.metrics.silent = Voice.metrics.silent + 1
        return false
    end
    local at = Voice.pointOf(player)
    if at == nil then Voice.metrics.failed = Voice.metrics.failed + 1; return false end
    local from = Voice.fromPoint(director, player, at, force, overrides)
    local speaker = Voice.speakerPoint(at, from)
    local played, listeners = Voice.play(line.id, speaker)
    if not played then
        Voice.metrics.failed = Voice.metrics.failed + 1
        return false
    end
    Voice.metrics.played = Voice.metrics.played + 1
    Voice.credit(listeners, key, stage)
    Voice.sequence = Voice.sequence + 1
    local copy = Voice.copyOverrides(overrides)
    if copy.factionId == nil and factionId ~= nil then copy.factionId = factionId end
    local pending = { id = "raid-voice:" .. string.format("%.0f", now) .. ":" .. tostring(Voice.sequence),
        target = name, key = key, stage = stage, line = line.id, overrides = copy, force = force == true or nil,
        startedMs = now, untilMs = now + Voice.holdMs(line), holdMs = Voice.holdMs(line), heldMs = 0, lastMs = now,
        session = Voice.sessionId, from = from, speaker = speaker }
    Voice.store().pending = pending
    Voice.dirty()
    print("[A-Life] raid voice: stage " .. tostring(stage) .. " " .. line.id .. " for " .. tostring(name)
        .. ", launch held " .. tostring(Voice.holdMs(line)) .. " ms, heard by " .. tostring(#listeners))
    return true, pending.id
end

function Voice.cancel(director, reason)
    Voice.clear()
    Voice.metrics.cancelled = Voice.metrics.cancelled + 1
    if type(director.voiceCancel) == "function" then director.voiceCancel(reason) end
    print("[A-Life] raid voice: held raid cancelled (" .. tostring(reason) .. ")")
    return 0
end

function Voice.tick(director, now)
    local pending = Voice.pending()
    if pending == nil then return 0 end
    local player = director.playerNamed(pending.target)
    if player == nil then
        if pending.missingSinceMs == nil then pending.missingSinceMs = now; Voice.dirty() end
        if now - pending.missingSinceMs >= Voice.settings.offlineGraceMs then
            return Voice.cancel(director, "target_missing")
        end
        return 0
    end
    if pending.missingSinceMs ~= nil then pending.missingSinceMs = nil; Voice.dirty() end
    if director.isDead(player) then return Voice.cancel(director, "target_dead") end
    local held = Voice.advanceHold(pending, now)
    if pending.session == Voice.sessionId and held < (tonumber(pending.holdMs) or 0) then return 0 end
    Voice.clear()
    local ok, reason = director.start(player, pending.overrides, pending.force == true, pending)
    if not ok then
        Voice.metrics.releaseFailed = Voice.metrics.releaseFailed + 1
        if type(director.voiceCancel) == "function" then director.voiceCancel("voice_release_" .. tostring(reason)) end
        return 0
    end
    Voice.metrics.released = Voice.metrics.released + 1
    return 1
end

function Voice.debug(player, args)
    local key = Voice.keyOf(player)
    if key == nil then return { ok = false, reason = "player_key_missing" } end
    local action = tostring(args.action or "info")
    if action == "reset" then Voice.setStage(key, 0)
    elseif action == "set" then Voice.setStage(key, math.max(0, math.min(20, math.floor(tonumber(args.stage) or 0))))
    elseif action ~= "info" then return { ok = false, reason = "unknown_action", action = action } end
    local stage = Voice.stageOf(key)
    local nextLine = Voice.lineFor(stage + 1)
    local pending = Voice.pending()
    return { ok = true, action = action, key = key, stage = stage, nextLine = nextLine and nextLine.id or "none",
        pending = pending ~= nil and pending.id or nil, enabled = Voice.on() }
end

return Voice
