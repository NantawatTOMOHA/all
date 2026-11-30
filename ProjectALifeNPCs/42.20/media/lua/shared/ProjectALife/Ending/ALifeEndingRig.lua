require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingRig ~= nil then return ProjectALife.EndingRig end

local Rig = { metrics = { steps = 0, snaps = 0, hitches = 0 } }
ProjectALife.EndingRig = Rig

function Rig.new()
    return { x = nil, y = nil, tx = nil, ty = nil, bx = nil, by = nil, hx = nil, hy = nil, vx = 0, vy = 0, lastMs = nil }
end

function Rig.updates(fps, n2)
    local value = tonumber(fps)
    if value == nil or value ~= value then value = n2.cameraUps end
    if value < 20 then value = 20 end
    if value > 144 then value = 144 end
    return value
end

function Rig.velocity(state, flight, dt, top)
    if state.hx ~= nil and dt > 0.0005 then
        state.vx = state.vx + ((flight.x - state.hx) / dt - state.vx) * 0.35
        state.vy = state.vy + ((flight.y - state.hy) / dt - state.vy) * 0.35
        local speed = math.sqrt(state.vx * state.vx + state.vy * state.vy)
        if speed > top then
            state.vx, state.vy = state.vx / speed * top, state.vy / speed * top
        end
    end
    state.hx, state.hy = flight.x, flight.y
end

function Rig.step(state, flight, nowMs, numbers, n2, fps)
    local dt = (nowMs - (state.lastMs or nowMs)) / 1000
    state.lastMs = nowMs
    if dt < 0 then dt = 0 end
    if dt > 0.25 then
        dt = 0.25
        Rig.metrics.hitches = Rig.metrics.hitches + 1
    end
    Rig.velocity(state, flight, dt, n2.rigMaxMs)
    local shift = ProjectALife.EndingRules.shiftFor(flight, numbers)
    local bx, by = flight.x + shift, flight.y + shift
    local lead = n2.cameraLagUpdates / Rig.updates(fps, n2)
    local tx, ty = bx + state.vx * lead, by + state.vy * lead
    if state.x == nil then
        state.x, state.y = tx, ty
    else
        local dx, dy = tx - state.x, ty - state.y
        if dx * dx + dy * dy > n2.rigSnapTiles * n2.rigSnapTiles then
            state.x, state.y = tx, ty
            Rig.metrics.snaps = Rig.metrics.snaps + 1
        else
            local mx, my = bx - state.bx, by - state.by
            local reach = n2.rigMaxMs * dt
            local span = math.sqrt(mx * mx + my * my)
            if span > reach and span > 0 then
                mx, my = mx / span * reach, my / span * reach
            end
            local px, py = state.x + mx, state.y + my
            local pull = 1 - math.exp(-dt / (n2.rigTauMs / 1000))
            state.x, state.y = px + (tx - px) * pull, py + (ty - py) * pull
        end
    end
    state.bx, state.by, state.tx, state.ty = bx, by, tx, ty
    Rig.metrics.steps = Rig.metrics.steps + 1
    return state.x, state.y, 0
end

return Rig
