require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Shells/ALifeAIFence"
require "ProjectALife/Night/ALifeNightLight"
require "ProjectALife/Compat/ALifeViewpointAdapter"

ProjectALife = ProjectALife or {}

local Guard = ProjectALife.AIFence
local Kit = {
    lights = setmetatable({}, { __mode = "k" }),
    placedAt = setmetatable({}, { __mode = "k" }),
    due = setmetatable({}, { __mode = "k" }),
    settings = {
        everyTicks = 12,
        perSecond = 2,
        maximumLights = 12,
        range = 60,

        nearest = 1.5,
        farthest = 6,
        throw = { walk = 2.5, run = 4, sprint = 5 },
        radius = 9,
        life = 45,
        color = { 1.0, 0.92, 0.70 },
        vpMaxLamps = 6,
        vpHoldFactor = 3,
    },

    cones = setmetatable({}, { __mode = "k" }),
    coneRate = 3,
    vpDue = {},
    view = { checkedAt = nil, value = false, everyMs = 250 },
    metrics = { placed = 0, removed = 0, relights = 0, throttled = 0, perSecond = 0, peakPerSecond = 0, cones = 0, coneLights = 0, coneReuse = 0 },
    window = { atMs = nil, count = 0 },
    tick = 0,
}
ProjectALife.NightKit = Kit

function Kit.readHour() return getGameTime():getHour() end

local function isNight()
    local readOk, hour = pcall(Kit.readHour)
    if not readOk or hour == nil then return false end

    return hour >= 19 or hour < 7
end

function Kit.readClock() return getTimestampMs() end

function Kit.nowMs()
    local readOk, now = pcall(Kit.readClock)
    if not readOk then now = 0 end
    return tonumber(now) or 0
end

function Kit.queueLight(cell, light)
    local positions = type(cell.getLamppostPositions) == "function" and cell:getLamppostPositions() or nil
    if positions ~= nil then
        positions:add(light)
        return
    end
    cell:addLamppost(light)
    Kit.metrics.relights = Kit.metrics.relights + 1
end

function Kit.releaseLight(light)
    Kit.vpDue[light] = nil
    pcall(function()
        local cell = type(getCell) == "function" and getCell() or nil
        if cell == nil or type(cell.removeLamppost) ~= "function" then return end
        local positions = type(cell.getLamppostPositions) == "function" and cell:getLamppostPositions() or nil
        if positions ~= nil and type(positions.contains) == "function" and not positions:contains(light) then return end
        cell:removeLamppost(light)
        Kit.metrics.relights = Kit.metrics.relights + 1
    end)
end

local function removeLight(shell)
    local cone = Kit.cones[shell]
    if cone ~= nil then
        for index = 1, #cone.lights do Kit.releaseLight(cone.lights[index]) end
        Kit.cones[shell] = nil
        Kit.metrics.removed = Kit.metrics.removed + 1
    end
    local light = Kit.lights[shell]
    if light == nil then return end
    Kit.releaseLight(light)
    Kit.lights[shell] = nil
    Kit.placedAt[shell] = nil
    Kit.due[shell] = nil
    Kit.metrics.removed = Kit.metrics.removed + 1
end

local function removeAll()
    for shell in pairs(Kit.cones) do removeLight(shell) end
    for shell in pairs(Kit.lights) do removeLight(shell) end
    Kit.vpSweep(nil)
end

function Kit.lamped(shell)
    local lit = false
    pcall(function()
        local data = shell:getModData()
        lit = type(data) == "table" and data.ProjectALifeCompanionLight == true
    end)
    return lit
end

local function carriesLight(shell)
    local carries = false
    pcall(function()
        local data = shell:getModData()
        carries = type(data) == "table" and data.ProjectALifeFlashlight == true
            and not shell:isDead()
    end)
    return carries
end

