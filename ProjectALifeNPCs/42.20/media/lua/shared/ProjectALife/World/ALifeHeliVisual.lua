ProjectALife = ProjectALife or {}

local Visual = {
    adapters = {},
    data = {
        metresPerFloor = 2.44949,
        rotorDegPerS = 1080,
        tailDegPerS = 1620,
        rotorAxes = { "y", "x" },
        cycleMs = 3600000,
        bobM = 0.15,
        bobPeriodMs = 2800,
        bobFastTps = 12,
        bobFastShare = 0.4,
        bobMinHeightM = 1.5,
        bobRampM = 1.5,
        pitchDegPerTps = 0.3,
        pitchMaxDeg = 4,
        pitchRateDegPerS = 3,
        pitchSign = 1,
        shadowTexture = "media/textures/ProjectALifeHeliShadow.png",
        shadowAlpha = 0.42,
        shadowFadeFloors = 16,
        shadowMinShare = 0.25,
        shadowGrowPerFloor = 0.035,
        shadowGrowMax = 1.5,
        shadowNightShare = 0.35,
        shadowDayAbove = 0.35,
        shadowSize = { uh1 = { 5.5, 3.6 }, blackhawk = { 6.2, 4.2 } },
        lightEveryMs = 1000,
    },
    base = {},
    pitchState = {},
    texture = nil,
    light = { at = nil, value = 1 },
    metrics = { spun = 0, collected = 0, shadows = 0, motion = 0 },
}
ProjectALife.HeliVisual = Visual

function Visual.reset()
    Visual.base = {}
    Visual.pitchState = {}
    Visual.texture = nil
    Visual.light = { at = nil, value = 1 }
    Visual.metrics = { spun = 0, collected = 0, shadows = 0, motion = 0 }
end

function Visual.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled(name) == true
end

function Visual.client()
    if type(Visual.adapters.client) == "function" then return Visual.adapters.client() == true end
    return type(isServer) ~= "function" or isServer() ~= true
end

function Visual.finite(value)
    return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function Visual.wrapDeg(value)
    value = value % 360
    if value < 0 then value = value + 360 end
    return value
end

function Visual.rotorAngle(now, degPerS)
    now = tonumber(now)
    degPerS = tonumber(degPerS)
    if not Visual.finite(now) or not Visual.finite(degPerS) then return 0 end
    local t = (now + 0.0) % Visual.data.cycleMs
    return Visual.wrapDeg(t * degPerS / 1000)
end

function Visual.seed(key)
    local n = tonumber(key)
    if not Visual.finite(n) then return 0 end
    return (math.floor(math.abs(n)) % 17) / 17 * 2 * math.pi
end

function Visual.bobMetres(now, key, speed, heightM)
    local d = Visual.data
    local height = tonumber(heightM)
    now = tonumber(now)
    if not Visual.finite(height) or not Visual.finite(now) or height < d.bobMinHeightM then return 0 end
    local ramp = (height - d.bobMinHeightM) / d.bobRampM
    if ramp > 1 then ramp = 1 end
    local fast = (tonumber(speed) or 0) / d.bobFastTps
    if not Visual.finite(fast) or fast < 0 then fast = 0 end
    if fast > 1 then fast = 1 end
    local amp = d.bobM * ramp * (1 - fast * (1 - d.bobFastShare))
    local t = (now + 0.0) % d.bobPeriodMs / d.bobPeriodMs
    return amp * math.sin(t * 2 * math.pi + Visual.seed(key))
end

function Visual.speedOf(flight)
    local vx, vy = tonumber(flight.vx), tonumber(flight.vy)
    if Visual.finite(vx) and Visual.finite(vy) then return math.sqrt(vx * vx + vy * vy) end
    local speed = tonumber(flight.speed)
    if not Visual.finite(speed) then return 0 end
    return math.abs(speed)
end

function Visual.pitchDeg(speed)
    local d = Visual.data
    local pitch = (tonumber(speed) or 0) * d.pitchDegPerTps
    if not Visual.finite(pitch) or pitch < 0 then pitch = 0 end
    if pitch > d.pitchMaxDeg then pitch = d.pitchMaxDeg end
    return pitch
