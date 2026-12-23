if not isServer() then return end

local function register()
    if BridgeServer == nil or BridgeServer.Commands == nil then return end
BridgeServer.Commands.stray = function(player, args)
    args = args or {}
    BridgeServer.removeStray(tonumber(args.id), player:getUsername(), nil, nil, nil, nil,
        tonumber(args.oid), tonumber(args.x), tonumber(args.y), tonumber(args.z))
end






BridgeServer.Commands.look = function(player, args)
    local a = args and args.a
    if type(a) ~= "string" or #a > 32 or string.match(a, "^%a%w*$") == nil then return end
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    if rec.bodyId == nil then return end
    local x, y = nil, nil
    pcall(function()
        local body = BridgeServer.bodies[who]
        if body ~= nil then x, y = body:getX(), body:getY() end
    end)
    if x == nil then pcall(function() x, y = player:getX(), player:getY() end) end
    if x == nil then return end
    for _, p in pairs(BridgeServer.online) do
        if p ~= player and BridgeServer.dist(p, x, y) <= BridgeServer.LOOK_NEAR then
            sendServerCommand(p, "Bridge", "look", { owner = who, id = rec.bodyId, a = a })
        end
    end
end



BridgeServer.Commands.water = function(player, args)
    local x, y, z, amount = tonumber(args.x), tonumber(args.y), tonumber(args.z), tonumber(args.amount)
    if x == nil or y == nil or z == nil or amount == nil or amount <= 0 then return end
    if BridgeServer.dist(player, x + 0.5, y + 0.5) > 20 then return end
    if amount > 60 then amount = 60 end
    pcall(function()
        local sq = getCell():getGridSquare(x, y, z)
        if sq == nil then return end
        local objects = sq:getObjects()
        for i = 0, objects:size() - 1 do
            local o = objects:get(i)
            local trough = false
            pcall(function() trough = instanceof(o, "IsoFeedingTrough") == true end)
            local wet = false
            pcall(function()
                local flagged = o:hasWater() == true or o:hasFluid() == true
                if flagged then
                    local fc = o:getFluidContainer()
                    if fc ~= nil then
                        wet = fc:getAmount() > 0 and (fc:isWaterSource() or fc:contains(Fluid.Water)
                            or (Fluid.TaintedWater ~= nil and fc:contains(Fluid.TaintedWater)))
                    else
                        wet = o:hasWater() == true and o:getFluidAmount() > 0
                    end
                end
            end)
            if wet and not trough then
                if o:useFluid(math.min(amount, o:getFluidAmount())) > 0 then
                    pcall(function() o:transmitModData() end)
                end
                return
            end
            local fc = nil
            pcall(function()
                fc = o:getFluidContainer()
                wet = fc ~= nil and fc:getAmount() > 0
                    and (fc:isWaterSource() or fc:contains(Fluid.Water)
                        or (Fluid.TaintedWater ~= nil and fc:contains(Fluid.TaintedWater)))
            end)
            if wet and fc ~= nil and not trough then
                local spent = math.min(amount, fc:getAmount())
                if spent > 0 then
                    fc:adjustAmount(fc:getAmount() - spent)
                    pcall(function() if o.syncModData ~= nil then o:syncModData() end end)
                    pcall(function() o:transmitModData() end)
                end
                return
            end
        end
    end)
end

BridgeServer.Commands.fuel = function(player, args)
    local kind = tostring(args.kind or "")
    local amount = tonumber(args.amount)
    if amount == nil or amount <= 0 then return end
    if amount > 60 then amount = 60 end
    local _body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if sq == nil then return end
    if kind == "pump" then
        pcall(function()
            local objects = sq:getObjects()
            for i = 0, objects:size() - 1 do
                local o = objects:get(i)
                local has = false
                pcall(function() has = o ~= nil and o:hasProperty("fuelAmount") == true end)
                local units = 0
                pcall(function() units = o ~= nil and tonumber(o:getPipedFuelAmount()) or 0 end)
                if has or units > 0 then
                    local left = units - amount
                    if left < 0 then left = 0 end
                    o:setPipedFuelAmount(left)
                    return
                end
            end
        end)
        return
    end
    if kind == "vehicle" then
        local vehicle = nil
        pcall(function() vehicle = getVehicleById(tonumber(args.vehicle) or -1) end)
        if vehicle == nil then return end
        local part = nil
        pcall(function() part = vehicle:getPartById("GasTank") end)
        if part == nil then return end
        pcall(function()
            local left = (tonumber(part:getContainerContentAmount()) or 0) - amount
            if left < 0 then left = 0 end
            part:setContainerContentAmount(left)
            vehicle:transmitPartModData(part)
        end)
    end
end

