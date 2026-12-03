if not isServer() then return end

local function register()
    if BridgeServer == nil or BridgeServer.Commands == nil then return end
BridgeServer.Commands.petAnimals = function(player, args)
    local who = player:getUsername()
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    local task = tostring(args.task or "pet")
    if task ~= "milk" and task ~= "shear" then task = "pet" end
    local result = { id = args.id, ok = false, why = nil, task = task, opId = args.opId, count = 0 }
    local function reply(why)
        result.why = why
        sendServerCommand(player, "Bridge", "petAnimalsResult", result)
    end
    if body == nil or sq == nil then
        BridgeServer.log("petAnimals: no companion/square for " .. tostring(who))
        return reply("nobody")
    end
    local id = tonumber(args.id)
    if id == nil then return reply("noanimal") end
    local animal = BridgeServer.animalById(id)
    if animal == nil then return reply("noanimal") end

    if task == "pet" then
        local petFn = animal.petAnimal
        if petFn == nil then
            BridgeServer.log("petAnimals: IsoAnimal.petAnimal missing")
            return reply("noapi")
        end
        if BridgeAnimalCare ~= nil and type(BridgeAnimalCare.canPet) == "function" then
            if not BridgeAnimalCare.canPet(animal) then return reply("notready") end
        end
        local d = BridgeServer.animalReach(player, body, args, animal)
        if d > 6 then
            BridgeServer.log(string.format("petAnimals: far %s d=%.2f body=%.2f,%.2f animal=%.2f,%.2f id=%s",
                tostring(who), d, body:getX(), body:getY(), animal:getX(), animal:getY(), tostring(id)))
            return reply("far")
        end
        pcall(function() animal:getBehavior():setBlockMovement(true) end)
        local before = nil
        pcall(function() before = animal:getStress() end)
        local ok = BridgeAnimalCare.petNoPlayerXp(animal, player, true)
        local after = nil
        pcall(function() after = animal:getStress() end)
        pcall(function() animal:getBehavior():setBlockMovement(false) end)
        if not ok then
            BridgeServer.log("petAnimals: petAnimal failed for " .. tostring(who))
            return reply("error")
        end
        if BridgeAnimalCare ~= nil and type(BridgeAnimalCare.notePet) == "function" then
            BridgeAnimalCare.notePet(animal)
        end
        result.ok = true
        reply(nil)
        BridgeServer.log(string.format("petAnimals: %s id=%s stress %s->%s d=%.2f",
            tostring(who), tostring(id), tostring(before), tostring(after), d))
        return
    end

    local d = BridgeServer.animalReach(player, body, args, animal)
    if d > 6 then
        BridgeServer.log(string.format("petAnimals: far %s d=%.2f body=%.2f,%.2f animal=%.2f,%.2f id=%s",
            tostring(who), d, body:getX(), body:getY(), animal:getX(), animal:getY(), tostring(id)))
        return reply("far")
    end

    local stress = 0
    pcall(function() stress = tonumber(animal:getStress()) or 0 end)
    if stress > 40 then return reply("notready") end
    local data = nil
    pcall(function() data = animal:getData() end)
    if data == nil then return reply("noapi") end
    local breed = nil
    pcall(function() breed = animal:getBreed() end)
    if breed == nil then pcall(function() breed = data:getBreed() end) end

    if task == "milk" then
        local can, have = false, false
        pcall(function() can = animal:canBeMilked() == true end)
        pcall(function() have = data:canHaveMilk() == true end)
        local qty = 0
        pcall(function() qty = tonumber(data:getMilkQuantity()) or 0 end)
        if not can or not have or qty < 0.1 then return reply("notready") end
        local milkType = nil
        if breed ~= nil then pcall(function() milkType = breed:getMilkType() end) end
        if milkType == nil or milkType == "" then return reply("notready") end
        local took = false
        pcall(function()
            data:setMilkQuantity(math.max(0, qty - 0.1))
            took = true
        end)
        if not took then return reply("error") end
        result.ok = true
        result.count = 1
        result.milkType = tostring(milkType)
        reply(nil)
        BridgeServer.log(string.format("petAnimals milk: %s id=%s qty=%.2f type=%s",
            tostring(who), tostring(id), qty, tostring(milkType)))
        return
    end

    local canShear = false
    pcall(function() canShear = animal:canBeSheared() == true end)
    local woolQty = 0
    pcall(function() woolQty = tonumber(data:getWoolQuantity()) or 0 end)
    if not canShear or woolQty < 1 then return reply("notready") end
    local woolType = nil
    if breed ~= nil then pcall(function() woolType = breed:getWoolType() end) end
    if woolType == nil or woolType == "" then woolType = "Base.WoolRaw" end
    local item = nil
    pcall(function() item = instanceItem(woolType) end)
    if item == nil then return reply("noitem") end
    local one = nil
    pcall(function() one = BridgeItems.record(item, true) end)
    if one == nil then return reply("noitem") end
    local rec = BridgeServer.record(who)
    local list = BridgeItems.decode(rec.items or "")
    local flat = {}
    BridgeServer.flatten(one, nil, flat)
    local temp = {}
    for i = 1, #list do temp[i] = list[i] end
    for i = 1, #flat do temp[#temp + 1] = flat[i] end
    local encoded = BridgeItems.encode(temp)
    if BridgeItems.overBlock() or #BridgeItems.decode(encoded) ~= #temp then
        return reply("full")
    end
    local took = false
    pcall(function()
        data:setWoolQuantity(math.max(0, woolQty - 1), true)
        took = true
    end)
    if not took then return reply("error") end
    BridgeItems.set(rec, encoded)
    rec.saved = 1
    rec.iseq = (rec.iseq or 0) + 1
    BridgeServer.transmit()
    local itemId = nil
    pcall(function() itemId = item:getID() end)
    if itemId == nil or itemId == 0 then itemId = -(rec.iseq or 0) end
    BridgeServer.journalNote("G", who, rec, itemId, flat)
    result.ok = true
    result.count = 1
    sendServerCommand(player, "Bridge", "gave",
        { ids = { itemId }, recs = { one }, iseq = rec.iseq, jobDest = "records" })
    reply(nil)
    BridgeServer.log(string.format("petAnimals shear: %s id=%s wool=%.2f type=%s",
        tostring(who), tostring(id), woolQty, tostring(woolType)))
