-- target scan, follow tether, melee attack bridge
-- v28bv RV/interior follow emergency tether delivery
TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.Private = TDDUPCompanionCore.Private or {}
local P = TDDUPCompanionCore.Private

function P.getZombieListSafe()
    local cell = nil
    pcall(function()
        if getCell then cell = getCell() end
        if not cell and getWorld and getWorld() and getWorld().getCell then cell = getWorld():getCell() end
    end)
    if not cell then return nil end
    local list = nil
    pcall(function()
        if cell.getZombieList then list = cell:getZombieList() end
    end)
    return list
end

function P.listSizeSafe(list)
    if not list then return 0 end
    if type(list) == "table" then return #list end
    local size = 0
    pcall(function()
        if list.size then size = list:size() end
    end)
    return tonumber(size or 0) or 0
end

function P.listGetSafe(list, index)
    if not list then return nil end
    if type(list) == "table" then return list[index + 1] end
    local obj = nil
    pcall(function()
        if list.get then obj = list:get(index) end
    end)
    return obj
end

function P.objectIdSafe(obj)
    if not obj then return nil end
    local id = nil
    pcall(function()
        if obj.getOnlineID then id = obj:getOnlineID() end
    end)
    if id ~= nil then return tostring(id) end
    pcall(function()
        if obj.getID then id = obj:getID() end
    end)
    if id ~= nil then return tostring(id) end
    return tostring(obj)
end


function P.zombieIsGrounded10c(zombie)
    if not zombie then return false end
    local result = false
    pcall(function() if zombie.isOnFloor and zombie:isOnFloor() then result = true end end)
    pcall(function() if zombie.isKnockedDown and zombie:isKnockedDown() then result = true end end)
    pcall(function() if zombie.isFallOnFront and zombie:isFallOnFront() then result = true end end)
    pcall(function() if zombie.isCrawling and zombie:isCrawling() then result = true end end)
    pcall(function() if zombie.isCrawler and zombie:isCrawler() then result = true end end)
    return result
end

function P.isGroundSuppressed10c(zombie)
    if not zombie or not TDDUPCompanionCore.state or not TDDUPCompanionCore.state.groundSuppress then return false end
    if not P.zombieIsGrounded10c(zombie) then return false end
    local id = P.objectIdSafe(zombie)
    local untilTick = id and TDDUPCompanionCore.state.groundSuppress[id] or nil
    if untilTick and untilTick > (TDDUPCompanionCore.state.tick or 0) then
        return true
    end
    if untilTick then TDDUPCompanionCore.state.groundSuppress[id] = nil end
    return false
end

function P.suppressGroundTarget10c(zombie, reason, ticks)
    if not zombie or not TDDUPCompanionCore.state then return end
    local id = P.objectIdSafe(zombie)
    if not id then return end
    TDDUPCompanionCore.state.groundSuppress = TDDUPCompanionCore.state.groundSuppress or {}
    local untilTick = (TDDUPCompanionCore.state.tick or 0) + (ticks or TDDUPCompanionCore.DEFAULTS.groundFailedIgnoreTicks or 900)
    TDDUPCompanionCore.state.groundSuppress[id] = untilTick
    P.log("Ground target suppressed after failed finisher id=" .. tostring(id)
        .. " untilTick=" .. tostring(untilTick)
        .. " reason=" .. tostring(reason or "unknown"))
end

function P.isDraggedCorpseProxy(zombie)
    if not zombie then return false end
    local ok, value = pcall(function()
        return zombie.isReanimatedForGrappleOnly and zombie:isReanimatedForGrappleOnly()
    end)
    return ok and value == true
end

function P.zombieIsValid(zombie)
    if not zombie or P.isDraggedCorpseProxy(zombie) then return false end
    local dead = false
    pcall(function()
        if zombie.isDead then dead = zombie:isDead() end
    end)
    if dead then return false end
    local health = nil
    pcall(function()
        if zombie.getHealth then health = zombie:getHealth() end
    end)
    if health ~= nil and tonumber(health) and tonumber(health) <= 0 then return false end
    return true
end

function P.zombieTargetSafe(zombie)
    local target = nil
    pcall(function()
        if zombie and zombie.getTarget then target = zombie:getTarget() end
    end)
    return target
end

function P.currentROE()
    local roe = tostring(TDDUPCompanionCore.state.rulesOfEngagement or "defensive"):lower()
    if roe == "passive" or roe == "defensive" or roe == "aggressive" then return roe end
    return "defensive"
end

function P.threatScore(npc, player, zombie, roe, attackRange, buildInfo)
    if not npc or not P.zombieIsValid(zombie) then return nil end
    if P.isGroundSuppressed10c and P.isGroundSuppressed10c(zombie) then return nil end

    local dz = 999
    pcall(function() dz = math.abs((zombie:getZ() or 0) - (npc:getZ() or 0)) end)
    if dz > 0.1 then return nil end

    local distMember = P.dist2(npc, zombie)
    local distLeader = 9999
    if player then
        local pdz = 999
        pcall(function() pdz = math.abs((zombie:getZ() or 0) - (player:getZ() or 0)) end)
        if pdz <= 0.1 then
            distLeader = P.dist2(player, zombie)
        end
    end

    local radius = TDDUPCompanionCore.DEFAULTS.defensiveProtectRadius or TDDUPCompanionCore.DEFAULTS.protectRadius or 5.0
    if roe == "aggressive" then
        radius = TDDUPCompanionCore.DEFAULTS.aggressiveProtectRadius or radius
    end

    -- CompanionCore050: melee threat awareness is local around the spouse.
    local heldWeapon = nil
    pcall(function()
        if npc and npc.getPrimaryHandItem then heldWeapon = npc:getPrimaryHandItem() end
    end)
    local firearmSystemsActive = TDDUPCompanionCore.state.firearmSystemsEnabled == true
    if firearmSystemsActive ~= true or not P.isRangedWeapon(heldWeapon) then
        radius = TDDUPCompanionCore.DEFAULTS.meleeThreatRadius or radius
    end

    -- Firearms may engage at their weapon range, but the scan is still bounded so
    -- the follower does not drag combat into unloaded/irrelevant areas. Guard this
    -- because B42 IsoPlayer/NPC exposure differs across builds.
    if firearmSystemsActive == true and P.isRangedWeapon(heldWeapon) then
        radius = math.min(math.max(radius, (attackRange or 0) + 0.25), TDDUPCompanionCore.DEFAULTS.firearmMaxRange or 30.0)
    end

    if distMember > radius and distLeader > radius then
        return nil
    end

    local score = math.min(distMember, distLeader + 0.5)
    local target = P.zombieTargetSafe(zombie)
    local targetOnMember = target == npc
    local targetOnLeader = player ~= nil and target == player
    local leaderDanger = player ~= nil and distLeader <= (TDDUPCompanionCore.DEFAULTS.leaderDangerRadius or 1.50)
    local leaderCritical = player ~= nil and distLeader <= (TDDUPCompanionCore.DEFAULTS.leaderCriticalRadius or 0.75)

    if targetOnMember then score = score - (TDDUPCompanionCore.DEFAULTS.memberTargetBonus or 2.00) end
    if targetOnLeader then score = score - (TDDUPCompanionCore.DEFAULTS.leaderTargetBonus or 2.75) end
    if leaderCritical then
        score = score - (TDDUPCompanionCore.DEFAULTS.leaderCriticalBonus or 2.25)
    elseif leaderDanger then
        score = score - (TDDUPCompanionCore.DEFAULTS.leaderDangerBonus or 1.25)
    end

    -- v28hy-perf01: the global selector scores many zombies. Do not create one
    -- Lua table per candidate; detailed diagnostics are rebuilt once for the
    -- selected winner below.
    if buildInfo == false then
        return score
    end

    return score, {
        distMember = distMember,
        distLeader = distLeader,
        targetOnMember = targetOnMember,
        targetOnLeader = targetOnLeader,
        leaderDanger = leaderDanger,
        leaderCritical = leaderCritical,
        roe = roe,
        radius = radius,
        attackRange = attackRange
    }
end

function P.findNearestZombie(npc, radius)
    if not npc or not npc:getSquare() then return nil, 999999 end

    local roe = P.currentROE()
    if roe == "passive" then
        TDDUPCompanionCore.state.lastThreatInfo = { roe = "passive", reason = "passive" }
        return nil, 999999
    end

    local player = P.getPlayerSafe(0)
    local weapon = nil
    pcall(function() weapon = npc:getPrimaryHandItem() end)
    local attackRange = P.weaponAttackRange(weapon)
    local zombies = P.getZombieListSafe()
    local size = P.listSizeSafe(zombies)
    local maxScan = TDDUPCompanionCore.DEFAULTS.maxZombiesPerCombatScan or 160
    if size <= 0 then return nil, 999999 end
    if size > maxScan then size = maxScan end

    local best = nil
    local bestScore = 999999
    local stickyZombie = nil
    local stickyScore = nil
    local previousTarget = TDDUPCompanionCore.state.lastTargetZombieRef

    for i = 0, size - 1 do
        local zombie = P.listGetSafe(zombies, i)
        local score = P.threatScore(npc, player, zombie, roe, attackRange, false)
        if score then
            -- v28hy-perf01: object identity is enough for stickiness. Avoid
            -- getOnlineID/getID pcalls and tostring allocation for every scored
            -- candidate in every scan.
            if previousTarget ~= nil and zombie == previousTarget then
                stickyZombie = zombie
                stickyScore = score
            end
            if score < bestScore then
                best = zombie
                bestScore = score
            end
        end
    end

    if stickyZombie and best and stickyScore then
        local hysteresis = TDDUPCompanionCore.DEFAULTS.targetStickinessHysteresis or 0.85
        if stickyScore <= (bestScore + hysteresis) then
            best = stickyZombie
            bestScore = stickyScore
        end
    end

    if best then
        local _, bestInfo = P.threatScore(npc, player, best, roe, attackRange, true)
        TDDUPCompanionCore.state.lastTargetZombieRef = best
        TDDUPCompanionCore.state.lastTargetId = P.objectIdSafe(best)
        TDDUPCompanionCore.state.lastThreatInfo = bestInfo
        return best, bestInfo and bestInfo.distMember or P.dist2(npc, best)
    end

    TDDUPCompanionCore.state.lastTargetZombieRef = nil
    TDDUPCompanionCore.state.lastTargetId = nil
    TDDUPCompanionCore.state.lastThreatInfo = nil
    return nil, 999999
end


-- HF11 close-protection combat:
-- Do not enumerate the cell-wide zombie list for normal spouse combat.  Instead,
-- inspect only the 5x5 square bubbles around the spouse/player and reject targets
-- that require crossing a wall, window, door, fence, or blocked stair edge.
-- The target must remain local; we deliberately do not pathfind around structures.
function P.supportIsZombie(obj)
    if not obj then return false end
    if not instanceof then return false end
    local ok, result = pcall(function() return instanceof(obj, "IsoZombie") end)
    return ok == true and result == true
end

function P.supportEdgeBlocked(fromSq, toSq)
    if not fromSq or not toSq then return true end

    -- Collision query is the mandatory baseline; unknown means no attack.
    local okA, a = pcall(function() return fromSq:isBlockedTo(toSq) end)
    local okB, b = pcall(function() return toSq:isBlockedTo(fromSq) end)
    if not okA or not okB or type(a) ~= "boolean" or type(b) ~= "boolean" then return true end
    local blocked = a or b
    local function test(call)
        if blocked then return end
        local ok, result = pcall(call)
        if ok and result == true then blocked = true end
    end

    -- B42.20 public IsoGridSquare APIs. Check both directions because several
    -- edge flags are stored directionally on north/west square boundaries.
    test(function() return fromSq:isBlockedTo(toSq) end)
    test(function() return toSq:isBlockedTo(fromSq) end)
    test(function() return fromSq:isDoorBlockedTo(toSq) end)
    test(function() return toSq:isDoorBlockedTo(fromSq) end)
    test(function() return fromSq:isWindowTo(toSq) end)
    test(function() return toSq:isWindowTo(fromSq) end)
    test(function() return fromSq:isWallTo(toSq) end)
    test(function() return toSq:isWallTo(fromSq) end)
    test(function() return fromSq:isHoppableTo(toSq) end)
    test(function() return toSq:isHoppableTo(fromSq) end)
    test(function() return fromSq:getWallHoppableTo(toSq) ~= nil end)
    test(function() return toSq:getWallHoppableTo(fromSq) ~= nil end)
    test(function() return fromSq:getTransparentWallTo(toSq) ~= nil end)
    test(function() return toSq:getTransparentWallTo(fromSq) ~= nil end)
    test(function() return fromSq:isStairBlockedTo(toSq) end)
    test(function() return toSq:isStairBlockedTo(fromSq) end)
    return blocked == true
