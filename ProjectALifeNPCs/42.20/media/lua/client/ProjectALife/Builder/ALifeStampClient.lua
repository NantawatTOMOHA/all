require "ProjectALife/Builder/ALifeDevAccess"
require "ProjectALife/Builder/ALifeDevLimits"
require "ProjectALife/Builder/ALifeStampProtocol"
require "ProjectALife/Builder/ALifeBuildFormat"
require "ProjectALife/Builder/ALifeStampPlan"
require "ProjectALife/Builder/ALifeStampWorld"
require "ProjectALife/Builder/ALifeBuildNet"

ProjectALife = ProjectALife or {}

local Client = {
    pace = 2,
    budgetMs = 6,
    timeoutMs = 20000,
    ghostSquares = 300,
    reasons = {
        not_allowed = "The server says you may not use this tool.",
        rate_limited = "Too many requests. Wait a moment.",
        busy = "The server is busy with another stamp. Try again in a moment.",
        bad_key = "The blueprint id was refused.",
        bad_target = "The target square was refused.",
        bad_rotation = "The turn was refused.",
        bad_offset = "The floor offset was refused.",
        bad_payload = "The server could not read the request.",
        unknown_blueprint = "The server forgot the blueprint. It will be sent again.",
        too_big = "The blueprint is too big to send.",
        bad_blueprint = "The server could not read the blueprint.",
        limits = "The blueprint is over the size limits.",
        bad_sequence = "The upload got out of order. Try again.",
        server_error = "The server hit an error. See its console.",
        no_stamp = "There is no stamp to undo.",
        cancelled = "Cancelled.",
        no_server = "This game has no stamp server loaded.",
        no_player = "There is no player to send as.",
        journal = "Too many changes to keep an undo for. Use a smaller blueprint.",
        limits_blocker = "The blueprint is over the size limits.",
    },
}
ProjectALife.BuilderStampClient = Client

function Client.now()
    return ProjectALife.BuilderWorld.now()
end

function Client.new(playerNum)
    return {
        playerNum = playerNum or 0, rot = 0, dz = 0, replace = false, stems = {},
        message = { kind = "info", text = "" }, net = { phase = "idle" },
    }
end

function Client.say(s, kind, text)
    s.message = { kind = kind, text = text }
    if kind == "error" then print(ProjectALife.BuilderFormat.tag .. "warn " .. text) end
end

function Client.reason(code)
    return Client.reasons[tostring(code)] or tostring(code)
end

function Client.player(s)
    if type(getSpecificPlayer) ~= "function" then return nil end
    return getSpecificPlayer(s.playerNum)
end

function Client.allowed(s)
    return ProjectALife.BuilderAccess.allowed(Client.player(s), "tools_stamp")
end

function Client.opts(s)
    return { x = s.x, y = s.y, z = s.z, rot = s.rot, dz = s.dz, replace = s.replace == true }
end

function Client.signature(s)
    if s.key == nil or s.x == nil then return nil end
    return table.concat({ s.key, string.format("%d", s.x), string.format("%d", s.y), string.format("%d", s.z),
        string.format("%d", s.rot), string.format("%d", s.dz), tostring(s.replace == true) }, "|")
end

function Client.touch(s)
    s.plan, s.localSummary, s.ghost, s.server, s.done = nil, nil, nil, nil, nil
    s.progress = nil
end

function Client.refreshStems(s)
    s.stems = ProjectALife.BuilderFormat.indexList()
    return s.stems
end

function Client.setBlueprint(s, bp, stem, source, lines, key)
    s.bp, s.stem, s.source, s.lines = bp, stem, source, lines
    s.key = key or ProjectALife.BuilderFormat.checksum(lines)
    s.net = { phase = "idle" }
    Client.touch(s)
end

function Client.loadStem(s, stem, async)
    local Format = ProjectALife.BuilderFormat
    stem = Format.sanitize(stem)
    local loader, errors = Format.openLoader(stem)
    if loader == nil then
        Client.say(s, "error", "Could not load " .. stem .. ": " .. tostring(errors[1]))
        return false
    end
    s.loading = { loader = loader, stem = stem, source = "file" }
    Client.say(s, "info", "Loading " .. stem .. "...")
    if async then return true end
    return Client.finishLoad(s)
