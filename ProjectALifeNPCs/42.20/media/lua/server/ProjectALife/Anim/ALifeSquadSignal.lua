require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Anim/ALifeAnimManifest"
require "ProjectALife/Anim/ALifeTalkAnim"
require "ProjectALife/Anim/ALifeAnimDrivers"

ProjectALife = ProjectALife or {}

local Signal = {
    settings = { squadTiles = 12, squadCooldownMs = 6000, npcCooldownMs = 20000, viewDot = 0.1, pointShare = 50,
        handsBusyKey = "ProjectALifeHandsBusyUntilMs" },
    squads = {},
    npcs = setmetatable({}, { __mode = "k" }),
    adapters = {},
    metrics = { sent = 0, played = 0, refusedClass = 0, refusedBusy = 0, refusedHands = 0, refusedSquad = 0, refusedView = 0,
        cooldownSquad = 0, cooldownNpc = 0, applyFailed = 0, dry = 0, points = 0 },
}
ProjectALife.SquadSignal = Signal

function Signal.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_signal") == true
end

function Signal.dry()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_dry") == true
end

function Signal.nowMs()
    if type(Signal.adapters.nowMs) == "function" then return tonumber(Signal.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Signal.note(tag)
    Signal.metrics.dry = Signal.metrics.dry + 1
    local drivers = ProjectALife.AnimDrivers
    if drivers ~= nil and type(drivers.note) == "function" then drivers.note("signal", tag) end
end

function Signal.dataOf(shell)
    local data
    pcall(function() data = shell:getModData() end)
    return type(data) == "table" and data or nil
end

function Signal.busy(shell)
    local animations = ProjectALife.Animations
    local current = animations.current[shell]
    if current ~= nil or animations.active[shell] ~= nil then return true end
    local vars = ProjectALife.AnimVars
    local cover = vars.get(shell, "ALifeCover")
    if cover ~= nil and cover ~= "" then return true end
    local lean = ProjectALife.CombatLean
    if lean ~= nil and type(lean.active) == "function" and lean.active(shell) then return true end
    local knee = ProjectALife.CombatKnee
    if knee ~= nil and type(knee.readyPreset) == "function" and knee.readyPreset(shell) ~= nil then return true end
    return false
end

function Signal.members(shell, groupId)
    if type(Signal.adapters.members) == "function" then return Signal.adapters.members(shell, groupId) end
    local tactics = ProjectALife.SquadTactics
    if tactics == nil or type(tactics.livingMembers) ~= "function" or groupId == nil then return 0, {} end
    local uid
    local data = Signal.dataOf(shell)
    if data ~= nil then uid = data.ProjectALifeUID end
    return tactics.livingMembers(groupId, uid, shell:getX(), shell:getY(), Signal.settings.squadTiles)
end

function Signal.inView(shell, mate)
    if type(Signal.adapters.inView) == "function" then return Signal.adapters.inView(shell, mate) == true end
    local fx, fy
    pcall(function()
        local forward = shell:getForwardDirection()
        fx, fy = forward:getX(), forward:getY()
    end)
    if fx == nil then return false end
    local vx, vy = mate:getX() - shell:getX(), mate:getY() - shell:getY()
    local length = math.sqrt(vx * vx + vy * vy)
    if length < 0.05 then return true end
    return (fx * vx + fy * vy) / length >= Signal.settings.viewDot
end

function Signal.squadOf(uid)
    if type(Signal.adapters.squadOf) == "function" then return Signal.adapters.squadOf(uid) end
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(uid) ~= "string" then return nil end
    local ok, record = pcall(registry.read, uid)
    local memory = ok and type(record) == "table" and record.memory or nil
    if type(memory) ~= "table" then return nil end
    if type(memory.groupId) == "string" then return memory.groupId end
    if memory.outpostId ~= nil then return "outpost:" .. tostring(memory.outpostId) end
    return nil
end

function Signal.mate(shell, groupId)
    local count, list = Signal.members(shell, groupId)
    if (tonumber(count) or 0) <= 0 then return false, "squad" end
    for index = 1, #list do
        local mate = list[index].shell
        if mate ~= nil and mate ~= shell and Signal.inView(shell, mate) then return true end
    end
    return false, "view"
end

function Signal.moving(shell, data)
    local moving = false
    pcall(function() moving = shell:isMoving() == true end)
    return moving or data.ProjectALifePathActive == true
end

function Signal.presetFor(shell, data, id, class)
    local anim = ProjectALife.TalkAnim
    local moving = Signal.moving(shell, data)
    local maskOn = anim.on("anim4_mask") and anim.on("anim4_core")
    if id == "enemy" then
        local point = anim.signals.pointEnemy[class]
        local seed = ProjectALife.AnimStyle.seedOf(type(data.ProjectALifeUID) == "string" and data.ProjectALifeUID or "")
        if point ~= nil and seed % 100 < Signal.settings.pointShare then
            local pick = (maskOn and moving) and point.arm or point.full
            if (maskOn or not moving) and anim.delivers(pick, Signal.dry() and not Signal.on()) then return pick, true end
        end
    end
    if moving and not maskOn then return nil end
    local mode = (maskOn and moving) and "a" or "f"
    local preset = anim.signalId(id, class, mode)
    if ProjectALife.Animations.presetOf(preset) ~= nil and anim.delivers(preset, Signal.dry() and not Signal.on()) then
        return preset, false
    end
    return nil
end

function Signal.send(shell, id, ctx)
    local dry = Signal.dry() and not Signal.on()
    if not dry and not Signal.on() then return false end
    if shell == nil or type(id) ~= "string" then return false end
    local anim = ProjectALife.TalkAnim
    local known = false
    for index = 1, #anim.signals.kinds do
        if anim.signals.kinds[index] == id then known = true end
    end
    if not known then return false end
    local metrics = Signal.metrics
    local now = Signal.nowMs()
    local mine = Signal.npcs[shell]
    if mine ~= nil and now - (mine[id] or -1e9) < Signal.settings.npcCooldownMs then
        metrics.cooldownNpc = metrics.cooldownNpc + 1
        return false
    end
    metrics.sent = metrics.sent + 1
    local data = Signal.dataOf(shell)
    if data == nil then return false end
    local class = anim.classOf(data)
    if class ~= "rifle" and class ~= "handgun" then
        metrics.refusedClass = metrics.refusedClass + 1
        return false
    end
    if (tonumber(data[Signal.settings.handsBusyKey]) or 0) > now or ProjectALife.Animations.combatHold[shell] == true then
        metrics.refusedHands = metrics.refusedHands + 1
        return false
    end
    if Signal.busy(shell) then
        metrics.refusedBusy = metrics.refusedBusy + 1
        return false
    end
    local squad = ctx ~= nil and ctx.squad or Signal.squadOf(data.ProjectALifeUID)
    local squadKey = tostring(squad) .. ":" .. id
    if mine == nil then
        mine = {}
        Signal.npcs[shell] = mine
    end
    if squad ~= nil and now - (Signal.squads[squadKey] or -1e9) < Signal.settings.squadCooldownMs then
        metrics.cooldownSquad = metrics.cooldownSquad + 1
        return false
    end
    local seen, why = Signal.mate(shell, squad)
    if not seen then
        if why == "squad" then metrics.refusedSquad = metrics.refusedSquad + 1 else metrics.refusedView = metrics.refusedView + 1 end
        return false
    end
    local preset, point = Signal.presetFor(shell, data, id, class)
    if preset == nil then return false end
    if dry then
        Signal.note(id .. ":" .. class)
        mine[id] = now
        if squad ~= nil then Signal.squads[squadKey] = now end
        return false
    end
    local vars = ProjectALife.AnimVars
    vars.set(shell, "ALifeSignal", id, { now = now })
    local ok, applied = pcall(ProjectALife.Animations.apply, shell, preset)
    if not (ok and applied == true) then
        metrics.applyFailed = metrics.applyFailed + 1
        return false
    end
    mine[id] = now
    if squad ~= nil then Signal.squads[squadKey] = now end
    metrics.played = metrics.played + 1
    if point then metrics.points = metrics.points + 1 end
    return true
end

function Signal.shellOf(uid)
    if type(Signal.adapters.shellOf) == "function" then return Signal.adapters.shellOf(uid) end
    local watchdog = ProjectALife.Watchdog
    local binding = watchdog ~= nil and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

function Signal.sendUid(uid, id, ctx)
    if not Signal.on() and not Signal.dry() then return false end
    local shell = Signal.shellOf(uid)
    if shell == nil then return false end
    return Signal.send(shell, id, ctx)
end

function Signal.standoff(s)
    if type(s) ~= "table" then return false end
    if not Signal.on() and not Signal.dry() then return false end
    local sent = Signal.sendUid(s.leaderUid, "halt", nil)
    local members = s.members
    if type(members) == "table" then
        for index = 1, #members do
            if members[index] ~= s.leaderUid then
                Signal.sendUid(members[index], "hold", nil)
                break
            end
        end
    end
    return sent
end

function Signal.advance(shell)
    if not Signal.on() and not Signal.dry() then return false end
    return Signal.send(shell, "advance", nil)
end

function Signal.qaLine()
    local m = Signal.metrics
    return "[ALIFE-QA] SquadSignal: sent=" .. m.sent .. " played=" .. m.played .. " points=" .. m.points
        .. " class=" .. m.refusedClass .. " busy=" .. m.refusedBusy .. " hands=" .. m.refusedHands
        .. " squad=" .. m.refusedSquad .. " view=" .. m.refusedView .. " cdSquad=" .. m.cooldownSquad
        .. " cdNpc=" .. m.cooldownNpc .. " failed=" .. m.applyFailed
end

return Signal
