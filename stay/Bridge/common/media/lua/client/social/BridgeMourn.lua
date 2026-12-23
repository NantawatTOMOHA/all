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

Bridge.MOURN_SEE = 20
Bridge.MOURN_REACT = 90
Bridge.MOURN_NEAR = 1.6
Bridge.MOURN_WALK_MAX = 480

Bridge.MOURN_LEAVE_MAX = 120
Bridge.MOURN_HIDE = 15
Bridge.MOURN_STALL = 45
Bridge.MOURN_THREAT = 6
Bridge.MOURN_THREAT_CLOSE = 2.5
Bridge.MOURN_MP_DRIVE = 30

Bridge.MOURN_TIERS = {
    Far = { react = 30, approach = false, gesture = false, stand = 0, line1 = 20, line2 = nil },
    Near = { react = 90, approach = true, gesture = false, stand = 60, line1 = 20, line2 = nil },
    Close = { react = 90, approach = true, gesture = true, stand = 240, line1 = 20, line2 = nil },
    Love = { react = 90, approach = true, gesture = true, stand = 480, line1 = 20, line2 = 180 },
}

function Bridge.redDead(red)
    if red == nil then return false end
    local dead = false
    pcall(function() dead = red:isDead() end)
    return dead == true
end

function Bridge.mournTierOf(rel, romanceOn)
    if rel == nil then return "Far" end
    local f, r = tonumber(rel.f) or 0, tonumber(rel.r) or 0
    if f < 0 then return "Far" end
    if romanceOn == true and r >= 40 then return "Love" end
    if f >= 75 then return "Close" end
    if f >= 20 then return "Near" end
    return "Far"
end

function Bridge.mournTier()
    local rel = Bridge.localRel
    if rel == nil then rel = BridgeData.relOf(Bridge.store) end
    local romance = false
    pcall(function() romance = BridgeSocial ~= nil and BridgeSocial.romanceOn() == true end)
    return Bridge.mournTierOf(rel, romance)
end

function Bridge.mournAware(body, red)
    if red == nil or body == nil then return false end
    if Bridge.follow or Bridge.mode == "follow" then return true end
    local near = false
    pcall(function()
        local dx, dy = body:getX() - red:getX(), body:getY() - red:getY()
        near = dx * dx + dy * dy <= Bridge.MOURN_SEE * Bridge.MOURN_SEE and math.abs(body:getZ() - red:getZ()) < 1
    end)
    return near
end

function Bridge.ownerZombie(red)
    local m = Bridge.mourning
    if m == nil then return nil end
    if m.risen ~= nil then
        local alive = false
        pcall(function() alive = m.risen:isAlive() end)
        if alive then return m.risen end
        m.risen = nil
    end
    if not Bridge.every(30) then return nil end
    local refs = nil
    if BridgeZScan ~= nil and type(BridgeZScan.find) == "function" then
        refs = BridgeZScan.find(function(z) return z ~= nil and z:isAlive() and BridgeFight.ownerRisen(z, red) end, 1, { tag = "owner.risen" })
    end
    if refs ~= nil and refs[1] ~= nil then
        m.risen = refs[1]
    elseif refs == nil then
        pcall(function()
            local list = getCell():getZombieList()
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= nil and z:isAlive() and BridgeFight.ownerRisen(z, red) then m.risen = z break end
            end
        end)
    end
    if m.risen ~= nil and not m.risenLogged then
        m.risenLogged = true
        log("player rose as a zombie: she runs, does not fight him")
    end
    return m.risen
end

function Bridge.mournThreat(body, red)
    local m = Bridge.mourning
    if m == nil then return nil end
    if not Bridge.every(15) then return m.threat end
    local pn = 0
    pcall(function() pn = red:getPlayerNum() end)
    local found = nil
    pcall(function()
        local bx, by, bz = body:getX(), body:getY(), body:getZ()
        local rx, ry = red:getX(), red:getY()
        local radius = math.max(Bridge.MOURN_THREAT, Bridge.MOURN_THREAT_CLOSE) + 0.01
        local list = nil
        if BridgeZScan ~= nil and type(BridgeZScan.near) == "function" then
            list = BridgeZScan.near(bx, by, radius, { z = bz, zTol = 1, tag = "mourn.threat" })
        end
        if list == nil then list = getCell():getZombieList() end
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and z ~= body and z:isAlive() and not z:getVariableBoolean(CFG.BODY.VAR)
                and not BridgeData.harmless(z) and math.abs(z:getZ() - bz) < 1 then
                local zx, zy = z:getX(), z:getY()
                local dHer = math.sqrt((zx - bx) ^ 2 + (zy - by) ^ 2)
                local dHim = math.sqrt((zx - rx) ^ 2 + (zy - ry) ^ 2)
                if dHer < Bridge.MOURN_THREAT_CLOSE then found = z break end
                if dHer < Bridge.MOURN_THREAT or dHim < Bridge.MOURN_THREAT then
                    local seen = true
                    local sq = z:getCurrentSquare()
                    if sq ~= nil then seen = sq:isCanSee(pn) end
                    if seen then found = z break end
                end
            end
        end
    end)
    m.threat = found
    return found
