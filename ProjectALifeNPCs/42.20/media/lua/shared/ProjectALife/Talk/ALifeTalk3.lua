require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local T3 = { metrics = { scaled = 0, superseded = 0, locked = 0, interrupts = 0 } }
ProjectALife.Talk3 = T3

T3.numbers = {
    holdDirected = 1.15,
    holdAmbient = 0.9,
    holdCompact = 1.1,
    holdMinMs = 2000,
    holdMaxMs = 9000,
    fadeOutBaseMs = 250,
    fadeOutPerChar = 3,
    fadeOutMaxMs = 520,
    supersedeMinAgeMs = 900,
    supersedeFadeMs = 320,
    roleMaxChars = 12,
    roleCacheMs = 5000,
    roleCacheMax = 64,
    interruptCheckMs = 400,
    interruptZombieTiles = 5.5,
    interruptZombieCount = 1,
    interruptShotTiles = 28,
    interruptShotRadius = 30,
    interruptShotWindowMs = 1500,
    interruptStatusMs = 1600,
    focusStrength = 0.5,
    focusFadeMs = 450,
    lockedMax = 2,
}

T3.tones = { friendly = "optSelect", wary = "amber", hostile = "optRisky", companion = "optTeal", neutral = "optCream" }

function T3.on(name)
    return ProjectALife.Experiments.enabled(name)
end

function T3.holdFactor(kind, compact)
    local n = T3.numbers
    local factor = kind == "ambient" and n.holdAmbient or n.holdDirected
    if compact == true then factor = factor * n.holdCompact end
    return factor
end

function T3.fadeOutFor(chars)
    local n = T3.numbers
    local ms = n.fadeOutBaseMs + (tonumber(chars) or 0) * n.fadeOutPerChar
    return math.floor(math.min(n.fadeOutMaxMs, ms))
end

function T3.scaleHold(e, compact)
    if type(e) ~= "table" or type(e.pageMs) ~= "table" or #e.pageMs == 0 then return false end
    local n = T3.numbers
    local factor = T3.holdFactor(e.kind == "ambient" and "ambient" or "directed", compact)
    local total = 0
    for index = 1, #e.pageMs do
        local ms = e.pageMs[index] * factor
        if ms < n.holdMinMs then ms = n.holdMinMs end
        if ms > n.holdMaxMs then ms = n.holdMaxMs end
        e.pageMs[index] = math.floor(ms)
        total = total + e.pageMs[index]
    end
    e.totalMs = total
    e.endMs = (e.startMs or 0) + total
    e.fadeOutMs = T3.fadeOutFor(#tostring(e.text or ""))
    T3.metrics.scaled = T3.metrics.scaled + 1
    return true
end

function T3.supersede(entries, count, e, now)
    if type(entries) ~= "table" or type(e) ~= "table" or e.ambient == true then return 0 end
    local n = T3.numbers
    local done = 0
    for index = 1, count do
        local other = entries[index]
        if other ~= nil and other ~= e and other.fading ~= true and other.ambient ~= true
                and (other.shell == e.shell or (e.uid ~= nil and e.uid ~= "" and other.uid == e.uid))
                and now - (other.startMs or now) >= n.supersedeMinAgeMs then
            other.fading = true
            other.fadeOutMs = n.supersedeFadeMs
            local last = now + n.supersedeFadeMs
            if other.endMs == nil or other.endMs > last then other.endMs = last end
            done = done + 1
        end
    end
    T3.metrics.superseded = T3.metrics.superseded + done
    return done
end

function T3.roleText(role, faction)
    local text = role
    if type(text) ~= "string" or text == "" then text = faction end
    if type(text) ~= "string" or string.find(text, "%S") == nil then return nil end
    text = string.upper(text)
    local max = T3.numbers.roleMaxChars
    if #text > max then text = string.sub(text, 1, max) end
    return text
end

function T3.tintKey(tone)
    return T3.tones[tone]
end

function T3.threat(sample)
    if type(sample) ~= "table" then return nil end
    local n = T3.numbers
    if (tonumber(sample.zombies) or 0) >= n.interruptZombieCount then return "zombie" end
    if sample.shotAgeMs ~= nil and sample.shotAgeMs >= 0 and sample.shotAgeMs <= n.interruptShotWindowMs then return "shot" end
    return nil
end

function T3.isShot(distance, radius)
    local n = T3.numbers
    return type(distance) == "number" and type(radius) == "number" and distance <= n.interruptShotTiles and radius >= n.interruptShotRadius
end

function T3.focusStrength(ageMs, animated)
    local n = T3.numbers
    if animated ~= true or ageMs >= n.focusFadeMs then return n.focusStrength end
    if ageMs <= 0 then return 0 end
    return n.focusStrength * ageMs / n.focusFadeMs
end

function T3.lockedFor(Hook, FT, ctx, asked, limit)
    local out = {}
    if Hook == nil or FT == nil or not Hook.on() then return out end
    limit = limit or T3.numbers.lockedMax
    asked = asked or {}
    for _, def in ipairs(Hook.order) do
        if #out >= limit then break end
        if asked[def.id] ~= true and Hook.enabled(def) and def.need ~= nil and not FT.needMet(def.need, ctx) and FT.gate(def, ctx) then
            local open = true
            if type(def.gate) == "function" then open = def.gate(ctx, def) == true end
            if open then out[#out + 1] = def.id end
        end
    end
    T3.metrics.locked = T3.metrics.locked + #out
    return out
end

return T3
