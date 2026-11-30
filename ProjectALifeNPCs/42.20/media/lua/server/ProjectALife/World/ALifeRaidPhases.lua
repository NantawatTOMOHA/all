require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/World/ALifeRaidDirector"

ProjectALife = ProjectALife or {}

local Phases = {
    data = {
        scanEveryMs = 5000,
        breachGapMs = 20000,
        holdingGapMs = 90000,
        retreatGapMs = 60000,
        holdShare = 0.6,
        holdScans = 2,
        retreatShare = 0.4,
        failShare = 0.34,
        failMinPeak = 3,
        minCrew = 2,
    },
    nextScanAt = 0,
    raidId = nil,
    last = {},
    idleScans = 0,
    peak = 0,
    metrics = { scans = 0, breach = 0, holding = 0, retreat = 0, skipped = 0 },
}
ProjectALife.RaidPhases = Phases

function Phases.on()
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled("followa_raid_phases") == true
end

function Phases.reset()
    Phases.raidId, Phases.last, Phases.idleScans, Phases.peak, Phases.nextScanAt = nil, {}, 0, 0, 0
end

function Phases.emit(kind, now)
    local RD = ProjectALife.RaidDirector
    if RD == nil or not Phases.on() or not RD.cardsOn() then return false end
    local info, name = RD.liveInfo()
    if info == nil then return false end
    if Phases.raidId ~= info.raidId then
        Phases.reset()
        Phases.raidId = info.raidId
    end
    local gap = Phases.data[kind .. "GapMs"] or 30000
    local last = Phases.last[kind]
    if last ~= nil and now - last < gap then
        Phases.metrics.skipped = Phases.metrics.skipped + 1
        return false
    end
    local player = RD.playerNamed(name)
    if player == nil then return false end
    Phases.last[kind] = now
    Phases.metrics[kind] = (Phases.metrics[kind] or 0) + 1
    return RD.phase(player, kind, info)
end

function Phases.nowMs()
    return ProjectALife.RaidDirector.clock()
end

function Phases.breach(actor)
    if type(actor) ~= "table" or type(actor.memory) ~= "table" or actor.memory.encounter ~= "fullscale_raid" then return false end
    if not Phases.on() then return false end
    return Phases.emit("breach", Phases.nowMs())
end

function Phases.crewOf(registry)
    local alive, idle, retreating = 0, 0, 0
    local decisions = ProjectALife.DecisionLoop
    local states = decisions ~= nil and type(decisions.states) == "table" and decisions.states or nil
    for _, actor in ipairs(registry.list()) do
        local memory = actor.memory
        if type(memory) == "table" and memory.encounter == "fullscale_raid" and actor.lifecycle ~= "dead" then
            alive = alive + 1
            local state = states ~= nil and states[actor.uid] or nil
            if type(state) == "table" then
                if state.kind == "retreat" then retreating = retreating + 1
                elseif state.kind == "idle" then idle = idle + 1 end
            end
        end
    end
    return alive, idle, retreating
end

function Phases.scan(now)
    if now < Phases.nextScanAt or not Phases.on() then return 0 end
    Phases.nextScanAt = now + Phases.data.scanEveryMs
    local info = ProjectALife.RaidDirector.liveInfo()
    if info == nil then return 0 end
    if Phases.raidId ~= info.raidId then
        Phases.reset()
        Phases.raidId = info.raidId
        Phases.nextScanAt = now + Phases.data.scanEveryMs
    end
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.list) ~= "function" then return 0 end
    local ok, alive, idle, retreating = pcall(Phases.crewOf, registry)
    if not ok then return 0 end
    Phases.metrics.scans = Phases.metrics.scans + 1
    local d = Phases.data
    if alive > Phases.peak then Phases.peak = alive end
    if alive < d.minCrew and retreating == 0 then
        Phases.idleScans = 0
        return 0
    end
    local failing = alive > 0 and Phases.peak >= d.failMinPeak and alive <= Phases.peak * d.failShare
    if alive > 0 and (retreating >= d.minCrew and retreating >= alive * d.retreatShare or failing and retreating > 0) then
        Phases.idleScans = 0
        return Phases.emit("retreat", now) and 1 or 0
    end
    if idle >= d.minCrew and idle >= alive * d.holdShare then
        Phases.idleScans = Phases.idleScans + 1
        if Phases.idleScans >= d.holdScans then
            return Phases.emit("holding", now) and 1 or 0
        end
    else
        Phases.idleScans = 0
    end
    return 0
end

return Phases
