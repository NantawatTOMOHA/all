require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Records/ALifeGaitStyleData"
require "ProjectALife/Anim/ALifeAnimDrivers"

ProjectALife = ProjectALife or {}

local Gait = {
    data = ProjectALife.GaitStyleData,
    settings = ProjectALife.GaitStyleData.settings,
    kinds = {},
    adapters = {},
    metrics = { steps = 0, assigned = 0, shown = 0, released = 0, hurt = 0, scared = 0, tired = 0, exhausted = 0,
        held = 0, dry = 0 },
}
ProjectALife.GaitStyle = Gait

function Gait.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_gait") == true
end

function Gait.nowMs()
    if type(Gait.adapters.nowMs) == "function" then return tonumber(Gait.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Gait.note(tag)
    Gait.metrics.dry = Gait.metrics.dry + 1
    local drivers = ProjectALife.AnimDrivers
    if drivers ~= nil and type(drivers.note) == "function" then drivers.note("gait", tag) end
end

function Gait.kindOf(factionId)
    if type(factionId) ~= "string" or factionId == "" then return "neutral" end
    local cached = Gait.kinds[factionId]
    if cached ~= nil then return cached end
    local bloc
    if type(Gait.adapters.bloc) == "function" then
        bloc = Gait.adapters.bloc(factionId)
    else
        local catalog, rules = ProjectALife.Catalog, ProjectALife.FactionSpawnRules
        if catalog ~= nil and type(catalog.faction) == "function" and rules ~= nil and type(rules.blocOf) == "function" then
            local ok, faction = pcall(catalog.faction, factionId)
            if ok and type(faction) == "table" then bloc = rules.blocOf(faction) end
        end
    end
    local kind = bloc ~= nil and Gait.data.blocs[tostring(bloc)] or nil
    if kind == nil then return "neutral" end
    Gait.kinds[factionId] = kind
    return kind
end

function Gait.assign(shell, data, st, dry)
    local id = data.ProjectALifeFactionId
    local key = type(id) == "string" and id or ""
    if st.gaitKey == key and st.static ~= nil then return false end
    local kind = Gait.kindOf(id)
    st.gaitKey, st.static = key, kind
    if not dry then data.ProjectALifeGaitBase = kind end
    Gait.metrics.assigned = Gait.metrics.assigned + 1
    return true
end

function Gait.armed(data)
    return data.ProjectALifeWeaponHeld == true
end

function Gait.moving(shell)
    if type(Gait.adapters.moving) == "function" then return Gait.adapters.moving(shell) == true end
    if type(shell.isMoving) ~= "function" then return false end
    local ok, value = pcall(shell.isMoving, shell)
    return ok and value == true
end

function Gait.wounded(shell)
    if type(Gait.adapters.wounded) == "function" then return Gait.adapters.wounded(shell) == true end
    local fence = ProjectALife.AIFence
    if fence == nil or type(fence.woundedUnder) ~= "function" then return false end
    local below = Gait.settings.hurtBelow
    if type(fence.gaitTuning) == "function" then
        local ok, _, value = pcall(fence.gaitTuning)
        if ok and tonumber(value) ~= nil then below = tonumber(value) end
    end
    local ok, hurt = pcall(fence.woundedUnder, shell, below)
    return ok and hurt == true
end

function Gait.sideOf(data)
    local uid = data.ProjectALifeUID
    local seed = ProjectALife.AnimStyle.seedOf(type(uid) == "string" and uid or "")
    return seed % 2 == 0 and "l" or "r"
end

function Gait.hurtPart(shell, data, now)
    if data.ProjectALifeWoundLeg == true then return nil end
    local part = data.ProjectALifeLastWoundPart
    local at = tonumber(data.ProjectALifeLastWoundAtMs)
    if type(part) == "string" and at ~= nil then
        local age = now - at
        if age >= 0 and age <= Gait.settings.woundWindowMs then
            if part == "torso" then return "gut", Gait.sideOf(data) end
            local side = string.sub(part, -1)
            if string.sub(part, 1, 3) == "arm" and (side == "l" or side == "r") then return "arm", side end
        end
    end
    if Gait.wounded(shell) then return "gut", Gait.sideOf(data) end
    return nil
end

function Gait.scaredNow(data, now)
    local limit = tonumber(data.ProjectALifeFearUntilMs) or 0
    local panic = tonumber(data.ProjectALifePanicUntilMs) or 0
    local suppress = tonumber(data.ProjectALifeSuppressUntilMs) or 0
    if panic > limit then limit = panic end
    if suppress > limit then limit = suppress end
    return now < limit
end

function Gait.track(data, st, now)
    local last = st.trackAt
    st.trackAt = now
    local step = last ~= nil and now - last or 0
    if step < 0 or step > 1500 then step = 0 end
    local until_ = tonumber(data.ProjectALifeSprintUntilMs) or 0
    if now < until_ or data.ProjectALifePace == "sprint" then
        st.sprintMs = (st.sprintMs or 0) + step
        return
    end
    if (st.sprintMs or 0) >= Gait.settings.sprintMinMs then
        st.tiredUntil = now + Gait.settings.tiredAfterSprintMs
        st.exhaustUntil = now + Gait.settings.exhaustedMs
    end
    st.sprintMs = 0
end

function Gait.tiredNow(data, st, now)
    if Gait.data.tiredKinds[st.static] ~= true then return false end
    if data.ProjectALifeColdPace ~= nil then return true end
    return st.tiredUntil ~= nil and now < st.tiredUntil
end

function Gait.cause(shell, data, st, now)
    Gait.track(data, st, now)
    if not Gait.armed(data) then
        local part, side = Gait.hurtPart(shell, data, now)
        if part ~= nil then return "hurt", part, side end
        if Gait.scaredNow(data, now) then return "scared" end
    end
    if Gait.tiredNow(data, st, now) then return "tired" end
    return nil
end

function Gait.resolve(st, cause, part, side, now)
    local rank = Gait.data.priority
    local cur = st.cur
    if cause == cur then
        if cur ~= nil then
            st.curAt = now
            st.part, st.side = part, side
        end
        return
    end
    if cause ~= nil and (cur == nil or rank[cause] > rank[cur]) then
        st.cur, st.since, st.curAt = cause, now, now
        st.part, st.side = part, side
        return
    end
    if now - (st.curAt or 0) >= Gait.settings.releaseMs then
        st.cur, st.since, st.curAt = cause, now, cause ~= nil and now or nil
        st.part, st.side = part, side
        Gait.metrics.released = Gait.metrics.released + 1
    else
        Gait.metrics.held = Gait.metrics.held + 1
    end
end

function Gait.value(shell, data, st, now)
    local cur = st.cur
    if cur == "hurt" then return "hurt", st.part, st.side end
    if cur == "scared" then
        if data.ProjectALifePace == "walk" or data.ProjectALifePace == nil then return "scared" end
        return "civ"
    end
    if cur == "tired" then
        if st.exhaustUntil ~= nil and now < st.exhaustUntil and not Gait.armed(data) and not Gait.moving(shell) then
            return "exhausted"
        end
        return "tired"
    end
    return st.static
end

function Gait.show(shell, st, value, part, side, now)
    local vars = ProjectALife.AnimVars
    if value == "hurt" and part ~= nil and side ~= nil then
        vars.set(shell, "ALifeHurtPart", part, { now = now })
        vars.set(shell, "ALifeHurtSide", side, { now = now })
    elseif vars.get(shell, "ALifeHurtPart") ~= nil then
        vars.clear(shell, { "ALifeHurtPart", "ALifeHurtSide" })
    end
    local before = vars.get(shell, "ALifeGait")
    local flip = (before == "tired" or before == "exhausted") and (value == "tired" or value == "exhausted")
    if flip then
        vars.hold(shell, "ALifeGait", value, 1500, now)
    else
        vars.set(shell, "ALifeGait", value, { now = now })
    end
    if vars.get(shell, "ALifeGait") ~= before then Gait.metrics.shown = Gait.metrics.shown + 1 end
end

function Gait.step(shell, data, st, ctx, now)
    local dry = ctx.dry == true
    if not dry and not Gait.on() then return end
    local metrics = Gait.metrics
    metrics.steps = metrics.steps + 1
    Gait.assign(shell, data, st, dry)
    local cause, part, side = Gait.cause(shell, data, st, now)
    local before = st.cur
    Gait.resolve(st, cause, part, side, now)
    if st.cur ~= before and st.cur ~= nil then metrics[st.cur] = metrics[st.cur] + 1 end
    local value, p, s = Gait.value(shell, data, st, now)
    if value == nil then return end
    if dry then
        if value ~= st.dryShown then
            st.dryShown = value
            Gait.note("gait:" .. value)
        end
        return
    end
    Gait.show(shell, st, value, p, s, now)
end

function Gait.qaLine()
    local m = Gait.metrics
    return "[ALIFE-QA] GaitStyle: steps=" .. m.steps .. " assigned=" .. m.assigned .. " shown=" .. m.shown
        .. " released=" .. m.released .. " held=" .. m.held .. " hurt=" .. m.hurt .. " scared=" .. m.scared
        .. " tired=" .. m.tired
end

return Gait
