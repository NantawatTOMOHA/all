BridgeGunfight = BridgeGunfight or {}
local GF = BridgeGunfight
local U = GF.U
local M = GF.M
local C = GF.C
local GUN = C.GUN
local RELOAD = C.RELOAD
local PEEK = C.PEEK
local MELEE = C.MELEE
local FIRE = C.FIRE
local K = C.K

function U.companionBody(z)
    if BridgeZScan ~= nil and type(BridgeZScan.isCompanion) == "function" then
        local ok, v = pcall(BridgeZScan.isCompanion, z)
        if ok then return v == true end
    end
    local ok, v = pcall(z.getVariableBoolean, z, "NotAloneBody")
    return ok and v == true
end

function GF._.zsAlive(z)
    if z == nil then return false end
    if BridgeZScan ~= nil and type(BridgeZScan.isAlive) == "function" then
        return BridgeZScan.isAlive(z) == true
    end
    local ok, v = pcall(z.isAlive, z)
    return ok and v == true
end

function GF._.zsHealth(z)
    if z == nil then return false end
    if BridgeZScan ~= nil and type(BridgeZScan.healthUp) == "function" then
        return BridgeZScan.healthUp(z) == true
    end
    local ok, v = pcall(z.getHealth, z)
    return ok and type(v) == "number" and v > 0
end

local function zsRisen(z, red)
    if z == nil or red == nil then return false end
    if BridgeZScan ~= nil and type(BridgeZScan.isOwnerRisen) == "function" then
        return BridgeZScan.isOwnerRisen(z, red) == true
    end
    if BridgeFight ~= nil and type(BridgeFight.ownerRisen) == "function" then
        return BridgeFight.ownerRisen(z, red) == true
    end
    return false
end

local function zsHarmless(z)
    if z == nil then return false end
    if BridgeZScan ~= nil and type(BridgeZScan.isHarmless) == "function" then
        return BridgeZScan.isHarmless(z) == true
    end
    return BridgeData.harmless(z) == true
end

M.speedAt = setmetatable({}, { __mode = "k" })
M.speedVal = setmetatable({}, { __mode = "k" })

local function speedScoreOf(z)
    if z == nil or BridgeFight == nil or type(BridgeFight.speedScore) ~= "function" then return 0 end
    local tick = Bridge.time or 0
    if M.speedAt[z] == tick then return M.speedVal[z] or 0 end
    local v = BridgeFight.speedScore(z) or 0
    M.speedAt[z] = tick
    M.speedVal[z] = v
    return v
end


local function nightRange(base, body)
    if BridgeSight ~= nil and type(BridgeSight.range) == "function" then
        return BridgeSight.range(base, body)
    end
    return base
end

local function nightRelease(base, body)
    if BridgeSight ~= nil and type(BridgeSight.releaseRange) == "function" then
        return BridgeSight.releaseRange(base, body)
    end
    return base
end

function GF._.targetOk(z, body, red)
    if z == nil or body == nil or z == body then return false end
    if Bridge.body ~= nil and z == Bridge.body then return false end
    if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.isNpc(z) then
        return BridgeKnoxNpc.allowGunTarget(z, red)
    end
    if U.companionBody(z) then return false end
    if not BridgeGunRules.foreignGunAllowed(z, BridgeData.foreignPeaceful)
        and not (BridgeBandits ~= nil and BridgeBandits.hostileTarget(z)) then
        return false
    end
    if instanceof(z, "IsoAnimal") then
        if BridgeAnimals == nil or BridgeAnimals.wanted ~= true or not BridgeAnimals.hostile(z) then return false end
        local ok, alive = pcall(function() return z:isAlive() and z:getHealth() > 0 end)
        return ok and alive
    end
    local okKill, killDone = pcall(z.isOnKillDone, z)
    if not (okKill and GF._.zsAlive(z) and GF._.zsHealth(z) and not (killDone == true)) then return false end
    if zsHarmless(z) then return false end
    if zsRisen(z, red) then return false end
    return true
end


function GF._.validTarget(z, body, red)
    if BridgeGunfight.gun == nil then return false end
    if not GF._.targetOk(z, body, red) then return false end
    if math.abs(z:getZ() - body:getZ()) >= 0.8 then return false end
    local range = nightRelease(BridgeGunfight.modeRange or BridgeGunfight.gun.range, body)
    if range <= 0 or U.dist(body, z) > range + 0.9 then return false end
    local cell = getCell()
    local nowT = Bridge.time or 0
    local cached = BridgeGunfight.lineTarget == z
        and BridgeGunfight.lineAt ~= nil
        and nowT - BridgeGunfight.lineAt < 6
    local clear = false
    if cached then
        clear = BridgeGunfight.lineOk == true
    else
        pcall(function()
            clear = BridgeGunRules.fireLineClear(cell, body:getX(), body:getY(), body:getZ(),
                z:getX(), z:getY(), z:getZ()) == true
        end)
        BridgeGunfight.lineTarget, BridgeGunfight.lineAt, BridgeGunfight.lineOk = z, nowT, clear
    end
    if not clear then return false end
    if not BridgeGunRules.targetVisible(body, red, z) then return false end
    return true
end
BridgeGunfight.validTarget = GF._.validTarget


function BridgeGunfight.closeQuarters(body)
    if body == nil then return false end
    local inside = false
    pcall(function()
        local sq = body:getCurrentSquare()
        inside = sq ~= nil and sq:getBuilding() ~= nil
    end)
    return inside
end


function BridgeGunfight.preferredBand(body, mode)
    local gun = BridgeGunfight.gun
    if gun == nil then return 0, 0, 0 end
    local base = 0
    if BridgeGunfight.gunItem ~= nil then
        local ok, r = pcall(BridgeGunRules.range, BridgeGunfight.gunItem)
        if ok then base = tonumber(r) or 0 end
    end
    if base <= 0 then base = tonumber(gun.range) or 0 end
    if base <= 0 then return 0, 0, 0 end
    local modeRange = tonumber(BridgeGunfight.modeRange) or 0
    local preferred = 0
    local pellet = (tonumber(gun.projectileCount) or 1) > 1
    if pellet then
        preferred = U.clamp(base * 0.5, GUN.PELLET_MIN, GUN.PELLET_MAX)
    elseif BridgeGunfight.closeQuarters(body) then
        preferred = U.clamp(base * 0.5, GUN.CQ_MIN, GUN.CQ_MAX)
    else
        preferred = U.clamp(base * GUN.PREF_FACTOR, GUN.PREF_MIN, GUN.PREF_MAX)
    end
    if modeRange > 0 then
        local cap = modeRange * GUN.MODE_RANGE_CAP
        if preferred > cap then preferred = cap end
    end
    if preferred < GUN.PREF_FLOOR then preferred = GUN.PREF_FLOOR end
    local floor = preferred * GUN.BAND_FLOOR
    local ceiling = math.max(preferred * GUN.BAND_CEILING, modeRange > 0 and modeRange or base)
    return preferred, floor, ceiling
end


function BridgeGunfight.retreatDistance(preferred, floor)
    local p = tonumber(preferred) or 0
    local f = tonumber(floor) or 0
    return math.min(f, math.max(GUN.RETREAT_MIN, p * GUN.RETREAT_FACTOR))
end


function BridgeGunfight.holdBand(body)
    if body == nil then return false end
    if BridgeGunfight.reloadFlee or BridgeGunfight.followHold then return false end
    if BridgeGunfight.stance == "melee" then return false end
    if not (BridgeGunfight.drawn == true or BridgeGunfight.target ~= nil) then return false end
    local t = BridgeGunfight.target
    if t == nil then return false end
    local red = BridgeData.owner()
    if red == nil then return false end
    if not GF._.targetOk(t, body, red) then return false end
    local mode = nil
    if BridgeFight ~= nil and type(BridgeFight.mode) == "function" then
        pcall(function() mode = BridgeFight.mode() end)
    end
    local _, _, ceiling = BridgeGunfight.preferredBand(body, mode)
    if ceiling <= 0 then return false end
    if U.dist(body, t) > ceiling then return false end
    if BridgeGunfight.blockSinceTarget ~= t or BridgeGunfight.blockSince == nil then return true end
    if (Bridge.time or 0) - BridgeGunfight.blockSince < K.HOLD_RELEASE_TICKS then return true end
    if BridgeGunfight.reposition ~= nil or BridgeGunfight.standoffMoving == true
            or BridgeGunfight.fireUntil ~= nil or BridgeGunfight.pendingShot ~= nil then
        return true
    end
    if BridgeGunfight.holdReleasedFor ~= t then
        BridgeGunfight.holdReleasedFor = t
        U.vlog(string.format("hold band released: blocked %dt", (Bridge.time or 0) - BridgeGunfight.blockSince))
    end
    return false
end


GUN.AWARE_CLOSE = 4.0
GUN.ARC_HALF = math.pi / 2 + 0.05


function BridgeGunfight.facingOf(body)
    local fx, fy = nil, nil
    pcall(function()
        fx = tonumber(body:getForwardDirectionX())
        fy = tonumber(body:getForwardDirectionY())
    end)
    if fx == nil or fy == nil then return nil, nil end
    if math.sqrt(fx * fx + fy * fy) < 0.001 then return nil, nil end
    return fx, fy