end

function Client.loadLines(s, lines, stem, async)
    s.loading = { parser = ProjectALife.BuilderFormat.newParser(), src = lines, cursor = 1, stem = stem, source = "capture" }
    Client.say(s, "info", "Reading the last capture...")
    if async then return true end
    return Client.finishLoad(s)
end

function Client.finishLoad(s)
    local stem = s.loading ~= nil and s.loading.stem or nil
    while s.loading ~= nil do Client.stepLoad(s, nil) end
    return s.bp ~= nil and s.stem == stem and s.message.kind ~= "error"
end

function Client.stepLoad(s, budgetMs)
    local Format = ProjectALife.BuilderFormat
    local l = s.loading
    if l == nil then return true end
    if l.loader ~= nil then
        if not Format.loadStep(l.loader, budgetMs, ProjectALife.BuilderWorld.now) then return false end
        Client.endLoad(s, l, l.loader.bp, l.loader.errors, l.loader.lines, l.loader.key)
        return true
    end
    local now = ProjectALife.BuilderWorld.now
    local deadline = nil
    if budgetMs ~= nil then deadline = now() + budgetMs end
    local count = 0
    while l.cursor <= #l.src do
        local state = Format.feed(l.parser, l.src[l.cursor])
        l.cursor = l.cursor + 1
        count = count + 1
        if state == "failed" then break end
        if deadline ~= nil and count % Format.loadCheck == 0 and now() >= deadline then return false end
    end
    local bp, errors, key = Format.finish(l.parser)
    Client.endLoad(s, l, bp, errors, l.src, key)
    return true
end

function Client.endLoad(s, l, bp, errors, lines, key)
    s.loading = nil
    if bp == nil then
        local what = l.source == "file" and ("Could not load " .. l.stem) or "The last capture could not be read"
        Client.say(s, "error", what .. ": " .. tostring(errors[1]))
        return
    end
    Client.setBlueprint(s, bp, l.stem, l.source, lines, key)
    if l.source == "file" then
        Client.say(s, "info", "Loaded " .. l.stem .. ". " .. Client.blueprintLine(s))
    else
        Client.say(s, "info", "Using the last capture. " .. Client.blueprintLine(s))
    end
end

