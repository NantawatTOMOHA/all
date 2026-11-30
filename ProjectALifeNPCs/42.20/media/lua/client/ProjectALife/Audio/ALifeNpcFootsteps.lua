require "ProjectALife/Audio/ALifeAudioPolicy"
require "ProjectALife/Core/ALifePerf"
require "ProjectALife/Core/ALifeHandlers"
ProjectALife = ProjectALife or {}
if ProjectALife.NpcFootsteps ~= nil then return ProjectALife.NpcFootsteps end
local Foot = { records = {}, byUid = {}, selected = {}, work = {}, listeners = {}, cursor = 0, selectedCount = 0,
    workCount = 0, scanCursor = nil, scanBudget = 64,
    recordCap = 256, nearestCap = 12, refreshMs = 250, ttlMs = 1000, radius = 40, refreshAt = nil,
    compatTtlMs = 1000,
    metrics = { observations = 0, steps = 0, skips = 0, unknown = 0, evictions = 0, refreshes = 0,
        checks = 0, ticks = 0, costMs = 0, maxMs = 0, players = 0, cut = 0, refused = 0 } }
ProjectALife.NpcFootsteps = Foot
for index = 1, Foot.recordCap do Foot.records[index] = {} end
for index = 1, 4 do Foot.listeners[index] = {} end

function Foot.volume()
    local settings = ProjectALife.Settings
    local current = type(settings) == "table" and settings.current or nil
    local value = type(current) == "table" and tonumber(current.audioNpcFootsteps) or nil
    if value == nil then
        local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
        if type(vars) == "table" then value = tonumber(vars.Audio_NpcFootsteps) end
    end
    if value == nil then value = 100 end
    return math.max(0, math.min(200, value)) / 100
end

function Foot.readEnabled()
    return not (type(isServer) == "function" and isServer() == true) and Foot.volume() > 0
end

function Foot.enabled()
    local lab = ProjectALife.Experiments
    local stamp = lab ~= nil and type(lab.memoStamp) == "function" and lab.memoStamp() or nil
    if stamp == nil then return Foot.readEnabled() end
    if Foot.enabledStamp ~= stamp then Foot.enabledStamp, Foot.enabledValue = stamp, Foot.readEnabled() end
    return Foot.enabledValue
end

function Foot.clock()
    local handlers = ProjectALife.Handlers
    if handlers ~= nil then return handlers.clock() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return nil
end

function Foot.guardOn()
    local lab = ProjectALife.Experiments
    return type(lab) ~= "table" or type(lab.enabled) ~= "function" or lab.enabled("footsteps_player_fix") == true
end

function Foot.playerEmitter(emitter)
    if emitter == nil or type(getSpecificPlayer) ~= "function" then return false end
    for index = 0, 3 do
        local player = getSpecificPlayer(index)
        if player ~= nil and type(player.getEmitter) == "function" and player:getEmitter() == emitter then return true end
    end
    return false
end

function Foot.npcBody(shell)
    if shell == nil then return false end
    if not Foot.guardOn() then return true end
    if type(instanceof) == "function" then
        if instanceof(shell, "IsoPlayer") or not instanceof(shell, "IsoZombie") then return false end
    elseif type(shell.isLocalPlayer) == "function" then
        return false
    end
    return true
end

function Foot.compatible(shell)
    if shell == nil or type(shell.getX) ~= "function" or type(shell.getY) ~= "function" or type(shell.getZ) ~= "function"
            or type(shell.getCurrentSquare) ~= "function" or type(shell.isDead) ~= "function"
            or type(shell.getEmitter) ~= "function" or type(shell.addFootstepParametersIfNeeded) ~= "function" then return false end
    local emitter = shell:getEmitter()
    return emitter ~= nil and type(emitter.playSoundImpl) == "function" and type(emitter.setVolume) == "function"
        and type(emitter.setParameterValueByName) == "function" and type(emitter.isPlaying) == "function"
        and type(emitter.stopSoundByName) == "function"