function Kit.beamPoint(shell)
    local s = Kit.settings
    local x, y = shell:getX(), shell:getY()
    local data = shell:getModData()
    local aimX = type(data) == "table" and tonumber(data.ProjectALifeAimAtX) or nil
    local aimY = type(data) == "table" and tonumber(data.ProjectALifeAimAtY) or nil
    local dx, dy, reach
    if aimX ~= nil and aimY ~= nil then
        dx, dy = aimX - x, aimY - y
        reach = math.max(s.nearest, math.min(s.farthest, math.sqrt(dx * dx + dy * dy)))
    else
        local forward = shell:getForwardDirection()
        dx, dy = forward:getX(), forward:getY()
        local pace = type(data) == "table" and data.ProjectALifePace or nil
        reach = s.throw[pace] or s.throw.walk
    end
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.01 then dx, dy, length = 1, 0, 1 end
    return x + dx / length * reach, y + dy / length * reach
end

function Kit.countPlaced(now)
    local window, metrics = Kit.window, Kit.metrics
    if window.atMs == nil or now < window.atMs or now - window.atMs >= 1000 then
        if window.atMs ~= nil and now >= window.atMs and now - window.atMs < 2000 then
            metrics.perSecond = window.count
        else
            metrics.perSecond = 0
        end
        window.atMs, window.count = now, 0
    end
    window.count = window.count + 1
    if window.count > metrics.peakPerSecond then metrics.peakPerSecond = window.count end
end

function Kit.throttled(shell, now)
    local last = Kit.placedAt[shell]
    local rate = tonumber(Kit.settings.perSecond) or 0
    if last == nil or rate <= 0 or now < last then return false end
    return now - last < 1000 / rate
end

local function placeLight(shell, now)
    if Kit.lights[shell] ~= nil and Kit.throttled(shell, now) then
        if not Kit.due[shell] then Kit.metrics.throttled = Kit.metrics.throttled + 1 end
        Kit.due[shell] = true
        return
    end
    Kit.due[shell] = nil
    removeLight(shell)
    pcall(function()
        local beamX, beamY = Kit.beamPoint(shell)
        local x, y = math.floor(beamX), math.floor(beamY)
        local z = math.floor(shell:getZ())
        local c = Kit.settings.color
        local light = IsoLightSource.new(x, y, z, c[1], c[2], c[3],
            Kit.settings.radius, Kit.settings.life)
        Kit.queueLight(getCell(), light)
        Kit.lights[shell] = light
        Kit.placedAt[shell] = now
        Kit.metrics.placed = Kit.metrics.placed + 1
        Kit.countPlaced(now)
    end)
end

function Kit.offsetFrom(shell, px, py) return shell:getX() - px, shell:getY() - py end

function Kit.byDistance(a, b) return a.d < b.d end

