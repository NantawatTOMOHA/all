require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Behaviours/ALifeInjuryRules"
require "ProjectALife/Behaviours/ALifeInjuredData"
require "ProjectALife/Interface/ALifeInjuryMenu"

ProjectALife = ProjectALife or {}

if ProjectALife.InjuredMenu ~= nil then return ProjectALife.InjuredMenu end

local D = ProjectALife.InjuredData
local Base = ProjectALife.InjuryMenu

local M = { metrics = { opened = 0, sent = 0, results = 0, faults = 0 } }
ProjectALife.InjuredMenu = M

function M.on()
    return D.on()
end

function M.send(player, act, uid)
    if player == nil or type(uid) ~= "string" then return false end
    local args = { act = act, uid = uid }
    M.metrics.sent = M.metrics.sent + 1
    if type(isClient) == "function" and isClient() == true then
        if type(sendClientCommand) ~= "function" then return false end
        sendClientCommand(player, "ProjectALife", "injuredAct", args)
        return true
    end
    local server = ProjectALife.Injured
    if server ~= nil and type(server.onClientCommand) == "function" then
        server.onClientCommand("ProjectALife", "injuredAct", player, args)
        return true
    end
    return false
end

function M.pick(playerNum, uid, act)
    local player = getSpecificPlayer(playerNum)
    if player ~= nil then M.send(player, act, uid) end
end

function M.actionClass()
    if M.Action ~= nil then return M.Action end
    if type(ISBaseTimedAction) ~= "table" then return nil end
    local Action = ISBaseTimedAction:derive("ALifeInjuredAid")

    function Action:isValid()
        return self.body ~= nil and not self.body:isDead()
    end

    function Action:waitToStart()
        self.character:faceThisObject(self.body)
        return self.character:shouldBeTurning()
    end

    function Action:update()
        self.character:faceThisObject(self.body)
    end

    function Action:start()
        self:setActionAnim("Loot")
        self:setAnimVariable("LootPosition", "Low")
    end

    function Action:stop()
        ISBaseTimedAction.stop(self)
    end

    function Action:perform()
        ISBaseTimedAction.perform(self)
        M.send(self.character, self.act, self.uid)
    end

    function Action:new(character, body, uid, act, ticks)
        local o = ISBaseTimedAction.new(self, character)
        o.body, o.uid, o.act = body, uid, act
        o.maxTime = ticks
        o.stopOnWalk = true
        o.stopOnRun = true
        if type(character.isTimedActionInstant) == "function" and character:isTimedActionInstant() == true then o.maxTime = 1 end
        return o
    end

    M.Action = Action
    return Action
end

function M.timed(playerNum, uid, body, act)
    local player = getSpecificPlayer(playerNum)
    if player == nil then return false end
    local Action = M.actionClass()
    if Action == nil or type(ISTimedActionQueue) ~= "table" then return M.send(player, act, uid) end
    local settings = D.settings()
    local ticks = act == "splint" and settings.splintTicks or settings.aidTicks
    ISTimedActionQueue.add(Action:new(player, body, uid, act, ticks))
    return true
end

function M.has(player, list)
    local inventory = player ~= nil and player:getInventory() or nil
    return D.firstOf(inventory, list) ~= nil
end

function M.fill(target, playerNum, player, body, uid)
    local Text = ProjectALife.Text
    local root = target:addOption(Text.ui("Injured survivor"))
    local builder = ProjectALife.MenuBuilder
    if builder ~= nil and type(builder.rank) == "function" and type(builder.RANK) == "table" then
        builder.rank(target, root, builder.RANK.injured)
    end
    local menu = target:getNew(target)
    target:addSubMenu(root, menu)
    local aid = menu:addOption(Text.ui("Stop the bleeding"), playerNum, M.timed, uid, body, "aid")
    if not M.has(player, D.dressings) then aid.notAvailable = true end
    local splint = menu:addOption(Text.ui("Splint the leg"), playerNum, M.timed, uid, body, "splint")
    if not M.has(player, { "Base.Splint" }) then splint.notAvailable = true end
    local pills = menu:addOption(Text.ui("Give painkillers"), playerNum, M.pick, uid, "pills")
    if not M.has(player, D.pills) then pills.notAvailable = true end
    menu:addOption(Text.ui("Give food"), playerNum, M.pick, uid, "food")
    menu:addOption(Text.ui("Give water"), playerNum, M.pick, uid, "water")
    menu:addOption(Text.ui("What happened?"), playerNum, M.pick, uid, "story")
    menu:addOption(Text.ui("Search them"), playerNum, M.pick, uid, "search")
    menu:addOption(Text.ui("Mercy kill"), playerNum, M.pick, uid, "mercy")
    menu:addOption(Text.ui("Leave"), playerNum, M.pick, uid, "leave")
    M.metrics.opened = M.metrics.opened + 1
    return menu
end

function M.addOptions(playerNum, context, worldobjects)
    if not Base.available() then return end
    local player = getSpecificPlayer(playerNum)
    if player == nil then return end
    local body, uid = Base.bodyNear(Base.clickedSquare(worldobjects))
    if body == nil then return end
    local reach = ProjectALife.InjuryRules.settings().reachTiles
    if math.abs(body:getZ() - player:getZ()) > 0.5
            or (body:getX() - player:getX()) ^ 2 + (body:getY() - player:getY()) ^ 2 > reach ^ 2 then
        return
    end
    if type(context.getNew) ~= "function" or type(context.addSubMenu) ~= "function" then return end
    local builder = ProjectALife.MenuBuilder
    local target = builder ~= nil and type(builder.slot) == "function" and builder.slot(context, worldobjects) or context
    M.fill(target, playerNum, player, body, uid)
end

function M.reasonText(reason)
    return ProjectALife.Text.ui(D.reasons[reason] or D.reasons.unavailable)
end

function M.resultText(payload)
    local Text = ProjectALife.Text
    local act = payload.act
    if act == "search" then return Text.ui(D.results.search, { n = tonumber(payload.n) or 0 }) end
    if act == "story" or act == "leave" then return nil end
    local line = D.results[act]
    if line == nil then return nil end
    return Text.ui(line)
end

function M.receive(payload)
    if type(payload) ~= "table" or payload.kind ~= "injured" then return false end
    M.metrics.results = M.metrics.results + 1
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if payload.ok ~= true then
        Base.say(player, M.reasonText(payload.reason), false)
        return true
    end
    local text = M.resultText(payload)
    if text ~= nil then Base.say(player, text, payload.act ~= "mercy" and payload.act ~= "search") end
    return true
end

ProjectALife.InjuredClientReceive = M.receive

function M.onServerCommand(module, command, payload)
    if module ~= "ProjectALife" or command ~= "injuredResult" then return end
    M.receive(payload)
end

local baseAdd = Base.addOptions
function Base.addOptions(playerNum, context, worldobjects)
    if M.on() then
        local ok = pcall(M.addOptions, playerNum, context, worldobjects)
        if not ok then M.metrics.faults = M.metrics.faults + 1 end
        return
    end
    return baseAdd(playerNum, context, worldobjects)
end

if type(Events) == "table" and Events.OnServerCommand ~= nil and type(Events.OnServerCommand.Add) == "function" then
    Events.OnServerCommand.Add(M.onServerCommand)
end

return M
