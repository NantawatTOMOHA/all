require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeText"

ProjectALife = ProjectALife or {}

local Tools = ProjectALife.DiagTools or {}
ProjectALife.DiagTools = Tools

Tools.timeoutMs = 15000
Tools.pending = Tools.pending or {}
Tools.waiting = Tools.waiting or 0

Tools.order = { "blackbox", "qa", "census", "safehouse" }

Tools.kinds = {
    blackbox = { id = "blackbox", command = "debugBlackbox", result = "debugBlackboxResult",
        file = "alife_blackbox_latest.txt", args = {} },
    qa = { id = "qa", command = "debugModuleQA", result = "debugModuleQAResult",
        file = "alife_qa_latest.txt", args = {} },
    census = { id = "census", command = "debugTownCensus", result = "debugTownCensusResult",
        file = "alife_towns_latest.txt", args = {} },
    safehouse = { id = "safehouse", command = "debugSafehouse", result = "debugSafehouseResult",
        file = "alife_safehouse_latest.txt", args = { action = "diagnostics" } },
    director = { id = "director", command = "debugDirectorState", result = "debugDirectorStateResult",
        args = {} },
}

Tools.byResult = {}
for id, kind in pairs(Tools.kinds) do Tools.byResult[kind.result] = id end

function Tools.label(id)
    local Text = ProjectALife.Text
    if id == "blackbox" then return Text.ui("Blackbox dump") end
    if id == "qa" then return Text.ui("QA dump") end
    if id == "census" then return Text.ui("Town census") end
    if id == "safehouse" then return Text.ui("Safehouse dump") end
    if id == "director" then return Text.ui("Director state") end
    return tostring(id)
end

function Tools.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Tools.mode()
    local okClient, client = false, false
    if type(isClient) == "function" then okClient, client = pcall(isClient) end
    if not okClient or client ~= true then return "single" end
    if type(isCoopHost) == "function" then
        local okHost, host = pcall(isCoopHost)
        if okHost and host == true then return "host" end
    end
    return "remote"
end

function Tools.zomboidFolder()
    local read = nil
    if type(getMyDocumentFolder) == "function" then
        read = getMyDocumentFolder
    elseif type(Core) == "table" and type(Core.getMyDocumentFolder) == "function" then
        read = Core.getMyDocumentFolder
    end
    if read == nil then return nil end
    local ok, folder = pcall(read)
    if ok and type(folder) == "string" and folder ~= "" then return folder end
    return nil
end

function Tools.separator(folder)
    if type(getFileSeparator) == "function" then
        local ok, separator = pcall(getFileSeparator)
        if ok and type(separator) == "string" and separator ~= "" then return separator end
    end
    if string.find(folder, "\\", 1, true) ~= nil then return "\\" end
    return "/"
end

function Tools.paths()
    local zomboid = Tools.zomboidFolder()
    if zomboid == nil then return nil end
    local separator = Tools.separator(zomboid)
    return { zomboid = zomboid, lua = zomboid .. separator .. "Lua",
        console = zomboid .. separator .. "console.txt",
        coopConsole = zomboid .. separator .. "coop-console.txt" }
end

function Tools.canOpen()
    return type(showFolderInDesktop) == "function"
end

function Tools.canCopy()
    return type(Clipboard) == "table" and type(Clipboard.setClipboard) == "function"
end

function Tools.openFolder(target)
    if target == nil or not Tools.canOpen() then return false end
    return pcall(showFolderInDesktop, target) == true
end

function Tools.copyText(text)
    if type(text) ~= "string" or not Tools.canCopy() then return false end
    return pcall(Clipboard.setClipboard, text) == true
end

function Tools.verify(name, sinceMs)
    if type(getFileReader) ~= "function" then return nil end
    local ok, reader = pcall(getFileReader, name, false)
    if not ok then return nil end
    if reader == nil then return false end
    if type(reader.readLine) ~= "function" then return nil end
    local read, line = pcall(reader.readLine, reader)
    if type(reader.close) == "function" then pcall(reader.close, reader) end
    if not read then return nil end
    local stamp = tonumber(string.match(tostring(line), "^capturedAtMs=(%d+)"))
    if stamp == nil then return nil end
    return stamp >= (tonumber(sinceMs) or 0) - 1000
