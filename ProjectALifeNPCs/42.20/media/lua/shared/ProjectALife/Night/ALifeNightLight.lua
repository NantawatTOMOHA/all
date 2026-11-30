require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}
if ProjectALife.NightLight ~= nil then return ProjectALife.NightLight end

local NL = {
    numbers = {
        duskHour = 19,
        fullDarkHour = 22,
        lateHour = 5,
        dawnHour = 7,
        onFactor = 0.3,
        indoorDarkLevel = 0.3,
        torch = {
            { d = 2.5, r = 2 },
            { d = 5, r = 3 },
            { d = 8, r = 4 },
        },
        torchColor = { 1.0, 0.96, 0.84 },
        lighter = { { d = 0, r = 2 } },
        lighterBigRadius = 3,
        lighterColor = { 1.0, 0.7, 0.32 },
        lighterFlickerMs = 220,
        refreshMs = 1500,
        lightLife = 300,
        maximumLights = 12,
        range = 60,
        cadenceTicks = 30,
        perCycle = 12,
        altSeconds = 20,
        sight = {
            dark = 9,
            walk = 1.0,
            still = 0.8,
            run = 1.3,
            sprint = 1.6,
            sneak = 0.45,
            lighter = 22,
            fire = 22,
            torch = 40,
            beam = 18,
            beamDegrees = 50,
            engaged = 14,
            litSquare = 0.55,
        },
        barks = {
            shellMs = 25000,
            groupMs = 12000,
            seeMs = 4000,
            hitMs = 6000,
            litMs = 3000,
        },
    },
    kinds = {
        civilian = "lighter", family = "lighter", worker = "lighter",
        law = "torch", swat = "torch", military = "torch", elite = "torch", rescue = "torch",
        raider = "torch", gang = "torch", outlaw = "torch", crime = "torch", club = "torch", prison = "torch",
    },
    defaultKind = "torch",
    metrics = { placed = 0, removed = 0, refreshed = 0, swaps = 0, barks = 0 },
}
ProjectALife.NightLight = NL

function NL.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function NL.nightFactor(hour)
    hour = tonumber(hour)
    if hour == nil then return 0 end
    local n = NL.numbers
    if hour >= n.fullDarkHour or hour < n.lateHour then return 1 end
    if hour >= n.duskHour then return (hour - n.duskHour) / (n.fullDarkHour - n.duskHour) end
    if hour < n.dawnHour then return (n.dawnHour - hour) / (n.dawnHour - n.lateHour) end
    return 0
end

function NL.hourNow()
    local clock = type(getGameTime) == "function" and getGameTime() or nil
    if clock == nil or type(clock.getHour) ~= "function" then return nil end
    local ok, hour = pcall(clock.getHour, clock)
    if not ok then return nil end
    local minute = 0
    if type(clock.getMinutes) == "function" then
        local minuteOk, value = pcall(clock.getMinutes, clock)
        if minuteOk then minute = tonumber(value) or 0 end
    end
    return (tonumber(hour) or 0) + minute / 60
end

NL.factorMemo = { atMs = -1e12, factor = 0 }

function NL.factorNow(nowMs)
    nowMs = tonumber(nowMs) or (type(getTimestampMs) == "function" and getTimestampMs() or 0)
    local memo = NL.factorMemo
    if nowMs >= memo.atMs and nowMs - memo.atMs < 1000 then return memo.factor end
    memo.atMs, memo.factor = nowMs, NL.nightFactor(NL.hourNow())
    return memo.factor
end

function NL.kindFor(register, memory)
    if type(memory) == "table" then
        if memory.flashlight == false then return "none" end
        local forced = memory.lightKind
        if forced == "torch" or forced == "none" then return forced end
        if forced == "lighter" and NL.on("nightlight_lighters") then return forced end
    end
    local kind = NL.kinds[tostring(register or "")] or NL.defaultKind
    if kind == "lighter" and not NL.on("nightlight_lighters") then kind = "torch" end
    return kind
end