end

local function supportGridSquare(cell, x, y, z)
    if not cell or not cell.getGridSquare then return nil end
    local sq = nil
    pcall(function() sq = cell:getGridSquare(x, y, z) end)
    return sq
end

local function supportMonotonicRouteClear(cell, fromSq, toSq, xFirst)
    if not cell or not fromSq or not toSq then return false end
    local x, y, z = fromSq:getX(), fromSq:getY(), fromSq:getZ()
    local tx, ty, tz = toSq:getX(), toSq:getY(), toSq:getZ()
    if z ~= tz then return false end

    local function walkAxis(axis)
        local target = axis == "x" and tx or ty
        while (axis == "x" and x or y) ~= target do
            local nx, ny = x, y
            if axis == "x" then
                nx = x + (tx > x and 1 or -1)
            else
                ny = y + (ty > y and 1 or -1)
            end
            local nextSq = supportGridSquare(cell, nx, ny, z)
            local curSq = supportGridSquare(cell, x, y, z)
            if not nextSq or not curSq or P.supportEdgeBlocked(curSq, nextSq) then
                return false
            end
            x, y = nx, ny
        end
        return true
    end

    if xFirst then
        if not walkAxis("x") then return false end
        if not walkAxis("y") then return false end
    else
        if not walkAxis("y") then return false end
        if not walkAxis("x") then return false end
    end
    return x == tx and y == ty
end

function P.supportRouteClear(npc, zombie)
    if not npc or not zombie then return false end
    local fromSq, toSq = nil, nil
    pcall(function() fromSq = npc:getSquare() end)
    pcall(function() toSq = zombie:getSquare() end)
    if not fromSq or not toSq then return false end
    if fromSq:getZ() ~= toSq:getZ() then return false end

    local dx = math.abs(toSq:getX() - fromSq:getX())
    local dy = math.abs(toSq:getY() - fromSq:getY())
    local maxSteps = tonumber(TDDUPCompanionCore.state.supportCombatMaxRouteSteps or 6) or 6
    if (dx + dy) > maxSteps then return false end

    local cell = nil
    pcall(function()
        if npc.getCell then cell = npc:getCell() end
        if not cell and getCell then cell = getCell() end
    end)
    if not cell then return false end

    -- Either simple monotonic route may be used, but we never ask the pathfinder
    -- to route around the obstacle.  Closed/open door edges, windows and fences
    -- are intentionally treated as "stay with the player" boundaries.
    if supportMonotonicRouteClear(cell, fromSq, toSq, true) then return true end
    if dx > 0 and dy > 0 and supportMonotonicRouteClear(cell, fromSq, toSq, false) then return true end
    return false
end

-- R14P7: attack acquisition needs a stricter rule than route reachability.
-- supportRouteClear() intentionally accepts a short L-shaped route, which is useful
-- for navigation but can still hand Java melee a zombie that is directly behind a
-- closed door, wall, window or fence.  This direct line walker is conservative:
-- every crossed grid edge must be unobstructed, and diagonal steps require both
-- cardinal edge pairs to be clear.  It does not path around structures.
local function supportDirectStepClear(cell, x, y, z, nx, ny)
    local curSq = supportGridSquare(cell, x, y, z)
    local nextSq = supportGridSquare(cell, nx, ny, z)
    if not curSq or not nextSq then return false end

    local sx = nx - x
    local sy = ny - y
    if sx ~= 0 and sy ~= 0 then
        local xSq = supportGridSquare(cell, nx, y, z)
        local ySq = supportGridSquare(cell, x, ny, z)
        if not xSq or not ySq then return false end
        if P.supportEdgeBlocked(curSq, xSq) then return false end
        if P.supportEdgeBlocked(curSq, ySq) then return false end
        if P.supportEdgeBlocked(xSq, nextSq) then return false end
        if P.supportEdgeBlocked(ySq, nextSq) then return false end
        return true
    end

    return P.supportEdgeBlocked(curSq, nextSq) ~= true
end

-- HF92: require a known matching interior building, or two outdoor squares.
function P.supportSameCombatBuilding(fromSq, toSq)
    local ok, allowed = pcall(function()
        local a, b = fromSq:getBuilding(), toSq:getBuilding()
        if a ~= nil or b ~= nil then return a ~= nil and a == b end
        return fromSq:isOutside() == true and toSq:isOutside() == true
    end)
    return ok and allowed == true
end

function P.supportDirectAttackClear(npc, zombie)
    if not npc or not zombie then return false end

    local fromSq, toSq = nil, nil
    pcall(function() fromSq = npc:getSquare() end)
    pcall(function() toSq = zombie:getSquare() end)
    if not fromSq or not toSq then return false end
    if fromSq:getZ() ~= toSq:getZ() then return false end

    if not P.supportSameCombatBuilding(fromSq, toSq) then return false end
    local x, y, z = fromSq:getX(), fromSq:getY(), fromSq:getZ()
    local tx, ty = toSq:getX(), toSq:getY()
    if x == tx and y == ty then return true end

    local dx = math.abs(tx - x)
    local dy = math.abs(ty - y)
    local maxSteps = tonumber(TDDUPCompanionCore.state.supportCombatMaxRouteSteps or 6) or 6
    if math.max(dx, dy) > maxSteps then return false end

    local cell = nil
    pcall(function()
        if npc.getCell then cell = npc:getCell() end
        if not cell and getCell then cell = getCell() end
    end)
    if not cell then return false end

    local sx = tx > x and 1 or (tx < x and -1 or 0)
    local sy = ty > y and 1 or (ty < y and -1 or 0)
    local err = dx - dy
    local guard = 0

    while x ~= tx or y ~= ty do
        guard = guard + 1
        if guard > 16 then return false end

        local e2 = 2 * err
        local nx, ny = x, y
        if e2 > -dy then
            err = err - dy
            nx = x + sx
        end
        if e2 < dx then
            err = err + dx
            ny = y + sy
        end

        if not supportDirectStepClear(cell, x, y, z, nx, ny) then
            return false
        end
        x, y = nx, ny
    end

    return true
end

local function supportDistance(a, b)
    if not a or not b then return 999999 end
    local d = 999999
    pcall(function() d = P.dist2(a, b) end)
    return tonumber(d or 999999) or 999999
end

local function supportCandidateEligible(npc, player, zombie, selfRadius, playerRadius, includePlayerBubble)
    if not P.supportIsZombie(zombie) or not P.zombieIsValid(zombie) then return false, 999999, 999999 end

    local nz, zz = 999, 998
    pcall(function() nz = npc:getZ() end)
    pcall(function() zz = zombie:getZ() end)
    if math.abs((tonumber(nz) or 999) - (tonumber(zz) or 998)) > 0.1 then
        return false, 999999, 999999
    end

    local dn = supportDistance(npc, zombie)
    local dp = includePlayerBubble and supportDistance(player, zombie) or 999999
    local inSelf = dn <= selfRadius
    local inPlayer = includePlayerBubble and dp <= playerRadius
    if not inSelf and not inPlayer then return false, dn, dp end

    local maxAssist = tonumber(TDDUPCompanionCore.state.supportCombatMaxAssistDistance or 4.25) or 4.25
    if dn > maxAssist then return false, dn, dp end

    -- R14P7: support combat is a direct-protection lane, not a path-around-obstacles
    -- lane.  A zombie behind any door/wall/window/fence must not become a melee target.
    if not P.supportDirectAttackClear(npc, zombie) then
        local perf = rawget(_G, "WolfBondPerf")
        if perf and perf.Count then perf.Count("combat.structuralCandidateRejected", 1) end
        return false, dn, dp
    end
    return true, dn, dp
end

