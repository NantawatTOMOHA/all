require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Admin/ALifeGmData"

ProjectALife = ProjectALife or {}

if ProjectALife.GmPlan ~= nil then return ProjectALife.GmPlan end

local Plan = {
    items = {},
    nextId = 1,
    loaded = false,
    dirty = false,
    listeners = {},
    stateFile = "alife_gm_plan_state.txt",
    exportFile = "alife_scenario.txt",
    stateHeader = "alife_gm_plan 1",
    metrics = { added = 0, removed = 0, saved = 0, loaded = 0, exported = 0, copied = 0, refused = 0 },
}
ProjectALife.GmPlan = Plan

Plan.types = { spawn = "S", order = "O", place = "P" }
Plan.numeric = { x = true, y = true, z = true, count = true, hours = true, length = true, markId = true, squadSize = true,
    squadX = true, squadY = true, ts = true, id = true }

function Plan.on()
    return ProjectALife.Experiments.enabled("gmtools")
end

function Plan.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Plan.watch(fn)
    if type(fn) ~= "function" then return end
    for index = 1, #Plan.listeners do
        if Plan.listeners[index] == fn then return end
    end
    Plan.listeners[#Plan.listeners + 1] = fn
end

function Plan.changed()
    Plan.dirty = true
    for index = 1, #Plan.listeners do Plan.listeners[index](Plan) end
    Plan.save()
end

function Plan.clean(text, limit)
    text = tostring(text or "")
    text = string.gsub(text, "[%c|]", " ")
    text = string.gsub(text, "%s+", " ")
    text = string.gsub(text, "^ ", "")
    text = string.gsub(text, " $", "")
    if limit ~= nil and #text > limit then text = string.sub(text, 1, limit) end
    return text
end

function Plan.token(text)
    text = Plan.clean(text, 60)
    text = string.gsub(text, "[ =]", "_")
    if text == "" then return "-" end
    return text
end

function Plan.label(index)
    local entry = Plan.items[index]
    if entry == nil then return nil end
    return (Plan.types[entry.type] or "?") .. tostring(index)
end

function Plan.add(entry)
    if type(entry) ~= "table" or Plan.types[entry.type] == nil then return nil, "type" end
    if #Plan.items >= ProjectALife.GmData.caps.plan then
        Plan.metrics.refused = Plan.metrics.refused + 1
        return nil, "full"
    end
    local row = {}
    for key, value in pairs(entry) do row[key] = value end
    row.id = Plan.nextId
    row.ts = Plan.nowMs()
    row.note = Plan.clean(row.note, ProjectALife.GmData.caps.note)
    Plan.nextId = Plan.nextId + 1
    Plan.items[#Plan.items + 1] = row
    Plan.metrics.added = Plan.metrics.added + 1
    Plan.changed()
    return row, #Plan.items
end

function Plan.remove(index)
    if Plan.items[index] == nil then return false end
    table.remove(Plan.items, index)
    Plan.metrics.removed = Plan.metrics.removed + 1
    Plan.changed()
    return true
end

function Plan.move(index, delta)
    local target = index + delta
    if Plan.items[index] == nil or Plan.items[target] == nil then return false end
    Plan.items[index], Plan.items[target] = Plan.items[target], Plan.items[index]
    Plan.changed()
    return true
end

function Plan.setNote(index, text)
    local entry = Plan.items[index]
    if entry == nil then return false end
    entry.note = Plan.clean(text, ProjectALife.GmData.caps.note)
    Plan.changed()
    return true
end

function Plan.clear()
    local count = #Plan.items
    Plan.items = {}
    if count > 0 then Plan.changed() end
    return count
end

function Plan.where(entry)
    local text = "x=" .. tostring(entry.x) .. " y=" .. tostring(entry.y) .. " z=" .. tostring(entry.z)
    if entry.markId ~= nil then text = text .. " mark=M" .. tostring(entry.markId) end
    return text
end

function Plan.line(index)
    local entry = Plan.items[index]
    if entry == nil then return nil end
    local head = Plan.label(index) .. " " .. entry.type
    local body
    if entry.type == "spawn" then
        body = "faction=" .. Plan.token(entry.factionName or entry.faction) .. " faction_id=" .. Plan.token(entry.faction)
            .. " count=" .. tostring(entry.count) .. " role=" .. Plan.token(entry.role) .. " stance=" .. Plan.token(entry.stance)
            .. " behaviour=" .. Plan.token(entry.behaviour) .. " " .. Plan.where(entry)
    elseif entry.type == "order" then
        body = "squad=" .. Plan.token(entry.squadName) .. "/" .. Plan.token(entry.squadShort) .. " squad_id=" .. Plan.token(entry.squadId)
            .. " size=" .. tostring(entry.squadSize) .. " faction=" .. Plan.token(entry.squadFaction)
            .. " " .. Plan.token(entry.orderKind) .. " " .. Plan.where(entry)
        if entry.hours ~= nil then body = body .. " hours=" .. tostring(entry.hours) end
    else
        body = Plan.token(entry.preset) .. " dir=" .. Plan.token(entry.dir) .. " " .. Plan.where(entry)
            .. " faction=" .. Plan.token(entry.factionName or entry.faction)
        if entry.length ~= nil then body = body .. " length=" .. tostring(entry.length) end
    end
    return head .. " " .. body .. " note=" .. tostring(entry.note or "")
end

function Plan.lines()
    local lines = {}
    for index = 1, #Plan.items do lines[#lines + 1] = Plan.line(index) end
    return lines
end

function Plan.text()
    return table.concat(Plan.lines(), "\n")
end

function Plan.serialize()
    local lines = { Plan.stateHeader, "next|" .. tostring(Plan.nextId) }
    for _, entry in ipairs(Plan.items) do
        local keys = {}
        for key, value in pairs(entry) do
            if key ~= "type" and (type(value) == "number" or type(value) == "string") then keys[#keys + 1] = key end
        end
        table.sort(keys)
        local parts = { entry.type }
        for _, key in ipairs(keys) do
            parts[#parts + 1] = key .. "=" .. Plan.clean(tostring(entry[key]), ProjectALife.GmData.caps.note)
        end
        lines[#lines + 1] = table.concat(parts, "|")
    end
    return lines
end

function Plan.split(line)
    local parts = {}
    for piece in string.gmatch(line .. "|", "([^|]*)|") do parts[#parts + 1] = piece end
    return parts
end

function Plan.parse(lines)
    if type(lines) ~= "table" or lines[1] ~= Plan.stateHeader then return nil end
    local items, nextId, top = {}, 1, 0
    for index = 2, #lines do
        local parts = Plan.split(lines[index])
        if parts[1] == "next" then
            nextId = tonumber(parts[2]) or nextId
        elseif Plan.types[parts[1]] ~= nil and #items < ProjectALife.GmData.caps.plan then
            local entry = { type = parts[1] }
            for at = 2, #parts do
                local key, value = string.match(parts[at], "^([%w]+)=(.*)$")
                if key ~= nil then
                    if Plan.numeric[key] then entry[key] = tonumber(value) else entry[key] = value end
                end
            end
            if entry.id ~= nil and entry.id > top then top = entry.id end
            items[#items + 1] = entry
        end
    end
    if nextId <= top then nextId = top + 1 end
    return { items = items, nextId = nextId }
end

Plan.io = {}

function Plan.io.read(name)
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

function Plan.io.write(name, lines)
    if type(getFileWriter) ~= "function" then return false end
    local writer = getFileWriter(name, true, false)
    if writer == nil then return false end
    for index = 1, #lines do writer:write(lines[index] .. "\n") end
    writer:close()
    return true
end

function Plan.save()
    if Plan.io.write(Plan.stateFile, Plan.serialize()) then
        Plan.dirty = false
        Plan.metrics.saved = Plan.metrics.saved + 1
        return true
    end
    return false
end

function Plan.load()
    if Plan.loaded then return false end
    Plan.loaded = true
    local data = Plan.parse(Plan.io.read(Plan.stateFile))
    if data == nil then return false end
    Plan.items, Plan.nextId = data.items, data.nextId
    Plan.metrics.loaded = #data.items
    Plan.dirty = false
    for index = 1, #Plan.listeners do Plan.listeners[index](Plan) end
    return true
end

function Plan.export()
    if #Plan.items == 0 then return false, "empty" end
    if not Plan.io.write(Plan.exportFile, Plan.lines()) then return false, "write_failed" end
    Plan.metrics.exported = Plan.metrics.exported + 1
    return true
end

function Plan.copy()
    if #Plan.items == 0 then return false, "empty" end
    if type(Clipboard) ~= "table" or type(Clipboard.setClipboard) ~= "function" then return false, "no_clipboard" end
    Clipboard.setClipboard(Plan.text())
    Plan.metrics.copied = Plan.metrics.copied + 1
    return true
end

function Plan.boot()
    if not Plan.on() then return false end
    Plan.load()
    return true
end

if type(Events) == "table" and Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then
    Events.OnGameStart.Add(Plan.boot)
end

return Plan