end

function Bridge.mournHidden(body, red)
    local pn = 0
    pcall(function() pn = red:getPlayerNum() end)
    local sq = nil
    pcall(function() sq = body:getCurrentSquare() end)
    if sq == nil then return false end
    local seen = true
    pcall(function() seen = sq:isCanSee(pn) end)
    if not seen then return true end
    if isoToScreenX == nil or getPlayerScreenLeft == nil then return false end
    local off = false
    pcall(function()
        local x, y, z = body:getX(), body:getY(), body:getZ()
        local sx, sy = isoToScreenX(pn, x, y, z), isoToScreenY(pn, x, y, z)
        local l, t = getPlayerScreenLeft(pn), getPlayerScreenTop(pn)
        local w, h = getPlayerScreenWidth(pn), getPlayerScreenHeight(pn)

        off = sx < l - 60 or sx > l + w + 60 or sy < t - 10 or sy > t + h + 200
    end)
    return off
end

local function leavePoint(body, red, m, fx, fy, bad)
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local ax, ay = bx - fx, by - fy
    local al = math.sqrt(ax * ax + ay * ay)
    if al < 0.05 then ax, ay, al = 1, 0, 1 end
    ax, ay = ax / al, ay / al
    local pn = 0
    pcall(function() pn = red:getPlayerNum() end)
    local cell = getCell()
    local function pick(dists, straight)
        local best, bestScore = nil, nil
        for k = 0, 15 do
            local a = k * math.pi / 8
            local ux, uy = math.cos(a), math.sin(a)
            local away = ux * ax + uy * ay

            if away > -0.2 then
                for _, dist in ipairs(dists) do
                    local tx, ty = bx + ux * dist, by + uy * dist
                    local skip = false
                    for _, b in ipairs(bad or {}) do
                        if (tx - b.x) ^ 2 + (ty - b.y) ^ 2 < 2.25 then skip = true break end
                    end
                    local sq = nil
                    if not skip then pcall(function() sq = cell:getGridSquare(math.floor(tx), math.floor(ty), math.floor(bz)) end) end
                    local free = false
                    if sq ~= nil then pcall(function() free = sq:isFree(false) end) end
                    local ok = free
                    if ok and straight then
                        ok = BridgeMove.lineClear(body, tx, ty, bz)
                        if ok and m.spot ~= nil then
                            local crosses = false
                            pcall(function() crosses = BridgeMove.mournCrosses(m.spot, bx, by, tx, ty) end)
                            ok = not crosses
                        end
                    end
                    if ok then
                        local hidden = false
                        pcall(function() hidden = not sq:isCanSee(pn) end)
                        local fromHim = math.sqrt((tx - red:getX()) ^ 2 + (ty - red:getY()) ^ 2)
                        local score = (hidden and 100 or 0) + 10 * away + fromHim + 0.5 * dist
                        if bestScore == nil or score > bestScore then
                            best, bestScore = { x = tx, y = ty, z = bz, hidden = hidden, path = not straight }, score
                        end
                    end
                end
            end
        end
        return best
    end
    return pick(CFG.LEAVE.DIST, true) or pick(CFG.LEAVE.RING, false)
end

