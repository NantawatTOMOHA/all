ProjectALife = ProjectALife or {}

if ProjectALife.MpGate ~= nil then return ProjectALife.MpGate end

local Gate = { metrics = { stopped = 0 }, told = {} }
ProjectALife.MpGate = Gate

function Gate.row(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Gate.isClient()
    return type(isClient) == "function" and isClient() == true
end

function Gate.isServer()
    return type(isServer) == "function" and isServer() == true
end

function Gate.tell(kind)
    if Gate.told[kind] == true then return end
    Gate.told[kind] = true
    print("[ALIFE-MPQA] " .. kind .. " gate stopped a world director on this client")
end

function Gate.hostRuns()
    if Gate.row("mpqa_host_inert") then
        if Gate.isServer() then return true end
        if Gate.isClient() then Gate.tell("director") end
        return false
    end
    return type(isCoopHost) == "function" and isCoopHost() == true
end

function Gate.directorStops()
    if not Gate.isClient() or Gate.hostRuns() then return false end
    Gate.metrics.stopped = Gate.metrics.stopped + 1
    Gate.tell("director")
    return true
end

function Gate.clientStops()
    if not Gate.row("mpqa_client_inert") then return false end
    if not Gate.isClient() or Gate.isServer() then return false end
    Gate.metrics.stopped = Gate.metrics.stopped + 1
    Gate.tell("client")
    return true
end

return Gate
