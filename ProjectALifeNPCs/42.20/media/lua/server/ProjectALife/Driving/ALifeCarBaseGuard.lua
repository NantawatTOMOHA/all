require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

if ProjectALife.CarBaseGuard ~= nil then return ProjectALife.CarBaseGuard end

local G = {
    adapters = {},
    settings = { radius = 40, step = 2, viewTiles = 60, coneCos = 0.3 },
    metrics = { refused = 0, trimmed = 0, passRefused = 0, distRefused = 0, viewRefused = 0 },
}
ProjectALife.CarBaseGuard = G

function G.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("cars_no_base_spawn") == true
end

function G.radius()
    local vars = G.adapters.vars
    if vars == nil and type(SandboxVars) == "table" then vars = SandboxVars.ALife end
    local value
    if type(vars) == "table" then value = tonumber(vars.Cars_BaseKeepOutTiles) end
    if value == nil then value = G.settings.radius end
    if value < 0 then value = 0 end
    return value
end

function G.occupiedIgnored()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("cars8_base_occupied") == true
end

function G.settled(list)
    if not G.occupiedIgnored() then return list end
    local out = {}
    for _, base in ipairs(list) do
        if type(base) ~= "table" or base.occupied ~= true or base.flagged == true or base.inside == true then
            out[#out + 1] = base
        end
    end
    return out
end

function G.bases()
    if type(G.adapters.bases) == "function" then return G.adapters.bases() or {} end
    local policy = ProjectALife.SpawnPolicy
    if policy ~= nil and type(policy.playerBases) == "function" then
        local ok, list = pcall(policy.playerBases)
        if ok and type(list) == "table" then return G.settled(list) end
    end
    local heat = ProjectALife.BaseHeat
    local source = heat ~= nil and (heat.homes or heat.bases) or nil
    if type(source) ~= "function" then return {} end
    local ok, list = pcall(source)
    if ok and type(list) == "table" then return G.settled(list) end
    return {}
end

function G.baseNear(x, y, bases)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return nil end
    local margin = G.radius()
    for _, base in ipairs(bases or G.bases()) do
        if type(base) == "table" then
            local x1, y1 = tonumber(base.x1), tonumber(base.y1)
            local x2, y2 = tonumber(base.x2), tonumber(base.y2)
            if x1 ~= nil and y1 ~= nil and x2 ~= nil and y2 ~= nil
                    and x >= x1 - margin and x <= x2 + margin and y >= y1 - margin and y <= y2 + margin then
                return base
            end
        end
    end
    return nil
end

function G.refuses(x, y, bases)
    if not G.on() then return false end
    if G.baseNear(x, y, bases) == nil then return false end
    G.metrics.refused = G.metrics.refused + 1
    return true
end

function G.spawnDistance()
    local options = ProjectALife.Options
    if options == nil or type(options.carSpawnDistance) ~= "function" then return 0 end
    return options.carSpawnDistance()
end

function G.players()
    if type(G.adapters.players) == "function" then return G.adapters.players() or {} end
    local out = {}
    local locator = ProjectALife.PlayerLocator
    if locator == nil or type(locator.list) ~= "function" then return out end
    for _, player in ipairs(locator.list()) do
        local at = locator.position(player)
        if at ~= nil then
            local fx, fy
            pcall(function()
                local forward = player:getForwardDirection()
                if forward ~= nil then fx, fy = forward:getX(), forward:getY() end
            end)
            out[#out + 1] = { x = at.x, y = at.y, fx = fx, fy = fy }
        end
    end
    return out
end

function G.nearestGap(x, y)
    local best
    for _, p in ipairs(G.players()) do
        local d = math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2)
        if best == nil or d < best then best = d end
    end
    return best
end

function G.ambientRefusal(x, y)
    local distance = G.spawnDistance()
    if distance <= 0 then return nil end
    local gap = G.nearestGap(tonumber(x) or 0, tonumber(y) or 0)
    if gap ~= nil and gap < distance then
        G.metrics.distRefused = G.metrics.distRefused + 1
        return "car_distance"
    end
    return nil
end

function G.viewRefusal(x, y)
    if G.spawnDistance() <= 0 then return nil end
    x, y = tonumber(x) or 0, tonumber(y) or 0
    local fair = ProjectALife.SpawnFairness
    local cos = fair ~= nil and tonumber(fair.coneHalfCos) or G.settings.coneCos
    for _, p in ipairs(G.players()) do
        local dx, dy = x - p.x, y - p.y
        local length = math.sqrt(dx * dx + dy * dy)
        if length <= G.settings.viewTiles then
            local inside = p.fx == nil or p.fy == nil or length < 0.01
            if not inside then
                local flen = math.sqrt(p.fx * p.fx + p.fy * p.fy)
                inside = flen < 0.01 or (dx * p.fx + dy * p.fy) / (length * flen) >= cos
            end
            if inside then
                G.metrics.viewRefused = G.metrics.viewRefused + 1
                return "car_in_view"
            end
        end
    end
    return nil
end

function G.spawnRefusal(x, y, kind)
    if kind == "ambient" then return G.ambientRefusal(x, y) end
    return G.viewRefusal(x, y)
end

function G.trimRoute(route, fromX, fromY)
    if not G.on() or type(route) ~= "table" or #route == 0 then return route, false end
    local bases = G.bases()
    if #bases == 0 then return route, false end
    local out = {}
    local px, py = tonumber(fromX), tonumber(fromY)
    for _, point in ipairs(route) do
        if G.baseNear(point.x, point.y, bases) ~= nil then
            if px ~= nil and py ~= nil then
                local dx, dy = point.x - px, point.y - py
                local length = math.sqrt(dx * dx + dy * dy)
                local steps = math.floor(length / G.settings.step)
                local lastX, lastY
                for index = 1, steps do
                    local tx, ty = px + dx * index / (steps + 1), py + dy * index / (steps + 1)
                    if G.baseNear(tx, ty, bases) ~= nil then break end
                    lastX, lastY = tx, ty
                end
                if lastX ~= nil then out[#out + 1] = { x = math.floor(lastX), y = math.floor(lastY) } end
            end
            G.metrics.trimmed = G.metrics.trimmed + 1
            return out, true
        end
        out[#out + 1] = point
        px, py = tonumber(point.x), tonumber(point.y)
    end
    return route, false
end

function G.routeEnters(route)
    if not G.on() or type(route) ~= "table" then return false end
    local bases = G.bases()
    if #bases == 0 then return false end
    for _, point in ipairs(route) do
        if G.baseNear(point.x, point.y, bases) ~= nil then return true end
    end
    return false
end

return G
