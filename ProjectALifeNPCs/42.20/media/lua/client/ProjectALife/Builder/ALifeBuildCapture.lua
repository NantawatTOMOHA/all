require "ProjectALife/Builder/ALifeBuildFormat"
require "ProjectALife/Builder/ALifeBuildALife"
require "ProjectALife/Builder/ALifeStampWorld"
require "ProjectALife/Builder/ALifeBuildNet"

ProjectALife = ProjectALife or {}

local Capture = {
    options = { ground = "auto", nature = "skip", items = "keep" },
    terrainSheets = { "blends_natural_", "blends_street_", "floors_exterior_natural_", "floors_exterior_street_" },
    builtPrefixes = { "carpentry_", "crafted_", "constructedobjects_" },
    keepPlants = { "vegetation_indoor" },
    objectClasses = { "IsoWorldInventoryObject", "IsoTree", "IsoGenerator", "IsoLightSwitch", "IsoRadio",
        "IsoWaveSignal", "IsoCurtain", "IsoBarricade", "IsoDoor", "IsoWindow", "IsoWindowFrame", "IsoStove",
        "IsoMannequin", "IsoThumpable", "IsoObject" },
    bodyClasses = { "IsoAnimal", "IsoPlayer", "IsoZombie", "IsoGameCharacter", "IsoMovingObject" },
    stairLevels = { B = 0, M = 1, T = 2 },
    facings = "NESW",
    maxContents = 200,
    faceReach = 10,
    remoteMs = 5000,
    maxChunkWarnings = 6,
    batch = 16,
}
ProjectALife.BuilderCapture = Capture

