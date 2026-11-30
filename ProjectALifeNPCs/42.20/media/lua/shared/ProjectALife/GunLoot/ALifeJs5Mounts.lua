ProjectALife = ProjectALife or {}
if ProjectALife.Js5Mounts ~= nil then return ProjectALife.Js5Mounts end

local Mounts = { gun = "Base.JS5_SMG", added = 0, kept = 0, missing = 0, runs = 0 }
ProjectALife.Js5Mounts = Mounts

Mounts.parts = { "Base.x2Scope", "Base.x4Scope", "Base.RedDot", "Base.Laser", "Base.GunLight", "Base.RecoilPad", "Base.AmmoStraps" }

function Mounts.addTo(manager, partType)
    local script = manager:getItem(partType)
    local part = script ~= nil and instanceItem(partType) or nil
    if part == nil or not instanceof(part, "WeaponPart") then
        Mounts.missing = Mounts.missing + 1
        return false
    end
    local list = part:getMountOn()
    local size = list ~= nil and list:size() or 0
    if size == 0 then
        Mounts.kept = Mounts.kept + 1
        return false
    end
    local names = {}
    for i = 0, size - 1 do
        local name = tostring(list:get(i))
        if name == Mounts.gun then
            Mounts.kept = Mounts.kept + 1
            return false
        end
        names[#names + 1] = name
    end
    names[#names + 1] = Mounts.gun
    script:DoParam("MountOn = " .. table.concat(names, ";"))
    Mounts.added = Mounts.added + 1
    return true
end

function Mounts.apply()
    Mounts.runs = Mounts.runs + 1
    if type(instanceItem) ~= "function" or ScriptManager == nil or ScriptManager.instance == nil then return end
    local manager = ScriptManager.instance
    if manager:getItem(Mounts.gun) == nil then return end
    for i = 1, #Mounts.parts do Mounts.addTo(manager, Mounts.parts[i]) end
end

if Events ~= nil then
    if Events.OnGameBoot ~= nil then Events.OnGameBoot.Add(Mounts.apply) end
    if Events.OnInitWorld ~= nil then Events.OnInitWorld.Add(Mounts.apply) end
end

return Mounts
