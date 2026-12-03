if not isServer() then return end

local function register()
    if BridgeServer == nil or BridgeServer.Commands == nil then return end
BridgeServer.Commands.carSeat = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    if args.clear then
        if rec.car ~= nil then
            rec.car = nil
            BridgeServer.transmit()
        end
        return
    end
    local v, s = tonumber(args.v), tonumber(args.s)
    if v == nil or s == nil or s ~= math.floor(s) then return end
    local vehicle = nil
    pcall(function() vehicle = getVehicleById(v) end)
    if vehicle == nil then return end
    local n = 0
    pcall(function() n = vehicle:getMaxPassengers() end)
    if s < 0 or s >= n or BridgeServer.dist(player, vehicle:getX(), vehicle:getY()) > 30 then return end
    local lap = args.lap == true


    local had = rec.car
    if args.inside ~= true and type(had) == "table" and had.v == v and had.s == s and (had.lap == true) == lap then
        if had.inside then
            had.inside = nil
            BridgeServer.transmit()
        end
        return
    end
    if not lap then
        for other, orec in pairs(BridgeServer.world().players) do
            local c = type(orec) == "table" and orec.car or nil
            if other ~= who and type(c) == "table" and c.v == v and c.s == s and not c.lap then
                local p = BridgeServer.online[other]
                local here = false
                pcall(function() here = p ~= nil and (p:getVehicle() == vehicle or BridgeServer.dist(p, vehicle:getX(), vehicle:getY()) < 20) end)
                if here then
                    sendServerCommand(player, "Bridge", "carSeat", { ok = false, s = s })
                    BridgeServer.log("car seat " .. tostring(s) .. " for " .. tostring(who) .. ": taken by " .. tostring(other))
                    return
                end
            end
        end
    end
    local c = { v = v, s = s, lap = lap or nil, inside = args.inside == true or nil }
    if rec.horse ~= nil then
        rec.horse = nil
        BridgeServer.transmit()
        BridgeServer.log("horse association cleared " .. tostring(who) .. ": car seat")
    end
    local was = rec.car
    if type(was) ~= "table" or was.v ~= c.v or was.s ~= c.s or was.lap ~= c.lap or was.inside ~= c.inside then
        rec.car = c
        BridgeServer.transmit()
    end
end





BridgeServer.Commands.carDoor = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    local v = tonumber(args.v)
    if v == nil or type(args.part) ~= "string" or #args.part > 40 then return end
    if type(rec.car) ~= "table" or rec.car.v ~= v then return end
    local vehicle = nil
    pcall(function() vehicle = getVehicleById(v) end)
    if vehicle == nil or BridgeServer.dist(player, vehicle:getX(), vehicle:getY()) > 12 then return end
    pcall(function()
        local part = vehicle:getPartById(args.part)
        if part == nil or part:getDoor() == nil or part:getInventoryItem() == nil then return end
        local seatDoor = false
        for i = 0, vehicle:getMaxPassengers() - 1 do
            if vehicle:getPassengerDoor(i) == part then seatDoor = true break end
        end
        if not seatDoor then return end
        local open = args.open == true
        if open and part:getDoor():isLocked() then return end
        if part:getDoor():isOpen() == open then return end
        part:getDoor():setOpen(open)
        vehicle:transmitPartDoor(part)
        BridgeServer.log("car door " .. tostring(args.part) .. (open and " opened" or " closed") .. " for " .. tostring(who))
    end)
end




BridgeServer.Commands.pryVehicleDoor = function(player, args)
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if body == nil or sq == nil then
        BridgeServer.log("pryVehicleDoor: no companion/square")
        return
    end
    local v = tonumber(args.v)
    if v == nil or type(args.part) ~= "string" or #args.part > 40 then return end
    local vehicle = nil
    pcall(function() vehicle = getVehicleById(v) end)
    if vehicle == nil then return end
    if BridgeServer.dist(body, vehicle:getX(), vehicle:getY()) > 6 then return end
    pcall(function()
        local part = vehicle:getPartById(args.part)
        if part == nil or part:getDoor() == nil or part:getInventoryItem() == nil then return end
        local door = part:getDoor()
        if door:isOpen() or not door:isLocked() then return end
        door:setLocked(false)
        door:setOpen(true)
        vehicle:transmitPartDoor(part)
        BridgeServer.log("pryVehicleDoor " .. tostring(args.part) .. " on " .. tostring(v)
            .. " for " .. tostring(player:getUsername()))
    end)
end


end

Events.OnGameStart.Add(register)
Events.OnServerStarted.Add(register)
