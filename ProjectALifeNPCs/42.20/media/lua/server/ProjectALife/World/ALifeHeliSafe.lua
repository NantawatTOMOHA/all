require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/World/ALifeHeliOrbit"

ProjectALife = ProjectALife or {}

local Orbit = ProjectALife.HeliOrbit

local Safe = {
    adapters = {},
    data = {
        sparedKinds = { drop = true },
        logGapMs = 8000,
        discTiles = 8,
        sampleStep = 2,
        clearanceM = 4,
        ropeMaxM = 17,
        maxLevels = 10,
        maxTries = 24,
        standoffs = { 1, 0.7, 1.4 },
        turns = { 0, 0.45, -0.45, 0.9, -0.9, 1.4, -1.4, 1.9, -1.9, 2.4, -2.4, 3.1416 },
        deferMaxS = 20,
        deferReasons = { unloaded = true, vehicle_lost = true },
        metresPerFloor = 2.44949,
    },
    metrics = { spared = 0, byNpc = 0, byPlayer = 0, byOther = 0, crashes = 0, dropCrashes = 0, deferred = 0,
        hoverClear = 0, hoverMoved = 0, hoverRaised = 0, hoverBlocked = 0, samples = 0 },
    crashWhy = {},
}
ProjectALife.HeliSafe = Safe

function Safe.reset()
    Safe.adapters = {}
    Safe.metrics = { spared = 0, byNpc = 0, byPlayer = 0, byOther = 0, crashes = 0, dropCrashes = 0, deferred = 0,
        hoverClear = 0, hoverMoved = 0, hoverRaised = 0, hoverBlocked = 0, samples = 0 }
    Safe.crashWhy = {}
end

function Safe.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled(name) == true
end

function Safe.log(line)
    if type(Safe.adapters.log) == "function" then return Safe.adapters.log(line) end
    print("[ALIFE-HELI] " .. tostring(line))
end

function Safe.dropMen(flight)
    local state = type(flight) == "table" and flight.drop or nil
    if type(state) ~= "table" or type(state.active) ~= "table" then return 0 end
    return #state.active
end

function Safe.protected(flight)
    if type(flight) ~= "table" or not Safe.on("helifix3_nocrash") then return false end
    local phase = flight.phase
    if phase == "crashing" or phase == "crashed" or phase == "done" then return false end
    if Safe.data.sparedKinds[flight.kind] == true then return true end
    return flight.rope == true or Safe.dropMen(flight) > 0
end

function Safe.state(flight)
    return string.format(" height=%.1f phase=%s kind=%s drop_men=%d rope=%s hp=%s", tonumber(flight.heightM) or 0, tostring(flight.phase),
        tostring(flight.kind), Safe.dropMen(flight), tostring(flight.rope == true), flight.hp ~= nil and string.format("%.0f", flight.hp) or "-")
end

function Safe.who(flight)
    if type(flight) ~= "table" or not Safe.on("helifix3_diag") then return "" end
    local hit = flight.lastHit
    if hit == nil then return " last_hit=none" .. Safe.state(flight) end
    return string.format(" last_hit=%s uid=%s gap=%s hits=%d spared=%d", hit.source, tostring(hit.uid or "-"),
        hit.gap ~= nil and string.format("%.0f", hit.gap) or "-", tonumber(flight.hitCount) or 0, tonumber(flight.spared) or 0) .. Safe.state(flight)
end

function Safe.noteHit(flight, source, detail, amount)
    local name = tostring(source)
    flight.hitCount = (flight.hitCount or 0) + 1
    flight.lastHit = { source = name, uid = type(detail) == "table" and detail.uid or nil, gap = type(detail) == "table" and tonumber(detail.gap) or nil,
        amount = amount }
    local m = Safe.metrics
    if name == "npc" then m.byNpc = m.byNpc + 1
    elseif name == "player" then m.byPlayer = m.byPlayer + 1
    else m.byOther = m.byOther + 1 end
end

function Safe.spare(flight, source, detail, now)
    if source == "player" or not Safe.protected(flight) then return false end
    now = tonumber(now) or 0
    Safe.metrics.spared = Safe.metrics.spared + 1
    flight.spared = (flight.spared or 0) + 1
    if Safe.on("helifix3_diag") and (flight.sparedLogAt == nil or now - flight.sparedLogAt >= Safe.data.logGapMs) then
        flight.sparedLogAt = now
        Safe.log(string.format("helicopter spared: flight=%s by %s uid=%s gap=%s count=%d%s", tostring(flight.id), tostring(source),
            tostring(type(detail) == "table" and detail.uid or "-"),
            type(detail) == "table" and detail.gap ~= nil and string.format("%.0f", tonumber(detail.gap) or 0) or "-", flight.spared, Safe.state(flight)))
    end
    return true
end

function Safe.noteCrash(flight, why)
    if type(flight) ~= "table" then return false end
    local name = tostring(why or "crash")
    Safe.metrics.crashes = Safe.metrics.crashes + 1
    Safe.crashWhy[name] = (Safe.crashWhy[name] or 0) + 1
    if flight.kind == "drop" then Safe.metrics.dropCrashes = Safe.metrics.dropCrashes + 1 end
    if Safe.on("helifix3_diag") then
        Safe.log(string.format("helicopter entered a crash state: flight=%s why=%s%s", tostring(flight.id), name, Safe.who(flight)))
    end
    return true
