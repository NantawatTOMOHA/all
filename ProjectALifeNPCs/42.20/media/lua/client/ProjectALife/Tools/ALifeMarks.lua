require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

if ProjectALife.Marks ~= nil then return ProjectALife.Marks end

local Marks = {
    items = {},
    nextId = 1,
    pending = nil,
    cellSize = 256,
    maxMarks = 200,
    maxNote = 200,
    stateFile = "alife_marks_state.txt",
    exportFile = "alife_marks.txt",
    stateHeader = "alife_marks_state 1",
    loaded = false,
    dirty = false,
    listeners = {},
    metrics = { added = 0, removed = 0, saved = 0, loaded = 0, exported = 0, refused = 0 },
}
ProjectALife.Marks = Marks

function Marks.on()
    return ProjectALife.Experiments.enabled("tools_marks")
end

function Marks.cellOf(x, y)
    local size = Marks.cellSize
    local cx, cy = math.floor(x / size), math.floor(y / size)
    return cx, cy, x - cx * size, y - cy * size
end

function Marks.clean(text, limit)
    text = tostring(text or "")
    text = string.gsub(text, "[%c|]", " ")
    text = string.gsub(text, "%s+", " ")
    text = string.gsub(text, "^ ", "")
    text = string.gsub(text, " $", "")
    if limit ~= nil and #text > limit then text = string.sub(text, 1, limit) end
    return text
end

function Marks.token(text)
    text = Marks.clean(text, 80)
    text = string.gsub(text, " ", "_")
    if text == "" then return "-" end
    return text
end

