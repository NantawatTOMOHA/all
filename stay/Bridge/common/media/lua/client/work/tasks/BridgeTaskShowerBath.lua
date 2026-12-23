local T = BridgeTask
local K = T.K
local U = T.U

BridgeTask.SHOWER_ENABLED = 1

BridgeTask.SHOWER_ONESHOT_MAX = 6 * K.SECOND

BridgeTask.SHOWER_WASH_HOURS = 30 / 60

BridgeTask.SHOWER_WASH_TICKS = 75 * K.SECOND

BridgeTask.SHOWER_MOUNT_REACH = 0.35

-- Bath/shower approach leeway: the body often stops 1.4-1.7 tiles from the
-- faucet square because the tub edge reroutes it; 1.8 catches it before the reroute.

local APPROACH_LEEWAY = 1.8

local function spendFreeView(sink)
    local tainted = false
    if sink ~= nil then pcall(function() tainted = sink:isTaintedWater() == true end) end
    local view = {}
    view.getFluidAmount = function() return 99999 end
    view.isTaintedWater = function() return tainted end
    view.useFluid = function() return 0 end
    view.getSquare = function() return nil end
    view.transmitModData = function() end
    return view
end

BridgeTask.kinds.shower = {}

BridgeTask.kinds.shower.noTargets = true

BridgeTask.kinds.shower.restoreMode = true

function BridgeTask.kinds.shower.available(body)
    if BridgeTask.SHOWER_ENABLED ~= 1 then return false end
    if BridgeShower == nil or BridgeShower.isTabas == nil then return false end
    local ok = false
    pcall(function() ok = BridgeShower.isTabas() == true end)
    return ok
end

function BridgeTask.kinds.shower.missing(body)
    return nil
end

local function showerSetBump(body, bump)
    pcall(function() body:setVariable("BumpAnimFinished", false) end)
    pcall(function() body:setBumpType(bump) end)
end

local function showerClear(body)
    if body == nil then return end
    pcall(function() body:setVariable("BumpAnimFinished", true) end)
    pcall(function() body:clearVariable("ShowerWashPart") end)
    pcall(function()
        local b = tostring(body:getBumpType())
        if string.sub(b, 1, 6) == "Shower" then body:setBumpType("") end
    end)
end

local function showerWait(body, bump, startAt)
    local cur, fin = "", false
    pcall(function() cur = tostring(body:getBumpType()) end)
    pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
    if cur == bump then BridgeTask.showerSeen = true end
    if fin then
        pcall(function() body:setVariable("BumpAnimFinished", false) end)
        return true
    end
    if BridgeTask.showerSeen and cur ~= bump then return true end
    if startAt ~= nil and (Bridge.time - startAt) * U.ffMult() > (BridgeTask.SHOWER_ONESHOT_MAX or (6 * K.SECOND)) then
        return true
    end
    return false
end

local function showerSquare()
    local t = BridgeTask.showerSq
    if t == nil then
        t = BridgeTask.current
        if t == nil and #BridgeTask.queue > 0 then t = BridgeTask.queue[1] end
    end
    return t
end

local function showerFacingDir()
    if BridgeShower == nil then return "S" end
    return BridgeShower.faceDirName(BridgeTask.showerFacing)
end

local function showerFace(body)
    local dir = nil
    pcall(function() dir = IsoDirections.fromString(showerFacingDir()) end)
    if dir ~= nil then pcall(function() body:faceDirection(dir) end) end
end

local function showerFaceTick(body)
    if BridgeTask.showerFaceAt ~= nil and Bridge.time - BridgeTask.showerFaceAt < 2 then return end
    BridgeTask.showerFaceAt = Bridge.time
    showerFace(body)
end

local function showerSnap(body, x, y, z)
    pcall(function()
        body:setX(x) body:setY(y)
        body:setLastX(x) body:setLastY(y)
        body:setCurrentSquareFromPosition(x, y, z)
        body:setMovingSquareNow()
    end)
end

local function showerFreeSquare(t, body)
    if t == nil then return nil end
    local best, bestScore = nil, nil
    pcall(function()
        local cell = getCell()
        local bx, by = nil, nil
        pcall(function()
            local red = BridgeData ~= nil and BridgeData.owner ~= nil and BridgeData.owner() or nil
            if red ~= nil then bx, by = red:getX(), red:getY() end
        end)
        if bx == nil and body ~= nil then bx, by = body:getX(), body:getY() end
        bx, by = bx or t.x, by or t.y
        for dx = -1, 1 do
            for dy = -1, 1 do
                if not (dx == 0 and dy == 0) then
                    local sq = cell:getGridSquare(t.x + dx, t.y + dy, t.z)
                    if sq ~= nil then
                        local free = false
                        pcall(function() free = Bridge.standSquareOk(sq) == true end)
                        if free then
                            local score = math.abs(bx - (t.x + dx)) + math.abs(by - (t.y + dy))
                            if bestScore == nil or score < bestScore then
                                best, bestScore = { x = t.x + dx, y = t.y + dy, z = t.z }, score
                            end
                        end
                    end
                end
            end
        end
    end)
    return best
end

-- Resolve a walkable floor square beside a fixture (tub/shower), never the
-- fixture tile itself. BridgeDoors.standNear can return the fixture square as a
-- last resort; that square is perimeter-blocked for PathFindBehavior2, so it is
-- rejected here and the scan falls back to showerFreeSquare.
local function fixtureStand(t, body)
    if t == nil then return nil end
    local tsq = nil
    pcall(function() tsq = getCell():getGridSquare(t.x, t.y, t.z) end)
    if tsq == nil then return nil end
    local from = nil
    pcall(function() from = body:getCurrentSquare() end)
    local function ok(sq)
        if sq == nil then return false end
        if sq:getX() == t.x and sq:getY() == t.y and sq:getZ() == t.z then return false end
        local yes = false
        pcall(function() yes = Bridge.standSquareOk(sq, from) == true end)
        return yes
    end
    local stand = nil
    pcall(function()
        if BridgeDoors ~= nil and type(BridgeDoors.standNear) == "function" then
            stand = BridgeDoors.standNear(tsq, body)
        end
    end)
    if ok(stand) then return { x = stand:getX(), y = stand:getY(), z = stand:getZ() } end
    local free = showerFreeSquare(t, body)
    if free ~= nil then
        local sq = nil
        pcall(function() sq = getCell():getGridSquare(free.x, free.y, free.z) end)
        if ok(sq) then return free end
    end
    return nil
end

function BridgeTask.showerDurationHours()
    local v = 30
    if BridgeData ~= nil and type(BridgeData.sandboxNumber) == "function" then
        v = BridgeData.sandboxNumber("ShowerDuration", 30, 15, 120)
    end
    return v / 60
end

function BridgeTask.bathDurationHours()
    local v = 30
    if BridgeData ~= nil and type(BridgeData.sandboxNumber) == "function" then
        v = BridgeData.sandboxNumber("BathDuration", 30, 15, 120)
    end
    return v / 60
end

