Bridge = Bridge or {}
local CFG = Bridge.CFG
local log = Bridge.log
local vlog = Bridge.vlog
local warn = Bridge.warn
local split = Bridge.split
local decode = Bridge.decode
local dist2d = Bridge.dist2d
local ownerNearBody = Bridge.ownerNearBody
local tail = Bridge.tail
local isFragment = Bridge.isFragment
local sigOf = Bridge.sigOf
local perfAge = Bridge.perfAge
local bodyCacheOn = Bridge.bodyCacheOn
local zombieBodyVar = Bridge.zombieBodyVar
local zombieOutfitId = Bridge.zombieOutfitId
local aliveUncached = Bridge.aliveUncached
local engineState = Bridge.engineState
local traceState = Bridge.traceState
local handProbe = Bridge.handProbe
local probeT = Bridge.probeT
local probeAdd = Bridge.probeAdd
local setWant = Bridge.setWant
local outfitStore = Bridge.outfitStore
local checkInventoryWarning = Bridge.checkInventoryWarning
local updatePlayerBody = Bridge.updatePlayerBody
local carTick = Bridge.carTick
local driveTick = Bridge.driveTick
local function pruneStaleIds(...) return Bridge.pruneStaleIds(...) end

local function claimRect(square)
    local def = nil
    pcall(function() def = square:getBuilding():getDef() end)
    if def == nil then return nil end
    return def:getX() - 2, def:getY() - 2, def:getX2() + 2, def:getY2() + 2
end

function Bridge.claimBlockers(square, playerObj)
    local x1, y1, x2, y2 = claimRect(square)
    if x1 == nil then return nil, 0, 0, {} end
    local function inside(o)
        local x, y = o:getX(), o:getY()
        return x >= x1 and x < x2 and y >= y1 and y < y2
    end
    local mine, others, companions, strays = false, 0, 0, {}
    local cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
    local halfDiag = math.sqrt(((x2 - x1) / 2) ^ 2 + ((y2 - y1) / 2) ^ 2)
    pcall(function()
        local list = nil
        if BridgeZScan ~= nil and type(BridgeZScan.near) == "function" then
            list = BridgeZScan.near(cx, cy, halfDiag + 0.5, { tag = "claim.blockers" })
        end
        if list == nil then list = getCell():getZombieList() end
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and inside(z) and not (BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.is) == "function"
                    and BridgeSeatPuppet.is(z)) then
                local own = z == Bridge.body
                if not own and Bridge.store ~= nil and Bridge.store.bodyId ~= nil then
                    pcall(function() own = z:getPersistentOutfitID() == Bridge.store.bodyId end)
                end
                if own then mine = true
                elseif Bridge.isCompanion(z) then
                    companions = companions + 1
                    local s = Bridge.strays[z]
                    if s ~= nil and #strays < 20 then strays[#strays + 1] = s.pid end
                else others = others + 1 end
            end
        end
    end)
    pcall(function()
        local list = getOnlinePlayers()
        for i = 0, list:size() - 1 do
            local p = list:get(i)
            if p ~= nil and p ~= playerObj and inside(p) then others = others + 1 end
        end
    end)
    return mine, others, companions, strays
end

local function trim(s) return (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) end

function Bridge.claimMenuFix(playerNum, context, worldobjects, test)
    if test or not Bridge.mp or Bridge.claimParked ~= nil then return end
    local opt = context:getOptionFromName(getText("ContextMenu_SafehouseClaim"))
    if opt == nil or not opt.notAvailable or opt.toolTip == nil then return end

    if trim(opt.toolTip.description) ~= trim(getText("IGUI_Safehouse_SomeoneInside")) then return end
    local mine, others, companions = Bridge.claimBlockers(opt.param1, getSpecificPlayer(opt.param2))
    mine = mine == true and Bridge.alive()
    if others > 0 or not (mine or (companions or 0) > 0) then
        log(string.format("claim: building busy, her=%s others=%d companions=%d, left to the game", tostring(mine), others,
            companions or 0))
        return
    end
    opt.notAvailable = false
    opt.toolTip = nil
    opt.onSelect = Bridge.claimSafehouse
    log(string.format("claim: only companions in the building (hers=%s, others' %d), claim option enabled", tostring(mine),
        companions or 0))
