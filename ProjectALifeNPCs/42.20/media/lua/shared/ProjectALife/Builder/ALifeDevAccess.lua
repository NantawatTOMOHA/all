require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Access = {
    staff = { admin = true, moderator = true, overseer = true, gm = true },
    capability = "UseBrushToolManager",
}
ProjectALife.BuilderAccess = Access

function Access.multiplayer()
    return (type(isServer) == "function" and isServer() == true) or (type(isClient) == "function" and isClient() == true)
end

function Access.level(player)
    if player == nil or type(player.getAccessLevel) ~= "function" then return "" end
    local ok, level = pcall(player.getAccessLevel, player)
    if not ok then return "" end
    return string.lower(tostring(level or ""))
end

function Access.capable(player)
    if player == nil or type(player.getRole) ~= "function" or type(Capability) ~= "table" then return false end
    local flag = Capability[Access.capability]
    if flag == nil then return false end
    local ok, role = pcall(player.getRole, player)
    if not ok or role == nil or type(role.hasCapability) ~= "function" then return false end
    local good, has = pcall(role.hasCapability, role, flag)
    return good and has == true
end

function Access.switchOn(feature)
    local experiments = ProjectALife.Experiments
    if experiments == nil or type(experiments.enabled) ~= "function" then return true end
    if not experiments.enabled("tools_builder") then return false end
    if feature ~= nil and feature ~= "tools_builder" and not experiments.enabled(feature) then return false end
    return true
end

function Access.allowed(player, feature)
    if player == nil then return false end
    if not Access.switchOn(feature) then return false end
    if not Access.multiplayer() then return true end
    if Access.staff[Access.level(player)] == true then return true end
    return Access.capable(player)
end

function Access.deny(player, command, reply)
    local body = { ok = false, reason = "not_allowed" }
    local name = tostring(command) .. "Result"
    if type(reply) == "function" then return pcall(reply, player, name, body) end
    if type(sendServerCommand) ~= "function" or player == nil then return false end
    return pcall(sendServerCommand, player, "ProjectALifeBuilder", name, body)
end

return Access
