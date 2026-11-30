require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Missions/ALifeTaskBoardData"
require "ProjectALife/Missions/ALifeTaskBoard"
require "ProjectALife/Missions/ALifeMissionService"
require "ProjectALife/Talk/ALifeFactionTalkServer"
require "ProjectALife/Talk/ALifeTreeServer"

ProjectALife = ProjectALife or {}

local GW = { last = {}, sentAt = {}, lastTickMs = 0, adapters = {},
    metrics = { sends = 0, rows = 0, failed = 0, abandoned = 0, flags = 0, quietGone = 0 } }
ProjectALife.TaskGiverWatch = GW

GW.settings = { everyMs = 3000, keepaliveMs = 30000, moveTiles = 3, recent = 4 }
GW.flags = { expired = "never_came_back", abandoned = "gave_up_job" }

function GW.on()
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Quests")) then return false end
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("dlgtrees_tasks") == true
end

function GW.now()
    if type(GW.adapters.now) == "function" then return GW.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function GW.world() return ProjectALife.TaskBoard.world end

function GW.hours() return GW.world().hours() end

function GW.limits() return ProjectALife.TaskBoardData.limits end


function GW.treeRow(key)
    local server = ProjectALife.TreeServer
    return server ~= nil and server.playerRow(key) or nil
end

function GW.alive(record)
    return type(record) == "table" and record.lifecycle ~= "dead"
end

function GW.remember(record, key, flag)
    local server = ProjectALife.TreeServer
    if server == nil or not GW.alive(record) or key == nil then return false end
    server.writeNpc(record, key, function(row) row.f[flag] = true end)
    GW.metrics.flags = GW.metrics.flags + 1
    return true
end

