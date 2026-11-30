require "ProjectALife/Shells/ALifeAnimations"

ProjectALife = ProjectALife or {}

local Animations = ProjectALife.Animations

if Animations ~= nil and Animations.presetOf("fire_pat") == nil then
    Animations.registerPreset({ id = "fire_pat", bumpType = "ALifeFirePat", hidden = true,
        preserveWeaponLocation = true, timeoutMs = 1300 })
end

return true
