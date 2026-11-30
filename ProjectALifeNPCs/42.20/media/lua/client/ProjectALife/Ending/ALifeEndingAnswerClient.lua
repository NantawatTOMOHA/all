require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Ending/ALifeEndingRules"
require "ProjectALife/Talk/ALifeTalkUi"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingAnswerClient ~= nil then return ProjectALife.EndingAnswerClient end

local Client = { metrics = { shown = 0, requests = 0, walks = 0 }, heardMs = nil, windowMs = 900000, actionTicks = 30 }
ProjectALife.EndingAnswerClient = Client

function Client.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Client.on()
    local rules = ProjectALife.EndingRules
    return rules ~= nil and rules.on("ending_radio_answer") == true and rules.on("ending_radio") == true
end

function Client.note()
    Client.heardMs = Client.now()
end

function Client.waiting()
    if not Client.on() then return false end
    local director = ProjectALife.EndingDirector
    if director ~= nil and type(director.callWaiting) == "function" then return director.callWaiting() == true end
    return Client.heardMs ~= nil and Client.now() - Client.heardMs < Client.windowMs
end

function Client.live(data)
    if data == nil or type(data.getIsTurnedOn) ~= "function" or data:getIsTurnedOn() ~= true then return false end
    if type(data.getIsTelevision) == "function" and data:getIsTelevision() == true then return false end
    if type(data.getIsBatteryPowered) == "function" and data:getIsBatteryPowered() == true then
        return type(data.getPower) == "function" and (tonumber(data:getPower()) or 0) > 0
    end
    return type(data.canBePoweredHere) == "function" and data:canBePoweredHere() == true
end

function Client.device(worldObjects)
    if type(worldObjects) ~= "table" or type(instanceof) ~= "function" then return nil end
    for _, object in ipairs(worldObjects) do
        if instanceof(object, "IsoWaveSignal") and type(object.getDeviceData) == "function" and Client.live(object:getDeviceData()) then
            return object
        end
    end
    return nil
end

function Client.send(player)
    Client.metrics.requests = Client.metrics.requests + 1
    local director = ProjectALife.EndingDirector
    if type(isClient) == "function" and isClient() and type(sendClientCommand) == "function" then
        print("[ALIFE-ENDING] answer clicked, sent to server")
        sendClientCommand(player, "ProjectALife", "endingAnswer", {})
    elseif director ~= nil and type(director.answerCall) == "function" then
        print("[ALIFE-ENDING] answer clicked, single player")
        local ok, err = pcall(director.answerCall, player)
        if not ok then print("[ALIFE-ENDING] answer failed: " .. string.sub(tostring(err), 1, 200)) end
    else
        print("[ALIFE-ENDING] answer clicked but no director to ask")
    end
    return true
end

function Client.actionClass()
    if Client.Action ~= nil then return Client.Action end
    if type(ISBaseTimedAction) ~= "table" then return nil end
    local Action = ISBaseTimedAction:derive("ALifeAnswerCall")

    function Action:isValid()
        return Client.waiting() and self.device ~= nil
    end

    function Action:waitToStart()
        self.character:faceThisObject(self.device)
        return self.character:shouldBeTurning()
    end

    function Action:update()
        self.character:faceThisObject(self.device)
    end

    function Action:start() end

    function Action:stop()
        print("[ALIFE-ENDING] answer action interrupted waiting=" .. tostring(Client.waiting()))
        ISBaseTimedAction.stop(self)
    end

    function Action:perform()
        ISBaseTimedAction.perform(self)
        Client.send(self.character)
    end

    function Action:new(character, device)
        local o = ISBaseTimedAction.new(self, character)
        o.device = device
        o.maxTime = Client.actionTicks
        o.stopOnWalk = true
        o.stopOnRun = true
        if type(character.isTimedActionInstant) == "function" and character:isTimedActionInstant() == true then o.maxTime = 1 end
        return o
    end

    Client.Action = Action
    return Action
end

function Client.answer(playerNum, device)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) or nil
    print("[ALIFE-ENDING] answer menu row used")
    if player == nil or device == nil then return false end
    local Action = Client.actionClass()
    local square = type(device.getSquare) == "function" and device:getSquare() or nil
    if Action == nil or type(ISTimedActionQueue) ~= "table" or square == nil then return Client.send(player) end
    if type(luautils) == "table" and type(luautils.walkAdj) == "function" then
        Client.metrics.walks = Client.metrics.walks + 1
        if luautils.walkAdj(player, square) ~= true then
            print("[ALIFE-ENDING] answer stopped: cannot walk next to the radio")
            return false
        end
    end
    ISTimedActionQueue.add(Action:new(player, device))
    return true
end

function Client.fill(playerNum, context, worldObjects, test)
    if type(context) ~= "table" or type(context.addOption) ~= "function" or not Client.waiting() then return end
    local switch = ProjectALife.UiSwitch
    if switch ~= nil and not switch.on("menuRows") then return end
    local device = Client.device(worldObjects)
    if device == nil then return end
    if test then
        if type(ISWorldObjectContextMenu) == "table" and type(ISWorldObjectContextMenu.setTest) == "function" then
            return ISWorldObjectContextMenu.setTest()
        end
        return true
    end
    Client.metrics.shown = Client.metrics.shown + 1
    context:addOption(ProjectALife.Text.ui("Answer the call"), playerNum, Client.answer, device)
end

if type(Events) == "table" and Events.OnFillWorldObjectContextMenu ~= nil and type(Events.OnFillWorldObjectContextMenu.Add) == "function" then
    Events.OnFillWorldObjectContextMenu.Add(ProjectALife.TalkUi.guarded(Client.fill))
end

return Client