function Bridge.mournStart(body, red, opts)
    opts = opts or {}
    if BridgeHorse ~= nil and type(BridgeHorse.release) == "function" then pcall(BridgeHorse.release, "mourning", false) end
    local m = { since = Bridge.time, phase = "react", follow = Bridge.follow }
    m.tier = opts.tier or Bridge.mournTier()
    m.def = Bridge.MOURN_TIERS[m.tier] or Bridge.MOURN_TIERS.Near
    m.preview = opts.preview == true
    m.vanish = opts.vanish == true
    Bridge.mourning = m
    Bridge.mournKeepLogged = nil
    pcall(function() BridgeHeal.stop("player died") end)
    pcall(function() BridgeWash.stop("player died") end)
    pcall(function() BridgeMove.stopPath(body) end)

    Bridge.pose = nil
    pcall(function() BridgeMove.seatGuard(body) end)

    Bridge.follow = false
    Bridge.target = nil
    Bridge.result = m.preview and "mourn preview" or "player died: mourning"
    local d = -1
    pcall(function() d = math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) end)
    if m.preview then
        log(string.format("mourn preview: tier=%s, vanish=%s, %.1f from him", tostring(m.tier), tostring(m.vanish), d))
    else
        log(string.format("player died: mourning, tier=%s, %.1f from him, mode %s", tostring(m.tier), d, tostring(Bridge.mode)))
    end
end

function Bridge.mournGo(body, red, m, how, fx, fy, why)
    pcall(function() BridgeMove.stopPath(body) end)
    Bridge.pose = nil
    m.phase = how
    m.leaveSince = m.leaveSince or Bridge.time
    m.fromX, m.fromY = fx, fy
    m.hiddenSince = nil
    Bridge.holdPos = nil
    BridgeMove.forcedWalk = (how == "run") and "Run" or "Walk"
    m.bad = m.bad or {}
    Bridge.target = leavePoint(body, red, m, fx, fy, m.bad)
    m.progX, m.progY, m.progAt = body:getX(), body:getY(), Bridge.time
    local t = Bridge.target
    log(string.format("mourning: %s (%s), to %s", how, tostring(why),
        t and string.format("%.1f,%.1f %.1f away%s%s", t.x, t.y, math.sqrt((t.x - body:getX()) ^ 2 + (t.y - body:getY()) ^ 2),
            t.hidden and ", out of his sight" or "", t.path and ", engine path" or ", straight") or "nowhere, vanishes"))
end

function Bridge.mournLeave(body, red, m)

    if m.phase == "leave" then
        local t = Bridge.ownerZombie(red) or Bridge.mournThreat(body, red)
        if t ~= nil then
            local tx, ty = red:getX(), red:getY()
            pcall(function() tx, ty = t:getX(), t:getY() end)
            Bridge.mournGo(body, red, m, "run", tx, ty, "zombie while leaving")
        end
    end
    if Bridge.time - m.leaveSince >= Bridge.MOURN_LEAVE_MAX then
        Bridge.mournVanish(string.format("left for %.0f s", Bridge.MOURN_LEAVE_MAX / 60))
        return true
    end
    if Bridge.every(5) then
        if Bridge.mournHidden(body, red) then
            m.hiddenSince = m.hiddenSince or Bridge.time
            if Bridge.time - m.hiddenSince >= Bridge.MOURN_HIDE then
                Bridge.mournVanish(string.format("out of sight after %.1f s", (Bridge.time - m.leaveSince) / 60))
                return true
            end
        else
            m.hiddenSince = nil
        end
    end


    if Bridge.target ~= nil and Bridge.time - (m.progAt or Bridge.time) >= Bridge.MOURN_STALL then
        local moved = math.sqrt((body:getX() - m.progX) ^ 2 + (body:getY() - m.progY) ^ 2)
        if moved < 0.3 then


            log(string.format("mourning: stuck on the way out at %.1f,%.1f", body:getX(), body:getY()))
            Bridge.mournVanish("stuck on the way out")
            return true
        end
        m.progX, m.progY, m.progAt = body:getX(), body:getY(), Bridge.time
    end
    if Bridge.target == nil then

        Bridge.target = leavePoint(body, red, m, m.fromX, m.fromY, m.bad)
        m.progX, m.progY, m.progAt = body:getX(), body:getY(), Bridge.time
        if Bridge.target == nil then
            Bridge.mournVanish("nowhere to go")
            return true
        end
    end
    return false
end

local function mournClear()
    Bridge.mourning = nil
    Bridge.mournKeepLogged = nil
    BridgeMove.forcedWalk = nil
    Bridge.target = nil
    Bridge.pose = nil
    Bridge.follow = (Bridge.mode == "follow")
end

function Bridge.mournPreviewEnd(why)
    mournClear()
    Bridge.holdPos = nil
    pcall(function() BridgeMove.stopPath(Bridge.body) end)
    log("mourn preview ended: " .. tostring(why))
end