function P.findSupportZombie(npc, player, includePlayerBubble)
    if not npc or not npc:getSquare() then return nil, 999999, "support-no-npc" end
    includePlayerBubble = includePlayerBubble == true and player ~= nil

    local acquireSelf = tonumber(TDDUPCompanionCore.state.supportCombatSelfRadius or 2.25) or 2.25
    local acquirePlayer = tonumber(TDDUPCompanionCore.state.supportCombatPlayerRadius or 2.25) or 2.25
    local retain = tonumber(TDDUPCompanionCore.state.supportCombatRetainRadius or 2.75) or 2.75

    local previous = TDDUPCompanionCore.state.supportTargetZombieRef

    local cell = nil
    pcall(function()
        if npc.getCell then cell = npc:getCell() end
        if not cell and getCell then cell = getCell() end
    end)
    if not cell then return nil, 999999, "support-no-cell" end

    local best, bestDist, bestScore = nil, 999999, 999999

    local function consider(zombie, selfRadius, playerRadius, stickyBonus)
        local eligible, dn, dp = supportCandidateEligible(
            npc, player, zombie,
            selfRadius or acquireSelf,
            playerRadius or acquirePlayer,
            includePlayerBubble)
        if not eligible then return end

        local pr = playerRadius or acquirePlayer
        local inPlayerBubble = includePlayerBubble and dp <= pr
        local score
        if inPlayerBubble then
            score = (dp * 0.70) + (dn * 0.20)
        else
            score = 10.0 + dn
        end

        local target = P.zombieTargetSafe(zombie)
        if target == player then
            score = score - 4.0
        elseif target == npc then
            score = score - 3.0
        end
        if stickyBonus then score = score - stickyBonus end

        if score < bestScore then
            best, bestDist, bestScore = zombie, dn, score
        end
    end

    -- R14P9C/R14P9F: same two protection bubbles, one ordered spatial union.
    -- Spouse-centered coordinates are inserted first. Player-centered coordinates
    -- already present are skipped. Exact eligibility still checks both actors.
    local unionX, unionY, unionZ = {}, {}, {}
    local seenByZ = {}

    local function addBubbleToUnion(center, radius)
        if not center then return end

        local centerSq = nil
        pcall(function() centerSq = center:getSquare() end)
        if not centerSq then return end

        local cx, cy, cz = centerSq:getX(), centerSq:getY(), centerSq:getZ()
        local r = math.ceil(radius)

        for x = cx - r, cx + r do
            for y = cy - r, cy + r do
                local seenZ = seenByZ[cz]
                if not seenZ then
                    seenZ = {}
                    seenByZ[cz] = seenZ
                end

                local seenX = seenZ[x]
                if not seenX then
                    seenX = {}
                    seenZ[x] = seenX
                end

                if seenX[y] ~= true then
                    seenX[y] = true
                    unionX[#unionX + 1] = x
                    unionY[#unionY + 1] = y
                    unionZ[#unionZ + 1] = cz
                end
            end
        end
    end

    addBubbleToUnion(npc, acquireSelf)
    if includePlayerBubble then
        addBubbleToUnion(player, acquirePlayer)
    end

    for i = 1, #unionX do
        local sq = supportGridSquare(cell, unionX[i], unionY[i], unionZ[i])
        if sq and sq.getMovingObjects then
            local moving = nil
            pcall(function() moving = sq:getMovingObjects() end)
            local count = P.listSizeSafe(moving)

            for j = 0, count - 1 do
                local obj = P.listGetSafe(moving, j)
                if P.supportIsZombie(obj) then
                    local inAcquireBubble = supportDistance(npc, obj) <= acquireSelf
                    if not inAcquireBubble and includePlayerBubble then
                        inAcquireBubble = supportDistance(player, obj) <= acquirePlayer
                    end

                    if inAcquireBubble then
                        consider(obj)
                    end
                end
            end
        end
    end

    if previous then
        consider(previous, retain, retain, 0.35)
    end

    TDDUPCompanionCore.state.supportTargetZombieRef = best
    if best then
        return best, bestDist, best == previous and "support-retain" or "support-acquire"
    end
    return nil, 999999, "support-clear"
end

-- v28hy-perf02: Relax-specific zombie polling removed.
-- Normal combat selector remains available to non-Relax combat owners.

function P.tryPathToLocation(npc, x, y, z, running, sprinting)
    if not npc then return false, "missing_actor" end
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then perf.Count("path.core.requests", 1) end

    if running ~= nil then
        pcall(function() npc:setRunning(running == true or sprinting == true) end)
        pcall(function() npc:setSprinting(sprinting == true) end)
    end

    -- Follow owns a PathFindBehavior2 instance directly. Do not enqueue an
    -- ISPathFindAction and never clear the NPC's shared TimedActionQueue:
    -- that queue may contain work owned by jobs, combat, or other mods.
    local behavior = nil
    local okGet, value = pcall(function()
        return npc:getPathFindBehavior2()
    end)
    if not okGet or not value then
        return false, "path-behavior-unavailable"
    end
    behavior = value

    local okPath, result = pcall(function()
        return behavior:pathToLocationF(x, y, z)
    end)
    if not okPath then
        return false, "path-start-exception:" .. tostring(result)
    end
    if result == false then
        return false, "path-start-rejected"
    end

    return true, "path-started"
end


function P.applyAISteerToward(npc, tx, ty, running, sprinting)
    if not TDDUPCompanionCore.state.useAISteer then return false end
    local dx = tx - npc:getX()
    local dy = ty - npc:getY()
    local nx, ny, d = P.normalize(dx, dy)
    local st = TDDUPCompanionCore.state
    local tick = tonumber(st.tick or 0) or 0

    if d <= 0.1 then
        st.manualFollowLease = nil
        P.clearAIControls(npc)
        return true
    end

    -- A successful pcall only means that the Java bridge did not throw.
    -- Require an explicit bridge acknowledgement, then independently verify
    -- real NPC X/Y progress. A silent Java-side rejection is never "moving".
    local bridgeOK, bridgeVersion, bridgeStatus = P.javaBridgeReady()
    if not bridgeOK or type(TDDUPCompanionManualMove) ~= "function" then
        st.manualFollowLease = nil
        local t = tick
        if t < 30 or (t % 300) == 0 then
            P.log("Manual movement bridge unavailable: " .. tostring(bridgeStatus or "bridge-not-ready")
                .. " version=" .. tostring(bridgeVersion or "nil"))
        end
        return false
    end

    local lease = st.manualFollowLease
    if lease then
        local x, y = npc:getX(), npc:getY()
        local moved = math.sqrt((x - (lease.x or x)) ^ 2 + (y - (lease.y or y)) ^ 2)
        if moved >= 0.15 then
            lease.x, lease.y = x, y
            lease.lastProgressTick = tick
        elseif tick - (tonumber(lease.lastProgressTick or tick) or tick) >= 24 then
            pcall(function()
                TDDUPCompanionManualMove(npc, 0.0, 0.0, false, false, true)
            end)
            if P.clearAIControls then P.clearAIControls(npc) end
            st.manualFollowLease = nil
            if tick < 30 or (tick % 180) == 0 then
                P.log("Manual movement watchdog: no real X/Y progress; yielding to PathFindBehavior2.")
            end
            return false
        end
    end

    local okCall, status = pcall(
        TDDUPCompanionManualMove,
        npc, dx, dy, running == true, sprinting == true, true
    )
    if not okCall or status == false then
        -- Release only the manual input owned by this Follow call. Do not touch
        -- the timed-action queue or cancel another module's current action.
        pcall(function()
            TDDUPCompanionManualMove(npc, 0.0, 0.0, false, false, true)
        end)
        if P.clearAIControls then P.clearAIControls(npc) end
        st.manualFollowLease = nil
        local t = tick
        if t < 30 or (t % 180) == 0 then
            P.log("Manual movement bridge not acknowledged; falling back to PathFindBehavior2: "
                .. tostring(status))
        end
        return false
    end

    if not lease then
        st.manualFollowLease = {
            x = npc:getX(), y = npc:getY(),
            lastProgressTick = tick,
            issuedTick = tick,
        }
    end
    return true
end

-- v28bv: the follow tether may cross map-space boundaries when Project RV
-- Interior moves the player to map_distanciado while the spouse shell remains
-- outside, or when the player exits while the spouse shell is still inside.
-- The previous v28bu guard skipped RV contexts entirely; that prevented storms
-- but also prevented a following spouse from arriving. Keep passive RV systems
-- quiet, but let the explicit Follow emergency tether place the spouse on a
-- safe square beside the player.
local function followSpawnSquareSafe(sq, player, npc, baseSq)
    if not sq or not player then return false end
    local ok, valid = pcall(function()
        if sq:isSolid() or sq:isSolidTrans() then return false end
        local z = sq:getZ()
        if math.abs(z - player:getZ()) > 0.01 then return false end
        local px, py = player:getX(), player:getY()
        local sx, sy = sq:getX() + 0.5, sq:getY() + 0.5
        -- Never place the spouse on the leader's own tile or body.
        if math.max(math.abs(sq:getX() - math.floor(px)),
            math.abs(sq:getY() - math.floor(py))) < 1 then return false end
        local dx, dy = sx - px, sy - py
        if (dx * dx + dy * dy) < 0.90 * 0.90 then return false end
        if baseSq and sq.isBlockedTo and baseSq.isBlockedTo then
            if sq:isBlockedTo(baseSq) or baseSq:isBlockedTo(sq) then return false end
        end
        local objects = sq:getMovingObjects()
        if objects then
            local count = P.listSizeSafe(objects)
            for i = 0, count - 1 do
                local obj = P.listGetSafe(objects, i)
                if obj and obj ~= npc and obj ~= player then
                    local isDead = false
                    pcall(function() if obj.isDead then isDead = obj:isDead() == true end end)
                    if not isDead then
                        local ox, oy = nil, nil
                        pcall(function() ox, oy = obj:getX(), obj:getY() end)
                        if ox and oy then
                            local odx, ody = sx - ox, sy - oy
                            if (odx * odx + ody * ody) < 0.65 * 0.65 then return false end
                        end
                    end
                end
            end
        end
        return true
    end)
    return ok and valid == true
end

local function findSeparatedFollowSpawn(player, npc)
    if not player or not player.getSquare then return nil end
    local baseSq = player:getSquare()
    if not baseSq then return nil end
    local cell = nil
    pcall(function()
        if player.getCell then cell = player:getCell() end
        if not cell and getCell then cell = getCell() end
    end)
    if not cell or not cell.getGridSquare then return nil end
    local bx, by, bz = baseSq:getX(), baseSq:getY(), baseSq:getZ()
    -- Search nearest rings first. Never fall back to the player's own square:
    -- that creates overlapping bodies and can strand the follower in a push loop.
    for radius = 1, 3 do
        for dx = -radius, radius do
            for dy = -radius, radius do
                if math.max(math.abs(dx), math.abs(dy)) == radius then
                    local candidate = nil
                    pcall(function() candidate = cell:getGridSquare(bx + dx, by + dy, bz) end)
                    if followSpawnSquareSafe(candidate, player, npc, baseSq) then
                        return candidate, candidate:getX() + 0.5,
                            candidate:getY() + 0.5, candidate:getZ()
                    end
                end
            end
        end
    end
    return nil
end

local function emergencyTeleportNearPlayer(npc, player)
    if not npc or not player then return false, "missing_actor" end

    local rvContext = false
    pcall(function()
        rvContext = TDDUPCompanionCore
            and type(TDDUPCompanionCore.isRVInteriorContext) == "function"
            and TDDUPCompanionCore.isRVInteriorContext(player, npc) == true
    end)

    local sq, x, y, z = findSeparatedFollowSpawn(player, npc)
    if not sq then
        return false, "no-separated-free-square"
    end

    local moved = false
    if TDDUPCompanionCore and type(TDDUPCompanionCore.placeNpcOnSquareSoft) == "function" then
        local okPlace, result = pcall(function()
            return TDDUPCompanionCore.placeNpcOnSquareSoft(npc, sq, x, y, z)
        end)
        moved = okPlace == true and result == true
    end

    if moved ~= true then
        -- Temporarily disable collision only while relocating the NPC. Restore
        -- every movement flag even if a square update throws midway; leaving
        -- blockMovement=false makes the companion ghost through the leader and
        -- visually behave like one attached moving object.
        local okManual = pcall(function()
            if npc.setNoClip then npc:setNoClip(true) end
            if npc.setCollidable then npc:setCollidable(false) end
            if npc.setBlockMovement then npc:setBlockMovement(false) end
            if npc.removeFromSquare then npc:removeFromSquare() end
            if npc.setX then npc:setX(x) end
            if npc.setY then npc:setY(y) end
            if npc.setZ then npc:setZ(z) end
            if npc.setLx then npc:setLx(x) end
            if npc.setLy then npc:setLy(y) end
            if npc.setLz then npc:setLz(z) end
            if sq.AddMovingObject then sq:AddMovingObject(npc) end
            if npc.setCurrent then npc:setCurrent(sq) end
            if npc.setSquare then npc:setSquare(sq) end
            if npc.setCurrentSquare then npc:setCurrentSquare(sq) end
            if npc.setCurrentSquareFromPosition then npc:setCurrentSquareFromPosition(x, y, z) end
            if npc.ensureOnTile then npc:ensureOnTile() end
        end)
        -- Always restore normal world collision, including the error path.
        pcall(function() if npc.setNoClip then npc:setNoClip(false) end end)
        pcall(function() if npc.setCollidable then npc:setCollidable(true) end end)
        pcall(function() if npc.setBlockMovement then npc:setBlockMovement(true) end end)
        moved = okManual == true
    end

    if moved then
        -- Normalize collision flags regardless of which relocation backend
        -- succeeded (soft placement or the manual square-transfer fallback).
        pcall(function() if npc.setNoClip then npc:setNoClip(false) end end)
        pcall(function() if npc.setCollidable then npc:setCollidable(true) end end)
        pcall(function() if npc.setBlockMovement then npc:setBlockMovement(true) end end)
        -- The relocation invalidates the previous Follow destination. Cancel
        -- only our Follow-owned path before the next tick can advance it.
        if P.resetFollowPathLease then
            P.resetFollowPathLease(npc, "follow-emergency-relocation", true)
        end
        if P.clearAIControls then P.clearAIControls(npc) end
        pcall(function() if npc.setSneaking then npc:setSneaking(false) end end)
        pcall(function() if npc.setCrawling then npc:setCrawling(false) end end)
        pcall(function() if npc.setRunning then npc:setRunning(false) end end)
        pcall(function() if npc.setSprinting then npc:setSprinting(false) end end)
        pcall(function() if player and npc.faceThisObject then npc:faceThisObject(player) end end)

        pcall(function()
            local st = TDDUPCompanionCore and TDDUPCompanionCore.state
            if st and st.brain then
                st.brain.order = "follow"
                st.brain.requestedOrder = "follow"
                st.brain.currentTask = nil
                st.brain.path = nil
                st.brain.pathTarget = nil
                st.brain.relaxStatus = rvContext and "follow-emergency-teleport-rv" or "follow-emergency-teleport"
            end
        end)

        -- A relocation is not a reason to force a full model rehydrate every
        -- time. Only repair visible flags if the renderer actually reports damage.
        pcall(function()
            local repair = WolfCompanion and WolfCompanion.VisibilityRepair
            if repair and type(repair.refreshVisibleOnly) == "function" then
                repair.refreshVisibleOnly(npc, player, "follow-emergency-relocation")
            end
        end)

        if P.log then
            P.log("Follow emergency relocation separated from leader"
                .. " npc=" .. string.format("%.2f,%.2f,%.2f", x, y, z)
                .. " leader=" .. string.format("%.2f,%.2f,%.2f", player:getX(), player:getY(), player:getZ())
                .. " rv=" .. tostring(rvContext))
        end
        return true, "moved-separated"
    end

    return false, "move_failed"
end



-- v28hy-perf05: Follow path lease.
-- Normal Follow uses one direct PathFindBehavior2 owner. Advance it on every game
-- tick and retain the lease while it progresses; replan only on meaningful target
-- drift or a confirmed no-progress stall. Traversal explicitly takes ownership
-- and clears this lease before starting its native door/fence/window action.
local function followTileKey(npc)
    if not npc or not npc.getSquare then return nil end
    local sq = nil
    pcall(function() sq = npc:getSquare() end)
    if not sq then return nil end
    return tostring(sq:getX()) .. ":" .. tostring(sq:getY()) .. ":" .. tostring(sq:getZ())
end

local function neutralizeFollowPath(npc, reason)
    if not npc then return end
    -- Only cancel the PathFindBehavior2 owned by this Follow controller.
    -- Never clear ISTimedActionQueue: it is shared with unrelated NPC systems.
    pcall(function()
        if npc.getPathFindBehavior2 then
            local behavior = npc:getPathFindBehavior2()
            if behavior and behavior.cancel then behavior:cancel() end
            if behavior and behavior.reset then behavior:reset() end
        end
    end)
    pcall(function() if npc.setPath2 then npc:setPath2(nil) end end)
    if P.clearAIControls then P.clearAIControls(npc) end
    pcall(function() if npc.setMoving then npc:setMoving(false) end end)
    pcall(function() if npc.setVariable then npc:setVariable("bMoving", false) end end)
    pcall(function() if npc.setRunning then npc:setRunning(false) end end)
    pcall(function() if npc.setSprinting then npc:setSprinting(false) end end)
    pcall(function() if npc.setJustMoved then npc:setJustMoved(false) end end)
end

function P.resetFollowPathLease(npc, reason, neutralize)
    local st = TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    if not st then return end
    if neutralize == true and npc then neutralizeFollowPath(npc, reason) end
    st.followPathLease = nil
    st.followPathCooldownUntilTick = nil
    st.manualFollowLease = nil
    st.followTargetLease = nil
end
 
local function releaseManualFollowLease(npc, reason)
    local st = TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    if not st or not st.manualFollowLease then return false end
    -- Release only the input token previously issued by this Follow controller.
    pcall(function()
        if type(TDDUPCompanionManualMove) == "function" then
            TDDUPCompanionManualMove(npc, 0.0, 0.0, false, false, true)
        end
    end)
    st.manualFollowLease = nil
    if P.clearAIControls then P.clearAIControls(npc) end
    return true
end

local function pathResultIs(result, expected)
    if result == nil then return false end
    if BehaviorResult ~= nil then
        local wanted = BehaviorResult[expected]
        if wanted ~= nil and result == wanted then return true end
    end
    return tostring(result):lower():find(expected:lower(), 1, true) ~= nil
end

-- IsoPlayer companions use the player locomotion graph, not Stay With Me's
-- zombie-only FollowWalk/FollowRun BumpType animation nodes. Mirror the leader's
-- native WalkSpeed and use the engine's running state so animation and path speed
-- stay in agreement without replacing the companion's player animation set.
local function applyFollowLocomotion(npc, player, running)
    if not npc then return end
    local walkSpeed = 1.0
    pcall(function()
        if player and player.getVariableFloat then
            walkSpeed = tonumber(player:getVariableFloat("WalkSpeed", 1.0)) or 1.0
        end
    end)
    if walkSpeed ~= walkSpeed or walkSpeed < 0.30 then walkSpeed = 1.0 end
    walkSpeed = math.max(0.30, math.min(1.50, walkSpeed))
    if running then walkSpeed = math.max(1.0, walkSpeed) end

    pcall(function()
        local current = npc:getVariableFloat("WalkSpeed", 1.0)
        if current == nil or math.abs(current - walkSpeed) >= 0.05 then
            npc:setVariable("WalkSpeed", walkSpeed)
        end
    end)
    pcall(function()
        if not npc.isRunning or npc:isRunning() ~= (running == true) then
            npc:setRunning(running == true)
        end
    end)
    pcall(function()
        if npc.isSprinting and npc:isSprinting() then npc:setSprinting(false) end
    end)
end

function P.restoreFollowCollisionEscape(npc)
    if not npc then return false end
    local st = TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    local tick = st and (tonumber(st.tick or 0) or 0) or 0
    local md = nil
    pcall(function() if npc.getModData then md = npc:getModData() end end)
    if not md or md.TDDUPFollowEscapeUntilTick == nil then return false end

    local player = nil
    pcall(function() if P.getPlayerSafe then player = P.getPlayerSafe(0) end end)
    local separated = false
    if player and player ~= npc then
        pcall(function() separated = P.dist2(npc, player) >= 1.10 end)
    end
    if tick >= (tonumber(md.TDDUPFollowEscapeUntilTick) or tick) or separated then
        local restoreBlock = md.TDDUPFollowEscapeRestoreBlockMovement
        if restoreBlock == nil then restoreBlock = true end
        pcall(function() if npc.setBlockMovement then npc:setBlockMovement(restoreBlock == true) end end)
        md.TDDUPFollowEscapeUntilTick = nil
        md.TDDUPFollowEscapeRestoreBlockMovement = nil
        return true
    end
    return false
end

function P.tickFollowPathBehavior(npc, brain)
    local st = TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    if not st or not npc then return false end

    local tick = tonumber(st.tick or 0) or 0
    local md = nil
    pcall(function() if npc.getModData then md = npc:getModData() end end)

    -- TickMenu runs the tiny escape-restoration check once before every early
    -- return; do not duplicate that work in the path update hot path.
    local lease = st.followPathLease
    if not lease then return false end
    local postHoldUntil = md and tonumber(md.TDDUPTraversalPostFollowHoldUntilCoreTick or -9999) or -9999
    if md and (md.TDDUPTraversalDoorOwner == true
            or md.TDDUPTraversalAssistNativeBusy == true
            or tick <= postHoldUntil) then
        -- Traversal has already cancelled the old Follow path. Drop only our
        -- bookkeeping; never call cancel/reset on the traversal's path owner.
        st.followPathLease = nil
        st.followPathCooldownUntilTick = nil
        return false, "traversal-owner"
    end

    -- A path may also be issued by the combat tether while the companion is
    -- guarding. Compare against the order that acquired this lease rather than
    -- hard-coding "follow"; cancel only when the owning order actually changes.
    if brain and lease.order ~= nil and tostring(brain.order or "") ~= tostring(lease.order) then
        neutralizeFollowPath(npc, "follow-order-changed")
        st.followPathLease = nil
        st.followPathCooldownUntilTick = nil
        return false, "follow-order-changed"
    end

    if lease.lastUpdateTick == tick then return true, "already-updated" end

    local behavior = nil
    local okGet, value = pcall(function() return npc:getPathFindBehavior2() end)
    if okGet then behavior = value end
    if not behavior then
        st.followPathLease = nil
        st.followTargetLease = nil
        st.followPathCooldownUntilTick = tick + 6
        if brain then brain.lastAction = "follow-path-behavior-lost" end
        return false, "path-behavior-lost"
    end

    -- Stay With Me advances PathFindBehavior2 on every movement tick. TDDUP's
    -- decision/combat authority runs on a 3-tick stride, so this small owner hook
    -- keeps native movement and its animation cadence running every game tick.
    local okUpdate, result = pcall(function() return behavior:update() end)
    lease.lastUpdateTick = tick
    if not okUpdate then
        neutralizeFollowPath(npc, "follow-path-update-exception")
        st.followPathLease = nil
        st.followPathCooldownUntilTick = tick + 6
        if brain then brain.lastAction = "follow-path-update-error" end
        if P.log then P.log("Follow PathFindBehavior2:update failed: " .. tostring(result)) end
        return false, "path-update-exception"
    end

    lease.lastResult = tostring(result)
    if pathResultIs(result, "Failed") then
        neutralizeFollowPath(npc, "follow-path-failed")
        st.followPathLease = nil
        st.followTargetLease = nil
        if lease.targetIndex then
            st.followDestinationCursor = (tonumber(lease.targetIndex) or 1) % 8 + 1
        end
        st.followPathCooldownUntilTick = tick + 6
        if brain then brain.lastAction = "follow-path-failed" end
        return false, "path-failed"
    elseif pathResultIs(result, "Succeeded") then
        st.followPathLease = nil
        st.followPathCooldownUntilTick = tick + 1
        if brain then brain.lastAction = "follow-path-succeeded" end
        pcall(function() if npc.setMoving then npc:setMoving(false) end end)
        pcall(function() if npc.setVariable then npc:setVariable("bMoving", false) end end)
        pcall(function() npc:setRunning(false) end)
        pcall(function() npc:setSprinting(false) end)
        return false, "path-succeeded"
    end

    -- PathFindBehavior2 may refresh action-state variables during update().
    -- Reapply the IsoPlayer locomotion selection afterwards so the visual gait
    -- remains aligned with the leader while the route is active.
    local leader = nil
    pcall(function()
        if P.getPlayerSafe then leader = P.getPlayerSafe(0) end
    end)
    applyFollowLocomotion(npc, leader, lease.running == true)
    return true, tostring(result or "working")
end

local function issueFollowPathLease(npc, player, running, brain, refreshTicks, targetOverride)
    if not npc or not player then return false, "missing_actor" end
    local st = TDDUPCompanionCore.state
    local tick = tonumber(st.tick or 0) or 0
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    if targetOverride then
        px = tonumber(targetOverride.x) or px
        py = tonumber(targetOverride.y) or py
        pz = tonumber(targetOverride.z) or pz
    end
    local x, y = npc:getX(), npc:getY()
    local tileKey = followTileKey(npc)
    local lease = st.followPathLease

    if lease and brain and lease.order ~= nil
            and tostring(brain.order or "") ~= tostring(lease.order) then
        -- A new movement owner must not inherit or retarget Follow's old path.
        neutralizeFollowPath(npc, "follow-owner-changed-before-retarget")
        st.followPathLease = nil
        st.followPathCooldownUntilTick = nil
        lease = nil
    end

    if lease then
        lease.running = running == true
        -- Keep the original owner token immutable for the life of this lease.
        -- Updating it here used to mask Follow -> Combat/Traversal ownership changes.
        -- Progress is measured continuously in world coordinates, not by tile
        -- changes. A follower can move within one tile for many frames.
        local moved = math.sqrt((x - (tonumber(lease.lastX) or x)) ^ 2
            + (y - (tonumber(lease.lastY) or y)) ^ 2)
        if moved >= 0.06 then
            lease.lastX, lease.lastY = x, y
            lease.lastProgressTick = tick
        end

        local targetDrift = math.max(
            math.abs((tonumber(px) or 0) - (tonumber(lease.targetX) or 0)),
            math.abs((tonumber(py) or 0) - (tonumber(lease.targetY) or 0))
        )
        local targetFloorDrift = math.abs((tonumber(pz) or 0) - (tonumber(lease.targetZ) or 0))
        local age = tick - (tonumber(lease.issuedTick or tick) or tick)
        local noProgress = tick - (tonumber(lease.lastProgressTick or tick) or tick)

        -- Match Stay With Me's movement cadence: it refreshes the destination
        -- while the same PathFindBehavior2 remains active. Cancelling/resetting
        -- the behavior here makes the IsoPlayer companion stop, restart, and
        -- visibly "walk in place" between short movement bursts.
        local refresh = math.max(6, math.floor(tonumber(refreshTicks or 15) or 15))
        local retargetDue = (targetDrift >= 0.90 or targetFloorDrift > 0.01)
            and age >= math.max(12, refresh)
        local lastRetargetAttempt = tonumber(lease.lastRetargetAttemptTick or -9999) or -9999
        if retargetDue and (tick - lastRetargetAttempt) >= 8 then
            lease.lastRetargetAttemptTick = tick
            local behavior = nil
            local okGet, value = pcall(function() return npc:getPathFindBehavior2() end)
            if okGet then behavior = value end
            if behavior then
                local okRetarget, retargetResult = pcall(function()
                    return behavior:pathToLocationF(px, py, pz)
                end)
                if okRetarget and retargetResult ~= false then
                    -- Retarget in-place. Do not cancel/reset the active path,
                    -- clear bMoving, or insert a cooldown between destinations.
                    lease.targetX, lease.targetY, lease.targetZ = px, py, pz
                    lease.targetIndex = targetOverride and targetOverride.candidateIndex or lease.targetIndex
                    lease.issuedTick = tick
                    lease.lastRetargetTick = tick
                elseif P.log then
                    P.log("Follow in-place path retarget deferred: " .. tostring(retargetResult))
                end
            end
        end

        local active, updateStatus = P.tickFollowPathBehavior(npc, brain)
        if not active then return false, updateStatus or "path-terminal" end

        -- Progress watchdog measures world-space movement, not tile changes.
        -- Traversal owners are handled before reaching this function.
        if noProgress >= 90 then
            neutralizeFollowPath(npc, "follow-no-world-progress")
            st.followPathLease = nil
            st.followTargetLease = nil
            if lease.targetIndex then
                st.followDestinationCursor = (tonumber(lease.targetIndex) or 1) % 8 + 1
            end
            st.followPathCooldownUntilTick = tick + 8
            if brain then brain.lastAction = "follow-path-stuck-replan" end
            return false, "stuck-replan"
        end

        lease.lastSqKey = tileKey
        return true, "leased"
    end

    if tick < (tonumber(st.followPathCooldownUntilTick or -9999) or -9999) then
        return false, "cooldown"
    end

    local ok, status = P.tryPathToLocation(npc, px, py, pz, running, false)
    if ok then
        st.followPathLease = {
            targetX = px, targetY = py, targetZ = pz,
            issuedTick = tick,
            lastProgressTick = tick,
            lastX = x, lastY = y,
            lastSqKey = tileKey,
            running = running == true,
            order = brain and tostring(brain.order or "") or "",
            targetIndex = targetOverride and targetOverride.candidateIndex or nil,
        }
        st.followPathCooldownUntilTick = nil
        return true, "issued:" .. tostring(status or "ok")
    end
    st.followPathCooldownUntilTick = tick + 6
    return false, status or "issue_failed"
end

-- Character separation for the IsoPlayer-based companion shells.
-- Keep collision enabled: when two player bodies are already in contact, temporarily
-- steer the Follow-owned path to a nearby clear point instead of disabling collision,
-- forcing zombie bump animations, or teleporting either actor.
local function findFollowSeparationTarget(npc, player, leaderDistance, followDistance)
    if not npc or not player then return nil end

    local nx, ny, nz = nil, nil, nil
    pcall(function() nx, ny, nz = npc:getX(), npc:getY(), npc:getZ() end)
    if nx == nil or ny == nil or nz == nil then return nil end

    local cell = nil
    pcall(function()
        if npc.getCell then cell = npc:getCell() end
        if not cell and getCell then cell = getCell() end
    end)
    if not cell or not cell.getGridSquare then return nil end

    local nearest, nearestD2 = nil, 1.25 * 1.25
    local centerX, centerY = math.floor(nx), math.floor(ny)
    -- The local 3x3 moving-object scan is bounded and runs only near the leader.
    for ox = -1, 1 do
        for oy = -1, 1 do
            local sq = nil
            pcall(function() sq = cell:getGridSquare(centerX + ox, centerY + oy, math.floor(nz)) end)
            if sq and sq.getMovingObjects then
                local objects = nil
                pcall(function() objects = sq:getMovingObjects() end)
                local count = P.listSizeSafe(objects)
                for i = 0, count - 1 do
                    local other = P.listGetSafe(objects, i)
                    if other and other ~= npc then
                        local isPlayerShell = false
                        pcall(function()
                            isPlayerShell = instanceof and instanceof(other, "IsoPlayer") == true
                        end)
                        if isPlayerShell then
                            local oxp, oyp, ozp = nil, nil, nil
                            pcall(function() oxp, oyp, ozp = other:getX(), other:getY(), other:getZ() end)
                            if oxp ~= nil and oyp ~= nil and ozp ~= nil and math.abs(ozp - nz) <= 0.1 then
                                local dx, dy = nx - oxp, ny - oyp
                                local d2 = dx * dx + dy * dy
                                if d2 < nearestD2 then
                                    nearest, nearestD2 = other, d2
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if not nearest then return nil end

    local ax, ay = nil, nil
    pcall(function() ax, ay = nearest:getX(), nearest:getY() end)
    if ax == nil or ay == nil then return nil end
    local dx, dy = nx - ax, ny - ay
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.05 then
        -- Exact overlap: use the leader's lateral axis, with a stable fallback.
        local fx, fy = 0, 1
        pcall(function()
            local forward = player:getForwardDirection()
            if forward then fx, fy = forward:getX(), forward:getY() end
        end)
        dx, dy = -fy, fx
        length = math.sqrt(dx * dx + dy * dy)
        if length < 0.05 then dx, dy, length = 1, 0, 1 end
    end
    dx, dy = dx / length, dy / length

    -- Prefer the point directly away from the other body. If its square is
    -- unavailable/solid, try two small lateral alternatives; pathfinding still
    -- owns the actual route and collision remains enabled throughout.
    local candidates = {
        { dx, dy },
        { dx * 0.7071 - dy * 0.7071, dy * 0.7071 + dx * 0.7071 },
        { dx * 0.7071 + dy * 0.7071, dy * 0.7071 - dx * 0.7071 },
        { -dy, dx }, { dy, -dx }, { -dx, -dy }
    }
    for i = 1, #candidates do
        local tx = ax + candidates[i][1] * 1.55
        local ty = ay + candidates[i][2] * 1.55
        local targetSq = nil
        pcall(function() targetSq = cell:getGridSquare(math.floor(tx), math.floor(ty), math.floor(nz)) end)
        local usable = false
        if targetSq then
            pcall(function()
                -- Mirror Stay With Me's free-square gate. A non-solid square can
                -- still be occupied by a zombie, vehicle, furniture collision,
                -- or another moving object; do not send a companion into it.
                usable = targetSq:isSolid() ~= true
                    and targetSq:isSolidTrans() ~= true
                    and targetSq:isFree(false) == true
                    and (not targetSq.isVehicleIntersecting
                        or targetSq:isVehicleIntersecting() ~= true)
            end)
        end
        if usable then
            local occupied = false
            -- Reject a landing point already occupied by another player shell.
            for ox = -1, 1 do
                for oy = -1, 1 do
                    local checkSq = nil
                    pcall(function()
                        checkSq = cell:getGridSquare(math.floor(tx) + ox, math.floor(ty) + oy, math.floor(nz))
                    end)
                    if checkSq and checkSq.getMovingObjects then
                        local objects = nil
                        pcall(function() objects = checkSq:getMovingObjects() end)
                        local count = P.listSizeSafe(objects)
                        for j = 0, count - 1 do
                            local other = P.listGetSafe(objects, j)
                            if other and other ~= npc then
                                local isPlayerShell = false
                                pcall(function()
                                    isPlayerShell = instanceof and instanceof(other, "IsoPlayer") == true
                                end)
                                if isPlayerShell then
                                    local px, py, pz = nil, nil, nil
                                    pcall(function() px, py, pz = other:getX(), other:getY(), other:getZ() end)
                                    if px ~= nil and py ~= nil and pz ~= nil and math.abs(pz - nz) <= 0.1 then
                                        local ddx, ddy = tx - px, ty - py
                                        if (ddx * ddx + ddy * ddy) < (0.90 * 0.90) then occupied = true end
                                    end
                                end
                            end
                        end
                    end
                end
            end
            if not occupied then
                return { x = tx, y = ty, z = nz, reason = "body-overlap" }
            end
        end
    end
    return nil
end

-- Stable, non-overlapping Follow destination.
-- The companion must approach a free slot behind/beside the leader, never the
-- leader's occupied square. Cache the slot so small leader movement does not
-- trigger a new path every authority tick.
local function followDestinationSquareSafe(cell, x, y, z, player, npc)
    if not cell or not cell.getGridSquare then return false end
    local sq = nil
    pcall(function() sq = cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z)) end)
    if not sq then return false end

    local safe = false
    pcall(function()
        safe = sq:isSolid() ~= true
            and sq:isSolidTrans() ~= true
            and sq:isFree(false) == true
            and (not sq.isVehicleIntersecting or sq:isVehicleIntersecting() ~= true)
    end)
    if not safe then return false end

    local px, py = nil, nil
    pcall(function() px, py = player:getX(), player:getY() end)
    if px == nil or py == nil then return false end
    local dx, dy = (sq:getX() + 0.5) - px, (sq:getY() + 0.5) - py
    if (dx * dx + dy * dy) < (1.45 * 1.45) then return false end

    -- A free square can still be occupied by another player-shell companion.
    local objects = nil
    pcall(function() objects = sq:getMovingObjects() end)
    local count = P.listSizeSafe(objects)
    for i = 0, count - 1 do
        local other = P.listGetSafe(objects, i)
        if other and other ~= npc then
            local isPlayerShell = false
            pcall(function() isPlayerShell = instanceof and instanceof(other, "IsoPlayer") == true end)
            if isPlayerShell then
                local ox, oy, oz = nil, nil, nil
                pcall(function() ox, oy, oz = other:getX(), other:getY(), other:getZ() end)
                if ox ~= nil and oy ~= nil and oz ~= nil and math.abs(oz - z) <= 0.1 then
                    local ddx, ddy = (sq:getX() + 0.5) - ox, (sq:getY() + 0.5) - oy
                    if (ddx * ddx + ddy * ddy) < (1.20 * 1.20) then return false end
                end
            end
        end
    end
    return true, sq
end

-- Low-cost leader motion history inspired by Stay With Me's trail/velocity model.
-- Sampled only on the existing Follow authority pass, not from the per-game-tick
-- PathFindBehavior2 update hook. The fixed-size trail is bounded to eight points.
local function sampleFollowLeaderMotion(st, player, tick)
    if not st or not player then return nil end
    local px, py, pz = nil, nil, nil
    pcall(function() px, py, pz = player:getX(), player:getY(), player:getZ() end)
    if px == nil or py == nil or pz == nil then return st.followMotion end

    local motion = st.followMotion
    if not motion or motion.z == nil or math.abs((tonumber(motion.z) or pz) - pz) > 0.1 then
        motion = {
            x = px, y = py, z = pz, tick = tick,
            vx = 0, vy = 0, speed = 0,
            trail = {}, trailCount = 0, lastTrailX = px, lastTrailY = py,
        }
        st.followMotion = motion
        return motion
    end

    local elapsed = math.max(1, tick - (tonumber(motion.tick or tick) or tick))
    local dx, dy = px - motion.x, py - motion.y
    local moved2 = dx * dx + dy * dy
    -- A large discontinuity is a teleport/transition, not walking velocity.
    if moved2 > (3.5 * 3.5) then
        motion.vx, motion.vy, motion.speed = 0, 0, 0
        motion.trail = {}
        motion.trailCount = 0
        motion.lastTrailX, motion.lastTrailY = px, py
    else
        local ivx, ivy = dx / elapsed, dy / elapsed
        motion.vx = (tonumber(motion.vx) or 0) * 0.58 + ivx * 0.42
        motion.vy = (tonumber(motion.vy) or 0) * 0.58 + ivy * 0.42
        motion.speed = math.sqrt(motion.vx * motion.vx + motion.vy * motion.vy)

        local tx, ty = px - (tonumber(motion.lastTrailX) or px), py - (tonumber(motion.lastTrailY) or py)
        if (tx * tx + ty * ty) >= (0.55 * 0.55) then
            local trail = motion.trail or {}
            trail[#trail + 1] = { x = px, y = py, z = pz }
            if #trail > 8 then table.remove(trail, 1) end
            motion.trail = trail
            motion.trailCount = #trail
            motion.lastTrailX, motion.lastTrailY = px, py
        end
    end

    motion.x, motion.y, motion.z, motion.tick = px, py, pz, tick
    return motion
end

local function findFollowDestination(npc, player, tick)
    if not npc or not player then return nil end
    local st = TDDUPCompanionCore.state
    local px, py, pz = nil, nil, nil
    local nx, ny = nil, nil
    pcall(function() px, py, pz = player:getX(), player:getY(), player:getZ() end)
    pcall(function() nx, ny = npc:getX(), npc:getY() end)
    if px == nil or py == nil or pz == nil or nx == nil or ny == nil then return nil end

    local cell = nil
    pcall(function()
        if npc.getCell then cell = npc:getCell() end
        if not cell and getCell then cell = getCell() end
    end)
    if not cell or not cell.getGridSquare then return nil end

    local cached = st.followTargetLease
    if cached and cached.npc == npc and math.abs((tonumber(cached.z) or pz) - pz) <= 0.01 then
        local movedX = px - (tonumber(cached.playerX) or px)
        local movedY = py - (tonumber(cached.playerY) or py)
        local leaderDrift2 = movedX * movedX + movedY * movedY
        local age = tick - (tonumber(cached.createdTick) or tick)
        local reached = false
        local ddx, ddy = nx - (tonumber(cached.x) or nx), ny - (tonumber(cached.y) or ny)
        reached = (ddx * ddx + ddy * ddy) <= (0.55 * 0.55)
        if (not reached or st.followPathLease ~= nil)
                and leaderDrift2 < (0.90 * 0.90) and age < 45 then
            return cached
        end
    end

    -- Prefer measured movement direction over facing direction: strafing and
    -- turning while walking should not make the companion orbit or cut in front.
    -- When the leader is idle, retain the companion's current side.
    local motion = st.followMotion
    local dx, dy = nx - px, ny - py
    local length = math.sqrt(dx * dx + dy * dy)
    local leaderMoving = motion ~= nil and (tonumber(motion.speed) or 0) >= 0.012
    if leaderMoving then
        dx, dy = -(tonumber(motion.vx) or 0), -(tonumber(motion.vy) or 0)
        length = math.sqrt(dx * dx + dy * dy)
    else
        local isMoving = false
        pcall(function()
            if player.isMoving then isMoving = player:isMoving() == true end
            if player.isRunning and player:isRunning() then isMoving = true end
            if player.isSprinting and player:isSprinting() then isMoving = true end
        end)
        if isMoving then
            pcall(function()
                local forward = player:getForwardDirection()
                if forward then
                    dx, dy = -forward:getX(), -forward:getY()
                    length = math.sqrt(dx * dx + dy * dy)
                end
            end)
        end
    end
    if length < 0.05 then dx, dy, length = 0, 1, 1 end
    dx, dy = dx / length, dy / length

    -- Stay With Me keeps a close side/back formation. TDDUP uses a slightly
    -- wider safe radius for IsoPlayer shells, expanding smoothly with measured
    -- leader speed so a runner does not clip the companion's collision capsule.
    local leaderRunning, leaderSprinting = false, false
    pcall(function()
        leaderRunning = player:isRunning() == true
        leaderSprinting = player:isSprinting() == true
    end)
    local measuredSpeed = motion and (tonumber(motion.speed) or 0) or 0
    local radius = 1.78 + math.min(0.38, measuredSpeed * 2.0)
    if leaderRunning then radius = math.max(radius, 1.98) end
    if leaderSprinting then radius = math.max(radius, 2.12) end

    local directions = {
        { dx, dy },
        { dx * 0.7071 - dy * 0.7071, dy * 0.7071 + dx * 0.7071 },
        { dx * 0.7071 + dy * 0.7071, dy * 0.7071 - dx * 0.7071 },
        { -dy, dx }, { dy, -dx }, { -dx * 0.7071 - dy * 0.7071, -dy * 0.7071 + dx * 0.7071 },
        { -dx * 0.7071 + dy * 0.7071, -dy * 0.7071 - dx * 0.7071 }, { -dx, -dy }
    }
    local startIndex = math.floor(tonumber(st.followDestinationCursor or 1) or 1)
    if startIndex < 1 or startIndex > #directions then startIndex = 1 end

    -- Score a bounded eight-slot ring rather than taking the first free square.
    -- Behind/diagonal slots win; front slots are last-resort only. A tiny
    -- deterministic cursor bias rotates retries without causing per-tick churn.
    local best, bestCost = nil, nil
    for offset = 0, #directions - 1 do
        local i = ((startIndex + offset - 1) % #directions) + 1
        local vx, vy = directions[i][1], directions[i][2]
        local tx = px + vx * radius
        local ty = py + vy * radius
        local safe, sq = followDestinationSquareSafe(cell, tx, ty, pz, player, npc)
        if safe and sq then
            local gx, gy = sq:getX() + 0.5, sq:getY() + 0.5
            local toNpcX, toNpcY = gx - nx, gy - ny
            local toNpc = math.sqrt(toNpcX * toNpcX + toNpcY * toNpcY)
            local alignment = math.max(-1, math.min(1, vx * dx + vy * dy))
            local cost = (1.0 - alignment) * 2.0 + toNpc * 0.10 + offset * 0.0005
            if bestCost == nil or cost < bestCost then
                bestCost = cost
                best = {
                    npc = npc, x = gx, y = gy, z = pz,
                    playerX = px, playerY = py, createdTick = tick,
                    candidateIndex = i, reason = "motion-aware-follow-slot",
                    leaderSpeed = measuredSpeed,
                }
            end
        end
    end
    if best then
        st.followDestinationCursor = best.candidateIndex
        st.followTargetLease = best
        return best
    end

    -- If the formation ring is blocked (for example in a narrow corridor),
    -- use a recent, already-walked trail point as a bounded waypoint fallback.
    -- This is still a normal safe PathFindBehavior2 goal, not a teleport.
    local trail = motion and motion.trail or nil
    if trail then
        for i = #trail, 1, -1 do
            local point = trail[i]
            if point and math.abs((tonumber(point.z) or pz) - pz) <= 0.1 then
                local ddx, ddy = point.x - px, point.y - py
                if (ddx * ddx + ddy * ddy) >= (1.55 * 1.55) then
                    local safe, sq = followDestinationSquareSafe(cell, point.x, point.y, pz, player, npc)
                    if safe and sq then
                        local destination = {
                            npc = npc, x = sq:getX() + 0.5, y = sq:getY() + 0.5, z = pz,
                            playerX = px, playerY = py, createdTick = tick,
                            candidateIndex = st.followDestinationCursor or 1,
                            reason = "recent-player-trail",
                            leaderSpeed = measuredSpeed,
                        }
                        st.followTargetLease = destination
                        return destination
                    end
                end
            end
        end
    end

    -- No safe goal: do not path into the leader's occupied tile. Retry later.
    return nil
end

function P.followPlayer(npc, brain, player)
    -- A bad companion reference must never turn Follow into self-control.
    if not npc or not player or npc == player then
        if brain then brain.lastAction = "follow-invalid-or-self-actor" end
        return
    end

    -- Follow distance must include floor separation. XY-only distance makes a
    -- companion directly above/below the leader look already close and stops pathing.
    local d = P.dist2(npc, player)
    local nz,pz
    pcall(function() nz=npc:getZ() end)
    pcall(function() pz=player:getZ() end)
    if nz ~= nil and pz ~= nil then
        local dz=math.abs(nz-pz)
        if dz > 0 then d=math.sqrt(d*d + (dz*3.0)*(dz*3.0)) end
    end

    -- Traversal owns the actor through the complete native door/fence/window
    -- state, then gives Follow a short neutral handoff window. Yield to both the
    -- explicit door owner and generic native-busy marker so Follow cannot acquire
    -- a new PathFindBehavior2 lease during the traversal handoff.
    local traversalMD = npc and npc.getModData and npc:getModData() or nil
    if traversalMD and (traversalMD.TDDUPTraversalDoorOwner == true
            or traversalMD.TDDUPTraversalAssistNativeBusy == true) then
        releaseManualFollowLease(npc, "traversal-owner")
        -- Traversal has already stopped/cancelled the previous Follow route.
        -- Drop only Follow's lease metadata; never cancel the traversal's new
        -- PathFindBehavior2 task while its ownership marker is active.
        P.resetFollowPathLease(npc, "traversal-owner", false)
        if brain then brain.lastAction = "traversal-owner" end
        return
    end

    local coreTick = tonumber(TDDUPCompanionCore.state.tick or 0) or 0
    local followMotion = sampleFollowLeaderMotion(TDDUPCompanionCore.state, player, coreTick)
    local postHoldUntil = traversalMD and tonumber(traversalMD.TDDUPTraversalPostFollowHoldUntilCoreTick or -9999) or -9999
    if postHoldUntil and coreTick <= postHoldUntil then
        releaseManualFollowLease(npc, "post-traversal-neutral-handoff")
        P.resetFollowPathLease(npc, "post-traversal-neutral-handoff", false)
        if P.clearAIControls then P.clearAIControls(npc) end
        pcall(function() if npc.setRunning then npc:setRunning(false) end end)
        pcall(function() if npc.setSprinting then npc:setSprinting(false) end end)
        if brain then brain.lastAction = "post-traversal-neutral-handoff" end
        return
    elseif traversalMD and traversalMD.TDDUPTraversalPostFollowHoldUntilCoreTick ~= nil then
        traversalMD.TDDUPTraversalPostFollowHoldUntilCoreTick = nil
        traversalMD.TDDUPTraversalPostHandoffKind = nil
        P.resetFollowPathLease(npc, "post-traversal-handoff-complete", false)
    end

    -- Mirror the leader's native sneaking stance here. Running and WalkSpeed
    -- are applied below after the follow distance selects the locomotion mode;
    -- keep those player-shell variables synchronized with the active path owner.
    local playerSneaking = false
    if player and player.isSneaking then
        pcall(function() playerSneaking = player:isSneaking() == true end)
    end
    if npc and npc.setSneaking then
        local npcSneaking = nil
        if npc.isSneaking then
            pcall(function() npcSneaking = npc:isSneaking() == true end)
        end
        if npcSneaking == nil or npcSneaking ~= playerSneaking then
            pcall(function() npc:setSneaking(playerSneaking) end)
        end
    end

    -- v28dd: follow-distance profiles were removed from the public UI because the
    -- movement source/authority owns the practical spacing. Use the core/source
    -- defaults only, and do not expose placebo per-spouse distance settings.
    local followDistance = tonumber(TDDUPCompanionCore.DEFAULTS.followDistance or 2.70) or 2.70
    local followStopDistance = 2.20
    local followStartDistance = 3.00
    local followRunDistance = tonumber(TDDUPCompanionCore.DEFAULTS.followRunDistance or 3.40) or 3.40
    local followPathOnlyDistance = tonumber(TDDUPCompanionCore.DEFAULTS.followPathOnlyDistance or 6.00) or 6.00
    local teleportDistance = tonumber(TDDUPCompanionCore.DEFAULTS.teleportDistance or 35.0) or 35.0
    local followRefreshTicks = tonumber(TDDUPCompanionCore.DEFAULTS.pathRefreshTicks or 16) or 16
    local separationTarget = findFollowSeparationTarget(npc, player, d, followDistance)

    -- If the two IsoPlayer shells are already deeply interpenetrating, briefly
    -- release only the companion's block-movement response so the player can
    -- move away and the companion can take its reserved escape path. Restore the
    -- prior flag from the per-NPC ModData on the normal every-game-tick hook.
    local escapeRetryAfter = traversalMD
        and tonumber(traversalMD.TDDUPFollowEscapeRetryAfterTick or -9999) or -9999
    if d <= 0.75 and traversalMD
            and traversalMD.TDDUPFollowEscapeUntilTick == nil
            and coreTick >= escapeRetryAfter then
        local readOK, previousBlock = pcall(function()
            if npc.isBlockMovement then return npc:isBlockMovement() end
            return nil
        end)
        local released = false
        if readOK and previousBlock == true then
            pcall(function()
                if npc.setBlockMovement then
                    npc:setBlockMovement(false)
                    released = true
                end
            end)
        end
        if released then
            traversalMD.TDDUPFollowEscapeRestoreBlockMovement = true
            traversalMD.TDDUPFollowEscapeUntilTick = coreTick + 8
            traversalMD.TDDUPFollowEscapeRetryAfterTick = coreTick + 30
            if P.log then P.log("Follow overlap escape: temporary companion-only block-movement release") end
        end
    end

    if separationTarget then
        -- Treat the temporary separation route as active even inside the normal
        -- follow-distance band; it is released automatically once bodies separate.
        d = math.max(d, followDistance + 0.01)
    end
    local followPathOnlyRefreshTicks = followRefreshTicks
    local movingTightBuffer = 0.35
    local sprintTightBuffer = 0.25
    if d > teleportDistance then
        local st = TDDUPCompanionCore.state
        local tick = tonumber(st.tick or 0) or 0
        local retryAt = tonumber(st.followEmergencyTeleportRetryAt or -9999) or -9999
        if tick >= retryAt then
            local moved, reason = emergencyTeleportNearPlayer(npc, player)
            -- Never hammer relocation/render repair every frame. If no safe
            -- separated square exists, keep the normal pathfinder alive instead.
            st.followEmergencyTeleportRetryAt = tick + (moved and 300 or 120)
            if not moved and P.log then
                P.log("Follow emergency relocation deferred: " .. tostring(reason))
            end
            if moved then return end
        end
    end

    local hasFollowPath = TDDUPCompanionCore.state.followPathLease ~= nil
    if not separationTarget and (d <= followStopDistance
            or (d <= followStartDistance and not hasFollowPath)) then
        -- Hysteresis prevents the controller from alternating between start and
        -- stop when distance fluctuates around one threshold.
        if hasFollowPath then
            P.resetFollowPathLease(npc, "follow-band-reached", true)
        else
            releaseManualFollowLease(npc, "follow-band-reached")
            P.clearAIControls(npc)
        end
        TDDUPCompanionCore.state.followTargetLease = nil
        applyFollowLocomotion(npc, player, false)
        return
    end

    local playerRunning = false
    local playerSprinting = false
    pcall(function() if player and player.isRunning then playerRunning = player:isRunning() == true end end)
    pcall(function() if player and player.isSprinting then playerSprinting = player:isSprinting() == true end end)

    -- Keep the player-shell locomotion graph in sync with the route. Stay With
    -- Me's FollowWalk/FollowRun BumpType assets are zombie animation nodes and
    -- must not be forced onto TDDUP's IsoPlayer companion shell.
    local measuredLeaderSpeed = followMotion and (tonumber(followMotion.speed) or 0) or 0
    local leaderMovingFast = measuredLeaderSpeed >= 0.065
    local running = not separationTarget and (not playerSneaking) and (d > followRunDistance
        or ((playerRunning or leaderMovingFast) and d > (followDistance + movingTightBuffer))
        or (playerSprinting and d > (followDistance + sprintTightBuffer)))
    local pathOnly = not separationTarget and d > followPathOnlyDistance

    local targetSq = player:getSquare()
    if not targetSq then
        if TDDUPCompanionCore.state.followPathLease then
            P.resetFollowPathLease(npc, "follow-player-square-unavailable", true)
        else
            releaseManualFollowLease(npc, "follow-player-square-unavailable")
        end
        applyFollowLocomotion(npc, player, false)
        return
    end

    local refresh = math.max(6, math.floor(followRefreshTicks))
    if pathOnly then refresh = math.max(6, math.floor(followPathOnlyRefreshTicks)) end

    releaseManualFollowLease(npc, "native-path-owner")
    applyFollowLocomotion(npc, player, running)

    -- Follow owns one PathFindBehavior2 instance and advances it once per core
    -- tick, matching Stay With Me's BridgeMove.goToward update/result lifecycle.
    local pathTarget = separationTarget or findFollowDestination(npc, player, coreTick)
    if not pathTarget then
        -- No safe, unoccupied destination was found. Keep the leader completely
        -- independent and do not fall back to the leader's own occupied square.
        if not TDDUPCompanionCore.state.followPathLease then
            releaseManualFollowLease(npc, "no-safe-follow-destination")
            applyFollowLocomotion(npc, player, false)
        end
        if brain then brain.lastAction = "follow-no-safe-destination" end
        return
    end
    local ok, leaseStatus = issueFollowPathLease(npc, player, running, brain, refresh, pathTarget)
    if not ok then
        -- A rejected/failed path must not leave the companion in a running pose
        -- during the retry cooldown.
        applyFollowLocomotion(npc, player, false)
        pcall(function() if npc.setMoving then npc:setMoving(false) end end)
        pcall(function() if npc.setVariable then npc:setVariable("bMoving", false) end end)
    end
    if brain then
        brain.pathConfirmed = brain.pathConfirmed or ok
        brain.lastAction = pathOnly and "path-follow-far-gap"
            or ("path-follow-" .. tostring(leaseStatus or "pending"))
    end

    if (TDDUPCompanionCore.state.tick - (TDDUPCompanionCore.state.lastFollowManualLogTick or -9999)) >= 90 then
        TDDUPCompanionCore.state.lastFollowManualLogTick = TDDUPCompanionCore.state.tick
        local nx, ny, nz, px, py, pz = nil, nil, nil, nil, nil, nil
        pcall(function() nx, ny, nz = npc:getX(), npc:getY(), npc:getZ() end)
        pcall(function() px, py, pz = player:getX(), player:getY(), player:getZ() end)
        local activeLease = TDDUPCompanionCore.state.followPathLease
        local goal = TDDUPCompanionCore.state.followTargetLease
        local noProgress = activeLease
            and (coreTick - (tonumber(activeLease.lastProgressTick or coreTick) or coreTick)) or -1
        P.log("Follow catchup: d=" .. string.format("%.2f", d)
            .. " running=" .. tostring(running)
            .. " pathOnly=" .. tostring(pathOnly)
            .. " followStop=" .. string.format("%.2f", followStopDistance)
            .. " followStart=" .. string.format("%.2f", followStartDistance)
            .. " refresh=" .. tostring(refresh)
            .. " playerRunning=" .. tostring(playerRunning)
            .. " playerSprinting=" .. tostring(playerSprinting)
            .. " path=" .. tostring(ok)
            .. " lease=" .. tostring(leaseStatus or "none")
            .. " npc=" .. tostring(nx) .. "," .. tostring(ny) .. "," .. tostring(nz)
            .. " player=" .. tostring(px) .. "," .. tostring(py) .. "," .. tostring(pz)
            .. " goal=" .. tostring(goal and goal.x) .. "," .. tostring(goal and goal.y) .. "," .. tostring(goal and goal.z)
            .. " pathResult=" .. tostring(activeLease and activeLease.lastResult or "none")
            .. " noProgress=" .. tostring(noProgress)
            .. " owner=" .. tostring(activeLease and activeLease.order or "none")
            .. " escapeUntil=" .. tostring(traversalMD and traversalMD.TDDUPFollowEscapeUntilTick or "none"))
    end
end


function P.getWeapon(npc)
    local weapon = nil
    pcall(function() weapon = npc:getPrimaryHandItem() end)
    if weapon and TDDUPCompanionCore.state.firearmSystemsEnabled ~= true
            and P.isRangedWeapon and P.isRangedWeapon(weapon) then
        local melee = nil
        if P.findBestInventoryWeapon then
            melee = P.findBestInventoryWeapon(npc, "melee")
        end
        if melee and P.equipItemObject then
            local equipped = P.equipItemObject(npc, melee, "v28hs-maintenance-only-prefer-melee")
            if equipped then weapon = equipped else weapon = nil end
        else
            weapon = nil
        end
    end
    if not weapon then
        weapon = P.equipCoreWeapon(npc)
    else
        TDDUPCompanionCore.state.weapon = weapon
    end
    return weapon
end

function P.finalizeZombieDeath(npc, zombie, weapon)
    if not zombie then return false end

    -- This is deliberately separated from normal Hit() testing because earlier B42 testing showed
    -- simulated damage can kill while leaving odd frozen/falling visuals in some cases.
    pcall(function() zombie:setAttackedBy(npc) end)
    pcall(function() zombie:setHealth(0.0) end)
    pcall(function() zombie:setReanimate(false) end)
    pcall(function() zombie:setReanimateTimer(0.0) end)
    pcall(function() zombie:setFakeDead(false) end)
    pcall(function() zombie:setForceFakeDead(false) end)
    pcall(function() zombie:setBecomeCrawler(false) end)
    pcall(function() zombie:setCrawler(false) end)
    pcall(function() zombie:setFallOnFront(false) end)
    pcall(function() zombie:setKnockedDown(true) end)
    pcall(function() zombie:setOnFloor(true) end)
    pcall(function() zombie:setHitReaction("HitReaction") end)

    local okKill = pcall(function() zombie:Kill(npc) end)
    local okDeath = false
    if weapon then
        okDeath = pcall(function() zombie:DoDeath(weapon, npc, true) end)
    else
        okDeath = pcall(function() zombie:DoDeath(nil, npc, true) end)
    end

    P.once("finalize_death_called", "Finalize death path called. Kill=" .. tostring(okKill) .. " DoDeath=" .. tostring(okDeath))
    return okKill or okDeath
end

function P.directDamageZombie(npc, zombie, amount, weapon, finalize)
    -- CompanionCore050: direct zombie damage is removed. Vanilla combat via Java-set
    -- AIComponent input is the only allowed damage path.
    return false
end


function P.simulateHit(npc, zombie, weapon)
    -- CompanionCore050: scripted/simulated zombie damage is intentionally removed.
    -- AIComponent/engine-owned combat is the only allowed combat path.
    P.once("scripted_damage_removed", "CompanionCore050: scripted combat damage is disabled; no manual attack/damage fallback.")
    return false
end


function P.resetFirearmAimGate(reason)
    TDDUPCompanionCore.state.firearmAimGate = nil
    TDDUPCompanionCore.state.lastFirearmAimGateReason = tostring(reason or "reset")
end

function P.stopCharacterForFirearmAim(npc, zombie, weapon)
    -- 06b Java combat bridge: retained only so older call sites remain safe.
    -- It no longer forces faceThisObject(), setIsAiming(), attack target squares, or weapon vars.
    -- Vanilla/AIComponent combat must decide if a firearm can aim/fire.
    if not npc then return end
    P.clearAIControls(npc)
    pcall(function() npc:setRunning(false) end)
    pcall(function() npc:setSprinting(false) end)
    pcall(function() npc:setJustMoved(false) end)
end

function P.updateFirearmAimGate(npc, brain, zombie, weapon, zd)
    -- 06b: no Lua artificial stop/face/aim-hold gate.  Those pose variables caused
    -- pistol-whip animations with firearm shot sounds.  We only report intent.
    if TDDUPCompanionCore.state.firearmSystemsEnabled ~= true then
        return true
    end
    if brain and P.isRangedWeapon(weapon) then
        brain.lastAction = "firearm-vanilla-engine"
        brain.relaxStatus = "firearm-vanilla-engine"
    end
    return true
end

function P.firearmPendingHitStillLegal(npc, zombie, ph)
    if not ph or ph.ranged ~= true then return true end
    if TDDUPCompanionCore.state.firearmStrictAimGate == false then return true end
    if not npc or not zombie then return false end

    local tick = TDDUPCompanionCore.state.tick or 0
    if ph.authorizedUntilTick and tick > ph.authorizedUntilTick then
        return false
    end

    local x, y = nil, nil
    pcall(function() x, y = npc:getX(), npc:getY() end)
    if x and y and ph.shotX and ph.shotY then
        local tolerance = tonumber(TDDUPCompanionCore.state.firearmShotMoveTolerance or TDDUPCompanionCore.DEFAULTS.firearmShotMoveTolerance or 0.055) or 0.055
        local dx = x - ph.shotX
        local dy = y - ph.shotY
        if ((dx * dx) + (dy * dy)) > (tolerance * tolerance) then
            return false
        end
    end

    local rangePad = tonumber(TDDUPCompanionCore.state.firearmShotCancelRangePad or TDDUPCompanionCore.DEFAULTS.firearmShotCancelRangePad or 0.35) or 0.35
    local okDist = true
    pcall(function()
        local d = P.dist2(npc, zombie)
        if d > (P.weaponAttackRange(ph.weapon) + rangePad) then okDist = false end
    end)
    if not okDist then return false end

    return true
end


function P.holdAttackState(npc, zombie, weapon)
    -- CompanionCore050: combat attack-state ownership moved to consolidated TDDUPBridge.jar.
    -- This function remains only so older cleanup paths can call it safely.
    if not npc then return end
    if type(TDDUPCompanionCombatClear) == "function" then
        pcall(TDDUPCompanionCombatClear, npc)
    end
end


function P.clearHeldAttackState(npc)
    if not npc then return end
    pcall(function() npc:setVariable("TDDUP_Attacking", false) end)
    pcall(function() npc:setVariable("TDDUP_FirearmAttack", false) end)
    pcall(function() npc:setVariable("TDDUP_JavaCombat", false) end)
    pcall(function() npc:setInitiateAttack(false) end)
    pcall(function() npc:setAttackStarted(false) end)
    pcall(function() npc:setDoGrapple(false) end)
    P.javaCombatClear(npc)

    -- CompanionCore050: commit-state Java test. Do not drop/re-enable NPC mode
    -- from Lua and do not force any attack path.
    TDDUPCompanionCore.state.attackTemporarilyDroppedNPC = false
end


function P.characterBoolVarSafe(character, key)
    local v = false
    pcall(function()
        if character and character.getVariableBoolean then
            v = character:getVariableBoolean(key) == true
        end
    end)
    return v == true
end

function P.isJavaCombatTaskActive(npc)
    if not npc then return false end
    return P.characterBoolVarSafe(npc, "TDDUP_MeleeTask")
        or P.characterBoolVarSafe(npc, "TDDUP_JavaCombat")
        or P.characterBoolVarSafe(npc, "bAttacking")
end

function P.playerMovingFastSafe(player)
    local fast = false
    pcall(function() if player and player.isRunning then fast = fast or player:isRunning() == true end end)
    pcall(function() if player and player.isSprinting then fast = fast or player:isSprinting() == true end end)
    return fast == true
end

function P.shouldBreakCombatForTether(npc, player, distanceToPlayer)
    if not player then return false end
    local d = tonumber(distanceToPlayer or 0) or 0
    local hard = tonumber(TDDUPCompanionCore.state.combatHardBreakTetherDistance or TDDUPCompanionCore.DEFAULTS.combatHardBreakTetherDistance or 7.50) or 7.50
    local fastBreak = tonumber(TDDUPCompanionCore.state.combatBreakTetherWhenPlayerRuns or TDDUPCompanionCore.DEFAULTS.combatBreakTetherWhenPlayerRuns or 5.75) or 5.75
    if d > hard then return true, "hard" end
    if P.playerMovingFastSafe(player) and d > fastBreak then return true, "player-fast" end
    return false, "combat-grace"
end

function P.shouldApplyPreCombatFollowTether(npc, player, distanceToPlayer)
    if not player then return false, "no-player" end
    local d = tonumber(distanceToPlayer or 0) or 0
    local tetherMax = tonumber(TDDUPCompanionCore.state.combatTetherMaxDistance or TDDUPCompanionCore.DEFAULTS.combatTetherMaxDistance or 5.25) or 5.25
    if d <= tetherMax then return false, "inside-soft" end
    if P.isJavaCombatTaskActive(npc) then
        local grace = tonumber(TDDUPCompanionCore.state.combatTaskTetherGraceDistance or TDDUPCompanionCore.DEFAULTS.combatTaskTetherGraceDistance or 6.25) or 6.25
        if d <= grace then return false, "active-task-grace" end
    end
    return P.shouldBreakCombatForTether(npc, player, d)
end



function P.attackZombie(npc, brain, zombie, zd)
    if not zombie then return end

    local perf = rawget(_G, "WolfBondPerf")

    -- R14P7 stale-target firewall.  If Java is still holding a melee task after the
    -- zombie died/invalidated, clear the bridge task before any new attack handoff.
    if not P.zombieIsValid(zombie) then
        TDDUPCompanionCore.state.pendingHit = nil
        TDDUPCompanionCore.state.supportTargetZombieRef = nil
        TDDUPCompanionCore.state.lastTargetZombieRef = nil
        TDDUPCompanionCore.state.lastTargetId = nil
        if brain then
            brain.targetZombie = nil
            brain.attackConfirmed = false
            brain.lastAction = "combat-invalid-target-cleared"
        end
        if P.clearHeldAttackState then
            pcall(function() P.clearHeldAttackState(npc) end)
        end
        if perf and perf.Count then perf.Count("combat.invalidTargetCleared", 1) end
        return
    end

    -- R14P7 direct structural firewall.  Reachability around a door/corner is not
    -- permission to swing through it.  This guard sits immediately before Java melee
    -- ownership and therefore also cancels a previously latched task if the barrier
    -- closes while combat is active.
    if P.supportDirectAttackClear and P.supportDirectAttackClear(npc, zombie) ~= true then
        TDDUPCompanionCore.state.pendingHit = nil
        TDDUPCompanionCore.state.supportTargetZombieRef = nil
        TDDUPCompanionCore.state.lastTargetZombieRef = nil
        TDDUPCompanionCore.state.lastTargetId = nil
        if brain then
            brain.targetZombie = nil
            brain.attackConfirmed = false
            brain.lastAction = "combat-structural-block"
        end
        if P.clearHeldAttackState then
            pcall(function() P.clearHeldAttackState(npc) end)
        end
        if perf and perf.Count then perf.Count("combat.structuralBlock", 1) end

        local tick = tonumber(TDDUPCompanionCore.state.tick or 0) or 0
        local last = tonumber(TDDUPCompanionCore.state.structuralBlockLogTick or -99999) or -99999
        if (tick - last) >= 120 then
            TDDUPCompanionCore.state.structuralBlockLogTick = tick
            P.log("R14P7 combat blocked structurally separated zombie before Java melee"
                .. " d=" .. tostring(zd))
        end
        return
    end

    if P.shouldSuppressCombat and P.shouldSuppressCombat(npc, brain) then
        TDDUPCompanionCore.state.pendingHit = nil
        P.clearHeldAttackState(npc)
        if brain then brain.lastAction = "combat-suppressed" end
        return
    end

    local weapon = P.getWeapon(npc)
    local player = brain and (brain.targetPlayer or P.getPlayerSafe(0)) or P.getPlayerSafe(0)
    -- v28en: no old TDDUP firearm authority melee suppression. Firearm ownership is externalized to NPCFW.

    -- Marriage tether before combat. 10c gives active melee a grace band so
    -- Follow/tether steering cannot fight Java combat pursuit every other tick.
    local playerDistance = player and P.dist2(npc, player) or 0
    local breakForTether, tetherReason = P.shouldApplyPreCombatFollowTether(npc, player, playerDistance)
    if breakForTether then
        P.clearHeldAttackState(npc)
        P.resetFirearmAimGate("player-tether-" .. tostring(tetherReason))
        P.followPlayer(npc, brain, player)
        if brain then brain.lastAction = "combat-yield-tether-" .. tostring(tetherReason) end
        return
    end

    local bridgeOK, bridgeVersion, bridgeStatus = P.javaBridgeReady()
    if not bridgeOK then
        P.clearHeldAttackState(npc)
        if brain then
            brain.attackConfirmed = false
            brain.lastAction = "10c-java-bridge-missing"
            brain.relaxStatus = "java-bridge-required"
        end
        local t = tonumber(TDDUPCompanionCore.state.tick or 0) or 0
        if t < 30 or (t % 300) == 0 then
            P.log("CompanionCore050 requires the consolidated TDDUPBridge.jar. Combat disabled under stale bridge. status=" .. tostring(bridgeStatus or "unknown"))
        end
        if player then
            P.followPlayer(npc, brain, player)
        end
        return
    end

    local ranged = false
    pcall(function()
        if weapon and weapon.isRanged and weapon:isRanged() then ranged = true end
    end)
    pcall(function()
        if weapon and weapon.isAimedFirearm and weapon:isAimedFirearm() then ranged = true end
    end)

    if TDDUPCompanionCore.state.firearmSystemsEnabled ~= true then ranged = false end
    local scanOnlyMax = ranged and (TDDUPCompanionCore.DEFAULTS.firearmAttackRange or 18.0) or (TDDUPCompanionCore.DEFAULTS.meleeThreatRadius or 5.0)
    if zd and zd > scanOnlyMax then
        P.clearHeldAttackState(npc)
        if brain then brain.lastAction = "target-outside-engage" end
        return
    end

    -- 10g: run melee through the companion-path Java cadence/tether bridge.
    -- Lua still does not call AttemptAttack, attackHook, zombie:Hit, or manual shot sounds.
    local ok, status = P.javaCombatTick(npc, brain, zombie, weapon, zd)
    if brain then
        brain.attackConfirmed = ok == true
        brain.lastAction = status or "10c-java-combat"
        brain.relaxStatus = status or "10c-java-combat"
    end

    if ok and status then
        local ss0 = tostring(status)
        if ss0:find("melee-ground-skip", 1, true)
            or ss0:find("melee-ground-abandon", 1, true)
            or ss0:find("melee-ground-backoff", 1, true)
            or (ss0:find("melee-companionTask-finish", 1, true)
                and ss0:find("ground=true", 1, true)
                and (ss0:find("failedGround=2", 1, true) or ss0:find("failedGround=3", 1, true) or ss0:find("failedGround=4", 1, true))) then
            P.suppressGroundTarget10c(zombie, ss0, TDDUPCompanionCore.DEFAULTS.groundFailedIgnoreTicks or 900)
            brain.targetZombie = nil
            TDDUPCompanionCore.state.lastTargetId = nil
            P.clearHeldAttackState(npc)
            local p = brain and (brain.targetPlayer or P.getPlayerSafe(0)) or P.getPlayerSafe(0)
            if p then P.followPlayer(npc, brain, p) end
            return
        end
    end

    if ok and status then
        local ss = tostring(status)
        if ss:find("-direct-", 1, true) or (ss:find("melee-companionTask", 1, true) or ss:find("melee-pursue", 1, true) or ss:find("melee-ground-pursue", 1, true)) then
            TDDUPCompanionCore.state.lastAttackTick = TDDUPCompanionCore.state.tick
        end
    end
end


function P.clamp(v, lo, hi)
    if v == nil then v = 0 end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end



print("[TDDUP FollowMelee] loaded v28hs-r14p9f-clean-unified-support consolidatedBridge=true tickGuard=true rvInteriorDelivery=true dynamicFollowDistance=false distanceProfileUiRemoved=true supportBubble=2.25 retain=2.75 maxAssist=4.25 localSquareScan=true globalCombatScan=false structuralGate=walls_doors_windows_fences_stairs noLongPursuit=true activeFirearmCombat=false noReadOnlyDoShoveClear=true")

print("[TDDUP HF92 Combat] building boundary + structural gate; support-only acquisition; fence attacks disabled")
