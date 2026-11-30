require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Factions/ALifeFollowBData"

ProjectALife = ProjectALife or {}

local D = ProjectALife.FollowBData

local S = { adapters = {}, remote = { marks = {}, jobs = {} }, version = 0, sentVersion = -1, lastSendMs = -1e12, lastHelloMs = -1e12,
    helloGot = false, hooked = false, replyMs = {}, markMs = {}, guard = { reach = 150, gapMs = 400 },
    metrics = { sent = 0, received = 0, marksIn = 0, marksOut = 0, hello = 0, rejected = 0, live = 0 } }
ProjectALife.ClearModSync = S

S.data = D.clear

function S.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function S.nowMs()
    if S.adapters.nowMs ~= nil then return S.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function S.role()
    if S.adapters.role ~= nil then return S.adapters.role() end
    local server = type(isServer) == "function" and isServer() == true
    local client = type(isClient) == "function" and isClient() == true
    if server then return "server" end
    if client then return "client" end
    return "single"
end

function S.core()
    return ProjectALife.ClearMod
end

function S.cleanMark(id, rec)
    if type(id) ~= "string" or id == "" or #id > 64 or type(rec) ~= "table" then return nil end
    local h, x, y, z = tonumber(rec.h), tonumber(rec.x), tonumber(rec.y), tonumber(rec.z)
    if h == nil or x == nil or y == nil or h ~= h or x ~= x or y ~= y then return nil end
    return { h = h, x = x, y = y, z = z or 0, g = type(rec.g) == "string" and string.sub(rec.g, 1, 48) or nil }
end

function S.markTrusted(player, mark, core)
    if not S.on("mpqa_clearmark_guard") then return true end
    local key, now = tostring(player), S.nowMs()
    local last = S.markMs[key]
    if last ~= nil and now >= last and now - last < S.guard.gapMs then return false end
    S.markMs[key] = now
    if player == nil or type(player.getX) ~= "function" then return false end
    local dx, dy = player:getX() - mark.x, player:getY() - mark.y
    if dx * dx + dy * dy > S.guard.reach * S.guard.reach then return false end
    local ok, hours = pcall(core.hours)
    if ok and tonumber(hours) ~= nil and mark.h > hours then mark.h = hours end
    return true
end