end


function BridgeGunfight.inGunArc(fx, fy, bx, by, z, dSelf, zx, zy)
    if dSelf <= GUN.AWARE_CLOSE then return true end
    if fx == nil or fy == nil then return true end
    local tx, ty = zx, zy
    if tx == nil or ty == nil then
        tx, ty = z:getX(), z:getY()
    end
    local angle = BridgeGunRules.aimAngle(fx, fy, tx - bx, ty - by)
    return angle <= GUN.ARC_HALF
end


M.pickState = { cands = {}, entries = {}, n = 0,
    near = { tick = nil, body = nil, radius = -1, z = nil, zTol = nil, list = nil } }

M.pickState.nearForGun = function(body, radius, tag, z, zTol)
    local tick = Bridge.tick or 0
    local bz = z
    if bz == nil then bz = body:getZ() end
    if zTol == nil then zTol = 0.8 end
    local c = M.pickState.near
    if c.tick == tick and c.body == body and c.radius == radius
            and c.z == bz and c.zTol == zTol and c.list ~= nil then
        return c.list
    end
    local list = nil
    if BridgeZS ~= nil then
        list = BridgeZS.near(body:getX(), body:getY(), radius, { tag = tag, z = bz, zTol = zTol })
    end
    if list == nil then list = getCell():getZombieList() end
    c.tick, c.body, c.radius, c.z, c.zTol, c.list = tick, body, radius, bz, zTol, list
    return list
end