end

function Tools.whereText(id)
    local Text = ProjectALife.Text
    local kind = Tools.kinds[id]
    if kind == nil or kind.file == nil then return "" end
    if Tools.mode() == "remote" then
        return Text.ui("on the SERVER in Lua/{file} (the server owner has it)", { file = kind.file })
    end
    return Text.ui("Lua/{file} in your Zomboid folder", { file = kind.file })
end

function Tools.reasonText(reason, playerNum, retryAfterMs)
    local Text = ProjectALife.Text
    if reason == "rate_limited" then
        local seconds = math.ceil((tonumber(retryAfterMs) or 0) / 1000)
        if seconds > 0 then return Text.ui("too soon, try again in {n} s", { n = seconds }) end
        return Text.ui("you pressed it twice in a row, try again in a moment")
    end
    if reason == "send_failed" then return Text.ui("the game could not send the request") end
    if reason == "no_player" then return Text.ui("there is no player in the game yet") end
    if reason == "no_answer" then return Text.ui("no answer from the server") end
    if reason == "not_written" then return Text.ui("the game could not write the file") end
    if reason == "safehouse_unavailable" then return Text.ui("the safehouse director is not running") end
    if reason == "safehouse_failed" then return Text.ui("the safehouse director failed; see the server log") end
    local rules = ProjectALife.MenuRules
    if (reason == "admin_required" or reason == "diagnostics_disabled" or reason == "timed_out")
            and rules ~= nil and type(rules.catalogReasonText) == "function" then
        return rules.catalogReasonText(reason, playerNum or 0)
    end
    return Text.ui("the game gave an error ({code})", { code = string.sub(tostring(reason or "unknown"), 1, 80) })
end

function Tools.say(playerNum, text)
    if type(getSpecificPlayer) ~= "function" then return false end
    local player = getSpecificPlayer(playerNum or 0)
    if player == nil then return false end
    if ProjectALife.Notice ~= nil and ProjectALife.Notice.line("system", text, "info") then return true end
    if HaloTextHelper ~= nil and type(HaloTextHelper.addText) == "function" then
        return pcall(HaloTextHelper.addText, player, text) == true
    end
    if type(player.Say) == "function" then
        player:Say(text)
        return true
    end
    return false
end

function Tools.send(playerNum, command, args)
    if type(sendClientCommand) ~= "function" or type(getSpecificPlayer) ~= "function" then return false end
    local player = getSpecificPlayer(playerNum or 0)
    if player == nil then return false end
    return pcall(sendClientCommand, player, "ProjectALife", command, args) == true
end

function Tools.copyArgs(source)
    local result = {}
    for key, value in pairs(source or {}) do result[key] = value end
    return result
end

function Tools.request(playerNum, id, at)
    local kind = Tools.kinds[id]
    if kind == nil then return false, "unknown_kind" end
    local Text = ProjectALife.Text
    if Tools.pending[id] == nil then Tools.waiting = Tools.waiting + 1 end
    Tools.pending[id] = { atMs = Tools.nowMs(), playerNum = playerNum or 0 }
    local args = Tools.copyArgs(kind.args)
    if id == "safehouse" and type(at) == "table" then args.at = at end
    if not Tools.send(playerNum, kind.command, args) then
        Tools.settle(id)
        Tools.say(playerNum, Text.ui("{what} not requested: {reason}",
            { what = Tools.label(id), reason = Tools.reasonText("send_failed", playerNum) }))
        return false, "send_failed"
    end
    return true
end

function Tools.settle(id)
    if Tools.pending[id] == nil then return nil end
    local row = Tools.pending[id]
    Tools.pending[id] = nil
    Tools.waiting = math.max(0, Tools.waiting - 1)
    return row
end

