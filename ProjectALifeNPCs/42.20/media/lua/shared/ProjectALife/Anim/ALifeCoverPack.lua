require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Anim/ALifeAnimManifest"
require "ProjectALife/Records/ALifeCoverAnimData"

ProjectALife = ProjectALife or {}

local Pack = {
    data = ProjectALife.CoverAnimData,
    owned = {},
    list = {},
    missing = {},
    installed = false,
}
ProjectALife.CoverPack = Pack

function Pack.add(id)
    if type(id) ~= "string" or Pack.owned[id] ~= nil then return end
    local row = ProjectALife.AnimManifest.row(id)
    if row == nil then
        Pack.missing[#Pack.missing + 1] = id
        Pack.owned[id] = false
        return
    end
    Pack.owned[id] = true
    Pack.list[#Pack.list + 1] = id
end

function Pack.addTable(value)
    if type(value) == "string" then
        Pack.add(value)
    elseif type(value) == "table" then
        for _, inner in pairs(value) do Pack.addTable(inner) end
    end
end

function Pack.install()
    if Pack.installed == true then return false end
    Pack.installed = true
    Pack.addTable(Pack.data.ids)
    local look = Pack.data.look
    for _, value in pairs(look) do
        if string.find(value, "%%s") ~= nil then
            for _, cls in ipairs(Pack.data.classes) do Pack.add(string.format(value, cls)) end
        else
            Pack.add(value)
        end
    end
    Pack.addTable(Pack.data.unarmed)
    table.sort(Pack.list)
    return true
end

function Pack.isOurs(id)
    return Pack.owned[id] == true
end

function Pack.eligible(id, dry)
    if Pack.owned[id] ~= true then return false end
    local manifest = ProjectALife.AnimManifest
    local row = manifest.row(id)
    if row == nil or row.twin == true then return false end
    if dry == true then return true end
    if not manifest.on(row.row) then return false end
    if row.mask == true or row.root == true then
        if not (manifest.on("anim4_mask") and manifest.on("anim4_core")) then return false end
    end
    return true
end

function Pack.clipMs(id)
    return ProjectALife.AnimManifest.clipMs(id)
end

function Pack.idsOf(cls)
    return Pack.data.ids[cls]
end

function Pack.baseFor(cls, kind, low)
    local ids = Pack.data.ids[cls]
    if ids == nil then return nil end
    if kind == "fence" then return ids.fence end
    if kind == "high" then return ids.high end
    if kind == "corner" and low ~= true then return ids.high end
    return ids.base
end

function Pack.cycleFor(cls, kind, low, side, blind)
    local ids = Pack.data.ids[cls]
    if ids == nil then return nil end
    if kind == "low" then return blind and ids.blind or ids.peek end
    if kind == "corner" then
        local group = low == true and ids.corner.crouch or ids.corner.stand
        return group[side == "right" and "right" or "left"]
    end
    return nil
end

function Pack.shotFor(cls, kind, low, side, blind)
    local ids = Pack.data.ids[cls]
    if ids == nil then return nil end
    if kind == "fence" then return ids.fence.shot end
    local cycle = Pack.cycleFor(cls, kind, low, side, blind)
    return cycle ~= nil and cycle.shot or nil
end

Pack.install()

return Pack