function NL.wantsLight(kind, factor, context)
    if kind ~= "torch" and kind ~= "lighter" then return false end
    context = type(context) == "table" and context or {}
    if context.hiding == true or context.sneakingByChoice == true then return false end
    if context.indoors == true then
        return context.indoorDark == true and (tonumber(factor) or 0) >= NL.numbers.onFactor
    end
    return (tonumber(factor) or 0) >= NL.numbers.onFactor
end

function NL.itemTwoHanded(item)
    if item == nil then return false end
    local function ask(name)
        local method = item[name]
        if type(method) ~= "function" then return false end
        local ok, value = pcall(method, item)
        return ok and value == true
    end
    if ask("isTwoHandWeapon") or ask("isRequiresEquippedBothHands") then return true end
    if ask("isAimedFirearm") then
        local fullType = ""
        if type(item.getFullType) == "function" then
            local ok, value = pcall(item.getFullType, item)
            if ok then fullType = tostring(value or "") end
        end
        local modLoot = ProjectALife.ModLoot
        if modLoot ~= nil and type(modLoot.weaponClass) == "function" then
            local ok, class = pcall(modLoot.weaponClass, item, fullType)
            if ok and class == "handgun" then return false end
        end
        local lowered = string.lower(fullType)
        if string.find(lowered, "pistol", 1, true) or string.find(lowered, "revolver", 1, true)
                or string.find(lowered, "handgun", 1, true) then return false end
        return true
    end
    return false
end

function NL.weaponBarred(lightOn, hasOneHandAlt, twoHanded)
    return lightOn == true and hasOneHandAlt == true and twoHanded == true
end

function NL.facing(dx, dy)
    dx, dy = tonumber(dx) or 0, tonumber(dy) or 0
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.01 then return 1, 0 end
    return dx / length, dy / length
end

function NL.octant(dx, dy)
    local ux, uy = NL.facing(dx, dy)
    local ax, ay = math.abs(ux), math.abs(uy)
    if ay <= ax * 0.4142 then return ux > 0 and 0 or 4 end
    if ax <= ay * 0.4142 then return uy > 0 and 2 or 6 end
    if ux > 0 then return uy > 0 and 1 or 7 end
    return uy > 0 and 3 or 5
end

function NL.beam(kind, x, y, dx, dy, tick)
    local out = {}
    local n = NL.numbers
    if kind == "torch" then
        local ux, uy = NL.facing(dx, dy)
        local color = n.torchColor
        for i = 1, #n.torch do
            local step = n.torch[i]
            out[i] = { x = math.floor(x + ux * step.d), y = math.floor(y + uy * step.d), r = step.r,
                red = color[1], green = color[2], blue = color[3] }
        end
    elseif kind == "lighter" then
        local color = n.lighterColor
        local slot = math.floor((tonumber(tick) or 0) / math.max(1, n.lighterFlickerMs))
        local radius = n.lighter[1].r
        if (slot * 7 + math.floor(slot / 3)) % 3 == 0 then radius = n.lighterBigRadius end
        out[1] = { x = math.floor(x), y = math.floor(y), r = radius,
            red = color[1], green = color[2], blue = color[3] }
    end
    return out
end

function NL.beamKey(kind, x, y, dx, dy)
    if kind == "torch" then
        return "t:" .. math.floor(x) .. ":" .. math.floor(y) .. ":" .. NL.octant(dx, dy)
    end
    return "l:" .. math.floor(x) .. ":" .. math.floor(y)
end

function NL.lightFromItem(item)
    if item == nil then return nil end
    if type(item.isActivated) == "function" then
        local ok, on = pcall(item.isActivated, item)
        if ok and on ~= true then return nil end
    end
    local kind = ""
    if type(item.getType) == "function" then
        local ok, value = pcall(item.getType, item)
        if ok then kind = string.lower(tostring(value or "")) end
    end
    if string.find(kind, "lighter", 1, true) or string.find(kind, "candle", 1, true)
            or string.find(kind, "match", 1, true) or string.find(kind, "lantern", 1, true) then return "lighter" end
    return "torch"
end

NL.actorKinds = setmetatable({}, { __mode = "k" })

