require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Shells/ALifeWounds"
require "ProjectALife/Combat/ALifeBlood"

ProjectALife = ProjectALife or {}

local Gore = {
    row = "gore_death_blood",
    poolRow = "gore_floor_pool",
    trailRow = "gore_trail",
    prefKey = "goreLevel",
    defaultLevel = "ultra",
    order = { "off", "normal", "high", "ultra" },
    levels = {
        off = { rank = 0, stain = 0, burst = 0, extra = 0, wall = 0, floorBig = 0, pool = 0, corpse = 0, corpseBlood = 0,
            largePct = 0, smallPct = 0, trailMinMs = 0, trailMaxMs = 0 },
        normal = { rank = 1, stain = 3, burst = 3, extra = 1, wall = 1, floorBig = 1, pool = 1, corpse = 1, corpseBlood = 0.5,
            largePct = 15, smallPct = 40, trailMinMs = 2000, trailMaxMs = 3000 },
        high = { rank = 2, stain = 5, burst = 6, extra = 2, wall = 2, floorBig = 1, pool = 3, corpse = 1, corpseBlood = 0.8,
            largePct = 30, smallPct = 30, trailMinMs = 3000, trailMaxMs = 4500 },
        ultra = { rank = 3, stain = 8, burst = 10, extra = 4, wall = 3, floorBig = 2, pool = 6, corpse = 1, corpseBlood = 1,
            largePct = 45, smallPct = 15, trailMinMs = 3000, trailMaxMs = 6000 },
    },
    partOrder = { "Torso_Upper", "Head", "Neck", "Torso_Lower", "UpperArm_R", "UpperArm_L", "UpperLeg_L", "UpperLeg_R",
        "ForeArm_R", "ForeArm_L", "Groin", "LowerLeg_L", "LowerLeg_R", "Back", "Hand_R", "Hand_L" },
    zoneParts = {
        head = { "Head", "Neck" },
        neck = { "Neck", "Head" },
        throat = { "Neck", "Head" },
        torso = { "Torso_Upper", "Torso_Lower" },
        body = { "Torso_Upper", "Torso_Lower" },
        gut = { "Torso_Lower", "Groin" },
        limb = { "UpperLeg_L", "UpperLeg_R", "LowerLeg_L", "LowerLeg_R" },
    },
    zoneClass = { head = "head", neck = "head", throat = "head", torso = "torso", body = "torso", gut = "torso", limb = "limb" },
    extras = {
        head = { near = 80, far = 260, largePct = 70 },
        torso = { near = 20, far = 110, largePct = 45 },
        limb = { near = 30, far = 130, largePct = 30 },
    },
    wallCounts = { 3, 4, 5 },
    settings = {
        perDeathCap = 40,
        perSecondBudget = 120,
        perTick = 16,
        queueMax = 600,
        trailStepMs = 500,
        trailRepeatMs = 15000,
        downFraction = 0.25,
        corpseDelayMs = 150,
        corpseRetryMs = 250,
        corpseTries = 6,
        wallChance = 0.3,
        burstNear = 30,
        burstFar = 200,
        directedPercent = 70,
    },
    metrics = { deaths = 0, splats = 0, walls = 0, stains = 0, bigPools = 0, corpses = 0, trailSteps = 0, trails = 0,
        queued = 0, dropped = 0, skippedOff = 0, skippedUnloaded = 0, skippedCap = 0, wallSkippedServer = 0,
        corpseMissing = 0, skippedBudget = 0, faults = 0 },
    window = { at = 0, used = 0 },
    queue = {},
    head = 1,
    tail = 0,
    later = {},
    trails = {},
    hits = setmetatable({}, { __mode = "k" }),
    used = setmetatable({}, { __mode = "k" }),
    done = setmetatable({}, { __mode = "k" }),
    stained = setmetatable({}, { __mode = "k" }),
    trailOf = setmetatable({}, { __mode = "k" }),
    trailAt = setmetatable({}, { __mode = "k" }),
    corpses = setmetatable({}, { __mode = "k" }),
    runners = {},
}
ProjectALife.Gore = Gore

local function nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

local function roll(limit)
    if type(ZombRand) == "function" and limit > 0 then return ZombRand(limit) end
    return 0
end

