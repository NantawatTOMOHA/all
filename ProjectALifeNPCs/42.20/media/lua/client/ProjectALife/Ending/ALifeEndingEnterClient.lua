require "ProjectALife/Ending/ALifeEndingEnter"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingEnterClient ~= nil then return ProjectALife.EndingEnterClient end

local Client = { wrapped = {}, metrics = { routed = 0, installs = 0, blocked = 0 }, askMs = -1000000 }
ProjectALife.EndingEnterClient = Client

Client.menuNames = { "onShowSeatUI", "onEnter", "onEnter2", "onEnterAux", "onEnterAux2", "processEnter", "processEnter2", "processShiftEnter" }

function Client.player()
    if type(getSpecificPlayer) ~= "function" then return nil end
    return getSpecificPlayer(0)
end

function Client.mine(player, car)
    if player == nil or car == nil or player ~= Client.player() then return false end
    if not ProjectALife.EndingEnter.on("helienter_route") then return false end
    return ProjectALife.EndingEnter.isEnding(car)
end

function Client.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Client.closeRadial(player)
    if type(getPlayerRadialMenu) ~= "function" or type(player.getPlayerNum) ~= "function" then return end
    local radial = getPlayerRadialMenu(player:getPlayerNum())
    if radial ~= nil and radial:isReallyVisible() then radial:undisplay() end
end

function Client.request(player)
    local now = Client.now()
    Client.metrics.blocked = Client.metrics.blocked + 1
    if now < Client.askMs + ProjectALife.EndingData.nh.requestGapMs then return false end
    Client.askMs = now
    Client.metrics.routed = Client.metrics.routed + 1
    local director = ProjectALife.EndingDirector
    if type(isClient) == "function" and isClient() and type(sendClientCommand) == "function" then
        sendClientCommand(player, "ProjectALife", "endingEnter", {})
    elseif director ~= nil and type(director.enterRequest) == "function" then
        pcall(director.enterRequest, player)
    end
    return true
end

function Client.wrapMenu(name)
    local menu = ISVehicleMenu
    if type(menu) ~= "table" or type(menu[name]) ~= "function" then return false end
    if Client.wrapped[name] == menu[name] then return true end
    local original = menu[name]
    local function wrapper(player, car, ...)
        if Client.mine(player, car) then
            if ProjectALife.EndingEnter.passes(car) then
                return original(player, car, ProjectALife.EndingEnter.redirect(car, (...)), select(2, ...))
            end
            pcall(Client.closeRadial, player)
            Client.request(player)
            return
        end
        return original(player, car, ...)
    end
    menu[name] = wrapper
    Client.wrapped[name] = wrapper
    return true
end

function Client.wrapValid()
    local class = ISEnterVehicle
    if type(class) ~= "table" or type(class.isValid) ~= "function" then return false end
    if Client.wrapped.isValid == class.isValid then return true end
    local original = class.isValid
    local function validWrapper(action)
        if Client.mine(action.character, action.vehicle) then
            if ProjectALife.EndingEnter.passes(action.vehicle) then
                action.seat = ProjectALife.EndingEnter.redirect(action.vehicle, action.seat)
                return original(action)
            end
            Client.request(action.character)
            return false
        end
        return original(action)
    end
    class.isValid = validWrapper
    Client.wrapped.isValid = validWrapper
    return true
end

function Client.install()
    if not ProjectALife.EndingEnter.on("helienter_route") then return false end
    Client.metrics.installs = Client.metrics.installs + 1
    for _, name in ipairs(Client.menuNames) do Client.wrapMenu(name) end
    Client.wrapValid()
    return true
end

function Client.ensure()
    if ISVehicleMenu == nil then return end
    for _, name in ipairs(Client.menuNames) do
        local current = ISVehicleMenu[name]
        if type(current) == "function" and Client.wrapped[name] ~= current then return Client.install() end
    end
end

function Client.logNames()
    if not ProjectALife.EndingEnter.on("helienter_names") then return end
    for script, human in pairs(ProjectALife.EndingEnter.n().names) do
        local key = "IGUI_VehicleName" .. script
        local found = type(getTextOrNull) == "function" and getTextOrNull(key) or nil
        print("[ALIFE-ENDING] vehicle name " .. key .. " = " .. tostring(found) .. " (wanted " .. human .. ")")
    end
end

function Client.onStart()
    Client.install()
    Client.logNames()
end

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Client.onStart) end
    if Events.OnFillWorldObjectContextMenu ~= nil then Events.OnFillWorldObjectContextMenu.Add(Client.ensure) end
end

return Client