end

function Foot.compatKnown(record, shell, now)
    if record.compatShell == shell and record.compatUntil ~= nil and now < record.compatUntil then return true end
    if not Foot.compatible(shell) then
        record.compatUntil = nil
        return false
    end
    record.compatShell, record.compatUntil = shell, now + Foot.compatTtlMs
    return true
end

function Foot.fastRecord(shell, marks, now)
    local fence = ProjectALife.AIFence
    if fence == nil or type(fence.perf) ~= "table" or fence.perf.p13 ~= true then return false end
    local uid = marks.ProjectALifeUID
    local record = type(uid) == "string" and Foot.byUid[uid] or nil
    return record ~= nil and record.shell == shell and record.generation == marks.ProjectALifeGeneration
        and record.compatShell == shell and record.compatUntil ~= nil and now < record.compatUntil
end

function Foot.observe(shell, marks)
    local now = Foot.clock()
    if now == nil or not Foot.enabledAt(now) then return end
    local fence = ProjectALife.AIFence
    if fence == nil or fence.owned[shell] ~= true or not fence.marksOwned(marks) then return end
    if not Foot.fastRecord(shell, marks, now) and not Foot.npcBody(shell) then
        Foot.metrics.players = Foot.metrics.players + 1
        return
    end
    Foot.lastObservedMs = now
    local uid, generation = marks.ProjectALifeUID, marks.ProjectALifeGeneration
    local record = type(uid) == "string" and Foot.byUid[uid] or nil
    if record ~= nil and record.shell == shell and record.generation == generation and record.compatShell == shell
            and record.compatUntil ~= nil and now < record.compatUntil then
        record.marks, record.seenAt = marks, now
        Foot.metrics.observations = Foot.metrics.observations + 1
        return
    end
    if not Foot.compatible(shell) then Foot.metrics.unknown = Foot.metrics.unknown + 1; return end
    if type(uid) ~= "string" or uid == "" or tonumber(generation) == nil then return end
    if record == nil or record.shell ~= shell or record.generation ~= generation then
        if record == nil then
            Foot.cursor = Foot.cursor % Foot.recordCap + 1
            record = Foot.records[Foot.cursor]
            if Foot.highSlot ~= nil and Foot.cursor > Foot.highSlot then Foot.highSlot = Foot.cursor end
        end
        if record.uid ~= nil then Foot.byUid[record.uid] = nil; Foot.metrics.evictions = Foot.metrics.evictions + 1 end
        record.uid, record.generation, record.shell = uid, generation, shell
        record.sampleX, record.sampleY, record.sampleAt, record.stepAt = shell:getX(), shell:getY(), now, now
        record.path, record.selected, record.human = 0, false, false
        record.scanUid, record.scanGeneration = nil, nil
        record.compatShell, record.compatUntil = nil, nil
        Foot.byUid[uid] = record
    end
    record.compatShell, record.compatUntil = shell, now + Foot.compatTtlMs
    record.marks, record.seenAt = marks, now
    Foot.metrics.observations = Foot.metrics.observations + 1
end

function Foot.live(record, now)
    local shell, fence = record.shell, ProjectALife.AIFence
    return shell ~= nil and record.seenAt ~= nil and now >= record.seenAt and now - record.seenAt <= Foot.ttlMs
        and fence ~= nil and fence.owned[shell] == true and fence.marksOwned(record.marks)
        and record.marks.ProjectALifeUID == record.uid and record.marks.ProjectALifeGeneration == record.generation
        and Foot.compatKnown(record, shell, now) and not shell:isDead() and shell:getCurrentSquare() ~= nil
end

