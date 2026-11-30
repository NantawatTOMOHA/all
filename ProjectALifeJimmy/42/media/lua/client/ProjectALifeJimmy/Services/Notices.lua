-- Show "notice" replies from the server (any feature): { key, args } translated here, in this player's language
-- (J.notice), or plain { text }; into A-Life 1.5's journal where it takes them, else as a halo note (J.halo).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local N = J.Notices or {}
J.Notices = N

function N.receive(module, command, args)
    if module ~= J.MODULE or command ~= "notice" or type(args) ~= "table" then return nil end
    local player = getSpecificPlayer(0)
    if player == nil then return nil end
    local where, text
    if args.key then
        where, text = J.showNotice(player, args.key, args.args)
    else
        text = tostring(args.text)
        where = J.halo(player, text, nil)
    end
    J.log(text)
    return where
end

if Events ~= nil and Events.OnServerCommand then
    Events.OnServerCommand.Add(function(module, command, args)
        local ok, err = pcall(N.receive, module, command, args)
        if not ok then J.log("notice failed: " .. tostring(err)) end
    end)
end

return N
