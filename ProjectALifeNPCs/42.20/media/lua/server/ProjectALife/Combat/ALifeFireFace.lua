require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Combat/ALifeCombatCore"
require "ProjectALife/Combat/ALifeAimAlign"

ProjectALife = ProjectALife or {}

if ProjectALife.FireFace ~= nil then return ProjectALife.FireFace end

local Face = {
    row = "fireface_gate",
    settings = { coneDeg = 35, restMs = 150 },
    metrics = {
        checked = 0, refused = 0, snaps = 0, contactNil = 0, unmeasured = 0, degenerate = 0,
        maxReleased = 0, refusedBy = {}, overFired = {}, bypass = {},
    },
}

ProjectALife.FireFace = Face

function Face.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(Face.row) == true
end

function Face.cone()
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.settings) == "table" then
        local custom = tonumber(combat.settings.fireFacingMaxDeg)
        if custom ~= nil and custom > 0 then return custom end
    end
    return Face.settings.coneDeg
end

function Face.measure(shell, target)
    local align = ProjectALife.AimAlign
    if align == nil or type(align.errorTo) ~= "function" or type(align.xyOf) ~= "function" then return nil, "unmeasured" end
    if shell == nil or type(shell.getForwardDirection) ~= "function" then return nil, "unmeasured" end
    if target == nil or type(target.getX) ~= "function" or type(target.getY) ~= "function" then return nil, "unmeasured" end
    local ok, tx, ty = pcall(function() return target:getX(), target:getY() end)
    if not ok or tonumber(tx) == nil or tonumber(ty) == nil then return nil, "unmeasured" end
    local fine, err = pcall(align.errorTo, shell, tx, ty)
    if not fine then return nil, "unmeasured" end
    if err ~= nil then return err, nil end
    local sx, sy = align.xyOf(shell)
    if sx == nil or sy == nil then return nil, "unmeasured" end
    local dx, dy = tx - sx, ty - sy
    local minReach = type(align.data) == "table" and tonumber(align.data.minReach) or 0.35
    if math.sqrt(dx * dx + dy * dy) < minReach then return nil, "contact" end
    return nil, "degenerate"
end

function Face.nilBad(shell, target)
    if not Face.on() then return false end
    local err, why = Face.measure(shell, target)
    if err ~= nil then return false end
    local m = Face.metrics
    if why == "degenerate" then
        m.degenerate = m.degenerate + 1
        return true
    end
    if why == "contact" then m.contactNil = m.contactNil + 1 else m.unmeasured = m.unmeasured + 1 end
    return false
end

function Face.turn(shell, target, now)
    local m = Face.metrics
    m.snaps = m.snaps + 1
    local align = ProjectALife.AimAlign
    if align ~= nil and type(align.snap) == "function" and type(target.getX) == "function" then
        pcall(align.snap, shell, target:getX(), target:getY(), now)
    end
    local funnel = ProjectALife.FireFunnel
    if funnel ~= nil and type(funnel.rows) == "table" then
        local rec = funnel.rows[shell]
        if rec ~= nil then
            rec.burstLeft = 0
            rec.restUntil = now + Face.settings.restMs
        end
    end
end

function Face.gate(shell, target, path, now)
    local m = Face.metrics
    m.checked = m.checked + 1
    now = tonumber(now) or 0
    local err, why = Face.measure(shell, target)
    local bad = false
    if err ~= nil then
        bad = err > Face.cone()
        if not bad and err > m.maxReleased then m.maxReleased = err end
    elseif why == "degenerate" then
        m.degenerate = m.degenerate + 1
        bad = true
    elseif why == "contact" then
        m.contactNil = m.contactNil + 1
    else
        m.unmeasured = m.unmeasured + 1
    end
    if not bad then return false end
    path = tostring(path or "attack")
    if not Face.on() then
        m.overFired[path] = (m.overFired[path] or 0) + 1
        return false
    end
    m.refused = m.refused + 1
    m.refusedBy[path] = (m.refusedBy[path] or 0) + 1
    Face.turn(shell, target, now)
    return true
end

function Face.bypass(kind)
    local ledger = Face.metrics.bypass
    kind = tostring(kind or "other")
    ledger[kind] = (ledger[kind] or 0) + 1
end

function Face.top(ledger)
    local keys = {}
    for key in pairs(ledger) do keys[#keys + 1] = key end
    table.sort(keys)
    local parts = {}
    for _, key in ipairs(keys) do parts[#parts + 1] = key .. "=" .. ledger[key] end
    if #parts == 0 then return "-" end
    return table.concat(parts, ",")
end

function Face.line()
    local m = Face.metrics
    return "[ALIFE-FUNNEL] face row=" .. (Face.on() and "on" or "off") .. " cone=" .. Face.cone() .. " checked=" .. m.checked
        .. " refused=" .. m.refused .. " snaps=" .. m.snaps .. " maxReleasedDeg=" .. string.format("%.1f", m.maxReleased)
        .. " overConeFired=" .. Face.top(m.overFired) .. " refusedBy=" .. Face.top(m.refusedBy)
        .. " contactNil=" .. m.contactNil .. " unmeasured=" .. m.unmeasured .. " degenerate=" .. m.degenerate
        .. " bypass=" .. Face.top(m.bypass)
end

return Face