function Foot.listenerSample()
    local count = 0
    if type(getSpecificPlayer) == "function" then
        local maximum = type(getNumActivePlayers) == "function" and getNumActivePlayers() or 1
        for index = 0, math.min(4, math.max(1, tonumber(maximum) or 1)) - 1 do
            local player = getSpecificPlayer(index)
            if player ~= nil and type(player.getX) == "function" and type(player.getY) == "function"
                    and type(player.getZ) == "function" and (type(player.isDead) ~= "function" or not player:isDead()) then
                count = count + 1
                local listener = Foot.listeners[count]
                listener.x, listener.y, listener.z = player:getX(), player:getY(), player:getZ()
            end
        end
    end
    Foot.listenerCount = count
end

function Foot.distance(shell)
    return Foot.distanceFrom(shell:getX(), shell:getY(), shell:getZ())
end

function Foot.distanceFrom(x, y, z)
    local best = Foot.radius * Foot.radius + 1
    for index = 1, Foot.listenerCount or 0 do
        local listener = Foot.listeners[index]
        local dx, dy, dz = x - listener.x, y - listener.y, (z - listener.z) * 3
        local distance = dx * dx + dy * dy + dz * dz
        if distance < best then best = distance end
    end
    return best
end

function Foot.refresh(now)
    if Foot.scanCursor == nil then
        Foot.listenerSample()
        for index = 1, Foot.workCount do Foot.work[index] = nil end
        Foot.workCount, Foot.scanCursor, Foot.refreshAt = 0, 1, now
    end
    local last = math.min(Foot.recordCap, Foot.scanCursor + Foot.scanBudget - 1)
    local top, lean = last, Foot.leanLive == true
    if lean then
        if Foot.highSlot == nil then Foot.highSlot = Foot.highSlotNow() end
        Foot.metrics.checks = Foot.metrics.checks + (last - Foot.scanCursor + 1)
        if Foot.highSlot ~= nil and Foot.highSlot < top then top = Foot.highSlot end
    end
    for index = Foot.scanCursor, top do
        local record = Foot.records[index]
        if not lean then Foot.metrics.checks = Foot.metrics.checks + 1 end
        if (not lean or record.shell ~= nil or record.uid ~= nil) and Foot.live(record, now) then
            record.distance = Foot.distance(record.shell)
            if record.distance <= Foot.radius * Foot.radius then
                local at = Foot.workCount + 1
                while at > 1 and record.distance < Foot.work[at - 1].distance do at = at - 1 end
                if at <= Foot.nearestCap then
                    local count = math.min(Foot.nearestCap, Foot.workCount + 1)
                    for move = count, at + 1, -1 do Foot.work[move] = Foot.work[move - 1] end
                    Foot.work[at], Foot.workCount = record, count
                    record.scanUid, record.scanGeneration = record.uid, record.generation
                end
            end
        elseif record.uid ~= nil then
            Foot.byUid[record.uid] = nil
            record.uid, record.shell, record.marks = nil, nil, nil
        end
    end
    if last < Foot.recordCap then Foot.scanCursor = last + 1; return false end
    for index = 1, Foot.selectedCount do
        Foot.selected[index].selected = false
        Foot.selected[index] = nil
    end
    Foot.selectedCount, Foot.scanCursor = 0, nil
    for index = 1, Foot.workCount do
        local record = Foot.work[index]
        if record.scanUid == record.uid and record.scanGeneration == record.generation and Foot.live(record, now) then
            Foot.selectedCount = Foot.selectedCount + 1
            Foot.selected[Foot.selectedCount], record.selected = record, true
        end
    end
    Foot.metrics.refreshes = Foot.metrics.refreshes + 1
    return true
end

function Foot.cadence(record, speed)
    local pace = record.marks.ProjectALifePace
    local shell = record.shell
    if type(shell.isCrawling) == "function" and shell:isCrawling() then return 0.4, 600, 0, 0.2 end
    if record.marks.ProjectALifeSneakActive == true then
        if pace == "run" or pace == "sprint" then return 0.65, 260, 1, 0.25 end
        return 0.45, 480, 0, 0.25
    end
    if pace == "sprint" or (pace == nil and speed >= 3) then return 1.15, 145, 5, 1 end
    if pace == "run" or pace == "jog" or (pace == nil and speed >= 1.8) then return 0.95, 190, 4, 0.75 end
    return 0.65, 320, 3, 0.5