function GW.note(row, task, state, text)
    row.recent = type(row.recent) == "table" and row.recent or {}
    row.seq = (tonumber(row.seq) or 0) + 1
    row.recent[#row.recent + 1] = { n = row.seq, title = task.title, who = task.giverName, state = state, text = text }
    while #row.recent > GW.settings.recent do table.remove(row.recent, 1) end
end

function GW.treeFail(player, uid, why)
    local key = ProjectALife.Speech.playerKey(player)
    local row = key ~= nil and GW.treeRow(key) or nil
    local task = row ~= nil and row.tasks[tostring(uid)] or nil
    if type(task) ~= "table" then return false end
    row.tasks[tostring(uid)] = nil
    GW.dropKeep(task, player)
    local owner = ProjectALife.TreeServer
    if owner ~= nil and type(owner.dropMark) == "function" then owner.dropMark(player, task) end
    local orders = ProjectALife.TalkOrders
    if task.kind == "escort" and orders ~= nil and type(orders.endEscort) == "function" then orders.endEscort(tostring(uid), key) end
    local W = GW.world()
    local record = W.record(task.giver)
    local text
    if not GW.alive(record) then
        GW.metrics.quietGone = GW.metrics.quietGone + 1
        text = "The one who asked is gone"
    else
        local cost = why == "abandoned" and GW.limits().failRepAbandon or GW.limits().failRepExpired
        W.bump(record, player, -cost, "You let the job slip")
        W.deed("party_fail", record, player)
        GW.remember(record, key, GW.flags[why] or GW.flags.expired)
        text = why == "abandoned" and "You gave the job up" or "You missed the window"
    end
    GW.note(row, task, "failed", text)
    if why == "abandoned" then GW.metrics.abandoned = GW.metrics.abandoned + 1 else GW.metrics.failed = GW.metrics.failed + 1 end
    ProjectALife.TreeServer.dirty()
    ProjectALife.TreeServer.cache = {}
    W.sync(player)
    return true
end

-- quest_giver_keep: a giver with a live job for a player is spared by the dormant TTL (Population.ttlSpared, wrapped once)
function GW.dropKeep(task, player)
    local world = GW.world()
    if type(task) ~= "table" or world == nil or type(world.dropGiver) ~= "function" then return false end
    return world.dropGiver(task.giver, player)
end

function GW.keepSpares(actor)
    local world = GW.world()
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if memory == nil or world == nil or type(world.kept) ~= "function" or not world.kept(memory) then return false end
    GW.metrics.ttlKept = (GW.metrics.ttlKept or 0) + 1
    return true
end

function GW.keepHook()
    local population = ProjectALife.Population
    if population == nil or type(population.ttlSpared) ~= "function" then return false end
    local spared = population.ttlSpared
    population.ttlSpared = function(actor)
        if GW.keepSpares(actor) then return true end
        return spared(actor)
    end
    GW.keepHooked = true
    return true
end

function GW.labelsOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("uitext_task_labels") == true
end

function GW.leftText(untilHours)
    local left = math.max(0, (tonumber(untilHours) or 0) - GW.hours())
    local board = ProjectALife.TaskBoard
    if GW.labelsOn() and board ~= nil and type(board.expiryText) == "function" then return board.expiryText(left) end
    return "Expires in about " .. tostring(math.max(1, math.ceil(left))) .. " hours"
end

function GW.logText(task)
    if task.state == "done" and GW.labelsOn() then return "Report back to " .. tostring(task.giverName or "the one who asked") end
    return GW.leftText(task.expires)
end

function GW.treeView(uid, task)
    local done = task.state == "done"
    local stages = {
        { text = tostring(task.title), detail = ProjectALife.TreeTasks.describe(task), done = done, current = not done },
        { text = "Report back", detail = "Talk to " .. tostring(task.giverName or "the one who asked"), done = false, current = done },
    }
    local target = nil
    if done then
        local x, y, kind = GW.donePos(task)
        if x ~= nil then target = { x = x, y = y, kind = kind } end
    elseif task.x ~= nil then
        target = { x = task.x, y = task.y }
    end
    return { id = "dt_" .. tostring(uid), title = tostring(task.title), summary = "For " .. tostring(task.giverName or "someone you met"),
        state = "active", stage = done and 2 or 1, stages = stages, target = target, log = { GW.logText(task) }, tree = true, quit = true }
end

function GW.decorate(player, out)
    if not GW.on() or type(out) ~= "table" or type(out.missions) ~= "table" then return end
    local key = ProjectALife.Speech.playerKey(player)
    local row = key ~= nil and GW.treeRow(key) or nil
    if row == nil then return end
    for uid, task in pairs(row.tasks) do
        if type(task) == "table" and (task.state == "active" or task.state == "done") then
            local view = GW.treeView(uid, task)
            if task.state == "done" and GW.backOn() then view.who = task.giverName end
            out.missions[view.id] = view
        end
    end
    for _, item in ipairs(type(row.recent) == "table" and row.recent or {}) do
        local id = "dt_r" .. tostring(item.n)
        out.missions[id] = { id = id, title = tostring(item.title), summary = "For " .. tostring(item.who or "someone you met"),
            state = item.state, stage = 1, stages = {}, log = { item.text }, tree = true }
    end
    local board = out.missions
    for id, mission in pairs(board) do
        if string.sub(id, 1, 3) == "tb_" and mission.state == "active" and mission.board == true then mission.quit = true end
    end
end

function GW.digest(player)
    if not GW.on() then return "" end
    local key = ProjectALife.Speech.playerKey(player)
    local row = key ~= nil and GW.treeRow(key) or nil
    if row == nil then return "" end
    local text = "|dt" .. tostring(row.seq or 0)
    local hours = math.floor(GW.hours())
    for uid, task in pairs(row.tasks) do
        if type(task) == "table" then text = text .. ":" .. tostring(uid) .. tostring(task.state) .. tostring(task.kills or 0) .. tostring(hours) end
    end
    return text
end


function GW.abandon(player, id)
    if type(id) ~= "string" or #id > 200 then return false end
    if string.sub(id, 1, 3) == "dt_" then return GW.treeFail(player, string.sub(id, 4), "abandoned") end
    if string.sub(id, 1, 3) ~= "tb_" then return false end
    local board = ProjectALife.TaskBoard
    local entry = board.peek(player)
    local job = entry ~= nil and entry.job or nil
    if type(job) ~= "table" or "tb_" .. tostring(job.id) ~= id then return false end
    return board.fail(player, entry, job, "abandoned") == true
end

function GW.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "taskAbandon" or player == nil or not GW.on() or not ProjectALife.TreeServer.authority() then return end
    local key = ProjectALife.Speech.playerKey(player)
    local now = GW.now()
    if key == nil or now - (GW.sentAt["q" .. key] or -math.huge) < 1000 then return end
    GW.sentAt["q" .. key] = now
    GW.abandon(player, type(args) == "table" and args.id or nil)
end


function GW.position(uid)
    local talk = ProjectALife.Talk
    local shell = talk ~= nil and type(talk.shellFor) == "function" and talk.shellFor(uid) or nil
    if shell ~= nil and type(shell.getX) == "function" then return math.floor(shell:getX()), math.floor(shell:getY()), false end
    local record = GW.world().record(uid)
    if not GW.alive(record) then return nil end
    local at = type(record.worldPosition) == "table" and record.worldPosition or nil
    if at == nil or tonumber(at.x) == nil then return nil end
    return math.floor(tonumber(at.x)), math.floor(tonumber(at.y)), true
end

function GW.backOn()
    local server = ProjectALife.TreeServer
    return server ~= nil and type(server.backOn) == "function" and server.backOn() == true
end

function GW.donePos(task)
    if GW.backOn() and type(ProjectALife.TreeServer.giverSpot) == "function" then return ProjectALife.TreeServer.giverSpot(task) end
    local x, y = GW.position(task.giver)
    return x, y, nil
end

function GW.rowPos(giver)
    local task = giver.task
    if type(task) == "table" and task.state == "done" and GW.backOn() then
        local x, y, kind = GW.donePos(task)
        return x, y, kind ~= "live"
    end
    return GW.position(giver.uid)
end

function GW.rowName(giver)
    if GW.backOn() and type(giver.task) == "table" and giver.task.giverName ~= nil then return tostring(giver.task.giverName) end
    return "Task giver"
end

function GW.giversFor(player)
    local out = {}
    local key = ProjectALife.Speech.playerKey(player)
    local board = ProjectALife.TaskBoard
    local entry = board ~= nil and board.peek(player) or nil
    local job = entry ~= nil and entry.job or nil
    if type(job) == "table" and job.giver ~= nil and job.auto ~= true then
        local def = ProjectALife.TaskBoardData.byId[job.id]
        out[#out + 1] = { uid = tostring(job.giver), title = def ~= nil and def.title or "Task" }
    end
    local row = key ~= nil and GW.treeRow(key) or nil
    for uid, task in pairs(row ~= nil and row.tasks or {}) do
        if type(task) == "table" and (task.state == "active" or task.state == "done") then out[#out + 1] = { uid = tostring(uid), title = tostring(task.title), task = task } end
    end
    local rows = {}
    for _, giver in ipairs(out) do
        local x, y, stale = GW.rowPos(giver)
        if x ~= nil then
            local record = GW.world().record(giver.uid)
            local names = ProjectALife.Names
            local name = names ~= nil and type(names.of) == "function" and names.of(record) or nil
            rows[#rows + 1] = { uid = giver.uid, x = x, y = y, stale = stale == true, name = name or GW.rowName(giver), title = giver.title }
        end
    end
    table.sort(rows, function(a, b) return a.uid < b.uid end)
    return rows
end

function GW.changed(before, rows)
    if before == nil or #before ~= #rows then return true end
    for index, row in ipairs(rows) do
        local old = before[index]
        if old.uid ~= row.uid or old.stale ~= row.stale or old.title ~= row.title
                or math.abs(old.x - row.x) > GW.settings.moveTiles or math.abs(old.y - row.y) > GW.settings.moveTiles then return true end
    end
    return false
end

function GW.send(player, payload)
    if type(GW.adapters.send) == "function" then return GW.adapters.send(player, payload) end
    if type(isServer) == "function" and isServer() then
        if type(sendServerCommand) == "function" then sendServerCommand(player, "ProjectALife", "taskGiverMap", payload) end
        return true
    end
    local client = ProjectALife.UI2GiverMap
    if client ~= nil and type(client.receive) == "function" then client.receive("ProjectALife", "taskGiverMap", payload) end
    return true
end

function GW.push(player, now)
    local key = ProjectALife.Speech.playerKey(player)
    if key == nil then return false end
    local rows = GW.giversFor(player)
    local before = GW.last[key]
    local stale = now - (GW.sentAt[key] or -math.huge) >= GW.settings.keepaliveMs
    if not GW.changed(before, rows) and not (stale and #rows > 0) then return false end
    if before == nil and #rows == 0 then GW.last[key] = rows; return false end
    GW.last[key], GW.sentAt[key] = rows, now
    GW.metrics.sends = GW.metrics.sends + 1
    GW.metrics.rows = #rows
    return GW.send(player, { rows = rows })
end

function GW.tick()
    if GW.keepHooked ~= true then GW.keepHook() end
    if not GW.on() or not ProjectALife.TreeServer.authority() then return 0 end
    local now = GW.now()
    if now - GW.lastTickMs < GW.settings.everyMs and now >= GW.lastTickMs then return 0 end
    GW.lastTickMs = now
    local sent = 0
    for _, player in ipairs(GW.world().players()) do
        if GW.push(player, now) then sent = sent + 1 end
    end
    return sent
end

function GW.install()
    if GW.installed == true then return end
    GW.installed = true
    local board = ProjectALife.TaskBoard
    local boardFail = board.fail
    board.fail = function(player, entry, job, why, quiet)
        local record = type(job) == "table" and job.giver ~= nil and GW.world().record(job.giver) or nil
        local done = boardFail(player, entry, job, why, quiet)
        if done == true and GW.on() and (why == "expired" or why == "abandoned") and type(job) == "table" and job.auto ~= true then
            GW.remember(record, ProjectALife.Speech.playerKey(player), GW.flags[why])
        end
        return done
    end
    local boardDecorate = board.decorate
    board.decorate = function(player, out)
        local done = boardDecorate(player, out)
        GW.decorate(player, out)
        return done
    end
    local boardDigest = board.digest
    board.digest = function(player)
        return tostring(boardDigest(player) or "") .. GW.digest(player)
    end
    local server = ProjectALife.TreeServer
    server.failTask = function(player, uid) return GW.treeFail(player, uid, "expired") end
    if type(Events) == "table" then
        if Events.OnClientCommand ~= nil then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:GW.onClientCommand", GW.onClientCommand) or GW.onClientCommand) end
        if Events.OnTick ~= nil then Events.OnTick.Add(GW.tick) end
    end
end

GW.install()

return GW
