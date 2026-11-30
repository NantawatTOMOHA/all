require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Novelty/Core/ALifeNoveltyCore"
require "ProjectALife/Novelty/Core/ALifeNoveltyPaper"
require "ProjectALife/Admin/ALifeAdminConsole"

ProjectALife = ProjectALife or {}

local Novelty = ProjectALife.Novelty

local Client = {
    metrics = { cards = 0, boards = 0, noNotify = 0, bad = 0 },
}
ProjectALife.NoveltyClient = Client

function Client.player()
    return type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
end

function Client.card(args)
    if type(args) ~= "table" or type(args.title) ~= "string" then
        Client.metrics.bad = Client.metrics.bad + 1
        return false
    end
    local text = tostring(args.text or "")
    if type(args.detail) == "string" and args.detail ~= "" then text = text .. " - " .. args.detail end
    local spec = { cat = "talk", icon = args.icon or "info", tone = args.tone or "info", title = args.title, text = text,
        label = args.label, key = args.key, ttl = 8000 }
    local sink = ProjectALife.UI2Notify
    Client.metrics.cards = Client.metrics.cards + 1
    if sink ~= nil and type(sink.ready) == "function" and sink.ready() == true then return sink.push(spec) end
    Client.metrics.noNotify = Client.metrics.noNotify + 1
    local player = Client.player()
    if ProjectALife.Notice ~= nil and type(ProjectALife.Notice.line) == "function"
            and ProjectALife.Notice.line("system", args.title .. ": " .. text, "info") then return true end
    if player ~= nil and type(HaloTextHelper) == "table" and type(HaloTextHelper.addText) == "function" then
        pcall(HaloTextHelper.addText, player, args.title .. ": " .. text)
    end
    return false
end

function Client.board(args)
    if type(args) ~= "table" or type(args.rows) ~= "table" then
        Client.metrics.bad = Client.metrics.bad + 1
        return false
    end
    Client.metrics.boards = Client.metrics.boards + 1
    return ProjectALife.NoveltyPaper.open({ title = args.title, rows = args.rows }) ~= nil
end

function Client.onServerCommand(module, command, args)
    if module ~= "ProjectALife" then return end
    if command == Novelty.cardCommand then
        local ok, err = pcall(Client.card, args)
        if not ok then print("[ALIFE-NOVELTY] card failed: " .. string.sub(tostring(err), 1, 140)) end
    elseif command == Novelty.boardCommand then
        local ok, err = pcall(Client.board, args)
        if not ok then print("[ALIFE-NOVELTY] board failed: " .. string.sub(tostring(err), 1, 140)) end
    end
end

function Client.result(arguments)
    if type(arguments) ~= "table" then return end
    ProjectALife.AdminConsole.log(0, type(arguments.text) == "string" and arguments.text or "Novelty request finished",
        arguments.ok == true and "info" or "error")
end

ProjectALife.AdminConsole.onReply("adminNoveltyResult", Client.result)

if type(Events) == "table" and Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(Client.onServerCommand) end

return Client