function Gore.reset()
    Gore.window.at, Gore.window.used = 0, 0
    Gore.queue, Gore.head, Gore.tail = {}, 1, 0
    Gore.later, Gore.trails = {}, {}
    for key in pairs(Gore.metrics) do Gore.metrics[key] = 0 end
end

function Gore.rank(name)
    if type(name) ~= "string" then return nil end
    local row = Gore.levels[name]
    if row == nil then return nil end
    return row.rank
end

function Gore.lower(name, steps)
    local rank = (Gore.rank(name) or 0) - steps
    if rank < 0 then rank = 0 end
    return Gore.order[rank + 1]
end

function Gore.rowOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Gore.pref()
    local prefs = ProjectALife.UI2Prefs
    if type(prefs) ~= "table" or type(prefs.get) ~= "function" then return nil end
    local ok, value = pcall(prefs.get, Gore.prefKey)
    if ok and Gore.rank(value) ~= nil then return value end
    return nil
end

function Gore.streamer()
    local streamer = ProjectALife.StreamerMode
    if type(streamer) ~= "table" or type(streamer.on) ~= "function" then return false end
    local ok, on = pcall(streamer.on)
    return ok and on == true
end

function Gore.levelName()
    if not Gore.rowOn(Gore.row) then return "off" end
    local steps = 0
    local blood = ProjectALife.Blood
    if type(blood) == "table" then
        if type(blood.active) == "function" and not blood.active() then return "off" end
        if type(blood.levelScale) == "function" then
            local scale = blood.levelScale()
            if scale <= 0 then return "off" end
            if scale < 1 then steps = steps + 1 end
        end
    end
    local name = Gore.defaultLevel
    local pref = Gore.pref()
    if pref ~= nil and Gore.rank(pref) < Gore.rank(name) then name = pref end
    if Gore.streamer() then steps = steps + 1 end
    return Gore.lower(name, steps)
end

function Gore.level()
    local name = Gore.levelName()
    local row = Gore.levels[name]
    if row == nil or row.rank <= 0 then return nil, "off" end
    return row, name
end

function Gore.decals()
    local blood = ProjectALife.Blood
    if type(blood) == "table" and type(blood.decalsOff) == "function" and blood.decalsOff() then return false end
    return true
end

function Gore.cell()
    if type(getCell) ~= "function" then return nil end
    return getCell()
end

function Gore.squareAt(x, y, z)
    local cell = Gore.cell()
    if cell == nil or type(cell.getGridSquare) ~= "function" then return nil end
    return cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z))
end

function Gore.squareOf(shell)
    if shell == nil or type(shell.getCurrentSquare) ~= "function" then return nil end
    local ok, square = pcall(shell.getCurrentSquare, shell)
    if ok and square ~= nil then return square end
    local read, x, y, z = pcall(function() return shell:getX(), shell:getY(), shell:getZ() end)
    if read and x ~= nil then return Gore.squareAt(x, y, z) end
    return nil
end

function Gore.away(attacker, target)
    if attacker == nil or target == nil then return nil, nil end
    if type(attacker.getX) ~= "function" or type(target.getX) ~= "function" then return nil, nil end
    local dx, dy
    local ok = pcall(function()
        dx = target:getX() - attacker:getX()
        dy = target:getY() - attacker:getY()
    end)
    if not ok or dx == nil or dy == nil then return nil, nil end
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.05 then return nil, nil end
    return dx / length, dy / length
end

function Gore.spend(shell)
    local used = Gore.used[shell] or 0
    if used >= Gore.settings.perDeathCap then
        Gore.metrics.skippedCap = Gore.metrics.skippedCap + 1
        return false
    end
    Gore.used[shell] = used + 1
    return true
end

function Gore.room(now, count)
    local window = Gore.window
    if now < window.at or now - window.at >= 1000 then window.at, window.used = now, 0 end
    return window.used + count <= Gore.settings.perSecondBudget
end

function Gore.pickType(largePct, smallPct)
    local pick = roll(100)
    if pick < largePct then return 16 + roll(5) end
    if pick < largePct + (100 - largePct) * smallPct / 100 then return roll(8) end
    return 8 + roll(8)
end

function Gore.inside(square, value, axis)
    local blood = ProjectALife.Blood
    if type(blood) == "table" and type(blood.inside) == "function" then return blood.inside(square, value, axis) end
    local low = square:getX()
    if axis == "y" then low = square:getY() end
    if value < low + 0.1 then return low + 0.1 end
    if value > low + 0.9 then return low + 0.9 end
    return value
