require "ProjectALife/Missions/ALifeTaskDirector"
require "ProjectALife/Talk/ALifeTalkRowHook"

ProjectALife = ProjectALife or {}

local Director = ProjectALife.TaskDirector
local FT = ProjectALife.FactionTalk

local M = { set = {}, seen = nil, seq = 0, sentAt = 0, resendMs = 30000,
    metrics = { sends = 0, changes = 0, givers = 0, deliveredLocal = 0, deliveredRemote = 0 } }
ProjectALife.TaskMarkerServer = M

function M.on()
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Quests")) then return false end
    return FT.enabled("talk2_marker")
end

function M.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function M.list(set)
    local out = {}
    for uid in pairs(set) do out[#out + 1] = uid end
    table.sort(out)
    return out
end

function M.same(a, b)
    for uid in pairs(a) do if b[uid] ~= true then return false end end
    for uid in pairs(b) do if a[uid] ~= true then return false end end
    return true
end

function M.deliver(uids)
    M.seq = M.seq + 1
    local payload = { uids = uids, seq = M.seq }
    M.metrics.sends = M.metrics.sends + 1
    if type(isServer) == "function" and isServer() then
        local locator = ProjectALife.PlayerLocator
        if locator == nil or type(locator.list) ~= "function" or type(sendServerCommand) ~= "function" then return false end
        for _, player in ipairs(locator.list()) do
            sendServerCommand(player, "ProjectALife", "taskGivers", payload)
            M.metrics.deliveredRemote = M.metrics.deliveredRemote + 1
        end
        return true
    end
    local client = ProjectALife.TaskMarker
    if client ~= nil and type(client.receive) == "function" then
        client.receive(payload)
        M.metrics.deliveredLocal = M.metrics.deliveredLocal + 1
        return true
    end
    return false
end

function M.flush(now)
    local current = M.seen or {}
    local changed = not M.same(current, M.set)
    if not changed and now - M.sentAt < M.resendMs then return false end
    M.set = current
    M.sentAt = now
    if changed then M.metrics.changes = M.metrics.changes + 1 end
    local count = 0
    for _ in pairs(current) do count = count + 1 end
    M.metrics.givers = count
    if not changed and count == 0 then return false end
    return M.deliver(M.list(current))
end

local keepGiver = Director.keepGiver
function Director.keepGiver(record, shell, hours)
    local kept = keepGiver(record, shell, hours)
    if M.seen ~= nil and M.on() then
        local actors = ProjectALife.ActorRegistry
        local fresh = actors ~= nil and type(actors.read) == "function" and actors.read(record.uid) or nil
        if type(fresh) == "table" and type(fresh.memory) == "table" and fresh.memory.taskGiver ~= nil then M.seen[record.uid] = true end
    end
    return kept
end

local tick = Director.tick
function Director.tick(now)
    local before = Director.lastTickMs
    if M.on() then M.seen = {} end
    tick(now)
    local ran = Director.lastTickMs ~= before
    if ran and M.on() then M.flush(tonumber(now) or M.nowMs()) end
    M.seen = nil
end

return M