local function nearestCarriers(player, night)
    local list = {}
    if Guard == nil or type(Guard.owned) ~= "table" then return list end
    local px, py = player:getX(), player:getY()
    local rangeSq = Kit.settings.range * Kit.settings.range
    for shell in pairs(Guard.owned) do
        if carriesLight(shell) and (night or Kit.lamped(shell)) then
            local ok, dx, dy = pcall(Kit.offsetFrom, shell, px, py)
            if ok then
                local d = dx * dx + dy * dy
                if d <= rangeSq then list[#list + 1] = { shell = shell, d = d } end
            end
        end
    end
    table.sort(list, Kit.byDistance)
    return list
end

function Kit.placeDue(now)
    for shell in pairs(Kit.due) do
        if Kit.lights[shell] == nil then
            Kit.due[shell] = nil
        elseif not Kit.throttled(shell, now) then
            placeLight(shell, now)
        end
    end
end

local function onTick()
    Kit.tick = Kit.tick + 1
    if Kit.tick % Kit.settings.everyTicks ~= 0 then
        for _ in pairs(Kit.due) do
            Kit.placeDue(Kit.nowMs())
            break
        end
        return
    end
    local night = isNight()
    local player = getSpecificPlayer and getSpecificPlayer(0) or nil
    if player == nil then return end
    if Kit.directional() then
        Kit.coneTick(player, night, Kit.nowMs())
        return
    end
    for shell in pairs(Kit.cones) do removeLight(shell) end
    local carriers = nearestCarriers(player, night)
    if not night and #carriers == 0 then
        removeAll()
        return
    end
    local keep = {}
    local now = Kit.nowMs()
    for index = 1, math.min(#carriers, Kit.settings.maximumLights) do
        local shell = carriers[index].shell
        keep[shell] = true
        placeLight(shell, now)
    end
    for shell in pairs(Kit.lights) do
        if not keep[shell] then removeLight(shell) end
    end
end
Kit.onTick, Kit.removeAll = onTick, removeAll

function Kit.directional()
    local nightLight = ProjectALife.NightLight
    return nightLight ~= nil and nightLight.on("nightlight_directional")
end

function Kit.readKind(shell, night)
    if shell:isDead() then return nil end
    local variable = shell:GetVariable("ALifeLight")
    if variable == "torch" or variable == "lighter" then return variable end
    if variable == "off" then return nil end
    local data = shell:getModData()
    if type(data) ~= "table" or data.ProjectALifeFlashlight ~= true then return nil end
    if data.ProjectALifeCompanionLight == true then return "torch" end
    if night and not ProjectALife.NightLight.on("nightlight_flashlight_rule") then return "torch" end
    return nil
end

function Kit.facingOf(shell)
    local data = shell:getModData()
    local aimX = type(data) == "table" and tonumber(data.ProjectALifeAimAtX) or nil
    local aimY = type(data) == "table" and tonumber(data.ProjectALifeAimAtY) or nil
    if aimX ~= nil and aimY ~= nil then return aimX - shell:getX(), aimY - shell:getY() end
    local forward = shell:getForwardDirection()
    return forward:getX(), forward:getY()
end

function Kit.vpMode(now)
    local view = Kit.view
    if view.checkedAt == nil or now - view.checkedAt >= view.everyMs or now < view.checkedAt then
        view.checkedAt = now
        local value = false
        local nightLight = ProjectALife.NightLight
        local adapter = ProjectALife.ViewpointAdapter
        if nightLight ~= nil and nightLight.on("vp_npc_flashlight") and adapter ~= nil and type(adapter.active) == "function" then
            local ok, active = pcall(adapter.active, 0)
            value = ok and active == true
        end
        view.value = value
    end
    return view.value
end

function Kit.vpHold(cone, now)
    local hold = ProjectALife.NightLight.numbers.refreshMs * Kit.settings.vpHoldFactor
    for index = 1, #cone.lights do Kit.vpDue[cone.lights[index]] = now + hold end
end

function Kit.vpSweep(now)
    local expired = {}
    for light, due in pairs(Kit.vpDue) do
        if now == nil or now >= due then expired[#expired + 1] = light end
    end
    for index = 1, #expired do Kit.releaseLight(expired[index]) end
end

function Kit.vpTake(cone, spot)
    if cone == nil or cone.vp ~= true or cone.spots == nil then return nil end
    for index = 1, #cone.spots do
        if cone.spots[index] == spot and not cone.taken[index] then
            cone.taken[index] = true
            return cone.lights[index]
        end
    end
    return nil
end

function Kit.placeCone(shell, now, kind)
    local nightLight = ProjectALife.NightLight
    local numbers = nightLight.numbers
    local x, y = shell:getX(), shell:getY()
    local dx, dy = Kit.facingOf(shell)
    local key = nightLight.beamKey(kind, x, y, dx, dy)
    local cone = Kit.cones[shell]
    local vp = Kit.vpMode(now)
    if cone ~= nil and cone.vp == true and vp then Kit.vpHold(cone, now) end
    if cone ~= nil and cone.kind == kind and (cone.vp == true) == vp then
        local every = (vp or kind ~= "lighter") and numbers.refreshMs or numbers.lighterFlickerMs
        local age = now - cone.at
        if vp and cone.key == key then
            Kit.metrics.coneReuse = Kit.metrics.coneReuse + 1
            return
        end
        if age >= 0 and age < every then
            if cone.key == key then
                Kit.metrics.coneReuse = Kit.metrics.coneReuse + 1
                return
            end
            if age < 1000 / Kit.coneRate then
                Kit.metrics.throttled = Kit.metrics.throttled + 1
                return
            end
        end
    end
    local z = math.floor(shell:getZ())
    local specs = nightLight.beam(kind, x, y, dx, dy, now)
    local lights, spots = {}, {}
    if vp and cone ~= nil then cone.taken = {} end
    for index = 1, #specs do
        local spec = specs[index]
        local light, spot = nil, nil
        if vp then
            if kind == "lighter" then spec.r = numbers.lighter[1].r end
            spot = spec.x .. ":" .. spec.y .. ":" .. z .. ":" .. spec.r
            light = Kit.vpTake(cone, spot)
        end
        if light == nil then
            if vp then
                light = IsoLightSource.new(spec.x, spec.y, z, spec.red, spec.green, spec.blue, spec.r)
            else
                light = IsoLightSource.new(spec.x, spec.y, z, spec.red, spec.green, spec.blue, spec.r, numbers.lightLife)
            end
            Kit.queueLight(getCell(), light)
            if vp then Kit.vpDue[light] = now + ProjectALife.NightLight.numbers.refreshMs * Kit.settings.vpHoldFactor end
        end
        lights[index] = light
        spots[index] = spot
    end
    if cone ~= nil then
        for index = 1, #cone.lights do
            if not (vp and cone.taken ~= nil and cone.taken[index]) then Kit.releaseLight(cone.lights[index]) end
        end
    end
    Kit.cones[shell] = { lights = lights, key = key, kind = kind, at = now, vp = vp, spots = spots, taken = {} }
    if vp then Kit.vpHold(Kit.cones[shell], now) end
    Kit.metrics.cones = Kit.metrics.cones + 1
    Kit.metrics.coneLights = Kit.metrics.coneLights + #lights
    nightLight.metrics.placed = nightLight.metrics.placed + #lights
end

function Kit.coneCarriers(player, night)
    local list = {}
    if Guard == nil or type(Guard.owned) ~= "table" then return list end
    local nightLight = ProjectALife.NightLight
    local px, py = player:getX(), player:getY()
    local rangeSq = nightLight.numbers.range * nightLight.numbers.range
    for shell in pairs(Guard.owned) do
        local ok, kind = pcall(Kit.readKind, shell, night)
        if ok and kind ~= nil then
            local offsetOk, dx, dy = pcall(Kit.offsetFrom, shell, px, py)
            if offsetOk then
                local d = dx * dx + dy * dy
                if d <= rangeSq then list[#list + 1] = { shell = shell, d = d, kind = kind } end
            end
        end
    end
    table.sort(list, Kit.byDistance)
    return list
end

function Kit.coneTick(player, night, now)
    local nightLight = ProjectALife.NightLight
    local vp = Kit.vpMode(now)
    local cap = nightLight.numbers.maximumLights
    if vp then cap = math.min(cap, Kit.settings.vpMaxLamps) end
    for shell in pairs(Kit.lights) do removeLight(shell) end
    local carriers = Kit.coneCarriers(player, night)
    local keep = {}
    local used = 0
    for index = 1, #carriers do
        local entry = carriers[index]
        local cost = entry.kind == "torch" and #nightLight.numbers.torch or 1
        if used + cost > cap then break end
        used = used + cost
        keep[entry.shell] = true
        pcall(Kit.placeCone, entry.shell, now, entry.kind)
    end
    for shell in pairs(Kit.cones) do
        if not keep[shell] then removeLight(shell) end
    end
    Kit.vpSweep(vp and now or nil)
end

function Kit.listForQA()
    local window = ALifeDebugSpawnerWindow
    local names = type(window) == "table" and window.clientQANames or nil
    if type(names) ~= "table" then return false end
    for _, name in ipairs(names) do
        if name == "NightKit" then return true end
    end
    names[#names + 1] = "NightKit"
    return true
end

if type(Events) == "table" then
    if Events.OnTick ~= nil then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeNightKit", onTick) else Events.OnTick.Add(onTick) end end
    if Events.OnGameStart ~= nil then
        Events.OnGameStart.Add(removeAll)
        Events.OnGameStart.Add(function() pcall(Kit.listForQA) end)
    end
end

return Kit
