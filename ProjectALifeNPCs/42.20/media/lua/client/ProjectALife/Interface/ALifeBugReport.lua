require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeVersion"
require "ProjectALife/Interface/ALifeDiagTools"
require "ProjectALife/Interface/ALifeBugReportWindow"

ProjectALife = ProjectALife or {}

local Report = ProjectALife.BugReport or {}
ProjectALife.BugReport = Report

Report.timeoutMs = 15000
Report.gapMs = 30000
Report.sequence = 0
Report.state = nil
Report.revision = 0
Report.discordHandle = "discord.gg/alife"
Report.channel = "#bugreport"

function Report.nowMs()
    return ProjectALife.DiagTools.nowMs()
end

function Report.mode()
    return ProjectALife.DiagTools.mode()
end

function Report.available(playerNum)
    return type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) ~= nil
end

function Report.serverAdmin(playerNum)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) or nil
    local prefs = ProjectALife.MenuPrefs
    if player ~= nil and prefs ~= nil and type(prefs.serverAdmin) == "function" then
        return prefs.serverAdmin(player) == true
    end
    if type(isAdmin) == "function" and isAdmin() == true then return true end
    if player == nil or type(player.getAccessLevel) ~= "function" then return false end
    local ok, level = pcall(player.getAccessLevel, player)
    return ok and string.lower(tostring(level or "")) == "admin"
end

function Report.canAskServer(playerNum)
    if Report.mode() ~= "remote" then return true end
    return Report.serverAdmin(playerNum)
end

function Report.touch()
    Report.revision = Report.revision + 1
    local window = ProjectALife.BugReportWindow
    if window ~= nil and type(window.refresh) == "function" then window.refresh() end
end

function Report.setNote(text)
    local state = Report.state
    if state ~= nil then state.note = text; Report.touch() end
end

function Report.localItem(state, id, result)
    local Tools = ProjectALife.DiagTools
    local kind = Tools.kinds[id]
    if state.mode == "remote" then return { status = "server" } end
    local fresh = Tools.verify(kind.file, state.startedAtMs)
    if fresh == false then return { status = "missing" } end
    if fresh == nil then return { status = "unverified" } end
    return { status = "saved" }
end

function Report.itemFor(state, id)
    local result = state.results[id]
    if type(result) ~= "table" then return { status = "refused", reason = "no_answer" } end
    local ok = result.ok == true
    if (id == "safehouse" or id == "census") and ok and result.saved ~= true then
        return { status = "refused", reason = "not_written" }
    end
    if not ok then
        return { status = "refused", reason = result.reason or "no_answer", retryAfterMs = result.retryAfterMs }
    end
    return Report.localItem(state, id, result)
end

