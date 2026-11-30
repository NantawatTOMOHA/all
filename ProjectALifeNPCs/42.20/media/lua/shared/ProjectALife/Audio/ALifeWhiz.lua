require "ProjectALife/Audio/ALifeSoundVolume"
require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Whiz = {
    cues = { whiz = "ALifeWhiz", crack = "ALifeCrack", ricochet = "ALifeRicochet" },
    readyModule = "ProjectALife/Audio/ALifeWhizAudioReady",
    fallbackCue = "PALWorldRoundWhizz",
    externalAt = -100000,
    playedAt = -100000,
    numbers = {
        nearMiss = 2.25,
        minTravel = 1.2,
        crackMinTravel = 10,
        crackMaxGap = 1.5,
        volumeNear = 1.0,
        volumeFar = 0.35,
        npcScale = 0.5,
        hearRange = 14,
        shooterGapMs = 350,
        windowMs = 1000,
        capPerWindow = 3,
        ricochetRange = 8,
        ricochetChance = 0.6,
        ricochetGapMs = 1500,
        ricochetVolume = 0.85,
        positional = true,
        tableCap = 64,
        dedupeMs = 500,
    },
    adapters = {},
    lastAt = {},
    lastCount = 0,
    stamps = {},
    files = nil,
    metrics = { rounds = 0, heard = 0, played = 0, skippedRate = 0, skippedCap = 0, skippedNoFiles = 0, skippedExternal = 0, fallbackPlayed = 0,
        npcHeard = 0, ricochetHeard = 0, ricochetPlayed = 0, ricochetSkipped = 0, failed = 0 },
}
ProjectALife.Whiz = Whiz

