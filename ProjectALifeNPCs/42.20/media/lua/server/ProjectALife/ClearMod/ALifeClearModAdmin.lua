require "ProjectALife/ClearMod/ALifeClearModJob"

ProjectALife = ProjectALife or {}

local Core = ProjectALife.ClearMod
local Data = ProjectALife.ClearModData

local Admin = { maxRows = 30, scene = { zombiesInside = 6, zombiesStreet = 8, searchTiles = 40 } }
ProjectALife.ClearModAdmin = Admin

function Admin.roll(limit)
    if type(ZombRand) == "function" then return ZombRand(limit) end
    return 0
end

function Admin.groups()
    local rows, byKey = {}, {}
    local registry, watchdog = ProjectALife.ActorRegistry, ProjectALife.Watchdog
    if registry == nil or watchdog == nil or type(registry.each) ~= "function" or type(watchdog.bindings) ~= "table" then
        return rows
    end
    registry.each(function(record)
        if record.lifecycle ~= "active" then return end
        local binding = watchdog.bindings[record.uid]
        local shell = binding ~= nil and binding.shell or nil
        if shell == nil then return end
        local key = Core.keyOf(record)
        if key == nil then return end
        local row = byKey[key]
        if row == nil then
            row = { key = key, count = 0, sx = 0, sy = 0, sz = 0, faction = record.factionId, name = record.name }
            byKey[key] = row
            rows[#rows + 1] = row
        end
        local x, y, z = Core.ad("posOf")(shell)
        if x ~= nil then
            row.count, row.sx, row.sy, row.sz = row.count + 1, row.sx + x, row.sy + y, row.sz + z
        end
        row.profile = Core.profileName(record)
    end)
    for index = 1, #rows do
        local row = rows[index]
        if row.count > 0 then row.x, row.y, row.z = row.sx / row.count, row.sy / row.count, row.sz / row.count end
    end
    return rows
end

function Admin.nearestGroup(x, y, limit)
    local best, bestD
    local reach = (tonumber(limit) or 60) ^ 2
    for _, row in ipairs(Admin.groups()) do
        if row.x ~= nil then
            local d = (row.x - x) ^ 2 + (row.y - y) ^ 2
            if d <= reach and (bestD == nil or d < bestD) then best, bestD = row, d end
        end
    end
    return best
end

function Admin.findBuilding(x, y, z, reach)
    local square = Core.ad("square")
    local ring = 8
    while ring <= reach do
        for step = 0, 7 do
            local angle = step * math.pi / 4
            local sq = square(x + math.cos(angle) * ring, y + math.sin(angle) * ring, z)
            local info = sq ~= nil and Core.ad("describe")({ square = sq }) or nil
            if info ~= nil and not (x >= info.x1 and x <= info.x2 + 1 and y >= info.y1 and y <= info.y2 + 1) then
                return info
            end
        end
        ring = ring + 4
    end
    return nil
end

function Admin.spawnAt(x, y, z)
    if type(addZombiesInOutfit) ~= "function" then return 0 end
    local ok = pcall(addZombiesInOutfit, math.floor(x), math.floor(y), math.floor(z), 1, nil, 50)
    return ok and 1 or 0
end

function Admin.buildScene(player, args)
    local px, py, pz = Core.ad("posOf")(player)
    if px == nil then return { ok = false, reason = "no_player" } end
    local group = Admin.nearestGroup(px, py, Admin.scene.searchTiles)
    if group == nil then return { ok = false, reason = "no_squad_nearby" } end
    local info = Admin.findBuilding(group.x, group.y, group.z, Admin.scene.searchTiles)
    if info == nil then return { ok = false, reason = "no_building" } end
    local inside = tonumber(args.inside) or Admin.scene.zombiesInside
    local street = tonumber(args.street) or Admin.scene.zombiesStreet
    local rooms = Core.ad("rooms")(info)
    local spawned = 0
    for _ = 1, math.max(0, math.min(inside, 24)) do
        local room = #rooms > 0 and rooms[1 + Admin.roll(#rooms)] or nil
        if room ~= nil then spawned = spawned + Admin.spawnAt(room.x, room.y, room.z or 0) end
    end
    local cx, cy = (info.x1 + info.x2 + 1) / 2, (info.y1 + info.y2 + 1) / 2
    local dx, dy = cx - group.x, cy - group.y
    local length = math.sqrt(dx * dx + dy * dy)
    local street_ = 0
    if length > 6 then
        local nx, ny = -dy / length, dx / length
        for index = 1, math.max(0, math.min(street, 30)) do
            local t = 0.3 + 0.4 * ((index - 1) % 5) / 4
            local lateral = (Admin.roll(7) - 3) + 0.5
            local x, y = group.x + dx * t + nx * lateral, group.y + dy * t + ny * lateral
            local sq = Core.ad("square")(x, y, group.z)
            local indoors = sq ~= nil and Core.ad("describe")({ square = sq }) ~= nil
            if sq ~= nil and not indoors then street_ = street_ + Admin.spawnAt(x, y, group.z) end
        end
    end
    local ok, reason = Core.setGroupProfile(group.key, "clearer")
    if not ok then return { ok = false, reason = reason } end
    local made, job, note = Core.request(group.key, { buildingId = info.id, square = info.square }, "clearer")
    if not made then return { ok = false, reason = job } end
    return { ok = true, group = group.key, building = info.id, inside = spawned, street = street_,
        lines = { "scene group=" .. tostring(group.key) .. " members=" .. tostring(group.count) .. " building=" .. tostring(info.id)
            .. " zombies inside=" .. tostring(spawned) .. " street=" .. tostring(street_) .. " note=" .. tostring(note) } }
end

function Admin.run(player, args)
    args = type(args) == "table" and args or {}
    local action = tostring(args.action or "status")
    local lines = {}
    if action == "status" then
        for key, job in pairs(Core.jobs) do
            if #lines < Admin.maxRows then lines[#lines + 1] = ProjectALife.ClearModJob.describe(job) end
        end
        for _, row in ipairs(Admin.groups()) do
            if #lines < Admin.maxRows and row.profile ~= "off" then
                lines[#lines + 1] = "group " .. tostring(row.key) .. " profile=" .. tostring(row.profile)
                    .. " members=" .. tostring(row.count) .. " faction=" .. tostring(row.faction)
            end
        end
    elseif action == "profile" then
        local key = tostring(args.group or "")
        local px, py = Core.ad("posOf")(player)
        if key == "" or key == "near" then
            local group = px ~= nil and Admin.nearestGroup(px, py, 60) or nil
            key = group ~= nil and group.key or ""
        end
        local ok, reason = Core.setGroupProfile(key, tostring(args.profile or "off"))
        if not ok then return { ok = false, reason = reason } end
        lines[1] = "group " .. key .. " profile=" .. tostring(args.profile or "off")
    elseif action == "scene" then
        local scene = Admin.buildScene(player, args)
        if scene.ok ~= true then return scene end
        lines = scene.lines
    elseif action == "release" then
        local key = tostring(args.group or "")
        lines[1] = "released=" .. tostring(Core.release(key, "admin"))
    elseif action == "reset" then
        Core.reset()
        lines[1] = "reset"
    else
        return { ok = false, reason = "unknown_action" }
    end
    lines[#lines + 1] = Core.qaLine()
    for index = 1, #lines do print("[ALIFE-CLEARMOD] " .. lines[index]) end
    return { ok = true, lines = lines }
end

function Admin.handle(Service, player, args)
    local answer = Admin.run(player, args)
    Service.sendReply(player, "adminClearModResult", answer)
    return answer.ok == true
end

return Admin