end

function Bridge.claimSafehouse(worldobjects, square, player)
    local body = Bridge.body
    if not Bridge.mp or Bridge.claimParked ~= nil then
        return ISWorldObjectContextMenu.onTakeSafeHouse(worldobjects, square, player)
    end


    local x1, y1, x2, y2 = claimRect(square)
    local mine, _, companions, strays = Bridge.claimBlockers(square, getSpecificPlayer(player))

    local own = mine == true and Bridge.alive() and body ~= nil
    if not own and (companions or 0) == 0 then
        return ISWorldObjectContextMenu.onTakeSafeHouse(worldobjects, square, player)
    end
    Bridge.claimParked = { square = square, player = player, since = Bridge.time, own = own,
        wait = (own and 1 or 0) + ((companions or 0) > 0 and 1 or 0) }
    if (companions or 0) > 0 and x1 ~= nil then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "claimClear", { x1 = x1, y1 = y1, x2 = x2, y2 = y2, strays = strays }) end)
        log(string.format("claim: asked the server to take away %d other companions for the claim", companions))
    end
    if own then
        Bridge.saveOutfit()
        local c = Bridge.claimParked
        c.x, c.y, c.z, c.mode = body:getX(), body:getY(), body:getZ(), Bridge.mode
        log(string.format("claim: hiding her at %.2f %.2f for the claim", body:getX(), body:getY()))
        Bridge.despawn()
    end
    Bridge.result = "claim: companions hidden, waiting for the server"
end

function Bridge.claimAnswer()
    local c = Bridge.claimParked
    if c == nil then return end
    c.wait = (c.wait or 1) - 1
    if c.wait <= 0 then Bridge.claimSend() end
end

function Bridge.claimSend()
    local c = Bridge.claimParked
    if c == nil or c.sent ~= nil then return end
    c.sent = Bridge.time
    local playerObj = getSpecificPlayer(c.player)
    local ok, err = pcall(function() sendSafehouseClaim(c.square, playerObj, playerObj:getUsername()) end)
    log("claim: sent " .. (ok and "" or ("failed: " .. tostring(err))))
end

function Bridge.claimReturn(why)
    local at = Bridge.claimParked
    if at == nil then return end
    local res = "already here"
    if at.own == false then
        res = "no own body"
    elseif not Bridge.alive() then
        if at.mode == "follow" then res = Bridge.spawnZombie() else res = Bridge.spawnZombie(at.x, at.y, at.z) end
    end
    Bridge.claimParked = nil
    log("claim: " .. tostring(why) .. ", body back: " .. tostring(res))
    Bridge.result = "claim: " .. tostring(why)
end

function Bridge.claimTick()
    local c = Bridge.claimParked
    if c == nil then return end
    if c.sent == nil then
        if Bridge.time - c.since > CFG.CLAIM_WAIT then Bridge.claimReturn("no reply from the server, claim not sent") end
        return
    end
    local done = false
    pcall(function() done = SafeHouse.getSafeHouse(c.square) ~= nil end)
    if done then
        Bridge.claimReturn("building claimed")
    elseif Bridge.time - c.sent > CFG.CLAIM_WAIT then
        Bridge.claimReturn("claim not confirmed in 3 s")
    end
end