function Whiz.nowMs()
    if type(Whiz.adapters.nowMs) == "function" then return tonumber(Whiz.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Whiz.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function Whiz.reset()
    Whiz.lastAt, Whiz.lastCount, Whiz.stamps, Whiz.files, Whiz.adapters = {}, 0, {}, nil, {}
    Whiz.externalAt, Whiz.playedAt = -100000, -100000
    for key in pairs(Whiz.metrics) do Whiz.metrics[key] = 0 end
end

function Whiz.manifest()
    if Whiz.files ~= nil then return Whiz.files end
    local found
    if type(Whiz.adapters.manifest) == "function" then
        found = Whiz.adapters.manifest()
    else
        local ok, value = pcall(require, Whiz.readyModule)
        if ok and type(value) == "table" then found = value end
    end
    local files = { whiz = {}, crack = {}, ricochet = {} }
    if type(found) == "table" then
        for kind in pairs(files) do
            local list = found[kind]
            if type(list) == "table" then
                for _, index in ipairs(list) do
                    if tonumber(index) ~= nil then files[kind][#files[kind] + 1] = math.floor(tonumber(index)) end
                end
            end
        end
    end
    Whiz.files = files
    return files
end

function Whiz.available()
    local files = Whiz.manifest()
    return #files.whiz + #files.crack + #files.ricochet
end

function Whiz.fallbackName()
    local meta = ProjectALife.MetaEvents
    local name = meta ~= nil and type(meta.sounds) == "table" and meta.sounds.roundWhizz or nil
    return type(name) == "string" and name or Whiz.fallbackCue
end

function Whiz.has(kind)
    local list = Whiz.manifest()[kind]
    if list ~= nil and #list > 0 then return true end
    return (kind == "whiz" or kind == "crack") and Whiz.on("whiz_fallback")
end

function Whiz.audible()
    return Whiz.has("whiz") or Whiz.has("crack") or Whiz.has("ricochet")
end

function Whiz.noteExternal(now)
    Whiz.externalAt = tonumber(now) or Whiz.nowMs()
end

function Whiz.recentlyPlayed(now)
    now = tonumber(now) or Whiz.nowMs()
    return now >= Whiz.playedAt and now - Whiz.playedAt < Whiz.numbers.dedupeMs
end

function Whiz.random(count)
    if type(Whiz.adapters.random) == "function" then return Whiz.adapters.random(count) end
    if type(ZombRand) == "function" then return ZombRand(count) + 1 end
    return math.random(count)
end

function Whiz.pick(kind)
    local list = Whiz.manifest()[kind]
    if list == nil or #list == 0 then
        if (kind == "whiz" or kind == "crack") and Whiz.on("whiz_fallback") then return Whiz.fallbackName(), true end
        return nil
    end
    local index = list[math.max(1, math.min(#list, Whiz.random(#list)))]
    return Whiz.cues[kind] .. tostring(index)
end

function Whiz.position(object)
    if object == nil or type(object.getX) ~= "function" or type(object.getY) ~= "function" then return nil end
    local x, y = tonumber(object:getX()), tonumber(object:getY())
    if x == nil or y == nil then return nil end
    local z = type(object.getZ) == "function" and tonumber(object:getZ()) or 0
    return x, y, z or 0
end

function Whiz.players()
    if type(Whiz.adapters.players) == "function" then return Whiz.adapters.players() or {} end
    local list = {}
    if type(isServer) == "function" and isServer() == true and type(getOnlinePlayers) == "function" then
        local online = getOnlinePlayers()
        if online ~= nil then
            for index = 0, online:size() - 1 do list[#list + 1] = online:get(index) end
        end
        return list
    end
    if type(getSpecificPlayer) ~= "function" then return list end
    local count = type(getNumActivePlayers) == "function" and tonumber(getNumActivePlayers()) or 1
    for index = 0, math.max(1, count) - 1 do
        local player = getSpecificPlayer(index)
        if player ~= nil then list[#list + 1] = player end
    end
    return list
end

function Whiz.alive(player)
    if player == nil then return false end
    if type(player.isDead) == "function" and player:isDead() == true then return false end
    return true
end

function Whiz.segment(px, py, sx, sy, ex, ey)
    local dx, dy = ex - sx, ey - sy
    local length = dx * dx + dy * dy
    if length < 0.0001 then return math.sqrt((px - sx) ^ 2 + (py - sy) ^ 2), 0 end
    local along = ((px - sx) * dx + (py - sy) * dy) / length
    local cx, cy = sx + dx * along, sy + dy * along
    return math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2), along
end

function Whiz.shooterKey(round)
    if round.ownerUid ~= nil then return tostring(round.ownerUid) end
    local shooter = round.shooter
    if shooter ~= nil and type(shooter.getUsername) == "function" then return "p:" .. tostring(shooter:getUsername()) end
    return "?"
end

function Whiz.gate(key, now, gapMs)
    local last = Whiz.lastAt[key]
    if last ~= nil and now >= last and now - last < gapMs then
        Whiz.metrics.skippedRate = Whiz.metrics.skippedRate + 1
        return false
    end
    local n = Whiz.numbers
    local stamps, live = Whiz.stamps, 0
    for index = 1, #stamps do
        local stamp = stamps[index]
        if stamp > now or now - stamp < n.windowMs then live = live + 1; stamps[live] = stamp end
    end
    for index = #stamps, live + 1, -1 do stamps[index] = nil end
    if live >= n.capPerWindow then
        Whiz.metrics.skippedCap = Whiz.metrics.skippedCap + 1
        return false
    end
    if last == nil then
        if Whiz.lastCount >= n.tableCap then Whiz.lastAt, Whiz.lastCount = {}, 0 end
        Whiz.lastCount = Whiz.lastCount + 1
    end
    Whiz.lastAt[key] = now
    stamps[live + 1] = now
    return true
end

function Whiz.emit(name, listener, x, y, z, volume, positional)
    local mode = "local"
    local dedicated = type(isServer) == "function" and isServer() == true
    if positional == true and x ~= nil and not dedicated then mode = "positional" end
    if type(Whiz.adapters.emit) == "function" then return Whiz.adapters.emit(name, listener, x, y, z, volume, mode) == true end
    local policy = ProjectALife.AudioPolicy
    if mode == "positional" and type(getWorld) == "function" and policy ~= nil and type(policy.playLocal) == "function" then
        local emitter
        pcall(function() emitter = getWorld():getFreeEmitter(x, y, z) end)
        local handle = policy.playLocal(emitter, name, volume, "combat")
        if handle ~= nil then return true end
    end
    if policy ~= nil and type(policy.playFrom) == "function" then return policy.playFrom(listener, name) == true end
    if listener ~= nil and type(listener.playSound) == "function" then return ProjectALife.SoundVolume.playSource("combat", listener, name, true) ~= nil end
    return false
end

function Whiz.volumeFor(gap, nearMiss)
    local n = Whiz.numbers
    local share = 1 - math.max(0, math.min(1, gap / math.max(0.01, nearMiss)))
    return n.volumeFar + (n.volumeNear - n.volumeFar) * share
end

function Whiz.kindFor(gap, travel)
    local n = Whiz.numbers
    local files = Whiz.manifest()
    local wantCrack = travel >= n.crackMinTravel and gap <= n.crackMaxGap
    local first, second = "whiz", "crack"
    if wantCrack then first, second = "crack", "whiz" end
    if #files[first] > 0 then return first end
    if #files[second] > 0 then return second end
    if Whiz.has("whiz") then return "whiz" end
    return nil
end

function Whiz.nearMissGap()
    local suppression = ProjectALife.Suppression
    local value = suppression ~= nil and type(suppression.settings) == "table" and tonumber(suppression.settings.nearMiss) or nil
    return value or Whiz.numbers.nearMiss
end

function Whiz.indoors(listener)
    if listener == nil or type(listener.getCurrentSquare) ~= "function" then return false end
    local ok, square = pcall(listener.getCurrentSquare, listener)
    if not ok or square == nil then return false end
    if type(square.isOutside) == "function" and square:isOutside() ~= true then return true end
    return type(square.getBuilding) == "function" and square:getBuilding() ~= nil
end

function Whiz.play(kind, listener, x, y, z, volume, key, now, gapMs, positional)
    if Whiz.on("zt_whiz_outdoor") and Whiz.indoors(listener) then
        Whiz.metrics.indoorSkips = (Whiz.metrics.indoorSkips or 0) + 1
        return false
    end
    if not Whiz.gate(key, now, gapMs) then return false end
    local name, fallback = Whiz.pick(kind)
    if name == nil then return false end
    if Whiz.emit(name, listener, x, y, z, volume, positional) then
        Whiz.metrics.played = Whiz.metrics.played + 1
        if fallback == true then Whiz.metrics.fallbackPlayed = Whiz.metrics.fallbackPlayed + 1 end
        Whiz.playedAt = now
        return true
    end
    Whiz.metrics.failed = Whiz.metrics.failed + 1
    return false
end

function Whiz.onRound(round, now, candidates)
    if type(round) ~= "table" or not Whiz.on("whiz_cue") then return 0 end
    Whiz.metrics.rounds = Whiz.metrics.rounds + 1
    if not Whiz.audible() then
        Whiz.metrics.skippedNoFiles = Whiz.metrics.skippedNoFiles + 1
        return 0
    end
    now = tonumber(now) or Whiz.nowMs()
    if now >= Whiz.externalAt and now - Whiz.externalAt < Whiz.numbers.dedupeMs then
        Whiz.metrics.skippedExternal = Whiz.metrics.skippedExternal + 1
        return 0
    end
    local sx, sy, sz = tonumber(round.sx), tonumber(round.sy), tonumber(round.sz) or 0
    local ex, ey = tonumber(round.ex), tonumber(round.ey)
    if sx == nil or sy == nil or ex == nil or ey == nil then return 0 end
    local n = Whiz.numbers
    local nearMiss = Whiz.nearMissGap()
    local key = Whiz.shooterKey(round)
    local players = Whiz.players()
    for index = 1, #players do
        local player = players[index]
        local px, py, pz = Whiz.position(player)
        if px ~= nil and player ~= round.shooter and Whiz.alive(player) and math.abs(pz - sz) < 0.5 then
            local gap, along = Whiz.segment(px, py, sx, sy, ex, ey)
            local travel = math.sqrt((px - sx) ^ 2 + (py - sy) ^ 2)
            if along > 0 and along <= 1.05 and gap <= nearMiss and travel >= n.minTravel then
                Whiz.metrics.heard = Whiz.metrics.heard + 1
                local kind = Whiz.kindFor(gap, travel)
                if kind == nil then return 0 end
                local reach = math.max(0, math.min(1, along))
                local cx, cy = sx + (ex - sx) * reach, sy + (ey - sy) * reach
                if Whiz.play(kind, player, cx, cy, pz, Whiz.volumeFor(gap, nearMiss), key, now, n.shooterGapMs, n.positional) then
                    return 1
                end
                return 0
            end
        end
    end
    local first = type(candidates) == "table" and candidates[1] or nil
    if first == nil then return 0 end
    for index = 1, #players do
        local player = players[index]
        local px, py, pz = Whiz.position(player)
        if px ~= nil and player ~= round.shooter and Whiz.alive(player) and math.abs(pz - (tonumber(first.z) or sz)) < 3 then
            if math.sqrt((px - first.x) ^ 2 + (py - first.y) ^ 2) <= n.hearRange then
                Whiz.metrics.npcHeard = Whiz.metrics.npcHeard + 1
                local travel = math.sqrt((first.x - sx) ^ 2 + (first.y - sy) ^ 2)
                local kind = Whiz.kindFor(first.gap, travel)
                if kind == nil then return 0 end
                local volume = Whiz.volumeFor(first.gap, nearMiss) * n.npcScale
                if Whiz.play(kind, player, first.x, first.y, tonumber(first.z) or sz, volume, key, now, n.shooterGapMs, n.positional) then
                    return 1
                end
                return 0
            end
        end
    end
    return 0
end

function Whiz.onMiss(target, now)
    if not Whiz.on("whiz_ricochet") then return false end
    if #Whiz.manifest().ricochet == 0 then return false end
    local tx, ty, tz = Whiz.position(target)
    if tx == nil then return false end
    now = tonumber(now) or Whiz.nowMs()
    local n = Whiz.numbers
    local best, bestDistance
    local players = Whiz.players()
    for index = 1, #players do
        local player = players[index]
        local px, py, pz = Whiz.position(player)
        if px ~= nil and Whiz.alive(player) and math.abs(pz - tz) < 3 then
            local distance = math.sqrt((px - tx) ^ 2 + (py - ty) ^ 2)
            if distance <= n.ricochetRange and (bestDistance == nil or distance < bestDistance) then
                best, bestDistance = player, distance
            end
        end
    end
    if best == nil then return false end
    Whiz.metrics.ricochetHeard = Whiz.metrics.ricochetHeard + 1
    if Whiz.random(1000) > n.ricochetChance * 1000 then
        Whiz.metrics.ricochetSkipped = Whiz.metrics.ricochetSkipped + 1
        return false
    end
    local volume = n.ricochetVolume * (1 - 0.5 * bestDistance / n.ricochetRange)
    if Whiz.play("ricochet", best, tx, ty, tz, volume, "ricochet", now, n.ricochetGapMs, n.positional) then
        Whiz.metrics.ricochetPlayed = Whiz.metrics.ricochetPlayed + 1
        return true
    end
    Whiz.metrics.ricochetSkipped = Whiz.metrics.ricochetSkipped + 1
    return false
end

function Whiz.missingText()
    return "No whiz audio installed. Put whiz_1..4, crack_1..2 and ricochet_1..3 in assets_incoming/whiz and run tools/install_whiz_audio.cmd"
end

function Whiz.testCue(player)
    if not Whiz.audible() then return false, Whiz.missingText() end
    local kinds = {}
    for _, kind in ipairs({ "whiz", "crack", "ricochet" }) do
        if Whiz.has(kind) then kinds[#kinds + 1] = kind end
    end
    local kind = kinds[math.max(1, math.min(#kinds, Whiz.random(#kinds)))]
    local name = Whiz.pick(kind)
    if name == nil then return false, Whiz.missingText() end
    if Whiz.emit(name, player, nil, nil, nil, 1, false) then return true, "Played " .. name end
    return false, "Could not play " .. name
end

function Whiz.qaLine()
    local m = Whiz.metrics
    return "[ALIFE-QA] Whiz: files=" .. Whiz.available() .. " rounds=" .. m.rounds .. " heard=" .. m.heard
        .. " npcHeard=" .. m.npcHeard .. " played=" .. m.played .. " skippedRate=" .. m.skippedRate
        .. " skippedCap=" .. m.skippedCap .. " noFiles=" .. m.skippedNoFiles .. " skippedExternal=" .. m.skippedExternal .. " fallback=" .. m.fallbackPlayed .. " ricochetHeard=" .. m.ricochetHeard
        .. " ricochetPlayed=" .. m.ricochetPlayed .. " failed=" .. m.failed
end

return Whiz