function Client.blueprintLine(s)
    local Format = ProjectALife.BuilderFormat
    local bp = s.bp
    if bp == nil then return "No blueprint loaded." end
    return tostring(bp.label or bp.id) .. ": " .. Format.int(bp.w) .. " x " .. Format.int(bp.h) .. " squares, "
        .. Format.int(bp.floors) .. " floor(s), " .. Format.int(#bp.rows) .. " rows."
end

function Client.setTarget(s, x, y, z)
    s.x, s.y, s.z = math.floor(x), math.floor(y), math.floor(z)
    Client.touch(s)
end

function Client.turn(s, delta)
    s.rot = (s.rot + delta) % 4
    Client.touch(s)
end

function Client.shift(s, delta)
    local L = ProjectALife.BuilderLimits
    s.dz = math.max(-L.maxOffset, math.min(L.maxOffset, s.dz + delta))
    Client.touch(s)
end

function Client.setReplace(s, on)
    if (on == true) ~= (s.replace == true) then
        s.replace = on == true
        Client.touch(s)
    end
end

function Client.problem(s)
    if s.loading ~= nil then return "Wait for the blueprint to load." end
    if s.bp == nil then return "Pick a blueprint first (step 1)." end
    if s.x == nil then return "Pick the target square first (step 2)." end
    if not Client.allowed(s) then return "You need admin or GM access to stamp." end
    return ProjectALife.BuilderPlan.limits(s.bp, Client.opts(s))
end

function Client.busy(s)
    return s.net.phase ~= "idle"
end

function Client.chunks(lines)
    local L = ProjectALife.BuilderLimits
    local out, current, bytes = {}, {}, 0
    for index = 1, #lines do
        local line = lines[index]
        if #current >= L.chunkLines or bytes + #line + 1 > L.chunkBytes then
            out[#out + 1] = current
            current, bytes = {}, 0
        end
        current[#current + 1] = line
        bytes = bytes + #line + 1
    end
    if #current > 0 then out[#out + 1] = current end
    return out
end

function Client.preview(s)
    local why = Client.problem(s)
    if why ~= nil then
        Client.say(s, "error", why)
        return false, why
    end
    if Client.busy(s) then return false, "busy" end
    Client.touch(s)
    s.plan = ProjectALife.BuilderPlan.begin(s.bp, Client.opts(s), ProjectALife.BuilderWorld)
    Client.begin(s, "stampPreview")
    Client.say(s, "info", "Checking the target...")
    return true
end

function Client.place(s)
    local why = Client.problem(s)
    if why ~= nil then
        Client.say(s, "error", why)
        return false, why
    end
    if Client.busy(s) then return false, "busy" end
    if s.server == nil or s.server.sig ~= Client.signature(s) or s.server.canPlace ~= true then
        local text = "Preview this exact target first (step 3)."
        Client.say(s, "error", text)
        return false, text
    end
    Client.begin(s, "stampPlace")
    Client.say(s, "info", "Sending the stamp to the server...")
    return true
end

function Client.begin(s, command)
    s.net = { phase = "have", command = command, since = Client.now(), sig = Client.signature(s), retried = false }
    local sent, why = Client.send(s, "stampHave", { key = s.key })
    if not sent then Client.fail(s, why) end
end

function Client.send(s, command, args)
    return ProjectALife.BuilderNet.send(Client.player(s), command, args)
end

function Client.fail(s, code)
    s.net = { phase = "idle" }
    s.progress = nil
    Client.say(s, "error", Client.reason(code))
end

function Client.ask(s)
    local n = s.net
    n.phase = "wait"
    n.since = Client.now()
    local args = { key = s.key, x = s.x, y = s.y, z = s.z, rot = s.rot, dz = s.dz, replace = s.replace == true }
    local sent, why = Client.send(s, n.command, args)
    if not sent then Client.fail(s, why) end
end

function Client.startUpload(s)
    local n = s.net
    n.phase = "upload"
    n.chunks = Client.chunks(s.lines)
    n.sent = 0
    n.since = Client.now()
end

function Client.pumpUpload(s)
    local n = s.net
    for _ = 1, Client.pace do
        if n.sent >= #n.chunks then
            n.phase = "uploading"
            return
        end
        n.sent = n.sent + 1
        local sent, why = Client.send(s, "stampUpload", {
            seq = n.sent, lines = n.chunks[n.sent], last = n.sent == #n.chunks, name = s.stem,
        })
        if not sent then
            Client.fail(s, why)
            return
        end
        if s.net ~= n or n.phase ~= "upload" then return end
    end
    n.since = Client.now()
    s.progress = n.sent / math.max(1, #n.chunks) * 0.3
    if n.sent >= #n.chunks then n.phase = "uploading" end
end

function Client.pump(s)
    local Plan = ProjectALife.BuilderPlan
    if s.loading ~= nil then Client.stepLoad(s, Client.budgetMs) end
    if s.plan ~= nil and s.plan.phase ~= "done" and s.plan.phase ~= "failed" then
        local done = Plan.step(s.plan, Client.budgetMs)
        if done then Client.planned(s) end
    end
    local n = s.net
    if n.phase == "upload" then Client.pumpUpload(s) end
    if n.phase ~= "idle" and n.phase ~= "placing" and Client.now() - (n.since or 0) > Client.timeoutMs then
        Client.fail(s, "The server did not answer in time.")
    end
end

function Client.planned(s)
    local Plan = ProjectALife.BuilderPlan
    s.localSummary = Plan.summary(s.plan)
    s.ghost = Client.ghostList(s)
end

function Client.ghostList(s)
    local list = { rects = {}, squares = {} }
    local plan = s.plan
    local stats = plan.stats
    if stats.x1 ~= nil then
        for z = stats.z1, stats.z2 do
            list.rects[#list.rects + 1] = { x1 = stats.x1, y1 = stats.y1, x2 = stats.x2, y2 = stats.y2, z = z }
        end
    end
    for index = 1, #plan.squares do
        local entry = plan.squares[index]
        local worst = nil
        for at = 1, #entry.items do
            local item = entry.items[at]
            if item.status == "skip" then
                worst = item.why
                break
            end
        end
        if worst ~= nil and #list.squares < Client.ghostSquares then
            list.squares[#list.squares + 1] = { x = entry.x, y = entry.y, z = entry.z, why = worst }
        end
    end
    return list
end

function Client.undo(s, id)
    if Client.busy(s) then return false, "busy" end
    s.net = { phase = "wait", command = "stampUndo", since = Client.now() }
    local sent, why = Client.send(s, "stampUndo", { stamp = id })
    if not sent then Client.fail(s, why) return false, why end
    Client.say(s, "info", "Asking the server to undo the last stamp...")
    return true
end

function Client.cancel(s)
    local sent = Client.send(s, "stampCancel", {})
    s.net = { phase = "idle" }
    s.progress = nil
    if sent then
        Client.say(s, "info", "Cancel sent. The server stops after the current step.")
    end
    return sent
end

function Client.onHave(_, body)
    local s = Client.current
    if s == nil or s.net.phase ~= "have" then return end
    if type(body) ~= "table" or body.ok ~= true then return Client.fail(s, body and body.reason or "bad_payload") end
    if body.have == true then
        Client.ask(s)
    else
        Client.startUpload(s)
    end
end

function Client.onUpload(_, body)
    local s = Client.current
    if s == nil or (s.net.phase ~= "uploading" and s.net.phase ~= "upload") then return end
    if type(body) ~= "table" or body.ok ~= true then
        local detail = body ~= nil and body.errors ~= nil and body.errors[1] or nil
        Client.fail(s, detail or (body and body.reason) or "bad_payload")
        return
    end
    Client.ask(s)
end

function Client.onAck(name, body)
    local s = Client.current
    if s == nil then return end
    if type(body) ~= "table" or body.ok ~= true then
        if body ~= nil and body.reason == "unknown_blueprint" and not s.net.retried then
            s.net.retried = true
            Client.startUpload(s)
            return
        end
        Client.fail(s, body and body.reason or "bad_payload")
        return
    end
    if name == "stampPlaceResult" then
        s.net.phase = "placing"
        s.progress = 0.3
        Client.say(s, "info", "Placing...")
    elseif name == "stampUndoResult" then
        s.net.phase = "placing"
        s.progress = 0
    end
end

function Client.onPreview(_, body)
    local s = Client.current
    if s == nil then return end
    if type(body) ~= "table" or body.ok ~= true then return Client.fail(s, body and body.reason or "bad_payload") end
    body.sig = s.net.sig or Client.signature(s)
    s.server = body
    s.net = { phase = "idle" }
    s.progress = nil
    if body.failure ~= nil then
        Client.say(s, "error", "Cannot place: " .. tostring(body.failure))
    elseif body.canPlace then
        Client.say(s, "ok", "Ready. " .. Client.countLine(body))
    else
        Client.say(s, "warn", Client.blockerLine(body))
    end
end

function Client.onProgress(_, body)
    local s = Client.current
    if s == nil or type(body) ~= "table" then return end
    s.progress = tonumber(body.fraction) or s.progress
    s.net.since = Client.now()
end

function Client.onDone(_, body)
    local s = Client.current
    if s == nil or type(body) ~= "table" then return end
    s.net = { phase = "idle" }
    s.progress = nil
    s.done = body
    s.plan, s.ghost, s.server, s.localSummary = nil, nil, nil, nil
    Client.say(s, body.ok == true and "ok" or "error", Client.doneLine(body))
end

function Client.onList(_, body)
    local s = Client.current
    if s == nil or type(body) ~= "table" then return end
    s.stamps = body.stamps
end

function Client.countLine(summary)
    local Format = ProjectALife.BuilderFormat
    local text = "Will place " .. Format.int(summary.place) .. ", already there " .. Format.int(summary.same)
        .. ", skipped " .. Format.int(summary.skip) .. "."
    if (summary.removes or 0) > 0 then text = text .. " Removes " .. Format.int(summary.removes) .. " old objects." end
    return text
end

function Client.blockerLine(summary)
    local Format = ProjectALife.BuilderFormat
    if summary.blocker == "unloaded" then
        return Format.int(summary.unloaded) .. " rows fall on land that is not loaded. Walk there and preview again."
    end
    if summary.blocker == "nothing" then return "Nothing to place here. " .. Client.countLine(summary) end
    if summary.blocker == "journal" then return Client.reason("journal") end
    return "Cannot place: " .. tostring(summary.blocker or summary.failure)
end

function Client.doneLine(body)
    local Format = ProjectALife.BuilderFormat
    if body.ok ~= true then
        if body.blocker ~= nil then return Client.blockerLine(body) end
        return "Not done: " .. Client.reason(body.reason or body.failure or "server_error")
    end
    if body.kind == "undo" then
        local text = "Undid " .. Format.int(body.undone) .. " changes."
        if (body.pending or 0) > 0 then
            text = text .. " " .. Format.int(body.pending) .. " are waiting for their area to load; undo again there."
        end
        if (body.failed or 0) > 0 then text = text .. " " .. Format.int(body.failed) .. " failed." end
        return text
    end
    local text = "Placed " .. Format.int(body.added) .. " objects"
    if (body.stamp or 0) > 0 then text = text .. " (stamp " .. Format.int(body.stamp) .. ")" end
    text = text .. ". Skipped " .. Format.int(body.skipped) .. "."
    if (body.failed or 0) > 0 then text = text .. " " .. Format.int(body.failed) .. " failed." end
    if (body.lost or 0) > 0 then text = text .. " " .. Format.int(body.lost) .. " were lost when the area unloaded." end
    if body.cancelled then text = text .. " Cancelled early." end
    return text
end

function Client.summaryLines(summary)
    local Format, Plan = ProjectALife.BuilderFormat, ProjectALife.BuilderPlan
    local lines = {}
    if summary == nil then return lines end
    if summary.failure ~= nil then
        lines[#lines + 1] = "Cannot place: " .. tostring(summary.failure)
        return lines
    end
    lines[#lines + 1] = Client.countLine(summary)
    if (summary.cleared or 0) > 0 then lines[#lines + 1] = "Clears " .. Format.int(summary.cleared) .. " plants." end
    for index = 1, math.min(#summary.why, 6) do
        local entry = summary.why[index]
        lines[#lines + 1] = "Skipped " .. Format.int(entry.count) .. ": " .. tostring(Plan.reasons[entry.why] or entry.why)
    end
    for index = 1, math.min(#summary.ops, 6) do
        local entry = summary.ops[index]
        lines[#lines + 1] = "Not placed " .. Format.int(entry.count) .. ": " .. tostring(entry.op) .. " cannot be built from a sprite name"
    end
    if (summary.notTurned or 0) > 0 then
        lines[#lines + 1] = Format.int(summary.notTurned) .. " objects face a direction and are not turned."
    end
    if (summary.unloaded or 0) > 0 then
        local parts = {}
        for index = 1, math.min(#summary.chunks, 3) do
            local c = summary.chunks[index]
            parts[#parts + 1] = Format.int(c.x1) .. "," .. Format.int(c.y1) .. ".." .. Format.int(c.x2) .. "," .. Format.int(c.y2)
        end
        lines[#lines + 1] = "Not loaded: " .. Format.int(summary.unloaded) .. " rows, " .. Format.int(summary.chunkCount)
            .. " parts, e.g. " .. table.concat(parts, "; ")
    end
    for index = 1, math.min(#summary.samples, 5) do
        local c = summary.samples[index]
        lines[#lines + 1] = "! " .. Format.xyz(c.x, c.y, c.z) .. " " .. tostring(Plan.reasons[c.why] or c.why)
            .. " (" .. tostring(c.sprite) .. ")"
    end
    return lines
end

function Client.install()
    if Client.installed then return end
    Client.installed = true
    local Net = ProjectALife.BuilderNet
    Net.on("stampHaveResult", Client.onHave)
    Net.on("stampUploadResult", Client.onUpload)
    Net.on("stampPreviewResult", Client.onAck)
    Net.on("stampPlaceResult", Client.onAck)
    Net.on("stampUndoResult", Client.onAck)
    Net.on("stampPreviewDone", Client.onPreview)
    Net.on("stampProgress", Client.onProgress)
    Net.on("stampDone", Client.onDone)
    Net.on("stampListResult", Client.onList)
    Net.on("stampCancelResult", function() end)
end

Client.install()

return Client