end

function Visual.easePitch(key, wanted, now)
    local state = Visual.pitchState[key]
    now = tonumber(now) or 0
    if state == nil then
        state = { value = wanted, at = now }
        Visual.pitchState[key] = state
        return wanted
    end
    local dt = (now - state.at) / 1000
    state.at = now
    if not Visual.finite(dt) or dt < 0 or dt > 2 then
        state.value = wanted
        return wanted
    end
    local step = Visual.data.pitchRateDegPerS * dt
    local gap = wanted - state.value
    if gap > step then gap = step elseif gap < -step then gap = -step end
    state.value = state.value + gap
    return state.value
end

function Visual.calm(flight)
    if type(flight) ~= "table" then return false end
    local phase = flight.phase
    if phase == "crashing" or phase == "crashed" or phase == "done" then return false end
    return flight.damage ~= 2 and flight.damage ~= 3
end

function Visual.motion(flight, key, now)
    if not Visual.calm(flight) or not Visual.client() or not Visual.on("helivisual_motion") then return 0, 0 end
    local speed = Visual.speedOf(flight)
    local pitch = Visual.easePitch(key, Visual.pitchDeg(speed), now) * Visual.data.pitchSign
    local bob = Visual.bobMetres(now, key, speed, flight.heightM) / Visual.data.metresPerFloor
    Visual.metrics.motion = Visual.metrics.motion + 1
    return pitch, bob
end

function Visual.forget(key)
    if key ~= nil then Visual.pitchState[key] = nil end
end

function Visual.rotorEntry(script, tag, partId, index)
    local d = Visual.data
    local part = script:getPartById(partId)
    local model = part ~= nil and type(part.getModelById) == "function" and part:getModelById("Default") or nil
    local vec = model ~= nil and type(model.getRotate) == "function" and model:getRotate() or nil
    if vec == nil or type(vec.set) ~= "function" then return false end
    local rate = d.tailDegPerS
    if index == 1 then rate = d.rotorDegPerS end
    return { vec = vec, x = vec:x(), y = vec:y(), z = vec:z(), axis = d.rotorAxes[index] or "y", rate = rate, tag = tag }
end