function S.snapshot()
    local core = S.core()
    local out = { marks = {}, jobs = {} }
    if core == nil or type(core.store) ~= "function" then return out end
    local hours = core.hours()
    local fresh = {}
    for id, rec in pairs(core.store().cleared) do
        if type(rec) == "table" and hours - (tonumber(rec.h) or -1e9) <= ProjectALife.ClearModData.clear.clearedHours then
            fresh[#fresh + 1] = { id = id, rec = rec }
        end
    end
    table.sort(fresh, function(a, b) return (tonumber(a.rec.h) or 0) > (tonumber(b.rec.h) or 0) end)
    for index = 1, math.min(#fresh, S.data.marksMax) do
        local mark = S.cleanMark(fresh[index].id, fresh[index].rec)
        if mark ~= nil then
            mark.id = fresh[index].id
            out.marks[#out.marks + 1] = mark
        end
    end
    for key, job in pairs(core.jobs) do
        if #out.jobs >= S.data.jobsMax then break end
        if type(job) == "table" then out.jobs[#out.jobs + 1] = { key = tostring(key), id = tostring(job.id), phase = tostring(job.phase) } end
    end
    return out
end

function S.merge(payload)
    if type(payload) ~= "table" then return 0 end
    local core = S.core()
    local added = 0
    local marks = type(payload.marks) == "table" and payload.marks or {}
    for index = 1, math.min(#marks, S.data.marksMax) do
        local row = marks[index]
        local mark = type(row) == "table" and S.cleanMark(row.id, row) or nil
        if mark == nil then
            S.metrics.rejected = S.metrics.rejected + 1
        else
            S.remote.marks[row.id] = mark
            if core ~= nil and type(core.store) == "function" then
                local mine = core.store().cleared[row.id]
                if type(mine) ~= "table" or (tonumber(mine.h) or -1e9) < mark.h then
                    core.store().cleared[row.id] = mark
                    added = added + 1
                end
            end
        end
    end
    local jobs = type(payload.jobs) == "table" and payload.jobs or {}
    S.remote.jobs = {}
    for index = 1, math.min(#jobs, S.data.jobsMax) do
        local row = jobs[index]
        if type(row) == "table" and type(row.key) == "string" and type(row.phase) == "string" then
            S.remote.jobs[#S.remote.jobs + 1] = { key = string.sub(row.key, 1, 48), id = string.sub(tostring(row.id), 1, 64), phase = string.sub(row.phase, 1, 16) }
        end
    end
    S.metrics.marksIn = S.metrics.marksIn + added
    return added
end

function S.broadcast()
    if type(sendServerCommand) ~= "function" then return false end
    sendServerCommand("ProjectALife", "clearModSync", S.snapshot())
    S.metrics.sent = S.metrics.sent + 1
    return true
end

function S.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or not S.on("followb_clear_sync") then return end
    local core = S.core()
    if command == "clearModHello" then
        local now = S.nowMs()
        local key = tostring(player)
        if now - (S.replyMs[key] or -1e12) < S.data.helloGapMs then return end
        S.replyMs[key] = now
        S.metrics.hello = S.metrics.hello + 1
        if type(sendServerCommand) == "function" then sendServerCommand(player, "ProjectALife", "clearModSync", S.snapshot()) end
    elseif command == "clearModMark" then
        local mark = type(args) == "table" and S.cleanMark(args.id, args) or nil
        if mark == nil or core == nil or not S.markTrusted(player, mark, core) then
            S.metrics.rejected = S.metrics.rejected + 1
            return
        end
        core.markCleared(args.id, mark.h, mark.x, mark.y, mark.z, mark.g)
        S.metrics.marksIn = S.metrics.marksIn + 1
    end
end

function S.onServerCommand(module, command, args)
    if module ~= "ProjectALife" or command ~= "clearModSync" or not S.on("followb_clear_sync") then return end
    S.metrics.received = S.metrics.received + 1
    S.helloGot = true
    S.merge(args)
end

function S.hook()
    local core = S.core()
    if S.hooked or core == nil or type(core.markCleared) ~= "function" then return false end
    S.hooked = true
    local mark = core.markCleared
    core.markCleared = function(id, hours, x, y, z, group)
        local ok = mark(id, hours, x, y, z, group)
        if ok and S.on("followb_clear_sync") then
            S.version = S.version + 1
            if S.role() == "client" and type(sendClientCommand) == "function" and group ~= "offline" then
                sendClientCommand("ProjectALife", "clearModMark", { id = id, h = hours, x = x, y = y, z = z, g = group })
                S.metrics.marksOut = S.metrics.marksOut + 1
            end
        end
        return ok
    end
    local approach = core.onApproach
    core.onApproach = function(actor, shell, context, buildingId, interior)
        if buildingId ~= nil and type(interior) == "table" and S.on("followb_clear_live") and S.offlineCleared(interior.x, interior.y) then
            if not core.isCleared(buildingId) then
                core.markCleared(buildingId, core.hours(), interior.x, interior.y, interior.z, "offline")
                S.metrics.live = S.metrics.live + 1
            end
        end
        return approach(actor, shell, context, buildingId, interior)
    end
    return true
end

function S.offlineCleared(x, y)
    local core = S.core()
    local graph = ProjectALife.RoadGraph
    if core == nil or graph == nil or type(graph.nodes) ~= "table" or tonumber(x) == nil then return false end
    local hours = core.hours()
    local radius = S.data.nodeRadius * S.data.nodeRadius
    for nodeId, at in pairs(core.store().nodes) do
        local node = graph.nodes[nodeId]
        if node ~= nil and hours - (tonumber(at) or -1e9) <= S.data.nodeAgeHours then
            local dx, dy = (node.x or 0) - x, (node.y or 0) - y
            if dx * dx + dy * dy <= radius then return true end
        end
    end
    return false
end

function S.tick()
    S.hook()
    local role = S.role()
    local now = S.nowMs()
    if role == "server" and S.on("followb_clear_sync") and S.version ~= S.sentVersion and now - S.lastSendMs >= S.data.sendGapMs then
        S.lastSendMs, S.sentVersion = now, S.version
        S.broadcast()
    elseif role == "client" and S.on("followb_clear_sync") and not S.helloGot and now - S.lastHelloMs >= S.data.helloGapMs
            and type(sendClientCommand) == "function" then
        S.lastHelloMs = now
        sendClientCommand("ProjectALife", "clearModHello", {})
    end
end

function S.qaLine()
    local m = S.metrics
    return "[ALIFE-QA] ClearModSync: sent=" .. m.sent .. " received=" .. m.received .. " marksIn=" .. m.marksIn .. " marksOut=" .. m.marksOut
        .. " hello=" .. m.hello .. " rejected=" .. m.rejected .. " live=" .. m.live
end

if type(Events) == "table" then
    if Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function" then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:S.onClientCommand", S.onClientCommand) or S.onClientCommand) end
    if Events.OnServerCommand ~= nil and type(Events.OnServerCommand.Add) == "function" then Events.OnServerCommand.Add(S.onServerCommand) end
end
if ProjectALife.Handlers ~= nil and type(ProjectALife.Handlers.add) == "function" then
    ProjectALife.Handlers.add("OnTick", "ALifeClearModSync", function() S.tick() end, { every = 90 })
end

return S