end

Foot.guardBeatMs = 250

function Foot.guardCacheOn()
    local lab = ProjectALife.Experiments
    return type(lab) == "table" and type(lab.enabled) == "function" and lab.enabled("perf21_footsteps_guard") == true
end

function Foot.guardKnown(record, emitter, shell, now)
    if Foot.guardCacheLive ~= true or record == nil or now == nil or emitter == nil then return false end
    local untilMs = record.guardUntil
    if untilMs == nil or record.guardShell ~= shell or record.guardEmitter ~= emitter
            or now >= untilMs or now < untilMs - Foot.guardBeatMs then return false end
    Foot.metrics.guardHits = (Foot.metrics.guardHits or 0) + 1
    return true
end

function Foot.guardRemember(record, emitter, shell, now)
    if Foot.guardCacheLive ~= true or record == nil or now == nil or emitter == nil or shell == nil then return end
    if not Foot.guardOn() then return end
    record.guardShell, record.guardEmitter, record.guardUntil = shell, emitter, now + Foot.guardBeatMs
    Foot.metrics.guardReads = (Foot.metrics.guardReads or 0) + 1
end

function Foot.guardProbe()
    if Foot.guardCacheLive ~= true then return "" end
    local m = Foot.metrics
    return string.format(" guardHits=%d guardReads=%d", m.guardHits or 0, m.guardReads or 0)
end

function Foot.quiet(emitter, shell, record, now)
    if not Foot.guardKnown(record, emitter, shell, now) then
        if Foot.guardOn() and (not Foot.npcBody(shell) or Foot.playerEmitter(emitter)) then
            Foot.metrics.players = Foot.metrics.players + 1
            return
        end
        Foot.guardRemember(record, emitter, shell, now)
    end
    if emitter ~= nil and type(emitter.isPlaying) == "function" and type(emitter.stopSoundByName) == "function" then
        local ok, playing = pcall(emitter.isPlaying, emitter, "ZombieFootstepsCombined")
        if ok and playing == true then
            pcall(emitter.stopSoundByName, emitter, "ZombieFootstepsCombined")
            Foot.metrics.cut = Foot.metrics.cut + 1
        end
    end
end

function Foot.step(record, now, volume)
    if Foot.leanLive == true and Foot.restSkip(record) then Foot.metrics.skips = Foot.metrics.skips + 1; return end
    local shell, x, y, z = record.shell, nil, nil, nil
    if record.selected == true and Foot.live(record, now) then x, y, z = shell:getX(), shell:getY(), shell:getZ() end
    if x == nil or Foot.distanceFrom(x, y, z) > Foot.radius * Foot.radius then
        record.human = false; record.stillTicks = 0; Foot.metrics.skips = Foot.metrics.skips + 1; return
    end
    if record.human then
        local cut = Foot.metrics.cut
        Foot.quiet(Foot.emitterOf(record, shell), shell, record, now)
        if Foot.metrics.cut ~= cut then record.stillTicks = 0 end
    end
    local elapsed = now - record.sampleAt
    if elapsed <= 0 then return end
    local dx, dy = x - record.sampleX, y - record.sampleY
    local distance = math.sqrt(dx * dx + dy * dy)
    record.sampleX, record.sampleY, record.sampleAt = x, y, now
    if distance <= 0.001 or distance > 3 then
        if distance > 3 then record.path = 0 end
        if distance <= 0.001 then record.stillTicks = (record.stillTicks or 0) + 1 else record.stillTicks = 0 end
        Foot.metrics.skips = Foot.metrics.skips + 1; return
    end
    record.stillTicks = 0
    record.path = math.min(3, record.path + distance)
    local stride, gap, movement, loudness = Foot.cadence(record, distance * 1000 / elapsed)
    if record.path < stride or now - record.stepAt < gap then return end
    local handle, emitter = ProjectALife.AudioPolicy.playCharacterFootstep(shell, volume * loudness, movement)
    if handle == nil then
        Foot.metrics.skips = Foot.metrics.skips + 1
        Foot.metrics.refused = Foot.metrics.refused + 1
        return
    end
    record.path, record.stepAt, record.human = 0, now, true
    Foot.quiet(emitter, shell, record, now)
    Foot.metrics.steps = Foot.metrics.steps + 1
