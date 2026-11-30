require "ProjectALife/Builder/ALifeStampProtocol"

ProjectALife = ProjectALife or {}

local Net = {
    handlers = {},
    installed = false,
    sent = 0,
}
ProjectALife.BuilderNet = Net

function Net.multiplayer()
    return type(isClient) == "function" and isClient() == true
end

function Net.on(name, handler)
    local list = Net.handlers[name]
    if list == nil then
        list = {}
        Net.handlers[name] = list
    end
    for index = 1, #list do
        if list[index] == handler then return end
    end
    list[#list + 1] = handler
end

function Net.dispatch(name, body)
    local list = Net.handlers[name]
    if list == nil then return 0 end
    for index = 1, #list do
        local ok, err = pcall(list[index], name, body)
        if not ok then print(ProjectALife.BuilderFormat.tag .. "warn handler for " .. tostring(name) .. " failed: " .. tostring(err)) end
    end
    return #list
end

function Net.deliver(name, body)
    Net.dispatch(name, body)
end

function Net.send(player, command, args)
    if player == nil then return false, "no_player" end
    Net.install()
    Net.sent = Net.sent + 1
    if Net.multiplayer() then
        if type(sendClientCommand) ~= "function" then return false, "no_transport" end
        local ok, err = pcall(sendClientCommand, player, ProjectALife.BuilderProtocol.module, command, args or {})
        if not ok then return false, tostring(err) end
        return true
    end
    local server = ProjectALife.BuilderStampServer
    if server == nil then return false, "no_server" end
    server.sink = Net.deliver
    local ok, handled, why = pcall(server.handle, player, command, args or {}, function(_, name, body) Net.deliver(name, body) end)
    if not ok then return false, tostring(handled) end
    if handled == false then return false, why end
    return true
end

function Net.onServerCommand(module, command, args)
    if module ~= ProjectALife.BuilderProtocol.module then return end
    Net.dispatch(command, args)
end

function Net.install()
    if Net.installed then return end
    Net.installed = true
    if Events ~= nil and Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(Net.onServerCommand) end
end

Net.install()

return Net
