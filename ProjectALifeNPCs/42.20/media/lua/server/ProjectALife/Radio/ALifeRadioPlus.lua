require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeFeatures"
require "ProjectALife/Radio/ALifeRadioDirector"

ProjectALife = ProjectALife or {}

local Plus = {
    data = {
        hordeCount = 10,
        hordeMax = 24,
        hordeRingMin = 9,
        hordeRingMax = 16,
        keepNearTiles = 35,
        lureTiles = 28,
        lureRadius = 45,
        lureVolume = 70,
        tipChance = 0.35,
        markerPrefix = "Radio",
    },
    metrics = { hordeAsked = 0, hordeMade = 0, hordeDropped = 0, hordeKept = 0, lures = 0, tips = 0, tipRefused = 0, marks = 0, unmarks = 0 },
}
ProjectALife.RadioPlus = Plus

function Plus.on(name)
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Radio")) then return false end
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled(name) == true
end

function Plus.api()
    return ProjectALife.RadioDirector.api()
end

function Plus.enter(inst, nodeId, node)
    local horde = type(node) == "table" and node.horde or nil
    if horde == nil or inst.horde ~= nil or not Plus.on("followa_radio_horde") then return false end
    local api = Plus.api()
    if type(api.spawnZombies) ~= "function" then return false end
    local count = math.max(1, math.min(Plus.data.hordeMax, math.floor(tonumber(horde.count) or Plus.data.hordeCount)))
    Plus.metrics.hordeAsked = Plus.metrics.hordeAsked + count
    local made, handles = api.spawnZombies(inst.place, count, tonumber(horde.radius))
    made = tonumber(made) or 0
    inst.horde = { made = made, handles = type(handles) == "table" and handles or {} }
    Plus.metrics.hordeMade = Plus.metrics.hordeMade + made
    return made > 0
end

function Plus.lure(inst)
    if not Plus.on("followa_radio_horde") or inst.horde == nil then return false end
    local api = Plus.api()
    local entry = ProjectALife.RadioDirector.entryOf(inst)
    if entry == nil or type(api.noise) ~= "function" or inst.place == nil then return false end
    local dx, dy = inst.place.x - entry.x, inst.place.y - entry.y
    local len = math.max(1, math.sqrt(dx * dx + dy * dy))
    local reach = Plus.data.lureTiles
    inst.horde.lured = api.noise(inst.place.x + dx / len * reach, inst.place.y + dy / len * reach, inst.place.z or 0) == true
    Plus.metrics.lures = Plus.metrics.lures + (inst.horde.lured and 1 or 0)
    return inst.horde.lured
end

function Plus.accepted(inst)
    if not Plus.on("followa_radio_marker") or inst.marked == true then return false end
    local api = Plus.api()
    local entry = ProjectALife.RadioDirector.entryOf(inst)
    if entry == nil or type(api.card) ~= "function" or inst.place == nil then return false end
    inst.marked = true
    Plus.metrics.marks = Plus.metrics.marks + 1
    local rules = ProjectALife.RadioRules
    local name = Plus.data.markerPrefix .. ": " .. rules.text(inst.def.title)
    return api.card(entry, { id = inst.id, kind = "mark", x = math.floor(inst.place.x), y = math.floor(inst.place.y), name = name }) ~= false
end

function Plus.finished(inst, outcome)
    if type(outcome) ~= "table" or outcome.tip ~= true or not Plus.on("followa_radio_tip") then return false end
    local api = Plus.api()
    local entry = ProjectALife.RadioDirector.entryOf(inst)
    if entry == nil or type(api.tipOff) ~= "function" or api.random() >= Plus.data.tipChance then return false end
    local ok = api.tipOff(entry.player) == true
    if ok then Plus.metrics.tips = Plus.metrics.tips + 1 else Plus.metrics.tipRefused = Plus.metrics.tipRefused + 1 end
    return ok
end

function Plus.cleanup(inst, reason)
    local horde = inst.horde
    if horde == nil then return 0 end
    inst.horde = nil
    if reason == "resolved" or #horde.handles == 0 then return 0 end
    local api = Plus.api()
    if type(api.dropZombies) ~= "function" then return 0 end
    local entry = ProjectALife.RadioDirector.entryOf(inst)
    local dropped, kept = api.dropZombies(horde.handles, entry, Plus.data.keepNearTiles)
    Plus.metrics.hordeDropped = Plus.metrics.hordeDropped + (tonumber(dropped) or 0)
    Plus.metrics.hordeKept = Plus.metrics.hordeKept + (tonumber(kept) or 0)
    return tonumber(dropped) or 0
end

function Plus.rumorFor(state, rng)
    local events = ProjectALife.RadioEvents
    local rows = {}
    for id, outcomeId in pairs(state.memory or {}) do
        local def = events.get(id)
        for _, row in ipairs(def ~= nil and def.rumor or {}) do
            if row.outcome == outcomeId then rows[#rows + 1] = row.text end
        end
    end
    table.sort(rows)
    if #rows == 0 then return nil end
    return rows[1 + math.floor(rng() * #rows) % #rows]
end

function Plus.qaText()
    local m = Plus.metrics
    return " plus{horde=" .. tostring(m.hordeMade) .. "/" .. tostring(m.hordeAsked) .. " dropped=" .. tostring(m.hordeDropped)
        .. " kept=" .. tostring(m.hordeKept) .. " tips=" .. tostring(m.tips) .. "/" .. tostring(m.tipRefused)
        .. " marks=" .. tostring(m.marks) .. "}"
end

return Plus