end


BridgeServer.Commands.animalHold = function(player, args)
    local animal = BridgeServer.animalById(tonumber(args.id))
    if animal == nil then return end
    local who = player:getUsername()
    local on = args.on == true
    local action = tostring(args.action or "")
    if on then
        local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
        if body == nil or sq == nil then return end
        if BridgeServer.animalReach(player, body, args, animal) > 6 then return end
        pcall(function() animal:stopAllMovementNow() end)
        pcall(function() animal:setVariable("animalRunning", false) end)
        pcall(function() animal:setVariable("animalSpeed", 0) end)
        pcall(function()
            local b = animal:getBehavior()
            if b ~= nil then b:setBlockMovement(true) end
        end)
        if action == "pet" then
            pcall(function() animal:setVariable("idleAction", "petting") end)
        end
        BridgeServer.animalHolds[animal] = {
            action = action,
            who = who,
            ["until"] = getTimestampMs() + 30000,
        }
    else
        local hold = BridgeServer.animalHolds[animal]
        if hold == nil then return end
        if hold.who ~= nil and hold.who ~= who then return end
        BridgeServer.animalHolds[animal] = nil
        pcall(function()
            local b = animal:getBehavior()
            if b ~= nil then b:setBlockMovement(false) end
        end)
        if hold ~= nil and hold.action == "pet" then
            pcall(function()
                if animal:getVariableString("idleAction") == "petting" then
                    animal:clearVariable("idleAction")
                end
            end)
        end
    end
    sendServerCommand(player, "Bridge", "animalHoldResult",
        { opId = args.opId, ok = true, on = on, id = args.id })
end