BridgeServer.Commands.refuelGenerator = function(player, args)
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    local result = { id = args.id, ok = false, added = 0, why = nil, x = args.x, y = args.y, z = args.z }
    local function reply(why, added, ok)
        result.why = why
        result.added = added or 0
        result.ok = ok == true
        sendServerCommand(player, "Bridge", "refuelGeneratorResult", result)
    end
    if body == nil or sq == nil then return reply("nobody", 0, false) end
    local gen = nil
    pcall(function()
        local objects = sq:getObjects()
        for i = 0, objects:size() - 1 do
            local o = objects:get(i)
            if o ~= nil and instanceof(o, "IsoGenerator") then gen = o break end
        end
    end)
    if gen == nil then return reply("gone", 0, false) end
    local want = tonumber(args.amount) or 0
    local free = (tonumber(gen:getMaxFuel()) or 0) - (tonumber(gen:getFuel()) or 0)
    local amount = math.min(want, free)
    if amount <= 0 then return reply("full", 0, true) end
    local before = tonumber(gen:getFuel()) or 0
    local ok, err = pcall(function() gen:setFuel(before + amount) end)
    pcall(function() gen:sync() end)
    local after = tonumber(gen:getFuel()) or before
    local added = math.max(0, after - before)
    if not ok then return reply("error", 0, false) end
    reply(nil, added, added > 0)
end



BridgeServer.Commands.cleanSquare = function(player, args)
    local _body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if sq == nil then
        BridgeServer.log("cleanSquare: no companion/square for " .. tostring(args.x) .. "," .. tostring(args.y)
            .. "," .. tostring(args.z))
        return
    end
    local kind = args.kind
    if kind ~= "blood" and kind ~= "grime" and kind ~= "ashes"
            and kind ~= "glass" and kind ~= "window" and kind ~= "graffiti"
            and kind ~= "vine" then
        BridgeServer.log("cleanSquare: bad kind " .. tostring(kind))
        return
    end
    if BridgeClean == nil then
        BridgeServer.log("cleanSquare: BridgeClean not loaded")
        return
    end


    local ok, err = pcall(function() BridgeClean.applyClean(sq, kind, nil) end)
    if not ok then BridgeServer.log("cleanSquare: applyClean failed: " .. tostring(err)) end
end


BridgeServer.Commands.corpseGrab = function(player, args)
    local who = player:getUsername()
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if body == nil or sq == nil then
        BridgeServer.log("corpseGrab: no companion/square for " .. tostring(args.x) .. "," .. tostring(args.y)
            .. "," .. tostring(args.z))
        return
    end

    if BridgeServer.corpseCarry[who] ~= nil then
        BridgeServer.Commands.corpseDrop(player,
            { x = math.floor(body:getX()), y = math.floor(body:getY()), z = math.floor(body:getZ()) })
    end
    local corpse = BridgeServer.serverCorpseOn(sq, tonumber(args.cx), tonumber(args.cy))
    if corpse == nil then
        BridgeServer.log("corpseGrab: no corpse at " .. tostring(args.x) .. "," .. tostring(args.y) .. "," .. tostring(args.z))
        return
    end
    local item = nil
    pcall(function() item = corpse:getItem() end)
    BridgeServer.corpseCarry[who] = { corpse = corpse, item = item,
        x = sq:getX(), y = sq:getY(), z = sq:getZ() }
    pcall(function() sq:removeCorpse(corpse, false) end)
    BridgeServer.log("corpseGrab: " .. tostring(who) .. " took a body at " .. tostring(args.x) .. "," .. tostring(args.y))
end


BridgeServer.Commands.corpseDrop = function(player, args)
    local who = player:getUsername()
    local carry = BridgeServer.corpseCarry[who]
    if carry == nil then return end
    local _body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if sq == nil then

        BridgeServer.log("corpseDrop: no square for " .. tostring(args.x) .. "," .. tostring(args.y))
        return
    end
    BridgeServer.corpseCarry[who] = nil
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local placed = false
    if carry.corpse ~= nil then
        pcall(function()
            local c = carry.corpse
            c:setX(x + 0.5)
            c:setY(y + 0.5)
            c:setZ(z)
            if c.setSquare ~= nil then c:setSquare(sq) end
            if c.setCurrent ~= nil then c:setCurrent(sq) end
            sq:addCorpse(c, false)
            placed = true
        end)
        if placed then
            pcall(function()
                if carry.corpse.transmitUpdatedSpriteToClients ~= nil then
                    carry.corpse:transmitUpdatedSpriteToClients()
                end
            end)
        end
    end
    if not placed and carry.item ~= nil then
        pcall(function() sq:tryAddCorpseToWorld(carry.item, 0.5, 0.5) placed = true end)
    end
    BridgeServer.log("corpseDrop: " .. tostring(who) .. " placed a body at " .. tostring(x) .. "," .. tostring(y)
        .. (placed and "" or " (failed)"))
end







end

Events.OnGameStart.Add(register)
Events.OnServerStarted.Add(register)