function Report.finish(state)
    local Tools = ProjectALife.DiagTools
    state.phase = "done"
    state.items = state.items or {}
    local good = 0
    for _, id in ipairs(Tools.order) do
        if state.items[id] == nil then state.items[id] = Report.itemFor(state, id) end
        local status = state.items[id].status
        if status == "saved" or status == "unverified" or status == "server" then good = good + 1 end
    end
    state.good = good
    print("[ALIFE-REPORT] result mode=" .. tostring(state.mode) .. " saved=" .. tostring(good) .. " of "
        .. tostring(#Tools.order))
    Report.touch()
    return good
end

function Report.settle(state, id, result)
    if state.phase ~= "collecting" or state.pending[id] ~= true then return false end
    state.pending[id] = nil
    state.results[id] = result
    for _, other in ipairs(ProjectALife.DiagTools.order) do
        if state.pending[other] == true then return true end
    end
    Report.finish(state)
    return true
end

function Report.receive(command, arguments)
    local state = Report.state
    local Tools = ProjectALife.DiagTools
    local id = Tools.byResult[command]
    if id == nil or Tools.kinds[id].file == nil then return false end
    if type(arguments) ~= "table" or arguments.reportId == nil then return false end
    if state == nil or arguments.reportId ~= state.reportId then return true end
    if state.phase ~= "collecting" then return true end
    return Report.settle(state, id, arguments)
end

function Report.tick()
    local state = Report.state
    if state == nil then return end
    local now = Report.nowMs()
    if state.phase == "collecting" then
        if now - state.startedAtMs < Report.timeoutMs then return end
        for _, id in ipairs(ProjectALife.DiagTools.order) do
            Report.settle(state, id, { ok = false, reason = "timed_out" })
        end
    elseif state.phase == "done" and state.gapOpen ~= true and now - state.startedAtMs >= Report.gapMs then
        state.gapOpen = true
        Report.touch()
    end
end

function Report.clientSide(state)
    local spawner = ALifeDebugSpawnerWindow
    if type(spawner) == "table" and type(spawner.clientQALines) == "function" then
        local ok, rows = pcall(spawner.clientQALines)
        if ok and type(rows) == "table" and #rows > 0 then print(table.concat(rows, "\n")) end
    end
    local box = ProjectALife.BlackBox
    if box ~= nil and type(box.dumpAll) == "function" then pcall(box.dumpAll, "bugreport-client", true) end
    print("[ALIFE-REPORT] client lines written mode=" .. tostring(state.mode))
end

function Report.requestArgs(state, id)
    local args = ProjectALife.DiagTools.copyArgs(ProjectALife.DiagTools.kinds[id].args)
    args.bugReport = true
    args.reportId = state.reportId
    return args
end

function Report.canCollect(state)
    if state == nil then return true end
    if state.phase == "collecting" then return false end
    if state.phase == "idle" then return true end
    return state.gapOpen == true or Report.nowMs() - state.startedAtMs >= Report.gapMs
end

function Report.collect(playerNum)
    local Tools = ProjectALife.DiagTools
    if not Report.available(playerNum) then return false end
    local current = Report.state
    if current ~= nil and current.playerNum == (playerNum or 0) and not Report.canCollect(current) then
        return false
    end
    Report.sequence = Report.sequence + 1
    local state = { reportId = tostring(Report.nowMs()) .. ":" .. tostring(Report.sequence),
        mode = Report.mode(), startedAtMs = Report.nowMs(), phase = "collecting", pending = {},
        results = {}, items = {}, playerNum = playerNum or 0 }
    Report.state = state
    for _, id in ipairs(Tools.order) do state.pending[id] = true end
    print("[ALIFE-REPORT] collect mode=" .. state.mode .. " at=" .. tostring(state.startedAtMs))
    if state.mode ~= "single" then Report.clientSide(state) end
    if not Report.canAskServer(playerNum) then
        for _, id in ipairs(Tools.order) do
            state.pending[id] = nil
            state.items[id] = { status = "adminonly" }
        end
        Report.finish(state)
        return true
    end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) or nil
    if player == nil then
        for _, id in ipairs(Tools.order) do Report.settle(state, id, { ok = false, reason = "no_player" }) end
        return false
    end
    for _, id in ipairs(Tools.order) do
        if not Tools.send(playerNum, Tools.kinds[id].command, Report.requestArgs(state, id)) then
            Report.settle(state, id, { ok = false, reason = "send_failed" })
        end
    end
    Report.touch()
    return true
end

function Report.open(playerNum)
    if not Report.available(playerNum) then return false end
    local current = Report.state
    local fresh = current ~= nil and current.playerNum == (playerNum or 0) and current.mode == Report.mode()
        and (current.phase == "collecting"
            or (current.phase == "done" and Report.nowMs() - current.startedAtMs < Report.gapMs))
    if not fresh then
        Report.state = { playerNum = playerNum or 0, mode = Report.mode(), phase = "idle", pending = {},
            results = {}, items = {} }
        Report.collect(playerNum)
    end
    local window = ProjectALife.BugReportWindow
    return window ~= nil and window.show() == true
end

function Report.folder()
    local paths = ProjectALife.DiagTools.paths()
    local state = Report.state
    if paths == nil then return nil end
    if state == nil or state.mode == "remote" then return paths.zomboid end
    for _, id in ipairs(ProjectALife.DiagTools.order) do
        local item = state.items and state.items[id]
        if item ~= nil and (item.status == "saved" or item.status == "unverified") then return paths.lua end
    end
    return paths.zomboid
end

function Report.onOpen()
    local Text = ProjectALife.Text
    if ProjectALife.DiagTools.openFolder(Report.folder()) then
        Report.setNote(Text.ui("Opening the folder. If nothing opens, use Copy folder path."))
        return true
    end
    Report.setNote(Text.ui("Could not open the folder. Use Copy folder path."))
    return false
end

function Report.onCopyFolder()
    local Text = ProjectALife.Text
    if ProjectALife.DiagTools.copyText(Report.folder()) then
        Report.setNote(Text.ui("Folder path copied."))
        return true
    end
    Report.setNote(Text.ui("Could not copy the folder path."))
    return false
end

function Report.timeText()
    if type(os) == "table" and type(os.date) == "function" then
        local ok, text = pcall(os.date, "%Y-%m-%d %H:%M")
        if ok and type(text) == "string" then return text end
    end
    return "unknown"
end

function Report.modeName(mode)
    if mode == "single" then return "single player" end
    if mode == "host" then return "co-op host" end
    return "multiplayer client"
end

function Report.buildText()
    local box = ProjectALife.BlackBox
    if box ~= nil and type(box.readBuild) == "function" then
        local ok, build = pcall(box.readBuild)
        if ok and type(build) == "string" and build ~= "" then return build end
    end
    return nil
end

function Report.message()
    local state = Report.state
    local mode = state ~= nil and state.mode or Report.mode()
    local lines = { "A-Life bug report",
        "A-Life version: " .. tostring(ProjectALife.Version.number()),
        "Build: " .. tostring(Report.buildText() or "unknown"),
        "Game: " .. Report.modeName(mode),
        "Time: " .. Report.timeText() }
    if state ~= nil and state.items ~= nil then
        local saved, other = {}, {}
        for _, id in ipairs(ProjectALife.DiagTools.order) do
            local item = state.items[id]
            if item ~= nil and (item.status == "saved" or item.status == "unverified" or item.status == "server") then
                saved[#saved + 1] = ProjectALife.DiagTools.kinds[id].file
            elseif item ~= nil then
                other[#other + 1] = ProjectALife.DiagTools.kinds[id].file .. " (" .. tostring(item.reason or item.status) .. ")"
            end
        end
        lines[#lines + 1] = "Collected: " .. (#saved > 0 and table.concat(saved, ", ") or "none")
        if #other > 0 then lines[#lines + 1] = "Not collected: " .. table.concat(other, ", ") end
    end
    lines[#lines + 1] = "What happened:"
    lines[#lines + 1] = ""
    lines[#lines + 1] = ""
    return table.concat(lines, "\n")
end

function Report.onCopyMessage()
    local Text = ProjectALife.Text
    if ProjectALife.DiagTools.copyText(Report.message()) then
        Report.setNote(Text.ui("Message copied. Paste it into #bugreport and write what happened."))
        return true
    end
    Report.setNote(Text.ui("Could not copy the message."))
    return false
end

function Report.onDiscord()
    local link = ProjectALife.DiscordLink
    if link ~= nil and type(link.open) == "function" then
        link.open()
        return true
    end
    return false
end

function Report.itemText(id, item)
    local Text = ProjectALife.Text
    local Tools = ProjectALife.DiagTools
    local label = Tools.label(id)
    local status = item.status
    local file = Tools.kinds[id].file
    if status == "saved" then return Text.ui("{what}: saved ({file})", { what = label, file = file }), "good" end
    if status == "unverified" then
        return Text.ui("{what}: saved ({file}), the game could not check the file", { what = label, file = file }), "good"
    end
    if status == "server" then
        return Text.ui("{what}: saved on the SERVER ({file})", { what = label, file = file }), "good"
    end
    if status == "missing" then
        return Text.ui("{what}: the game says it saved, but {file} is missing or old", { what = label, file = file }), "bad"
    end
    if status == "adminonly" then
        return Text.ui("{what}: only a server admin can save this, the server owner has it", { what = label }), "warn"
    end
    return Text.ui("{what}: not saved, {reason}", { what = label,
        reason = Tools.reasonText(item.reason, 0, item.retryAfterMs) }), "bad"
end

function Report.lines(state)
    local Text = ProjectALife.Text
    local Tools = ProjectALife.DiagTools
    local rows = {}
    if state == nil or state.phase == "idle" then return rows end
    for _, id in ipairs(Tools.order) do
        if state.phase == "collecting" and state.pending[id] == true then
            rows[#rows + 1] = { id = id, text = Text.ui("{what}: waiting for the game...",
                { what = Tools.label(id) }), tone = "muted" }
        else
            local item = state.items[id] or Report.itemFor(state, id)
            local text, tone = Report.itemText(id, item)
            rows[#rows + 1] = { id = id, text = text, tone = tone }
        end
    end
    local paths = Tools.paths()
    local where = paths ~= nil and paths.console or nil
    local text
    if where ~= nil then
        text = Text.ui("console.txt: the game cannot add it for you, attach it yourself: {path}", { path = where })
    else
        text = Text.ui("console.txt: the game cannot add it for you, attach it yourself (Zomboid folder)")
    end
    rows[#rows + 1] = { id = "console", text = text, tone = "warn" }
    if state.mode == "host" then
        rows[#rows + 1] = { id = "coop", tone = "warn", text = paths ~= nil
            and Text.ui("coop-console.txt: hosted games also have this one: {path}", { path = paths.coopConsole })
            or Text.ui("coop-console.txt: hosted games also have this one in the same folder") }
    end
    return rows
end

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function"
        and Report.tickRegistered ~= true then
    Report.tickRegistered = true
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeBugReport", Report.tick) else Events.OnTick.Add(Report.tick) end
end

return Report