BridgeServer.Commands.animalDebug = function(player, args)
    local who = player:getUsername()
    local op = tostring(args.op or "")
    local id = tonumber(args.id)
    if id == nil then return end
    local animal = BridgeServer.animalById(id)
    if animal == nil then return end
    local px, py = player:getX(), player:getY()
    local ax, ay = animal:getX(), animal:getY()
    if (px - ax) ^ 2 + (py - ay) ^ 2 > 225 then return end
    local data = nil
    pcall(function() data = animal:getData() end)
    if data == nil then return end
    if op == "calm" then
        pcall(function() animal:setDebugStress(0) end)
        BridgeServer.log("animalDebug calm id=" .. tostring(id) .. " for " .. tostring(who))
    elseif op == "milk" then
        local max = 0
        pcall(function() max = tonumber(data:getMaxMilk()) or 0 end)
        if max <= 0 then max = 10 end
        pcall(function() data:setMaxMilkActual(max) end)
        pcall(function() data:setMilkQuantity(max) end)
        BridgeServer.log("animalDebug milk " .. tostring(max) .. " id=" .. tostring(id) .. " for " .. tostring(who))
    elseif op == "wool" then
        local max = 0
        pcall(function() max = tonumber(data:getMaxWool()) or 0 end)
        pcall(function() data:setWoolQuantity(max, true) end)
        BridgeServer.log("animalDebug wool " .. tostring(max) .. " id=" .. tostring(id) .. " for " .. tostring(who))
    end
end


BridgeServer.Commands.troughWater = function(player, args)
    local who = player:getUsername()
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    local result = { id = args.id, ok = false, added = 0, why = nil, x = args.x, y = args.y, z = args.z }
    local function reply(why, added, ok)
        result.why = why
        result.added = added or 0
        result.ok = ok == true
        sendServerCommand(player, "Bridge", "troughWaterResult", result)
    end
    if body == nil or sq == nil then
        BridgeServer.log("troughWater: no companion/square for " .. tostring(who))
        return reply("nobody", 0, false)
    end
    if BridgeServer.actorReach(player, body, args, args.x + 0.5, args.y + 0.5) > 6 then
        BridgeServer.log(string.format("troughWater: far %s body=%.2f,%.2f trough=%s,%s",
            tostring(who), body:getX(), body:getY(), tostring(args.x), tostring(args.y)))
        return reply("far", 0, false)
    end
    local iso = nil
    pcall(function()
        local sq2 = getCell():getGridSquare(args.x, args.y, args.z)
        if sq2 ~= nil then
            local objects = sq2:getObjects()
            if objects ~= nil then
                for i = 0, objects:size() - 1 do
                    local o = objects:get(i)
                    if o ~= nil and instanceof(o, "IsoFeedingTrough") then iso = o break end
                end
            end
        end
    end)
    if iso == nil then
        BridgeServer.log("troughWater: no trough at " .. tostring(args.x) .. "," .. tostring(args.y))
        return reply("gone", 0, false)
    end
    local fc = nil
    pcall(function() fc = iso:getFluidContainer() end)
    if fc == nil then return reply("troughfeed", 0, false) end
    if type(iso.getWater) ~= "function" then
        BridgeServer.log("troughWater: trough at " .. tostring(args.x) .. "," .. tostring(args.y) .. " has no getWater")
        return reply("notready", 0, false)
    end
    local water = tonumber(iso:getWater()) or 0
    local maxWater = tonumber(iso:getMaxWater()) or 0
    local free = math.max(0, maxWater - water)
    local want = math.min(tonumber(args.amount) or 0, free)
    if want <= 0 then
        if maxWater <= 0 then return reply("notready", 0, false) end
        return reply("full", 0, true)
    end
    local before = water
    local fluidType = args.tainted == true and FluidType.TaintedWater or FluidType.Water
    local ok, err = pcall(function() iso:addWater(fluidType, want) end)
    pcall(function() iso:sendSyncEntity(nil) end)
    pcall(function() iso:checkOverlayAfterAnimalEat() end)
    local after = tonumber(iso:getWater()) or before
    local added = math.max(0, after - before)
    if not ok then
        BridgeServer.log("troughWater: addWater failed for " .. tostring(who) .. ": " .. tostring(err))
        return reply("error", 0, false)
    end
    local why = nil
    if added <= 0 then why = "full" end
    reply(why, added, added > 0)
    BridgeServer.log(string.format("troughWater: %s %s,%s asked=%.2f added=%.2f water=%.2f",
        tostring(who), tostring(args.x), tostring(args.y), want, added, after))
end