function BridgeTask.showerWashFrac()
    local start = BridgeTask.showerProgressStart or 0
    if start < 0 then start = 0 elseif start > 1 then start = 1 end
    local share = 1 - start
    if share <= 0 then return 1 end

    local session = nil
    local nowH = nil
    pcall(function() nowH = getGameTime():getWorldAgeHours() end)
    if nowH ~= nil and BridgeTask.showerWashStartH ~= nil then
        local span = BridgeTask.showerDurationHours() * share
        if span <= 0 then return 1 end
        session = (nowH - BridgeTask.showerWashStartH) / span
    elseif BridgeTask.showerWashSince ~= nil then
        local span = BridgeTask.showerDurationHours() * 150 * K.SECOND * share
        if span <= 0 then return 1 end
        session = (Bridge.time - BridgeTask.showerWashSince) * U.ffMult() / span
    end
    if session == nil then session = 0 end
    if session < 0 then session = 0 elseif session > 1 then session = 1 end
    return start + session * share
end

function BridgeTask.bathWashFrac()
    local start = BridgeTask.bathProgressStart or 0
    if start < 0 then start = 0 elseif start > 1 then start = 1 end
    local share = 1 - start
    if share <= 0 then return 1 end

    local session = nil
    local nowH = nil
    pcall(function() nowH = getGameTime():getWorldAgeHours() end)
    if nowH ~= nil and BridgeTask.bathStartH ~= nil then
        local span = BridgeTask.bathDurationHours() * share
        if span <= 0 then return 1 end
        session = (nowH - BridgeTask.bathStartH) / span
    elseif BridgeTask.showerWashSince ~= nil then
        local span = BridgeTask.bathDurationHours() * 150 * K.SECOND * share
        if span <= 0 then return 1 end
        session = (Bridge.time - BridgeTask.showerWashSince) * U.ffMult() / span
    end
    if session == nil then session = 0 end
    if session < 0 then session = 0 elseif session > 1 then session = 1 end
    return start + session * share
end

