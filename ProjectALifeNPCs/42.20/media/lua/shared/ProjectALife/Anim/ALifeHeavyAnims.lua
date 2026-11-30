require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"

ProjectALife = ProjectALife or {}

local Heavy = {
    gate = "ALifeCombatAssetPreview",
    rows = {
        { id = "heavy_hip_enter", bumpType = "ALifeHeavyHipEnter", hidden = true, combat = true, timeoutMs = 700 },
        { id = "heavy_hip_aim", bumpType = "ALifeHeavyHipAim", hidden = true, combat = true, held = true },
        { id = "heavy_hip_shot", bumpType = "ALifeHeavyHipShot", hidden = true, combat = true, timeoutMs = 350 },
        { id = "heavy_hip_reload", bumpType = "ALifeHeavyHipReload", hidden = true, combat = true, timeoutMs = 4100 },
        { id = "heavy_hip_rack", bumpType = "ALifeHeavyHipRack", hidden = true, combat = true, timeoutMs = 1100 },
        { id = "heavy_hip_flinch", bumpType = "ALifeHeavyHipFlinch", hidden = true, combat = true, timeoutMs = 550 },
        { id = "heavy_hip_exit", bumpType = "ALifeHeavyHipExit", hidden = true, combat = true, timeoutMs = 700 },
    },
    remap = {
        ready_rifle = "heavy_hip_aim", ready_cover_rifle = "heavy_hip_aim", ready_kneel = "heavy_hip_aim",
        ready_down_mid_rifle = "heavy_hip_aim", ready_down_deep_rifle = "heavy_hip_aim",
        combat_rifle = "heavy_hip_shot", shot_down_rifle = "heavy_hip_shot",
        reload_rifle = "heavy_hip_reload", rack_rifle = "heavy_hip_rack",
        hit_react = "heavy_hip_flinch",
    },
    heavyIds = {},
    installed = false,
    metrics = { remapped = 0, registered = 0, refused = 0 },
}
ProjectALife.HeavyAnims = Heavy

function Heavy.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("jugg_heavy_anims") == true
end

function Heavy.isHeavy(shell)
    if shell == nil or type(shell.getModData) ~= "function" then return false end
    local ok, data = pcall(shell.getModData, shell)
    if not ok or type(data) ~= "table" or data.ProjectALifeJuggernaut ~= true then return false end
    return data.ProjectALifeWeaponClass == nil or data.ProjectALifeWeaponClass == "rifle"
end

function Heavy.mapped(shell, id)
    local target = Heavy.remap[id]
    if target == nil or not Heavy.on() or not Heavy.isHeavy(shell) then return nil end
    return target
end

function Heavy.openGate(shell)
    if shell == nil or type(shell.setVariable) ~= "function" then return false end
    return pcall(shell.setVariable, shell, Heavy.gate, true) == true
end

function Heavy.install()
    local animations = ProjectALife.Animations
    if Heavy.installed or animations == nil or type(animations.apply) ~= "function"
            or type(animations.registerPreset) ~= "function" then return Heavy.installed end
    local gated = type(animations.registerFields) == "table" and animations.registerFields.gate == "string"
    for _, row in ipairs(Heavy.rows) do
        Heavy.heavyIds[row.id] = true
        local preset = {}
        for key, value in pairs(row) do preset[key] = value end
        if gated then preset.gate = Heavy.gate end
        if animations.presetOf(row.id) == nil then
            if animations.registerPreset(preset) == false then Heavy.metrics.refused = Heavy.metrics.refused + 1
            else Heavy.metrics.registered = Heavy.metrics.registered + 1 end
        end
    end
    local base = animations.apply
    Heavy.baseApply = base
    animations.apply = function(shell, id, ...)
        local target = Heavy.mapped(shell, id)
        if target == nil then return base(shell, id, ...) end
        Heavy.metrics.remapped = Heavy.metrics.remapped + 1
        Heavy.openGate(shell)
        return base(shell, target, ...)
    end
    Heavy.installed = true
    return true
end

Heavy.install()

return Heavy