function Bridge.mournVanish(why)
    local m = Bridge.mourning
    if m ~= nil and m.preview and not m.vanish then
        Bridge.mournPreviewEnd(why)
        return
    end
    mournClear()
    if Bridge.alive() and Bridge.kind == "zombie" then
        Bridge.saveOutfit()
        Bridge.despawn()
        Bridge.result = "body hidden: player died"
        log("body hidden: player died (" .. tostring(why) .. ")")
    end
end

function Bridge.mournFrame(body, red)
    if Bridge.mourning == nil then Bridge.mournStart(body, red) end
    local m = Bridge.mourning
    local def = m.def or Bridge.MOURN_TIERS.Near

    local function sayLine(doneKey, at)
        if m[doneKey] or Bridge.time - m.since < (at or 20) then return end
        m[doneKey] = true
        local text = nil
        pcall(function()
            text = BridgeMoments.lineIn("EvRedDied", m.tier, nil, nil,
                (m.tier == "Love") and "Close" or "Near")
        end)
        if text ~= nil and text ~= "" then
            if Bridge.mp then
                pcall(function() Bridge.speakText(text) end)
            else
                pcall(function() Bridge.speakText(text) end)
            end
        end
    end

    sayLine("line1Done", def.line1)
    if def.line2 ~= nil then sayLine("line2Done", def.line2) end
    if m.phase == "leave" or m.phase == "run" then return Bridge.mournLeave(body, red, m) end

    local oz = Bridge.ownerZombie(red)
    local threat = oz or Bridge.mournThreat(body, red)
    if threat ~= nil then
        local tx, ty = red:getX(), red:getY()
        pcall(function() tx, ty = threat:getX(), threat:getY() end)
        Bridge.mournGo(body, red, m, "run", tx, ty, oz and "his zombie" or "zombies")
        return Bridge.mournLeave(body, red, m)
    end







    if m.phase == "react" and Bridge.time - m.since < (def.react or Bridge.MOURN_REACT) then
        if BridgeMove.onPath() then pcall(function() BridgeMove.stopPath(body) end) end
        BridgeMove.moving = false
        BridgeMove.pivotToward(body, red:getX(), red:getY(), BridgeMove.MOURN_PIVOT_DEG)
        return true
    end

    if def.approach ~= true then
        Bridge.mournGo(body, red, m, "leave", red:getX(), red:getY(), "done mourning")
        return Bridge.mournLeave(body, red, m)
    end


    if m.phase ~= "walk" and m.phase ~= "turn" and m.phase ~= "stand" then
        m.phase = "walk"
        m.walkSince = Bridge.time
        m.spot = nil
        pcall(function() m.spot = BridgeMove.corpseLine(red) end)
        Bridge.target = nil
        local d = math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2)
        local onD = -1
        if m.spot ~= nil then onD = BridgeMove.mournBodyDist(m.spot, body:getX(), body:getY()) end
        log(string.format("mourning: %.2f from his point, %.2f from his body, %s", d, onD,
            m.spot and (m.spot.front and "face down" or "on his back") or "no corpse line"))
    end
    if m.phase == "walk" then
        local how = Bridge.mournApproach(body, red, m)
        if how == "engine" then return false end
        if how == "own" then return true end

        Bridge.target = nil
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeMove.moving = false
        m.phase = "turn"
        m.turnSince = Bridge.time
    end

    local fx, fy = red:getX(), red:getY()
    if m.spot ~= nil then fx, fy = m.spot.cx, m.spot.cy end
    if m.phase == "turn" then
        local left = BridgeMove.pivotToward(body, fx, fy, BridgeMove.MOURN_PIVOT_DEG)
        if left ~= nil and left > math.rad(4) and Bridge.time - m.turnSince < 45 then return true end
        m.phase = "stand"
        m.standSince = Bridge.time
        m.standUntil = Bridge.time + (def.stand or 0)

        if def.gesture == true and not m.gestured then
            m.gestured = true
            pcall(function() body:setBumpType("PainHead") end)
        end
        local d = 0
        pcall(function() d = math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) end)
        local onD = -1
        if m.spot ~= nil then onD = BridgeMove.mournBodyDist(m.spot, body:getX(), body:getY()) end
        log(string.format("mourning: stands by him, %.2f from his point, %.2f from his body, moved %.2f, turn %s deg left%s, %.1f s after his death",
            d, onD, m.moved or 0, tostring(BridgeMove.facingOff(body, fx, fy)),
            def.gesture == true and ", hand to her head" or "", (Bridge.time - m.since) / 60))
        Bridge.mournCorpseLog(red)
    end
    if BridgeMove.onPath() then pcall(function() BridgeMove.stopPath(body) end) end
    BridgeMove.moving = false
    if m.phase == "stand" and Bridge.time >= (m.standUntil or Bridge.time) then
        Bridge.mournGo(body, red, m, "leave", red:getX(), red:getY(), "done mourning")
        return Bridge.mournLeave(body, red, m)
    end
    return true
