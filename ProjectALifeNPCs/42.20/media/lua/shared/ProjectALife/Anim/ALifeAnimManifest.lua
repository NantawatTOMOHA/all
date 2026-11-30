require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Records/ALifeAnimDataIndex"

ProjectALife = ProjectALife or {}

local Manifest = {
    byId = {},
    order = {},
    byRow = {},
    gate = "ALifeCombatAssetPreview",
    installed = false,
    metrics = { families = 0, rows = 0, presets = 0, refused = 0, loco = 0, twins = 0, missing = 0, lastRefusal = "-" },
}
ProjectALife.AnimManifest = Manifest

function Manifest.on(row)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(row) == true
end

function Manifest.register(item, entry)
    local row = { id = entry.id, kind = entry.kind, row = item.row, family = item.family, arms = entry.arms,
        mask = entry.mask == true, root = entry.root == true, specs = entry.specs, variants = entry.variants,
        twin = entry.twin == true, timeoutMs = entry.timeoutMs, gait = entry.gait, pace = entry.pace,
        states = entry.states, combat = entry.combat == true }
    if entry.kind == "bump" or entry.kind == "held" or entry.kind == "twin" then
        local variants = {}
        for index = 1, #entry.variants do variants[index] = { bumpType = entry.variants[index] } end
        local animations = ProjectALife.Animations
        local ok, refusal = animations.registerPreset({ id = entry.id, bumpType = entry.variants[1], hidden = true,
            held = entry.kind == "held", combat = entry.combat == true, gate = Manifest.gate, styled = true,
            timeoutMs = entry.kind ~= "held" and entry.timeoutMs or nil, variants = variants })
        if not ok then
            Manifest.metrics.refused = Manifest.metrics.refused + 1
            Manifest.metrics.lastRefusal = tostring(refusal) .. ":" .. tostring(entry.id)
            return false
        end
        Manifest.metrics.presets = Manifest.metrics.presets + 1
        if row.twin then Manifest.metrics.twins = Manifest.metrics.twins + 1 end
    else
        Manifest.metrics.loco = Manifest.metrics.loco + 1
    end
    Manifest.byId[row.id] = row
    Manifest.order[#Manifest.order + 1] = row.id
    local list = Manifest.byRow[item.row]
    if list == nil then
        list = {}
        Manifest.byRow[item.row] = list
    end
    list[#list + 1] = row.id
    Manifest.metrics.rows = Manifest.metrics.rows + 1
    return true
end

function Manifest.install()
    if Manifest.installed == true then return false end
    Manifest.installed = true
    local index = ProjectALife.AnimDataIndex
    if type(index) ~= "table" then return false end
    for position = 1, #index do
        local item = index[position]
        pcall(require, item.module)
        local data = ProjectALife.AnimData ~= nil and ProjectALife.AnimData[item.family] or nil
        if type(data) == "table" and type(data.rows) == "table" then
            Manifest.metrics.families = Manifest.metrics.families + 1
            for entry = 1, #data.rows do
                local ok = pcall(Manifest.register, item, data.rows[entry])
                if not ok then Manifest.metrics.refused = Manifest.metrics.refused + 1 end
            end
        else
            Manifest.metrics.missing = Manifest.metrics.missing + 1
        end
    end
    return true
end

function Manifest.row(id)
    return Manifest.byId[id]
end

function Manifest.delivered(id)
    local row = Manifest.byId[id]
    return row ~= nil and row.twin ~= true
end

function Manifest.usable(id)
    local row = Manifest.byId[id]
    if row == nil then return false end
    if row.mask == true and not Manifest.on("anim4_mask") then return false end
    return Manifest.on(row.row)
end

function Manifest.clipMs(id)
    local row = Manifest.byId[id]
    local pad = 150
    return row ~= nil and row.timeoutMs ~= nil and row.timeoutMs - pad or nil
end

function Manifest.count()
    return #Manifest.order
end

function Manifest.qaLine()
    local m = Manifest.metrics
    return "[ALIFE-QA] AnimManifest: families=" .. m.families .. " rows=" .. m.rows .. " presets=" .. m.presets
        .. " loco=" .. m.loco .. " twins=" .. m.twins .. " refused=" .. m.refused .. " missing=" .. m.missing
        .. " lastRefusal=" .. tostring(m.lastRefusal)
end

Manifest.install()

return Manifest
