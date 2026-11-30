require "ProjectALife/Builder/ALifeDevLimits"

ProjectALife = ProjectALife or {}

local Protocol = {
    module = "ProjectALifeBuilder",
    commands = {
        stampHave = true, stampUpload = true, stampPreview = true, stampPlace = true, stampCancel = true,
        stampUndo = true, stampList = true, alifeInfo = true,
    },
    keyMax = 40,
    nameMax = 60,
}
ProjectALife.BuilderProtocol = Protocol

function Protocol.int(value, low, high)
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then return nil end
    value = math.floor(value)
    if value < low or value > high then return nil end
    return value
end

function Protocol.key(value)
    if type(value) ~= "string" or #value < 4 or #value > Protocol.keyMax then return nil end
    if string.find(value, "^[%w_%-]+$") == nil then return nil end
    return value
end

function Protocol.flag(value)
    return value == true
end

function Protocol.target(args)
    local L = ProjectALife.BuilderLimits
    if type(args) ~= "table" then return nil, "bad_payload" end
    local key = Protocol.key(args.key)
    if key == nil then return nil, "bad_key" end
    local x = Protocol.int(args.x, -L.maxCoord, L.maxCoord)
    local y = Protocol.int(args.y, -L.maxCoord, L.maxCoord)
    local z = Protocol.int(args.z, L.minZ, L.maxZ)
    if x == nil or y == nil or z == nil then return nil, "bad_target" end
    local rot = Protocol.int(args.rot, 0, 3)
    if rot == nil then return nil, "bad_rotation" end
    local dz = Protocol.int(args.dz or 0, -L.maxOffset, L.maxOffset)
    if dz == nil then return nil, "bad_offset" end
    return { key = key, x = x, y = y, z = z, rot = rot, dz = dz, replace = Protocol.flag(args.replace) }
end

function Protocol.chunk(args)
    local L = ProjectALife.BuilderLimits
    if type(args) ~= "table" then return nil, "bad_payload" end
    local seq = Protocol.int(args.seq, 1, 100000)
    if seq == nil then return nil, "bad_sequence" end
    local lines = args.lines
    if type(lines) ~= "table" then return nil, "bad_lines" end
    local out, bytes = {}, 0
    for index = 1, L.chunkLines + 1 do
        local line = lines[index]
        if line == nil then break end
        if index > L.chunkLines then return nil, "chunk_too_long" end
        if type(line) ~= "string" or #line > L.maxLineBytes then return nil, "bad_line" end
        if string.find(line, "[\r\n]") ~= nil then return nil, "bad_line" end
        bytes = bytes + #line + 1
        if bytes > L.chunkBytes then return nil, "chunk_too_big" end
        out[index] = line
    end
    if #out == 0 then return nil, "bad_lines" end
    local name = args.name
    if name ~= nil and (type(name) ~= "string" or #name > Protocol.nameMax) then return nil, "bad_name" end
    return { seq = seq, lines = out, last = args.last == true, bytes = bytes, name = name }
end

function Protocol.region(args)
    local L = ProjectALife.BuilderLimits
    if type(args) ~= "table" then return nil, "bad_payload" end
    local r = {}
    local names = { "x1", "y1", "x2", "y2" }
    for index = 1, #names do
        r[names[index]] = Protocol.int(args[names[index]], -L.maxCoord, L.maxCoord)
        if r[names[index]] == nil then return nil, "bad_area" end
    end
    r.z1 = Protocol.int(args.z1, L.minZ, L.maxZ)
    r.z2 = Protocol.int(args.z2, L.minZ, L.maxZ)
    r.ax = Protocol.int(args.ax, -L.maxCoord, L.maxCoord)
    r.ay = Protocol.int(args.ay, -L.maxCoord, L.maxCoord)
    r.az = Protocol.int(args.az, L.minZ, L.maxZ)
    if r.z1 == nil or r.z2 == nil or r.ax == nil or r.ay == nil or r.az == nil then return nil, "bad_area" end
    if r.x2 < r.x1 or r.y2 < r.y1 or r.z2 < r.z1 then return nil, "bad_area" end
    if r.x2 - r.x1 + 1 > L.maxSide or r.y2 - r.y1 + 1 > L.maxSide or r.z2 - r.z1 + 1 > L.maxFloors then
        return nil, "area_too_big"
    end
    return r
end

return Protocol