end

function Bridge.mournCorpseLog(red)
    local found = false
    pcall(function()
        local cell = getCell()
        local cx, cy, z = math.floor(red:getX()), math.floor(red:getY()), math.floor(red:getZ())
        for dx = -1, 1 do
            for dy = -1, 1 do
                local sq = cell:getGridSquare(cx + dx, cy + dy, z)
                local list = sq and sq:getDeadBodys() or nil
                if list ~= nil then
                    for i = 0, list:size() - 1 do
                        local b = list:get(i)
                        if b ~= nil and b:isPlayer() then
                            found = true
                            log(string.format("his corpse at %.2f,%.2f angle %.2f front %s; his point %.2f,%.2f angle %.2f front %s",
                                b:getX(), b:getY(), b:getAngle(), tostring(b:isFallOnFront()), red:getX(), red:getY(),
                                red:getAnimAngleRadians(), tostring(red:isFallOnFront())))
                        end
                    end
                end
            end
        end
    end)
    if not found then log("his corpse: not found near his point") end
end

function Bridge.mournApproach(body, red, m)
    local bx, by = body:getX(), body:getY()
    m.startX = m.startX or bx
    m.startY = m.startY or by
    m.moved = math.sqrt((bx - m.startX) ^ 2 + (by - m.startY) ^ 2)
    if Bridge.time - m.walkSince >= Bridge.MOURN_WALK_MAX then
        log(string.format("mourning: could not reach him in %.0f s, stands where she is", Bridge.MOURN_WALK_MAX / 60))
        return "arrived"
    end
    if m.spot ~= nil then
        local okS, res = pcall(function() return BridgeMove.mournStepOff(body, m.spot) end)
        if okS and res == "step" then
            if m.walking then m.walking = false Bridge.target = nil end
            m.steppedOff = true
            return "own"
        end
        if okS and res == "stuck" then
            log("mourning: on him, no room to step off, stands")
            return "arrived"
        end
    end
    local rx, ry, rz = red:getX(), red:getY(), red:getZ()
    local d = math.sqrt((bx - rx) ^ 2 + (by - ry) ^ 2)



    local sameFloor = math.abs(body:getZ() - rz) < 0.5
    if sameFloor and (d <= 1.0 or (m.steppedOff and d <= Bridge.MOURN_NEAR)
        or (d <= Bridge.MOURN_NEAR and BridgeMove.lineClear(body, rx, ry, rz))) then
        if m.walking then log(string.format("mourning: came to him, %.2f from his point", d)) end
        return "arrived"
    end
    if not m.walking then
        m.walking = true
        log(string.format("mourning: %.2f from him%s, goes to him", d,
            d <= Bridge.MOURN_NEAR and " behind a wall" or ""))
    end
    Bridge.target = { x = rx, y = ry, z = rz }
    return "engine"
end

function Bridge.mournEnd(why)
    Bridge.mournVanish(why)
end

function Bridge.mournTick()
    if Bridge.mourning == nil or not Bridge.mp then return end
    if Bridge.mourning.preview then return end
    if not Bridge.redDead(BridgeData.owner()) then Bridge.mournEnd("owner alive") end
end

function Bridge.mournDrivable(body, red)
    if Bridge.mourning == nil or body == nil or red == nil then return false end
    if Bridge.body ~= body then return false end
    local dead = false
    pcall(function() dead = body:isDead() end)
    if dead then return false end
    local ok = false
    pcall(function()
        ok = math.abs(body:getZ() - red:getZ()) < 1
            and math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) <= 30
    end)
    return ok
end