function Tools.successText(id, arguments)
    local Text = ProjectALife.Text
    if id == "director" then
        local director = arguments.director
        if type(director) ~= "table" then return Text.ui("Director state: the encounter director is not running") end
        local live = type(arguments.encounters) == "table" and #arguments.encounters or 0
        return Text.ui("Director state: {rolls} rolls, {spawned} spawned, {forfeits} forfeits, {live} live encounters, enabled {on}",
            { rolls = tostring(director.rolls or 0), spawned = tostring(director.spawned or 0),
                forfeits = tostring(director.forfeits or 0), live = tostring(live),
                on = tostring(director.enabled == true) })
    end
    local where = Tools.whereText(id)
    if id == "census" then
        return Text.ui("Town census saved ({n} towns): {where}",
            { n = tostring(arguments.count or 0), where = where })
    end
    if type(arguments.file) == "string" and arguments.file ~= "" then
        return Text.ui("{what} saved: {where}, copy kept as {file}",
            { what = Tools.label(id), where = where, file = arguments.file })
    end
    return Text.ui("{what} saved: {where}", { what = Tools.label(id), where = where })
end

function Tools.receive(command, arguments)
    local id = Tools.byResult[command]
    if id == nil or Tools.pending[id] == nil or type(arguments) ~= "table" then return false end
    if arguments.reportId ~= nil then return false end
    if id == "safehouse" and arguments.action ~= nil and arguments.action ~= "diagnostics" then return false end
    local row = Tools.settle(id)
    local Text = ProjectALife.Text
    local ok = arguments.ok == true
    if (id == "safehouse" or id == "census") and ok and arguments.saved ~= true then ok = false end
    local text
    if ok then
        text = Tools.successText(id, arguments)
    else
        local reason = arguments.reason
        if reason == nil and (id == "safehouse" or id == "census") then reason = "not_written" end
        text = Text.ui("{what} refused: {reason}",
            { what = Tools.label(id), reason = Tools.reasonText(reason, row.playerNum, arguments.retryAfterMs) })
    end
    Tools.lastText = text
    Tools.say(row.playerNum, text)
    print("[ALIFE-DIAG] " .. id .. " ok=" .. tostring(ok) .. " reason=" .. tostring(arguments.reason))
    if (id == "qa" or id == "blackbox") and ProjectALife.UI2TalkFx ~= nil then print(ProjectALife.UI2TalkFx.line()) end
    return true
end

function Tools.tick()
    if Tools.waiting <= 0 then return end
    local now, expired = Tools.nowMs(), {}
    for id, row in pairs(Tools.pending) do
        if now - row.atMs >= Tools.timeoutMs then expired[#expired + 1] = id end
    end
    for _, id in ipairs(expired) do
        Tools.receive(Tools.kinds[id].result, { ok = false, reason = "timed_out" })
    end
end

function Tools.openZomboid(playerNum)
    local Text = ProjectALife.Text
    local paths = Tools.paths()
    if paths ~= nil and Tools.openFolder(paths.zomboid) then
        Tools.say(playerNum, Text.ui("Opening your Zomboid folder: {path}", { path = paths.zomboid }))
        return true
    end
    if paths ~= nil then
        Tools.say(playerNum, Text.ui("Could not open the folder. It is here: {path}", { path = paths.zomboid }))
    else
        Tools.say(playerNum, Text.ui("Could not find your Zomboid folder."))
    end
    return false
end

function Tools.copyFolder(playerNum)
    local Text = ProjectALife.Text
    local paths = Tools.paths()
    if paths ~= nil and Tools.copyText(paths.lua) then
        Tools.say(playerNum, Text.ui("Folder path copied: {path}", { path = paths.lua }))
        return true
    end
    Tools.say(playerNum, Text.ui("Could not copy the folder path."))
    return false
end

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function"
        and Tools.tickRegistered ~= true then
    Tools.tickRegistered = true
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeDiagTools", Tools.tick) else Events.OnTick.Add(Tools.tick) end
end

return Tools