function GF._.pickTarget(body, red, opts)
    local range = nightRange(BridgeGunfight.modeRange or (BridgeGunfight.gun and BridgeGunfight.gun.range) or 0, body)
    if range <= 0 then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local rx, ry = red:getX(), red:getY()
    local fx, fy = BridgeGunfight.facingOf(body)
    local range2 = range * range
    local list = M.pickState.nearForGun(body, range + 1.0, "gun.pick")
    local friends = U.friendlies(body)
    local cands = M.pickState.cands
    local cn = 0
    local function addCandidate(z, dSelf, bonus, dRed)
        if opts ~= nil and opts.exclude ~= nil and z == opts.exclude then return end
        cn = cn + 1
        local entry = M.pickState.entries[cn]
        if entry == nil then entry = {} M.pickState.entries[cn] = entry end
        entry.z, entry.d, entry.bonus = z, dSelf, bonus
        entry.blocked = BridgeGunRules.friendlyInLine(body, z, friends)
        entry.score = dRed + dSelf * 0.01 + bonus
            + (entry.blocked ~= nil and K.CLEAR_PENALTY or 0)
        cands[cn] = entry
    end
    local listSize = list:size()
    for i = 0, listSize - 1 do
        local z = list:get(i)
        if z ~= nil then
            local zz = z:getZ()
            if math.abs(zz - bz) < 0.8 then
                local zx, zy = z:getX(), z:getY()
                local dx, dy = zx - bx, zy - by
                local d2 = dx * dx + dy * dy
                if d2 <= range2 then
                    local dSelf = math.sqrt(d2)
                    if dSelf <= range and BridgeGunfight.inGunArc(fx, fy, bx, by, z, dSelf, zx, zy)
                            and GF._.targetOk(z, body, red) then
                        local dRed = math.sqrt((zx - rx) ^ 2 + (zy - ry) ^ 2)
                        addCandidate(z, dSelf, speedScoreOf(z), dRed)
                    end
                end
            end
        end
    end
    if BridgeAnimals ~= nil and BridgeAnimals.wanted
            and BridgeAnimalScan ~= nil and type(BridgeAnimalScan.find) == "function" then
        local found = BridgeAnimalScan.find(function(e)
            return e.a ~= nil and math.abs(e.a:getZ() - bz) < 0.8
        end, nil, { tag = "combat" })
        for i = 1, #found do
            local a = found[i].a
            local dx, dy = a:getX() - bx, a:getY() - by
            local d2 = dx * dx + dy * dy
            if d2 <= range2 then
                local dSelf = math.sqrt(d2)
                if dSelf <= range and BridgeGunfight.inGunArc(fx, fy, bx, by, a, dSelf) and GF._.targetOk(a, body, red) then
                    addCandidate(a, dSelf, speedScoreOf(a), U.dist(red, a))
                end
            end
        end
    end
    if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.active() then
        pcall(function()
            local npcs = BridgeKnoxNpc.near(bx, by, range, red)
            for i = 1, #npcs do
                local n = npcs[i]
                if math.abs(n:getZ() - bz) < 0.8 and GF._.targetOk(n, body, red) then
                    local dS = U.dist(body, n)
                    if dS <= range and BridgeGunfight.inGunArc(fx, fy, bx, by, n, dS) then
                        addCandidate(n, dS, speedScoreOf(n), U.dist(red, n))
                    end
                end
            end
        end)
    end
    if M.pickState.n > cn then
        for i = cn + 1, M.pickState.n do cands[i] = nil end
    end
    M.pickState.n = cn
    if cn == 0 then return nil end
    local function usable(z, blockedFriendly)
        if opts ~= nil and opts.requireFriendlyClear and blockedFriendly ~= nil then return false end
        if not BridgeGunRules.targetVisible(body, red, z) then return false end
        local okClear, clearVal = pcall(GF._.lineClearFor, cell, body, z)
        return okClear and clearVal == true
    end
    local function chosen(z, why)
        BridgeGunfight.lockSince = Bridge.time
        BridgeGunfight.lockReason = why
        BridgeGunfight.lineTarget = z
        BridgeGunfight.lineAt = Bridge.time or 0
        BridgeGunfight.lineOk = true
        if Bridge.verbose then
            local typ = "?"
            pcall(function() typ = tostring(z:getType()) end)
            local speed = "?"
            local bonus = speedScoreOf(z)
            if BridgeFight ~= nil and type(BridgeFight.speedName) == "function" then
                speed = BridgeFight.speedName(z)
            end
            U.vlog(string.format("pick %s type=%s d=%.1f dred=%.1f speed=%s bonus=%+.1f", tostring(why), typ,
                U.dist(body, z), U.dist(red, z), speed, bonus))
        end
        return z
    end

    local closeRange = tonumber(BridgeGunRules.MIN_RANGE) or 3
    local mode = nil
    if BridgeFight ~= nil and type(BridgeFight.mode) == "function" then
        pcall(function() mode = BridgeFight.mode() end)
    end
    local okBand, bandPreferred, bandFloor = pcall(BridgeGunfight.preferredBand, body, mode)
    if okBand and tonumber(bandFloor) and bandFloor > closeRange then closeRange = bandFloor end

    local prefer = BridgeGunfight.shovePreferred
    if prefer ~= nil then
        for _, c in ipairs(cands) do
            if c.z == prefer and c.d <= closeRange and usable(prefer, c.blocked) then
                BridgeGunfight.shovePreferred = nil
                return chosen(prefer, "shove retarget")
            end
        end
    end

    local cur = BridgeGunfight.target
    local curClose = false
    if cur ~= nil and GF._.targetOk(cur, body, red) and U.dist(body, cur) <= closeRange then curClose = true end
    if not curClose then
        local close = {}
        for _, c in ipairs(cands) do
            if c.d <= closeRange then close[#close + 1] = c end
        end
        if #close > 0 then
            table.sort(close, function(a, b)
                local ad = a.d + (a.bonus or 0) + (a.blocked ~= nil and K.CLEAR_PENALTY or 0)
                local bd = b.d + (b.bonus or 0) + (b.blocked ~= nil and K.CLEAR_PENALTY or 0)
                return ad < bd
            end)
            for _, c in ipairs(close) do
                if usable(c.z, c.blocked) then
                    BridgeGunfight.shovePreferred = nil
                    return chosen(c.z, "close override")
                end
            end
        end
    end

    BridgeGunfight.shovePreferred = nil
    table.sort(cands, function(a, b)
        local ab, bb = a.blocked ~= nil, b.blocked ~= nil
        if ab ~= bb then return bb end
        if math.abs(a.d - b.d) > 0.0001 then return a.d < b.d end
        return a.score < b.score
    end)
    for _, c in ipairs(cands) do
        if usable(c.z, c.blocked) then return chosen(c.z, "nearest priority") end
    end
    return nil
end


PEEK.OFFSET = 1.8
PEEK.TIMEOUT = 120
PEEK.RETRY = 180


local function peekTarget(body, red)
    local range = BridgeGunfight.modeRange or (BridgeGunfight.gun and BridgeGunfight.gun.range) or 0
    if range <= 0 then return nil end
    local best, bestD2 = nil, math.huge
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local fx, fy = BridgeGunfight.facingOf(body)
    local range2 = range * range
    local minRange = tonumber(BridgeGunRules.MIN_RANGE) or 3
    local mode = nil
    if BridgeFight ~= nil and type(BridgeFight.mode) == "function" then
        pcall(function() mode = BridgeFight.mode() end)
    end
    local okBand, _, bandFloor = pcall(BridgeGunfight.preferredBand, body, mode)
    if okBand and tonumber(bandFloor) and bandFloor > minRange then minRange = bandFloor end
    local min2 = minRange * minRange
    pcall(function()
        local list = M.pickState.nearForGun(body, range + 1.0, "gun.pick")
        if list == nil then list = getCell():getZombieList() end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            local nearEnough, d2 = false, nil
            if z ~= nil then
                local zz = z:getZ()
                if math.abs(zz - bz) < 0.8 then
                    local dx, dy = z:getX() - bx, z:getY() - by
                    d2 = dx * dx + dy * dy
                    nearEnough = d2 <= range2
                end
            end
            if nearEnough and d2 > min2 and d2 < bestD2 then
                local dSelf = math.sqrt(d2)
                if BridgeGunfight.inGunArc(fx, fy, bx, by, z, dSelf) and GF._.targetOk(z, body, red)
                        and math.abs(z:getZ() - body:getZ()) < 0.8 then
                    best, bestD2 = z, d2
                end
            end
        end
    end)
    return best
end


function GF._.peekTick(body, red)
    local now = Bridge.time or 0
    local p = BridgeGunfight.peek
    if p ~= nil then
        if now > p.untilT then
            BridgeGunfight.peek = nil
            BridgeGunfight.peekCooldown = now + PEEK.RETRY
            pcall(function() if BridgeMove.onPath() then BridgeMove.stopPath(body) end end)
            BridgeMove.moving = false
            BridgeMove.steering = false
            return false
        end
        local bx, by, bz = body:getX(), body:getY(), body:getZ()
        local dx, dy = p.x - bx, p.y - by
        local len = math.sqrt(dx * dx + dy * dy)
        if len <= 0.3 then
            BridgeGunfight.peek = nil
            BridgeGunfight.peekCooldown = now + PEEK.RETRY
            BridgeMove.moving = false
            BridgeMove.steering = false
            return false
        end
        pcall(function()
            BridgeMove.walkType = "Walk"
            BridgeMove.applyAnimVars(body)
            BridgeMove.steering = true
            BridgeMove.followWs = 1.0
            BridgeMove.followBump(body, "Walk")
            BridgeMove.goToward(body, p.x, p.y, bz)
        end)
        BridgeMove.moving = true
        return true
    end
    if BridgeGunfight.peekCooldown ~= nil and now < BridgeGunfight.peekCooldown then return false end
    local z = peekTarget(body, red)
    if z == nil then
        BridgeGunfight.peekCooldown = now + 30
        return false
    end
    local cell = getCell()
    if cell == nil then return false end
    local lineNow = false
    pcall(function()
        lineNow = BridgeGunRules.fireLineClear(cell, body:getX(), body:getY(), body:getZ(),
            z:getX(), z:getY(), z:getZ()) == true
    end)
    if lineNow then
        BridgeGunfight.peekCooldown = now + 30
        return false
    end
    if BridgeGunfight.startFenceApproach ~= nil then
        local mode = nil
        if BridgeFight ~= nil and BridgeFight.mode ~= nil then
            local okm, m = pcall(BridgeFight.mode)
            if okm then mode = m end
        end
        local okApproach = false
        pcall(function() okApproach = BridgeGunfight.startFenceApproach(body, red, z, mode) == true end)
        if okApproach then
            BridgeGunfight.canMelee = false
            return true
        end
    end
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local dx, dy = z:getX() - bx, z:getY() - by
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.6 then return false end
    local px, py = -dy / len, dx / len
    local range = BridgeGunfight.modeRange or (BridgeGunfight.gun and BridgeGunfight.gun.range) or 0
    for _, side in ipairs({ 1, -1 }) do
        local gx, gy = bx + px * PEEK.OFFSET * side, by + py * PEEK.OFFSET * side
        local okPath, clear = false, false
        pcall(function() okPath = BridgeMove.lineClear(body, gx, gy, bz) == true end)
        if okPath then
            local d = BridgeGunRules.dist2(z:getX(), z:getY(), gx, gy)
            if d <= range then
                pcall(function()
                    clear = BridgeGunRules.fireLineClear(cell, gx, gy, bz, z:getX(), z:getY(), z:getZ()) == true
                end)
            end
        end
        if okPath and clear then
            BridgeGunfight.peek = { x = gx, y = gy, z = bz, untilT = now + PEEK.TIMEOUT }
            pcall(function()
                BridgeMove.walkType = "Walk"
                BridgeMove.applyAnimVars(body)
                BridgeMove.steering = true
                BridgeMove.followWs = 1.0
                BridgeMove.followBump(body, "Walk")
                BridgeMove.goToward(body, gx, gy, bz)
            end)
            BridgeMove.moving = true
            U.vlog(string.format("peek %s to %.1f,%.1f", side > 0 and "right" or "left", gx, gy))
            return true
        end
    end
    BridgeGunfight.peekCooldown = now + 30
    return false
end


U.friendlies = function(body)
    local reach = BridgeGunfight.modeRange or 0
    if reach <= 0 then reach = (BridgeGunfight.gun and BridgeGunfight.gun.range) or 20 end
    local radius = math.max(20, reach + 1)
    if BridgeGunfight.friendlies ~= nil and BridgeGunfight.friendliesAt ~= nil
        and BridgeGunfight.friendliesRadius == radius
        and Bridge.time - BridgeGunfight.friendliesAt < K.FRIENDLY_TTL then
        return BridgeGunfight.friendlies
    end
    local list = {}
    local function add(c)
        if c ~= nil and c ~= body then list[#list + 1] = c end
    end
    add(BridgeData.owner())
    add(Bridge.body)
    pcall(function()
        local bxx, byy = body:getX(), body:getY()
        local zombies = nil
        if BridgeZS ~= nil then
            zombies = BridgeZS.near(bxx, byy, radius, { tag = "gun.friendlies" })
        end
        if zombies == nil then zombies = getCell():getZombieList() end
        if zombies == nil then return end
        local zombieCount = zombies:size()
        for i = 0, zombieCount - 1 do
            local z = zombies:get(i)
            if z ~= nil and z ~= body then
                if U.companionBody(z) then
                    add(z)
                elseif U.dist(body, z) <= 20 and BridgeGunRules.isForeignNpc(z) ~= nil
                    and not (BridgeBandits ~= nil and BridgeBandits.hostileTarget(z)) then
                    add(z)
                end
            end
        end
    end)
    BridgeGunfight.friendlies = list
    BridgeGunfight.friendliesAt = Bridge.time
    BridgeGunfight.friendliesRadius = radius
    return list
end


local blockBody, blockTarget, blockWhy, blockHit = nil, nil, nil, nil; M.blockAt = nil

function GF._.blockedBy(body, t)
    local tick = Bridge.time or 0
    if M.blockAt == tick and blockBody == body and blockTarget == t then return blockWhy, blockHit end
    local hit = BridgeGunRules.friendlyInLine(body, t, U.friendlies(body))
    local why = nil
    if hit ~= nil then
        if Bridge.body ~= nil and hit == Bridge.body then why = "companion"
        elseif BridgeData.owner() ~= nil and hit == BridgeData.owner() then why = "player"
        else why = "friendly" end
    end
    M.blockAt, blockBody, blockTarget, blockWhy, blockHit = tick, body, t, why, hit
    return why, hit
end


function GF._.blockedRetarget(body, red, t)
    if body == nil or red == nil or t == nil then return false end
    if BridgeGunfight.reposition ~= nil then return false end
    if BridgeGunfight.standoffMoving == true then return false end
    if BridgeGunfight.fireUntil ~= nil or BridgeGunfight.pendingShot ~= nil then return false end
    if BridgeGunfight.blockSince == nil then return false end
    local now = Bridge.time or 0
    if now - BridgeGunfight.blockSince < K.BLOCK_RETARGET_TICKS then return false end
    if BridgeGunfight.blockRetargetAt ~= nil
            and now - BridgeGunfight.blockRetargetAt < K.BLOCK_RETARGET_RETRY then
        return false
    end
    BridgeGunfight.blockRetargetAt = now
    local alt = GF._.pickTarget(body, red, { requireFriendlyClear = true, exclude = t })
    if alt == nil then return false end
    if BridgeGunfight.blockRetargetTo ~= alt then
        BridgeGunfight.blockRetargetTo = alt
        local oldType, newType = "?", "?"
        pcall(function() oldType = tostring(t:getType()) end)
        pcall(function() newType = tostring(alt:getType()) end)
        U.logf("blocked retarget: %s -> %s", oldType, newType)
    end
    BridgeGunfight.target = nil
    BridgeGunfight.lastPick = 0
    BridgeGunfight.state = "idle"
    return true
end


U.stopReposition = function(body)
    local r = BridgeGunfight.reposition
    if r == nil then return end
    BridgeGunfight.reposition = nil
    if body ~= nil then
        pcall(function() if BridgeMove.onPath() then BridgeMove.stopPath(body) end end)
        BridgeMove.moving = false
        BridgeMove.steering = false
        Bridge.holdPos = nil
        pcall(function() BridgeMove.endFollowBump(body, "") end)
    end
    BridgeGunfight.aimUntil = (Bridge.time or 0) + 20
    BridgeGunfight.nextShotAt = BridgeGunfight.aimUntil
end


function GF._.stopForAim(body)
    if body == nil then return end
    pcall(function() if BridgeMove.onPath() then BridgeMove.stopPath(body) end end)
    BridgeMove.moving = false
    BridgeMove.steering = false
end


function GF._.repositionTick(body, t, blocker)
    local gun = BridgeGunfight.gun
    if gun == nil then return false end
    local now = Bridge.time or 0

    local r = BridgeGunfight.reposition
    if r ~= nil then
        local still = BridgeGunRules.friendlyInLine(body, t, U.friendlies(body))
        local arrived = BridgeGunRules.dist2(body:getX(), body:getY(), r.x, r.y) < 0.7
        local stalled = now > (r.startT + 90) and BridgeGunRules.dist2(body:getX(), body:getY(), r.sx, r.sy) < 0.3
        if stalled then
            if not r.manual then
                r.manual = true
                r.startT = now
                r.sx, r.sy = body:getX(), body:getY()
                U.vlog("sidestep path made no progress, stepping directly")
            else
                U.vlog("sidestep no progress, giving up this step")
                U.stopReposition(body)
                return false
            end
        end
        if still == nil or arrived or now > r.untilT then
            U.stopReposition(body)
            return false
        end

        if r.manual then
            local bx, by, bz = body:getX(), body:getY(), body:getZ()
            local dx, dy = r.x - bx, r.y - by
            local len = math.sqrt(dx * dx + dy * dy)
            if len > 0.05 then
                local step = math.min(0.045, len)
                local nx, ny = bx + dx / len * step, by + dy / len * step
                local clear = false
                pcall(function() clear = BridgeMove.lineClear(body, nx, ny, bz) == true end)
                local far = true
                if r.blocker ~= nil then
                    pcall(function()
                        far = BridgeGunRules.dist2(r.blocker:getX(), r.blocker:getY(), nx, ny) >= 0.9
                    end)
                end
                if clear and far then
                    pcall(function()
                        body:setX(nx)
                        body:setY(ny)
                        body:setLastX(nx)
                        body:setLastY(ny)
                        body:setCurrentSquareFromPosition()
                    end)
                    pcall(function()
                        BridgeMove.walkType = "Walk"
                        BridgeMove.applyAnimVars(body)
                        BridgeMove.followBump(body, "Walk")
                    end)
                    BridgeMove.moving = true
                    return true
                end
            end
            U.stopReposition(body)
            return false
        end

        pcall(function()
            BridgeMove.walkType = "Walk"
            BridgeMove.applyAnimVars(body)
            BridgeMove.steering = true
            BridgeMove.followWs = 1.0
            BridgeMove.followBump(body, "Walk")
            BridgeMove.goToward(body, r.x, r.y, r.z)
        end)
        BridgeMove.moving = true
        return true
    end

    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local dx, dy = t:getX() - bx, t:getY() - by
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then return false end
    local px, py = -dy / len, dx / len
    local first = BridgeGunfight.reposSide or 1
    if BridgeGunfight.reposSide == nil and blocker ~= nil then
        local sx, sy = blocker:getX() - bx, blocker:getY() - by
        if (px * sx + py * sy) > 0 then first = -1 end
    end

    local range = gun.range + 0.9
    local floorNow = BridgeGunRules.MIN_RANGE
    local mode = nil
    if BridgeFight ~= nil and type(BridgeFight.mode) == "function" then
        pcall(function() mode = BridgeFight.mode() end)
    end
    local okBand, _, bandFloor = pcall(BridgeGunfight.preferredBand, body, mode)
    if okBand and tonumber(bandFloor) and bandFloor > floorNow then floorNow = bandFloor end
    local function goalFor(side)
        local off = 2.0
        local x, y = bx + px * off * side, by + py * off * side
        local td = BridgeGunRules.dist2(t:getX(), t:getY(), x, y)
        if td > range or td < floorNow then return nil end
        if blocker ~= nil and BridgeGunRules.dist2(blocker:getX(), blocker:getY(), x, y) < 1.0 then
            return nil
        end
        local ok = false
        pcall(function() ok = BridgeMove.lineClear(body, x, y, bz) == true end)
        if not ok then return nil end
        return { x = x, y = y, z = bz, side = side }
    end
    local g = goalFor(first)
    if g == nil then g = goalFor(-first) end
    if g == nil then return false end

    BridgeGunfight.reposSide = g.side
    BridgeGunfight.reposition = {
        x = g.x, y = g.y, z = g.z,
        untilT = now + 180,
        startT = now,
        sx = bx,
        sy = by,
        blocker = blocker,
    }
    Bridge.pose = nil
    U.vlog(string.format("sidestep %s to %.1f,%.1f (line to target %.1f)",
        g.side > 0 and "right" or "left", g.x, g.y, BridgeGunRules.dist2(t:getX(), t:getY(), g.x, g.y)))
    pcall(function()
        BridgeMove.walkType = "Walk"
        BridgeMove.applyAnimVars(body)
        BridgeMove.steering = true
        BridgeMove.followWs = 1.0
        BridgeMove.followBump(body, "Walk")
        BridgeMove.goToward(body, g.x, g.y, g.z)
    end)
    BridgeMove.moving = true
    return true
end


local function standoffClear(body, x, y, z)
    local ok = false
    if BridgeFight == nil or BridgeFight.clearAt == nil then return false end
    pcall(function() ok = BridgeFight.clearAt(body, x, y, z) == true end)
    return ok
end


local function standoffLeash(mode)
    return (tonumber(mode and mode.leash) or 999) * GUN.STANDOFF_LEASH_MULT
end


local function standoffWithinLeash(red, x, y, leash)
    if red == nil then return false end
    local dx, dy = x - red:getX(), y - red:getY()
    return dx * dx + dy * dy <= leash * leash
end


local function crowdDanger(S)
    if S == nil then return false end
    local sectors = S.sectorNCrowd or 0
    local opposite = S.oppositeCrowd or 0
    local press = S.pressN or 0
    return sectors >= GUN.CROWD_SECTORS
        or opposite >= GUN.CROWD_OPPOSITE
        or (sectors >= 4 and press >= 2)
end
BridgeGunfight.crowdDanger = crowdDanger


function GF._.meleeEligible(body)
    if BridgeData.optionOf(Bridge.store, "gunMelee") ~= true then return false end
    if not GF._.swingRecoveryReady() or not GF._.meleeReady(body) then return false end
    local locked = BridgeGunfight.lastGunAt ~= nil
        and (Bridge.time or 0) - BridgeGunfight.lastGunAt < GUN.TO_MELEE
    return not locked
end


local function standoffMeleeEligible(body, S)
    if not GF._.meleeEligible(body) then return false end
    local held = BridgeGunfight.target
    if held ~= nil and GF._.blockedBy(body, held) ~= nil then
        if BridgeFight.reachable ~= nil and not BridgeFight.reachable(body, held) then return false end
        return true
    end
    local z = S.standThreat
    if z == nil or (S.standD or 999) > BridgeGunRules.MIN_RANGE then return false end
    if BridgeFight.reachable ~= nil and not BridgeFight.reachable(body, z) then return false end
    return true
end


local function reloadFleePlayerSafe(body, red, threat)
    if threat == nil then return true end
    if U.dist(red, threat) < RELOAD.FLEE_PLAYER_SAFE then return false end
    local off = 99
    pcall(function()
        off = BridgeGunRules.pointSegment(threat:getX(), threat:getY(),
            body:getX(), body:getY(), red:getX(), red:getY()) or 99
    end)
    if off < 1.2 then return false end
    local clear = false
    pcall(function() clear = BridgeMove.lineClear(body, red:getX(), red:getY(), red:getZ()) == true end)
    return clear
end


local function reloadFleeGoal(body, red, S, mode)
    local threat = S.standThreat
    local crowd = crowdDanger(S)
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local rx, ry = red:getX(), red:getY()
    local normalLeash = tonumber(mode and mode.leash) or 999
    local pd0 = U.dist(body, red)
    local safePlayer = reloadFleePlayerSafe(body, red, threat)
    if threat ~= nil and U.dist(body, threat) >= RELOAD.FLEE_SAFE and not crowd
            and (not safePlayer or pd0 <= 3.0) then
        return nil, nil, "safe"
    end
    if threat == nil and not crowd and pd0 <= 3.0 then
        return nil, nil, "safe"
    end
    if safePlayer then
        local ddx, ddy = rx - bx, ry - by
        local pd = math.sqrt(ddx * ddx + ddy * ddy)
        if pd > 0.001 then
            local step = math.min(3.5, math.max(0, pd - RELOAD.FLEE_PLAYER_GAP))
            if step >= 0.6 then
                local x, y = bx + ddx / pd * step, by + ddy / pd * step
                if standoffClear(body, x, y, bz) and standoffWithinLeash(red, x, y, normalLeash) then
                    return x, y, "player"
                end
            elseif pd <= RELOAD.FLEE_PLAYER_GAP + 0.6 then
                return nil, nil, "safe"
            end
            local px, py = -ddy / pd, ddx / pd
            local side = BridgeGunfight.reloadFleeSide or 1
            for _, s in ipairs({ side, -side }) do
                local lx, ly = bx + px * 3.0 * s, by + py * 3.0 * s
                if standoffClear(body, lx, ly, bz) and standoffWithinLeash(red, lx, ly, normalLeash) then
                    BridgeGunfight.reloadFleeSide = s
                    return lx, ly, "lateral"
                end
            end
        end
    end
    local leash = standoffLeash(mode)
    if threat ~= nil then
        local dx, dy = bx - threat:getX(), by - threat:getY()
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 0.001 then
            local x, y = bx + dx / len * RELOAD.FLEE_GOAL, by + dy / len * RELOAD.FLEE_GOAL
            if standoffClear(body, x, y, bz) and standoffWithinLeash(red, x, y, leash) then
                return x, y, "threat"
            end
            local px, py = -dy / len, dx / len
            local side = BridgeGunfight.reloadFleeSide or 1
            for _, s in ipairs({ side, -side }) do
                local lx, ly = bx + px * RELOAD.FLEE_GOAL * s, by + py * RELOAD.FLEE_GOAL * s
                if standoffClear(body, lx, ly, bz) and standoffWithinLeash(red, lx, ly, leash) then
                    BridgeGunfight.reloadFleeSide = s
                    return lx, ly, "lateral"
                end
            end
        end
        return nil, nil, "blocked"
    end
    local sx, sy = S.pushX, S.pushY
    local slen = math.sqrt(sx * sx + sy * sy)
    if slen > 0.001 then
        local x, y = bx + sx / slen * RELOAD.FLEE_GOAL, by + sy / slen * RELOAD.FLEE_GOAL
        if standoffClear(body, x, y, bz) and standoffWithinLeash(red, x, y, leash) then
            return x, y, "threat"
        end
    end
    local cx, cy = S.cx, S.cy
    if cx ~= nil then
        local dx, dy = bx - cx, by - cy
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 0.001 then
            local x, y = bx + dx / len * RELOAD.FLEE_GOAL, by + dy / len * RELOAD.FLEE_GOAL
            if standoffClear(body, x, y, bz) and standoffWithinLeash(red, x, y, leash) then
                return x, y, "threat"
            end
        end
    end
    return nil, nil, "blocked"
end


local function clearReloadFleeMove(body)
    if BridgeMove ~= nil then
        if body ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
        BridgeMove.moving = false
        BridgeMove.steering = false
    end
    BridgeGunfight.reloadFleeMoving = false
    BridgeGunfight.moving = false
    BridgeGunfight.reloadFleeGoalX, BridgeGunfight.reloadFleeGoalY, BridgeGunfight.reloadFleeGoalZ = nil, nil, nil
    BridgeGunfight.reloadFleeStartX, BridgeGunfight.reloadFleeStartY = nil, nil
    BridgeGunfight.reloadFleeGoalAt = nil
    BridgeGunfight.reloadFleeNav = nil
end


local function reloadFleeMove(body, red, mode, S)
    if BridgeMove == nil then return false end
    if S == nil then S = { pushX = 0, pushY = 0, standD = -1 } end
    local now = Bridge.time or 0
    if now < (BridgeGunfight.reloadFleeHoldUntil or 0) then
        clearReloadFleeMove(body)
        return false
    end
    local threat = S.standThreat
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local gx, gy = BridgeGunfight.reloadFleeGoalX, BridgeGunfight.reloadFleeGoalY
    local reached = false
    if gx ~= nil then
        local dx, dy = gx - bx, gy - by
        reached = (dx * dx + dy * dy) < 0.36
    end
    local stuck = false
    if BridgeGunfight.reloadFleeStartX ~= nil
            and now >= (BridgeGunfight.reloadFleeStuckAt or now) + RELOAD.FLEE_STUCK then
        local sx, sy = BridgeGunfight.reloadFleeStartX, BridgeGunfight.reloadFleeStartY
        local dx, dy = bx - sx, by - sy
        stuck = (dx * dx + dy * dy) < 0.16
    end
    local playerMoved = false
    if BridgeGunfight.reloadFleeGoalPlayerX == nil then
        playerMoved = true
    else
        local dx = red:getX() - BridgeGunfight.reloadFleeGoalPlayerX
        local dy = red:getY() - BridgeGunfight.reloadFleeGoalPlayerY
        playerMoved = dx * dx + dy * dy > 4.0
    end
    local threatMoved = false
    if threat == nil then
        threatMoved = BridgeGunfight.reloadFleeGoalThreatX ~= nil
    elseif BridgeGunfight.reloadFleeGoalThreatX == nil then
        threatMoved = true
    else
        local dx = threat:getX() - BridgeGunfight.reloadFleeGoalThreatX
        local dy = threat:getY() - BridgeGunfight.reloadFleeGoalThreatY
        threatMoved = dx * dx + dy * dy > 4.0
    end
    local stale = now >= (BridgeGunfight.reloadFleeGoalAt or 0) + RELOAD.FLEE_REPLAN

    local function storeGoal(nx, ny, nsrc)
        BridgeGunfight.reloadFleeGoalSource = nsrc
        BridgeGunfight.reloadFleeGoalX, BridgeGunfight.reloadFleeGoalY, BridgeGunfight.reloadFleeGoalZ = nx, ny, bz
        BridgeGunfight.reloadFleeGoalAt = now
        BridgeGunfight.reloadFleeGoalPlayerX, BridgeGunfight.reloadFleeGoalPlayerY = red:getX(), red:getY()
        if threat ~= nil then
            BridgeGunfight.reloadFleeGoalThreatX, BridgeGunfight.reloadFleeGoalThreatY = threat:getX(), threat:getY()
        else
            BridgeGunfight.reloadFleeGoalThreatX, BridgeGunfight.reloadFleeGoalThreatY = nil, nil
        end
        BridgeGunfight.reloadFleeStartX, BridgeGunfight.reloadFleeStartY = bx, by
        BridgeGunfight.reloadFleeStuckAt = now
        if BridgeRoute ~= nil and BridgeRoute.newState ~= nil then
            BridgeGunfight.reloadFleeNav = BridgeRoute.newState()
            BridgeGunfight.reloadFleeNav.progressAt = now
            BridgeGunfight.reloadFleeNav.since = now
        end
    end

    if gx == nil or reached or stuck or stale or playerMoved or threatMoved then
        local nx, ny, nsrc = reloadFleeGoal(body, red, S, mode)
        if nx == nil then
            clearReloadFleeMove(body)
            if nsrc == "blocked" then
                BridgeGunfight.reloadFleeFails = (BridgeGunfight.reloadFleeFails or 0) + 1
                U.vlog(string.format("reload flee blocked fails=%d", BridgeGunfight.reloadFleeFails))
                if BridgeGunfight.reloadFleeFails >= 2 then
                    BridgeGunfight.reloadFleeHoldUntil = now + 60
                    BridgeGunfight.reloadFleeFails = 0
                end
            end
            return false
        end
        if stuck then
            BridgeGunfight.reloadFleeFails = (BridgeGunfight.reloadFleeFails or 0) + 1
            U.vlog(string.format("reload flee stuck fails=%d", BridgeGunfight.reloadFleeFails))
            if BridgeGunfight.reloadFleeFails >= 2 then
                BridgeGunfight.reloadFleeHoldUntil = now + 60
                BridgeGunfight.reloadFleeFails = 0
                clearReloadFleeMove(body)
                return false
            end
        end
        if BridgeGunfight.reloadFleeGoalSource ~= nsrc then
            U.vlog(string.format("reload flee goal %s player=%.1f threat=%.1f",
                tostring(nsrc), U.dist(body, red), S.standD or -1))
        end
        storeGoal(nx, ny, nsrc)
        gx, gy = nx, ny
    end
    if not standoffClear(body, gx, gy, bz) then
        local nx, ny, nsrc = reloadFleeGoal(body, red, S, mode)
        if nx == nil then
            clearReloadFleeMove(body)
            return false
        end
        storeGoal(nx, ny, nsrc)
        gx, gy = nx, ny
    end
    if not standoffWithinLeash(red, gx, gy, standoffLeash(mode)) then
        clearReloadFleeMove(body)
        return false
    end

    local nav = BridgeGunfight.reloadFleeNav
    if nav ~= nil and BridgeRoute ~= nil then
        local goalD = math.sqrt(BridgeGunRules.dist2(body:getX(), body:getY(), gx, gy))
        if nav.bestD == nil or goalD < nav.bestD - 0.3 then
            nav.bestD = goalD
            nav.progressAt = now
            nav.pathFails = 0
        end
        local stall = BridgeRoute.stall(body, nav, {
            ticks = 90,
            move = 0.3,
            exempt = function()
                return BridgeMove.pendingClimb ~= nil or BridgeMove.cross ~= nil
                    or BridgeMove.doorAct ~= nil or BridgeMove.window ~= nil
                    or now < (BridgeMove.climbUntil or 0)
            end,
        })
        if stall == "stalled" then
            local px, py = nil, nil
            pcall(function()
                local point = BridgeRoute.detour(body, gx, gy, bz, nav, { step = 1.6, ticks = 150 })
                if point ~= nil then px, py = point.x, point.y end
            end)
            local safe = px ~= nil and standoffClear(body, px, py, bz)
                and standoffWithinLeash(red, px, py, standoffLeash(mode))
            if safe and threat ~= nil then
                local td0 = U.dist(body, threat)
                local tdp = math.sqrt(BridgeGunRules.dist2(px, py, threat:getX(), threat:getY()))
                if tdp < td0 - 0.25 then safe = false end
            end
            if safe then
                BridgeGunfight.reloadFleeGoalX, BridgeGunfight.reloadFleeGoalY, BridgeGunfight.reloadFleeGoalZ = px, py, bz
                BridgeGunfight.reloadFleeStartX, BridgeGunfight.reloadFleeStartY = bx, by
                BridgeGunfight.reloadFleeStuckAt = now
                BridgeGunfight.reloadFleeGoalAt = now
                BridgeGunfight.reloadFleeGoalPlayerX, BridgeGunfight.reloadFleeGoalPlayerY = red:getX(), red:getY()
                if threat ~= nil then
                    BridgeGunfight.reloadFleeGoalThreatX, BridgeGunfight.reloadFleeGoalThreatY = threat:getX(), threat:getY()
                end
                nav.bestD = nil
                nav.progressAt = now
                gx, gy = px, py
                U.vlog(string.format("reload flee detour %.1f,%.1f", px, py))
            else
                BridgeGunfight.reloadFleeFails = (BridgeGunfight.reloadFleeFails or 0) + 1
                U.vlog(string.format("reload flee detour blocked fails=%d", BridgeGunfight.reloadFleeFails))
                if BridgeGunfight.reloadFleeFails >= 2 then
                    BridgeGunfight.reloadFleeHoldUntil = now + 60
                    BridgeGunfight.reloadFleeFails = 0
                    clearReloadFleeMove(body)
                end
                return false
            end
        end
        local pf = BridgeRoute.notePathFail(nav, { limit = 2 })
        if pf == "failed" then
            U.vlog("reload flee path failed " .. tostring(BridgeRoute.blockedReason()))
            BridgeGunfight.reloadFleeHoldUntil = now + 60
            clearReloadFleeMove(body)
            return false
        end
        local prog = BridgeRoute.progress(nav, { noProgress = 300, timeout = 600 })
        if prog == "timeout" then
            U.vlog("reload flee no progress " .. tostring(BridgeRoute.blockedReason()))
            BridgeGunfight.reloadFleeHoldUntil = now + 60
            clearReloadFleeMove(body)
            return false
        end
    end

    BridgeMove.walkType = "Walk"
    pcall(function() body:setAnimatingBackwards(false) end)
    pcall(function() BridgeMove.goToward(body, gx, gy, bz, true) end)
    local busy = BridgeMove.moving == true or BridgeMove.pathing == true
        or BridgeMove.pendingClimb ~= nil or BridgeMove.cross ~= nil
        or BridgeMove.doorAct ~= nil or now < (BridgeMove.climbUntil or 0)
    if not busy then
        BridgeGunfight.reloadFleeMoving = false
        BridgeGunfight.moving = false
        return false
    end
    BridgeGunfight.reloadFleeMoving = true
    BridgeGunfight.moving = true
    BridgeGunfight.state = "reload-flee"
    BridgeGunfight.info = string.format("reload flee %.1f", S.standD or 0)
    return true
end


function GF._.reloadFleeTick(body, red, mode, S)
    if not BridgeGunfight.reloadFlee then return false end
    if BridgeGunfight.magCareStage ~= nil and BridgeGunfight.magCareMode ~= nil then
        return true
    end
    if not GF._.reloadFleeNeeded(body) then
        BridgeGunfight.reloadFlee = false
        BridgeGunfight.reloadFleeMoving = false
        return false
    end
    local threatNear = S ~= nil and (S.standThreat ~= nil or crowdDanger(S))
    if BridgeGunfight.ammoItem ~= nil then
        pcall(function() GF._.ammoOpenTick(body) end)
    elseif BridgeGunfight.magCareStage ~= nil and BridgeGunfight.magCareMode == nil then
        if BridgeGunfight.reloadStage ~= nil then
            pcall(function() GF._.cancelReload(body, "magazine care") end)
        end
        BridgeGunfight.state = "idle"
        pcall(function() GF._.magazineCare(body, BridgeGunfight.gun, true) end)
    elseif BridgeGunfight.reloadStage == nil then
        local items = BridgeInventoryScan.items(body)
        local magazine = BridgeGunRules.findLoadedMagazine(body, BridgeGunfight.gun, items)
        if magazine ~= nil then
            if not BridgeGunfight.drawn then pcall(function() BridgeGunfight.draw(body) end) end
            pcall(function() GF._.startReload(body, nil, false) end)
            if BridgeGunfight.reloadStage == nil then BridgeGunfight.canMelee = false end
        else
            BridgeGunfight.state = "idle"
            local care = false
            pcall(function() care = GF._.magazineCare(body, BridgeGunfight.gun, true) == true end)
            if not care and BridgeGunfight.magCareStage == nil then
                pcall(function() GF._.startAmmoOpen(body, true, nil, true) end)
            end
        end
    else
        pcall(function() GF._.reloadTick(body) end)
    end
    BridgeGunfight.canMelee = false
    local busyStage = BridgeGunfight.ammoItem ~= nil or BridgeGunfight.magCareStage ~= nil
        or BridgeGunfight.reloadStage ~= nil
    local nowTick = Bridge.time or 0
    if busyStage then
        BridgeGunfight.reloadFleeIdleAt = nil
    elseif BridgeGunfight.reloadFleeIdleAt == nil then
        BridgeGunfight.reloadFleeIdleAt = nowTick
    elseif nowTick - BridgeGunfight.reloadFleeIdleAt >= 180 then
        BridgeGunfight.reloadFlee = false
        BridgeGunfight.reloadFleeMoving = false
        BridgeGunfight.reloadFleeIdleAt = nil
        BridgeGunfight.moving = false
        BridgeGunfight.state = "idle"
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
        U.logf("reload flee abort: no reload progress")
        return false
    end
    local playerPull = U.dist(body, red) > math.max(3.0, RELOAD.FLEE_PLAYER_GAP + 0.6)
    if threatNear or playerPull then
        reloadFleeMove(body, red, mode, S)
    else
        if BridgeGunfight.reloadFleeMoving then
            U.vlog("reload flee hold: no threat near")
        end
        clearReloadFleeMove(body)
        BridgeGunfight.state = "idle"
    end
    if (BridgeGunfight.rounds or 0) > 0 or not BridgeGunfight.hasPrepAmmo(body) then
        BridgeGunfight.reloadFlee = false
        clearReloadFleeMove(body)
        if BridgeLog ~= nil and BridgeLog.on() then
            U.logf("reload flee end rounds=%d ammo=%s", BridgeGunfight.rounds or 0,
                tostring(BridgeGunfight.hasPrepAmmo(body)))
        end
    end
    return true
end


local function beginFenceClimb(body, dir, why)
    if BridgeMove == nil then return false end
    pcall(function() BridgeMove.askClimb(body, "fence", nil) end)
    if BridgeMove.pendingClimb ~= nil and dir ~= nil then
        BridgeMove.pendingClimb.dir = dir
    end
    BridgeGunfight.fenceApproachUntil = nil
    BridgeGunfight.fenceApproachTarget = nil
    BridgeGunfight.climbHoldUntil = (Bridge.time or 0) + 180
    BridgeGunfight.climbOwner = true
    BridgeGunfight.standoffMoving = false
    BridgeGunfight.moving = false
    BridgeGunfight.state = "climb"
    BridgeGunfight.info = "fence climb: " .. tostring(why)
    if BridgeFight ~= nil and BridgeFight.endGunStep ~= nil then
        pcall(BridgeFight.endGunStep, body)
    end
    U.vlog("fence climb " .. tostring(why))
    return true
end


local function tryEscapeClimb(body, red, threat, mode)
    if BridgeMove == nil or threat == nil or IsoDirections == nil then return false end
    if BridgeMove.pendingClimb ~= nil then return false end
    local cell = getCell()
    if cell == nil then return false end
    local cur = body:getCurrentSquare()
    if cur == nil then return false end
    local td = U.dist(body, threat)
    local normalLeash = tonumber(mode and mode.leash) or 999
    local best, bestScore = nil, nil
    local dirs = {
        { 1, 0, IsoDirections.E },
        { -1, 0, IsoDirections.W },
        { 0, 1, IsoDirections.S },
        { 0, -1, IsoDirections.N },
    }
    for _, e in ipairs(dirs) do
        local nx, ny = cur:getX() + e[1], cur:getY() + e[2]
        local nextSq = cell:getGridSquare(nx, ny, cur:getZ())
        if nextSq ~= nil then
            local kind = nil
            pcall(function() kind = BridgeMove.edgeBetween(body, cur, nextSq) end)
            if kind == "fence" then
                local free, safe = false, false
                pcall(function() free = nextSq:isFree(false) == true end)
                pcall(function() safe = BridgeMove.vaultSafe(body, cur, nextSq) == true end)
                if free and safe then
                    local lx, ly = nx + 0.5, ny + 0.5
                    local nd = math.sqrt((lx - threat:getX()) ^ 2 + (ly - threat:getY()) ^ 2)
                    local pd = math.sqrt((lx - red:getX()) ^ 2 + (ly - red:getY()) ^ 2)
                    if nd >= td - 0.25 and pd <= normalLeash * 1.5 then
                        local score = nd - pd * 0.05
                        if bestScore == nil or score > bestScore then
                            best, bestScore = e, score
                        end
                    end
                end
            end
        end
    end
    if best == nil then return false end
    return beginFenceClimb(body, best[3], "escape")
end


function GF._.climbTick(body)
    local now = Bridge.time or 0
    if BridgeMove == nil then return false end
    if BridgeGunfight.climbOwner ~= true then
        if BridgeGunfight.climbHoldUntil ~= nil and now >= BridgeGunfight.climbHoldUntil then
            BridgeGunfight.climbHoldUntil = nil
        end
        return false
    end
    if BridgeMove.pendingClimb ~= nil then
        pcall(function() BridgeMove.climbStep(body) end)
        BridgeGunfight.climbHoldUntil = math.max(BridgeGunfight.climbHoldUntil or 0, now + 60)
        BridgeGunfight.canMelee = false
        BridgeGunfight.state = "climb"
        BridgeGunfight.moving = false
        return true
    end
    local hold = BridgeGunfight.climbHoldUntil
    if hold ~= nil and now < hold then
        if now < (BridgeMove.climbUntil or 0) then
            BridgeGunfight.canMelee = false
            BridgeGunfight.state = "climb"
            BridgeGunfight.moving = false
            return true
        end
        BridgeGunfight.climbHoldUntil = nil
        BridgeGunfight.climbOwner = false
        BridgeGunfight.state = "idle"
    end
    return false
end


function GF._.fenceApproachTick(body, red, mode)
    if BridgeMove == nil then return false end
    if BridgeMove.pendingClimb ~= nil and BridgeGunfight.climbOwner ~= true then return false end
    local ft = BridgeGunfight.fenceApproachTarget
    if ft == nil then return false end
    local now = Bridge.time or 0
    local range = tonumber(BridgeGunfight.modeRange) or 0
    if now >= (BridgeGunfight.fenceApproachUntil or 0) or not GF._.targetOk(ft, body, red)
            or (range > 0 and U.dist(body, ft) > range + 0.9) then
        BridgeGunfight.fenceApproachUntil = nil
        BridgeGunfight.fenceApproachTarget = nil
        BridgeGunfight.fenceApproachCooldown = now + 120
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
        return false
    end
    local bp, bf = BridgeGunfight.preferredBand(body, mode)
    local retreatAt = BridgeGunfight.retreatDistance(bp, bf)
    if U.dist(body, ft) <= retreatAt then
        BridgeGunfight.fenceApproachUntil = nil
        BridgeGunfight.fenceApproachTarget = nil
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
        return false
    end
    local line = false
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local fc = BridgeGunfight.fenceLine
    if fc ~= nil and fc.t == ft and fc.at ~= nil and now - fc.at < 6
            and math.abs(bx - fc.x) < 0.25 and math.abs(by - fc.y) < 0.25 then
        line = fc.clear == true
    else
        local okLine, lineClear = pcall(BridgeGunRules.fireLineClear, getCell(), bx, by, bz,
            ft:getX(), ft:getY(), ft:getZ())
        line = okLine and lineClear == true
        if fc == nil then fc = {} BridgeGunfight.fenceLine = fc end
        fc.t, fc.at, fc.x, fc.y, fc.clear = ft, now, bx, by, line
    end
    if line then
        BridgeGunfight.fenceApproachUntil = nil
        BridgeGunfight.fenceApproachTarget = nil
        BridgeGunfight.fenceApproachCooldown = now + 120
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
        return false
    end
    if BridgeFight ~= nil and BridgeFight.vaultToward ~= nil then
        local vaulted = false
        pcall(function() vaulted = BridgeFight.vaultToward(body, ft) == true end)
        if vaulted then
            BridgeGunfight.fenceApproachUntil = nil
            BridgeGunfight.fenceApproachTarget = nil
            BridgeGunfight.fenceApproachCooldown = now + 120
            BridgeGunfight.climbHoldUntil = now + 180
            BridgeGunfight.climbOwner = true
            BridgeGunfight.canMelee = false
            BridgeGunfight.state = "climb"
            BridgeGunfight.moving = false
            BridgeGunfight.info = "fence approach climb"
            if BridgeFight.endGunStep ~= nil then pcall(BridgeFight.endGunStep, body) end
            U.vlog("fence approach climb")
            return true
        end
    end
    pcall(function() BridgeMove.goToward(body, ft:getX(), ft:getY(), ft:getZ(), true) end)
    BridgeMove.walkType = "Walk"
    BridgeGunfight.canMelee = false
    BridgeGunfight.moving = true
    BridgeGunfight.state = "approach"
    BridgeGunfight.info = "fence approach"
    return true
end


local function startFenceApproach(body, red, t, mode)
    if BridgeMove == nil or t == nil then return false end
    if BridgeMove.pendingClimb ~= nil then return false end
    local now = Bridge.time or 0
    if BridgeGunfight.fenceApproachCooldown ~= nil and now < BridgeGunfight.fenceApproachCooldown then
        return false
    end
    local range = tonumber(BridgeGunfight.modeRange) or 0
    if range > 0 and U.dist(body, t) > range + 0.9 then return false end
    local kind = nil
    pcall(function() kind = BridgeMove.edgeOnLine(body, t:getX(), t:getY(), t:getZ(), 6) end)
    if kind ~= "fence" then return false end
    local bp, bf = BridgeGunfight.preferredBand(body, mode)
    local retreatAt = BridgeGunfight.retreatDistance(bp, bf)
    if U.dist(body, t) <= retreatAt then return false end
    if BridgeFight ~= nil and BridgeFight.vaultToward ~= nil then
        local vaulted = false
        pcall(function() vaulted = BridgeFight.vaultToward(body, t) == true end)
        if vaulted then
            BridgeGunfight.climbHoldUntil = (Bridge.time or 0) + 180
            BridgeGunfight.climbOwner = true
            BridgeGunfight.fenceApproachCooldown = (Bridge.time or 0) + 120
            BridgeGunfight.canMelee = false
            BridgeGunfight.state = "climb"
            BridgeGunfight.moving = false
            BridgeGunfight.info = "fence approach climb"
            if BridgeFight.endGunStep ~= nil then pcall(BridgeFight.endGunStep, body) end
            U.vlog("fence approach climb")
            return true
        end
    end
    BridgeGunfight.fenceApproachTarget = t
    BridgeGunfight.fenceApproachUntil = (Bridge.time or 0) + 120
    pcall(function() BridgeMove.goToward(body, t:getX(), t:getY(), t:getZ(), true) end)
    BridgeMove.walkType = "Walk"
    BridgeGunfight.canMelee = false
    BridgeGunfight.moving = true
    BridgeGunfight.state = "approach"
    BridgeGunfight.info = "fence approach"
    U.vlog("fence approach start d=" .. string.format("%.1f", U.dist(body, t)))
    return true
end
BridgeGunfight.startFenceApproach = startFenceApproach


local function standoffStop()
    local wasMoving = BridgeGunfight.standoffMoving
    if wasMoving then
        local wasSatisfied = BridgeGunfight.standoffSatisfied == true
        local wasPlant = BridgeGunfight.plantRequired == true
        local ss = BridgeGunfight.stationarySince
        local mv = BridgeMove ~= nil and BridgeMove.moving == true
        local st = BridgeMove ~= nil and BridgeMove.steering == true
        local pa = BridgeMove ~= nil and BridgeMove.pathing == true
        local owner = BridgeFight ~= nil and BridgeFight.stepOwner or nil
        local d = -1
        pcall(function()
            if BridgeGunfight.body ~= nil and BridgeGunfight.target ~= nil then
                d = U.dist(BridgeGunfight.body, BridgeGunfight.target)
            end
        end)
        if not wasSatisfied then BridgeGunfight.plantRequired = true end
        BridgeGunfight.moving = false
        if BridgeMove ~= nil and BridgeMove.pendingClimb == nil and BridgeMove.cross == nil then
            BridgeMove.moving = false
            BridgeMove.steering = false
        end
        U.vlog(string.format("standoff stop d=%.1f satisfied=%s plant=%s ss=%s mv=%s steer=%s path=%s owner=%s",
            d, tostring(wasSatisfied), tostring(wasPlant), tostring(ss),
            tostring(mv), tostring(st), tostring(pa), tostring(owner)))
    end
    BridgeGunfight.standoffSatisfied = nil
    BridgeGunfight.standoffMoving = false
    BridgeGunfight.standoffGoalX, BridgeGunfight.standoffGoalY, BridgeGunfight.standoffGoalZ = nil, nil, nil
    BridgeGunfight.standoffStartX, BridgeGunfight.standoffStartY = nil, nil
    BridgeGunfight.standoffFlips = 0
    BridgeGunfight.standoffAt = 0
end


local function clearStandoffDetour()
    BridgeGunfight.standoffDetourUntil = nil
    BridgeGunfight.standoffDetourX = nil
    BridgeGunfight.standoffDetourY = nil
    BridgeGunfight.standoffDetourZ = nil
    BridgeGunfight.standoffNav = nil
    BridgeGunfight.standoffDetourFails = 0
end


local function standoffDetourTick(body, red, threat, mode, retreatAt, now)
    if BridgeMove == nil or threat == nil or BridgeRoute == nil then return false end
    local untilAt = BridgeGunfight.standoffDetourUntil
    if untilAt ~= nil then
        local gx, gy, gz = BridgeGunfight.standoffDetourX, BridgeGunfight.standoffDetourY, BridgeGunfight.standoffDetourZ
        local alive = false
        pcall(function() alive = threat:isAlive() and threat:getHealth() > 0 end)
        if not alive or gx == nil or now >= untilAt
                or U.dist(body, threat) >= retreatAt + 2.0
                or math.sqrt(BridgeGunRules.dist2(body:getX(), body:getY(), gx, gy)) < 0.6 then
            clearStandoffDetour()
            BridgeGunfight.standoffMoving = false
            BridgeGunfight.moving = false
            return false
        end
        BridgeMove.walkType = "Walk"
        pcall(function() BridgeMove.goToward(body, gx, gy, gz, true) end)
        BridgeGunfight.standoffMoving = true
        BridgeGunfight.moving = true
        BridgeGunfight.state = "backstep"
        BridgeGunfight.info = "backstep detour"
        return true
    end
    local nav = BridgeGunfight.standoffNav
    if nav == nil then
        nav = BridgeRoute.newState()
        nav.since = now
        nav.progressAt = now
        BridgeGunfight.standoffNav = nav
    end
    local stall = BridgeRoute.stall(body, nav, {
        ticks = 60,
        move = 0.3,
        exempt = function()
            return BridgeMove.pendingClimb ~= nil or BridgeMove.cross ~= nil
                or BridgeMove.doorAct ~= nil or BridgeMove.window ~= nil
                or now < (BridgeMove.climbUntil or 0)
        end,
    })
    if stall ~= "stalled" then return false end
    local px, py = nil, nil
    pcall(function()
        local p = BridgeRoute.detour(body, threat:getX(), threat:getY(), threat:getZ(), nav,
            { step = 1.6, ticks = 150 })
        if p ~= nil then px, py = p.x, p.y end
    end)
    local bz = body:getZ()
    local safe = px ~= nil and standoffClear(body, px, py, bz)
        and standoffWithinLeash(red, px, py, standoffLeash(mode))
    if safe then
        local td0 = U.dist(body, threat)
        local tdp = math.sqrt(BridgeGunRules.dist2(px, py, threat:getX(), threat:getY()))
        if tdp < td0 - 0.25 then safe = false end
    end
    if not safe then
        BridgeGunfight.standoffDetourFails = (BridgeGunfight.standoffDetourFails or 0) + 1
        U.vlog(string.format("standoff detour blocked fails=%d", BridgeGunfight.standoffDetourFails))
        if BridgeGunfight.standoffDetourFails >= 2 then
            BridgeGunfight.standoffHoldAt = now + 120
            clearStandoffDetour()
        end
        return false
    end
    BridgeGunfight.standoffDetourX, BridgeGunfight.standoffDetourY, BridgeGunfight.standoffDetourZ = px, py, bz
    BridgeGunfight.standoffDetourUntil = now + 150
    nav.bestD = nil
    nav.progressAt = now
    BridgeMove.walkType = "Walk"
    pcall(function() BridgeMove.goToward(body, px, py, bz, true) end)
    BridgeGunfight.standoffMoving = true
    BridgeGunfight.moving = true
    BridgeGunfight.state = "backstep"
    BridgeGunfight.info = "backstep detour"
    U.vlog(string.format("standoff detour %.1f,%.1f retreat=%.1f", px, py, retreatAt))
    return true
end


function GF._.standoffTick(body, red, mode, S)
    if GUN.STANDOFF_ON ~= true then return false end
    if body == nil or red == nil or mode == nil or BridgeMove == nil then return false end
    if BridgeFight == nil or BridgeFight.flee or BridgeFight.state == "swing" then return false end
    if BridgeGunfight.reloadFlee or BridgeGunfight.followHold then return false end
    local rearming = false
    if BridgeGunfight.stance == "melee" and K.RELOAD_STANDOFF
            and type(BridgeGunfight.recoveringAmmo) == "function" then
        local ok, value = pcall(BridgeGunfight.recoveringAmmo, body)
        rearming = ok and value == true
    end
    local meleeFight = BridgeFight ~= nil and BridgeFight.target ~= nil
    if BridgeGunfight.stance == "melee" and not (rearming and not meleeFight) then
        standoffStop()
        return false
    end
    if BridgeGunfight.gunShoveAt ~= nil then standoffStop() return false end
    if BridgeData.gunUseOf(Bridge.store) == "off" then standoffStop() return false end
    S = S or BridgeGunfight.scan
    if S == nil and BridgeFight.scan ~= nil then S = BridgeFight.scan(body, red) end
    if S == nil then return false end
    BridgeGunfight.scan = S

    local preferred, floor, ceiling = BridgeGunfight.preferredBand(body, mode)
    local retreatAt = BridgeGunfight.retreatDistance(preferred, floor)
    BridgeGunfight.retreatAt = retreatAt
    BridgeFight.gunScanRadius = math.max(7.0, (preferred or 0) + 2.0)
    local scan = math.max(GUN.STANDOFF_SCAN, BridgeFight.gunScanRadius)
    local stepping = BridgeFight.stepOwner == "gun" and BridgeFight.state == "step"
    local crowd = crowdDanger(S)
    local threat, d = nil, 999
    local function usable(z, maxD)
        if z == nil then return false end
        local ok = GF._.zsAlive(z) and GF._.zsHealth(z)
        local harmless = zsHarmless(z)
        local downed = false
        if BridgeFight.isKnockedDown ~= nil then
            local okDown, d = pcall(BridgeFight.isKnockedDown, z)
            if okDown then downed = d == true end
        end
        if not ok or harmless or downed then return false end
        return U.dist(body, z) <= maxD
    end
    local stepT = BridgeFight.stepTarget
    if stepping and usable(stepT, scan) then
        threat, d = stepT, U.dist(body, stepT)
    else
        local function pick(z, maxD)
            if usable(z, maxD) then
                local dd = U.dist(body, z)
                if dd < d then threat, d = z, dd end
            end
        end
        pick(BridgeGunfight.target, retreatAt)
        pick(S.pressThreat, retreatAt)
        pick(S.standThreat, GUN.PERSONAL_SPACE)
        if threat == nil and crowd then pick(S.standThreat, scan) end
    end
    if threat == nil then
        BridgeGunfight.standoffHoldAt = 0
        clearStandoffDetour()
        standoffStop()
        return false
    end
    local now = Bridge.time or 0
    if BridgeGunfight.standoffDetourUntil ~= nil then
        if standoffDetourTick(body, red, threat, mode, retreatAt, now) then return true end
    end
    if standoffMeleeEligible(body, S) then
        clearStandoffDetour()
        standoffStop()
        return false
    end
    if BridgeGunfight.reposition ~= nil then
        clearStandoffDetour()
        standoffStop()
        return false
    end

    local need = false
    if stepping then need = true
    elseif d <= retreatAt then need = true
    elseif crowd then need = true end
    if not need then
        BridgeGunfight.standoffHoldAt = 0
        clearStandoffDetour()
        standoffStop()
        return false
    end

    if not stepping and now < (BridgeGunfight.standoffHoldAt or 0) then
        standoffStop()
        return false
    end
    if d >= retreatAt then
        if not stepping and now < (BridgeGunfight.retreatHoldUntil or 0) then
            standoffStop()
            return false
        end
        if not stepping and now < (BridgeGunfight.standoffAt or 0) + GUN.RETREAT_REPLAN then
            standoffStop()
            return false
        end
    end

    local opts = {
        gun = true,
        scan = S,
        preferred = preferred,
        floor = retreatAt + 0.01,
        ceiling = ceiling,
        stopAt = retreatAt + GUN.RETREAT_EXIT_ADD,
        leashMult = GUN.STANDOFF_LEASH_MULT,
        stepMin = GUN.STEP_MIN,
        stepMax = GUN.STEP_MAX,
        stepScale = GUN.STEP_SCALE,
        allowShoot = true,
        flank = true,
        validTarget = function(z) return usable(z, scan) end,
    }
    local started = false
    pcall(function() started = BridgeFight.footStepGun(body, red, threat, mode, opts) == true end)
    if started then
        clearStandoffDetour()
        BridgeGunfight.standoffAt = now
        BridgeGunfight.standoffMoving = true
        BridgeGunfight.moving = true
        BridgeGunfight.state = "backstep"
        BridgeGunfight.info = string.format("backstep %.1f band %.1f-%.1f", d, retreatAt, ceiling)
        U.vlog(string.format("gun backstep d=%.1f retreat=%.1f preferred=%.1f floor=%.1f ceiling=%.1f crowd=%s",
            d, retreatAt, preferred, floor, ceiling, tostring(crowd)))
        return true
    end
    if not started and d <= retreatAt then
        if standoffDetourTick(body, red, threat, mode, retreatAt, now) then return true end
        if now >= (BridgeFight.stepReadyAt or 0)
                and tryEscapeClimb(body, red, threat, mode) then
            return true
        end
    end
    local after = 999
    pcall(function() after = U.dist(body, threat) end)
    BridgeGunfight.standoffSatisfied = after >= retreatAt
    BridgeGunfight.standoffHoldAt = now + GUN.RETREAT_REPLAN
    standoffStop()
    return false
end