BridgeServer.Commands.hutchCare = function(player, args)
    local who = player:getUsername()
    local op = tostring(args.op or "")
    local result = { op = op, ok = false, why = nil, count = 0, open = false, hatch = false,
        waterUsed = 0, cleanerUsed = 0, x = args.x, y = args.y, z = args.z }
    local function reply(why, ok)
        result.why = why
        result.ok = ok == true
        sendServerCommand(player, "Bridge", "hutchCareResult", result)
    end
    if op == "debugEggs" or op == "debugDirty" then
        local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
        if x == nil or y == nil then return reply("badargs") end
        z = z or 0
        local px, py = player:getX(), player:getY()
        if (px - x) ^ 2 + (py - y) ^ 2 > 225 then return reply("far") end
        local sq = nil
        pcall(function() sq = getCell():getGridSquare(x, y, z) end)
        local hutch = nil
        pcall(function()
            local h = sq ~= nil and sq:getHutch() or nil
            if h ~= nil then
                local up = h:getHutch()
                hutch = up or h
            end
        end)
        if hutch == nil then return reply("hutch") end
        if op == "debugEggs" then
            local added = 0
            local maxNest = nil
            pcall(function() maxNest = tonumber(hutch:getMaxNestBox()) end)
            if maxNest ~= nil and maxNest >= 0 then
                for i = 0, maxNest do
                    local animal = nil
                    pcall(function() animal = hutch:getAnimalInNestBox(i) end)
                    if animal == nil then
                        local nest = nil
                        pcall(function() nest = hutch:getNestBox(i) end)
                        if nest ~= nil then
                            local before = 0
                            pcall(function() before = tonumber(nest:getEggsNb()) or 0 end)
                            for _ = 1, 2 do
                                local egg = nil
                                pcall(function() egg = instanceItem("Base.Egg") end)
                                if egg ~= nil then
                                    pcall(function() egg:setFertilized(false) end)
                                    pcall(function() nest:addEgg(egg) end)
                                end
                            end
                            local after = before
                            pcall(function() after = tonumber(nest:getEggsNb()) or before end)
                            if after > before then added = added + (after - before) end
                        end
                    end
                end
            end
            pcall(function() hutch:sync() end)
            result.count = added
            BridgeServer.log("hutchCare debugEggs " .. tostring(added) .. " for " .. tostring(who))
            return reply(nil, true)
        end
        pcall(function()
            hutch:setHutchDirt(100)
            hutch:setNestBoxDirt(100)
            hutch:sync()
        end)
        result.count = 1
        BridgeServer.log("hutchCare debugDirty for " .. tostring(who))
        return reply(nil, true)
    end
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if body == nil or sq == nil then
        BridgeServer.log("hutchCare: no companion/square for " .. tostring(who))
        return reply("nobody")
    end
    if BridgeServer.actorReach(player, body, args, args.x + 0.5, args.y + 0.5) > 6 then
        BridgeServer.log("hutchCare: far " .. tostring(who))
        return reply("far")
    end
    local hutch = nil
    pcall(function()
        local h = sq:getHutch()
        if h ~= nil then
            local up = h:getHutch()
            hutch = up or h
        end
    end)
    if hutch == nil then return reply("hutch") end
    pcall(function() result.open = hutch:isOpen() == true end)
    pcall(function() result.hatch = hutch:isEggHatchDoorOpen() == true end)

    if op == "openHatch" then
        pcall(function()
            if hutch:isEggHatchDoorOpen() ~= true then hutch:toggleEggHatchDoor() end
            hutch:sync()
        end)
        pcall(function() result.hatch = hutch:isEggHatchDoorOpen() == true end)
        return reply(nil, true)
    end
    if op == "closeHatch" then
        pcall(function()
            if hutch:isEggHatchDoorOpen() == true then hutch:toggleEggHatchDoor() end
            hutch:sync()
        end)
        pcall(function() result.hatch = hutch:isEggHatchDoorOpen() == true end)
        return reply(nil, true)
    end
    if op == "openDoor" then
        pcall(function()
            if hutch:isOpen() ~= true then hutch:toggleDoor() end
            hutch:sync()
        end)
        pcall(function() result.open = hutch:isOpen() == true end)
        return reply(nil, true)
    end
    if op == "closeDoor" then
        pcall(function()
            if hutch:isOpen() == true then hutch:toggleDoor() end
            hutch:sync()
        end)
        pcall(function() result.open = hutch:isOpen() == true end)
        return reply(nil, true)
    end
    if op == "cleanNest" then
        local before = 0
        pcall(function() before = tonumber(hutch:getNestBoxDirt()) or 0 end)
        pcall(function()
            hutch:setNestBoxDirt(0)
            hutch:sync()
        end)
        result.count = before > 0 and 1 or 0
        return reply(nil, true)
    end
    if op == "cleanFloor" then
        local points = math.floor(tonumber(args.points) or 0)
        local dirt = 0
        pcall(function() dirt = tonumber(hutch:getHutchDirt()) or 0 end)
        if points > dirt then points = dirt end
        if points < 0 then points = 0 end
        if points > 0 then
            pcall(function()
                hutch:setHutchDirt(math.max(0, dirt - points))
                hutch:sync()
            end)
        end
        result.count = points
        return reply(nil, true)
    end
    if op == "eggs" then
        local max = math.floor(tonumber(args.max) or 0)
        if max <= 0 then return reply(nil, true) end
        local rec = BridgeServer.record(who)
        local list = BridgeItems.decode(rec.items or "")
        local entries = {}
        local maxNest = nil
        pcall(function() maxNest = tonumber(hutch:getMaxNestBox()) end)
        if maxNest ~= nil and maxNest >= 0 then
            for i = 0, maxNest do
                local animal = nil
                pcall(function() animal = hutch:getAnimalInNestBox(i) end)
                if animal == nil then
                    local nest = nil
                    pcall(function() nest = hutch:getNestBox(i) end)
                    if nest ~= nil then
                        local n = 0
                        pcall(function() n = tonumber(nest:getEggsNb()) or 0 end)
                        for j = n - 1, 0, -1 do
                            local egg = nil
                            local read = pcall(function() egg = nest:getEgg(j) end)
                            if read and egg ~= nil then
                                local fert = nil
                                pcall(function() fert = egg:isFertilized() == true end)
                                entries[#entries + 1] = { fert = fert == true, nest = nest, index = j }
                            end
                        end
                    end
                end
            end
        end
        local cap = 5
        if BridgeData ~= nil and type(BridgeData.hutchFertCap) == "function" then
            cap = BridgeData.hutchFertCap(rec)
        end
        local picks = {}
        if BridgeData ~= nil and type(BridgeData.hutchEggPlan) == "function" then
            picks = BridgeData.hutchEggPlan(entries, cap)
        end
        if #picks > max then
            local trimmed = {}
            for i = 1, max do trimmed[i] = picks[i] end
            picks = trimmed
        end
        if #picks == 0 then return reply("noeggs", true) end
        local taken = {}
        for i = 1, #picks do
            local egg = nil
            pcall(function() egg = picks[i].nest:removeEgg(picks[i].index) end)
            if egg ~= nil then
                local r = nil
                pcall(function() r = BridgeItems.record(egg, true) end)
                if r ~= nil then
                    taken[#taken + 1] = { egg = egg, rec = r, nest = picks[i].nest }
                else
                    pcall(function() picks[i].nest:addEgg(egg) end)
                end
            end
        end
        if #taken == 0 then return reply("noeggs", true) end
        local temp, flat = {}, {}
        for i = 1, #list do temp[i] = list[i] end
        for i = 1, #taken do
            local added = {}
            BridgeServer.flatten(taken[i].rec, nil, added)
            for j = 1, #added do temp[#temp + 1] = added[j] end
            flat[i] = added
        end
        local items = BridgeItems.encode(temp)
        if BridgeItems.overBlock() or #BridgeItems.decode(items) ~= #temp then
            for i = #taken, 1, -1 do
                pcall(function() taken[i].nest:addEgg(taken[i].egg) end)
            end
            pcall(function() hutch:sync() end)
            return reply("full")
        end
        pcall(function() hutch:sync() end)
        BridgeItems.set(rec, items)
        rec.saved = 1
        rec.iseq = (rec.iseq or 0) + 1
        BridgeServer.transmit()
        local recs, ids = {}, {}
        for i = 1, #taken do
            recs[i] = taken[i].rec
            local id = nil
            pcall(function() id = taken[i].egg:getID() end)
            if id == nil then id = 0 - i end
            ids[i] = id
            BridgeServer.journalNote("G", who, rec, id, flat[i])
        end
        result.count = #taken
        sendServerCommand(player, "Bridge", "gave",
            { ids = ids, recs = recs, iseq = rec.iseq, jobDest = "records" })
        reply(nil, true)
        BridgeServer.log("hutchCare eggs " .. tostring(#taken) .. " for " .. tostring(who))
        return
    end
    return reply("badop")
end


end

Events.OnGameStart.Add(register)
Events.OnServerStarted.Add(register)