function Bridge.onServerCommand(module, command, args)
    if module ~= "Bridge" then return end
    args = args or {}
    if command == "spawned" then

        if type(args.iseq) == "number" then Bridge.iseq = args.iseq end

        if args.newLife then Bridge.newLifePending = nil end
        Bridge.result = "server spawned body id=" .. tostring(args.id) .. (args.existed and " (existed)" or "")
        log(Bridge.result)

        if args.existed and not Bridge.alive() and not Bridge.bodyInClientList(args.id) then Bridge.lostCall = true end


        if not args.existed and args.id ~= nil then Bridge.askedId, Bridge.askedNext = args.id, nil end
        if args.existed then Bridge.askedNext = nil end
    elseif command == "stale" then

        if type(args) == "table" then
            local parts = {}
            if type(args.items) == "table" then
                for i = 1, #args.items do
                    local it = args.items[i]
                    if type(it) == "table" then
                        parts[#parts + 1] = string.format("id=%s oid=%s at=%s,%s,%s",
                            tostring(it.id), tostring(it.oid), tostring(it.x), tostring(it.y), tostring(it.z))
                    end
                end
            else
                parts[1] = string.format("id=%s oid=%s at=%s,%s,%s",
                    tostring(args.id), tostring(args.oid), tostring(args.x), tostring(args.y), tostring(args.z))
            end
            log("stale from server: " .. tostring(#parts) .. " " .. table.concat(parts, " | "))
        end

        if type(args.items) == "table" then
            local n = 0
            for _, it in ipairs(args.items) do
                if type(it) == "table" then
                    if it.id ~= nil then
                        Bridge.staleIds = Bridge.staleIds or {}
                        Bridge.staleIds[it.id] = Bridge.time
                        pruneStaleIds()
                    end
                    n = n + Bridge.dropStale(it.id, it.oid, it.x, it.y, it.z)
                end
            end
            Bridge.result = "server dropped bodies, removed here: " .. tostring(n)
            log(Bridge.result)
        elseif args.id ~= nil or args.oid ~= nil or args.x ~= nil then
            if args.id ~= nil then
                Bridge.staleIds = Bridge.staleIds or {}
                Bridge.staleIds[args.id] = Bridge.time
                pruneStaleIds()
            end
            local n = Bridge.dropStale(args.id, args.oid, args.x, args.y, args.z)
            Bridge.result = "server dropped body id=" .. tostring(args.id) .. ", removed here: " .. tostring(n)
            log(Bridge.result)
        end
    elseif command == "despawned" then
        Bridge.result = "server despawned body, found=" .. tostring(args.found)
        log(Bridge.result)
        if Bridge.claimParked ~= nil then Bridge.claimAnswer() end
    elseif command == "claimCleared" then
        Bridge.result = "server took away " .. tostring(args.n) .. " companions for the claim"
        log(Bridge.result)
        if Bridge.claimParked ~= nil then Bridge.claimAnswer() end
    elseif command == "error" then
        Bridge.result = "server: " .. tostring(args.text)
        log(Bridge.result)
    elseif command == "genderDenied" then
        local wait = math.max(0, math.floor(tonumber(args.wait) or 0))
        Bridge.genderCooldownUntil = os.time() + wait
        if args.gender ~= nil and Bridge.store ~= nil then
            pcall(function() Bridge.store.gender = BridgeData.cleanGender(args.gender) end)
        end
        Bridge.genderNotice(Bridge.genderGateMessage("block", "cooldown", wait), 600)
        Bridge.result = "gender change denied: " .. tostring(wait) .. "s"
        log(Bridge.result)
    elseif command == "gave" then
        local ok, res = pcall(function() return BridgeInventory.receive(args) end)
        Bridge.result = "gave: " .. tostring(ok and res or ("error " .. tostring(res)))
        log(Bridge.result)
    elseif command == "took" then
        pcall(function() BridgeInventory.took(args) end)
        Bridge.result = "took: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
    elseif command == "look" then
        pcall(function() Bridge.lookSwing(args) end)
    elseif command == "gunResult" then
        pcall(function() BridgeGunfight.onResult(args) end)
    elseif command == "gunReloadResult" then
        pcall(function() BridgeGunfight.onReloadResult(args) end)
    elseif command == "gunFx" then
        pcall(function() BridgeGunfight.onFx(args) end)
    elseif command == "torch" then
        if BridgeTorch ~= nil then pcall(function() BridgeTorch.onServerState(args) end) end
    elseif command == "carSeat" then
        pcall(function() BridgeCar.onSeat(args) end)
    elseif command == "horse" then
        if BridgeHorse ~= nil and type(BridgeHorse.onServerState) == "function" then
            pcall(BridgeHorse.onServerState, args)
        end
    elseif command == "gifted" then
        pcall(function() BridgeSocial.onGifted(args) end)
    elseif command == "mood" then
        pcall(function() BridgeMood.onApplied(args) end)
    elseif command == "giveFailed" then
        pcall(function() BridgeInventory.giveFailed(args) end)
        Bridge.result = "give failed: " .. tostring(args.why)
    elseif command == "harvestCropsResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onResult(args) end) end
        Bridge.result = "harvest: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
    elseif command == "ripenResult" then
        Bridge.result = "ripen: " .. tostring(args.ok) .. " stages=" .. tostring(args.stages)
        log(Bridge.result)
    elseif command == "digFurrowResult" then
        Bridge.result = "dig: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "sowSeedsResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onSowResult(args) end) end
        Bridge.result = "sow: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "sowPacketResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onSowPacketResult(args) end) end
        Bridge.result = "seed packet: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "waterPlantResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onWaterResult(args) end) end
        Bridge.result = "water: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "fertilizePlantResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onFertilizeResult(args) end) end
        Bridge.result = "feed: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "curePlantResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onCureResult(args) end) end
        Bridge.result = "cure: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "petAnimalsResult" then
        if BridgeAnimalCare ~= nil then pcall(function() BridgeAnimalCare.onPetResult(args) end) end
        Bridge.result = "pet: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "troughWaterResult" then
        if BridgeTask ~= nil and type(BridgeTask.troughWaterResult) == "function" then
            pcall(function() BridgeTask.troughWaterResult(args) end)
        end
        Bridge.result = "trough water: " .. tostring(args.ok) .. " " .. tostring(args.added) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "refuelGeneratorResult" then
        if BridgeTask ~= nil and type(BridgeTask.refuelGeneratorResult) == "function" then
            pcall(function() BridgeTask.refuelGeneratorResult(args) end)
        end
        Bridge.result = "refuel: " .. tostring(args.ok) .. " " .. tostring(args.added) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "hutchCareResult" then
        if BridgeTask ~= nil and type(BridgeTask.hutchCareResult) == "function" then
            pcall(function() BridgeTask.hutchCareResult(args) end)
        end
        Bridge.result = "hutch: " .. tostring(args.op) .. " " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "say" and args.text ~= nil then
        local name = args.name or BridgeData.DEFAULT_NAME
        if args.chat ~= false then
            pcall(function()
                local cr, cg, cb = Bridge.speechColor()
                BridgeChat.addLine(name, args.text, cr, cg, cb)
            end)
        elseif args.owner ~= BridgeData.me() then

            local shown = false
            for z, info in pairs(Bridge.bodiesSeen()) do
                local hidden = false
                pcall(function() hidden = z:isInvisible() end)
                if info.who == args.owner and not hidden then
                    local ok = Bridge.speechLineFor(z, args.text, args.id)
                    if ok then
                        local untilMs = getTimestampMs() + Bridge.speechHoldMs()
                        if BridgeName ~= nil then BridgeName.spoke(z, untilMs) end
                        if z == Bridge.body then Bridge.noteSpoken(untilMs) end
                        shown = true
                    end
                end
            end

            if not shown and args.car then
                local line = tostring(name) .. ": " .. tostring(args.text)
                local p = nil
                pcall(function() p = getPlayerFromUsername(args.owner) end)
                if p ~= nil then
                    Bridge.speechLineFor(p, line)
                end
            end
        end
    end
end