function BridgeTask.kinds.shower.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    if BridgeTask.SHOWER_ENABLED ~= 1 then return BridgeTask.finish() end
    if BridgeShower == nil then return BridgeTask.finish() end
    if not BridgeShower.isTabas() then
        Bridge.speak("NoWater")
        return BridgeTask.finish()
    end

    local phase = BridgeTask.showerPhase

    if phase == nil then
        local t = showerSquare()
        if t == nil then return BridgeTask.finish() end
        BridgeTask.showerSq = { x = t.x, y = t.y, z = t.z }

        local startP = BridgeShower.progress(Bridge.store)
        if startP >= 1 then startP = 0 end
        BridgeTask.showerProgressStart = startP
        BridgeTask.showerProgressTotal = startP
        local waterShare = 1 - startP
        if waterShare < 0.05 then waterShare = 0.05 end

        BridgeTask.showerSink = nil
        pcall(function() BridgeTask.showerSink = BridgeShower.waterSink(BridgeTask.showerObj) end)
        BridgeTask.showerWaterUsed = 0
        BridgeTask.showerWaterAt = nil
        BridgeTask.showerWaterDry = nil
        BridgeTask.showerWaterTotal = nil
        if BridgeTask.showerSink ~= nil then
            if BridgeShower.waterAvailable(BridgeTask.showerSink) < 1 then
                Bridge.speak("NoWater")
                return BridgeTask.finish()
            end
            local full = BridgeShower.waterUsage()
            BridgeTask.showerWaterTotal = math.max(0, math.floor(full * waterShare + 0.5))
        end

        pcall(function() if BridgeEquip ~= nil and BridgeEquip.close ~= nil then BridgeEquip.close() end end)

        local snapOk = false
        pcall(function() snapOk = BridgeShower.snapshotOutfit(body) end)
        if not snapOk then
            U.log("shower: outfit snapshot failed, not undressing")
            return BridgeTask.finish()
        end
        BridgeTask.showerStand = fixtureStand(BridgeTask.showerSq, body)
        if BridgeTask.showerStand ~= nil then
            U.log(string.format("shower: stand square %d,%d for fixture %d,%d",
                BridgeTask.showerStand.x, BridgeTask.showerStand.y,
                BridgeTask.showerSq.x, BridgeTask.showerSq.y))
        else
            U.log("shower: no stand square beside the fixture")
        end
        BridgeTask.showerPhase = "approach"
        BridgeTask.showerSince = Bridge.time
        BridgeTask.showerSeen = false
        BridgeTask.info = "shower: walking to shower"
        U.log("shower: walking to shower before undressing at " .. tostring(math.floor(body:getX())) .. "," .. tostring(math.floor(body:getY())))
        return true
    end

    if phase == "approach" then
        local t = BridgeTask.showerStand or BridgeTask.showerSq
        if t == nil then return BridgeTask.finish() end
        local res = BridgeTask.walkTo(body, t, BridgeTask.STOP_DIST, false, true)
        local onTile, beside, clear = false, false, false
        pcall(function()
            onTile = math.floor(body:getX()) == t.x and math.floor(body:getY()) == t.y
            local dx, dy = body:getX() - (t.x + 0.5), body:getY() - (t.y + 0.5)
            beside = (dx * dx + dy * dy) <= (APPROACH_LEEWAY * APPROACH_LEEWAY)
            local sq = getCell():getGridSquare(t.x, t.y, t.z)
            clear = BridgeTask.adjacentClear(body, sq) == true
        end)
        local stalled = (Bridge.time - (BridgeTask.showerSince or Bridge.time)) > (45 * K.SECOND)
        if (res == "arrived" or onTile or beside) and clear then
            pcall(function() BridgeMove.stopPath(body) end)
            Bridge.target = nil
            showerFace(body)
            pcall(function() BridgeShower.strip(body) end)
            BridgeTask.showerPhase = "undress"
            BridgeTask.showerSince = Bridge.time
            BridgeTask.showerSeen = false
            showerSetBump(body, BridgeShower.BUMP_UNDRESS)
            BridgeTask.info = "shower: undressing"
            U.log("shower: undressing near shower at " .. tostring(math.floor(body:getX())) .. "," .. tostring(math.floor(body:getY())))
            return true
        end
        if res == "unreachable" or stalled then
            U.log("shower: could not reach shower before undressing (" .. tostring(res) .. ")")
            pcall(function()
                BridgeShower.preShower = nil
                if Bridge ~= nil and Bridge.store ~= nil then Bridge.store.showerOutfit = nil end
            end)
            Bridge.speak("CantReachWater")
            return BridgeTask.finish()
        end
        BridgeTask.info = "shower: walking to shower"
        return true
    end

    if phase == "undress" then
        if showerWait(body, BridgeShower.BUMP_UNDRESS, BridgeTask.showerSince) then
            BridgeTask.showerPhase = "mount"
            BridgeTask.showerSince = Bridge.time
            BridgeTask.showerSeen = false
            BridgeTask.showerBesideSince = nil
            BridgeTask.showerWalkIn = nil
            if BridgeEquip ~= nil and type(BridgeEquip.close) == "function" then
                pcall(BridgeEquip.close)
            end
            pcall(function()
                local iso = require("TABAS_Iso")
                if BridgeTask.showerObj ~= nil then
                    BridgeTask.showerWalkIn = iso.isBathObject(BridgeTask.showerObj) ~= true
                end
            end)
            BridgeTask.info = "shower: stepping in"
        end
        return true
    end

    if phase == "mount" then
        local t = BridgeTask.showerSq
        if t == nil then return BridgeTask.finish() end
        BridgeTask.showerBesideSince = nil
        BridgeTask.showerReturn = { x = math.floor(body:getX()), y = math.floor(body:getY()), z = math.floor(body:getZ()) }
        pcall(function() BridgeMove.stopPath(body) end)
        Bridge.target = nil
        -- Stand beside the fixture, never inside it. The water emitter stays on
        -- showerWaterSq; only the body position moves to the stand square.
        -- A walk-in stall is entered normally, so it keeps the fixture tile.
        local snap = t
        if BridgeTask.showerWalkIn ~= true and BridgeTask.showerWaterSq ~= nil then
            snap = BridgeTask.showerWaterSq
        end
        local tile = nil
        pcall(function() tile = getCell():getGridSquare(snap.x, snap.y, snap.z) end)
        local free, count, names = false, 0, ""
        if tile ~= nil then
            pcall(function() free = tile:isFree(false) == true end)
            pcall(function()
                local list = tile:getObjects()
                count = list:size()
                local cap = count
                if cap > 6 then cap = 6 end
                for i = 0, cap - 1 do
                    local nm = nil
                    pcall(function() nm = list:get(i):getName() end)
                    if nm == nil then pcall(function() nm = list:get(i):getSprite() and list:get(i):getSprite():getName() end) end
                    names = names .. (i > 0 and "|" or "") .. tostring(nm)
                end
                if count > cap then names = names .. "|..." end
            end)
        end
        U.log("shower: snap target=" .. tostring(snap.x) .. "," .. tostring(snap.y) .. "," .. tostring(snap.z)
            .. " free=" .. tostring(free) .. " objects=" .. tostring(count) .. " names=" .. tostring(names))
        showerSnap(body, snap.x + 0.5, snap.y + 0.5, snap.z)
        Bridge.holdPos = { snap.x + 0.5, snap.y + 0.5, snap.z }
        local cur = nil
        pcall(function() cur = body:getCurrentSquare() end)
        if cur ~= nil then
            U.log("shower: after snap square=" .. tostring(cur:getX()) .. "," .. tostring(cur:getY()) .. "," .. tostring(cur:getZ())
                .. " pos=" .. string.format("%.2f,%.2f", body:getX(), body:getY()))
        else
            U.log("shower: after snap square=nil pos=" .. string.format("%.2f,%.2f", body:getX(), body:getY()))
        end
        showerFace(body)
        BridgeTask.showerStartLogged = nil
        BridgeTask.showerPhase = "start"
        BridgeTask.showerSince = Bridge.time
        BridgeTask.showerSeen = false
        showerSetBump(body, BridgeShower.BUMP_START)
        pcall(function() body:playSound("tabas_turntap") end)
        if BridgeTask.chore ~= true then Bridge.speakAck("ShowerStart") end
        BridgeTask.showerWashSaid = nil
        BridgeTask.info = "shower: turning on"
        U.log("shower: snapped in, turning on (walkIn=" .. tostring(BridgeTask.showerWalkIn) .. ")")
        return true
    end

    if phase == "start" then
        if not BridgeTask.showerStartLogged then
            BridgeTask.showerStartLogged = true
            pcall(function()
                local sq = body:getCurrentSquare()
                local spot = BridgeTask.spot
                local goal = BridgeMove ~= nil and BridgeMove.goal or nil
                local sqs = sq ~= nil and (tostring(sq:getX()) .. "," .. tostring(sq:getY()) .. "," .. tostring(sq:getZ())) or "nil"
                local spots = spot ~= nil and (tostring(spot.x) .. "," .. tostring(spot.y) .. "," .. tostring(spot.z)) or "nil"
                local goals = goal ~= nil and (tostring(goal.x) .. "," .. tostring(goal.y) .. "," .. tostring(goal.z or body:getZ())) or "nil"
                U.log("shower: start square=" .. sqs .. " spot=" .. spots .. " goal=" .. goals
                    .. " pos=" .. string.format("%.2f,%.2f", body:getX(), body:getY()))
            end)
        end
        showerFaceTick(body)
        if not BridgeTask.showerWaterOn then
            local t = BridgeTask.showerWaterSq or BridgeTask.showerSq
            local sq = nil
            pcall(function() sq = getCell():getGridSquare(t.x, t.y, t.z) end)
            pcall(function() BridgeShower.spawnShowerWater(sq, BridgeTask.showerFacing, true) end)
            BridgeTask.showerWaterOn = true
        end
        if showerWait(body, BridgeShower.BUMP_START, BridgeTask.showerSince) then
            BridgeTask.showerPhase = "washing"
            BridgeTask.showerSince = Bridge.time
            BridgeTask.showerWashSince = Bridge.time
            BridgeTask.showerWashStartH = nil
            pcall(function() BridgeTask.showerWashStartH = getGameTime():getWorldAgeHours() end)
            BridgeTask.showerPart = nil
            BridgeTask.info = "shower: washing"
            U.log("shower: washing")
        end
        return true
    end

    if phase == "washing" then
        showerFaceTick(body)
        if BridgeTask.showerRestAt == nil or (Bridge.time - BridgeTask.showerRestAt) >= (5 * K.SECOND) then
            BridgeTask.showerRestAt = Bridge.time
            pcall(function()
                local st = body:getStats()
                if st ~= nil then
                    st:add(CharacterStat.ENDURANCE, 0.015)
                    st:add(CharacterStat.FATIGUE, 0.003)
                end
            end)
        end
        local tabas = BridgeShower.isTabas()
        local parts = tabas and BridgeShower.WASH_PARTS_TABAS or BridgeShower.WASH_PARTS_VANILLA
        local bump = tabas and BridgeShower.BUMP_WASH or BridgeShower.BUMP_WASH_V

        local p = BridgeTask.showerWashFrac()
        BridgeTask.showerProgressTotal = p

        if not BridgeTask.showerWashSaid and p >= 0.5 then
            BridgeTask.showerWashSaid = true
            Bridge.speak("ShowerWash")
        end

        if BridgeTask.showerSink ~= nil and BridgeTask.showerWaterTotal ~= nil and not BridgeTask.showerWaterDry then
            local want = math.floor(p * BridgeTask.showerWaterTotal + 0.5)
            local used = BridgeTask.showerWaterUsed or 0
            local due = BridgeTask.showerWaterAt == nil or (Bridge.time - BridgeTask.showerWaterAt) >= 30 or p >= 1
            if want > used and due then
                BridgeTask.showerWaterAt = Bridge.time
                local sq = nil
                pcall(function() sq = BridgeTask.showerSink:getSquare() end)
                local got = 0
                pcall(function() got = BridgeShower.consumeWater(BridgeTask.showerSink, sq, want - used) end)
                if type(got) ~= "number" then got = 0 end
                BridgeTask.showerWaterUsed = used + got
            end
            local avail = BridgeShower.waterAvailable(BridgeTask.showerSink)
            if avail < 1 and (BridgeTask.showerWaterUsed or 0) < BridgeTask.showerWaterTotal then
                BridgeTask.showerWaterDry = true
                U.log("shower: water ran dry")
            end
        end

        local idx = math.floor(p * #parts) + 1
        if idx < 1 then idx = 1 elseif idx > #parts then idx = #parts end
        local part = parts[idx]

        if BridgeTask.showerPart ~= part then
            BridgeTask.showerPart = part
            pcall(function() body:setVariable("ShowerWashPart", part) end)
            pcall(function() body:setBumpType("Stand") end)
            pcall(function() body:setBumpType(bump) end)
            BridgeTask.info = "shower: washing " .. tostring(part)
            U.log("shower: wash part " .. tostring(part))
        else
            pcall(function()
                if tostring(body:getBumpType()) ~= bump then body:setBumpType(bump) end
            end)
        end

        if p >= 1 or BridgeTask.showerWaterDry then
            BridgeTask.showerPhase = "stop"
            BridgeTask.showerSince = Bridge.time
            BridgeTask.showerSeen = false
            showerSetBump(body, BridgeShower.BUMP_STOP)
            pcall(function() body:playSound("tabas_turntap") end)
            pcall(function() BridgeShower.removeShowerWater() end)
            BridgeTask.showerWaterOn = false
            if BridgeTask.showerWaterDry then Bridge.speak("NoWater") end
            BridgeTask.info = BridgeTask.showerWaterDry and "shower: out of water" or "shower: turning off"
            U.log(BridgeTask.info)
        end
        return true
    end

    if phase == "stop" then
        showerFaceTick(body)
        if showerWait(body, BridgeShower.BUMP_STOP, BridgeTask.showerSince) then
            BridgeTask.showerPhase = "off"
            BridgeTask.showerSince = Bridge.time
            BridgeTask.showerSeen = false
            BridgeTask.showerOffTo = nil
            BridgeTask.info = "shower: stepping out"
        end
        return true
    end

    if phase == "off" then
        pcall(function()
            if tostring(body:getBumpType()) ~= "" then body:setBumpType("") end
        end)
        if BridgeTask.showerReturn ~= nil then
            local ret = BridgeTask.showerReturn
            local sq = nil
            pcall(function() sq = getCell():getGridSquare(ret.x, ret.y, ret.z) end)
            local safe = false
            if sq ~= nil then pcall(function() safe = Bridge.standSquareOk(sq, body) == true end) end
            if safe then
                local red = BridgeData.owner()
                if red ~= nil and math.floor(red:getX()) == ret.x and math.floor(red:getY()) == ret.y
                        and math.floor(red:getZ()) == ret.z then safe = false end
            end
            if safe then
                pcall(function() BridgeMove.stopPath(body) end)
                showerSnap(body, ret.x + 0.5, ret.y + 0.5, ret.z)
                Bridge.holdPos = { ret.x + 0.5, ret.y + 0.5, ret.z }
                BridgeTask.showerReturn = nil
                BridgeTask.showerPhase = "towel"
                BridgeTask.showerSince = Bridge.time
                BridgeTask.showerSeen = false
                BridgeTask.info = "shower: stepping out"
                return true
            end
            BridgeTask.showerReturn = nil
        end
        if BridgeTask.showerOffTo == nil then
            BridgeTask.showerOffTo = showerFreeSquare(BridgeTask.showerSq, body) or false
        end
        local to = BridgeTask.showerOffTo
        if to == false then
            BridgeTask.showerPhase = "towel"
            BridgeTask.showerSince = Bridge.time
            BridgeTask.showerSeen = false
            return true
        end
        local res = BridgeTask.walkTo(body, to, BridgeTask.STOP_DIST, false, false)
        local left = false
        pcall(function()
            local s = BridgeTask.showerSq
            if s ~= nil then left = math.floor(body:getX()) ~= s.x or math.floor(body:getY()) ~= s.y end
        end)
        if res == "arrived" or left then
            pcall(function() BridgeMove.stopPath(body) end)
            Bridge.holdPos = { body:getX(), body:getY(), body:getZ() }
            BridgeTask.showerPhase = "towel"
            BridgeTask.showerSince = Bridge.time
            BridgeTask.showerSeen = false
        elseif res == "unreachable"
                or (Bridge.time - (BridgeTask.showerSince or Bridge.time)) > (6 * K.SECOND) then
            pcall(function() BridgeMove.stopPath(body) end)
            showerSnap(body, to.x + 0.5, to.y + 0.5, to.z)
            Bridge.holdPos = { to.x + 0.5, to.y + 0.5, to.z }
            BridgeTask.showerPhase = "towel"
            BridgeTask.showerSince = Bridge.time
            BridgeTask.showerSeen = false
        end
        BridgeTask.info = "shower: stepping out"
        return true
    end

    if phase == "towel" then
        if BridgeTask.showerTowel == nil then
            local towel = nil
            pcall(function() towel = BridgeShower.findTowel(body) end)
            BridgeTask.showerTowel = towel or false
            U.log("shower: towel " .. (towel ~= nil and "yes" or "no"))
        end
        if BridgeTask.showerTowel == false then
            BridgeTask.showerPhase = "dress"
            BridgeTask.showerSince = Bridge.time
            BridgeTask.showerSeen = false
            return true
        end
        if BridgeTask.showerTowelAt == nil then
            BridgeTask.showerTowelAt = Bridge.time
            BridgeTask.showerSeen = false
            showerSetBump(body, BridgeShower.BUMP_TOWEL)
        end
        if showerWait(body, BridgeShower.BUMP_TOWEL, BridgeTask.showerTowelAt) then
            BridgeTask.showerPhase = "dress"
            BridgeTask.showerSince = Bridge.time
            BridgeTask.showerSeen = false
        end
        BridgeTask.info = "shower: drying off"
        return true
    end

    if phase == "dress" then
        if BridgeTask.showerDressAt == nil then
            BridgeTask.showerDressAt = Bridge.time
            BridgeTask.showerSeen = false
            showerSetBump(body, BridgeShower.BUMP_DRESS)
        end
        if not BridgeTask.showerDressed then
            BridgeTask.showerDressed = true
            pcall(function() BridgeShower.restorePreShower(body) end)
        end
        if showerWait(body, BridgeShower.BUMP_DRESS, BridgeTask.showerDressAt) then
            return BridgeTask.kinds.shower.stop(body)
        end
        BridgeTask.info = "shower: dressing"
        return true
    end

    return BridgeTask.finish()
end

function BridgeTask.kinds.shower.stop(body)
    showerClear(body)
    pcall(function() BridgeShower.removeShowerWater() end)
    pcall(function() if BridgeShower ~= nil and BridgeShower.setProgress ~= nil then BridgeShower.setProgress(Bridge.store, 0) end end)
    pcall(function()
        if BridgeShower ~= nil and BridgeShower.setCooldown ~= nil then BridgeShower.setCooldown(Bridge.store) end
    end)
    pcall(function()
        if BridgeShower ~= nil and BridgeShower.hasPreShower ~= nil and BridgeShower.hasPreShower() then
            BridgeShower.restorePreShower(body)
        end
    end)
    pcall(function()
        if BridgeTask.showerWaterDry ~= true and BridgeWash ~= nil and BridgeWash.clean ~= nil then
            BridgeWash.clean(body, spendFreeView(BridgeTask.showerSink), "self")
            if Bridge ~= nil and type(Bridge.saveOutfit) == "function" then Bridge.saveOutfit() end
        end
    end)
    if BridgeTask.chore ~= true then Bridge.speak("ShowerDone") end
    U.log("shower: done")
    return BridgeTask.finish()
end

function BridgeTask.kinds.shower.leave(body)
    pcall(function() if BridgeShower ~= nil then BridgeShower.removeShowerWater() end end)
    pcall(function()
        if BridgeShower ~= nil and BridgeShower.hasPreShower ~= nil and BridgeShower.hasPreShower() then
            BridgeShower.restorePreShower(body)
        end
    end)
    pcall(function()
        if BridgeShower ~= nil and BridgeShower.setProgress ~= nil and BridgeTask.showerProgressStart ~= nil then
            local total = BridgeTask.showerProgressTotal or BridgeTask.showerProgressStart or 0
            if total >= 1 then total = 0 end
            BridgeShower.setProgress(Bridge.store, total)
        end
    end)
    showerClear(body)
    BridgeTask.showerReturn = nil
    BridgeTask.showerStartLogged = nil
    BridgeTask.showerWaterAt = nil
    BridgeTask.showerFaceAt = nil
    BridgeTask.showerPhase = nil
    BridgeTask.showerSince = nil
    BridgeTask.showerSeen = nil
    BridgeTask.showerSq = nil
    BridgeTask.showerStand = nil
    BridgeTask.showerWalkIn = nil
    BridgeTask.showerObj = nil
    BridgeTask.showerFacing = nil
    BridgeTask.showerWaterOn = nil
    BridgeTask.showerWashSince = nil
    BridgeTask.showerWashStartH = nil
    BridgeTask.showerWashSaid = nil
    BridgeTask.showerSink = nil
    BridgeTask.showerWaterTotal = nil
    BridgeTask.showerWaterUsed = nil
    BridgeTask.showerWaterDry = nil
    BridgeTask.showerProgressStart = nil
    BridgeTask.showerProgressTotal = nil
    BridgeTask.showerPart = nil
    BridgeTask.showerOffTo = nil
    BridgeTask.showerTowel = nil
    BridgeTask.showerTowelAt = nil
    BridgeTask.showerDressAt = nil
    BridgeTask.showerDressed = nil
end

BridgeTask.BATH_ENABLED = 1

BridgeTask.BATH_ONESHOT_MAX = 6 * K.SECOND

BridgeTask.BATH_FILL_SECONDS = 5

BridgeTask.BATH_UNDRESS_WAIT = 1

BridgeTask.BATH_SOAK_HOURS = 30 / 60

BridgeTask.BATH_STANCE_HOURS = 5 / 60

BridgeTask.BATH_IN_MAX = 6 * K.SECOND

BridgeTask.BATH_OUT_MAX = 6 * K.SECOND

BridgeTask.BATH_STANCES = { "BathSit", "BathRelax", "BathElbowL", "BathElbowR", "BathLookUp" }

BridgeTask.BATH_WASH_PARTS = { "Face", "Arms", "Legs" }

BridgeTask.kinds.bath = {}

BridgeTask.kinds.bath.noTargets = true

BridgeTask.kinds.bath.restoreMode = true

function BridgeTask.kinds.bath.available(body)
    if BridgeTask.BATH_ENABLED ~= 1 then return false end
    if BridgeBath == nil or BridgeBath.active == nil then return false end
    local ok = false
    pcall(function() ok = BridgeBath.active() == true end)
    return ok
end

function BridgeTask.kinds.bath.missing(body)
    return nil
end

local function bathSetBump(body, bump)
    pcall(function() body:setVariable("BumpAnimFinished", false) end)
    pcall(function() body:setBumpType(bump) end)
end

local function bathClear(body)
    if body == nil then return end
    pcall(function() body:setVariable("BumpAnimFinished", true) end)
    pcall(function() body:clearVariable("BathWashPart") end)
    pcall(function()
        local b = tostring(body:getBumpType())
        if string.sub(b, 1, 4) == "Bath" then body:setBumpType("") end
    end)
end

local function bathWait(body, bump, startAt)
    local cur, fin = "", false
    pcall(function() cur = tostring(body:getBumpType()) end)
    pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
    if cur == bump then BridgeTask.bathSeen = true end
    if fin then
        pcall(function() body:setVariable("BumpAnimFinished", false) end)
        return true
    end
    if BridgeTask.bathSeen and cur ~= bump then return true end
    if startAt ~= nil and (Bridge.time - startAt) * U.ffMult() > (BridgeTask.BATH_ONESHOT_MAX or (6 * K.SECOND)) then
        return true
    end
    return false
end

local function bathSnap(body, x, y, z)
    pcall(function()
        body:setX(x) body:setY(y)
        body:setLastX(x) body:setLastY(y)
        body:setCurrentSquareFromPosition(x, y, z)
        body:setMovingSquareNow()
    end)
end

local function bathFace(body)
    local dir = nil
    pcall(function() dir = IsoDirections.fromString(BridgeTask.bathFacing) end)
    if dir ~= nil then pcall(function() body:faceDirection(dir) end) end
end

local function bathFaceTick(body)
    if BridgeTask.bathFaceAt ~= nil and Bridge.time - BridgeTask.bathFaceAt < 2 then return end
    BridgeTask.bathFaceAt = Bridge.time
    bathFace(body)
end

local function bathNextStance(body)
    local list = BridgeTask.BATH_STANCES
    if list == nil or #list == 0 then return end
    local i = (BridgeTask.bathStance or 0) + 1
    if i > #list then i = 1 end
    BridgeTask.bathStance = i
    BridgeTask.bathStanceAt = nil
    pcall(function() BridgeTask.bathStanceAt = getGameTime():getWorldAgeHours() end)
    bathSetBump(body, list[i])
end

function BridgeTask.kinds.bath.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    if BridgeTask.BATH_ENABLED ~= 1 then return BridgeTask.finish() end
    if BridgeBath == nil then return BridgeTask.finish() end
    if not BridgeBath.active() then
        Bridge.speak("NoWater")
        return BridgeTask.finish()
    end

    local phase = BridgeTask.bathPhase

    if phase == nil then
        local t = BridgeTask.bathTubSq
        if t == nil then return BridgeTask.finish() end
        BridgeTask.bathTubSq = { x = t.x, y = t.y, z = t.z }
        BridgeTask.bathWaterSq = BridgeTask.bathWaterSq or BridgeTask.bathTubSq
        if BridgeTask.bathStandX == nil then
            local stand = fixtureStand(t, body)
            if stand ~= nil then
                BridgeTask.bathStandX = stand.x
                BridgeTask.bathStandY = stand.y
                BridgeTask.bathStandZ = stand.z
                U.log(string.format("bath: stand square %s,%s for tub %s,%s",
                    tostring(BridgeTask.bathStandX), tostring(BridgeTask.bathStandY),
                    tostring(t.x), tostring(t.y)))
            else
                U.log("bath: no stand square beside the tub")
            end
        end
        if BridgeTask.bathFaucet == nil then return BridgeTask.finish() end
        if not BridgeBath.bathUsable(BridgeTask.bathFaucet) then
            Bridge.speak("NoWater")
            return BridgeTask.finish()
        end
        local startP = BridgeShower.bathProgress(Bridge.store)
        if startP >= 1 then startP = 0 end
        BridgeTask.bathProgressStart = startP
        BridgeTask.bathProgressTotal = startP
        local waterShare = 1 - startP
        if waterShare < 0.05 then waterShare = 0.05 end
        local full = BridgeShower.bathWaterUsage()
        BridgeTask.bathWaterTotal = math.max(0, math.floor(full * waterShare + 0.5))
        BridgeTask.bathWaterUsed = 0
        pcall(function() if BridgeEquip ~= nil and BridgeEquip.close ~= nil then BridgeEquip.close() end end)
        local snapOk = false
        pcall(function() snapOk = BridgeShower.snapshotOutfit(body) end)
        if not snapOk then
            U.log("bath: outfit snapshot failed, not undressing")
            return BridgeTask.finish()
        end
        BridgeTask.bathPhase = "approach"
        BridgeTask.bathSince = Bridge.time
        BridgeTask.bathSeen = false
        BridgeTask.info = "bath: walking to tub"
        U.log("bath: walking to tub before undressing")
        return true
    end

    if phase == "approach" then
        local t = BridgeTask.bathTubSq
        if t == nil then return BridgeTask.finish() end
        local walkTo = t
        if BridgeTask.bathStandX ~= nil then
            walkTo = { x = BridgeTask.bathStandX, y = BridgeTask.bathStandY, z = BridgeTask.bathStandZ }
        end
        -- walkTo is already a validated stand square beside the tub, so
        -- onTarget=true targets it directly instead of re-resolving a spot.
        local res = BridgeTask.walkTo(body, walkTo, BridgeTask.STOP_DIST, false, true)
        local onTile, beside, clear = false, false, false
        pcall(function()
            onTile = math.floor(body:getX()) == walkTo.x and math.floor(body:getY()) == walkTo.y
            local dx, dy = body:getX() - (walkTo.x + 0.5), body:getY() - (walkTo.y + 0.5)
            beside = (dx * dx + dy * dy) <= (APPROACH_LEEWAY * APPROACH_LEEWAY)
            local sq = getCell():getGridSquare(walkTo.x, walkTo.y, walkTo.z)
            clear = BridgeTask.adjacentClear(body, sq) == true
        end)
        local stalled = (Bridge.time - (BridgeTask.bathSince or Bridge.time)) > (45 * K.SECOND)
        if (res == "arrived" or onTile or beside) and clear then
            pcall(function() BridgeMove.stopPath(body) end)
            Bridge.target = nil
            BridgeTask.bathReturn = { x = math.floor(body:getX()), y = math.floor(body:getY()), z = math.floor(body:getZ()) }
            BridgeTask.bathPhase = "fill"
            BridgeTask.bathSince = Bridge.time
            BridgeTask.bathSeen = false
            BridgeTask.bathFillAt = nil
            BridgeTask.bathFillDone = nil
            BridgeTask.info = "bath: filling tub"
            U.log("bath: filling tub")
            return true
        end
        if res == "unreachable" or stalled then
            pcall(function()
                BridgeShower.preShower = nil
                if Bridge ~= nil and Bridge.store ~= nil then Bridge.store.showerOutfit = nil end
            end)
            Bridge.speak("CantReachWater")
            return BridgeTask.finish()
        end
        BridgeTask.info = "bath: walking to tub"
        return true
    end

    if phase == "fill" then
        local t = BridgeTask.bathTubSq
        if t == nil then return BridgeTask.finish() end
        pcall(function() body:faceThisObject(BridgeTask.bathFaucet) end)
        if BridgeTask.bathFillAt == nil then
            BridgeTask.bathFillAt = Bridge.time
            BridgeTask.bathSeen = false
            pcall(function() BridgeWeapon.clearHands(body) end)
            bathSetBump(body, "BathFill")
            pcall(function() BridgeSound.sfxAt(body, "tabas_turntap", 0.8) end)
            pcall(function() BridgeTask.bathFillSound = BridgeSound.event(body, "GetWaterFromTap") end)
            BridgeTask.info = "bath: filling tub"
            U.log("bath: fill start")
            return true
        end
        pcall(function()
            if tostring(body:getBumpType()) ~= "BathFill" then body:setBumpType("BathFill") end
        end)
        pcall(function()
            if BridgeTask.bathFillSound == nil or body:getEmitter():isPlaying(BridgeTask.bathFillSound) ~= true then
                BridgeTask.bathFillSound = BridgeSound.event(body, "GetWaterFromTap")
            end
        end)
        local elapsed = (Bridge.time - BridgeTask.bathFillAt) * U.ffMult()
        if elapsed < (BridgeTask.BATH_FILL_SECONDS or 5) * K.SECOND then
            BridgeTask.info = "bath: filling tub"
            return true
        end
        if BridgeTask.bathFillDone ~= true then
            BridgeTask.bathFillDone = true
            pcall(function()
                if BridgeTask.bathFillSound ~= nil then
                    body:getEmitter():stopSound(BridgeTask.bathFillSound)
                    BridgeTask.bathFillSound = nil
                end
            end)
            pcall(function() BridgeBath.spawnBathWater(BridgeTask.bathFaucet, BridgeTask.bathFacing) end)
            local got = 0
            pcall(function() got = BridgeShower.consumeWater(BridgeTask.bathSink, BridgeTask.bathWaterSq, BridgeTask.bathWaterTotal) end)
            if type(got) ~= "number" then got = 0 end
            if got <= 0 then
                pcall(function() BridgeBath.removeBathWater() end)
                pcall(function()
                    BridgeShower.preShower = nil
                    if Bridge ~= nil and Bridge.store ~= nil then Bridge.store.showerOutfit = nil end
                end)
                Bridge.speak("NoWater")
                return BridgeTask.finish()
            end
            BridgeTask.bathWaterUsed = got
            BridgeTask.bathPhase = "undress"
            BridgeTask.bathSince = Bridge.time
            BridgeTask.bathSeen = false
            BridgeTask.info = "bath: undressing"
            U.log("bath: filled, undressing beside the tub")
        end
        return true
    end

    if phase == "undress" then
        local elapsed = (Bridge.time - (BridgeTask.bathSince or Bridge.time)) * U.ffMult()
        if elapsed < (BridgeTask.BATH_UNDRESS_WAIT or 1) * K.SECOND then
            BridgeTask.info = "bath: undressing"
            return true
        end
        pcall(function() BridgeShower.strip(body) end)
        BridgeTask.bathPhase = "wait"
        BridgeTask.bathSince = Bridge.time
        BridgeTask.bathSeen = false
        BridgeTask.info = "bath: undressed"
        U.log("bath: undressed beside the tub")
        return true
    end

    if phase == "wait" then
        local elapsed = (Bridge.time - (BridgeTask.bathSince or Bridge.time)) * U.ffMult()
        if elapsed < (BridgeTask.BATH_UNDRESS_WAIT or 1) * K.SECOND then
            BridgeTask.info = "bath: undressed"
            return true
        end
        BridgeTask.bathPhase = "in"
        BridgeTask.bathSince = Bridge.time
        BridgeTask.bathSeen = false
        if BridgeEquip ~= nil and type(BridgeEquip.close) == "function" then
            pcall(BridgeEquip.close)
        end
        bathSetBump(body, "BathIn")
        if BridgeTask.chore ~= true then Bridge.speakAck("BathStart") end
        pcall(function() BridgeSound.sfxAt(body, "tabas_bath_enter", 0.8) end)
        BridgeTask.info = "bath: stepping in"
        U.log("bath: stepping in")
        return true
    end

    if phase == "in" then
        local t = BridgeTask.bathTubSq
        if t == nil then return BridgeTask.finish() end
        if BridgeTask.bathReturn == nil then
            BridgeTask.bathReturn = { x = math.floor(body:getX()), y = math.floor(body:getY()), z = math.floor(body:getZ()) }
        end
        pcall(function() BridgeMove.stopPath(body) end)
        Bridge.target = nil
        bathSnap(body, t.x + 0.5, t.y + 0.5, t.z)
        Bridge.holdPos = { t.x + 0.5, t.y + 0.5, t.z }
        if BridgeTask.bathSnapLogged ~= true then
            BridgeTask.bathSnapLogged = true
            U.log(string.format("bath in snap sq=%s,%s facing=%s body=%.2f,%.2f",
                tostring(t.x), tostring(t.y), tostring(BridgeTask.bathFacing),
                body:getX(), body:getY()))
        end
        pcall(function() body:setCollidable(false) end)
        BridgeTask.bathCollide = false
        bathFace(body)
        if BridgeTask.bathSeen ~= true then
            bathSetBump(body, "BathIn")
        end
        if bathWait(body, "BathIn", BridgeTask.bathSince) then
            BridgeTask.bathStartH = nil
            pcall(function() BridgeTask.bathStartH = getGameTime():getWorldAgeHours() end)
            BridgeTask.showerWashSince = Bridge.time
            BridgeTask.bathStance = 1
            BridgeTask.bathStanceAt = nil
            pcall(function() BridgeTask.bathStanceAt = getGameTime():getWorldAgeHours() end)
            bathSetBump(body, BridgeTask.BATH_STANCES[1])
            BridgeTask.bathPhase = "soak"
            BridgeTask.bathSince = Bridge.time
            BridgeTask.bathSeen = false
            BridgeTask.info = "bath: soaking"
            U.log("bath: soaking")
        end
        return true
    end

    if phase == "soak" then
        bathFaceTick(body)
        local bump = BridgeTask.BATH_STANCES[BridgeTask.bathStance or 1]
        pcall(function()
            if tostring(body:getBumpType()) ~= bump then body:setBumpType(bump) end
        end)
        if BridgeTask.bathRestAt == nil or (Bridge.time - BridgeTask.bathRestAt) >= (5 * K.SECOND) then
            BridgeTask.bathRestAt = Bridge.time
            pcall(function()
                local st = body:getStats()
                if st ~= nil then
                    st:add(CharacterStat.ENDURANCE, 0.02)
                    st:add(CharacterStat.FATIGUE, 0.004)
                end
            end)
        end
        local p = BridgeTask.bathWashFrac()
        BridgeTask.bathProgressTotal = p
        local nowH = nil
        pcall(function() nowH = getGameTime():getWorldAgeHours() end)
        if nowH ~= nil and BridgeTask.bathStanceAt ~= nil then
            local span = BridgeTask.BATH_STANCE_HOURS or (5 / 60)
            if nowH - BridgeTask.bathStanceAt >= span then
                bathNextStance(body)
            end
        end
        if not BridgeTask.bathWashDone and p >= 0.5 then
            BridgeTask.bathWashDone = true
            Bridge.speak("BathWash")
            BridgeTask.bathPhase = "wash"
            BridgeTask.bathSince = Bridge.time
            BridgeTask.bathSeen = false
            BridgeTask.bathWashI = nil
            BridgeTask.bathWashAt = nil
            BridgeTask.info = "bath: washing"
            U.log("bath: washing")
            return true
        end
        if p >= 1 then
            BridgeTask.bathPhase = "out"
            BridgeTask.bathSince = Bridge.time
            BridgeTask.bathSeen = false
            BridgeTask.bathOutAt = nil
            BridgeTask.info = "bath: stepping out"
            U.log("bath: stepping out")
            return true
        end
        return true
    end

    if phase == "wash" then
        bathFaceTick(body)
        local parts = BridgeTask.BATH_WASH_PARTS
        if BridgeTask.bathWashI == nil then
            BridgeTask.bathWashI = 1
            BridgeTask.bathWashAt = Bridge.time
            pcall(function() body:setVariable("BathWashPart", parts[1]) end)
            pcall(function() body:setBumpType("Stand") end)
            pcall(function() body:setBumpType("BathWash") end)
            pcall(function() BridgeSound.sfxAt(body, "tabas_bath_wave01", 0.6) end)
            BridgeTask.info = "bath: washing " .. tostring(parts[1])
            U.log("bath: wash part " .. tostring(parts[1]))
            return true
        end
        pcall(function()
            if tostring(body:getBumpType()) ~= "BathWash" then body:setBumpType("BathWash") end
        end)
        if (Bridge.time - (BridgeTask.bathWashAt or Bridge.time)) * U.ffMult() >= (2 * K.SECOND) then
            local i = (BridgeTask.bathWashI or 1) + 1
            if i > #parts then
                BridgeTask.bathWashI = nil
                BridgeTask.bathWashAt = nil
                BridgeTask.bathPhase = "soak"
                BridgeTask.bathSince = Bridge.time
                BridgeTask.bathSeen = false
                bathSetBump(body, BridgeTask.BATH_STANCES[BridgeTask.bathStance or 1])
                BridgeTask.info = "bath: soaking"
                return true
            end
            BridgeTask.bathWashI = i
            BridgeTask.bathWashAt = Bridge.time
            pcall(function() body:setVariable("BathWashPart", parts[i]) end)
            pcall(function() body:setBumpType("Stand") end)
            pcall(function() body:setBumpType("BathWash") end)
            pcall(function() BridgeSound.sfxAt(body, "tabas_bath_wave01", 0.6) end)
            BridgeTask.info = "bath: washing " .. tostring(parts[i])
            U.log("bath: wash part " .. tostring(parts[i]))
        end
        return true
    end

    if phase == "out" then
        bathFaceTick(body)
        if BridgeTask.bathOutAt == nil then
            BridgeTask.bathOutAt = Bridge.time
            BridgeTask.bathSeen = false
            bathSetBump(body, "BathOut")
            pcall(function() BridgeSound.sfxAt(body, "tabas_bath_exit", 0.8) end)
        end
        if bathWait(body, "BathOut", BridgeTask.bathOutAt) then
            local to = nil
            if BridgeTask.bathStandX ~= nil then
                to = { x = BridgeTask.bathStandX, y = BridgeTask.bathStandY, z = BridgeTask.bathStandZ }
            elseif BridgeTask.bathReturn ~= nil then
                to = BridgeTask.bathReturn
            else
                to = showerFreeSquare(BridgeTask.bathTubSq, body)
            end
            local safe = false
            if to ~= nil then
                local sq = nil
                pcall(function() sq = getCell():getGridSquare(to.x, to.y, to.z) end)
                pcall(function() safe = Bridge.standSquareOk(sq, body:getCurrentSquare()) == true end)
            end
            if not safe then
                to = showerFreeSquare(BridgeTask.bathTubSq, body)
                safe = to ~= nil
            end
            if safe and to ~= nil then
                bathSnap(body, to.x + 0.5, to.y + 0.5, to.z)
                Bridge.holdPos = { to.x + 0.5, to.y + 0.5, to.z }
            end
            pcall(function() body:setCollidable(true) end)
            BridgeTask.bathCollide = true
            pcall(function() body:setBumpType("") end)
            BridgeTask.bathPhase = "dress"
            BridgeTask.bathSince = Bridge.time
            BridgeTask.bathSeen = false
            BridgeTask.info = "bath: dressing"
        end
        return true
    end

    if phase == "dress" then
        pcall(function() BridgeShower.restorePreShower(body) end)
        return BridgeTask.kinds.bath.stop(body)
    end

    return BridgeTask.finish()
end

function BridgeTask.kinds.bath.stop(body)
    bathClear(body)
    pcall(function()
        if BridgeTask.bathFillSound ~= nil and body ~= nil then
            body:getEmitter():stopSound(BridgeTask.bathFillSound)
        end
        BridgeTask.bathFillSound = nil
    end)
    pcall(function() BridgeBath.removeBathWater() end)
    pcall(function() body:setCollidable(true) end)
    BridgeTask.bathCollide = true
    BridgeTask.bathProgressTotal = 1
    pcall(function() if BridgeShower ~= nil and BridgeShower.setBathProgress ~= nil then BridgeShower.setBathProgress(Bridge.store, 1) end end)
    pcall(function()
        if BridgeShower ~= nil and BridgeShower.setBathCooldown ~= nil then BridgeShower.setBathCooldown(Bridge.store) end
    end)
    pcall(function()
        if BridgeShower ~= nil and BridgeShower.hasPreShower ~= nil and BridgeShower.hasPreShower() then
            BridgeShower.restorePreShower(body)
        end
    end)
    pcall(function()
        if BridgeWash ~= nil and BridgeWash.clean ~= nil then
            BridgeWash.clean(body, spendFreeView(BridgeTask.bathSink), "self")
            if Bridge ~= nil and type(Bridge.saveOutfit) == "function" then Bridge.saveOutfit() end
        end
    end)
    pcall(function() BridgeSound.sfxAt(body, "tabas_bath_getup", 0.8) end)
    if BridgeTask.chore ~= true then Bridge.speak("BathDone") end
    U.log("bath: done")
    return BridgeTask.finish()
end

function BridgeTask.kinds.bath.leave(body)
    pcall(function()
        if BridgeTask.bathFillSound ~= nil and body ~= nil then
            body:getEmitter():stopSound(BridgeTask.bathFillSound)
        end
        BridgeTask.bathFillSound = nil
    end)
    pcall(function() BridgeBath.removeBathWater() end)
    pcall(function() if body ~= nil then body:setCollidable(true) end end)
    local to = nil
    if BridgeTask.bathStandX ~= nil then
        to = { x = BridgeTask.bathStandX, y = BridgeTask.bathStandY, z = BridgeTask.bathStandZ }
    elseif BridgeTask.bathReturn ~= nil then
        to = BridgeTask.bathReturn
    end
    if to == nil and body ~= nil then
        to = showerFreeSquare(BridgeTask.bathTubSq, body)
    end
    local safe = false
    if to ~= nil and body ~= nil then
        local sq = nil
        pcall(function() sq = getCell():getGridSquare(to.x, to.y, to.z) end)
        pcall(function() safe = Bridge.standSquareOk(sq, body:getCurrentSquare()) == true end)
    end
    if not safe and body ~= nil then
        to = showerFreeSquare(BridgeTask.bathTubSq, body)
        safe = to ~= nil
    end
    if safe and to ~= nil and body ~= nil then
        pcall(function() bathSnap(body, to.x + 0.5, to.y + 0.5, to.z) end)
        Bridge.holdPos = { to.x + 0.5, to.y + 0.5, to.z }
    end
    pcall(function()
        if BridgeShower ~= nil and BridgeShower.hasPreShower ~= nil and BridgeShower.hasPreShower() then
            BridgeShower.restorePreShower(body)
        end
    end)
    pcall(function()
        if BridgeShower ~= nil and BridgeShower.setBathProgress ~= nil then
            local total = BridgeTask.bathProgressTotal or BridgeTask.bathProgressStart or 0
            if total >= 1 then total = 1 end
            BridgeShower.setBathProgress(Bridge.store, total)
        end
    end)
    bathClear(body)
    BridgeTask.bathPhase = nil
    BridgeTask.bathSince = nil
    BridgeTask.bathSeen = nil
    BridgeTask.bathFaucet = nil
    BridgeTask.bathTubObj = nil
    BridgeTask.bathTubSq = nil
    BridgeTask.bathWaterSq = nil
    BridgeTask.bathFacing = nil
    BridgeTask.bathSink = nil
    BridgeTask.bathWaterTotal = nil
    BridgeTask.bathWaterUsed = nil
    BridgeTask.bathProgressStart = nil
    BridgeTask.bathProgressTotal = nil
    BridgeTask.bathStartH = nil
    BridgeTask.bathStance = nil
    BridgeTask.bathStanceAt = nil
    BridgeTask.bathWashI = nil
    BridgeTask.bathWashAt = nil
    BridgeTask.bathWashDone = nil
    BridgeTask.bathOffTo = nil
    BridgeTask.bathReturn = nil
    BridgeTask.bathStandX = nil
    BridgeTask.bathStandY = nil
    BridgeTask.bathStandZ = nil
    BridgeTask.bathTubAlpha = nil
    BridgeTask.bathFaceAt = nil
    BridgeTask.bathOutAt = nil
    BridgeTask.bathCollide = nil
    BridgeTask.bathFillAt = nil
    BridgeTask.bathFillDone = nil
    BridgeTask.bathFillSound = nil
end
