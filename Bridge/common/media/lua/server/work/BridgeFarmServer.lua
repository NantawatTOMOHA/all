if not isServer() then return end

local function register()
    if BridgeServer == nil or BridgeServer.Commands == nil then return end
BridgeServer.Commands.clearPlants = function(player, args)
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if body == nil or sq == nil then
        BridgeServer.log("clearPlants: no companion/square for " .. tostring(args.x) .. "," .. tostring(args.y)
            .. "," .. tostring(args.z))
        return
    end
    local kind = args.kind
    if kind ~= "grass" and kind ~= "bush" then
        BridgeServer.log("clearPlants: bad kind " .. tostring(kind))
        return
    end
    if BridgePlants == nil then
        BridgeServer.log("clearPlants: BridgePlants not loaded")
        return
    end
    if kind == "grass" then
        if not BridgePlants.squareGrass(sq) then return end
        if BridgeItems == nil then return end
        local rec = BridgeServer.record(player:getUsername())
        if rec == nil or rec.bodyId == nil then pcall(function() BridgePlants.applyPlant(sq, "grass", nil) end) return end
        local item = nil pcall(function() item = instanceItem("Base.GrassTuft") end) if item == nil and InventoryItemFactory ~= nil then pcall(function() item = InventoryItemFactory.CreateItem("Base.GrassTuft") end) end
        if item == nil then pcall(function() BridgePlants.applyPlant(sq, "grass", nil) end) return end
        pcall(function() item:setCount(ZombRand(2, 4)) end)
        local one = BridgeItems.record(item, true)
        local list = BridgeItems.decode(rec.items or "")
        BridgeServer.flatten(one, nil, list)
        local encoded = BridgeItems.encode(list)
        if BridgeItems.overBlock() or #BridgeItems.decode(encoded) ~= #list then
            BridgeServer.log("clearPlants: snapshot full, clipping skipped") pcall(function() BridgePlants.applyPlant(sq, "grass", nil) end)
            return
        end
        local ok, err = pcall(function() BridgePlants.applyPlant(sq, "grass", nil) end)
        if not ok then
            BridgeServer.log("clearPlants: applyPlant failed: " .. tostring(err))
            return
        end
        BridgeItems.set(rec, encoded)
        rec.iseq = (rec.iseq or 0) + 1
        BridgeServer.transmit()
        sendServerCommand(player, "Bridge", "gave", { id = -rec.iseq, rec = one, iseq = rec.iseq })
        BridgeServer.log("clearPlants: grass clipping for " .. tostring(player:getUsername()))
        return
    end
    local ok, err = pcall(function() BridgePlants.applyPlant(sq, kind, body) end)
    if not ok then BridgeServer.log("clearPlants: applyPlant failed: " .. tostring(err)) end
end


