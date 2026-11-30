require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Records/ALifeHoldStyleData"

ProjectALife = ProjectALife or {}

local Tact = {
    states = setmetatable({}, { __mode = "k" }),
    adapters = {},
    settings = { backY = 0.35, sideX = 0.5, holdMs = 400, staleMs = 700, onRefreshMs = 1000 },
    metrics = { back = 0, left = 0, right = 0, cleared = 0, swallowed = 0, dry = 0, stale = 0 },
    onAt = -100000,
    onNow = false,
    dryNow = false,
}
ProjectALife.TactAnim = Tact

function Tact.nowMs()
    if type(Tact.adapters.nowMs) == "function" then return tonumber(Tact.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Tact.refresh(now)
    if now - Tact.onAt < Tact.settings.onRefreshMs and now >= Tact.onAt then return end
    Tact.onAt = now
    local experiments = ProjectALife.Experiments
    Tact.onNow = experiments ~= nil and experiments.enabled("anim4_tact") == true
        and ProjectALife.AnimVars.on() == true
    Tact.dryNow = experiments ~= nil and experiments.enabled("anim4_dry") == true
end

function Tact.state(shell)
    local st = Tact.states[shell]
    if st == nil then
        st = { dir = nil, at = -100000, beats = 0 }
        Tact.states[shell] = st
    end
    return st
end

function Tact.dirOf(sx, sy)
    local s = Tact.settings
    if sx == nil or sy == nil then return nil end
    local ax, ay = sx < 0 and -sx or sx, sy < 0 and -sy or sy
    if sy <= -s.backY and ay >= ax then return "back" end
    if ax >= s.sideX and ax > ay then return sx > 0 and "right" or "left" end
    return nil
end

function Tact.drop(shell, st)
    if st.dir ~= nil then
        st.dir = nil
        Tact.metrics.cleared = Tact.metrics.cleared + 1
    end
    ProjectALife.AnimVars.clear(shell, { "ALifeStrafeDir" })
end

function Tact.backstep(shell, sx, sy, stamp)
    local now = tonumber(stamp) or Tact.nowMs()
    Tact.refresh(now)
    if not Tact.onNow and not Tact.dryNow then return false end
    local st = Tact.state(shell)
    local dir = Tact.dirOf(tonumber(sx), tonumber(sy))
    if dir == nil then
        if st.dir ~= nil then
            if Tact.onNow then Tact.drop(shell, st) else st.dir = nil end
        end
        return false
    end
    st.at = now
    if Tact.onNow ~= true then
        if st.dir ~= dir then
            st.dir = dir
            Tact.metrics.dry = Tact.metrics.dry + 1
            local drivers = ProjectALife.AnimDrivers
            if drivers ~= nil and type(drivers.note) == "function" then drivers.note("tact", "strafe:" .. dir) end
        end
        return false
    end
    ProjectALife.AnimVars.hold(shell, "ALifeStrafeDir", dir, Tact.settings.holdMs, now)
    local current = ProjectALife.AnimVars.get(shell, "ALifeStrafeDir")
    if current ~= nil and current ~= st.dir then Tact.metrics[current] = Tact.metrics[current] + 1 end
    st.dir = current
    return true
end

function Tact.backing(shell, now)
    local st = Tact.states[shell]
    return st ~= nil and st.dir == "back" and now - st.at <= Tact.settings.staleMs
end

function Tact.swallow(shell, id)
    if shell == nil then return false end
    local entry = ProjectALife.HoldStyleData.base[id]
    if entry == nil or entry.kind ~= "shot" then return false end
    local now = Tact.nowMs()
    Tact.refresh(now)
    if not Tact.backing(shell, now) then return false end
    local data
    pcall(function() data = shell:getModData() end)
    if type(data) ~= "table" or data.ProjectALifeWeaponHeld ~= true then return false end
    if Tact.onNow ~= true then
        if Tact.dryNow == true then
            local drivers = ProjectALife.AnimDrivers
            if drivers ~= nil and type(drivers.note) == "function" then drivers.note("tact", "fire:" .. entry.class) end
        end
        return false
    end
    local actual = ProjectALife.Animations ~= nil and ProjectALife.Animations.weaponClassOf(data) or nil
    if actual ~= entry.class then return false end
    local st = Tact.state(shell)
    st.beats = st.beats + 1
    local vars = ProjectALife.AnimVars
    vars.set(shell, "ALifeFireBeat", st.beats % 2 == 1 and "a" or "b", { now = now })
    vars.set(shell, "ALifeFiring", true, { now = now })
    Tact.metrics.swallowed = Tact.metrics.swallowed + 1
    return true
end

function Tact.step(shell, data, st0, ctx, now)
    local st = Tact.states[shell]
    if st == nil or st.dir == nil then return end
    if now - st.at <= Tact.settings.staleMs then return end
    Tact.metrics.stale = Tact.metrics.stale + 1
    if ctx.dry == true and not Tact.onNow then
        st.dir = nil
        return
    end
    Tact.drop(shell, st)
end

function Tact.qaLine()
    local m = Tact.metrics
    return "[ALIFE-QA] TactAnim: back=" .. m.back .. " left=" .. m.left .. " right=" .. m.right
        .. " cleared=" .. m.cleared .. " swallowed=" .. m.swallowed .. " stale=" .. m.stale .. " dry=" .. m.dry
end

return Tact
