require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Builder/ALifeDevAccess"
require "ProjectALife/Builder/ALifeDevLimits"
require "ProjectALife/Builder/ALifeStampProtocol"
require "ProjectALife/Builder/ALifeBuildFormat"
require "ProjectALife/Builder/ALifeBuildALife"
require "ProjectALife/Builder/ALifeStampPlan"
require "ProjectALife/Builder/ALifeStampWorld"

ProjectALife = ProjectALife or {}

local Server = {
    budgetMs = 8,
    progressMs = 300,
    journalName = "ProjectALifeBuilderStamps",
    tag = "[ALIFE-STAMP] ",
    blueprints = {},
    blueprintOrder = {},
    maxStoredRows = 120000,
    uploads = {},
    buckets = {},
    denied = {},
    deniedLogMs = 10000,
    queue = {},
    maxQueue = 4,
    active = nil,
    nextJob = 1,
    capacity = 90,
    perSecond = 40,
    memory = nil,
    maxInfoLines = 600,
    maxInfoProps = 4000,
    world = nil,
    sink = nil,
    handlers = {},
}
ProjectALife.BuilderStampServer = Server

function Server.theWorld()
    return Server.world or ProjectALife.BuilderWorld
end

function Server.who(player)
    if player ~= nil and type(player.getUsername) == "function" then
        local ok, name = pcall(player.getUsername, player)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return tostring(player)
end

function Server.log(text)
    print(Server.tag .. text)
end

function Server.send(player, name, body)
    if Server.sink ~= nil then
        pcall(Server.sink, name, body)
        return true
    end
    if type(sendServerCommand) ~= "function" or player == nil then return false end
    return pcall(sendServerCommand, player, ProjectALife.BuilderProtocol.module, name, body)
end

function Server.take(player)
    local who = Server.who(player)
    local now = Server.theWorld().now()
    local bucket = Server.buckets[who]
    if bucket == nil then
        bucket = { tokens = Server.capacity, at = now }
        Server.buckets[who] = bucket
    end
    local gained = math.max(0, now - bucket.at) / 1000 * Server.perSecond
    bucket.tokens = math.min(Server.capacity, bucket.tokens + gained)
    bucket.at = now
    if bucket.tokens < 1 then return false end
    bucket.tokens = bucket.tokens - 1
    return true
end

function Server.noteDenied(player, command)
    local who = Server.who(player)
    local now = Server.theWorld().now()
    local at = Server.denied[who]
    if at ~= nil and now - at < Server.deniedLogMs then return end
    Server.denied[who] = now
    Server.log("refused " .. command .. " from " .. who .. ": no access")
end

function Server.handle(player, command, args, reply)
    reply = reply or Server.send
    local Access, Protocol = ProjectALife.BuilderAccess, ProjectALife.BuilderProtocol
    if player == nil or type(command) ~= "string" then return false, "no_player" end
    if not Access.allowed(player, "tools_stamp") then
        Access.deny(player, command, reply)
        Server.noteDenied(player, command)
        return false, "not_allowed"
    end
    if Protocol.commands[command] ~= true or Server.handlers[command] == nil then return false, "unknown_command" end
    if args ~= nil and type(args) ~= "table" then
        reply(player, command .. "Result", { ok = false, reason = "bad_payload" })
        return false, "bad_payload"
    end
    if not Server.take(player) then
        reply(player, command .. "Result", { ok = false, reason = "rate_limited" })
        return false, "rate_limited"
    end
    local ok, err = pcall(Server.handlers[command], player, args or {}, reply)
    if not ok then
        Server.log(command .. " from " .. Server.who(player) .. " failed: " .. tostring(err))
        reply(player, command .. "Result", { ok = false, reason = "server_error" })
        return false, "server_error"
    end
    return true
end

function Server.onCommand(module, command, player, args)
    if module ~= ProjectALife.BuilderProtocol.module then return end
    Server.handle(player, command, args)
end

function Server.rowsStored()
    local total = 0
    for _, entry in pairs(Server.blueprints) do total = total + #entry.bp.rows end
    return total
end

