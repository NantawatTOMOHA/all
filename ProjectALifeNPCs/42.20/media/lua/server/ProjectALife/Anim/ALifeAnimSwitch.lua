require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"

ProjectALife = ProjectALife or {}

local Experiments = ProjectALife.Experiments
local Animations = ProjectALife.Animations

local Switch = {
    settings = { stowMs = 560 },
    metrics = { stowed = 0, refused = 0 },
}
ProjectALife.AnimSwitch = Switch

function Switch.reset()
    Switch.metrics = { stowed = 0, refused = 0 }
end

function Switch.twoHanded(item)
    if item == nil then return false end
    local ok, both = pcall(function()
        return item:isRequiresEquippedBothHands() == true or item:isTwoHandWeapon() == true
    end)
    return ok and both == true
end

function Switch.stowPresetFor(item)
    local slot = nil
    if type(Animations.attachmentSlotOf) == "function" then slot = Animations.attachmentSlotOf(item) end
    local home = string.lower(tostring(slot or ""))
    if string.find(home, "holster", 1, true) then return "draw_holster_reach" end
    if string.find(home, "left", 1, true) then return "draw_belt_left_reach" end
    if string.find(home, "belt", 1, true) or string.find(home, "right", 1, true) then return "draw_belt_right_reach" end
    if string.find(home, "back", 1, true) or Switch.twoHanded(item) then return "draw_back_reach" end
    return "draw_belt_right_reach"
end

function Switch.stow(shell, oldItem, newItem)
    if shell == nil or oldItem == nil or oldItem == newItem or not Experiments.enabled("anim_switch") then return false end
    if type(shell.isMoving) == "function" and shell:isMoving() == true then return false end
    local preset = Switch.stowPresetFor(oldItem)
    local ok, applied = pcall(Animations.apply, shell, preset, false, Switch.settings.stowMs)
    if not ok or applied ~= true then
        Switch.metrics.refused = Switch.metrics.refused + 1
        return false
    end
    Switch.metrics.stowed = Switch.metrics.stowed + 1
    return true
end

return Switch