end

Foot.lean = { at = nil, enabled = false, volume = 1 }
Foot.rest = { ticks = 8, every = 3 }

function Foot.leanOn()
    local lab = ProjectALife.Experiments
    return type(lab) == "table" and type(lab.enabled) == "function" and lab.enabled("perf28_footsteps_lean") == true
end

function Foot.enabledAt(now)
    if Foot.leanLive ~= true then return Foot.enabled() end
    local lean = Foot.lean
    if lean.at ~= now then
        lean.enabled = Foot.enabled()
        lean.volume = Foot.volume()
        lean.at = now
    end
    return lean.enabled
end

function Foot.volumeAt(now)
    if Foot.leanLive == true and Foot.lean.at == now then return Foot.lean.volume end
    return Foot.volume()
end

function Foot.emitterOf(record, shell)
    if Foot.leanLive ~= true then return shell:getEmitter() end
    if record.emitterShell == shell and record.emitterUntil == record.compatUntil then return record.emitter end
    local emitter = shell:getEmitter()
    record.emitterShell, record.emitter, record.emitterUntil = shell, emitter, record.compatUntil
    return emitter
end

function Foot.highSlotNow()
    local high = 0
    for index = 1, Foot.recordCap do
        local record = Foot.records[index]
        if record.uid ~= nil or record.shell ~= nil then high = index end
    end
    return high
end

function Foot.restSkip(record)
    if (record.stillTicks or 0) < Foot.rest.ticks then return false end
    local marks = record.marks
    if marks ~= nil and marks.ProjectALifePathActive == true then
        record.stillTicks = 0
        return false
    end
    local turn = (record.restTurn or 0) + 1
    if turn >= Foot.rest.every then
        record.restTurn = 0
        return false
    end
    record.restTurn = turn
    Foot.metrics.rested = (Foot.metrics.rested or 0) + 1
    return true
end

Foot.idleSlackMs = 2000

function Foot.idle(now)
    if Foot.selectedCount > 0 or Foot.scanCursor ~= nil then return false end
    local seen = Foot.lastObservedMs
    if seen ~= nil and (now < seen or now - seen <= Foot.ttlMs + Foot.idleSlackMs) then return false end
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perfe_footsteps_idle") == true
end

function Foot.tick()
    local now = Foot.clock()
    Foot.leanLive = Foot.leanOn()
    if now == nil or Foot.idle(now) or not Foot.enabled() then return end
    Foot.guardCacheLive = Foot.guardCacheOn()
    local began = nil
    if Foot.selectedCount > 0 and type(getTimestampMs) == "function" then began = getTimestampMs() end
    if Foot.refreshAt ~= nil and now < Foot.refreshAt then Foot.scanCursor = nil end
    local perf = ProjectALife.Perf
    local every = Foot.refreshMs * (perf ~= nil and perf.scale("footstepRefreshMs") or 1)
    if perf ~= nil and (perf.level or 0) > 0 then
        local wide = Foot.refreshMs * perf.shed("beat")
        if wide > every then every = wide end
    end
    if Foot.scanCursor ~= nil or Foot.refreshAt == nil or now - Foot.refreshAt >= every then Foot.refresh(now) end
    local volume = Foot.volumeAt(now)
    for index = 1, Foot.selectedCount do Foot.step(Foot.selected[index], now, volume) end
    local metrics = Foot.metrics
    metrics.ticks = metrics.ticks + 1
    if began ~= nil then
        local spent = math.max(0, getTimestampMs() - began)
        metrics.costMs = metrics.costMs + spent
        if spent > metrics.maxMs then metrics.maxMs = spent end
    end
    if Foot.reportAt == nil then Foot.reportAt = now + 60000
    elseif now >= Foot.reportAt then
        Foot.reportAt = now + 60000
        Foot.report("[ALIFE-PERF] " .. Foot.qaLine())
    end
