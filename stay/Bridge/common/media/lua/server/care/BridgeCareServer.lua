if not isServer() then return end

local function register()
    if BridgeServer == nil or BridgeServer.Commands == nil then return end
BridgeServer.Commands.care = function(player, args)
    local change = args.change
    if type(change) ~= "table" then return end
    if type(change.we) == "table" then
        if BridgeWoundExpCompat == nil or type(BridgeWoundExpCompat.apply) ~= "function" then return end
        local ok, why = BridgeWoundExpCompat.apply(player, change.we)
        if not ok then
            BridgeServer.log("care we " .. tostring(change.we.op) .. " failed: " .. tostring(why))
            return
        end
        local index = math.floor(tonumber(change.we.part) or -1)
        local part = nil
        if type(BridgeCare) == "table" and type(BridgeCare.part) == "function" then
            part = BridgeCare.part(player, index)
        end
        if part ~= nil and change.we.op == "debride" then
            pcall(function() syncBodyPart(part, 0x00480000) end)
            pcall(function() syncBodyPart(part, 0x40460108) end)
        end
        if change.we.waterId ~= nil then
            local item = nil
            pcall(function()
                item = player:getInventory():getItemWithIDRecursiv(math.floor(tonumber(change.we.waterId) or -1))
            end)
            if item ~= nil then BridgeWoundExpCompat.spendWater(item) end
        end
        if change.we.soapId ~= nil then
            local item = nil
            pcall(function()
                item = player:getInventory():getItemWithIDRecursiv(math.floor(tonumber(change.we.soapId) or -1))
            end)
            if item ~= nil and type(BridgeCare) == "table" and type(BridgeCare.consume) == "function" then
                BridgeCare.consume(item, true)
            end
        end
        if type(BridgeWoundExpCompat.push) == "function" then BridgeWoundExpCompat.push(player) end
        BridgeServer.log("care we " .. tostring(change.we.op) .. " part " .. tostring(change.we.part)
            .. " for " .. tostring(player:getUsername()))
        return
    end
    local returnRec = nil
    if change.kind == "unbandage" and type(BridgeCare) == "table"
            and type(BridgeCare.bandageReturnRecord) == "function" then
        local bp = BridgeCare.part(player, math.floor(tonumber(change.part) or -1))
        if bp ~= nil then returnRec = BridgeCare.bandageReturnRecord(bp) end
    end
    local part, why = BridgeCare.apply(player, change)
    if part == nil then
        BridgeServer.log("care " .. tostring(change.kind) .. " failed: " .. tostring(why))
        return
    end
    pcall(function() syncBodyPart(part, BridgeCare.SYNC[change.kind]) end)
    if returnRec ~= nil then
        local rec = BridgeServer.record(player:getUsername())
        local ok, failWhy = BridgeServer.addHerRecord(player, rec, returnRec, "care unbandage")
        if not ok then
            pcall(function()
                sendServerCommand(player, "Bridge", "giveFailed", { why = failWhy })
            end)
        else
            BridgeServer.log("care unbandage returned " .. tostring(returnRec.t))
        end
    end
    if type(args.items) == "table" then
        for i, id in ipairs(args.items) do
            if i > 2 then break end
            local item = nil
            pcall(function() item = player:getInventory():getItemWithIDRecursiv(math.floor(tonumber(id) or -1)) end)
            if item ~= nil then BridgeCare.consume(item, true) end
        end
    end
    BridgeServer.log("care " .. tostring(change.kind) .. " part " .. tostring(change.part) .. " for " .. tostring(player:getUsername()))
end

end

Events.OnGameStart.Add(register)
Events.OnServerStarted.Add(register)
