-- Zombie crowd: the real zombies (not A-Life NPC bodies) round someone, and whether a player's aim is on one of them.
-- Aim calm asks it where the NPC's aim checks run (the server or single player for A-Life's ThreatWatch and AimWatch, the
-- machine running the NPC's AI for its stances and encounter barks); Standing asks it on the server or in single player
-- when a hit lands. A dedicated server has the zombies round its players loaded (getCell():getZombieList(): A-Life's own
-- zombie cover for aims and shots, HostileAct.zombieNearer, reads the same list there), so each machine measures for itself.
-- Where it is loaded, the zombies come from A-Life's own snapshot of that list (Perception.snapshotFor: rebuilt at most
-- every 200 ms for its senses, NPC bodies and other mods' NPCs left out, positions already read), so a question costs a
-- pass over plain tables. Without it, the whole list is walked for the question, x and y first and the rest only for the
-- zombies inside the square round the spot: no cap, which on a busy server could miss the very zombies on the victim.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local C = J.ZombieCrowd or { bodyHalfWidth = 0.35 }
J.ZombieCrowd = C

local function xyz(object)
    local okX, x = J.call(object, "getX")
    local okY, y = J.call(object, "getY")
    local _, z = J.call(object, "getZ")
    if not okX or not okY or not tonumber(x) or not tonumber(y) then return nil end
    return x, y, tonumber(z) or 0
end
C.xyz = xyz

-- A-Life's zombie snapshot rows ({ body, x, y, z }, reused by A-Life from one build to the next: read, never kept), or nil.
function C.snapshot(now)
    local perception = ProjectALife and ProjectALife.Perception
    if type(perception) ~= "table" or type(perception.snapshotFor) ~= "function" then return nil end
    local ok, snap = pcall(perception.snapshotFor, now)
    if not ok or type(snap) ~= "table" or type(snap.bodies) ~= "table" then return nil end
    return snap.bodies
end

-- Real zombies within radius tiles of (x, y) on floor z: how many, the nearest one's distance, and { x, y, z } for each.
function C.near(x, y, z, radius, now)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return 0, nil, {} end
    now = tonumber(now) or J.nowMs()
    local floor, r2 = J.floorOf(z), radius * radius
    local found, nearest = {}, nil
    local function take(zx, zy, zz, body, npcChecked)
        local d2 = (zx - x) ^ 2 + (zy - y) ^ 2
        if d2 > r2 or J.floorOf(zz) ~= floor then return end
        local _, dead = J.call(body, "isDead")
        if dead == true or (not npcChecked and J.shellUid(body) ~= nil) then return end
        found[#found + 1] = { x = zx, y = zy, z = zz }
        local d = math.sqrt(d2)
        if nearest == nil or d < nearest then nearest = d end
    end
    local rows = C.snapshot(now)
    if rows ~= nil then
        for _, row in ipairs(rows) do
            local zx, zy = tonumber(row.x), tonumber(row.y)
            if zx ~= nil and zy ~= nil and math.abs(zx - x) <= radius and math.abs(zy - y) <= radius then
                take(zx, zy, tonumber(row.z) or 0, row.body, true)
            end
        end
        return #found, nearest, found
    end
    local okCell, cell = false, nil
    if type(getCell) == "function" then okCell, cell = pcall(getCell) end
    local _, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(list, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, body = J.call(list, "get", i)
        local okX, zx = J.call(body, "getX")
        local okY, zy = J.call(body, "getY")
        if okX and okY and tonumber(zx) and tonumber(zy) and math.abs(zx - x) <= radius and math.abs(zy - y) <= radius then
            local _, zz = J.call(body, "getZ")
            take(zx, zy, tonumber(zz) or 0, body, false)
        end
    end
    return #found, nearest, found
end

-- Is the player's aim on one of these rows: within reach tiles of them, on their floor, inside slackDegrees either side of
-- where they face plus the body's width at that distance (A-Life's own aim test, ThreatWatch.aimedAt)? With a target (tx,
-- ty: the NPC), a zombie counts only when it's nearer to the player than the target, or nearer to the line of the aim: a
-- zombie behind someone the player has their sights on is no excuse.
function C.inLine(player, rows, slackDegrees, reach, tx, ty)
    local px, py, pz = xyz(player)
    local _, dir = J.call(player, "getForwardDirection")
    local _, fx = J.call(dir, "getX")
    local _, fy = J.call(dir, "getY")
    fx, fy = tonumber(fx), tonumber(fy)
    if px == nil or fx == nil or fy == nil then return false end
    local length = math.sqrt(fx * fx + fy * fy)
    if length < 0.001 then return false end
    local targetD, targetCos
    tx, ty = tonumber(tx), tonumber(ty)
    if tx ~= nil and ty ~= nil then
        targetD = math.sqrt((tx - px) ^ 2 + (ty - py) ^ 2)
        targetCos = targetD >= 0.1 and ((tx - px) * fx + (ty - py) * fy) / (targetD * length) or 1
    end
    local floor = J.floorOf(pz)
    for _, row in ipairs(rows or {}) do
        local dx, dy = row.x - px, row.y - py
        local d = math.sqrt(dx * dx + dy * dy)
        if d >= 0.1 and d <= reach and J.floorOf(row.z) == floor then
            local allowed = math.min(180, slackDegrees + math.deg(math.atan(C.bodyHalfWidth / d)))
            local cos = (dx * fx + dy * fy) / (d * length)
            if cos >= math.cos(math.rad(allowed)) and (targetD == nil or d < targetD or cos > targetCos) then return true end
        end
    end
    return false
end

return C
