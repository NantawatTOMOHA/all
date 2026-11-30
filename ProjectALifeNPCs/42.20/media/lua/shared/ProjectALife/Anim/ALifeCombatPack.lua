require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Shells/ALifeAIFence"

ProjectALife = ProjectALife or {}

local Pack = {
    gateVariable = "ALifeCombatAssetPreview",
    stances = { stand = "Stand", crouch = "Crouch" },
    classes = { rifle = "Rifle", handgun = "Handgun" },
    sides = { left = "Left", right = "Right" },
    phases = { enter = "Enter", hold = "Hold", shot = "Shot", exit = "Exit" },
    timeouts = { enter = 600, shot = 400, exit = 600 },
    wounded = {
        { id = "wounded_crawl", bumpType = "ALifeCombatWoundedCrawl" },
        { id = "wounded_rest", bumpType = "ALifeCombatWoundedRest" },
        { id = "wounded_flinch", bumpType = "ALifeCombatWoundedFlinch" },
    },
    kneeTimeouts = { enter = 800, shot = 400, exit = 700 },
    ids = {},
    leanSet = {},
    kneeSet = {},
    rootedOwned = {},
    metrics = { registered = 0, refused = 0 },
}
ProjectALife.CombatPack = Pack

function Pack.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function Pack.assets()
    return Pack.on("animlean_assets")
end

function Pack.leanId(stance, klass, side, phase)
    return "lean_" .. tostring(stance) .. "_" .. tostring(klass) .. "_" .. tostring(side) .. "_" .. tostring(phase)
end

function Pack.leanRow(stance, klass, side, phase)
    local bump = "ALifeCombatLean" .. Pack.stances[stance] .. Pack.classes[klass] .. Pack.sides[side] .. Pack.phases[phase]
    local row = { id = Pack.leanId(stance, klass, side, phase), bumpType = bump, hidden = true, combat = true,
        gate = Pack.gateVariable }
    if phase == "hold" then row.held = true else row.timeoutMs = Pack.timeouts[phase] end
    return row
end

function Pack.kneeId(klass, phase)
    return "knee_" .. tostring(klass) .. "_" .. tostring(phase)
end

function Pack.kneeRow(klass, phase)
    local row = { id = Pack.kneeId(klass, phase), bumpType = "ALifeStationaryKnee" .. Pack.classes[klass] .. Pack.phases[phase],
        hidden = true, combat = true, gate = Pack.gateVariable }
    if phase == "hold" then row.held = true else row.timeoutMs = Pack.kneeTimeouts[phase] end
    return row
end

function Pack.register(row)
    local animations = ProjectALife.Animations
    if animations.presetOf(row.id) ~= nil then return true end
    local ok = animations.registerPreset(row)
    if ok then
        Pack.metrics.registered = Pack.metrics.registered + 1
    else
        Pack.metrics.refused = Pack.metrics.refused + 1
    end
    return ok
end

function Pack.install()
    for stance in pairs(Pack.stances) do
        for klass in pairs(Pack.classes) do
            for side in pairs(Pack.sides) do
                for phase in pairs(Pack.phases) do
                    local row = Pack.leanRow(stance, klass, side, phase)
                    if Pack.register(row) then
                        Pack.ids[#Pack.ids + 1] = row.id
                        Pack.leanSet[row.id] = phase
                    end
                end
            end
        end
    end
    for klass in pairs(Pack.classes) do
        for phase in pairs(Pack.phases) do
            local row = Pack.kneeRow(klass, phase)
            if Pack.register(row) then
                Pack.ids[#Pack.ids + 1] = row.id
                Pack.kneeSet[row.id] = phase
            end
        end
    end
    local base = { id = "knee_handgun_base", bumpType = "ALifeStationaryKneeHandgunCrouchBase", hidden = true, combat = true,
        held = true, gate = Pack.gateVariable }
    if Pack.register(base) then
        Pack.ids[#Pack.ids + 1] = base.id
        Pack.kneeSet[base.id] = "base"
    end
    for index = 1, #Pack.wounded do
        local source = Pack.wounded[index]
        local row = { id = source.id, bumpType = source.bumpType, hidden = true, held = true, gate = Pack.gateVariable }
        if Pack.register(row) then Pack.ids[#Pack.ids + 1] = row.id end
    end
end

function Pack.isLean(id)
    return id ~= nil and Pack.leanSet[id] ~= nil
end

function Pack.isKnee(id)
    return id ~= nil and Pack.kneeSet[id] ~= nil
end

function Pack.phaseOf(id)
    if id == nil then return nil end
    return Pack.leanSet[id]
end

function Pack.syncRooted()
    local fence = ProjectALife.AIFence
    local rooted = fence ~= nil and type(fence.crowd) == "table" and fence.crowd.rootedPoses or nil
    if type(rooted) ~= "table" then return end
    local on = Pack.assets()
    for index = 1, #Pack.ids do
        local id = Pack.ids[index]
        if on then
            if rooted[id] ~= true then
                rooted[id] = true
                Pack.rootedOwned[id] = true
            end
        elseif Pack.rootedOwned[id] == true then
            rooted[id] = nil
            Pack.rootedOwned[id] = nil
        end
    end
end

Pack.install()
Pack.syncRooted()

return Pack