function Visual.collect(car, list, seen)
    local Body = ProjectALife.HeliBody
    if car == nil or Body == nil or type(car.getScript) ~= "function" then return 0 end
    local script = car:getScript()
    if script == nil or type(script.getPartById) ~= "function" then return 0 end
    local name = type(script.getFullName) == "function" and tostring(script:getFullName()) or "?"
    local profile = Body.profileOf(car)
    local rotors = profile ~= nil and profile.rotors or Body.rotors
    local added = 0
    for index = 1, #rotors do
        local tag = name .. "/" .. tostring(rotors[index].blur)
        if seen[tag] == nil then
            seen[tag] = true
            local entry = Visual.base[tag]
            if entry == nil then
                entry = Visual.rotorEntry(script, tag, rotors[index].blur, index)
                Visual.base[tag] = entry
            end
            if entry then
                list[#list + 1] = entry
                added = added + 1
            end
        end
    end
    Visual.metrics.collected = Visual.metrics.collected + added
    return added
end

function Visual.spin(list, now)
    if list == nil or #list == 0 or not Visual.on("helivisual_rotors") then return 0 end
    for index = 1, #list do
        local entry = list[index]
        local turn = Visual.rotorAngle(now, entry.rate)
        if entry.axis == "x" then
            entry.vec:set(Visual.wrapDeg(entry.x + turn), entry.y, entry.z)
        elseif entry.axis == "z" then
            entry.vec:set(entry.x, entry.y, Visual.wrapDeg(entry.z + turn))
        else
            entry.vec:set(entry.x, Visual.wrapDeg(entry.y + turn), entry.z)
        end
    end
    Visual.metrics.spun = Visual.metrics.spun + 1
    return #list
end

function Visual.shadowShape(altFloors)
    local d = Visual.data
    local alt = tonumber(altFloors)
    if not Visual.finite(alt) or alt < 0 then alt = 0 end
    local scale = 1 + alt * d.shadowGrowPerFloor
    if scale > d.shadowGrowMax then scale = d.shadowGrowMax end
    local share = 1 - alt / d.shadowFadeFloors
    if share < d.shadowMinShare then share = d.shadowMinShare end
    if share > 1 then share = 1 end
    return scale, share
end

function Visual.shadowCorners(x, y, heading, halfL, halfW)
    local c, s = math.cos(heading), math.sin(heading)
    local ax, ay = c * halfL, s * halfL
    local bx, by = -s * halfW, c * halfW
    return x + ax + bx, y + ay + by, x + ax - bx, y + ay - by, x - ax - bx, y - ay - by, x - ax + bx, y - ay + by
end

function Visual.shadowHalf(car)
    local size = nil
    local Body = ProjectALife.HeliBody
    local profile = Body ~= nil and Body.profileOf(car) or nil
    if profile ~= nil then size = Visual.data.shadowSize[profile.id] end
    size = size or Visual.data.shadowSize.uh1
    return size[1], size[2]
end

function Visual.daylight(now)
    if type(Visual.adapters.daylight) == "function" then return Visual.adapters.daylight() end
    local light = Visual.light
    if light.at ~= nil and now >= light.at and now - light.at < Visual.data.lightEveryMs then return light.value end
    light.at = now
    local strength = 1
    if type(getClimateManager) == "function" then
        local climate = getClimateManager()
        if climate ~= nil and type(climate.getDayLightStrength) == "function" then strength = tonumber(climate:getDayLightStrength()) or 1 end
    end
    light.value = strength
    return strength
end

function Visual.shadowAlpha(altFloors, fade, daylight)
    local d = Visual.data
    local _, share = Visual.shadowShape(altFloors)
    local night = 1
    if (tonumber(daylight) or 1) < d.shadowDayAbove then night = d.shadowNightShare end
    local alpha = d.shadowAlpha * share * night * (tonumber(fade) or 1)
    if not Visual.finite(alpha) or alpha < 0 then return 0 end
    return alpha
end

function Visual.shadowTex()
    if Visual.texture == nil then
        local tex = type(getTexture) == "function" and getTexture(Visual.data.shadowTexture) or nil
        Visual.texture = tex or false
    end
    return Visual.texture or nil
end

function Visual.worldPoint(x, y, z)
    if type(Visual.adapters.project) == "function" then return Visual.adapters.project(x, y, z) end
    return IsoUtils.XToScreen(x, y, z, 0) - getCameraOffX(), IsoUtils.YToScreen(x, y, z, 0) - getCameraOffY()
end

function Visual.drawShadow(renderer, car, heading, ground, fade, now)
    if not Visual.on("helivisual_shadow") then return false end
    local tex = Visual.shadowTex()
    if tex == nil or renderer == nil then return false end
    local alt = car:getZ() - ground
    local alpha = Visual.shadowAlpha(alt, fade, Visual.daylight(now))
    if alpha < 0.01 then return false end
    local scale = Visual.shadowShape(alt)
    local halfL, halfW = Visual.shadowHalf(car)
    if not Visual.finite(heading) then halfL = halfW end
    local x1, y1, x2, y2, x3, y3, x4, y4 = Visual.shadowCorners(car:getX(), car:getY(), heading or 0, halfL * scale, halfW * scale)
    local s1x, s1y = Visual.worldPoint(x1, y1, ground)
    local s2x, s2y = Visual.worldPoint(x2, y2, ground)
    local s3x, s3y = Visual.worldPoint(x3, y3, ground)
    local s4x, s4y = Visual.worldPoint(x4, y4, ground)
    renderer:renderPoly(tex, s1x, s1y, s2x, s2y, s3x, s3y, s4x, s4y, 0, 0, 0, alpha)
    Visual.metrics.shadows = Visual.metrics.shadows + 1
    return true
end

return Visual
