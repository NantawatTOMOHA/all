require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Radio/ALifeRadioDirector"
require "ProjectALife/Radio/ALifeRadioWorld"
require "ProjectALife/Radio/ALifeRadioChannel"
require "ProjectALife/Radio/ALifeRadioMissions"
require "ProjectALife/Radio/ALifeRadioPlus"
require "ProjectALife/Radio/ALifeRadioTalkServer"
require "ProjectALife/Radio/ALifeRadioLive"

ProjectALife = ProjectALife or {}

local Replies = { metrics = { routed = 0, refused = 0 } }
ProjectALife.RadioReplies = Replies

function Replies.owns(args)
    local director = ProjectALife.RadioDirector
    return type(args) == "table" and director ~= nil and director.owns(args.id) and director.enabled("radio_replies")
end

function Replies.onAnswer(player, args)
    local ending = ProjectALife.EndingDirector
    if ending ~= nil and ending.owns(args.id) then
        local taken, handled = pcall(ending.onAnswer, player, args)
        Replies.metrics.routed = Replies.metrics.routed + 1
        return taken and handled == true
    end
    local ok, done = pcall(ProjectALife.RadioDirector.answer, player, args)
    if ok and done == true then
        Replies.metrics.routed = Replies.metrics.routed + 1
        return true
    end
    Replies.metrics.refused = Replies.metrics.refused + 1
    return false
end

local Admin = { resultCommand = "adminRadioResult" }
ProjectALife.RadioAdmin = Admin

function Admin.reply(Service, player, payload)
    Service.sendReply(player, Admin.resultCommand, payload)
    return payload.ok == true
end

function Admin.handle(Service, player, args)
    local director = ProjectALife.RadioDirector
    local action = type(args) == "table" and args.action or nil
    if type(action) == "string" and string.sub(action, 1, 7) == "ending_" and ProjectALife.EndingDirector ~= nil then
        local result = ProjectALife.EndingDirector.admin(player, action)
        return Admin.reply(Service, player, { ok = result.ok == true, action = action, text = result.text })
    end
    if type(action) == "string" and string.sub(action, 1, 7) == "fiesta_" and ProjectALife.Fiesta ~= nil then
        local result = ProjectALife.Fiesta.admin(player, action)
        return Admin.reply(Service, player, { ok = result.ok == true, action = action, text = result.text })
    end
    if type(action) == "string" and string.sub(action, 1, 10) == "situation_" and ProjectALife.SituationsServer ~= nil then
        local result = ProjectALife.SituationsServer.admin(player, action)
        return Admin.reply(Service, player, { ok = result.ok == true, action = action, text = result.text })
    end
    if type(action) == "string" and string.sub(action, 1, 10) == "mapcompat_" and ProjectALife.MapCompat ~= nil then
        local result = ProjectALife.MapCompat.admin(player, action)
        return Admin.reply(Service, player, { ok = result.ok == true, action = action, text = result.text })
    end
    if type(action) == "string" and string.sub(action, 1, 9) == "towerwar_" and ProjectALife.TowerWar ~= nil then
        local result = ProjectALife.TowerWar.admin(player, action)
        return Admin.reply(Service, player, { ok = result.ok == true, action = action, text = result.text })
    end
    if action == "list" then
        local lines = director.list()
        for _, line in ipairs(lines) do print("[ALIFE-RADIO] live " .. line) end
        return Admin.reply(Service, player, { ok = true, action = action, lines = lines,
            text = "Radio events: " .. (#lines == 0 and "none live" or table.concat(lines, ", ")) })
    elseif action == "clean" then
        local count = director.cleanAll("admin")
        director.sweepLeftovers()
        return Admin.reply(Service, player, { ok = true, action = action, count = count,
            text = "Radio events cleaned: " .. tostring(count) .. ", leftovers " .. tostring(director.leftoverCount()) })
    elseif action == "spawn" then
        local ok, result, report = director.adminStart(player, type(args.id) == "string" and args.id ~= "" and args.id or nil)
        local why = director.reportText(report)
        return Admin.reply(Service, player, { ok = ok == true, action = action, id = ok and result or nil,
            text = ok and ("Radio event started: " .. tostring(result) .. ", " .. why) or ("Radio event refused: " .. tostring(result) .. ", " .. why) })
    elseif action == "status" or action == "chatter" then
        local live = ProjectALife.RadioLive
        local entry = director.api().entryFor(player)
        if live == nil or entry == nil then
            return Admin.reply(Service, player, { ok = false, action = action, text = "Radio status unavailable" })
        end
        if action == "chatter" then
            local aired, what = live.chatterNow(player)
            return Admin.reply(Service, player, { ok = aired == true, action = action,
                text = aired and ("Chatter aired: " .. tostring(what)) or ("Chatter not aired: " .. tostring(what)) })
        end
        local line = live.statusText(entry)
        print("[ALIFE-RADIO] status " .. line)
        return Admin.reply(Service, player, { ok = true, action = action, text = "Radio: " .. line })
    elseif action == "qa" then
        local line = director.qaLine()
        print("[ALIFE-QA] " .. line)
        return Admin.reply(Service, player, { ok = true, action = action, text = line })
    end
    return Admin.reply(Service, player, { ok = false, action = tostring(action), text = "Unknown radio action" })
end

local function authoritative()
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.authoritative) == "function" then return speech.authoritative() == true end
    return not (type(isClient) == "function" and isClient() == true)
end

local function tick()
    if not authoritative() then return end
    local ok, err = pcall(ProjectALife.RadioDirector.tick)
    if not ok then
        local director = ProjectALife.RadioDirector
        director.faults = (director.faults or 0) + 1
        if director.faults <= 3 then print("[ALIFE-RADIO] tick failed: " .. string.sub(tostring(err), 1, 160)) end
    end
end

local function onDeath(player)
    if player ~= nil and ProjectALife.RadioDirector ~= nil then pcall(ProjectALife.RadioDirector.onPlayerDeath, player) end
end

local function onCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "radioHeard" or player == nil or type(args) ~= "table" then return end
    ProjectALife.RadioDirector.heard(player, args.id)
end

local function restart()
    ProjectALife.RadioDirector.reset()
    if ProjectALife.RadioLive ~= nil then ProjectALife.RadioLive.reset() end
end

if type(Events) == "table" then
    if ProjectALife.Handlers ~= nil then
        ProjectALife.Handlers.add("OnTick", "ALifeRadioDirector", tick, { every = 30 })
    elseif Events.OnTick ~= nil then
        Events.OnTick.Add(tick)
    end
    if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(onDeath, true)) end
    if Events.OnClientCommand ~= nil then Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:onCommand", onCommand) or onCommand) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(restart) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(restart) end
    if Events.OnMainMenuEnter ~= nil then Events.OnMainMenuEnter.Add(restart) end
end
print("[ALIFE-RADIO] boot loaded")

return Replies