BridgeServer.Commands.harvestCrops = function(player, args)
    local who = player:getUsername()
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if body == nil or sq == nil then
        BridgeServer.log("harvestCrops: no companion/square for " .. tostring(args.x) .. "," .. tostring(args.y)
            .. "," .. tostring(args.z))
        return
    end
    if BridgeGardening == nil or BridgeItems == nil then
        BridgeServer.log("harvestCrops: BridgeGardening not loaded")
        return
    end
    pcall(BridgeGardening.pruneSeen)
    local key = tostring(who) .. "|" .. tostring(args.id)
    local seen = BridgeGardening.serverSeen
    if seen[key] ~= nil then
        BridgeServer.log("harvestCrops: duplicate " .. tostring(args.id))
        sendServerCommand(player, "Bridge", "harvestCropsResult", seen[key])
        return
    end
    local result = { id = args.id, ok = false, why = "gone", xp = 0, x = args.x, y = args.y, z = args.z }
    local plant = BridgeGardening.plantAt(sq, true)
    if plant == nil or not BridgeGardening.canHarvest(plant) then
        result.why = "notripe"
    else
        local rec = BridgeServer.record(who)
        local stored = 0
        local okSkills = pcall(function()
            local skills = BridgeData.skillsOf(rec)
            stored = tonumber(skills.Agriculture) or 0
        end)
        if not okSkills then stored = 0 end
        local skill = 0
        pcall(function() skill = BridgeData.levelFromXp("Agriculture", stored) end)
        local ok, why, xp, recs = BridgeGardening.harvestProduce(plant, skill)
        result.ok = ok == true
        result.why = why
        result.xp = xp or 0
        result.recs = recs or {}
        if ok then
            local list = BridgeItems.decode(rec.items or "")
            local before = #list
            for i = 1, #result.recs do BridgeServer.flatten(result.recs[i], nil, list) end
            local text = BridgeItems.encode(list)
            if #BridgeItems.decode(text) == #list then
                BridgeItems.set(rec, text)
                rec.saved = 1
            else
                BridgeServer.log(string.format("harvestCrops: %s snapshot full, %d BridgeServer.record(s) not stored (was %d)",
                    tostring(who), #list - before, before))
            end
            rec.iseq = (rec.iseq or 0) + 1
            BridgeServer.transmit()
            result.iseq = rec.iseq
        end
    end
    seen[key] = { id = args.id, ok = result.ok, why = result.why, xp = result.xp,
        recs = result.recs, iseq = result.iseq,
        x = result.x, y = result.y, z = result.z, at = BridgeGardening.now() }
    sendServerCommand(player, "Bridge", "harvestCropsResult", seen[key])
    BridgeServer.log(string.format("harvestCrops: %s ok=%s why=%s items=%d", tostring(who),
        tostring(result.ok), tostring(result.why), #(result.recs or {})))
end


BridgeServer.Commands.ripenCrops = function(player, args)
    if BridgeGardening == nil then
        BridgeServer.log("ripenCrops: BridgeGardening not loaded")
        return
    end
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
    if x == nil or y == nil then return end
    z = z or 0
    local px, py = player:getX(), player:getY()
    if (px - x) ^ 2 + (py - y) ^ 2 > 225 then
        BridgeServer.log("ripenCrops: too far for " .. tostring(player:getUsername()))
        return
    end
    local ok, stages = BridgeGardening.ripenAt({ x = x, y = y, z = z }, true)
    sendServerCommand(player, "Bridge", "ripenResult",
        { x = x, y = y, z = z, ok = ok == true, stages = tonumber(stages) or 0 })
    BridgeServer.log(string.format("ripenCrops: %s %d,%d ok=%s stages=%d", tostring(player:getUsername()), x, y,
        tostring(ok == true), tonumber(stages) or 0))
end


BridgeServer.Commands.digFurrow = function(player, args)
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if body == nil or sq == nil then
        BridgeServer.log("digFurrow: no companion/square for " .. tostring(args.x) .. "," .. tostring(args.y))
        return
    end
    if BridgeGardening == nil then
        BridgeServer.log("digFurrow: BridgeGardening not loaded")
        return
    end
    local why = nil
    pcall(function()
        if sq:hasGrave() then why = "grave" end
    end)
    if why == nil then
        local free = false
        pcall(function() free = sq:isFree(false) == true end)
        if not free then why = "blocked" end
    end
    if why == nil then
        local ground = nil
        pcall(function() ground = ISShovelGroundCursor.GetDirtGravelSand(sq) end)
        if ground ~= "dirt" then why = "notdirt" end
    end
    if why == nil then
        local above = false
        pcall(function()
            above = getSandboxOptions():getOptionByName("PlaceDirtAboveground"):getValue() == true
        end)
        if math.floor(sq:getZ()) ~= 0 and not above then why = "aboveground" end
    end
    if why == nil then
        local plant = nil
        pcall(function()
            if SFarmingSystem ~= nil and SFarmingSystem.instance ~= nil then
                plant = SFarmingSystem.instance:getLuaObjectOnSquare(sq)
            end
        end)
        if plant ~= nil then
            local bad = true
            pcall(function() bad = plant.state == "plow" or plant:isAlive() == true end)
            if bad then why = "plant" end
        end
    end
    local ok = false
    if why == nil then
        local done, fail = BridgeGardening.digAt({ x = args.x, y = args.y, z = args.z }, true)
        ok = done == true
        if not ok then why = fail or "error" end
    end
    sendServerCommand(player, "Bridge", "digFurrowResult",
        { x = args.x, y = args.y, z = args.z, ok = ok, why = why })
    BridgeServer.log(string.format("digFurrow: %s %s,%s ok=%s why=%s", tostring(player:getUsername()),
        tostring(args.x), tostring(args.y), tostring(ok), tostring(why)))
end



BridgeServer.Commands.sowSeeds = function(player, args)
    local who = player:getUsername()
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if body == nil or sq == nil then
        BridgeServer.log("sowSeeds: no companion/square for " .. tostring(args.x) .. "," .. tostring(args.y)
            .. "," .. tostring(args.z))
        return
    end
    if BridgeGardening == nil then
        BridgeServer.log("sowSeeds: BridgeGardening not loaded")
        return
    end
    local kind = args.kind
    local result = { x = args.x, y = args.y, z = args.z, ok = false, kind = kind, why = nil }
    local props = nil
    if farming_vegetableconf ~= nil then props = farming_vegetableconf.props end
    local plant = BridgeGardening.plantAt(sq, true)
    local state = nil
    pcall(function() state = plant ~= nil and plant.state or nil end)
    if plant == nil or state ~= "plow" then
        result.why = "noplow"
    elseif type(kind) ~= "string" or props == nil or props[kind] == nil then
        result.why = "badkind"
    else
        local rec = BridgeServer.record(who)
        local stored = 0
        pcall(function()
            local skills = BridgeData.skillsOf(rec)
            stored = tonumber(skills.Agriculture) or 0
        end)
        local skill = 0
        pcall(function() skill = BridgeData.levelFromXp("Agriculture", stored) end)
        local ok, err = pcall(function()
            plant:seed(kind, skill)
            if isClient() then
                plant.owner = player:getOnlineID()
            else
                plant.owner = player:getPlayerNum()
            end
            plant:saveData()
        end)
        result.ok = ok == true
        if not ok then
            result.why = "error"
            BridgeServer.log("sowSeeds: seed failed for " .. tostring(who) .. ": " .. tostring(err))
        end
    end
    sendServerCommand(player, "Bridge", "sowSeedsResult", result)
    BridgeServer.log(string.format("sowSeeds: %s %s,%s kind=%s ok=%s why=%s", tostring(who),
        tostring(args.x), tostring(args.y), tostring(kind), tostring(result.ok), tostring(result.why)))
end


BridgeServer.Commands.waterPlants = function(player, args)
    local who = player:getUsername()
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    local result = { x = args.x, y = args.y, z = args.z, uses = args.uses, ok = false, why = nil }
    local function reply(why)
        result.why = why
        sendServerCommand(player, "Bridge", "waterPlantResult", result)
    end
    if body == nil or sq == nil then
        BridgeServer.log("waterPlants: no companion/square for " .. tostring(who))
        return reply("nobody")
    end
    if BridgeGardening == nil then return reply("notloaded") end
    local uses = math.floor(tonumber(args.uses) or 0)
    if uses < 1 then uses = 1 end
    if uses > 10 then uses = 10 end
    result.uses = uses
    local plant = BridgeGardening.plantAt(sq, true)
    local seed, alive = nil, false
    pcall(function()
        seed = plant ~= nil and plant.typeOfSeed or nil
        alive = plant ~= nil and plant:isAlive() == true
    end)
    if plant == nil or seed == nil or seed == "none" or not alive then return reply("noplant") end
    local ok, err = pcall(function() plant:water(nil, uses) end)
    if ok then pcall(function() plant:saveData() end) end
    result.ok = ok == true
    if not ok then
        BridgeServer.log("waterPlants: water failed for " .. tostring(who) .. ": " .. tostring(err))
        return reply("error")
    end
    reply(nil)
    BridgeServer.log(string.format("waterPlants: %s %s,%s uses=%d", tostring(who), tostring(args.x), tostring(args.y), uses))
end


BridgeServer.Commands.fertilizePlants = function(player, args)
    local who = player:getUsername()
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    local result = { x = args.x, y = args.y, z = args.z, ok = false, why = nil }
    local function reply(why)
        result.why = why
        sendServerCommand(player, "Bridge", "fertilizePlantResult", result)
    end
    if body == nil or sq == nil then
        BridgeServer.log("fertilizePlants: no companion/square for " .. tostring(who))
        return reply("nobody")
    end
    if BridgeGardening == nil then return reply("notloaded") end
    local compost = args.compost == true
    local plant = BridgeGardening.plantAt(sq, true)
    if plant == nil then return reply("noplant") end
    local okKind = BridgeGardening.feedKindFor(plant, compost, not compost) ~= nil
    if not BridgeGardening.needsFeed(plant) or not okKind then return reply("nofeed") end
    local rec = BridgeServer.record(who)
    local stored = 0
    pcall(function()
        local skills = BridgeData.skillsOf(rec)
        stored = tonumber(skills.Agriculture) or 0
    end)
    local skill = 0
    pcall(function() skill = BridgeData.levelFromXp("Agriculture", stored) end)
    local done, err = pcall(function()
        plant:fertilize({ compost = compost, skill = skill })
    end)
    if not done then
        BridgeServer.log("fertilizePlants: fertilize failed for " .. tostring(who) .. ": " .. tostring(err))
        return reply("error")
    end
    pcall(function() plant:saveData() end)
    result.ok = true
    reply(nil)
    BridgeServer.log(string.format("fertilizePlants: %s %s,%s compost=%s ok=true", tostring(who),
        tostring(args.x), tostring(args.y), tostring(compost)))
end


BridgeServer.Commands.curePlants = function(player, args)
    local who = player:getUsername()
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    local result = { x = args.x, y = args.y, z = args.z, cure = args.cure, ok = false, why = nil }
    local function reply(why)
        result.why = why
        sendServerCommand(player, "Bridge", "curePlantResult", result)
    end
    if body == nil or sq == nil then
        BridgeServer.log("curePlants: no companion/square for " .. tostring(who))
        return reply("nobody")
    end
    if BridgeGardening == nil or BridgeGardening.CURES == nil then return reply("notloaded") end
    local entry = nil
    for i = 1, #BridgeGardening.CURES do
        if BridgeGardening.CURES[i].cure == args.cure then
            entry = BridgeGardening.CURES[i]
            break
        end
    end
    if entry == nil then return reply("badcure") end
    local uses = math.floor(tonumber(args.uses) or 0)
    if uses < 1 then uses = 1 end
    if uses > 10 then uses = 10 end
    result.uses = uses
    local plant = BridgeGardening.plantAt(sq, true)
    if plant == nil then return reply("noplant") end
    local lvl = 0
    pcall(function() lvl = tonumber(plant[entry.lvl]) or 0 end)
    if lvl <= 0 then return reply("nocure") end
    local rec = BridgeServer.record(who)
    local stored = 0
    pcall(function()
        local skills = BridgeData.skillsOf(rec)
        stored = tonumber(skills.Agriculture) or 0
    end)
    local skill = 0
    pcall(function() skill = BridgeData.levelFromXp("Agriculture", stored) end)
    local fn = nil
    pcall(function() fn = plant["cure" .. entry.cure] end)
    if type(fn) ~= "function" then return reply("nocure") end
    local done, err = pcall(fn, plant, nil, uses, skill)
    if not done then
        BridgeServer.log("curePlants: cure failed for " .. tostring(who) .. ": " .. tostring(err))
        return reply("error")
    end
    pcall(function() plant:saveData() end)
    result.ok = true
    reply(nil)
    BridgeServer.log(string.format("curePlants: %s %s,%s cure=%s uses=%d ok=true", tostring(who),
        tostring(args.x), tostring(args.y), tostring(entry.cure), uses))
end


BridgeServer.Commands.openSeedPacket = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    local packetType = args.packetType
    local function reply(ok, why)
        sendServerCommand(player, "Bridge", "sowPacketResult",
            { ok = ok == true, why = why, packet = packetType })
    end
    if BridgeGardening == nil or BridgeItems == nil then return reply(false, "not loaded") end
    local info = BridgeGardening.packetInfo(packetType)
    if info == nil then return reply(false, "bad packet") end
    local seedProbe = instanceItem(info.seed)
    local emptyProbe = instanceItem(info.empty)
    if seedProbe == nil or emptyProbe == nil then return reply(false, "missing item") end
    local list = BridgeItems.decode(rec.items or "")
    local idx = nil
    for i = 1, #list do
        if list[i].t == packetType then idx = i break end
    end
    if idx == nil then return reply(false, "no packet") end
    local trimmed = BridgeServer.removeSubtree(list, idx)
    local recs = {}
    local per = BridgeGardening.SEEDS_PER_PACKET or 5
    for i = 1, per do
        local r = BridgeItems.record(instanceItem(info.seed), true)
        recs[#recs + 1] = r
        BridgeServer.flatten(r, nil, trimmed)
    end
    local emptyRec = BridgeItems.record(instanceItem(info.empty), true)
    recs[#recs + 1] = emptyRec
    BridgeServer.flatten(emptyRec, nil, trimmed)
    local text = BridgeItems.encode(trimmed)
    if BridgeItems.overBlock() then return reply(false, "carrying too much") end
    if #BridgeItems.decode(text) ~= #trimmed then return reply(false, "snapshot full") end
    BridgeItems.set(rec, text)
    rec.saved = 1
    rec.iseq = (rec.iseq or 0) + 1
    local ids = {}
    local base = (rec.iseq or 0) * 1000
    for i = 1, #recs do ids[i] = -(base + i) - 1 end
    BridgeServer.transmit()
    sendServerCommand(player, "Bridge", "gave",
        { ids = ids, recs = recs, token = args.token, iseq = rec.iseq })
    reply(true, nil)
    BridgeServer.log(string.format("openSeedPacket: %s %s into %d seeds", tostring(who), tostring(packetType), per))
end


end

Events.OnGameStart.Add(register)
Events.OnServerStarted.Add(register)
