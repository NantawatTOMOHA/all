if not isServer() then return end

local function register()
    if BridgeServer == nil or BridgeServer.Commands == nil then return end
BridgeServer.Commands.mood = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    if not BridgeData.optionOf(rec, "mood") then return end

    if rec.bodyId == nil and not BridgeServer.inCarWith(player, rec) then return end
    local deltas = nil
    if args.talk ~= nil then
        local id = tostring(args.talk)
        if BridgeMood.TALK[id] == nil then return end

        if BridgeMood.tier(BridgeData.relOf(rec)) == nil then
            sendServerCommand(player, "Bridge", "mood", { talk = id, done = {} })
            return
        end
        local hours = 0
        pcall(function() hours = getGameTime():getWorldAgeHours() end)

        if type(rec.moodTalk) ~= "table" then rec.moodTalk = {} end
        local mine = rec.moodTalk
        local at = mine[id]
        if at ~= nil and hours >= at and hours < at + BridgeMood.TALK_HOURS then
            sendServerCommand(player, "Bridge", "mood", { talk = id, done = {} })
            return
        end
        mine[id] = hours
        deltas = BridgeMood.roll(id)
    else
        local now = BridgeServer.nowMs()
        if now - (BridgeServer.moodAt[who] or 0) < BridgeServer.MOOD_GAP_MS then return end
        BridgeServer.moodAt[who] = now
        deltas = BridgeMood.cleanPresence(args.presence)
    end
    local done, mask = BridgeMood.apply(player, deltas)
    if mask > 0 then pcall(function() syncPlayerStats(player, mask) end) end
    if args.talk ~= nil then
        sendServerCommand(player, "Bridge", "mood", { talk = tostring(args.talk), done = done })
        BridgeServer.log("mood " .. tostring(args.talk) .. " for " .. tostring(who) .. ": " .. BridgeMood.describe(done))
    end
end



BridgeServer.Commands.wakeMood = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    if not BridgeData.optionOf(rec, "mood") then return end
    local tier = args and tostring(args.tier or "") or ""
    if tier ~= "Far" and tier ~= "Near" and tier ~= "Close" then return end
    if rec.bodyId == nil and not BridgeServer.inCarWith(player, rec) then return end
    local now = BridgeServer.nowMs()
    if now - (BridgeServer.wakeAt[who] or 0) < BridgeServer.WAKE_GAP_MS then return end
    BridgeServer.wakeAt[who] = now
    local done, mask = BridgeMood.apply(player, BridgeMood.wakeDeltas(tier))
    if mask > 0 then pcall(function() syncPlayerStats(player, mask) end) end
    BridgeServer.log("wake mood " .. tier .. " for " .. tostring(who) .. ": " .. BridgeMood.describe(done))
end




















































BridgeServer.Commands.say = function(player, args)
    if args.text == nil then return end
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    local text = tostring(args.text)
    if #text > 300 then text = string.sub(text, 1, 300) end

    sendServerCommand("Bridge", "say", { text = text, owner = who, id = rec.bodyId,
        name = BridgeData.nameOf(rec), chat = args.chat ~= false,
        car = (args.car == true and BridgeServer.inCarWith(player, rec)) or nil })
end






BridgeServer.Commands.claimClear = function(player, args)
    local who = player:getUsername()
    local x1, y1, x2, y2 = tonumber(args.x1), tonumber(args.y1), tonumber(args.x2), tonumber(args.y2)
    local function answer(n) sendServerCommand(player, "Bridge", "claimCleared", { n = n }) end
    if x1 == nil or y1 == nil or x2 == nil or y2 == nil or x2 <= x1 or y2 <= y1 or x2 - x1 > 120 or y2 - y1 > 120 then
        return answer(0)
    end
    local px, py = player:getX(), player:getY()
    if px < x1 - 20 or px > x2 + 20 or py < y1 - 20 or py > y2 + 20 then return answer(0) end
    local now = BridgeServer.nowMs()
    if BridgeServer.claimAt[who] ~= nil and now - BridgeServer.claimAt[who] < 10000 then return answer(0) end
    BridgeServer.claimAt[who] = now
    local n = 0
    for other, rec in pairs(BridgeServer.world().players) do
        if other ~= who and rec.bodyId ~= nil then

            local body = BridgeServer.currentBody(other, rec)
            local x, y = nil, nil
            if body ~= nil then pcall(function() x, y = body:getX(), body:getY() end) end
            if x ~= nil and x >= x1 and x < x2 and y >= y1 and y < y2 then
                BridgeServer.removeBody(other, rec)
                BridgeServer.forget(other, rec, "safehouse claim by " .. tostring(who))
                n = n + 1
            end
        end
    end


    if type(args.strays) == "table" then
        for i, id in ipairs(args.strays) do
            if i > 20 then break end
            if BridgeServer.removeStray(tonumber(id), who, x1, y1, x2, y2) then n = n + 1 end
        end
    end
    answer(n)
end





end

Events.OnGameStart.Add(register)
Events.OnServerStarted.Add(register)