function Bridge.mournCommand(parts)
    local arg = parts[3]
    if arg == "stop" then
        if Bridge.mourning == nil then return "not mourning" end
        Bridge.mournEnd("command")
        return "mourn stopped"
    end
    local tier = nil
    local vanish = false
    for i = 3, #parts do
        local token = string.lower(tostring(parts[i] or ""))
        if token == "far" or token == "near" or token == "close" or token == "love" then
            tier = string.upper(string.sub(token, 1, 1)) .. string.sub(token, 2)
        elseif token == "vanish" then
            vanish = true
        elseif token ~= "" then
            return "mourn: usage mourn [far|near|close|love] [vanish] | mourn stop"
        end
    end
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return "mourn: no body" end
    if Bridge.mourning ~= nil then return "mourn: already mourning" end
    local red = BridgeData.owner()
    local riding = false
    if red ~= nil then pcall(function() riding = red:getVehicle() ~= nil end) end
    if red == nil or riding or (Bridge.store ~= nil and Bridge.store.horse ~= nil) then
        return "mourn: not while riding or driving"
    end
    local body = Bridge.body
    local near = false
    pcall(function()
        near = math.abs(body:getZ() - red:getZ()) < 1
            and math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) <= 30
    end)
    if not near then return "mourn: too far, use come first" end
    if tier == nil then tier = Bridge.mournTier() end
    local ok = pcall(function() Bridge.mournStart(body, red, { tier = tier, preview = true, vanish = vanish }) end)
    if not ok then return "mourn: start failed" end
    return string.format("mourn: preview, tier=%s, vanish=%s", tostring(string.lower(tier)), tostring(vanish))
end

function Bridge.markDeath()
    Bridge.redDied = true
    if not Bridge.mp and Bridge.store ~= nil then Bridge.store.redDied = true end
end

function Bridge.newLifeTick()
    local st = Bridge.store
    if Bridge.newLifePending and Bridge.mp and st ~= nil
        and (BridgeData.modeOf(st) ~= "follow" or st.waitX ~= nil) then

        st.mode, st.waitX, st.waitY, st.waitZ = "follow", nil, nil, nil
        Bridge.applyStoredMode()
    end
    if not Bridge.redDied and not (st ~= nil and st.redDied) then return end
    local red = BridgeData.owner()
    if red == nil or Bridge.redDead(red) then return end
    Bridge.redDied = nil
    if st ~= nil then st.redDied = nil end
    local was = BridgeData.modeOf(st)
    local meetState = st ~= nil and st.meetState or nil
    local meetHold = meetState == "pending" or meetState == "placed" or meetState == "left"

    Bridge.sleepParked, Bridge.claimParked, Bridge.homeParked = nil, nil, false
    if not meetHold then Bridge.setMode("follow") end
    if Bridge.mp then Bridge.newLifePending = true end
    log("new character after death: " .. (meetHold and "meet spot kept" or "she comes to him") .. " (was " .. tostring(was) .. ")")
end

function Bridge.onPlayerDeath(player)
    if player ~= nil and player ~= BridgeData.owner() then return end
    Bridge.markDeath()
    if BridgeMove ~= nil then BridgeMove.traceUntil = 0 end
    if BridgeHorse ~= nil and type(BridgeHorse.release) == "function" then pcall(BridgeHorse.release, "player death", false) end
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return end
    local red = player or BridgeData.owner()
    local aware = Bridge.mournAware(Bridge.body, red)
    if Bridge.mp then
        if not aware then
            log("player died: mp, no ritual (not aware)")
            return
        end
        local body = Bridge.body
        local reach = false
        pcall(function()
            reach = body ~= nil and math.abs(body:getZ() - red:getZ()) < 1
                and math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) <= Bridge.MOURN_MP_DRIVE
        end)
        if not reach then
            log("player died: mp, no ritual (out of range)")
            return
        end
        if Bridge.mourning == nil then
            local ok = pcall(function() Bridge.mournStart(body, red) end)
            if not ok then Bridge.mournEnd("start failed") end
        end
        local d = -1
        pcall(function() d = math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) end)
        local remote = false
        pcall(function() remote = body:isRemoteZombie() end)
        log(string.format("player died: mp ritual start tier=%s bodyRemote=%s dist=%.1f ownerDead=%s",
            tostring(Bridge.mourning and Bridge.mourning.tier or Bridge.mournTier()), tostring(remote), d,
            tostring(Bridge.redDead(red))))
        return
    end
    Bridge.saveOutfit()
    if Bridge.mourning == nil and not aware then
        Bridge.despawn()
        Bridge.result = "body hidden: player died far away"
        log("body hidden: player died far away")
        return
    end
    if Bridge.mourning == nil then
        local ok = pcall(function() Bridge.mournStart(Bridge.body, red) end)
        if not ok then Bridge.mournEnd("start failed") end
    end
end