end

function Gore.reach(home, square)
    local blood = ProjectALife.Blood
    if type(blood) == "table" and type(blood.reach) == "function" then return blood.reach(home, square) end
    return square == home
end

function Gore.partList(zone)
    local list, seen = {}, {}
    local first = Gore.zoneParts[tostring(zone)]
    if type(first) == "table" then
        for index = 1, #first do
            list[#list + 1] = first[index]
            seen[first[index]] = true
        end
    end
    for index = 1, #Gore.partOrder do
        local name = Gore.partOrder[index]
        if not seen[name] then list[#list + 1] = name end
    end
    return list
end

function Gore.defer(job, atMs)
    job.notBefore = atMs
    Gore.later[#Gore.later + 1] = job
end

function Gore.releaseLater(now)
    local list = Gore.later
    if #list == 0 then return 0 end
    local keep, moved = {}, 0
    for index = 1, #list do
        local job = list[index]
        if now >= job.notBefore then
            Gore.enqueue(job, now)
            moved = moved + 1
        else
            keep[#keep + 1] = job
        end
    end
    Gore.later = keep
    return moved
end

function Gore.enqueue(job, now)
    if Gore.tail - Gore.head + 1 >= Gore.settings.queueMax then
        Gore.metrics.dropped = Gore.metrics.dropped + 1
        return false
    end
    Gore.tail = Gore.tail + 1
    Gore.queue[Gore.tail] = job
    Gore.metrics.queued = Gore.metrics.queued + 1
    return true
end

function Gore.submit(job, now)
    if Gore.tail < Gore.head and Gore.room(now, 1) then return Gore.run(job, now) end
    return Gore.enqueue(job, now)
end

function Gore.run(job, now)
    local runner = Gore.runners[job.kind]
    if runner == nil then return false end
    local ok, made = pcall(runner, job, now)
    if not ok then
        Gore.metrics.faults = Gore.metrics.faults + 1
        Gore.metrics.lastFault = tostring(made)
        return false
    end
    if made == true then Gore.window.used = Gore.window.used + 1 end
    return made == true
end

function Gore.runners.decal(job, now)
    local square = Gore.squareAt(job.x, job.y, job.z)
    if square == nil or type(square.getChunk) ~= "function" then
        Gore.metrics.skippedUnloaded = Gore.metrics.skippedUnloaded + 1
        return false
    end
    local chunk = square:getChunk()
    if chunk == nil or type(chunk.addBloodSplat) ~= "function" then
        Gore.metrics.skippedUnloaded = Gore.metrics.skippedUnloaded + 1
        return false
    end
    chunk:addBloodSplat(job.x, job.y, job.z, job.type)
    Gore.metrics.splats = Gore.metrics.splats + 1
    return true
end

function Gore.runners.big(job, now)
    local shell = job.shell
    if shell ~= nil and type(shell.splatBloodFloorBig) == "function" and type(shell.getCurrentSquare) == "function" then
        local square = shell:getCurrentSquare()
        if square ~= nil and type(square.getChunk) == "function" and square:getChunk() ~= nil then
            shell:splatBloodFloorBig()
            Gore.metrics.bigPools = Gore.metrics.bigPools + 1
            return true
        end
    end
    return Gore.runners.decal(job, now)
end

function Gore.runners.wall(job, now)
    if type(isServer) == "function" and isServer() == true then
        Gore.metrics.wallSkippedServer = Gore.metrics.wallSkippedServer + 1
        return false
    end
    local square = Gore.squareAt(job.x, job.y, job.z)
    if square == nil or type(square.splatBlood) ~= "function" then
        Gore.metrics.skippedUnloaded = Gore.metrics.skippedUnloaded + 1
        return false
    end
    square:splatBlood(job.count, Gore.settings.wallChance)
    Gore.metrics.walls = Gore.metrics.walls + 1
    return true
end

function Gore.runners.stain(job, now)
    local shell = job.shell
    if shell == nil or type(shell.addBlood) ~= "function" or BloodBodyPartType == nil then return false end
    local part = BloodBodyPartType[job.part]
    if part == nil then return false end
    shell:addBlood(part, false, true, false)
    Gore.metrics.stains = Gore.metrics.stains + 1
    return true
end

function Gore.paintCorpse(body, value)
    if BloodBodyPartType == nil then return 0 end
    local painted = 0
    local visual
    if type(body.getHumanVisual) == "function" then visual = body:getHumanVisual() end
    local worn
    if type(body.getWornItems) == "function" then worn = body:getWornItems() end
    for index = 1, #Gore.partOrder do
        local part = BloodBodyPartType[Gore.partOrder[index]]
        if part ~= nil then
            if visual ~= nil and type(visual.setBlood) == "function" then
                visual:setBlood(part, value)
                painted = painted + 1
            end
            if worn ~= nil and type(worn.size) == "function" then
                for slot = 0, worn:size() - 1 do
                    local entry = worn:get(slot)
                    local item = nil
                    if entry ~= nil and type(entry.getItem) == "function" then item = entry:getItem() end
                    if item ~= nil and type(item.setBlood) == "function" then item:setBlood(part, value) end
                end
            end
        end
    end
    return painted
end

function Gore.runners.corpse(job, now)
    local square = Gore.squareAt(job.x, job.y, job.z)
    if square == nil or type(square.getDeadBody) ~= "function" then
        Gore.metrics.skippedUnloaded = Gore.metrics.skippedUnloaded + 1
        return false
    end
    local body = square:getDeadBody()
    if body == nil then
        job.tries = (job.tries or 1) - 1
        if job.tries > 0 then
            Gore.defer(job, now + Gore.settings.corpseRetryMs)
        else
            Gore.metrics.corpseMissing = Gore.metrics.corpseMissing + 1
        end
        return false
    end
    if Gore.corpses[body] == true then return false end
    Gore.corpses[body] = true
    local painted = Gore.paintCorpse(body, job.value)
    if painted <= 0 then return false end
    Gore.metrics.corpses = Gore.metrics.corpses + 1
    return true
end

function Gore.stainShell(shell, level, hit)
    if shell == nil or level == nil or Gore.stained[shell] == true then return 0 end
    Gore.stained[shell] = true
    local list = Gore.partList(type(hit) == "table" and hit.zone or nil)
    local made = 0
    local now = nowMs()
    for index = 1, level.stain do
        local name = list[index]
        if name == nil then break end
        if not Gore.room(now, 1) then
            Gore.metrics.skippedBudget = Gore.metrics.skippedBudget + 1
            break
        end
        if not Gore.spend(shell) then break end
        if Gore.run({ kind = "stain", shell = shell, part = name }, now) then made = made + 1 end
    end
    if made > 0 and type(shell.resetModelNextFrame) == "function" then pcall(shell.resetModelNextFrame, shell) end
    return made
end

function Gore.scatter(home, x, y, dx, dy, near, far, largePct, smallPct)
    local distance = (near + roll(far - near + 1)) / 100
    local px, py
    if dx ~= nil and roll(100) < Gore.settings.directedPercent then
        local lateral = (roll(121) - 60) / 100
        px = x + dx * distance - dy * lateral
        py = y + dy * distance + dx * lateral
    else
        local rx, ry = roll(2001) / 1000 - 1, roll(2001) / 1000 - 1
        local length = math.sqrt(rx * rx + ry * ry)
        if length < 0.05 then rx, ry, length = 1, 0, 1 end
        px = x + rx / length * distance
        py = y + ry / length * distance
    end
    local square = home
    local fx, fy = math.floor(px), math.floor(py)
    if fx ~= home:getX() or fy ~= home:getY() then
        local other = Gore.squareAt(fx, fy, home:getZ())
        if other == nil then
            Gore.metrics.skippedUnloaded = Gore.metrics.skippedUnloaded + 1
            return nil
        end
        if Gore.reach(home, other) then square = other end
    end
    return { kind = "decal", x = Gore.inside(square, px, "x"), y = Gore.inside(square, py, "y"), z = home:getZ(),
        type = Gore.pickType(largePct, smallPct) }
end

function Gore.planPool(shell, level, home, x, y, now)
    for _ = 1, level.floorBig do
        if not Gore.spend(shell) then return end
        Gore.submit({ kind = "big", shell = shell, x = x, y = y, z = home:getZ(), type = 16 + roll(5) }, now)
    end
    for _ = 1, level.pool do
        if not Gore.spend(shell) then return end
        local px = Gore.inside(home, x + (roll(71) - 35) / 100, "x")
        local py = Gore.inside(home, y + (roll(71) - 35) / 100, "y")
        Gore.submit({ kind = "decal", x = px, y = py, z = home:getZ(), type = 16 + roll(5) }, now)
    end
end

function Gore.planBurst(shell, level, home, x, y, dx, dy, now)
    local s = Gore.settings
    for _ = 1, level.burst do
        local job = Gore.scatter(home, x, y, dx, dy, s.burstNear, s.burstFar, level.largePct, level.smallPct)
        if job ~= nil then
            if not Gore.spend(shell) then return end
            Gore.submit(job, now)
        end
    end
end

function Gore.planExtra(shell, level, home, x, y, dx, dy, hit, now)
    local zone = ""
    if type(hit) == "table" then zone = tostring(hit.zone) end
    local spec = Gore.extras[Gore.zoneClass[zone] or "torso"]
    for _ = 1, level.extra do
        local job = Gore.scatter(home, x, y, dx, dy, spec.near, spec.far, spec.largePct, level.smallPct)
        if job ~= nil then
            if not Gore.spend(shell) then return end
            Gore.submit(job, now)
        end
    end
end

function Gore.planWalls(shell, level, home, now)
    for index = 1, level.wall do
        if not Gore.spend(shell) then return end
        local count = Gore.wallCounts[index] or Gore.wallCounts[#Gore.wallCounts]
        Gore.submit({ kind = "wall", x = home:getX(), y = home:getY(), z = home:getZ(), count = count }, now)
    end
end

function Gore.onDeath(shell)
    if shell == nil or Gore.done[shell] == true then return false end
    local wounds = ProjectALife.Wounds
    if wounds == nil or type(wounds.isNpcShell) ~= "function" or not wounds.isNpcShell(shell) then return false end
    local level, name = Gore.level()
    if level == nil then
        Gore.metrics.skippedOff = Gore.metrics.skippedOff + 1
        return false
    end
    local home = Gore.squareOf(shell)
    if home == nil then
        Gore.metrics.skippedUnloaded = Gore.metrics.skippedUnloaded + 1
        return false
    end
    Gore.done[shell] = true
    local now = nowMs()
    local hit = Gore.hits[shell]
    Gore.hits[shell] = nil
    local x, y = shell:getX(), shell:getY()
    local dx, dy
    if type(hit) == "table" then dx, dy = hit.dx, hit.dy end
    Gore.stainShell(shell, level, hit)
    if Gore.decals() then
        if Gore.rowOn(Gore.poolRow) then Gore.planPool(shell, level, home, x, y, now) end
        Gore.planBurst(shell, level, home, x, y, dx, dy, now)
        Gore.planExtra(shell, level, home, x, y, dx, dy, hit, now)
        Gore.planWalls(shell, level, home, now)
    end
    if level.corpse > 0 and Gore.spend(shell) then
        Gore.defer({ kind = "corpse", x = x, y = y, z = home:getZ(), value = level.corpseBlood,
            tries = Gore.settings.corpseTries }, now + Gore.settings.corpseDelayMs)
    end
    Gore.metrics.deaths = Gore.metrics.deaths + 1
    Gore.metrics.lastLevel = name
    return true
end

function Gore.startTrail(shell, level, now)
    if level == nil or level.trailMaxMs <= 0 or not Gore.rowOn(Gore.trailRow) then return false end
    if Gore.trailOf[shell] ~= nil then return false end
    local last = Gore.trailAt[shell]
    if last ~= nil and now >= last and now - last < Gore.settings.trailRepeatMs then return false end
    local length = level.trailMinMs + roll(level.trailMaxMs - level.trailMinMs + 1)
    local entry = { shell = shell, untilMs = now + length, nextMs = now, level = level }
    Gore.trails[#Gore.trails + 1] = entry
    Gore.trailOf[shell], Gore.trailAt[shell] = entry, now
    Gore.metrics.trails = Gore.metrics.trails + 1
    return true
end

function Gore.noteHit(attacker, target, zone, remaining, maximum, now, weapon, attack)
    if target == nil then return false end
    local wounds = ProjectALife.Wounds
    if wounds == nil or type(wounds.isNpcShell) ~= "function" or not wounds.isNpcShell(target) then return false end
    local entry = Gore.hits[target]
    if entry == nil then
        entry = {}
        Gore.hits[target] = entry
    end
    entry.zone, entry.kind = tostring(zone), tostring(attack)
    local dx, dy = Gore.away(attacker, target)
    if dx ~= nil then entry.dx, entry.dy = dx, dy end
    local left = tonumber(remaining)
    local limit = tonumber(maximum) or 0
    if left == nil then return true end
    local fatal = left <= 0
    local downed = limit > 0 and left > 0 and left <= limit * Gore.settings.downFraction
    if not fatal and not downed then return true end
    local level = Gore.level()
    if level == nil then return true end
    if fatal then Gore.stainShell(target, level, entry) end
    Gore.startTrail(target, level, nowMs())
    return true
end

function Gore.stepTrail(entry, now)
    local shell = entry.shell
    if shell == nil then return false end
    if type(shell.isDead) == "function" and shell:isDead() == true then return false end
    local read, x, y, z = pcall(function() return shell:getX(), shell:getY(), shell:getZ() end)
    if not read or x == nil then return false end
    local square = Gore.squareAt(x, y, z)
    if square == nil then
        Gore.metrics.skippedUnloaded = Gore.metrics.skippedUnloaded + 1
        return true
    end
    if not Gore.spend(shell) then return false end
    local level = entry.level
    Gore.submit({ kind = "decal", x = Gore.inside(square, x, "x"), y = Gore.inside(square, y, "y"), z = math.floor(z),
        type = Gore.pickType(level.largePct, level.smallPct) }, now)
    Gore.metrics.trailSteps = Gore.metrics.trailSteps + 1
    return true
end

function Gore.tickTrails(now)
    local list = Gore.trails
    for index = #list, 1, -1 do
        local entry = list[index]
        local alive = now < entry.untilMs
        if alive and now >= entry.nextMs then
            entry.nextMs = now + Gore.settings.trailStepMs
            alive = Gore.stepTrail(entry, now)
        end
        if not alive then
            if Gore.trailOf[entry.shell] == entry then Gore.trailOf[entry.shell] = nil end
            table.remove(list, index)
        end
    end
end

function Gore.pump(now)
    local ran = 0
    while Gore.head <= Gore.tail and ran < Gore.settings.perTick and Gore.room(now, 1) do
        local job = Gore.queue[Gore.head]
        Gore.queue[Gore.head] = nil
        Gore.head = Gore.head + 1
        Gore.run(job, now)
        ran = ran + 1
    end
    if Gore.head > Gore.tail then Gore.head, Gore.tail = 1, 0 end
    return ran
end

function Gore.tick(now)
    if Gore.tail < Gore.head and #Gore.later == 0 and #Gore.trails == 0 then return 0 end
    now = tonumber(now) or nowMs()
    Gore.releaseLater(now)
    Gore.tickTrails(now)
    return Gore.pump(now)
end

function Gore.install()
    local blood = ProjectALife.Blood
    if type(blood) ~= "table" or blood.goreHooked == true then return false end
    local hit, dead = blood.onHit, blood.onDeath
    if type(hit) ~= "function" or type(dead) ~= "function" then return false end
    blood.goreHooked = true
    blood.onHit = function(attacker, target, zone, remaining, maximum, now, weapon, attack)
        pcall(Gore.noteHit, attacker, target, zone, remaining, maximum, now, weapon, attack)
        return hit(attacker, target, zone, remaining, maximum, now, weapon, attack)
    end
    blood.onDeath = function(shell)
        pcall(Gore.onDeath, shell)
        return dead(shell)
    end
    return true
end

function Gore.register()
    if Gore.registered == true or type(Events) ~= "table" then return false end
    Gore.registered = true
    local function onTick()
        local ok, fault = pcall(Gore.tick)
        if not ok then
            Gore.metrics.faults = Gore.metrics.faults + 1
            Gore.metrics.lastFault = tostring(fault)
        end
    end
    local handlers = ProjectALife.Handlers
    if handlers ~= nil and type(handlers.add) == "function" then handlers.add("OnTick", "ALifeGore", onTick)
    elseif Events.OnTick ~= nil then Events.OnTick.Add(onTick) end
    return true
end

Gore.install()
Gore.register()

return Gore