end

function Foot.report(line)
    local sd = ProjectALife.ServerDiag
    if sd ~= nil and type(sd.route) == "function" then return sd.route("FOOTSTEPS", line) end
    print(line)
end

function Foot.reset()
    for key in pairs(Foot.byUid) do Foot.byUid[key] = nil end
    for index = 1, Foot.recordCap do
        local record = Foot.records[index]
        for key in pairs(record) do record[key] = nil end
    end
    for index = 1, Foot.selectedCount do Foot.selected[index] = nil end
    for index = 1, Foot.workCount do Foot.work[index] = nil end
    for key in pairs(Foot.metrics) do Foot.metrics[key] = 0 end
    Foot.cursor, Foot.selectedCount, Foot.listenerCount, Foot.refreshAt = 0, 0, 0, nil
    Foot.workCount, Foot.scanCursor = 0, nil
    Foot.reportAt, Foot.lastObservedMs, Foot.highSlot = nil, nil, nil
end

function Foot.playerProbe()
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil then return "none" end
    local function flag(name)
        if type(player[name]) ~= "function" then return "?" end
        local ok, value = pcall(player[name], player)
        if not ok then return "?" end
        return value == true and "1" or "0"
    end
    local hoh, ride, hush = "?", "0", "0"
    local trait = type(CharacterTrait) == "table" and CharacterTrait.HARD_OF_HEARING or nil
    if trait ~= nil and type(player.hasTrait) == "function" then
        local ok, value = pcall(player.hasTrait, player, trait)
        if ok then hoh = value == true and "1" or "0" end
    end
    if type(player.getModData) == "function" then
        local ok, data = pcall(player.getModData, player)
        if ok and type(data) == "table" then
            if data.ALifeRideMuffle == true then ride = "1" end
            if data.palEndingVolumes ~= nil then hush = "1" end
        end
    end
    return "ghost=" .. flag("isGhostMode") .. " sneak=" .. flag("isSneaking") .. " hoh=" .. hoh
        .. " rideMuffle=" .. ride .. " endingHush=" .. hush
end

function Foot.audioProbe()
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("audiofix_diag") ~= true then return "" end
    local policy, budget, hooks = ProjectALife.AudioPolicy, ProjectALife.SoundBudget, ProjectALife.Handlers
    local loops = policy ~= nil and type(policy.loops) == "table" and #policy.loops or 0
    local muted = hooks ~= nil and type(hooks.muted) == "table" and #hooks.muted or 0
    local line = string.format(" refused=%d loops=%d handlersMuted=%d", Foot.metrics.refused or 0, loops, muted)
    if budget ~= nil and type(budget.line) == "function" then line = line .. " budget[" .. budget.line() .. "]" end
    return line
end

function Foot.qaLine()
    local m = Foot.metrics
    return string.format("NpcFootsteps steps=%d skips=%d observations=%d nearest=%d refreshes=%d checks=%d unknown=%d cost=%.0f max=%.0f cut=%d playerRefused=%d player[%s]",
        m.steps, m.skips, m.observations, Foot.selectedCount, m.refreshes, m.checks, m.unknown, m.costMs, m.maxMs,
        m.cut or 0, m.players or 0, Foot.playerProbe()) .. Foot.audioProbe() .. Foot.guardProbe()
end

if Events ~= nil then
    if Events.OnTick ~= nil then
        if ProjectALife.Handlers ~= nil then
            ProjectALife.Handlers.add("OnTick", "ALifeNpcFootsteps", Foot.tick)
        else
            Events.OnTick.Add(Foot.tick)
        end
    end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Foot.reset) end
end
return Foot