end

function Safe.deferGone(flight, reason, now)
    if type(flight) ~= "table" or not Safe.on("helifix3_nocrash") then return false end
    if Safe.data.deferReasons[reason] ~= true or flight.kind ~= "drop" or Safe.dropMen(flight) == 0 then return false end
    now = tonumber(now) or 0
    flight.deferFrom = flight.deferFrom or now
    if now - flight.deferFrom > Safe.data.deferMaxS * 1000 then return false end
    Safe.metrics.deferred = Safe.metrics.deferred + 1
    if flight.deferLogged ~= true then
        flight.deferLogged = true
        if Safe.on("helifix3_diag") then
            Safe.log(string.format("helicopter kept for the rappel: flight=%s would leave for %s%s", tostring(flight.id), tostring(reason), Safe.state(flight)))
        end
    end
    return true
end

function Safe.square(x, y, z)
    if type(Safe.adapters.square) == "function" then return Safe.adapters.square(x, y, z) end
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    return cell:getGridSquare(x, y, z)
end

function Safe.levels(x, y)
    local top = 0
    for z = 1, Safe.data.maxLevels do
        if Safe.square(x, y, z) == nil then break end
        top = z
    end
    return top
end

function Safe.required(x, y)
    local d = Safe.data
    local worst, r = 0, d.discTiles
    local fx, fy = math.floor(x), math.floor(y)
    for dx = -r, r, d.sampleStep do
        for dy = -r, r, d.sampleStep do
            if dx * dx + dy * dy <= r * r then
                Safe.metrics.samples = Safe.metrics.samples + 1
                local top = Safe.levels(fx + dx, fy + dy)
                if top > worst then worst = top end
            end
        end
    end
    if worst <= 0 then return 0, 0 end
    return worst * d.metresPerFloor + d.clearanceM, worst
end

function Safe.pickHover(flight, cx, cy, bearing, mayRaise)
    if type(flight) ~= "table" or not Safe.on("helifix3_hover") then return false end
    local d = Safe.data
    local hoverM = flight.dropHeightM or Orbit.settings.dropHeightM
    local base = flight.standoff or Orbit.settings.dropStandoff
    local best, bestNeed, tried, found = nil, nil, 0, false
    for _, turn in ipairs(d.turns) do
        for _, mul in ipairs(d.standoffs) do
            if not found and tried < d.maxTries then
                tried = tried + 1
                local x = cx + math.cos(bearing + turn) * base * mul
                local y = cy + math.sin(bearing + turn) * base * mul
                local need = Safe.required(x, y)
                if best == nil or need < bestNeed then best, bestNeed = { x = x, y = y, turn = turn, mul = mul }, need end
                if need <= hoverM then found = true end
            end
        end
    end
    if best == nil then return false end
    local fromX, fromY = flight.hoverX, flight.hoverY
    local moved = best.turn ~= 0 or best.mul ~= 1
    flight.hoverX, flight.hoverY = best.x, best.y
    local result = "clear"
    if bestNeed > hoverM then
        if mayRaise ~= false and bestNeed <= d.ropeMaxM then
            flight.dropHeightM = math.ceil(bestNeed)
            result = "raised"
            Safe.metrics.hoverRaised = Safe.metrics.hoverRaised + 1
        else
            flight.hoverBlocked = true
            result = "blocked"
            Safe.metrics.hoverBlocked = Safe.metrics.hoverBlocked + 1
        end
    elseif moved then
        result = "moved"
        Safe.metrics.hoverMoved = Safe.metrics.hoverMoved + 1
    else
        Safe.metrics.hoverClear = Safe.metrics.hoverClear + 1
    end
    flight.hoverResult = result
    if result ~= "clear" and Safe.on("helifix3_diag") then
        Safe.log(string.format("drop hover point: flight=%s %s from=%.0f,%.0f to=%.0f,%.0f need=%.1fm hover=%.1fm tried=%d", tostring(flight.id), result,
            tonumber(fromX) or 0, tonumber(fromY) or 0, best.x, best.y, bestNeed, tonumber(flight.dropHeightM) or hoverM, tried))
    end
    return true
end

function Safe.qa()
    local m = Safe.metrics
    local whys = {}
    for name, count in pairs(Safe.crashWhy) do whys[#whys + 1] = name .. ":" .. count end
    table.sort(whys)
    return string.format("heli safe qa: spared=%d hitsByNpc=%d hitsByPlayer=%d hitsByOther=%d crashes=%d dropCrashes=%d why=%s deferred=%d hover=clear:%d/moved:%d/raised:%d/blocked:%d samples=%d",
        m.spared, m.byNpc, m.byPlayer, m.byOther, m.crashes, m.dropCrashes, #whys > 0 and table.concat(whys, ",") or "-", m.deferred,
        m.hoverClear, m.hoverMoved, m.hoverRaised, m.hoverBlocked, m.samples)
end

return Safe