function NL.kindOfActor(actor)
    if type(actor) ~= "table" then return NL.defaultKind end
    local cached = NL.actorKinds[actor]
    if cached ~= nil then return cached end
    local register
    local roles = ProjectALife.DialogueRoles
    if roles ~= nil and type(roles.describe) == "function" then
        local ok, who = pcall(roles.describe, actor, 0)
        if ok and type(who) == "table" then register = who.register end
    end
    local kind = NL.kindFor(register, actor.memory)
    NL.actorKinds[actor] = kind
    return kind
end

NL.carried = setmetatable({}, { __mode = "k" })

function NL.audOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("audfix_a16_nlsweep") == true
end

function NL.candidateLight(candidate, nowMs)
    if candidate == nil then return nil end
    nowMs = tonumber(nowMs) or (type(getTimestampMs) == "function" and getTimestampMs() or 0)
    local memo = NL.carried[candidate]
    if memo ~= nil and nowMs >= memo.atMs and nowMs - memo.atMs < 400 then return memo.kind end
    local kind = nil
    if type(candidate.getActiveLightItem) == "function" then
        local ok, item = pcall(candidate.getActiveLightItem, candidate)
        if ok then kind = NL.lightFromItem(item) end
    end
    if kind == nil and type(candidate.isOnFire) == "function" then
        local ok, burning = pcall(candidate.isOnFire, candidate)
        if ok and burning == true then kind = "fire" end
    end
    if memo == nil then
        if NL.audOn() then
            if (NL.carriedCount or 0) >= 256 then NL.carried, NL.carriedCount = {}, 0 end
            NL.carriedCount = (NL.carriedCount or 0) + 1
        end
        memo = {}
        NL.carried[candidate] = memo
    end
    memo.atMs, memo.kind = nowMs, kind
    return kind
end

function NL.sightCap(state, factor)
    local s = NL.numbers.sight
    state = type(state) == "table" and state or {}
    local sightTiles = tonumber(state.sightTiles) or 30
    factor = math.max(0, math.min(1, tonumber(factor) or 0))
    local cap
    if state.carrying == "torch" then cap = s.torch
    elseif state.carrying == "lighter" then cap = s.lighter
    elseif state.carrying == "fire" then cap = s.fire
    else
        cap = s.dark * (s[state.pace or "walk"] or 1)
        if state.sneaking == true then cap = cap * s.sneak end
        if state.inBeam == true then cap = math.max(cap, s.beam) end
    end
    return sightTiles + (cap - sightTiles) * factor
end

NL.litSeen = {}
NL.lastBark = setmetatable({}, { __mode = "k" })
NL.groupBark = {}

function NL.noteLitSeen(uid, nowMs)
    if type(uid) ~= "string" then return end
    local last = NL.litSeen[uid]
    if last ~= nil and nowMs - last < 1000 then return end
    NL.litSeen[uid] = nowMs
end

function NL.barkAllowed(shellKey, groupKey, event, nowMs)
    local per = NL.lastBark[shellKey]
    if per ~= nil and nowMs < (per[event] or 0) then return false end
    if nowMs < (NL.groupBark[tostring(groupKey) .. ":" .. event] or 0) then return false end
    return true
end

function NL.barkTaken(shellKey, groupKey, event, nowMs)
    local b = NL.numbers.barks
    local per = NL.lastBark[shellKey]
    if per == nil then per = {}; NL.lastBark[shellKey] = per end
    per[event] = nowMs + b.shellMs
    NL.groupBark[tostring(groupKey) .. ":" .. event] = nowMs + b.groupMs
    NL.metrics.barks = NL.metrics.barks + 1
end

function NL.pruneGroups(nowMs)
    for key, untilMs in pairs(NL.groupBark) do
        if nowMs >= untilMs then NL.groupBark[key] = nil end
    end
    for uid, at in pairs(NL.litSeen) do
        if nowMs - at > 30000 then NL.litSeen[uid] = nil end
    end
    if NL.audOn() then
        for key, per in pairs(NL.lastBark) do
            local live = false
            for _, untilMs in pairs(per) do
                if untilMs > nowMs then live = true end
            end
            if not live then NL.lastBark[key] = nil end
        end
    end
end

return NL