function Marks.watch(fn)
    if type(fn) ~= "function" then return end
    for index = 1, #Marks.listeners do
        if Marks.listeners[index] == fn then return end
    end
    Marks.listeners[#Marks.listeners + 1] = fn
end

function Marks.changed()
    Marks.dirty = true
    for index = 1, #Marks.listeners do Marks.listeners[index](Marks) end
    Marks.save()
end

function Marks.describe(square)
    if square == nil or type(square.getX) ~= "function" then return nil end
    local info = { x = math.floor(square:getX()), y = math.floor(square:getY()), z = math.floor(square:getZ()),
        tile = "-", room = "none" }
    local floorName
    if type(square.getFloor) == "function" then
        local floor = square:getFloor()
        if floor ~= nil and type(floor.getSprite) == "function" then
            local sprite = floor:getSprite()
            if sprite ~= nil and type(sprite.getName) == "function" and sprite:getName() ~= nil then
                floorName = tostring(sprite:getName())
                info.tile = floorName
            end
        end
    end
    if type(square.getObjects) == "function" then
        local objects = square:getObjects()
        if objects ~= nil then
            for index = objects:size() - 1, 0, -1 do
                local object = objects:get(index)
                local sprite = object ~= nil and type(object.getSprite) == "function" and object:getSprite() or nil
                local name = sprite ~= nil and type(sprite.getName) == "function" and sprite:getName() or nil
                if name ~= nil and tostring(name) ~= floorName
                        and not (type(instanceof) == "function" and instanceof(object, "IsoWorldInventoryObject")) then
                    info.object = tostring(name)
                    break
                end
            end
        end
    end
    if type(square.getRoom) == "function" then
        local room = square:getRoom()
        if room ~= nil and type(room.getName) == "function" and room:getName() ~= nil then info.room = tostring(room:getName()) end
    end
    return info
end

function Marks.list()
    return Marks.items
end

function Marks.add(x, y, z, label)
    if tonumber(x) == nil or tonumber(y) == nil then return nil, "bad_coordinates" end
    local mark, why = Marks.addPoint({ x = math.floor(x), y = math.floor(y), z = math.floor(tonumber(z) or 0), tile = "-", room = "none" })
    if mark == nil then return nil, why end
    if label ~= nil then Marks.setNote(mark.n, label) end
    return mark
end

function Marks.get(id)
    for index = 1, #Marks.items do
        if Marks.items[index].n == id then return Marks.items[index], index end
    end
    return nil
end

function Marks.room()
    if #Marks.items >= Marks.maxMarks then
        Marks.metrics.refused = Marks.metrics.refused + 1
        return false
    end
    return true
end

function Marks.addPoint(info)
    if type(info) ~= "table" or not Marks.room() then return nil, "full" end
    local mark = { n = Marks.nextId, kind = "point", x = info.x, y = info.y, z = info.z,
        tile = Marks.token(info.tile), room = Marks.token(info.room), object = info.object and Marks.token(info.object) or nil, note = "" }
    Marks.nextId = Marks.nextId + 1
    Marks.items[#Marks.items + 1] = mark
    Marks.metrics.added = Marks.metrics.added + 1
    Marks.changed()
    return mark
end

function Marks.cornerA(info)
    if type(info) ~= "table" then return nil end
    Marks.pending = { x = info.x, y = info.y, z = info.z, tile = Marks.token(info.tile), room = Marks.token(info.room) }
    Marks.changed()
    return Marks.pending
end

function Marks.cornerB(info)
    local a = Marks.pending
    if a == nil then return nil, "no_corner_a" end
    if type(info) ~= "table" then return nil, "no_square" end
    if not Marks.room() then return nil, "full" end
    local mark = { n = Marks.nextId, kind = "area",
        x1 = math.min(a.x, info.x), y1 = math.min(a.y, info.y), x2 = math.max(a.x, info.x), y2 = math.max(a.y, info.y),
        z1 = math.min(a.z, info.z), z2 = math.max(a.z, info.z), tile = a.tile, room = a.room, note = "" }
    Marks.nextId = Marks.nextId + 1
    Marks.items[#Marks.items + 1] = mark
    Marks.pending = nil
    Marks.metrics.added = Marks.metrics.added + 1
    Marks.changed()
    return mark
end

function Marks.cancelPending()
    if Marks.pending == nil then return false end
    Marks.pending = nil
    Marks.changed()
    return true
end

function Marks.remove(id)
    local _, index = Marks.get(id)
    if index == nil then return false end
    table.remove(Marks.items, index)
    Marks.metrics.removed = Marks.metrics.removed + 1
    Marks.changed()
    return true
end

function Marks.setNote(id, text)
    local mark = Marks.get(id)
    if mark == nil then return false end
    local note = Marks.clean(text, Marks.maxNote)
    if note == mark.note then return true end
    mark.note = note
    Marks.dirty = true
    return true
end

function Marks.clear()
    Marks.items = {}
    Marks.pending = nil
    Marks.nextId = 1
    Marks.changed()
end

function Marks.areaSize(mark)
    return mark.x2 - mark.x1 + 1, mark.y2 - mark.y1 + 1
end

function Marks.line(mark)
    local note = mark.note ~= "" and mark.note or "-"
    local tail = " tile=" .. tostring(mark.tile) .. (mark.object ~= nil and (" obj=" .. mark.object) or "")
        .. " room=" .. tostring(mark.room) .. " note=" .. note
    if mark.kind == "point" then
        local cx, cy, rx, ry = Marks.cellOf(mark.x, mark.y)
        return string.format("M%d point x=%d y=%d z=%d cell=%dx%d rel=%dx%d", mark.n, mark.x, mark.y, mark.z, cx, cy, rx, ry) .. tail
    end
    local cx, cy, rx, ry = Marks.cellOf(mark.x1, mark.y1)
    local ex, ey = Marks.cellOf(mark.x2, mark.y2)
    local w, h = Marks.areaSize(mark)
    local text = string.format("M%d area x1=%d y1=%d x2=%d y2=%d z1=%d z2=%d size=%dx%d cell=%dx%d rel=%dx%d",
        mark.n, mark.x1, mark.y1, mark.x2, mark.y2, mark.z1, mark.z2, w, h, cx, cy, rx, ry)
    if ex ~= cx or ey ~= cy then text = text .. string.format(" cell2=%dx%d", ex, ey) end
    return text .. tail
end

function Marks.coordText(mark)
    local line = Marks.line(mark)
    local cut = string.find(line, " note=", 1, true)
    if cut ~= nil then line = string.sub(line, 1, cut - 1) end
    return (string.gsub(line, "^M%d+ %a+ ", ""))
end

function Marks.lines()
    local lines = {}
    for index = 1, #Marks.items do lines[index] = Marks.line(Marks.items[index]) end
    return lines
end

function Marks.text()
    return table.concat(Marks.lines(), "\n")
end

function Marks.serialize()
    local lines = { Marks.stateHeader, "next|" .. tostring(Marks.nextId) }
    local a = Marks.pending
    if a ~= nil then
        lines[#lines + 1] = string.format("pending|%d|%d|%d|%s|%s", a.x, a.y, a.z, a.tile, a.room)
    end
    for index = 1, #Marks.items do
        local m = Marks.items[index]
        if m.kind == "point" then
            lines[#lines + 1] = string.format("point|%d|%d|%d|%d|%s|%s|%s|%s", m.n, m.x, m.y, m.z, m.tile, m.room, m.object or "-", m.note)
        else
            lines[#lines + 1] = string.format("area|%d|%d|%d|%d|%d|%d|%d|%s|%s|%s", m.n, m.x1, m.y1, m.x2, m.y2, m.z1, m.z2, m.tile, m.room, m.note)
        end
    end
    return lines
end

function Marks.split(line)
    local parts = {}
    for piece in string.gmatch(line .. "|", "([^|]*)|") do parts[#parts + 1] = piece end
    return parts
end

function Marks.number(text)
    local value = tonumber(text)
    if value == nil then return nil end
    return math.floor(value)
end

function Marks.parse(lines)
    local list, nextId, pending, top = {}, 1, nil, 0
    if type(lines) ~= "table" or lines[1] ~= Marks.stateHeader then return nil, "bad_header" end
    for index = 2, #lines do
        local p = Marks.split(lines[index])
        local kind = p[1]
        if kind == "next" then
            nextId = Marks.number(p[2]) or nextId
        elseif kind == "pending" and #p >= 6 then
            local x, y, z = Marks.number(p[2]), Marks.number(p[3]), Marks.number(p[4])
            if x ~= nil and y ~= nil and z ~= nil then pending = { x = x, y = y, z = z, tile = Marks.token(p[5]), room = Marks.token(p[6]) } end
        elseif kind == "point" and #p >= 9 then
            local n, x, y, z = Marks.number(p[2]), Marks.number(p[3]), Marks.number(p[4]), Marks.number(p[5])
            if n ~= nil and x ~= nil and y ~= nil and z ~= nil and #list < Marks.maxMarks then
                list[#list + 1] = { n = n, kind = "point", x = x, y = y, z = z, tile = Marks.token(p[6]), room = Marks.token(p[7]),
                    object = p[8] ~= "-" and Marks.token(p[8]) or nil, note = Marks.clean(p[9], Marks.maxNote) }
                if n > top then top = n end
            end
        elseif kind == "area" and #p >= 11 then
            local n = Marks.number(p[2])
            local x1, y1, x2, y2 = Marks.number(p[3]), Marks.number(p[4]), Marks.number(p[5]), Marks.number(p[6])
            local z1, z2 = Marks.number(p[7]), Marks.number(p[8])
            if n ~= nil and x1 ~= nil and y1 ~= nil and x2 ~= nil and y2 ~= nil and z1 ~= nil and z2 ~= nil and #list < Marks.maxMarks then
                list[#list + 1] = { n = n, kind = "area", x1 = math.min(x1, x2), y1 = math.min(y1, y2), x2 = math.max(x1, x2),
                    y2 = math.max(y1, y2), z1 = math.min(z1, z2), z2 = math.max(z1, z2), tile = Marks.token(p[9]),
                    room = Marks.token(p[10]), note = Marks.clean(p[11], Marks.maxNote) }
                if n > top then top = n end
            end
        end
    end
    if nextId <= top then nextId = top + 1 end
    return { list = list, nextId = nextId, pending = pending }
end

Marks.io = {}

function Marks.io.read(name)
    if type(getFileReader) ~= "function" then return nil end
    local reader = getFileReader(name, false)
    if reader == nil then return nil end
    local lines = {}
    while true do
        local line = reader:readLine()
        if line == nil then break end
        lines[#lines + 1] = line
    end
    reader:close()
    return lines
end

function Marks.io.write(name, lines)
    if type(getFileWriter) ~= "function" then return false end
    local writer = getFileWriter(name, true, false)
    if writer == nil then return false end
    for index = 1, #lines do writer:write(lines[index] .. "\n") end
    writer:close()
    return true
end

function Marks.save()
    local ok = Marks.io.write(Marks.stateFile, Marks.serialize())
    if ok then
        Marks.dirty = false
        Marks.metrics.saved = Marks.metrics.saved + 1
    end
    return ok == true
end

function Marks.flush()
    if Marks.dirty then return Marks.save() end
    return false
end

function Marks.load()
    if Marks.loaded then return false end
    Marks.loaded = true
    local lines = Marks.io.read(Marks.stateFile)
    if lines == nil then return false end
    local data = Marks.parse(lines)
    if data == nil then return false end
    Marks.items, Marks.nextId, Marks.pending = data.list, data.nextId, data.pending
    Marks.metrics.loaded = #data.list
    Marks.dirty = false
    for index = 1, #Marks.listeners do Marks.listeners[index](Marks) end
    return true
end

function Marks.export()
    if #Marks.items == 0 then return false, "empty" end
    local ok = Marks.io.write(Marks.exportFile, Marks.lines())
    if not ok then return false, "write_failed" end
    Marks.metrics.exported = Marks.metrics.exported + 1
    return true
end

function Marks.copyCoords(mark)
    if mark == nil then return false, "empty" end
    if type(Clipboard) ~= "table" or type(Clipboard.setClipboard) ~= "function" then return false, "no_clipboard" end
    Clipboard.setClipboard(Marks.coordText(mark))
    return true
end

function Marks.copy()
    if #Marks.items == 0 then return false, "empty" end
    if type(Clipboard) ~= "table" or type(Clipboard.setClipboard) ~= "function" then return false, "no_clipboard" end
    Clipboard.setClipboard(Marks.text())
    return true
end

function Marks.boot()
    if not Marks.on() then return false end
    Marks.load()
    return true
end

if Events ~= nil then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Marks.boot) end
end

return Marks