function Server.store(key, bp, who)
    local L = ProjectALife.BuilderLimits
    if Server.blueprints[key] ~= nil then return end
    Server.blueprints[key] = { bp = bp, by = who }
    Server.blueprintOrder[#Server.blueprintOrder + 1] = key
    while #Server.blueprintOrder > 1 and (#Server.blueprintOrder > L.maxBlueprints
            or Server.rowsStored() > Server.maxStoredRows) do
        local old = table.remove(Server.blueprintOrder, 1)
        Server.blueprints[old] = nil
    end
end

function Server.blueprintFor(args)
    local key = ProjectALife.BuilderProtocol.key(args.key)
    if key == nil then return nil, "bad_key" end
    local entry = Server.blueprints[key]
    if entry == nil then return nil, "unknown_blueprint" end
    return entry.bp, key
end

function Server.handlers.stampHave(player, args, reply)
    local key = ProjectALife.BuilderProtocol.key(args.key)
    if key == nil then
        reply(player, "stampHaveResult", { ok = false, reason = "bad_key" })
        return
    end
    reply(player, "stampHaveResult", { ok = true, key = key, have = Server.blueprints[key] ~= nil })
end

function Server.uploadFailed(player, reply, who, reason, errors)
    Server.uploads[who] = nil
    local body = { ok = false, reason = reason }
    if errors ~= nil then
        body.errors = {}
        for index = 1, math.min(3, #errors) do body.errors[index] = errors[index] end
    end
    reply(player, "stampUploadResult", body)
end

function Server.handlers.stampUpload(player, args, reply)
    local L, Protocol = ProjectALife.BuilderLimits, ProjectALife.BuilderProtocol
    local who = Server.who(player)
    local chunk, why = Protocol.chunk(args)
    if chunk == nil then return Server.uploadFailed(player, reply, who, why) end
    local Format = ProjectALife.BuilderFormat
    local up = Server.uploads[who]
    if chunk.seq == 1 then
        up = { parser = Format.newParser(true), bytes = 0, seq = 0, count = 0 }
        Server.uploads[who] = up
    end
    if up == nil or chunk.seq ~= up.seq + 1 then return Server.uploadFailed(player, reply, who, "bad_sequence") end
    if up.bytes + chunk.bytes > L.maxBytes or up.count + #chunk.lines > L.maxLines then
        return Server.uploadFailed(player, reply, who, "too_big")
    end
    for index = 1, #chunk.lines do Format.feed(up.parser, chunk.lines[index]) end
    up.bytes, up.seq, up.count = up.bytes + chunk.bytes, chunk.seq, up.count + #chunk.lines
    if up.parser.state == "failed" then
        local _, errors = Format.finish(up.parser)
        return Server.uploadFailed(player, reply, who, "bad_blueprint", errors)
    end
    if not chunk.last then return end
    Server.uploads[who] = nil
    local bp, errors, key = Format.finish(up.parser)
    if bp == nil then return Server.uploadFailed(player, reply, who, "bad_blueprint", errors) end
    local problem = ProjectALife.BuilderPlan.limits(bp, { z = 0, dz = 0 })
    if problem ~= nil then return Server.uploadFailed(player, reply, who, "limits", { problem }) end
    Server.store(key, bp, who)
    Server.log("blueprint " .. tostring(bp.id) .. " (" .. key .. ") from " .. who .. ": " .. Format.int(#bp.rows) .. " rows")
    reply(player, "stampUploadResult", { ok = true, key = key, rows = #bp.rows, label = tostring(bp.label or bp.id),
        w = bp.w, h = bp.h, floors = bp.floors })
end

function Server.enqueue(job)
    if #Server.queue >= Server.maxQueue then return false end
    job.id = Server.nextJob
    Server.nextJob = Server.nextJob + 1
    job.queuedAt = Server.theWorld().now()
    Server.queue[#Server.queue + 1] = job
    return true
end

function Server.planJob(kind, player, args, reply)
    local opts, why = ProjectALife.BuilderProtocol.target(args)
    if opts == nil then
        reply(player, kind .. "Result", { ok = false, reason = why })
        return
    end
    local bp, key = Server.blueprintFor(args)
    if bp == nil then
        reply(player, kind .. "Result", { ok = false, reason = key })
        return
    end
    local job = { kind = kind, player = player, who = Server.who(player), reply = reply, opts = opts, bp = bp, key = key }
    if not Server.enqueue(job) then
        reply(player, kind .. "Result", { ok = false, reason = "busy" })
        return
    end
    reply(player, kind .. "Result", { ok = true, queued = true, job = job.id })
end

function Server.handlers.stampPreview(player, args, reply)
    Server.planJob("stampPreview", player, args, reply)
end

function Server.handlers.stampPlace(player, args, reply)
    Server.planJob("stampPlace", player, args, reply)
end

function Server.handlers.stampCancel(player, args, reply)
    local who = Server.who(player)
    local stopped = 0
    if Server.active ~= nil and Server.active.who == who then
        Server.active.cancelled = true
        stopped = stopped + 1
    end
    for index = #Server.queue, 1, -1 do
        if Server.queue[index].who == who then
            table.remove(Server.queue, index)
            stopped = stopped + 1
        end
    end
    reply(player, "stampCancelResult", { ok = true, stopped = stopped })
end

function Server.journal()
    if type(ModData) ~= "table" or type(ModData.getOrCreate) ~= "function" then
        Server.memory = Server.memory or { stamps = {}, nextId = 1 }
        return Server.memory
    end
    local data = ModData.getOrCreate(Server.journalName)
    if data.stamps == nil then data.stamps = {} end
    if data.nextId == nil then data.nextId = 1 end
    return data
end

function Server.trimJournal(data)
    local L = ProjectALife.BuilderLimits
    local function total()
        local count = 0
        for index = 1, #data.stamps do count = count + #data.stamps[index].entries end
        return count
    end
    while #data.stamps > 1 and (#data.stamps > L.journalStamps or total() > L.journalEntries) do
        local old = table.remove(data.stamps, 1)
        Server.log("dropped the undo journal of stamp " .. tostring(old.id) .. " to stay under the cap")
    end
end

function Server.findStamp(data, id)
    for index = #data.stamps, 1, -1 do
        local stamp = data.stamps[index]
        if id == nil or stamp.id == id then return stamp, index end
    end
    return nil
end

function Server.handlers.stampUndo(player, args, reply)
    local id = nil
    if args.stamp ~= nil then
        id = ProjectALife.BuilderProtocol.int(args.stamp, 1, 2000000000)
        if id == nil then
            reply(player, "stampUndoResult", { ok = false, reason = "bad_stamp" })
            return
        end
    end
    local data = Server.journal()
    local stamp = Server.findStamp(data, id)
    if stamp == nil then
        reply(player, "stampUndoResult", { ok = false, reason = "no_stamp" })
        return
    end
    local job = { kind = "undo", player = player, who = Server.who(player), reply = reply, stampId = stamp.id }
    if not Server.enqueue(job) then
        reply(player, "stampUndoResult", { ok = false, reason = "busy" })
        return
    end
    reply(player, "stampUndoResult", { ok = true, queued = true, job = job.id, stamp = stamp.id })
end

function Server.handlers.stampList(player, args, reply)
    local data = Server.journal()
    local list = {}
    for index = #data.stamps, 1, -1 do
        local stamp = data.stamps[index]
        if #list < 20 then
            list[#list + 1] = { id = stamp.id, by = stamp.by, label = stamp.label, entries = #stamp.entries,
                x = stamp.x, y = stamp.y, z = stamp.z, rot = stamp.rot, at = stamp.at }
        end
    end
    reply(player, "stampListResult", { ok = true, stamps = list })
end

function Server.handlers.alifeInfo(player, args, reply)
    local region, why = ProjectALife.BuilderProtocol.region(args)
    if region == nil then
        reply(player, "alifeInfoResult", { ok = false, reason = why })
        return
    end
    local lines, props, notes = ProjectALife.BuilderALife.collect(region, Server.maxInfoLines, Server.maxInfoProps)
    reply(player, "alifeInfoResult", { ok = true, lines = lines, props = props, notes = notes })
end

function Server.nextQueued()
    if #Server.queue == 0 then return nil end
    return table.remove(Server.queue, 1)
end

function Server.progress(job, fraction, stage)
    local world = Server.theWorld()
    local now = world.now()
    if job.lastProgress ~= nil and now - job.lastProgress < Server.progressMs then return end
    job.lastProgress = now
    job.reply(job.player, "stampProgress", { job = job.id, kind = job.kind, stage = stage,
        fraction = math.floor(fraction * 1000) / 1000 })
end

function Server.begin(job)
    local world = Server.theWorld()
    job.startedAt = world.now()
    if job.kind == "undo" then
        local data = Server.journal()
        local stamp = Server.findStamp(data, job.stampId)
        if stamp == nil then
            job.reply(job.player, "stampDone", { ok = false, kind = "undo", reason = "no_stamp" })
            return false
        end
        local entries = {}
        for index = 1, #stamp.entries do entries[index] = stamp.entries[index] end
        job.stamp = stamp
        job.undo = ProjectALife.BuilderPlan.beginUndo(world, entries)
        job.stage = "undo"
        Server.log("undo of stamp " .. tostring(stamp.id) .. " started by " .. job.who .. ": " .. ProjectALife.BuilderFormat.int(#entries) .. " entries")
        return true
    end
    job.ctx = ProjectALife.BuilderPlan.begin(job.bp, job.opts, world)
    job.stage = "plan"
    if job.kind == "stampPlace" then
        Server.log("stamp " .. tostring(job.bp.id) .. " started by " .. job.who .. " at " .. ProjectALife.BuilderFormat.xyz(job.opts.x, job.opts.y, job.opts.z)
            .. " rot=" .. ProjectALife.BuilderFormat.int(job.opts.rot) .. " dz=" .. ProjectALife.BuilderFormat.int(job.opts.dz)
            .. " replace=" .. tostring(job.opts.replace))
    end
    return true
end

function Server.finishPreview(job)
    local Plan = ProjectALife.BuilderPlan
    local summary = Plan.summary(job.ctx)
    summary.key = job.key
    summary.ok = true
    summary.job = job.id
    summary.label = tostring(job.bp.label or job.bp.id)
    job.reply(job.player, "stampPreviewDone", summary)
end

function Server.afterPlan(job)
    local Plan = ProjectALife.BuilderPlan
    local L = ProjectALife.BuilderLimits
    local summary = Plan.summary(job.ctx)
    local needed = summary.place + summary.removes + summary.cleared
    if not summary.canPlace or needed > L.journalEntries then
        summary.ok = false
        summary.kind = "place"
        summary.job = job.id
        if needed > L.journalEntries then summary.blocker = "journal" end
        job.reply(job.player, "stampDone", summary)
        Server.log("stamp refused for " .. job.who .. ": " .. tostring(summary.blocker or summary.failure))
        return false
    end
    job.apply = Plan.beginApply(job.ctx)
    job.stage = "apply"
    return true
end

function Server.saveStamp(job)
    local data = Server.journal()
    local id = data.nextId
    data.nextId = id + 1
    local entries = {}
    for index = 1, #job.apply.journal do entries[index] = job.apply.journal[index] end
    local record = {
        id = id, by = job.who, label = tostring(job.bp.label or job.bp.id), key = job.key, entries = entries,
        x = job.opts.x, y = job.opts.y, z = job.opts.z, rot = job.opts.rot, dz = job.opts.dz,
        at = type(getTimestamp) == "function" and getTimestamp() or 0,
    }
    data.stamps[#data.stamps + 1] = record
    Server.trimJournal(data)
    return id
end

function Server.finishPlace(job)
    local a = job.apply
    local world = Server.theWorld()
    local ms = math.max(0, world.now() - job.startedAt)
    local id = nil
    if #a.journal > 0 then id = Server.saveStamp(job) end
    local body = {
        ok = true, kind = "place", job = job.id, stamp = id, added = a.added, removed = a.removed, cleared = a.cleared,
        same = a.same, skipped = a.skipped, failed = a.failed, lost = a.lost, errors = a.errors, ms = ms,
        cancelled = job.cancelled == true,
    }
    job.reply(job.player, "stampDone", body)
    Server.log("placed stamp " .. tostring(id) .. " by=" .. job.who .. " bp=" .. tostring(job.bp.id) .. " at="
        .. ProjectALife.BuilderFormat.xyz(job.opts.x, job.opts.y, job.opts.z) .. " rot=" .. ProjectALife.BuilderFormat.int(job.opts.rot)
        .. " added=" .. ProjectALife.BuilderFormat.int(a.added) .. " removed=" .. ProjectALife.BuilderFormat.int(a.removed)
        .. " cleared=" .. ProjectALife.BuilderFormat.int(a.cleared) .. " same=" .. ProjectALife.BuilderFormat.int(a.same)
        .. " skipped=" .. ProjectALife.BuilderFormat.int(a.skipped) .. " failed=" .. ProjectALife.BuilderFormat.int(a.failed)
        .. " lost=" .. ProjectALife.BuilderFormat.int(a.lost) .. " ms=" .. ProjectALife.BuilderFormat.int(ms))
end

function Server.finishUndo(job)
    local u = job.undo
    local data = Server.journal()
    local stamp, index = Server.findStamp(data, job.stampId)
    local left = #u.pending
    if stamp ~= nil then
        if left == 0 then
            table.remove(data.stamps, index)
        else
            local rest = {}
            for at = left, 1, -1 do rest[#rest + 1] = u.pending[at] end
            stamp.entries = rest
        end
    end
    local ms = math.max(0, Server.theWorld().now() - job.startedAt)
    job.reply(job.player, "stampDone", { ok = true, kind = "undo", job = job.id, stamp = job.stampId, undone = u.undone,
        missing = u.missing, failed = u.failed, pending = left, bad = u.bad, errors = u.errors, ms = ms })
    Server.log("undo of stamp " .. tostring(job.stampId) .. " by " .. job.who .. ": undone=" .. ProjectALife.BuilderFormat.int(u.undone)
        .. " missing=" .. ProjectALife.BuilderFormat.int(u.missing) .. " failed=" .. ProjectALife.BuilderFormat.int(u.failed)
        .. " pending=" .. ProjectALife.BuilderFormat.int(left) .. " ms=" .. ProjectALife.BuilderFormat.int(ms))
end

function Server.advance(job)
    local Plan = ProjectALife.BuilderPlan
    local budget = Server.budgetMs
    if job.stage == "plan" then
        local done = Plan.step(job.ctx, budget)
        Server.progress(job, Plan.progress(job.ctx) * 0.5, "plan")
        if not done then return false end
        if job.kind == "stampPreview" then
            Server.finishPreview(job)
            return true
        end
        if not Server.afterPlan(job) then return true end
        return false
    end
    if job.stage == "apply" then
        if job.cancelled then
            job.apply.finished = true
        else
            Plan.stepApply(job.apply, budget)
        end
        Server.progress(job, 0.5 + Plan.applyProgress(job.apply) * 0.5, "place")
        if not job.apply.finished then return false end
        Server.finishPlace(job)
        return true
    end
    if job.stage == "undo" then
        if job.cancelled then
            job.undo.finished = true
        else
            Plan.stepUndo(job.undo, budget)
        end
        Server.progress(job, Plan.undoProgress(job.undo), "undo")
        if not job.undo.finished then return false end
        Server.finishUndo(job)
        return true
    end
    return true
end

function Server.crash(job, err)
    Server.log("job " .. tostring(job.id) .. " (" .. tostring(job.kind) .. ") crashed: " .. tostring(err))
    pcall(job.reply, job.player, "stampDone", { ok = false, kind = job.kind, reason = "server_error" })
end

function Server.tick()
    local job = Server.active
    if job == nil then
        job = Server.nextQueued()
        if job == nil then return end
        local ok, started = pcall(Server.begin, job)
        if not ok then
            Server.crash(job, started)
            return
        end
        if not started then return end
        Server.active = job
    end
    if job.cancelled and job.stage == "plan" then
        Server.active = nil
        pcall(job.reply, job.player, "stampDone", { ok = false, kind = job.kind, reason = "cancelled" })
        return
    end
    local ok, finished = pcall(Server.advance, job)
    if not ok then
        Server.active = nil
        Server.crash(job, finished)
        return
    end
    if finished then Server.active = nil end
end

function Server.install()
    if Server.installed then return end
    if type(isClient) == "function" and isClient() == true then return end
    Server.installed = true
    if Events == nil then return end
    if Events.OnClientCommand ~= nil then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:Server.onCommand", Server.onCommand) or Server.onCommand) end
    if Events.OnTick ~= nil then Events.OnTick.Add(Server.tick) end
end

Server.install()

return Server
