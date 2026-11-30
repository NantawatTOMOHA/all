require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Anim/ALifeRappelNet"

ProjectALife = ProjectALife or {}

local Rappel2 = {
    data = {
        phaseVar = "ALifeRappelPhase",
        codexVar = "ALifeRappelCodex",
        phases = { out = "out", slide = "slide", land = "land" },
        outMs = 650,
        landMs = 850,
        clips = {
            out = { clip = "Bob_ClimbWindowStart", speed = 0.8, looped = false, nodes = { "idle" } },
            slide = { clip = "Bob_FallIdle", speed = 1.0, looped = true, nodes = { "idle" } },
            land = { clip = "Bob_FallLanding_Small", speed = 1.25, looped = false, nodes = { "idle", "pathfind", "walktoward", "walktoward-network" } },
        },
    },
    pending = {},
    metrics = { started = 0, slid = 0, landed = 0, cleared = 0 },
}
ProjectALife.Rappel2 = Rappel2

function Rappel2.reset()
    Rappel2.pending = {}
    Rappel2.metrics = { started = 0, slid = 0, landed = 0, cleared = 0 }
end

function Rappel2.on(row)
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled(row) == true
end

function Rappel2.setPhase(npc, value)
    if npc == nil then return false end
    if value == nil then
        if type(npc.clearVariable) ~= "function" then return false end
        npc:clearVariable(Rappel2.data.phaseVar)
        npc:clearVariable(Rappel2.data.codexVar)
        if ProjectALife.RappelNet ~= nil then ProjectALife.RappelNet.push(npc) end
        return true
    end
    if type(npc.setVariable) ~= "function" then return false end
    npc:setVariable(Rappel2.data.phaseVar, value)
    if value == Rappel2.data.phases.slide and Rappel2.on("helipolish_slide") then
        npc:setVariable(Rappel2.data.codexVar, true)
    elseif type(npc.clearVariable) == "function" then
        npc:clearVariable(Rappel2.data.codexVar)
    end
    if ProjectALife.RappelNet ~= nil then ProjectALife.RappelNet.push(npc) end
    return true
end

function Rappel2.unqueue(npc)
    local list = Rappel2.pending
    for index = #list, 1, -1 do
        if list[index].npc == npc then table.remove(list, index) end
    end
end

function Rappel2.queue(npc, kind, waitMs)
    Rappel2.unqueue(npc)
    Rappel2.pending[#Rappel2.pending + 1] = { npc = npc, kind = kind, wait = waitMs }
end

function Rappel2.start(npc)
    if npc == nil then return false end
    Rappel2.unqueue(npc)
    local phases = Rappel2.data.phases
    if Rappel2.on("rappel2_exit") then
        if not Rappel2.setPhase(npc, phases.out) then return false end
        Rappel2.queue(npc, "out", Rappel2.data.outMs)
        Rappel2.metrics.started = Rappel2.metrics.started + 1
        return true
    end
    if Rappel2.on("rappel2_slide") then
        Rappel2.metrics.started = Rappel2.metrics.started + 1
        return Rappel2.setPhase(npc, phases.slide)
    end
    return false
end

function Rappel2.stop(npc)
    if npc == nil then return false end
    Rappel2.unqueue(npc)
    return Rappel2.setPhase(npc, nil)
end

function Rappel2.land(npc)
    Rappel2.unqueue(npc)
    if npc == nil then return false end
    if not Rappel2.on("rappel2_land") then
        Rappel2.setPhase(npc, nil)
        return false
    end
    if not Rappel2.setPhase(npc, Rappel2.data.phases.land) then return false end
    Rappel2.queue(npc, "land", Rappel2.data.landMs)
    Rappel2.metrics.landed = Rappel2.metrics.landed + 1
    return true
end

function Rappel2.tick(now)
    local list = Rappel2.pending
    if #list == 0 or type(now) ~= "number" then return 0 end
    local fired = 0
    for index = #list, 1, -1 do
        local entry = list[index]
        if entry.at == nil then
            entry.at = now + entry.wait
        elseif now >= entry.at then
            table.remove(list, index)
            fired = fired + 1
            if entry.kind == "out" and Rappel2.on("rappel2_slide") then
                Rappel2.setPhase(entry.npc, Rappel2.data.phases.slide)
                Rappel2.metrics.slid = Rappel2.metrics.slid + 1
            else
                Rappel2.setPhase(entry.npc, nil)
                Rappel2.metrics.cleared = Rappel2.metrics.cleared + 1
            end
        end
    end
    return fired
end

function Rappel2.qa()
    local m = Rappel2.metrics
    return "rappel2 qa: started=" .. m.started .. " slid=" .. m.slid .. " landed=" .. m.landed .. " cleared=" .. m.cleared
        .. " pending=" .. #Rappel2.pending
end

return Rappel2
