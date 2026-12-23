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
local function scareVolume(...) return Bridge.scareVolume(...) end

local function itemselftest()
    local fails, checks = {}, 0
    local function check(name, cond)
        checks = checks + 1
        if not cond then fails[#fails + 1] = name end
    end

    local N = 250
    local flat = {}
    for i = 1, N do flat[i] = { t = "Base.Axe", h = 4, c = 2, w = false } end
    local text1 = BridgeItems.encodeOriginal(flat)
    check("flat: one coalesced part", select(2, string.gsub(text1, ",", "")) == 0)
    check("flat: q=" .. N .. " present", string.find(text1, ";q=" .. N, 1, true) ~= nil)
    local got1 = BridgeItems.decode(text1)
    check("flat: decode length " .. #got1, #got1 == N)
    check("flat: re-encode stable", BridgeItems.encode(got1) == BridgeItems.encode(flat))
    local compact1 = BridgeItems.encode(flat)
    check("compact: prefix", string.sub(compact1, 1, 2) == "B2")
    check("compact: roundtrip", #BridgeItems.decode(compact1) == N)

    local mixed = {}
    for _ = 1, 3 do mixed[#mixed + 1] = { t = "Base.Axe", h = 4, c = 2 } end
    mixed[#mixed + 1] = { t = "Base.Hammer", h = 2, c = 3 }
    for _ = 1, 2 do mixed[#mixed + 1] = { t = "Base.Axe", h = 4, c = 2 } end
    local text2 = BridgeItems.encodeOriginal(mixed)
    check("mixed: two runs separated", select(2, string.gsub(text2, ",", "")) == 2)
    local got2 = BridgeItems.decode(text2)
    check("mixed: length", #got2 == #mixed)
    check("mixed: type at 4", got2[4] ~= nil and got2[4].t == "Base.Hammer")
    check("mixed: type at 5", got2[5] ~= nil and got2[5].t == "Base.Axe")
    check("mixed: re-encode stable", BridgeItems.encode(got2) == BridgeItems.encode(mixed))

    local nested = {
        { t = "Base.Bag_BigHikingBag", h = 10, c = 0, w = true },
        { t = "Base.Apple", h = 1, p = 1, c = 0 },
        { t = "Base.Apple", h = 1, p = 1, c = 0 },
        { t = "Base.WaterBottleFull", h = 3, p = 1, c = 0 },
    }
    local got3 = BridgeItems.decode(BridgeItems.encode(nested))
    check("nested: length", #got3 == #nested)
    check("nested: parent p nil", got3[1] ~= nil and got3[1].p == nil)
    check("nested: child p map", got3[2] ~= nil and got3[2].p == 1 and got3[3] ~= nil and got3[3].p == 1 and got3[4] ~= nil and got3[4].p == 1)
    check("nested: re-encode stable", BridgeItems.encode(got3) == BridgeItems.encode(nested))
    if got3[2] ~= nil then
        got3[2].h = 999
        check("nested: expanded clones independent", got3[3] ~= nil and got3[3].h ~= 999)
    end

    local got4 = BridgeItems.decode("Base.Axe;1;5;2;0.1;0.2;0.3;0.5;0.8")
    check("oldfmt: length", #got4 == 1)
    if got4[1] ~= nil then
        check("oldfmt: t", got4[1].t == "Base.Axe")
        check("oldfmt: w", got4[1].w == true)
        check("oldfmt: h", got4[1].h == 5)
        check("oldfmt: c", got4[1].c == 2)
    end

    check("empty: encode", BridgeItems.encode({}) == "")
    check("empty: decode", #BridgeItems.decode("") == 0)

    local shortText = "short inventory"
    check("chunk: short unchanged", BridgeItems.store(shortText) == shortText)
    check("chunk: nil", BridgeItems.store(nil) == nil and BridgeItems.text(nil) == nil)
    local longText = string.rep("a", BridgeItems.CHUNK * 3 + 17)
    local stored = BridgeItems.store(longText)
    check("chunk: long is table", type(stored) == "table" and #stored >= 4)
    check("chunk: roundtrip", BridgeItems.text(stored) == longText)
    local rec = {}
    BridgeItems.set(rec, longText)
    check("chunk: set long", type(rec.items) == "table" and BridgeItems.get(rec) == longText)
    BridgeItems.set(rec, shortText)
    check("chunk: set short", rec.items == shortText)
    check("chunk: decode table", #BridgeItems.decode(stored) == 1)

    local foodRec = { t = "Base.GranolaBar", h = 4, a = 12.5, fp = 0.5 }
    local got5 = BridgeItems.decode(BridgeItems.encode({ foodRec }))
    check("food: length", #got5 == 1)
    check("food: fp kept", got5[1] ~= nil and math.abs((got5[1].fp or 0) - 0.5) < 0.001)
    check("food: re-encode stable", BridgeItems.encode(got5) == BridgeItems.encode({ foodRec }))

    local gotLa = BridgeItems.decode(BridgeItems.encode({ { t = "Base.GranolaBar", h = 4, a = 12.5, la = 321.25, fp = 0.5 } }))
    check("food: la kept", gotLa[1] ~= nil and math.abs((gotLa[1].la or 0) - 321.25) < 0.001)
    check("signature: la ignored",
        BridgeItems.signature({ { t = "Base.GranolaBar", a = 12.5, la = 100 } }) ==
        BridgeItems.signature({ { t = "Base.GranolaBar", a = 12.5, la = 200 } }))

    local gotC = BridgeItems.decode(BridgeItems.encode({ { t = "Base.Axe", h = 4, c = 3 } }))
    check("condition kept", gotC[1] ~= nil and gotC[1].c == 3)

    local gotU = BridgeItems.decode(BridgeItems.encode({ { t = "Base.DuctTape", h = 4, u = 0.4 } }))
    check("uses kept", gotU[1] ~= nil and math.abs((gotU[1].u or 0) - 0.4) < 0.001)

    local probe = nil
    pcall(function() probe = instanceItem("Base.Apple") end)
    local laRead = false
    pcall(function() laRead = probe ~= nil and type(probe:getLastAged()) == "number" end)
    local laWrite = false
    pcall(function() probe:setLastAged(0) laWrite = true end)
    check("food: lastAged API present", laRead and laWrite)

    local savedCap, savedCut = BridgeItems.MAX_LENGTH, BridgeItems.truncated
    BridgeItems.MAX_LENGTH = 40
    local big = {}
    for i = 1, 50 do big[i] = { t = "Base.Item" .. i, h = 4, c = 2 } end
    local ttext = BridgeItems.encode(big)
    local cutFlag = BridgeItems.truncated
    local tgot = BridgeItems.decode(ttext)
    BridgeItems.MAX_LENGTH, BridgeItems.truncated = savedCap, savedCut
    check("trunc: flag set", cutFlag == true)
    check("trunc: fewer than list", #tgot < #big)

    if #fails == 0 then return string.format("itemselftest PASS (%d checks)", checks) end
    return string.format("itemselftest FAIL (%d of %d): %s", #fails, checks, table.concat(fails, "; "))
end

Bridge.itemselftest = itemselftest

function Bridge.run(line)
    local parts = split(line)
    local cmd = parts[2]
    if cmd == nil then return "empty" end
    local dev = BridgeBuild ~= nil and BridgeBuild.test == true
    local devMp = dev and Bridge.mp and CFG.DEV_MP_COMMANDS[cmd] == true
    if not devMp and (Bridge.mp or not dev) and (not CFG.SAFE_COMMANDS[cmd] or (cmd == "call" and parts[3] ~= nil)) then
        return cmd .. (dev and ": not in multiplayer" or ": test build only")
    end

    if cmd == "meet" then
        if BridgeMeet == nil or type(BridgeMeet.run) ~= "function" then return "meet: not loaded" end
        return BridgeMeet.run(parts, line)
    end
    if cmd == "spawn" or cmd == "call" then
        if parts[3] == "player" then return Bridge.spawnPlayer() end
        return Bridge.call()
    end
    if cmd == "goodbye" then return Bridge.goodbye() end
    if cmd == "despawn" then
        pcall(function() Bridge.saveOutfit() end)
        setWant(false)
        Bridge.respawnAt = nil
        Bridge.leaveAt = nil
        Bridge.despawnByCommand = true
        local r = Bridge.despawn()
        Bridge.despawnByCommand = false
        return r
    end
    if cmd == "rest" then return Bridge.setMode("rest") end
    if cmd == "mode" then return Bridge.setMode(parts[3] or "follow") end
    if cmd == "name" then return Bridge.setName(decode(tail(line, 2))) end
    if cmd == "mourn" then return Bridge.mournCommand(parts) end

    if cmd == "talk" then return BridgeSocial.talk(parts[3] or "Chat") end
    if cmd == "ask" then return BridgeSocial.ask() end
    if cmd == "rel" then return BridgeSocial.relCommand(parts[3], parts[4], parts[5]) end
    if cmd == "gift" then return BridgeSocial.giftCommand(parts[3], parts[4], parts[5]) end
    if cmd == "places" then return BridgeCallout.placesCommand(parts[3], parts[4], parts[5]) end
    if cmd == "cities" then return BridgeCallout.citiesCommand(parts[3], parts[4]) end
    if cmd == "home" then return BridgeCallout.homeCommand(parts) end

    if cmd == "corpsespot" then
        local sub = parts[3]
        if sub == "here" then
            local p = BridgeData.owner()
            local sq = p ~= nil and p:getCurrentSquare() or nil
            if sq == nil then return "corpsespot: no square" end
            return Bridge.saveCorpseSpot({ x = sq:getX(), y = sq:getY(), z = sq:getZ() })
        elseif sub == "set" then
            return Bridge.saveCorpseSpot({ x = tonumber(parts[4]), y = tonumber(parts[5]), z = tonumber(parts[6]),
                w = tonumber(parts[7]), h = tonumber(parts[8]) })
        elseif sub == "clear" then
            return Bridge.clearCorpseSpot()
        elseif sub == "status" then
            local spot = BridgeData.corpseSpotOf(Bridge.store)
            if spot == nil then return "corpsespot: none" end
            return string.format("corpsespot: %d,%d z%d %dx%d", spot.x, spot.y, spot.z,
                tonumber(spot.w) or 1, tonumber(spot.h) or 1)
        end
        return "corpsespot: here|set x y z [w h]|clear|status"
    end

    if BridgeAgent ~= nil and BridgeAgent.handles(cmd) then return BridgeAgent.run(cmd, parts, line) end





































    if cmd == "stop" then
        Bridge.follow = false
        Bridge.target = nil
        if BridgeTask ~= nil and BridgeTask.active then BridgeTask.cancel("command") end
        if Bridge.alive() then
            BridgeMove.reset(Bridge.body)
            BridgeFight.reset(Bridge.body)
            pcall(function() Bridge.body:StopAllActionQueueWalking() end)
        end
        return "stopped"
    end
    if cmd == "follow" then
        if parts[3] == "on" then return Bridge.setMode("follow") end
        return Bridge.setMode("wait")
    end
    if cmd == "go" then return Bridge.setMode("follow") end
    if cmd == "wait" then
        local n = tonumber(parts[3])
        if n ~= nil then
            Bridge.cmdWaitUntil = (Bridge.tick or 0) + n
            return "wait " .. n
        end
        if parts[3] == "car" then return "car disabled: crash in engine with body inside" end
        return Bridge.setMode("wait")
    end
    if cmd == "car" then
        if parts[3] == "out" then
            if not Bridge.alive() then return "no body" end
            return BridgeMove.exitCar(Bridge.body)
        end


        local red = BridgeData.owner()
        local car = nil
        pcall(function() car = red:getVehicle() end)
        if car == nil then


            pcall(function()
                local cell, best = getCell(), 10
                local rx, ry, rz = math.floor(red:getX()), math.floor(red:getY()), math.floor(red:getZ())
                for dx = -10, 10 do
                    for dy = -10, 10 do
                        local sq = cell:getGridSquare(rx + dx, ry + dy, rz)
                        local v = sq and sq:getVehicleContainer() or nil
                        if v ~= nil then
                            local d = dist2d(v, red)
                            if d < best then car, best = v, d end
                        end
                    end
                end
            end)
        end
        if car == nil then return "no car within 10 tiles; " .. BridgeCar.describe() end
        if parts[3] == "lock" or parts[3] == "unlock" then
            local lock = parts[3] == "lock"
            if Bridge.mp then
                pcall(function() sendClientCommand(red, "Bridge", "testCar", { v = car:getId(), lock = lock }) end)
                return "asked server to " .. parts[3] .. " passenger doors"
            end
            local n = 0
            pcall(function()
                for i = 1, car:getMaxPassengers() - 1 do
                    local p = car:getPassengerDoor(i)
                    if p ~= nil and p:getDoor() ~= nil then
                        p:getDoor():setLocked(lock)
                        n = n + 1
                    end
                end
            end)
            return parts[3] .. "ed " .. n .. " passenger doors"
        end
        local seats = {}
        pcall(function()
            for _, s in ipairs(BridgeCar.layout(car, nil, nil)) do
                local p = nil
                pcall(function() p = car:getPassengerDoor(s.i) end)
                local lock = false
                pcall(function() lock = p ~= nil and p:getDoor() ~= nil and p:getDoor():isLocked() end)
                seats[#seats + 1] = string.format("%d:%s%s%s%s%s%s", s.i, s.id or "?", s.person and " person" or "",
                    s.items and " items" or "", s.blocked and " wall" or "", s.reserved and " taken" or "", lock and " locked" or "")
            end
        end)
        return string.format("car %s seats [%s]; %s", tostring(car:getId()), table.concat(seats, ", "), BridgeCar.describe())
    end
    if cmd == "sit" then return Bridge.setPose("Sit", nil) end
    if cmd == "sleep" then return Bridge.setPose("Sleep", nil) end
    if cmd == "stand" then return Bridge.setPose(nil) end
    if cmd == "anim" then
        if parts[3] == nil then return "anim needs a name" end
        return Bridge.setPose(parts[3], tonumber(parts[4]) or 4)
    end
    if cmd == "fight" then

        if parts[3] == "tired" then
            BridgeFight.fatigue = math.max(0, math.min(1, tonumber(parts[4]) or 1))
            return "fatigue=" .. tostring(BridgeFight.fatigue)
        end
        BridgeFight.enabled = (parts[3] ~= "off")
        if not BridgeFight.enabled then BridgeFight.reset(Bridge.body) end
        return "fight=" .. tostring(BridgeFight.enabled)
    end
    if cmd == "exhaustion" then
        if BridgeFight == nil or type(BridgeFight.setExhaustion) ~= "function" then return "no fight module" end
        return BridgeFight.setExhaustion(parts[3])
    end
    if cmd == "stamina" then
        if BridgeFight == nil then return "no fight module" end
        local cur = BridgeFight.fatigue or 0
        local function clampf(v) return math.max(0, math.min(1, v)) end
        local a = parts[3]
        if a == nil then
            return string.format("stamina=%.0f%% (fatigue=%.2f)", (1 - cur) * 100, cur)
        end
        local n = tonumber(parts[4]) or 10
        if a == "set" then
            local pct = tonumber(parts[4])
            if pct == nil then return "stamina set needs a percent 0-100" end
            BridgeFight.fatigue = clampf(1 - pct / 100)
        elseif a == "reduce" or a == "lower" or a == "down" or a == "-" then
            BridgeFight.fatigue = clampf(cur + n / 100)
        elseif a == "increase" or a == "raise" or a == "add" or a == "restore" or a == "up" or a == "+" then
            BridgeFight.fatigue = clampf(cur - n / 100)
        else
            local delta = tonumber(a)
            if delta == nil then return "stamina: set <pct> | reduce <n> | increase <n> | <+/-n>" end
            BridgeFight.fatigue = clampf(cur - delta / 100)
        end
        return string.format("stamina=%.0f%% (fatigue=%.2f)", (1 - BridgeFight.fatigue) * 100, BridgeFight.fatigue)
    end
    if cmd == "kills" then
        if BridgeKills == nil then return "no kills module" end
        local sub = parts[3]
        if sub == nil then return "kills=" .. tostring(BridgeKills.count()) end
        if sub == "reset" or sub == "clear" then
            return "kills=" .. tostring(BridgeKills.setCount(0))
        end
        local n = tonumber(parts[4])
        if n == nil then return "kills [[set|add] <n>] | kills reset" end
        if sub == "set" then
            n = BridgeKills.setCount(n)
        elseif sub == "add" then
            n = BridgeKills.setCount(BridgeKills.count() + n)
        else
            return "kills [[set|add] <n>] | kills reset"
        end
        pcall(function() if BridgeCallout ~= nil then BridgeCallout.forceMilestone(n) end end)
        return "kills=" .. tostring(n)
    end
    if cmd == "update" then
        Bridge.manualUpdate = (parts[3] == "on")
        return "manualUpdate=" .. tostring(Bridge.manualUpdate)
    end
    if cmd == "target" then cmd = "goto" end
    if cmd == "tp" then
        local x, y, z = tonumber(parts[3]), tonumber(parts[4]), tonumber(parts[5])
        if x == nil or y == nil then return "tp <x> <y> <z>" end
        if not Bridge.alive() then return "no body" end
        return Bridge.teleportTo(x, y, z or 0)
    end
    if cmd == "ptp" then
        local x, y, z = tonumber(parts[3]), tonumber(parts[4]), tonumber(parts[5])
        if x == nil or y == nil then return "ptp <x> <y> <z>" end
        local red = BridgeData.owner()
        if red == nil then return "no player" end
        pcall(function() red:setX(x) red:setY(y) red:setZ(z or 0) end)
        pcall(function() red:setLastX(x) red:setLastY(y) red:setLastZ(z or 0) end)
        return string.format("player teleported to %.1f,%.1f,%.1f", x, y, z or 0)
    end
    if cmd == "job" then
        if BridgeTask == nil then return "no task module" end
        local kind = parts[3]
        local x, y, z = tonumber(parts[4]), tonumber(parts[5]), tonumber(parts[6])
        if kind == nil or x == nil or y == nil then return "job <kind> <x> <y> <z>" end
        if BridgeTask.kinds == nil or BridgeTask.kinds[kind] == nil then return "job: unknown kind " .. tostring(kind) end
        if not Bridge.alive() then return "no body" end
        return BridgeTask.start(kind, { { x = x, y = y, z = z or 0 } })
    end
    if cmd == "assert" then
        local name = parts[3] or "bestd"
        local st = BridgeRoute ~= nil and BridgeRoute.state or nil
        local target = Bridge.target or (st ~= nil and st.target) or nil
        local body = Bridge.body
        local function dist()
            if body == nil or target == nil then return nil end
            local dx, dy = body:getX() - target.x, body:getY() - target.y
            return math.sqrt(dx * dx + dy * dy)
        end
        if name == "arrived" then
            local d = dist()
            if d == nil then return "assert arrived FAIL no_target" end
            local reach = (st ~= nil and st.spec ~= nil and tonumber(st.spec.reach)) or 0.7
            return string.format("assert arrived %s d=%.2f reach=%.2f", d <= reach and "PASS" or "FAIL", d, reach)
        elseif name == "moving" then
            local ok = BridgeMove ~= nil and BridgeMove.pathing == true and BridgeMove.pathResult == "Working"
            return "assert moving " .. (ok and "PASS" or "FAIL") .. " pathing=" .. tostring(BridgeMove ~= nil and BridgeMove.pathing) .. " res=" .. tostring(BridgeMove ~= nil and BridgeMove.pathResult)
        elseif name == "stuck" then
            local still = st ~= nil and (st.still or 0) or 0
            return string.format("assert stuck %s still=%d", still >= 60 and "PASS" or "FAIL", still)
        elseif name == "nostuck" then
            local still = st ~= nil and (st.still or 0) or 0
            return string.format("assert nostuck %s still=%d", still < 60 and "PASS" or "FAIL", still)
        elseif name == "clear" then
            local ok = (BridgeTask == nil or BridgeTask.active ~= true) and (BridgeMove == nil or BridgeMove.pathing ~= true)
            return "assert clear " .. (ok and "PASS" or "FAIL")
        else
            local d = dist()
            return string.format("assert bestd d=%s bestD=%s dSpot=%s still=%s pathFails=%s",
                d ~= nil and string.format("%.2f", d) or "-", tostring(st ~= nil and st.bestD or nil),
                tostring(st ~= nil and st.dSpot or nil), tostring(st ~= nil and st.still or 0),
                tostring(st ~= nil and st.pathFails or 0))
        end
    end
    if cmd == "scenario" then
        local name = parts[3]
        if name == nil then return "scenario <name>" end
        local reader = getModStorage():reader("bridge/scenario-" .. name .. ".txt")
        if reader == nil then return "scenario: no bridge/scenario-" .. name .. ".txt" end
        local n, firstErr = 0, nil
        while true do
            local line = reader:readLine()
            if line == nil then break end
            line = string.gsub(line, "^%s+", "")
            line = string.gsub(line, "%s+$", "")
            if line ~= "" and string.sub(line, 1, 1) ~= "#" then
                local ok, res = pcall(function() return Bridge.run("0 " .. line) end)
                n = n + 1
                if not ok and firstErr == nil then firstErr = tostring(res) end
            end
        end
        reader:close()
        if firstErr ~= nil then return "scenario " .. name .. ": " .. n .. " commands, error: " .. firstErr end
        return "scenario " .. name .. ": " .. n .. " commands"
    end
    if cmd == "verbose" then
        Bridge.verbose = (parts[3] ~= "off") Bridge.verboseOverride = Bridge.verbose
        return "verbose=" .. tostring(Bridge.verbose)
    end
    if cmd == "goto" then
        local x, y, z = tonumber(parts[3]), tonumber(parts[4]), tonumber(parts[5])
        if x == nil or y == nil then return "goto needs x y z" end
        if not Bridge.alive() then return "no body" end
        Bridge.follow = false
        local target = { x = x, y = y, z = z or 0 }
        local spec = { owner = "goto", body = Bridge.body, target = target, reach = 0.7, onTarget = false }
        local gst = BridgeRoute.request(spec)
        if gst == "walking" then
            BridgeRoute.state.spec = spec
            Bridge.target = target
        end
        BridgeMove.pathing = false
        Bridge.holdPos = nil
        return "going"
    end
    if cmd == "walk" then
        if parts[3] == nil or parts[3] == "auto" then
            BridgeMove.forcedWalk = nil
            return "walkType=auto"
        end
        BridgeMove.forcedWalk = parts[3]
        BridgeMove.walkType = parts[3]
        return "walkType=" .. BridgeMove.walkType
    end
    if cmd == "chop" then
        if BridgeTask == nil then return "no task module" end
        if not Bridge.alive() then return "no body" end
        local red = BridgeData.owner()
        if red == nil then return "no player" end
        local sq = nil
        pcall(function()
            local rx, ry, rz = math.floor(red:getX()), math.floor(red:getY()), math.floor(red:getZ())
            local best, bestD = nil, 100000
            for dx = -12, 12 do
                for dy = -12, 12 do
                    local s = getCell():getGridSquare(rx + dx, ry + dy, rz)
                    if s ~= nil then
                        local t = s:getTree()
                        if t ~= nil and t:getObjectIndex() >= 0 then
                            local d = dx * dx + dy * dy
                            if d < bestD then best, bestD = s, d end
                        end
                    end
                end
            end
            sq = best
        end)
        if sq == nil then return "no tree within 12" end
        return BridgeTask.start("chopTree", { { x = sq:getX(), y = sq:getY(), z = sq:getZ() } })
    end
    if cmd == "say" then return Bridge.say(decode(tail(line, 2))) end
    if cmd == "voice" then return Bridge.voice(parts[3] or "ShoutHey") end
    if cmd == "sound" then return Bridge.soundInfo() end



    if cmd == "alife" then return Bridge.alife(parts) end
    if cmd == "compat" then return Bridge.compat(parts) end
    if cmd == "clean" then
        local killed = 0
        local ok, err = pcall(function()
            local list = getCell():getZombieList()
            local doomed = {}
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= Bridge.body and BridgeInventory.isMarked(z) and not BridgeData.foreign(z) then doomed[#doomed + 1] = z end
            end
            for i = 1, #doomed do
                pcall(function()
                    doomed[i]:removeFromSquare()
                    doomed[i]:removeFromWorld()
                    killed = killed + 1
                end)
            end
        end)
        if not ok then return "clean failed: " .. tostring(err) end
        return "cleaned " .. tostring(killed)
    end



    if cmd == "lose" then
        if not Bridge.mp then return "lose: multiplayer only" end
        local b = Bridge.body
        if b == nil then return "lose: no body" end
        Bridge.body = nil
        Bridge.kind = nil
        pcall(function() Bridge.unhumanize(b) end)
        pcall(function() b:removeFromSquare() end)
        pcall(function() b:removeFromWorld() end)
        log("body object dropped on client only (lose)")
        return "lose: body object removed on client, server keeps id " .. tostring(Bridge.store and Bridge.store.bodyId)
    end
    if cmd == "come" then return Bridge.teleportToRed() end
    if cmd == "knockdown" then
        if Bridge.body == nil then return "knockdown: no body" end
        local ok = false
        pcall(function()
            Bridge.body:setKnockedDown(true)
            Bridge.body:setOnFloor(true)
            Bridge.body:setVariable("BumpAnimFinished", false)
            ok = true
        end)
        if not ok then return "knockdown: failed" end
        Bridge.floorStuck = 0
        Bridge.floorTier = 0
        return "knockdown: on floor"
    end

    if cmd == "keep" then return Bridge.setKeep(parts[3]) end
    if cmd == "far" then return Bridge.setFar(parts[3] == "on") end
    if cmd == "combat" then return Bridge.setCombat(parts[3]) end
    if cmd == "set" then return BridgeMove.set(parts[3], parts[4]) end
    if cmd == "heal" then
        if not Bridge.alive() or Bridge.kind ~= "zombie" then return "no body" end
        if parts[3] == "stop" then BridgeHeal.stop("command") return "heal stopped" end
        if not Bridge.drivable() then return "body driven by another client, heal later" end
        local red = BridgeData.owner()
        if red == nil then return "no player" end
        return "heal: " .. tostring(BridgeHeal.start(Bridge.body, red, true))
    end
    if cmd == "wounds" then
        local red = BridgeData.owner()
        if red == nil then return "no player" end
        return BridgeHeal.describe(BridgeHeal.scan(red))
    end

    if cmd == "shower" then
        if BridgeShower == nil then return "no shower module" end
        local sub = parts[3]
        if sub == "reset" or sub == "clear" then
            BridgeShower.resetCooldown()
            return "shower cooldown cleared"
        end
        if sub == "stop" or sub == "off" or sub == "cancel" then
            return "shower " .. tostring(BridgeShower.stop())
        end
        if sub == "start" then
            return "shower " .. tostring(BridgeShower.startAtNearest())
        end
        local cd = 0
        pcall(function() cd = BridgeShower.cooldownLeft(nil) end)
        local active = BridgeShower.showing() and "yes" or "no"
        local phase = "-"
        if BridgeTask ~= nil and BridgeTask.kind == "shower" then phase = tostring(BridgeTask.showerPhase) end
        return string.format("showering=%s phase=%s cooldown_h=%.1f tabas=%s", active, phase, cd or 0,
            tostring(BridgeShower.isTabas()))
    end

    if cmd == "bath" then
        if BridgeBath == nil then return "no bath module" end
        local sub = parts[3]
        if sub == "reset" or sub == "clear" then
            BridgeShower.resetBathCooldown()
            return "bath cooldown cleared"
        end
        if sub == "stop" or sub == "off" or sub == "cancel" then
            if BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "bath" then
                return "bath " .. tostring(BridgeTask.cancel("command"))
            end
            return "not bathing"
        end
        if sub == "start" then
            local faucet, tub, sq, facing = BridgeBath.findNearest()
            if faucet == nil then return "no bath nearby" end
            return "bath " .. tostring(BridgeBath.startBath(faucet, tub, nil, sq, facing))
        end
        local cd = 0
        pcall(function() cd = BridgeShower.cooldownLeft(nil) end)
        local active = BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "bath" and "yes" or "no"
        local phase = "-"
        if BridgeTask ~= nil and BridgeTask.kind == "bath" then phase = tostring(BridgeTask.bathPhase) end
        return string.format("bathing=%s phase=%s cooldown_h=%.1f tabas=%s", active, phase, cd or 0,
            tostring(BridgeBath.active()))
    end

    if cmd == "exercise" then
        if BridgeExercise == nil then return "no exercise module" end
        local sub = parts[3]
        if sub == "off" or sub == "stop" or sub == "cancel" then
            if BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "exercise" then
                return "exercise " .. tostring(BridgeTask.cancel("menu"))
            end
            return "not exercising"
        end
        if not Bridge.alive() or Bridge.kind ~= "zombie" then return "no body" end
        if sub == "mirror" then return "exercise " .. tostring(BridgeExercise.start(true)) end
        return "exercise " .. tostring(BridgeExercise.start(false))
    end

    if cmd == "endurance" then
        if BridgeExercise == nil then return "no exercise module" end
        local sub = parts[3]
        local cd = 0
        pcall(function() cd = BridgeExercise.cooldownLeft(nil) end)
        if sub == nil or sub == "get" then
            local bank = 0
            pcall(function() if BridgeExercise.bankOf ~= nil then bank = BridgeExercise.bankOf(nil) end end)
            return string.format("stamina=%.2f fatigue=%.3f cooldown_h=%.1f bank=%.3f",
                1 - BridgeExercise.fatigue(), BridgeExercise.fatigue(), cd or 0, bank or 0)
        end
        if sub == "reset" or sub == "clear" then
            pcall(function() if Bridge.store ~= nil then Bridge.store.exerciseUntil = nil end end)
            if Bridge.mp and BridgeData ~= nil and BridgeData.owner ~= nil then
                pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { exerciseUntil = 0 }) end)
            end
            return "cooldown cleared"
        end
        if sub == "set" then
            local v = tonumber(parts[4])
            if v == nil then return "endurance set needs 0-1 (stamina)" end
            pcall(function() BridgeFight.fatigue = math.max(0, math.min(1, 1 - v)) end)
        elseif sub == "add" or sub == "raise" or sub == "up" or sub == "+" then
            pcall(function() BridgeFight.fatigue = math.max(0, (tonumber(BridgeFight.fatigue) or 0) - (tonumber(parts[4]) or 0.1)) end)
        elseif sub == "sub" or sub == "reduce" or sub == "lower" or sub == "down" or sub == "-" then
            pcall(function() BridgeFight.fatigue = math.min(1, (tonumber(BridgeFight.fatigue) or 0) + (tonumber(parts[4]) or 0.1)) end)
        else
            return "endurance [get | set <0-1 stamina> | add <n> | sub <n> | reset]"
        end
        return string.format("stamina=%.2f fatigue=%.3f", 1 - BridgeExercise.fatigue(), BridgeExercise.fatigue())
    end

    if cmd == "skills" then
        if BridgeSkills == nil then return "no skills module" end
        local sub = parts[3]
        if sub == "add" or sub == "give" or sub == "set" then
            local perk = parts[4]
            local value = tonumber(parts[5])
            if perk == nil or value == nil then return "skills " .. sub .. " <Perk> <xp>" end
            if value ~= value or value < 0 or (sub ~= "set" and value <= 0) then
                return "skills " .. sub .. ": xp must be " .. (sub == "set" and ">= 0" or "> 0")
            end
            local s = BridgeSkills.store()
            if s == nil then return "skills " .. sub .. ": no store" end
            local key = nil
            local want = string.lower(tostring(perk))
            for i = 1, #BridgeSkills.TRACKED do
                local k = BridgeSkills.TRACKED[i]
                if string.lower(k) == want then key = k break end
            end
            if key == nil then
                return "skills " .. sub .. ": unknown skill " .. tostring(perk) .. " (" .. table.concat(BridgeSkills.TRACKED, ", ") .. ")"
            end
            local before = tonumber(BridgeSkills.get(key)) or 0
            local after = before
            if sub == "set" then
                local cap = nil
                if BridgeData ~= nil and type(BridgeData.skillCap) == "function" then
                    pcall(function() cap = BridgeData.skillCap(key) end)
                end
                if cap ~= nil and value > cap then value = cap end
                if value > before then
                    after = tonumber(BridgeSkills.add(key, value - before, "command", true, true)) or before
                elseif value < before then
                    s[key] = value
                    BridgeSkills.xpAccum[key] = nil
                    BridgeSkills.dirty = true
                    if key == "Strength" and type(BridgeSkills.applyCarry) == "function" then
                        pcall(BridgeSkills.applyCarry)
                    end
                    after = value
                end
            else
                after = tonumber(BridgeSkills.add(key, value, "command", true, true)) or before
            end
            if type(BridgeSkills.flush) == "function" then pcall(BridgeSkills.flush) end
            return string.format("skills %s %s %.1f -> %.1f L%d", sub, key, before, after, BridgeSkills.level(key))
        end
        local want = {}
        for i = 3, #parts do want[#want + 1] = parts[i] end
        if #want == 0 then want = { "Fitness", "Strength" } end
        local out = {}
        for i = 1, #want do
            local perk = want[i]
            out[#out + 1] = string.format("%s=L%s xp=%.1f", tostring(perk),
                tostring(BridgeSkills.level(perk)), tonumber(BridgeSkills.get(perk)) or 0)
        end
        local ex = ""
        if BridgeExercise ~= nil then
            local c = BridgeExercise.count(Bridge.store)
            ex = string.format(" | conditioning=%s sessions=%d mult=%.2f drain=%.2f", tostring(BridgeExercise.tierLabel(c)),
                c, BridgeExercise.mult(Bridge.store), BridgeExercise.drainMult(Bridge.store))
        end
        local cf = ""
        if BridgeExercise ~= nil and BridgeExercise.catchup ~= nil then
            local a, b = 1, 1
            pcall(function() a = BridgeExercise.catchup("Fitness") end)
            pcall(function() b = BridgeExercise.catchup("Strength") end)
            cf = string.format(" catchup=%.2f/%.2f", a, b)
        end
        return "skills " .. table.concat(out, "; ") .. ex .. cf
    end

    if cmd == "task" then
        if BridgeTask == nil then return "no task module" end
        local line = string.format("active=%s kind=%s state=%s phase=%s info=%s",
            tostring(BridgeTask.active), tostring(BridgeTask.kind), tostring(BridgeTask.state),
            tostring(BridgeTask.phase), tostring(BridgeTask.info))
        if BridgeTask.kind == "exercise" or BridgeTask.exercisePhase ~= nil then
            line = line .. string.format(" ex_phase=%s mirror=%s reps=%s anim=%s", tostring(BridgeTask.exercisePhase),
                tostring(BridgeTask.exerciseMirror), tostring(BridgeTask.exerciseReps), tostring(BridgeTask.exerciseAnim))
        end
        if BridgeExercise ~= nil then
            line = line .. string.format(" stamina=%.2f cd_h=%.1f", 1 - BridgeExercise.fatigue(),
                BridgeExercise.cooldownLeft(nil) or 0)
        end
        if BridgeTask.statusLine ~= nil then
            line = line .. " " .. tostring(BridgeTask.statusLine())
        end
        if BridgeTask.bodyLine ~= nil then
            line = line .. " " .. tostring(BridgeTask.bodyLine())
        end
        return line
    end

    if cmd == "quiet" then
        Bridge.quietLines = parts[3] ~= "off"
        return "quiet " .. tostring(Bridge.quietLines)
    end

    if cmd == "look" or cmd == "take" then
        if BridgeAround == nil then return cmd .. ": not loaded" end
        return BridgeAround.run(cmd, parts)
    end
    if cmd == "doors" then
        local red = BridgeData.owner()
        if red == nil then return "doors: no player" end
        local ok, res = pcall(function() return BridgeMove.doorsNear(red, math.min(60, tonumber(parts[3]) or 30), parts[4]) end)
        return ok and res or ("doors failed: " .. tostring(res))
    end
    if cmd == "trace" then
        BridgeMove.traceUntil = Bridge.tick + (tonumber(parts[3]) or 300)
        return "tracing " .. tostring(BridgeMove.traceUntil - Bridge.tick) .. " ticks"
    end






























    if cmd == "drive" then return Bridge.driveStart(parts[3], parts[4]) end
    if cmd == "status" then return "ok" end
    if cmd == "diag" then
        local mode = parts[3]
        if mode == "on" then Bridge.diagOn = true return "diag on" end
        if mode == "off" then Bridge.diagOn = false return "diag off" end
        if mode == "full" then Bridge.writeState(true) return "diag full written" end
        Bridge.writeState(false)
        return "diag written"
    end
    if cmd == "events" then
        local mode = parts[3]
        if mode == "on" then Bridge.eventsOn = true return "events on" end
        if mode == "off" then Bridge.eventsOn = false Bridge.eventBuf = {} return "events off" end
        return "events on|off"
    end
    if cmd == "logdump" then
        if BridgeLog == nil or type(BridgeLog.dump) ~= "function" then return "logdump: no logger" end
        return BridgeLog.dump()
    end

    if cmd == "mortal" then
        Bridge.mortal = parts[3] == "on"
        return "mortal " .. tostring(Bridge.mortal)
    end

    if cmd == "farmdebug" then
        if BridgeTask == nil then return "farmdebug off (task not loaded)" end
        local mode = parts[3]
        if mode == "on" or mode == "1" or mode == "true" then
            BridgeTask.FARM_DEBUG = true
            return "farmdebug on"
        end
        if mode == "off" or mode == "0" or mode == "false" then
            BridgeTask.FARM_DEBUG = false
            return "farmdebug off"
        end
        return "farmdebug on|off (currently " .. (BridgeTask.FARM_DEBUG == true and "on" or "off") .. ")"
    end

    if cmd == "sq" then
        local x, y = tonumber(parts[3]), tonumber(parts[4])
        local z = tonumber(parts[5]) or math.floor(BridgeData.owner():getZ())
        if x == nil or y == nil then return "sq X Y [Z]" end
        local cell = getCell()
        local s0 = cell:getGridSquare(math.floor(x), math.floor(y), z)
        if s0 == nil then return "no square" end
        local out = { string.format("sq %d,%d free=%s solid=%s", s0:getX(), s0:getY(), tostring(s0:isFree(false)), tostring(s0:isSolid())) }
        local objs = s0:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            local name = "?"
            pcall(function() name = tostring(o:getSprite():getName()) end)
            out[#out + 1] = tostring(o:getObjectName()) .. ":" .. name
        end
        for _, d in ipairs({ { "N", 0, -1 }, { "S", 0, 1 }, { "W", -1, 0 }, { "E", 1, 0 } }) do
            local n = cell:getGridSquare(s0:getX() + d[2], s0:getY() + d[3], z)
            if n ~= nil then
                out[#out + 1] = string.format("%s blocked=%s wall=%s door=%s free=%s", d[1], tostring(s0:isBlockedTo(n)),
                    tostring(s0:isWallTo(n)), tostring(s0:isDoorTo(n)), tostring(n:isFree(false)))
            end
        end
        return table.concat(out, " | ")
    end






    if cmd == "mt" then
        local b = Bridge.body
        if b == nil then return "mt: no body" end
        local sv = SandboxVars ~= nil and SandboxVars.MoreTraits or nil
        if parts[3] == "chance" then
            if sv == nil then return "mt: no More Traits sandbox" end
            sv.ScroungerItemChance = tonumber(parts[4]) or 10
        elseif parts[3] == "flag" then
            b:getModData().bScroungerorIncomprehensiveRolled = (parts[4] == "on") or nil
        elseif parts[3] == "refresh" then
            local loot = getPlayerLoot(0)
            if loot ~= nil then pcall(function() loot:refreshBackpacks() end) end
        elseif parts[3] == "trait" then

            if type(ToadTraitsRegistries) ~= "table" then return "mt: More Traits not active" end
            local ok, err = pcall(function() BridgeData.owner():getCharacterTraits():add(ToadTraitsRegistries.scrounger) end)
            if not ok then return "mt trait failed: " .. tostring(err) end
        end
        local trait, parent = "no More Traits", "?"


        if type(ToadTraitsRegistries) == "table" then
            pcall(function() trait = tostring(BridgeData.owner():hasTrait(ToadTraitsRegistries.scrounger)) end)
        end
        pcall(function() parent = tostring(b:getInventory():getParent() == b) end)
        local counts, list = {}, {}
        local items = b:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local t = items:get(i):getFullType()
            counts[t] = (counts[t] or 0) + 1
        end
        for t, n in pairs(counts) do list[#list + 1] = t .. "=" .. n end
        table.sort(list)
        return string.format("mt scrounger=%s chance=%s flag=%s parentIsBody=%s items=%d [%s]", trait,
            tostring(sv and sv.ScroungerItemChance), tostring(b:getModData().bScroungerorIncomprehensiveRolled), parent,
            items:size(), table.concat(list, " "))
    end


    if cmd == "items" then
        local b = Bridge.body
        if b == nil then return "items: no body" end
        local counts, list, total = {}, {}, 0
        local function walk(inv, prefix, depth)
            local items = inv:getItems()
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                local t = prefix .. tostring(it:getFullType())
                counts[t] = (counts[t] or 0) + 1
                total = total + 1
                if depth < 3 and instanceof(it, "InventoryContainer") then
                    walk(it:getInventory(), tostring(it:getType()) .. "/", depth + 1)
                end
            end
        end
        local ok, err = pcall(function() walk(b:getInventory(), "", 0) end)
        if not ok then return "items failed: " .. tostring(err) end
        for t, n in pairs(counts) do list[#list + 1] = t .. "=" .. n end
        table.sort(list)
        return "items " .. total .. ": " .. table.concat(list, " ")
    end


    if cmd == "itemselftest" then return Bridge.itemselftest() end

    if cmd == "read" then
        if BridgeSkills == nil or type(BridgeSkills.readCommand) ~= "function" then return "read: not loaded" end
        return BridgeSkills.readCommand(parts)
    end

    if cmd == "readselftest" then
        if BridgeSkills == nil or type(BridgeSkills.readselftest) ~= "function" then return "readselftest: not loaded" end
        return BridgeSkills.readselftest()
    end

    if cmd == "eatreset" then
        if BridgeTask == nil or type(BridgeTask.clearEatCooldown) ~= "function" then return "eatreset: not loaded" end
        return BridgeTask.clearEatCooldown()
    end

    if cmd == "sizeselftest" then
        if BridgeSizeMatterCompat == nil or type(BridgeSizeMatterCompat.selftest) ~= "function" then
            return "sizeselftest SKIP (compat not loaded)"
        end
        return BridgeSizeMatterCompat.selftest()
    end

    if cmd == "bathselftest" then
        if BridgeBath == nil then return "bath not loaded" end
        return BridgeBath.selftest()
    end

    if cmd == "homeselftest" then
        if BridgeHome == nil then return "home not loaded" end
        return BridgeHome.selftest()
    end

    if cmd == "choresselftest" then
        if BridgeChores == nil then return "chores not loaded" end
        return BridgeChores.selftest()
    end

    if cmd == "chores" then
        if BridgeChores == nil then return "chores not loaded" end
        return BridgeChores.command(parts)
    end

    if cmd == "depositselftest" then
        if BridgeDeposit == nil then return "deposit not loaded" end
        return BridgeDeposit.selftest()
    end

    if cmd == "gunselftest" then return BridgeGunRules.selftest() end

    if cmd == "targetselftest" then
        if BridgeFight == nil or type(BridgeFight.selftest) ~= "function" then
            return "BridgeFight not loaded"
        end
        return BridgeFight.selftest()
    end

    if cmd == "banditselftest" then
        if BridgeBandits == nil then return "bandits not loaded" end
        return BridgeBandits.selftest()
    end

    if cmd == "loscombatselftest" then
        if BridgeLOSCombat == nil then return "BridgeLOSCombat not loaded" end
        return BridgeLOSCombat.selftest()
    end

    if cmd == "ffselftest" then
        if BridgeFastForward == nil then return "fastforward not loaded" end
        return BridgeFastForward.selftest()
    end

    if cmd == "sleepselftest" then
        if BridgeSleep == nil then return "sleep not loaded" end
        return BridgeSleep.selftest()
    end

    if cmd == "friendselftest" then
        if BridgeData == nil or type(BridgeData.selftest) ~= "function" then return "BridgeData not loaded" end
        return BridgeData.selftest()
    end

    if cmd == "knoxselftest" then
        if BridgeKnoxComp == nil or type(BridgeKnoxComp.selftest) ~= "function" then
            return "BridgeKnoxComp not loaded"
        end
        return BridgeKnoxComp.selftest()
    end

    if cmd == "knoxsurvivorsselftest" then
        if BridgeKnoxSurvivors == nil or type(BridgeKnoxSurvivors.selftest) ~= "function" then
            return "BridgeKnoxSurvivors not loaded"
        end
        return BridgeKnoxSurvivors.selftest()
    end

    if cmd == "questsurvivorsselftest" then
        if BridgeQuestSurvivors == nil or type(BridgeQuestSurvivors.selftest) ~= "function" then
            return "BridgeQuestSurvivors not loaded"
        end
        return BridgeQuestSurvivors.selftest()
    end

    if cmd == "questsurvivors" then
        if BridgeQuestSurvivors == nil or type(BridgeQuestSurvivors.status) ~= "function" then
            return "BridgeQuestSurvivors not loaded"
        end
        return BridgeQuestSurvivors.status()
    end

    if cmd == "livingworldselftest" then
        if BridgeLivingWorld == nil or type(BridgeLivingWorld.selftest) ~= "function" then
            return "livingworldselftest: not loaded"
        end
        return BridgeLivingWorld.selftest()
    end

    if cmd == "theodoreselftest" then
        if BridgeTheodoreCompat == nil or type(BridgeTheodoreCompat.selftest) ~= "function" then
            return "BridgeTheodoreCompat not loaded"
        end
        return BridgeTheodoreCompat.selftest()
    end

    if cmd == "thecompat" then
        if BridgeTHECompat ~= nil and parts[3] == "status"
                and type(BridgeTHECompat.status) == "function" then
            return BridgeTHECompat.status()
        end
        if BridgeTHECompat == nil or type(BridgeTHECompat.selftest) ~= "function" then
            return "BridgeTHECompat not loaded"
        end
        return BridgeTHECompat.selftest()
    end

    if cmd == "sleepfix" then
        if BridgeSleep == nil then return "sleep not loaded" end
        return BridgeSleep.set(parts[3], parts[4])
    end

    if cmd == "guntalk" then
        if BridgeGunTalk == nil then return "guntalk not loaded" end
        local sub = parts[3] or "status"
        if sub == "selftest" then return BridgeGunTalk.selftest() end
        if sub == "audit" then return BridgeGunTalk.audit() end
        if sub ~= "status" then return "guntalk [status | selftest | audit]" end
        return string.format("guntalk band=%s group=%s %s",
            tostring(BridgeGunTalk.band()), tostring(BridgeGunTalk.group()), BridgeGunTalk.audit())
    end

    if cmd == "zsselftest" then
        if BridgeZScan == nil then return "zscan not loaded" end
        return BridgeZScan.selftest()
    end

    if cmd == "gunstate" then
        if BridgeGunfight == nil or type(BridgeGunfight.dump) ~= "function" then return "gunfight not loaded" end
        return BridgeGunfight.dump()
    end

    if cmd == "perf" then
        if BridgePerf == nil then return "perf not loaded" end
        if parts[3] == nil then return BridgePerf.statusText() end
        return BridgePerf.set(parts[3])
    end

    if cmd == "zscan" then
        if BridgeZScan == nil then return "zscan not loaded" end
        local sub = parts[3]
        if sub == nil or sub == "status" then return BridgeZScan.statusText() end
        if sub == "tags" then return BridgeZScan.tagsText() end
        if sub == "why" then return BridgeZScan.whyText(parts[4]) end
        if sub == "near" then return BridgeZScan.debugNear(parts[4], parts[5], parts[6]) end
        if sub == "trace" then return BridgeZScan.trace(parts[4], parts[5]) end
        if sub == "debug" then return BridgeZScan.setDebug(parts[4]) end
        if sub == "on" then return BridgeZScan.setOn(true) end
        if sub == "off" then return BridgeZScan.setOn(false) end
        if sub == "reset" then return BridgeZScan.reset() end
        if sub == "selftest" then return BridgeZScan.selftest() end
        return "zscan status|tags|why|near|trace|debug|on|off|reset|selftest"
    end

    if cmd == "homecache" then
        if BridgeHomeCache == nil then return "homecache not loaded" end
        local sub = parts[3]
        if sub == nil or sub == "status" then return BridgeHomeCache.statusText() end
        if sub == "reset" then return BridgeHomeCache.reset() end
        if sub == "selftest" then return BridgeHomeCache.selftest() end
        return "homecache status|reset|selftest"
    end

    if cmd == "light" then
        if BridgeLight == nil then return "light not loaded" end
        local sub = parts[3]
        if sub == nil or sub == "status" then return BridgeLight.statusText() end
        if sub == "selftest" then return BridgeLight.selftest() end
        return "light status|selftest"
    end

    if cmd == "sight" then
        if BridgeSight == nil then return "sight not loaded" end
        local sub = parts[3]
        if sub == nil or sub == "status" then return BridgeSight.statusText() end
        if sub == "selftest" then return BridgeSight.selftest() end
        return "sight status|selftest"
    end

    if cmd == "menu" then
        getCore():exitToMenu()
        return "exit to menu"
    end

    if Bridge.extraCommands ~= nil then
        local extra = Bridge.extraCommands[cmd]
        if type(extra) == "function" then return extra(parts, line) end
    end
    return "unknown command: " .. tostring(cmd)
end

function Bridge.noFire(body)
    if Bridge.mortal or body == nil then return end
    pcall(function()
        if not body:isOnFire() then return end
        body:StopBurning()
        body:setOnFire(false)
        Bridge.fireOut = (Bridge.fireOut or 0) + 1
    end)
end

local noShootAt = setmetatable({}, { __mode = "k" })

local function noShootTick()
    if Bridge == nil then return end
    if type(Bridge.companionUpdateDue) == "function" then
        local gap = 1
        if type(Bridge.companionUpdateGap) == "function" then
            gap = tonumber(Bridge.companionUpdateGap()) or 1
        end
        if gap < 1 then gap = 1 end
        if not Bridge.companionUpdateDue(Bridge, "noShootNext", gap) then return end
    end
    Bridge.preTicks = (Bridge.preTicks or 0) + 1
    local tick = Bridge.tick or 0

    for z, e in pairs(Bridge.seen) do
        if z ~= Bridge.body and Bridge.time - (e.tick or -9999) <= 120 and noShootAt[z] ~= tick then
            noShootAt[z] = tick
            pcall(function()
                if z:isShootable() then z:setShootable(false) end
                if z:getBallisticsTarget() ~= nil then z:releaseBallisticsTarget() end
            end)
        end
    end
    if Bridge.mortal or not (Bridge.alive() and Bridge.kind == "zombie") then return end
    if noShootAt[Bridge.body] == tick then return end
    noShootAt[Bridge.body] = tick
    pcall(function()
        if Bridge.body:isShootable() then
            Bridge.preWas = (Bridge.preWas or 0) + 1
            Bridge.body:setShootable(false)
        end
    end)




    pcall(function()
        if Bridge.body:getBallisticsTarget() ~= nil then
            Bridge.body:releaseBallisticsTarget()
            Bridge.btOff = (Bridge.btOff or 0) + 1
        end
    end)
end

Bridge.noShootTick = noShootTick

local function noFireTick()
    if not (Bridge.alive() and Bridge.kind == "zombie") then return end
    local body = Bridge.body
    Bridge.noFire(body)
end

local function eachCommand(handler)
    local reader = Bridge.sharedReader(CFG.IN_FILE)
    if reader == nil then return end
    while true do
        local line = reader:readLine()
        if line == nil then reader:close() return end
        line = string.gsub(line, "^%s+", "")
        if line ~= "" then
            local num = tonumber(string.match(line, "^(%d+)"))
            if num ~= nil then
                if handler(num, line) == false then reader:close() return end
            end
        end
    end
end

function Bridge.skipOldCommands()
    local skipped = 0
    local ok, err = pcall(function()
        eachCommand(function(num)
            if num > Bridge.ack then Bridge.ack = num end
            skipped = skipped + 1
        end)
    end)
    if not ok then
        Bridge.result = "skip failed, will retry: " .. tostring(err)
        return
    end
    Bridge.skipped = true
    Bridge.result = "loaded, skipped " .. tostring(skipped) .. " old commands, ack=" .. tostring(Bridge.ack)
    log(Bridge.result)
    Bridge.writeState(false)
end

function Bridge.readCommands()

    if not Bridge.skipped then Bridge.skipOldCommands() return end
    if BridgeAgent ~= nil then pcall(BridgeAgent.poll) end if Bridge.cmdWaitUntil ~= nil and (Bridge.tick or 0) < Bridge.cmdWaitUntil then return end
    local ran = false
    local ok, err = pcall(function()
        eachCommand(function(num, line)
            if num > Bridge.ack then
                ran = true
                Bridge.ack = num
                local okRun, res = pcall(function() return Bridge.run(line) end)
                if not okRun then res = "error: " .. tostring(res) end
                Bridge.result = tostring(num) .. ": " .. tostring(res) if BridgeAgent ~= nil then BridgeAgent.result(num, res) end
                log("cmd " .. tostring(num) .. " -> " .. tostring(res))
                if Bridge.cmdWaitUntil ~= nil and (Bridge.tick or 0) < Bridge.cmdWaitUntil then return false end
            end
        end)
    end)
    if not ok then
        Bridge.result = "read failed: " .. tostring(err)
        ran = true
    end
    if ran and Bridge.lastWriteTick ~= Bridge.tick then Bridge.writeState(false) end
end

function Bridge.diagLines()
    local lines = {}
    local function add(k, v) lines[#lines + 1] = tostring(k) .. "=" .. tostring(v) end
    pcall(function()

        add("tick", Bridge.tick)
        add("ack", Bridge.ack)
        add("result", Bridge.result)
        pcall(function() add("kills", BridgeKills ~= nil and BridgeKills.count() or 0) end)
        add("follow", tostring(Bridge.follow))
        add("mode", Bridge.mode)
        pcall(function()
            local r = BridgeData.relOf(Bridge.store)
            add("rel", string.format("f=%d r=%d days=%d hours=%.1f gain=%d/%d", r.f, r.r, r.days, r.hours, r.gainF, r.gainR))
            add("social", BridgeSocial.info)
            add("moments", BridgeMoments.info)
            add("callout", BridgeCallout.info)
            add("mood", BridgeMood.info)
        end)
        add("pose", Bridge.pose and Bridge.pose.anim or "none")
        pcall(function() add("zscan", BridgeZScan.diagLine()) end)
        add("target", Bridge.target and string.format("%.1f %.1f %.0f", Bridge.target.x, Bridge.target.y, Bridge.target.z) or "none")

        pcall(function() add("car", BridgeCar.describe() .. (Bridge.store and Bridge.store.left and " left=1" or "")) end)

        if BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.diagLine) == "function" then
            pcall(function() add("seat_puppet", BridgeSeatPuppet.diagLine()) end)
        end
        if BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.offsetLines) == "function" then
            pcall(function()
                local list = BridgeSeatPuppet.offsetLines()
                if type(list) == "table" then
                    for _, l in ipairs(list) do lines[#lines + 1] = tostring(l) end
                end
            end)
        end

        add("outfit_guard", string.format("redressed=%d dressed_worn=%s", Bridge.engineRedress or 0, tostring(Bridge.dressedWorn)))

        local red = BridgeData.owner()
        if red ~= nil then
            pcall(function() add("red_wounds", BridgeHeal.describe(BridgeHeal.scan(red))) end)
            add("red_x", string.format("%.2f", red:getX()))
            add("red_y", string.format("%.2f", red:getY()))
            add("red_z", string.format("%.0f", red:getZ()))
            pcall(function() add("red_health", string.format("%.1f", red:getBodyDamage():getOverallBodyHealth())) end)
            pcall(function()
                local s = red:getStats()
                add("red_mood", string.format("bored=%.1f unhappy=%.1f stress=%.3f anger=%.3f pain=%.1f panic=%.1f",
                    s:get(CharacterStat.BOREDOM), s:get(CharacterStat.UNHAPPINESS), s:get(CharacterStat.STRESS),
                    s:get(CharacterStat.ANGER), s:get(CharacterStat.PAIN), s:get(CharacterStat.PANIC)))
            end)
            pcall(function() add("red_running", tostring(red:isRunning() or red:isSprinting())) end)
        else
            add("red_x", "none")
        end

        if Bridge.alive() then
            add("body_alive", 1)
            add("body_kind", tostring(Bridge.kind))
            add("body_x", string.format("%.2f", Bridge.body:getX()))
            add("body_y", string.format("%.2f", Bridge.body:getY()))
            add("body_z", string.format("%.0f", Bridge.body:getZ()))
            pcall(function() add("body_state", tostring(Bridge.body:getActionStateName())) end)
            pcall(function() add("body_bump", tostring(Bridge.body:getBumpType())) end)
            pcall(function() add("body_has_path", tostring(Bridge.body:hasPath())) end)
            pcall(function() add("body_useless", tostring(Bridge.body:isUseless())) end)
            pcall(function() add("sound", BridgeVoice.info(Bridge.body)) end)
            pcall(function() add("voice", BridgeData.voiceText(Bridge.store)) end)
            pcall(function() add("body_health", string.format("%.2f", Bridge.body:getHealth())) end)
            pcall(function()
                if BridgeExercise ~= nil then
                    add("ex_stamina", string.format("%.2f fatigue=%.3f cd_h=%.1f", 1 - BridgeExercise.fatigue(),
                        BridgeExercise.fatigue(), BridgeExercise.cooldownLeft(nil) or 0))
                    local c = BridgeExercise.count(Bridge.store)
                    add("ex_conditioning", string.format("%s sessions=%d mult=%.2f drain=%.2f combat=%s",
                        tostring(BridgeExercise.tierLabel(c)), c, BridgeExercise.mult(Bridge.store),
                        BridgeExercise.drainMult(Bridge.store), tostring(BridgeExercise.combatRecent())))
                end
            end)
            pcall(function()
                if BridgeTask == nil then return end
                if BridgeTask.exercisePhase ~= nil then
                    add("task_ex", string.format("phase=%s mirror=%s reps=%s", tostring(BridgeTask.exercisePhase),
                        tostring(BridgeTask.exerciseMirror), tostring(BridgeTask.exerciseReps)))
                end
            end)
            pcall(function()
                if BridgeSkills ~= nil then
                    add("skills", string.format("Fitness=L%d Strength=L%d",
                        BridgeSkills.level("Fitness"), BridgeSkills.level("Strength")))
                end
            end)
            pcall(function() add("body_shootable", tostring(Bridge.body:isShootable())) end)
            pcall(function() add("body_hands", tostring(Bridge.body:getPrimaryHandItem() and Bridge.body:getPrimaryHandItem():getFullType() or "none")) end)
            pcall(function()
                local s2 = Bridge.body:getSecondaryHandItem()
                add("body_hand2", tostring(s2 and s2:getFullType() or "none"))
            end)
            pcall(function()
                local names = {}
                local at = Bridge.body:getAttachedItems()
                for i = 0, at:size() - 1 do
                    local it = at:getItemByIndex(i)
                    names[#names + 1] = tostring(it and at:getLocation(it)) .. "=" .. tostring(it and it:getFullType())
                end
                add("body_attached", #names > 0 and table.concat(names, ",") or "none")
            end)
            pcall(function() add("body_car", tostring(Bridge.body:getVehicle() ~= nil)) end)
            pcall(function() add("red_car", tostring(red ~= nil and red:getVehicle() ~= nil)) end)
            pcall(function() add("body_items", Bridge.body:getInventory():getItems():size()) end)
            pcall(function() add("body_worn", BridgeInventory.wornList(Bridge.body)) end)
            pcall(function() add("body_invisible", tostring(Bridge.body:isInvisible())) end)
            pcall(function() add("body_outfit", tostring(Bridge.body:getOutfitName())) end)
            pcall(function() add("body_square_ok", tostring(Bridge.body:getSquare() ~= nil)) end)
            pcall(function() add("body_visuals", tostring(Bridge.body:getItemVisuals():size()) .. "/" .. tostring(BridgeInventory.visualCount)) end)
            add("body_walk", BridgeMove.walkType .. " x" .. tostring(BridgeMove.speed) .. " red_moving=" .. tostring(BridgeMove.redMoving) .. " restarts=" .. tostring(BridgeMove.restarts))
            add("body_pathing", tostring(BridgeMove.pathing))
            add("body_moving", tostring(BridgeMove.moving))
            add("path_result", BridgeMove.pathResult)
            pcall(function() add("nav", BridgeRoute.navInfo()) end)
            add("obstacle", BridgeMove.obstacle)
            pcall(function() add("doors", BridgeMove.doorInfo()) end)
            add("fight", tostring(BridgeFight.enabled) .. " " .. BridgeFight.state .. " " .. BridgeFight.info)
            pcall(function() add("gun", tostring(BridgeGunfight.assignedId ~= nil) .. " " .. tostring(BridgeGunfight.info)) end)
            add("task", tostring(BridgeTask ~= nil and BridgeTask.active) .. " " .. tostring(BridgeTask ~= nil and BridgeTask.kind)
                .. " " .. tostring(BridgeTask ~= nil and BridgeTask.phase) .. " " .. tostring(BridgeTask ~= nil and BridgeTask.info or "none"))
            if BridgeChores ~= nil and type(BridgeChores.statusText) == "function" then
                pcall(function() add("chores", BridgeChores.statusText()) end)
            end
            add("fight_target", BridgeFight.targetInfo)
            add("fight_fatigue", string.format("%.2f miss=%.0f crowd=%d", BridgeFight.fatigue or 0, BridgeFight.lastMiss or 0, BridgeFight.crowd or 0))
            add("fight_combat", tostring(BridgeData.combatOf(Bridge.store)) .. " passive=" .. tostring(BridgeFight.mode().passive == true)
                .. " assist_left=" .. tostring(math.max(0, (BridgeFight.playerFightUntil or 0) - (Bridge.time or 0))))
            pcall(function() add("fight_red_attack", "attacking=" .. tostring(red:isAttacking() == true) .. " lastHit=" .. tostring(red:getLastHitCharacter() ~= nil)) end)
            pcall(function() add("fight_near", BridgeFight.nearestInfo(Bridge.body)) end)

            pcall(function() add("heal_wait", tostring(BridgeHeal.waitWhy)) end)
            pcall(function() add("opt_redKit", tostring(BridgeData.optionOf(Bridge.store, "redKit"))) end)
            pcall(function() add("transfer_pending", tostring(BridgeInventory.pendingLogged) .. " " .. tostring(BridgeInventory.pendingWhy)) end)
            add("heal", BridgeHeal.state .. " " .. BridgeHeal.info)
            add("fire_out", tostring(Bridge.fireOut or 0))
            pcall(function() add("body_shoot", tostring(Bridge.body:isShootable())) end)
            add("pre_ticks", tostring(Bridge.preTicks or 0) .. "/" .. tostring(Bridge.preWas or 0))
            add("others_seen", tostring(Bridge.othersNear))
            add("body_seen", tostring(Bridge.bodySeen))
            add("panic_muted", tostring(Bridge.panicSaved ~= nil))
            add("scare", "stopped=" .. tostring(Bridge.scareStopped) .. " played=" .. tostring(Bridge.scareCount) .. " vol=" .. tostring(scareVolume()))
            pcall(function() add("red_visible_z", tostring(red:getStats():getNumVisibleZombies())) end)
            add("zombie_ticks", Bridge.zombieTicks)
            add("walk_60", string.format("%.2f", Bridge.walk60))
            add("red_60", string.format("%.2f", Bridge.red60))
            add("stuck", Bridge.stuckCount)
            add("engine_walk", string.format("%.2f", Bridge.engineWalk))
            add("held", tostring(Bridge.holdPos ~= nil))
            add("seat", BridgeMove.seatInfo or BridgeMove.seatText())
            pcall(function()
                local md = Bridge.store
                if md == nil then add("saved_items", "no store")
                else add("saved_items", tostring(BridgeItems.get(md) or "")) end
                if md == nil then add("items_cut", "0")
                else add("items_cut", tostring(md.cut or 0)) end
            end)
            if red ~= nil then
                add("dist", string.format("%.2f", dist2d(Bridge.body, red)))
            end
        else
            add("body_alive", 0)
        end

        pcall(function()
            local list = getCell():getZombieList()
            local near, mine = 0, 0
            if red ~= nil then
                for i = 0, list:size() - 1 do
                    local z = list:get(i)
                    local dx, dy = z:getX() - red:getX(), z:getY() - red:getY()
                    if math.sqrt(dx * dx + dy * dy) < 15 then
                        near = near + 1
                        if z:getVariableBoolean(CFG.BODY.VAR) then mine = mine + 1 end
                    end
                end
            end
            add("zombies_near", near)
            add("zombies_mine", mine)
            add("zombies_total", list:size())
        end)
        pcall(function() add("world", getWorld():getWorld()) end)

        if Bridge.mp then
            pcall(function()
                local md = Bridge.store
                local info = "no id"
                if md ~= nil and md.bodyId ~= nil then
                    info = "id=" .. tostring(md.bodyId) .. " not in client list, respawn asks=" .. tostring(Bridge.lostTries or 0)
                    local list = getCell():getZombieList()
                    for i = 0, list:size() - 1 do
                        local z = list:get(i)
                        if z ~= nil and z:getPersistentOutfitID() == md.bodyId then
                            local d = red and dist2d(z, red) or -1
                            info = string.format("found d=%.1f remote=%s marked=%s alive=%s", d,
                                tostring(z:isRemoteZombie()), tostring(z:getVariableBoolean(CFG.BODY.VAR)), tostring(z:isAlive()))
                            break
                        end
                    end
                end
                add("mp_body", info)
            end)
        end
        pcall(function() add("game_time", getGameTime():getTimeOfDay()) end)
        pcall(function() add("chat_ready", tostring(BridgeChat ~= nil and BridgeChat.ready)) end)
        pcall(function() add("chat_seq", tostring(BridgeChat and BridgeChat.seq or 0)) end)
        pcall(function()
            local own = BridgeChat ~= nil and BridgeChat.own == true
            local vis = false
            if BridgeChat ~= nil and BridgeChat.visible ~= nil then pcall(function() vis = BridgeChat.visible() == true end) end
            add("speech", string.format("shown=%s where=%s chat_own=%s chat_vis=%s grace=%s",
                tostring(Bridge.lastSpokeShown == true), tostring(Bridge.lastSpokeWhere or "none"),
                tostring(own), tostring(vis),
                tostring(Bridge.speechGraced() == true)) .. " " .. Bridge.speechInfo())
        end)
        pcall(function()
            local hex = ""
            if BridgeChat ~= nil and BridgeChat.toHex ~= nil then
                hex = BridgeChat.toHex(tostring(Bridge.lastSpokeText or ""))
            end
            if #hex > 160 then hex = string.sub(hex, 1, 160) .. "..." end
            add("last_line", hex)
        end)
        pcall(function()
            local cap = BridgeData.VISITED_MAX or 200
            local v = Bridge.store and Bridge.store.visited
            if type(v) ~= "table" then
                add("visited", "0/" .. tostring(cap) .. " told=0")
                add("places", "none")
                return
            end
            local keys, n, told = {}, 0, 0
            for k, e in pairs(v) do
                n = n + 1
                if e ~= nil and e.t then told = told + 1 end
                keys[#keys + 1] = k
            end
            table.sort(keys)
            add("visited", string.format("%d/%d told=%d", n, cap, told))
            local out = {}
            for i = 1, #keys do
                local e = v[keys[i]] or {}
                out[#out + 1] = string.format("%s:%s:%s:%s", tostring(keys[i]),
                    tostring(math.floor(tonumber(e.s) or 0)), (e.t and "1" or "0"), tostring(e.n or "?"))
            end
            add("places", #out > 0 and table.concat(out, ",") or "none")
        end)
        pcall(function()
            if BridgeCallout ~= nil and type(BridgeCallout.homeStatus) == "function" then
                add("home", BridgeCallout.homeStatus())
            end
        end)
        pcall(function()
            if BridgeMeet ~= nil and type(BridgeMeet.diagLine) == "function" then
                add("meet", BridgeMeet.diagLine())
            end
        end)
    end)
    return lines
end

function Bridge.diagCore()
    local lines = {}
    local function add(k, v) lines[#lines + 1] = tostring(k) .. "=" .. tostring(v) end
    pcall(function()
        add("tick", Bridge.tick)
        add("ack", Bridge.ack)
        add("result", Bridge.result)
        add("follow", tostring(Bridge.follow))
        add("mode", Bridge.mode)
        add("pose", Bridge.pose and Bridge.pose.anim or "none")
        add("target", Bridge.target and string.format("%.1f %.1f %.0f", Bridge.target.x, Bridge.target.y, Bridge.target.z) or "none")
        pcall(function() add("car", BridgeCar.describe()) end)
        local red = BridgeData.owner()
        if red ~= nil then
            pcall(function()
                add("red_x", string.format("%.2f", red:getX()))
                add("red_y", string.format("%.2f", red:getY()))
                add("red_z", string.format("%.0f", red:getZ()))
                add("red_health", string.format("%.1f", red:getBodyDamage():getOverallBodyHealth()))
            end)
        else
            add("red_x", "none")
        end
        if Bridge.alive() then
            add("body_alive", 1)
            add("body_kind", tostring(Bridge.kind))
            pcall(function()
                add("body_x", string.format("%.2f", Bridge.body:getX()))
                add("body_y", string.format("%.2f", Bridge.body:getY()))
                add("body_z", string.format("%.0f", Bridge.body:getZ()))
                add("body_state", tostring(Bridge.body:getActionStateName()))
                add("body_bump", tostring(Bridge.body:getBumpType()))
                add("body_health", string.format("%.2f", Bridge.body:getHealth()))
            end)
            add("body_pathing", tostring(BridgeMove.pathing))
            add("body_moving", tostring(BridgeMove.moving))
            add("path_result", BridgeMove.pathResult)
            add("fight", tostring(BridgeFight.enabled) .. " " .. tostring(BridgeFight.state) .. " " .. tostring(BridgeFight.info))
            pcall(function() add("gun", tostring(BridgeGunfight.assignedId ~= nil) .. " " .. tostring(BridgeGunfight.info)) end)
            pcall(function()
                add("task", tostring(BridgeTask ~= nil and BridgeTask.active) .. " "
                    .. tostring(BridgeTask ~= nil and BridgeTask.kind) .. " "
                    .. tostring(BridgeTask ~= nil and BridgeTask.phase) .. " "
                    .. tostring(BridgeTask ~= nil and BridgeTask.info or "none"))
            end)
            add("fight_target", BridgeFight.targetInfo)
            if red ~= nil then pcall(function() add("dist", string.format("%.2f", dist2d(Bridge.body, red))) end) end
        else
            add("body_alive", 0)
        end
    end)
    return lines
end

function Bridge.writeState(full)
    if not Bridge.bridgeOn then return end
    Bridge.lastWriteTick = Bridge.tick
    pcall(function()
        local lines = full and Bridge.diagLines() or Bridge.diagCore()
        local writer = Bridge.sharedWriter(CFG.OUT_FILE)
        for i = 1, #lines do writer:write(lines[i] .. "\r\n") end
        writer:close()
    end)
end

function Bridge.stuckDiagnostics()
    local parts = {}
    local function add(k, v) parts[#parts + 1] = tostring(k) .. "=" .. tostring(v) end
    local body = Bridge.body
    local red = nil
    pcall(function() red = BridgeData ~= nil and BridgeData.owner() or nil end)
    local bx, by, bz = nil, nil, nil
    pcall(function() if body ~= nil then bx, by, bz = body:getX(), body:getY(), body:getZ() end end)
    if bx ~= nil then add("pos", string.format("%.2f,%.2f,%.2f", bx, by, bz or 0)) end
    if red ~= nil then
        local rx, ry, rz = nil, nil, nil
        pcall(function() rx, ry, rz = red:getX(), red:getY(), red:getZ() end)
        if rx ~= nil then
            add("red", string.format("%.2f,%.2f,%.2f", rx, ry, rz or 0))
            if bx ~= nil then
                add("d", string.format("%.2f", math.sqrt((bx - rx) ^ 2 + (by - ry) ^ 2)))
            end
        end
    end
    local st, bump = "", ""
    pcall(function() if body ~= nil then st = tostring(body:getActionStateName()) end end)
    pcall(function() if body ~= nil then bump = tostring(body:getBumpType()) end end)
    add("st", st)
    add("bump", bump)
    if BridgeMove ~= nil then
        add("pathResult", BridgeMove.pathResult)
        add("obstacle", BridgeMove.obstacle)
        add("pathing", BridgeMove.pathing)
        add("moving", BridgeMove.moving)
        add("steering", BridgeMove.steering)
        local g = BridgeMove.goal
        if g ~= nil then
            add("goal", string.format("%.2f,%.2f", tonumber(g.x) or 0, tonumber(g.y) or 0))
            if bx ~= nil then
                add("goalD", string.format("%.2f",
                    math.sqrt(((tonumber(g.x) or bx) - bx) ^ 2 + ((tonumber(g.y) or by) - by) ^ 2)))
            end
            if body ~= nil and type(BridgeMove.aheadText) == "function" then
                local ahead = nil
                pcall(function() ahead = BridgeMove.aheadText(body, g.x, g.y) end)
                if ahead ~= nil then add("ahead", ahead) end
            end
        else
            add("goal", "nil")
        end
        local F = BridgeMove.follow
        if F ~= nil then
            add("fkind", F.kind)
            add("fstuck", F.stuck)
            add("fpathUntil", F.pathUntil)
            add("fnavHold", F.navHoldUntil)
            add("fnavStatus", F.navStatus)
            add("fnavReason", F.navReason)
            if F.nav ~= nil then add("fpathFails", F.nav.pathFails) end
            local at = F.stuckAt
            if at ~= nil then
                add("fstuckAt", string.format("%.2f,%.2f,t%.1f,leave%.1f",
                    at.x or 0, at.y or 0, at.tick or 0, at.leave or 0))
            end
        end
    end
    add("walk60", Bridge.walk60)
    add("red60", Bridge.red60)
    add("engineWalk", Bridge.engineWalk)
    add("stuckCount", Bridge.stuckCount)
    if BridgeFight ~= nil then
        add("fight", BridgeFight.state)
        add("fightTarget", BridgeFight.target ~= nil)
    end
    if BridgeGunfight ~= nil then
        add("gun", BridgeGunfight.state)
        add("gunTarget", BridgeGunfight.target ~= nil)
        add("drawn", BridgeGunfight.drawn)
    end
    if BridgeTask ~= nil then add("task", BridgeTask.active) end
    if BridgeCar ~= nil and type(BridgeCar.busy) == "function" then
        local b = false
        pcall(function() b = BridgeCar.busy() end)
        add("car", b)
    end
    add("t", Bridge.time)
    add("tick", Bridge.tick)
    return table.concat(parts, " ")
end

Bridge.noFireTick = noFireTick

Bridge.skipOldCommands()
