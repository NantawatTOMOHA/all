-- RPG_Broadcast_Server.lua
local Broadcast = {}

local MODULE = "RPGSkillTree"

local function isSingle()
    return isMultiplayer ~= nil and not isMultiplayer()
end

function Broadcast.ToPlayer(player, command, args)
    args = args or {}
    if isSingle() then
        -- Keep SP UI in sync even if OnServerCommand isn't dispatched.
        if command == "PushState" and type(args.state) == "table" then
            RPG_ClientState = RPG_ClientState or {}
            RPG_ClientState.state = args.state
            RPG_ClientState.ready = true
        end
        if triggerEvent then triggerEvent("OnServerCommand", MODULE, command, args) end
    else
        sendServerCommand(player, MODULE, command, args)
    end
end

function Broadcast.All(command, args)
    args = args or {}
    if isSingle() then
        -- Keep SP UI in sync even if OnServerCommand isn't dispatched.
        if command == "PushState" and type(args.state) == "table" then
            RPG_ClientState = RPG_ClientState or {}
            RPG_ClientState.state = args.state
            RPG_ClientState.ready = true
        end
        if triggerEvent then triggerEvent("OnServerCommand", MODULE, command, args) end
    else
        sendServerCommand(MODULE, command, args)
    end
end

return Broadcast
