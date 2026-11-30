require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/Missions/ALifeTaskTalk"

ProjectALife = ProjectALife or {}

local M = { set = {}, count = 0, shells = {}, scannedAt = -1e9, seq = 0, range = 30, refreshMs = 750, lift = 58, size = 14,
    metrics = { received = 0, scans = 0, drawn = 0 } }
ProjectALife.TaskMarker = M

M.range = ProjectALife.TaskTalk.data.markerRange
M.refreshMs = ProjectALife.TaskTalk.data.markerRefreshMs

function M.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("talk2_marker") == true
end

function M.receive(payload)
    if type(payload) ~= "table" or type(payload.uids) ~= "table" then return false end
    if tonumber(payload.seq) ~= nil and tonumber(payload.seq) < M.seq then return false end
    M.seq = tonumber(payload.seq) or M.seq
    local set, count = {}, 0
    for _, uid in ipairs(payload.uids) do
        set[tostring(uid)] = true
        count = count + 1
    end
    M.set, M.count, M.shells, M.scannedAt = set, count, {}, -1e9
    M.metrics.received = M.metrics.received + 1
    return true
end

function M.onServerCommand(module, command, args)
    if module == "ProjectALife" and command == "taskGivers" then M.receive(args) end
end

function M.shouldShow(info)
    if info.alive ~= true or info.enabled ~= true then return false end
    if info.flagged ~= true and info.listed ~= true then return false end
    if info.talking == true then return false end
    return info.distance ~= nil and info.distance <= M.range
end

function M.uidOf(data)
    local uid = data.ProjectALifeUID
    if uid == nil then return nil end
    return tostring(uid)
end

function M.scan(player, now)
    M.scannedAt = now
    M.metrics.scans = M.metrics.scans + 1
    local shells = {}
    local cell = type(getCell) == "function" and getCell() or nil
    local list = cell ~= nil and cell.getZombieList ~= nil and cell:getZombieList() or nil
    if list == nil then M.shells = shells; return end
    local px, py = player:getX(), player:getY()
    for index = 0, list:size() - 1 do
        local body = list:get(index)
        if body ~= nil and body:hasModData() then
            local dx, dy = body:getX() - px, body:getY() - py
            if dx * dx + dy * dy <= M.range * M.range then
                local data = body:getModData()
                local uid = M.uidOf(data)
                if data.ProjectALifeTaskGiver == true or (uid ~= nil and (M.set[uid] == true or M.mine()[uid] == true)) then
                    shells[#shells + 1] = { body = body, uid = uid, flagged = data.ProjectALifeTaskGiver == true }
                end
            end
        end
    end
    M.shells = shells
end

M.noMine, M.mineSrc, M.mineSet, M.mineN = {}, nil, {}, 0

function M.backOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("reportback_marker") == true
end

function M.mine()
    if not M.backOn() then return M.noMine end
    local missions = ProjectALife.UI2Missions
    local state = missions ~= nil and missions.state or nil
    if type(state) ~= "table" or type(state.missions) ~= "table" then return M.noMine end
    if M.mineSrc == state then return M.mineSet end
    local set, count = {}, 0
    for id, mission in pairs(state.missions) do
        local text = tostring(id)
        if type(mission) == "table" and mission.tree == true and mission.stage == 2 and mission.state == "active"
                and string.sub(text, 1, 3) == "dt_" then
            set[string.sub(text, 4)] = true
            count = count + 1
        end
    end
    M.mineSrc, M.mineSet, M.mineN = state, set, count
    return set
end

function M.mineCount()
    if M.mine() == M.noMine then return 0 end
    return M.mineN
end

function M.talkingUid()
    local talk = ProjectALife.UI2Talk
    local win = talk ~= nil and talk.active or nil
    return win ~= nil and win.uid or nil
end

function M.paint(layer, sw, sh, dt, now)
    if not M.on() or M.count + M.mineCount() == 0 then return end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil then return end
    local every = M.refreshMs
    local perf = ProjectALife.Perf
    if perf ~= nil and (perf.level or 0) > 0 then every = every * perf.shed("beat") end
    if now - M.scannedAt >= every or now < M.scannedAt then M.scan(player, now) end
    if #M.shells == 0 then return end
    local Hud, Kit, T = ProjectALife.UI2Hud, ProjectALife.UI2Kit, ProjectALife.UI2Theme
    local K = T.skin("missions")
    local talking = M.talkingUid()
    local px, py = player:getX(), player:getY()
    local pulse = Kit.pulse(1300)
    local size = M.size
    for _, row in ipairs(M.shells) do
        local body = row.body
        local dead = body:isDead()
        local dx, dy = body:getX() - px, body:getY() - py
        local show = M.shouldShow({ alive = not dead, enabled = true, flagged = row.flagged, listed = row.uid ~= nil and (M.set[row.uid] == true or M.mine()[row.uid] == true),
            talking = row.uid ~= nil and row.uid == talking, distance = math.sqrt(dx * dx + dy * dy) })
        if show then
            local x, y = Hud.project(body:getX(), body:getY(), body:getZ())
            if x ~= nil and x > 0 and y > 0 and x < sw and y < sh then
                local left, top = math.floor(x - size / 2), math.floor(y - M.lift - size * pulse * 0.3)
                local alpha = 0.7 + 0.3 * pulse
                Kit.rect(layer, left, top, size, size, K.black or { r = 0, g = 0, b = 0 }, 0.55)
                Kit.frame(layer, left, top, size, size, K.optSelect, alpha)
                Kit.text(layer, "!", left + math.floor(size / 2) - 2, top, K.optImportant, alpha, UIFont.Small)
                M.metrics.drawn = M.metrics.drawn + 1
            end
        end
    end
end

if type(Events) == "table" and Events.OnServerCommand ~= nil then
    Events.OnServerCommand.Add(ProjectALife.TalkUi.guarded(M.onServerCommand))
end

ProjectALife.UI2Hud.register("taskMarker", 14, M.paint)

return M