function Capture.starts(text, prefix)
    return type(text) == "string" and string.sub(text, 1, #prefix) == prefix
end

function Capture.startsAny(text, prefixes)
    for index = 1, #prefixes do
        if Capture.starts(text, prefixes[index]) then return true end
    end
    return false
end

function Capture.is(object, class)
    return object ~= nil and type(instanceof) == "function" and instanceof(object, class) == true
end

function Capture.classOf(object, classes)
    for index = 1, #classes do
        if Capture.is(object, classes[index]) then return classes[index] end
    end
    return "?"
end

function Capture.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Capture.offset(ctx, x, y, z)
    return x - ctx.ax, y - ctx.ay, z - ctx.az
end

function Capture.d(ctx, x, y, z)
    local dx, dy, dz = Capture.offset(ctx, x, y, z)
    return "d=" .. ProjectALife.BuilderFormat.xyz(dx, dy, dz)
end

function Capture.at(ctx, x, y, z)
    return ProjectALife.BuilderFormat.xyz(x, y, z) .. " " .. Capture.d(ctx, x, y, z)
end

function Capture.extend(ctx, dx, dy, dz)
    local e = ctx.extent
    if e.dx1 == nil then
        e.dx1, e.dx2, e.dy1, e.dy2, e.dz1, e.dz2 = dx, dx, dy, dy, dz, dz
        return
    end
    e.dx1, e.dx2 = math.min(e.dx1, dx), math.max(e.dx2, dx)
    e.dy1, e.dy2 = math.min(e.dy1, dy), math.max(e.dy2, dy)
    e.dz1, e.dz2 = math.min(e.dz1, dz), math.max(e.dz2, dz)
end

function Capture.line(ctx, text)
    ctx.objectLines[#ctx.objectLines + 1] = ProjectALife.BuilderFormat.tag .. text
end

function Capture.warn(ctx, text)
    ctx.warnLines[#ctx.warnLines + 1] = ProjectALife.BuilderFormat.tag .. "warn " .. text
end

function Capture.tally(map, order, key)
    if map[key] == nil then
        map[key] = 0
        order[#order + 1] = key
    end
    map[key] = map[key] + 1
end

function Capture.row(ctx, x, y, z, op, fields)
    local dx, dy, dz = Capture.offset(ctx, x, y, z)
    local list = { "op", op, "dx", dx, "dy", dy, "dz", dz }
    for index = 1, #fields do list[#list + 1] = fields[index] end
    local text, bad = ProjectALife.BuilderFormat.record(list)
    if text == nil then
        ctx.counts.skipped = ctx.counts.skipped + 1
        Capture.warn(ctx, "refused " .. op .. " at " .. Capture.at(ctx, x, y, z) .. ": " .. tostring(bad)
            .. " has a quote, backslash or line break")
        return false
    end
    ctx.rows[#ctx.rows + 1] = text
    Capture.tally(ctx.kinds, ctx.kindOrder, op)
    Capture.extend(ctx, dx, dy, dz)
    return true
end

function Capture.sheetOf(name)
    return string.match(name, "^(.*)_%d+$") or name
end

function Capture.spriteName(object)
    local sprite = type(object.getSprite) == "function" and object:getSprite() or nil
    local name = nil
    if sprite ~= nil and type(sprite.getName) == "function" then name = sprite:getName() end
    if (name == nil or name == "") and type(object.getSpriteName) == "function" then name = object:getSpriteName() end
    if name == "" then return nil end
    return name
end

function Capture.nature(object, name)
    if Capture.is(object, "IsoTree") then return true end
    if name == nil or Capture.startsAny(name, Capture.keepPlants) then return false end
    local foliage = ProjectALife ~= nil and ProjectALife.Foliage or nil
    if type(foliage) == "table" and type(foliage.clearable) == "function" then
        return foliage.clearable(name) == true
    end
    return false
end

function Capture.playerBuilt(object, name)
    return Capture.is(object, "IsoThumpable") or Capture.startsAny(name, Capture.builtPrefixes)
end

function Capture.keepGround(square, name)
    if type(square.getBuilding) == "function" and square:getBuilding() ~= nil then return true end
    return not Capture.startsAny(name, Capture.terrainSheets)
end

function Capture.edge(object)
    return ProjectALife.BuilderWorld.edgeOf(object)
end

function Capture.stairs(object)
    if type(object.getType) ~= "function" then return nil end
    local level, side = string.match(tostring(object:getType()), "^stairs([BMT])([NW])$")
    if level == nil then return nil end
    return Capture.stairLevels[level], side == "N"
end

function Capture.facing(angle)
    local quarter = math.floor(((tonumber(angle) or 0) + 45) / 90) % 4
    if quarter < 0 then quarter = quarter + 4 end
    return string.sub(Capture.facings, quarter + 1, quarter + 1)
end

function Capture.inside(ctx, x, y, z)
    return x >= ctx.x1 and x < ctx.x2 + 1 and y >= ctx.y1 and y < ctx.y2 + 1
        and math.floor(z) >= ctx.z1 and math.floor(z) <= ctx.z2
end

function Capture.newContext(spec)
    return {
        spec = spec, options = Capture.options,
        x1 = spec.x1, y1 = spec.y1, x2 = spec.x2, y2 = spec.y2, z1 = spec.z1, z2 = spec.z2,
        ax = spec.ax, ay = spec.ay, az = spec.az,
        rows = {}, markers = {}, objectLines = {}, alifeLines = {}, markerLines = {}, warnLines = {},
        extent = {}, footprint = {},
        counts = { squares = 0, loaded = 0, unloaded = 0, empty = 0, skipped = 0, lossy = 0, built = 0,
            alife = 0, terrain = 0, corpses = 0, people = 0 },
        sheets = {}, sheetOrder = {}, builtSheets = {}, builtOrder = {},
        vehicles = {}, propIndex = {}, loot = {}, lootUsed = {},
        items = {}, itemOrder = {}, kinds = {}, kindOrder = {},
        unloadedMap = {}, unloadedList = {},
    }
end

function Capture.lootIndex(ctx)
    local markers = ctx.spec.markers or {}
    for index = 1, #markers do
        local marker = markers[index]
        if marker.kind == "loot" then
            ctx.loot[ProjectALife.BuilderFormat.xyz(marker.x, marker.y, marker.z)] = marker
        end
    end
end

function Capture.square(ctx, x, y, z)
    if ctx.cell == nil or type(ctx.cell.getGridSquare) ~= "function" then return nil end
    return ctx.cell:getGridSquare(x, y, z)
end

function Capture.loaded(ctx, x, y, z)
    local cell = ctx.cell
    if cell ~= nil and type(cell.getChunkForGridSquare) == "function" then
        local ok, chunk = pcall(cell.getChunkForGridSquare, cell, x, y, z)
        if ok then return chunk ~= nil end
    end
    if z ~= 0 and Capture.square(ctx, x, y, 0) ~= nil then return true end
    return false
end

function Capture.markUnloaded(ctx, x, y)
    local size = 8
    local cx, cy = math.floor(x / size), math.floor(y / size)
    local key = ProjectALife.BuilderFormat.xyz(cx, cy, 0)
    local entry = ctx.unloadedMap[key]
    if entry == nil then
        entry = { x1 = cx * size, y1 = cy * size, x2 = cx * size + size - 1, y2 = cy * size + size - 1, squares = 0 }
        ctx.unloadedMap[key] = entry
        ctx.unloadedList[#ctx.unloadedList + 1] = entry
    end
    entry.squares = entry.squares + 1
end

function Capture.missing(ctx, x, y, z)
    if Capture.loaded(ctx, x, y, z) then
        ctx.counts.empty = ctx.counts.empty + 1
    else
        ctx.counts.unloaded = ctx.counts.unloaded + 1
        Capture.markUnloaded(ctx, x, y)
    end
end

function Capture.region(spec)
    return { x1 = spec.x1, y1 = spec.y1, x2 = spec.x2, y2 = spec.y2, z1 = spec.z1, z2 = spec.z2,
        ax = spec.ax, ay = spec.ay, az = spec.az }
end

function Capture.askServer(ctx)
    local remote = ctx.remote
    if remote == nil then return end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    local Net = ProjectALife.BuilderNet
    Capture.waiting = ctx
    Net.on("alifeInfoResult", Capture.onRemote)
    local sent = Net.send(player, "alifeInfo", Capture.region(ctx.spec))
    remote.since = Capture.now()
    if not sent then
        remote.state = "failed"
        ProjectALife.BuilderALife.note(ctx, "note the A-Life data request could not be sent")
    end
end

function Capture.onRemote(_, body)
    local ctx = Capture.waiting
    if ctx == nil then return end
    Capture.waiting = nil
    ProjectALife.BuilderALife.merge(ctx, body)
end

function Capture.waitForServer(ctx)
    local remote = ctx.remote
    if remote == nil or remote.state ~= "wait" then return false end
    if Capture.now() - (remote.since or ctx.started) > Capture.remoteMs then
        Capture.waiting = nil
        ProjectALife.BuilderALife.timeout(ctx)
        return false
    end
    return true
end

function Capture.begin(spec)
    local ctx = Capture.newContext(spec)
    ctx.started = Capture.now()
    if type(getCell) == "function" then ctx.cell = getCell() end
    Capture.lootIndex(ctx)
    ProjectALife.BuilderALife.prepare(ctx)
    Capture.askServer(ctx)
    ctx.cx, ctx.cy, ctx.cz = ctx.x1, ctx.y1, ctx.z1
    ctx.total = (ctx.x2 - ctx.x1 + 1) * (ctx.y2 - ctx.y1 + 1) * (ctx.z2 - ctx.z1 + 1)
    ctx.complete = false
    return ctx
end

function Capture.advance(ctx)
    ctx.cx = ctx.cx + 1
    if ctx.cx > ctx.x2 then
        ctx.cx = ctx.x1
        ctx.cy = ctx.cy + 1
        if ctx.cy > ctx.y2 then
            ctx.cy = ctx.y1
            ctx.cz = ctx.cz + 1
        end
    end
end

function Capture.one(ctx)
    local x, y, z = ctx.cx, ctx.cy, ctx.cz
    ctx.counts.squares = ctx.counts.squares + 1
    local square = Capture.square(ctx, x, y, z)
    if square == nil then
        Capture.missing(ctx, x, y, z)
    else
        ctx.counts.loaded = ctx.counts.loaded + 1
        local ok, err = pcall(Capture.walkSquare, ctx, square, x, y, z)
        if not ok then Capture.warn(ctx, "square " .. Capture.at(ctx, x, y, z) .. " failed: " .. tostring(err)) end
    end
    Capture.advance(ctx)
end

function Capture.step(ctx, budgetMs)
    if ctx.complete then return true end
    if Capture.waitForServer(ctx) then return false end
    local deadline = nil
    if budgetMs ~= nil then deadline = Capture.now() + budgetMs end
    while ctx.cz <= ctx.z2 do
        Capture.one(ctx)
        if deadline ~= nil and ctx.counts.squares % Capture.batch == 0 and Capture.now() >= deadline then
            return false
        end
    end
    ProjectALife.BuilderALife.npcs(ctx)
    Capture.writeMarkers(ctx)
    ctx.ms = math.max(0, Capture.now() - ctx.started)
    Capture.finish(ctx)
    ctx.complete = true
    return true
end

function Capture.progress(ctx)
    if ctx.total == nil or ctx.total <= 0 then return 1 end
    return math.min(1, ctx.counts.squares / ctx.total)
end

function Capture.run(spec)
    local ctx = Capture.begin(spec)
    Capture.step(ctx, nil)
    return ctx
end

function Capture.walkSquare(ctx, square, x, y, z)
    local objects = type(square.getObjects) == "function" and square:getObjects() or nil
    local floor = type(square.getFloor) == "function" and square:getFloor() or nil
    if objects ~= nil and type(objects.size) == "function" then
        for index = 0, objects:size() - 1 do
            local object = objects:get(index)
            if object ~= nil then Capture.object(ctx, square, object, index, floor, x, y, z) end
        end
    end
    Capture.flushItems(ctx, x, y, z)
    Capture.vehicle(ctx, square)
    Capture.bodies(ctx, square, x, y, z)
end

function Capture.object(ctx, square, object, index, floor, x, y, z)
    if Capture.is(object, "IsoWorldInventoryObject") then
        Capture.looseItem(ctx, object)
        return
    end
    local name = Capture.spriteName(object)
    if Capture.nature(object, name) then
        ctx.counts.skipped = ctx.counts.skipped + 1
        Capture.line(ctx, "skip " .. Capture.at(ctx, x, y, z) .. " why=nature sprite=" .. tostring(name or "-"))
        return
    end
    if floor ~= nil and object == floor then
        Capture.floorRow(ctx, square, object, name, x, y, z)
        return
    end
    if name == nil then
        ctx.counts.skipped = ctx.counts.skipped + 1
        Capture.line(ctx, "skip " .. Capture.at(ctx, x, y, z) .. " why=nosprite class="
            .. Capture.classOf(object, Capture.objectClasses) .. " idx=" .. ProjectALife.BuilderFormat.int(index))
        return
    end
    local class = Capture.classOf(object, Capture.objectClasses)
    local built = Capture.playerBuilt(object, name)
    local tag = ProjectALife.BuilderALife.objectTag(ctx, object, name, x, y, z, class)
    local op, detail = Capture.typed(ctx, object, name, class, built, x, y, z)
    if op ~= nil then
        Capture.objectLine(ctx, op, detail, class, name, built, tag, index, x, y, z)
        if built then Capture.countBuilt(ctx, name) end
        Capture.trims(ctx, object, name, class, x, y, z)
    end
end

function Capture.typed(ctx, object, name, class, built, x, y, z)
    local Format = ProjectALife.BuilderFormat
    if class == "IsoGenerator" then
        local fuel = type(object.getFuel) == "function" and object:getFuel() or 0
        local maximum = type(object.getMaxFuel) == "function" and object:getMaxFuel() or 100
        local share = math.floor((fuel / math.max(1, maximum)) * 100 + 0.5) / 100
        local condition = type(object.getCondition) == "function" and object:getCondition() or 100
        if not Capture.row(ctx, x, y, z, "generator", { "fuel", share, "condition", math.floor(condition) }) then return nil end
        return "generator", " fuel=" .. Format.number(share) .. " condition=" .. Format.int(condition)
    end
    if class == "IsoLightSwitch" then
        if not Capture.row(ctx, x, y, z, "light", { "sprite", name }) then return nil end
        return "light", ""
    end
    if class == "IsoRadio" then
        if not Capture.row(ctx, x, y, z, "radio", { "sprite", name }) then return nil end
        return "radio", ""
    end
    local level, north = Capture.stairs(object)
    if level ~= nil then
        if not Capture.row(ctx, x, y, z, "stairs", { "sprite", name, "north", north, "level", level }) then return nil end
        local northText = "0"
        if north then northText = "1" end
        return "stairs", " north=" .. northText .. " level=" .. Format.int(level)
    end
    if type(object.getContainerCount) == "function" and object:getContainerCount() > 0 then
        Capture.container(ctx, object, name, class, built, x, y, z)
        return nil
    end
    if class == "IsoCurtain" or class == "IsoBarricade" then
        ctx.counts.lossy = ctx.counts.lossy + 1
        Capture.line(ctx, "lossy " .. Capture.at(ctx, x, y, z) .. " class=" .. class .. " sprite=" .. name .. " as=none")
        return nil
    end
    local edge = Capture.edge(object)
    local fields = { "sprite", name }
    Format.put(fields, "edge", edge)
    if built then Format.put(fields, "built", true) end
    if not Capture.row(ctx, x, y, z, "tile", fields) then return nil end
    if edge ~= nil then return "tile", " edge=" .. edge end
    return "tile", ""
end

function Capture.objectLine(ctx, op, detail, class, name, built, tag, index, x, y, z)
    local Format = ProjectALife.BuilderFormat
    local text = "obj " .. Capture.at(ctx, x, y, z) .. " op=" .. op .. " class=" .. class .. " sprite=" .. name
        .. detail .. " idx=" .. Format.int(index)
    if built then text = text .. " built=1" end
    local site = ProjectALife.BuilderALife.propSite(ctx, x, y, z, name, class)
    if site ~= nil then text = text .. " alife=" .. tostring(site) end
    if tag ~= nil and tag ~= site then text = text .. " alife=" .. tostring(tag) end
    Capture.line(ctx, text)
end

function Capture.countBuilt(ctx, name)
    ctx.counts.built = ctx.counts.built + 1
    Capture.tally(ctx.builtSheets, ctx.builtOrder, Capture.sheetOf(name))
end

function Capture.floorRow(ctx, square, object, name, x, y, z)
    if name == nil then
        ctx.counts.skipped = ctx.counts.skipped + 1
        Capture.line(ctx, "skip " .. Capture.at(ctx, x, y, z) .. " why=nosprite class=floor")
        return
    end
    if z == 0 then
        Capture.tally(ctx.sheets, ctx.sheetOrder, Capture.sheetOf(name))
        if not Capture.keepGround(square, name) then
            ctx.counts.terrain = ctx.counts.terrain + 1
            return
        end
    end
    local built = Capture.playerBuilt(object, name)
    local fields = { "sprite", name }
    if built then ProjectALife.BuilderFormat.put(fields, "built", true) end
    if not Capture.row(ctx, x, y, z, "floor", fields) then return end
    local text = "floor " .. Capture.at(ctx, x, y, z) .. " sprite=" .. name
    if built then
        text = text .. " built=1"
        Capture.countBuilt(ctx, name)
    end
    local site = ProjectALife.BuilderALife.propSite(ctx, x, y, z, name, "IsoObject")
    if site ~= nil then text = text .. " alife=" .. tostring(site) end
    Capture.line(ctx, text)
    Capture.trims(ctx, object, name, "floor", x, y, z)
end

function Capture.container(ctx, object, name, class, built, x, y, z)
    local Format = ProjectALife.BuilderFormat
    local first = object:getContainerByIndex(0)
    local ctype = "?"
    if first ~= nil and type(first.getType) == "function" then ctype = tostring(first:getType()) end
    local explored = true
    for index = 0, object:getContainerCount() - 1 do
        local container = object:getContainerByIndex(index)
        if container ~= nil and type(container.isExplored) == "function" and not container:isExplored() then
            explored = false
        end
    end
    local key = Format.xyz(x, y, z)
    local marker = ctx.loot[key]
    local fields = { "sprite", name, "ctype", ctype, "explored", explored }
    local detail
    if marker ~= nil and not ctx.lootUsed[key] then
        ctx.lootUsed[key] = true
        Format.put(fields, "loot", marker.store)
        Format.put(fields, "draws", marker.draws)
        detail = "loot=" .. tostring(marker.store) .. " draws=" .. Format.int(marker.draws)
    elseif explored then
        local contents, entries = Capture.contents(object)
        if entries > Capture.maxContents then
            Capture.warn(ctx, "contents cut to " .. Format.int(Capture.maxContents) .. " entries at " .. Capture.at(ctx, x, y, z))
        end
        Format.put(fields, "contents", contents)
        detail = "contents=" .. contents
    else
        detail = "unexplored"
    end
    if built then Format.put(fields, "built", true) end
    if not Capture.row(ctx, x, y, z, "container", fields) then return end
    local exploredText = "0"
    if explored then exploredText = "1" end
    local text = "container " .. Capture.at(ctx, x, y, z) .. " class=" .. class .. " sprite=" .. name
        .. " ctype=" .. ctype .. " explored=" .. exploredText .. " " .. detail
    if built then
        text = text .. " built=1"
        Capture.countBuilt(ctx, name)
    end
    local site = ProjectALife.BuilderALife.propSite(ctx, x, y, z, name, class)
    if site ~= nil then text = text .. " alife=" .. tostring(site) end
    Capture.line(ctx, text)
    if ctype ~= "crate" then
        ctx.counts.lossy = ctx.counts.lossy + 1
        Capture.line(ctx, "lossy " .. Capture.at(ctx, x, y, z) .. " class=" .. class .. " sprite=" .. name
            .. " ctype=" .. ctype .. " as=container")
    end
    Capture.trims(ctx, object, name, class, x, y, z)
end

function Capture.contents(object)
    local counts, order = {}, {}
    for index = 0, object:getContainerCount() - 1 do
        local container = object:getContainerByIndex(index)
        local items = container ~= nil and type(container.getItems) == "function" and container:getItems() or nil
        if items ~= nil then
            for slot = 0, items:size() - 1 do
                local item = items:get(slot)
                local full = item ~= nil and type(item.getFullType) == "function" and item:getFullType() or nil
                if full ~= nil and ProjectALife.BuilderFormat.safe(full) then Capture.tally(counts, order, full) end
            end
        end
    end
    table.sort(order)
    local parts = {}
    for index = 1, math.min(#order, Capture.maxContents) do
        parts[#parts + 1] = order[index] .. "*" .. ProjectALife.BuilderFormat.int(counts[order[index]])
    end
    return table.concat(parts, ";"), #order
end

function Capture.looseItem(ctx, object)
    local item = type(object.getItem) == "function" and object:getItem() or nil
    local full = item ~= nil and type(item.getFullType) == "function" and item:getFullType() or nil
    if full ~= nil then Capture.tally(ctx.items, ctx.itemOrder, full) end
end

function Capture.flushItems(ctx, x, y, z)
    local order = ctx.itemOrder
    if #order == 0 then return end
    table.sort(order)
    for index = 1, #order do
        local full = order[index]
        local count = ctx.items[full]
        if Capture.row(ctx, x, y, z, "items", { "item", full, "quantity", count }) then
            Capture.line(ctx, "item " .. Capture.at(ctx, x, y, z) .. " item=" .. full .. " x"
                .. ProjectALife.BuilderFormat.int(count))
        end
        ctx.items[full] = nil
    end
    for index = #order, 1, -1 do order[index] = nil end
end

function Capture.trims(ctx, object, name, class, x, y, z)
    local overlay = type(object.getOverlaySprite) == "function" and object:getOverlaySprite() or nil
    local count = 0
    if type(object.getAttachedAnimSpriteCount) == "function" then count = object:getAttachedAnimSpriteCount() or 0 end
    if overlay == nil and count <= 0 then return end
    local parts = {}
    if overlay ~= nil and type(overlay.getName) == "function" then parts[#parts + 1] = "overlay:" .. tostring(overlay:getName()) end
    local list = count > 0 and type(object.getAttachedAnimSprite) == "function" and object:getAttachedAnimSprite() or nil
    if list ~= nil and type(list.size) == "function" then
        for index = 0, list:size() - 1 do
            local instance = list:get(index)
            local parent = instance ~= nil and type(instance.getParentSprite) == "function" and instance:getParentSprite() or nil
            if parent ~= nil and type(parent.getName) == "function" then parts[#parts + 1] = tostring(parent:getName()) end
        end
    end
    ctx.counts.lossy = ctx.counts.lossy + 1
    Capture.line(ctx, "lossy " .. Capture.at(ctx, x, y, z) .. " class=" .. class .. " sprite=" .. name
        .. " att=" .. table.concat(parts, ";"))
end

function Capture.vehicle(ctx, square)
    if type(square.getVehicleContainer) ~= "function" then return end
    local vehicle = square:getVehicleContainer()
    if vehicle == nil then return end
    local Format = ProjectALife.BuilderFormat
    local id = type(vehicle.getId) == "function" and vehicle:getId() or nil
    local key = tostring(vehicle)
    if id ~= nil then key = Format.int(id) end
    if ctx.vehicles[key] then return end
    ctx.vehicles[key] = true
    if type(vehicle.getX) ~= "function" then return end
    local x, y, z = math.floor(vehicle:getX()), math.floor(vehicle:getY()), math.floor(vehicle:getZ())
    local script = type(vehicle.getScriptName) == "function" and vehicle:getScriptName() or nil
    local skin = type(vehicle.getSkinIndex) == "function" and vehicle:getSkinIndex() or 0
    local ax = type(vehicle.getAngleX) == "function" and vehicle:getAngleX() or 0
    local ay = type(vehicle.getAngleY) == "function" and vehicle:getAngleY() or 0
    local az = type(vehicle.getAngleZ) == "function" and vehicle:getAngleZ() or 0
    local facing = Capture.facing(ay)
    local fields = { "script", tostring(script or "?"), "skin", math.floor(skin), "facing", facing,
        "ax", Format.raw(Format.one(ax)), "ay", Format.raw(Format.one(ay)), "az", Format.raw(Format.one(az)) }
    if not Capture.row(ctx, x, y, z, "vehicle", fields) then return end
    local text = "vehicle " .. Capture.at(ctx, x, y, z) .. " id=" .. key .. " script=" .. tostring(script or "?")
        .. " skin=" .. Format.int(skin) .. " angle=" .. Format.one(ax) .. "," .. Format.one(ay) .. "," .. Format.one(az)
        .. " facing=" .. facing
    local tag = ProjectALife.BuilderALife.objectTag(ctx, vehicle, script, x, y, z, "BaseVehicle")
    if tag ~= nil then text = text .. " alife=" .. tostring(tag) end
    Capture.line(ctx, text)
end

function Capture.bodies(ctx, square, x, y, z)
    local moving = type(square.getMovingObjects) == "function" and square:getMovingObjects() or nil
    if moving ~= nil and type(moving.size) == "function" then
        for index = 0, moving:size() - 1 do
            local body = moving:get(index)
            if body ~= nil and not Capture.is(body, "BaseVehicle") then Capture.body(ctx, body, "person", x, y, z) end
        end
    end
    local static = type(square.getStaticMovingObjects) == "function" and square:getStaticMovingObjects() or nil
    if static ~= nil and type(static.size) == "function" then
        for index = 0, static:size() - 1 do
            local body = static:get(index)
            if body ~= nil and Capture.is(body, "IsoDeadBody") then Capture.body(ctx, body, "corpse", x, y, z) end
        end
    end
end

function Capture.body(ctx, body, kind, x, y, z)
    local Format = ProjectALife.BuilderFormat
    local bx, by, bz = x + 0.5, y + 0.5, z
    if type(body.getX) == "function" then bx, by, bz = body:getX(), body:getY(), body:getZ() end
    local class = "IsoDeadBody"
    if kind == "person" then class = Capture.classOf(body, Capture.bodyClasses) end
    local where = "at=" .. Format.one(bx) .. "," .. Format.one(by) .. "," .. Format.int(bz) .. " " .. Capture.d(ctx, x, y, z)
    local uid, source = ProjectALife.BuilderALife.bodyIdentity(body)
    if kind == "corpse" then ctx.counts.corpses = ctx.counts.corpses + 1 else ctx.counts.people = ctx.counts.people + 1 end
    if uid ~= nil then
        ProjectALife.BuilderALife.line(ctx, "body uid=" .. tostring(uid) .. " kind=" .. kind .. " class=" .. class
            .. " " .. where .. " (" .. tostring(source) .. ")")
        return
    end
    Capture.line(ctx, kind .. " " .. Format.xyz(x, y, z) .. " " .. where .. " class=" .. class)
end

function Capture.faceOf(marker, front)
    if marker.fx ~= nil and marker.fy ~= nil then return marker.fx, marker.fy, false end
    local reach = Capture.faceReach
    if front == "N" then return marker.x, marker.y - reach, true end
    if front == "E" then return marker.x + reach, marker.y, true end
    if front == "W" then return marker.x - reach, marker.y, true end
    return marker.x, marker.y + reach, true
end

function Capture.markerRow(ctx, list, x, y, z)
    local dx, dy, dz = Capture.offset(ctx, x, y, z)
    local head = { "kind", list[2], "dx", dx, "dy", dy, "dz", dz }
    for index = 3, #list do head[#head + 1] = list[index] end
    local text, bad = ProjectALife.BuilderFormat.record(head)
    if text == nil then
        Capture.warn(ctx, "refused marker " .. tostring(list[2]) .. " at " .. Capture.at(ctx, x, y, z) .. ": " .. tostring(bad))
        return
    end
    ctx.markers[#ctx.markers + 1] = text
    Capture.extend(ctx, dx, dy, dz)
end

function Capture.markerLine(ctx, text)
    ctx.markerLines[#ctx.markerLines + 1] = ProjectALife.BuilderFormat.tag .. "marker " .. text
end

function Capture.writeMarkers(ctx)
    local Format = ProjectALife.BuilderFormat
    local markers = ctx.spec.markers or {}
    local route = 0
    for index = 1, #markers do
        local m = markers[index]
        local where = Capture.at(ctx, m.x, m.y, m.z)
        if m.kind == "post" then
            local fx, fy, default = Capture.faceOf(m, ctx.spec.front)
            local fdx, fdy = fx - ctx.ax, fy - ctx.ay
            local list = { "kind", "post", "role", m.role }
            if m.conduct ~= nil and m.conduct ~= "none" then Format.put(list, "conduct", m.conduct) end
            if m.hold == true then Format.put(list, "hold", true) end
            Format.put(list, "fdx", fdx)
            Format.put(list, "fdy", fdy)
            Capture.markerRow(ctx, list, m.x, m.y, m.z)
            local hold = "0"
            if m.hold == true then hold = "1" end
            local text = "post " .. where .. " role=" .. tostring(m.role) .. " conduct=" .. tostring(m.conduct or "none")
                .. " hold=" .. hold .. " face=" .. Format.one(fx + 0.5) .. "," .. Format.one(fy + 0.5)
            if default then text = text .. " (front)" end
            Capture.markerLine(ctx, text)
            if not Capture.inside(ctx, m.x, m.y, m.z) then Capture.warn(ctx, "post outside the area at " .. where) end
        elseif m.kind == "entrance" then
            Capture.markerRow(ctx, { "kind", "entrance", "side", m.side }, m.x, m.y, m.z)
            Capture.markerLine(ctx, "entrance " .. where .. " side=" .. tostring(m.side))
        elseif m.kind == "route" then
            route = route + 1
            Capture.markerRow(ctx, { "kind", "route", "n", route }, m.x, m.y, m.z)
            Capture.markerLine(ctx, "route " .. where .. " n=" .. Format.int(route))
        elseif m.kind == "loot" then
            local key = Format.xyz(m.x, m.y, m.z)
            if ctx.lootUsed[key] and ctx.loot[key] == m then
                Capture.markerLine(ctx, "loot " .. where .. " store=" .. tostring(m.store) .. " draws="
                    .. Format.int(m.draws) .. " folded=container")
            else
                Capture.markerRow(ctx, { "kind", "loot", "loot", m.store, "draws", m.draws }, m.x, m.y, m.z)
                Capture.markerLine(ctx, "loot " .. where .. " store=" .. tostring(m.store) .. " draws="
                    .. Format.int(m.draws) .. " folded=no")
                Capture.warn(ctx, "loot marker without a container at " .. where .. "; kept as a loot marker")
            end
        elseif m.kind == "note" then
            Capture.markerRow(ctx, { "kind", "note", "text", m.text }, m.x, m.y, m.z)
            Capture.markerLine(ctx, "note " .. where .. " text=" .. tostring(m.text))
        end
    end
end

function Capture.byCount(map)
    return function(left, right)
        if map[left] ~= map[right] then return map[left] > map[right] end
        return left < right
    end
end

function Capture.tallyText(map, order)
    table.sort(order, Capture.byCount(map))
    local parts = {}
    for index = 1, #order do parts[#parts + 1] = order[index] .. "=" .. ProjectALife.BuilderFormat.int(map[order[index]]) end
    return table.concat(parts, " ")
end

function Capture.unloadedWarnings(ctx)
    local Format = ProjectALife.BuilderFormat
    local list = ctx.unloadedList
    for index = 1, math.min(#list, Capture.maxChunkWarnings) do
        local c = list[index]
        Capture.warn(ctx, "unloaded part " .. Format.int(c.x1) .. "," .. Format.int(c.y1) .. ".." .. Format.int(c.x2) .. ","
            .. Format.int(c.y2) .. ": " .. Format.int(c.squares) .. " squares")
    end
    if #list > Capture.maxChunkWarnings then
        Capture.warn(ctx, "and " .. Format.int(#list - Capture.maxChunkWarnings) .. " more unloaded parts")
    end
end

function Capture.finish(ctx)
    local Format = ProjectALife.BuilderFormat
    local spec, counts, e = ctx.spec, ctx.counts, ctx.extent
    if e.dx1 == nil then e.dx1, e.dx2, e.dy1, e.dy2, e.dz1, e.dz2 = 0, 0, 0, 0, 0, 0 end
    ctx.footprint.w = 2 * math.max(-e.dx1, e.dx2) + 3
    ctx.footprint.h = 2 * math.max(-e.dy1, e.dy2) + 3
    local summary = Format.tag .. "capture name=" .. spec.stem .. " by=" .. tostring(spec.author)
        .. " area=" .. Format.int(spec.x1) .. "," .. Format.int(spec.y1) .. ".." .. Format.int(spec.x2) .. "," .. Format.int(spec.y2)
        .. " z=" .. Format.int(spec.z1) .. ".." .. Format.int(spec.z2)
        .. " anchor=" .. Format.xyz(spec.ax, spec.ay, spec.az) .. " front=" .. tostring(spec.front)
        .. " squares=" .. Format.int(counts.squares) .. " rows=" .. Format.int(#ctx.rows)
        .. " markers=" .. Format.int(#ctx.markers) .. " skipped=" .. Format.int(counts.skipped)
        .. " lossy=" .. Format.int(counts.lossy) .. " built=" .. Format.int(counts.built)
        .. " alife=" .. Format.int(counts.alife) .. " unloaded=" .. Format.int(counts.unloaded)
        .. " empty=" .. Format.int(counts.empty) .. " ms=" .. Format.int(ctx.ms or 0)
    local shape = Format.tag .. "shape extent=" .. Format.int(e.dx1) .. "," .. Format.int(e.dy1) .. "," .. Format.int(e.dz1)
        .. ".." .. Format.int(e.dx2) .. "," .. Format.int(e.dy2) .. "," .. Format.int(e.dz2)
        .. " footprint=" .. Format.int(ctx.footprint.w) .. "x" .. Format.int(ctx.footprint.h)
    local ground = Format.tag .. "ground z0 sheets: " .. Capture.tallyText(ctx.sheets, ctx.sheetOrder)
    if #ctx.sheetOrder == 0 then ground = Format.tag .. "ground z0 sheets: none" end
    if counts.unloaded > 0 then
        Capture.warn(ctx, "unloaded=" .. Format.int(counts.unloaded)
            .. ": those squares were not loaded on this client; stand closer and save again")
        Capture.unloadedWarnings(ctx)
    end
    if counts.built > 0 then
        Capture.warn(ctx, "built=" .. Format.int(counts.built) .. " (" .. Capture.tallyText(ctx.builtSheets, ctx.builtOrder)
            .. "): the gate refuses player-built tiles in presets")
    end
    ctx.summary = summary
    ctx.log = { summary, shape }
    ctx.console = { summary, shape }
    for index = 1, #ctx.objectLines do
        ctx.log[#ctx.log + 1] = ctx.objectLines[index]
        if spec.verbose then ctx.console[#ctx.console + 1] = ctx.objectLines[index] end
    end
    Capture.append(ctx, ctx.alifeLines)
    Capture.append(ctx, ctx.markerLines)
    Capture.append(ctx, { ground })
    Capture.append(ctx, ctx.warnLines)
end

function Capture.append(ctx, lines)
    for index = 1, #lines do
        ctx.log[#ctx.log + 1] = lines[index]
        ctx.console[#ctx.console + 1] = lines[index]
    end
end

return Capture
