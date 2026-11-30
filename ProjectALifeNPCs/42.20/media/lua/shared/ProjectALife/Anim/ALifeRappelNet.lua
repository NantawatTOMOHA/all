require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/Core/ALifeHandlers"

ProjectALife = ProjectALife or {}

if ProjectALife.RappelNet ~= nil then return ProjectALife.RappelNet end

local Net = {
    names = { "ALifeRappel", "ALifeRappelFast", "ALifeRappelPhase", "ALifeRappelCodex", "ALifeRopeThrow" },
    text = { ALifeRappelPhase = true },
    holdMs = 6000,
    pending = {},
    metrics = { sent = 0, applied = 0, queued = 0, expired = 0 },
}
ProjectALife.RappelNet = Net

function Net.on()
    return ProjectALife.MpGate.row("mpqa_rappel_relay")
end

function Net.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Net.pack(npc)
    if type(npc.getVariableBoolean) ~= "function" or type(npc.getOnlineID) ~= "function" then return nil end
    local vars = {}
    for _, name in ipairs(Net.names) do
        if Net.text[name] == true then
            local value = type(npc.getVariableString) == "function" and npc:getVariableString(name) or nil
            vars[name] = (value ~= nil and value ~= "") and value or false
        else
            vars[name] = npc:getVariableBoolean(name) == true
        end
    end
    return { onlineId = npc:getOnlineID(), vars = vars }
end

function Net.push(npc)
    if npc == nil or not Net.on() then return false end
    if type(isServer) ~= "function" or isServer() ~= true or type(sendServerCommand) ~= "function" then return false end
    local ok, args = pcall(Net.pack, npc)
    if not ok or args == nil then return false end
    Net.metrics.sent = Net.metrics.sent + 1
    if Net.metrics.sent == 1 then print("[ALIFE-MPQA] rappel variables relayed to clients (first)") end
    pcall(sendServerCommand, "ProjectALife", "alifeRappelVars", args)
    return true
end

function Net.find(onlineId)
    local animation = ProjectALife.AnimationClient
    local seen = animation ~= nil and type(animation.observed) == "table" and animation.observed[onlineId] or nil
    if seen ~= nil then return seen end
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    local list = cell ~= nil and type(cell.getZombieList) == "function" and cell:getZombieList() or nil
    for index = 0, (list ~= nil and list:size() or 0) - 1 do
        local body = list:get(index)
        if body ~= nil and body:getOnlineID() == onlineId then return body end
    end
    return nil
end

function Net.apply(body, vars)
    for _, name in ipairs(Net.names) do
        local value = vars[name]
        if value == false or value == nil then
            if type(body.clearVariable) == "function" then body:clearVariable(name) end
        else
            body:setVariable(name, value)
        end
    end
    Net.metrics.applied = Net.metrics.applied + 1
    if Net.metrics.applied == 1 then print("[ALIFE-MPQA] rappel variables applied on this client (first)") end
    return true
end

function Net.receive(args)
    if not Net.on() or type(args) ~= "table" or type(args.vars) ~= "table" then return false end
    local onlineId = tonumber(args.onlineId)
    if onlineId == nil or onlineId < 0 then return false end
    local body = Net.find(onlineId)
    if body ~= nil then
        Net.pending[onlineId] = nil
        return Net.apply(body, args.vars)
    end
    Net.pending[onlineId] = { vars = args.vars, untilMs = Net.nowMs() + Net.holdMs }
    Net.metrics.queued = Net.metrics.queued + 1
    return false
end

function Net.tick()
    local any = false
    for _ in pairs(Net.pending) do any = true break end
    if not any then return 0 end
    local now, done = Net.nowMs(), 0
    for onlineId, entry in pairs(Net.pending) do
        local body = Net.find(onlineId)
        if body ~= nil then
            Net.pending[onlineId] = nil
            Net.apply(body, entry.vars)
            done = done + 1
        elseif now >= entry.untilMs then
            Net.pending[onlineId] = nil
            Net.metrics.expired = Net.metrics.expired + 1
        end
    end
    return done
end

function Net.onServerCommand(module, command, args)
    if module ~= "ProjectALife" or command ~= "alifeRappelVars" then return end
    Net.receive(args)
end

if type(Events) == "table" then
    if Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(Net.onServerCommand) end
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeRappelNet", Net.tick, { every = 10 }) end
end

return Net
