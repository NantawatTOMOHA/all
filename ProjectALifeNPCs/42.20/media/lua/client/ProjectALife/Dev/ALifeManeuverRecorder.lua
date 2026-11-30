require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/UI2/ALifeUI2Keys"

ProjectALife = ProjectALife or {}

local Rec = {
    dir = "ProjectALife_Recordings",
    indexName = "index.txt",
    format = 1,
    keyToggle = "ALife_RecToggle",
    keyTag = "ALife_RecTag",
    labels = { "flank", "suppress", "retreat", "push", "hold", "peek", "reload_cover" },
    textSlot = 8,
    reloadTypes = { ISReloadWeaponAction = true, ISRackFirearm = true, ISInsertMagazine = true, ISEjectMagazine = true },
    moveStates = {
        ClimbOverFenceState = "climb_fence", ClimbOverWallState = "climb_wall", ClimbThroughWindowState = "climb_window",
        ClimbSheetRopeState = "rope", ClimbDownSheetRopeState = "rope", PlayerFallingState = "fall", PlayerFallDownState = "fall",
    },
    coneDegrees = 35,
    coneTiles = 25,
    nearTiles = 12,
    countTiles = 15,
    keepTiles = 35,
    scanCap = 800,
    pollEvery = 6,
    flushBytes = 8192,
    flushMs = 5000,
    gapMs = 1000,
    noteMs = 2000,
    legendMs = 6000,
    failuresMax = 3,
    state = "off",
    flat = false,
    seq = 0,
    pending = {},
    pendingBytes = 0,
    metrics = { samples = 0, events = 0, starts = 0, stops = 0, flushes = 0, writeFailures = 0, sampleErrors = 0,
        scans = 0, polls = 0, boots = 0, refused = 0, tags = 0, pruned = 0 },
    lastStop = nil,
    lastError = nil,
}
ProjectALife.ManeuverRec = Rec

function Rec.reset()
    Rec.disarm()
    Rec.seq = 0
    Rec.flat = false
    Rec.lastStop = nil
    Rec.lastError = nil
    Rec.metrics = { samples = 0, events = 0, starts = 0, stops = 0, flushes = 0, writeFailures = 0, sampleErrors = 0,
        scans = 0, polls = 0, boots = 0, refused = 0, tags = 0, pruned = 0 }
end

function Rec.clock()
    local handlers = ProjectALife.Handlers
    if handlers ~= nil and type(handlers.clock) == "function" then
        local stamp = handlers.clock()
        if type(stamp) == "number" then return stamp end
    end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Rec.call(obj, name, arg)
    if obj == nil then return nil end
    local fn = obj[name]
    if type(fn) ~= "function" then return nil end
    return fn(obj, arg)
end

function Rec.flag(obj, name)
    return Rec.call(obj, name) == true
end

function Rec.number(obj, name)
    local value = Rec.call(obj, name)
    if type(value) == "number" then return value end
    return nil
end

function Rec.player()
    if type(getSpecificPlayer) ~= "function" then return nil end
    return getSpecificPlayer(0)
end

function Rec.wrap(angle)
    return angle - 360 * math.floor((angle + 180) / 360)
end

function Rec.atan2(y, x)
    if type(math.atan2) == "function" then return math.atan2(y, x) end
    return math.atan(y, x)
end

function Rec.degrees(y, x)
    if y == 0 and x == 0 then return 0 end
    return Rec.atan2(y, x) * 57.29577951308232
end

function Rec.devOk()
    local dev = ProjectALife.DevMode
    if type(dev) ~= "table" or type(dev.allowed) ~= "function" then return true end
    return dev.allowed(Rec.player()) == true
end

function Rec.refusal()
    if Rec.devOk() or (type(isClient) == "function" and isClient() == true) then return "REC is for admins" end
    return "REC needs debug mode"
end

function Rec.allowed()
    if not Rec.devOk() then return false end
    if type(isClient) ~= "function" then return false end
    local okClient, client = pcall(isClient)
    if not okClient then return false end
    if client ~= true then return true end
    if type(isAdmin) == "function" then
        local okAdmin, admin = pcall(isAdmin)
        if okAdmin and admin == true then return true end
    end
    local player = Rec.player()
    if player == nil or type(player.getAccessLevel) ~= "function" then return false end
    local okLevel, level = pcall(player.getAccessLevel, player)
    return okLevel and string.lower(tostring(level or "")) == "admin"
end

function Rec.optionRaw(name)
    local value = nil
    local vars = nil
    if type(SandboxVars) == "table" then vars = SandboxVars.ALife end
    if type(vars) == "table" then value = vars[name] end
    return value
end

function Rec.optBool(name, default)
    local value = Rec.optionRaw(name)
    if value == true or value == false then return value end
    return default
end

function Rec.optInt(name, default, low, high)
    local value = tonumber(Rec.optionRaw(name))
    if value == nil or value ~= value then value = default end
    value = math.floor(value)
    if value < low then value = low end
    if value > high then value = high end
    return value
end

function Rec.config()
    return {
        enabled = Rec.optBool("Recorder_Enabled", false),
        autoOnAim = Rec.optBool("Recorder_AutoOnAim", false),
        stopSeconds = Rec.optInt("Recorder_AutoStopSeconds", 4, 1, 30),
        hz = Rec.optInt("Recorder_SampleHz", 10, 5, 20),
        maxKB = Rec.optInt("Recorder_MaxFileKB", 2048, 256, 8192),
        maxFiles = Rec.optInt("Recorder_MaxFiles", 40, 5, 200),
    }
end

function Rec.num(value, decimals)
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then return "null" end
    local text = string.format("%." .. tostring(decimals or 2) .. "f", value)
    if string.find(text, ".", 1, true) ~= nil then
        text = string.gsub(text, "0+$", "")
        text = string.gsub(text, "%.$", "")
    end
    if text == "-0" then text = "0" end
    return text
end

function Rec.escape(char)
    if char == "\"" then return "\\\"" end
    if char == "\\" then return "\\\\" end
    if char == "\n" then return "\\n" end
    if char == "\t" then return "\\t" end
    if char == "\r" then return "\\r" end
    return string.format("\\u%04x", string.byte(char))
end

function Rec.quote(text)
    text = string.gsub(tostring(text), "[%c\"\\]", Rec.escape)
    return "\"" .. text .. "\""
end

function Rec.pn(parts, key, value, decimals)
    parts[#parts + 1] = "\"" .. key .. "\":" .. Rec.num(value, decimals)
end

function Rec.ps(parts, key, value)
    parts[#parts + 1] = "\"" .. key .. "\":" .. Rec.quote(value)
end

function Rec.pb(parts, key, value)
    parts[#parts + 1] = "\"" .. key .. "\":" .. (value and "true" or "false")
end

function Rec.pr(parts, key, raw)
    parts[#parts + 1] = "\"" .. key .. "\":" .. raw
end

function Rec.join(parts)
    return "{" .. table.concat(parts, ",") .. "}"
end

function Rec.path(name)
    if Rec.flat then return Rec.dir .. "_" .. name end
    return Rec.dir .. "/" .. name
end

function Rec.rawWrite(path, text, append)
    local opened, writer = pcall(getFileWriter, path, true, append == true)
    if not opened or writer == nil then return false, "no file writer" end
    local ok, err = pcall(writer.write, writer, text)
    pcall(writer.close, writer)
    if not ok then return false, tostring(err) end
    return true
end

function Rec.writeFile(name, text, append)
    if type(getFileWriter) ~= "function" then return false, "no getFileWriter" end
    local ok, wrote, reason = pcall(Rec.rawWrite, Rec.path(name), text, append)
    local err = reason or wrote
    if ok and wrote == true then return true end
    if not Rec.flat and append ~= true then
        Rec.flat = true
        local retry, why, whyText = pcall(Rec.rawWrite, Rec.path(name), text, append)
        if retry and why == true then return true end
        Rec.flat = false
        return false, tostring(whyText or why)
    end
    return false, tostring(err)
end

function Rec.readLines(name)
    if type(getFileReader) ~= "function" then return nil end
    local ok, reader = pcall(getFileReader, Rec.path(name), false)
    if not ok or reader == nil then return nil end
    local lines = {}
    while true do
        local okLine, line = pcall(reader.readLine, reader)
        if not okLine or line == nil then break end
        lines[#lines + 1] = line
    end
    pcall(reader.close, reader)
    return lines
end

function Rec.stamp()
    if type(os) == "table" and type(os.date) == "function" then
        local ok, text = pcall(os.date, "%Y%m%d_%H%M%S")
        if ok and type(text) == "string" and text ~= "" then return text end
    end
    if type(os) == "table" and type(os.time) == "function" then return tostring(os.time()) end
    return tostring(Rec.clock())
end

function Rec.prune(names, maxFiles)
    local kept = {}
    for index = 1, #names do kept[index] = names[index] end
    while #kept > maxFiles do
        local oldest = table.remove(kept, 1)
        local lines = Rec.readLines(oldest)
        if lines ~= nil then
            local ok = Rec.writeFile(oldest, "", false)
            if ok then Rec.metrics.pruned = Rec.metrics.pruned + 1 end
        end
    end
    return kept
end

function Rec.rotate(newName, maxFiles)
    local names = {}
    local lines = Rec.readLines(Rec.indexName)
    if lines ~= nil then
        for index = 1, #lines do
            local name = string.match(lines[index], "^(rec_[%w_]+%.%a+)")
            if name ~= nil then names[#names + 1] = name end
        end
    end
    names[#names + 1] = newName
    names = Rec.prune(names, maxFiles)
    local ok, why = Rec.writeFile(Rec.indexName, table.concat(names, "\n") .. "\n", false)
    return ok, why
end

function Rec.say(line, good)
    local player = Rec.player()
    if player == nil or type(player.setHaloNote) ~= "function" then return false end
    if good == true then player:setHaloNote(line, 235, 80, 70, 120)
    else player:setHaloNote(line, 235, 170, 80, 160) end
    return true
end

function Rec.isNpc(body)
    if body == nil or type(body.hasModData) ~= "function" or type(body.getModData) ~= "function" then return false end
    if body:hasModData() ~= true then return false end
    local data = body:getModData()
    return type(data) == "table" and (data.ProjectALifeOwned == true or data.ProjectALifeActor == true)
end

function Rec.weapon(player)
    local item = Rec.call(player, "getPrimaryHandItem")
    if item == nil or type(instanceof) ~= "function" or not instanceof(item, "HandWeapon") then return nil end
    local full = Rec.call(item, "getFullType")
    if type(full) ~= "string" or full == "Base.BareHands" then return nil end
    local ranged = Rec.flag(item, "isRanged")
    local class = "melee"
    if ranged then
        class = "pistol"
        if Rec.flag(item, "isTwoHandWeapon") then class = "longarm" end
    end
    return item, full, class
end

function Rec.gait(speed, sprinting, running, sneaking)
    if speed < 0.25 then return "idle" end
    if sneaking then return "sneak" end
    if sprinting then return "sprint" end
    if running then return "run" end
    return "walk"
end

function Rec.coverMask(square)
    if square == nil then return 0 end
    local mask = 0
    local north, east, south, west = Rec.call(square, "getN"), Rec.call(square, "getE"), Rec.call(square, "getS"), Rec.call(square, "getW")
    if north ~= nil and Rec.call(square, "isBlockedTo", north) == true then mask = mask + 1 end
    if east ~= nil and Rec.call(square, "isBlockedTo", east) == true then mask = mask + 2 end
    if south ~= nil and Rec.call(square, "isBlockedTo", south) == true then mask = mask + 4 end
    if west ~= nil and Rec.call(square, "isBlockedTo", west) == true then mask = mask + 8 end
    return mask
end

function Rec.stateName(player)
    local state = Rec.call(player, "getCurrentState")
    if state == nil then return nil end
    local text = tostring(state)
    local name = string.match(text, "([%w_]+)@")
    if name == nil then name = string.match(text, "([%w_]+)$") end
    return name
end

function Rec.reloadKind(player)
    local queues = nil
    if type(ISTimedActionQueue) == "table" then queues = ISTimedActionQueue.queues end
    if type(queues) ~= "table" then return nil end
    local queue = queues[player]
    if type(queue) ~= "table" or type(queue.queue) ~= "table" then return nil end
    local action = queue.queue[1]
    if type(action) ~= "table" then return nil end
    if action.Type ~= nil and Rec.reloadTypes[action.Type] == true then return action.Type end
    return nil
end

function Rec.valid(zombie, px, py, pz)
    if zombie == nil or Rec.flag(zombie, "isDead") then return false end
    local zx, zy, zz = Rec.number(zombie, "getX"), Rec.number(zombie, "getY"), Rec.number(zombie, "getZ")
    if zx == nil or zy == nil or zz == nil then return false end
    if math.abs(zz - pz) > 1.5 then return false end
    local dx, dy = zx - px, zy - py
    return dx * dx + dy * dy <= Rec.keepTiles * Rec.keepTiles
end

function Rec.scan(player, px, py, pz, face, aiming)
    local cell = nil
    if type(getCell) == "function" then cell = getCell() end
    local list = Rec.call(cell, "getZombieList")
    local result = { zombies = 0, npcs = 0, cone = nil, near = nil }
    if list == nil then return result end
    Rec.metrics.scans = Rec.metrics.scans + 1
    local total = Rec.number(list, "size") or 0
    if total > Rec.scanCap then total = Rec.scanCap end
    local countSq = Rec.countTiles * Rec.countTiles
    local coneSq = Rec.coneTiles * Rec.coneTiles
    local nearSq = Rec.nearTiles * Rec.nearTiles
    local bestCone, coneScore, bestNear, nearScore = nil, nil, nil, nil
    for index = 0, total - 1 do
        local zombie = Rec.call(list, "get", index)
        local zx, zy = Rec.number(zombie, "getX"), Rec.number(zombie, "getY")
        if zx ~= nil and zy ~= nil then
            local dx, dy = zx - px, zy - py
            local d2 = dx * dx + dy * dy
            if d2 <= coneSq then
                local zz = Rec.number(zombie, "getZ")
                if zz ~= nil and math.abs(zz - pz) <= 1.5 and not Rec.flag(zombie, "isDead") then
                    local npc = Rec.isNpc(zombie)
                    if d2 <= countSq then
                        if npc then result.npcs = result.npcs + 1 else result.zombies = result.zombies + 1 end
                    end
                    local score = d2
                    if npc then score = d2 * 0.6 end
                    if d2 <= nearSq and (nearScore == nil or score < nearScore) then bestNear, nearScore = zombie, score end
                    local rel = Rec.wrap(Rec.degrees(dy, dx) - face)
                    if math.abs(rel) <= Rec.coneDegrees and (coneScore == nil or score < coneScore) then bestCone, coneScore = zombie, score end
                end
            end
        end
    end
    if bestCone ~= nil and type(player.CanSee) == "function" and player:CanSee(bestCone) ~= true then bestCone = nil end
    result.cone = bestCone
    if not aiming then result.near = bestNear end
    return result
end

function Rec.targetRow(player, zombie, px, py, face, source)
    local zx, zy, zz = Rec.number(zombie, "getX"), Rec.number(zombie, "getY"), Rec.number(zombie, "getZ")
    if zx == nil or zy == nil then return nil end
    local dx, dy = zx - px, zy - py
    local range = math.sqrt(dx * dx + dy * dy)
    local bearing = Rec.wrap(Rec.degrees(dy, dx) - face)
    local theirs = nil
    local forward = Rec.call(zombie, "getForwardDirection")
    if forward ~= nil then
        local fx, fy = Rec.number(forward, "getX"), Rec.number(forward, "getY")
        if fx ~= nil and fy ~= nil and (fx ~= 0 or fy ~= 0) then
            theirs = Rec.wrap(Rec.degrees(fy, fx) - Rec.degrees(-dy, -dx))
        end
    end
    local npc = Rec.isNpc(zombie)
    local parts = {}
    Rec.ps(parts, "kind", npc and "npc" or "zombie")
    Rec.ps(parts, "src", source)
    Rec.pn(parts, "brg", bearing, 1)
    Rec.pn(parts, "rng", range, 2)
    if theirs ~= nil then Rec.pn(parts, "tface", theirs, 1) end
    Rec.pn(parts, "dz", (zz or 0) - (Rec.number(player, "getZ") or 0), 2)
    return Rec.join(parts), bearing, range, npc
end

function Rec.emit(line)
    if Rec.state ~= "rec" and not Rec.stopping then return false end
    if not Rec.stopping and Rec.bytes + #line + 1 > Rec.capBytes then
        Rec.stop("cap")
        return false
    end
    Rec.pending[#Rec.pending + 1] = line
    Rec.pendingBytes = Rec.pendingBytes + #line + 1
    Rec.bytes = Rec.bytes + #line + 1
    if Rec.pendingBytes >= Rec.flushBytes and not Rec.stopping then Rec.flush() end
    return true
end

function Rec.event(kind, now, extra)
    local parts = {}
    Rec.ps(parts, "ev", kind)
    Rec.pn(parts, "t", now - Rec.t0, 0)
    if extra ~= nil then
        for index = 1, #extra do parts[#parts + 1] = extra[index] end
    end
    Rec.metrics.events = Rec.metrics.events + 1
    return Rec.emit(Rec.join(parts))
end

function Rec.flush()
    if #Rec.pending == 0 then return true end
    local text = table.concat(Rec.pending, "\n") .. "\n"
    Rec.pending, Rec.pendingBytes = {}, 0
    local ok, why = Rec.writeFile(Rec.file, text, Rec.fileStarted == true)
    if ok then
        Rec.fileStarted = true
        Rec.metrics.flushes = Rec.metrics.flushes + 1
        return true
    end
    Rec.metrics.writeFailures = Rec.metrics.writeFailures + 1
    Rec.lastError = why
    Rec.writeFailed = true
    return false
end

function Rec.header(now, cfg, auto)
    local parts = {}
    Rec.ps(parts, "ev", "header")
    Rec.pn(parts, "format", Rec.format, 0)
    local version = ProjectALife.Version
    local mod = "A-Life"
    if type(version) == "table" and type(version.title) == "function" then
        local ok, title = pcall(version.title, "A-Life")
        if ok and type(title) == "string" then mod = title end
    end
    local catalog = ProjectALife.Catalog
    if type(catalog) == "table" and type(catalog.BUILD_STAMP) == "string" and catalog.BUILD_STAMP ~= "" then
        mod = mod .. " " .. catalog.BUILD_STAMP
    end
    Rec.ps(parts, "mod", mod)
    local game = "unknown"
    if type(getCore) == "function" then
        local core = getCore()
        local text = Rec.call(core, "getVersionNumber")
        if type(text) == "string" then game = text end
    end
    Rec.ps(parts, "game", game)
    Rec.ps(parts, "file", Rec.file)
    Rec.ps(parts, "started", Rec.startedStamp)
    Rec.pn(parts, "n", Rec.seq, 0)
    Rec.pb(parts, "auto", auto)
    Rec.pn(parts, "hz", cfg.hz, 0)
    local px, py = Rec.number(Rec.player(), "getX"), Rec.number(Rec.player(), "getY")
    if px ~= nil and py ~= nil then
        Rec.pr(parts, "cell", "[" .. Rec.num(math.floor(px / 300), 0) .. "," .. Rec.num(math.floor(py / 300), 0) .. "]")
    end
    local options = {}
    Rec.pb(options, "Recorder_Enabled", cfg.enabled)
    Rec.pb(options, "Recorder_AutoOnAim", cfg.autoOnAim)
    Rec.pn(options, "Recorder_AutoStopSeconds", cfg.stopSeconds, 0)
    Rec.pn(options, "Recorder_SampleHz", cfg.hz, 0)
    Rec.pn(options, "Recorder_MaxFileKB", cfg.maxKB, 0)
    Rec.pn(options, "Recorder_MaxFiles", cfg.maxFiles, 0)
    Rec.pr(parts, "options", Rec.join(options))
    Rec.ps(parts, "frame", "world x east y south, degrees clockwise from east, brg and tface signed with plus to the right")
    return Rec.join(parts)
end

function Rec.sample(now)
    local player = Rec.player()
    if player == nil then return Rec.stop("noplayer") end
    if Rec.flag(player, "isDead") then return Rec.stop("dead") end
    local x, y, z = Rec.number(player, "getX"), Rec.number(player, "getY"), Rec.number(player, "getZ")
    if x == nil or y == nil or z == nil then return false end
    if Rec.lastAt ~= nil and now - Rec.lastAt > Rec.gapMs then
        Rec.event("gap", now, { "\"ms\":" .. Rec.num(now - Rec.lastAt, 0) })
    end
    local vx, vy, speed = 0, 0, 0
    if Rec.lastAt ~= nil and now > Rec.lastAt then
        local dt = (now - Rec.lastAt) / 1000
        vx, vy = (x - Rec.lastX) / dt, (y - Rec.lastY) / dt
        speed = math.sqrt(vx * vx + vy * vy)
    end
    Rec.lastAt, Rec.lastX, Rec.lastY = now, x, y
    local face = 0
    local forward = Rec.call(player, "getForwardDirection")
    if forward ~= nil then
        local fx, fy = Rec.number(forward, "getX"), Rec.number(forward, "getY")
        if fx ~= nil and fy ~= nil then face = Rec.degrees(fy, fx) end
    end
    local aiming = Rec.flag(player, "isAiming")
    local sneaking = Rec.flag(player, "isSneaking")
    local vehicle = Rec.call(player, "getVehicle") ~= nil
    local gait = Rec.gait(speed, Rec.flag(player, "isSprinting"), Rec.flag(player, "isRunning"), sneaking)

    if Rec.prevAim ~= nil and Rec.prevAim ~= aiming then Rec.event("aim", now, { "\"on\":" .. (aiming and "true" or "false") }) end
    if Rec.prevCrouch ~= nil and Rec.prevCrouch ~= sneaking then Rec.event("crouch", now, { "\"on\":" .. (sneaking and "true" or "false") }) end
    Rec.prevAim, Rec.prevCrouch = aiming, sneaking
    if aiming then Rec.lastAimAt = now end

    local reload = Rec.reloadKind(player)
    if reload ~= nil and Rec.prevReload == nil then Rec.event("reload", now, { "\"phase\":\"start\"", "\"action\":" .. Rec.quote(reload) }) end
    if reload == nil and Rec.prevReload ~= nil then Rec.event("reload", now, { "\"phase\":\"end\"", "\"action\":" .. Rec.quote(Rec.prevReload) }) end
    Rec.prevReload = reload

    local stateName = Rec.stateName(player)
    local move = nil
    if stateName ~= nil then move = Rec.moveStates[stateName] end
    if move ~= Rec.prevMove then
        if Rec.prevMove ~= nil then Rec.event("move", now, { "\"kind\":" .. Rec.quote(Rec.prevMove), "\"phase\":\"end\"" }) end
        if move ~= nil then Rec.event("move", now, { "\"kind\":" .. Rec.quote(move), "\"phase\":\"start\"" }) end
        Rec.prevMove = move
    end

    local body = Rec.call(player, "getBodyDamage")
    local health = Rec.number(body, "getHealth")
    if health ~= nil then
        if Rec.prevHealth ~= nil and health < Rec.prevHealth - 0.05 then
            Rec.event("damage", now, { "\"amount\":" .. Rec.num(Rec.prevHealth - health, 2), "\"health\":" .. Rec.num(health, 1) })
        end
        Rec.prevHealth = health
    end

    local scan = Rec.scan(player, x, y, z, face, aiming)
    if not Rec.valid(Rec.target, x, y, z) then Rec.target, Rec.targetSource = nil, nil end
    if Rec.target == nil then
        if scan.cone ~= nil then Rec.target, Rec.targetSource = scan.cone, "cone"
        elseif scan.near ~= nil then Rec.target, Rec.targetSource = scan.near, "near" end
    end
    local tgtRaw, bearing, range = nil, nil, nil
    if Rec.target ~= nil then tgtRaw, bearing, range = Rec.targetRow(player, Rec.target, x, y, face, Rec.targetSource) end
    Rec.lastBearing, Rec.lastRange, Rec.lastTargetAt = bearing, range, now

    local square = Rec.call(player, "getCurrentSquare")
    local item, weaponId, class = Rec.weapon(player)
    local parts = {}
    Rec.ps(parts, "ev", "s")
    Rec.pn(parts, "t", now - Rec.t0, 0)
    Rec.pn(parts, "x", x, 2)
    Rec.pn(parts, "y", y, 2)
    Rec.pn(parts, "z", z, 2)
    Rec.pn(parts, "face", face, 1)
    Rec.pn(parts, "vx", vx, 2)
    Rec.pn(parts, "vy", vy, 2)
    Rec.pn(parts, "spd", speed, 2)
    Rec.ps(parts, "gait", gait)
    Rec.pb(parts, "aim", aiming)
    Rec.pb(parts, "crouch", sneaking)
    Rec.pb(parts, "strafe", Rec.flag(player, "isStrafing"))
    Rec.pb(parts, "veh", vehicle)
    Rec.ps(parts, "wpn", weaponId or "none")
    Rec.ps(parts, "wcls", class or "none")
    if item ~= nil and class ~= "melee" then
        Rec.pn(parts, "ammo", Rec.number(item, "getCurrentAmmoCount"), 0)
        Rec.pb(parts, "chamber", Rec.flag(item, "isRoundChambered"))
    end
    Rec.pn(parts, "floor", math.floor(z + 0.001), 0)
    Rec.pb(parts, "stairs", Rec.flag(square, "HasStairs"))
    Rec.pb(parts, "indoor", Rec.call(square, "getRoom") ~= nil)
    Rec.pn(parts, "cover", Rec.coverMask(square), 0)
    Rec.pn(parts, "hz", scan.zombies, 0)
    Rec.pn(parts, "hn", scan.npcs, 0)
    if tgtRaw ~= nil then Rec.pr(parts, "tgt", tgtRaw) end
    Rec.metrics.samples = Rec.metrics.samples + 1
    Rec.samples = Rec.samples + 1
    Rec.emit(Rec.join(parts))

    if Rec.state ~= "rec" then return false end
    if Rec.writeFailed then return Rec.failed() end
    if Rec.auto and not aiming and now - (Rec.lastAimAt or now) >= Rec.stopMs then return Rec.stop("auto") end
    if now >= Rec.flushAt then
        Rec.flushAt = now + Rec.flushMs
        Rec.flush()
        if Rec.writeFailed then return Rec.failed() end
    end
    if now >= Rec.noteAt then
        Rec.noteAt = now + Rec.noteMs
        Rec.status(now)
    end
    return true
end

function Rec.status(now)
    if Rec.legendUntil ~= nil and now < Rec.legendUntil then
        local text = Rec.legendText()
        local player = Rec.player()
        if player ~= nil and type(player.setHaloNote) == "function" then player:setHaloNote(text, 235, 235, 120, 120) end
        return text
    end
    Rec.say(ProjectALife.Text.ui("REC {seconds} s", { seconds = math.floor((now - Rec.t0) / 1000) }), true)
    return nil
end

function Rec.legendText()
    local parts = { ProjectALife.Text.ui("TAG") }
    for index = 1, #Rec.labels do parts[#parts + 1] = tostring(index) .. " " .. Rec.labels[index] end
    parts[#parts + 1] = tostring(Rec.textSlot) .. " " .. ProjectALife.Text.ui("text")
    return table.concat(parts, "  ")
end

function Rec.failed()
    Rec.say(ProjectALife.Text.ui("REC write failed, stopped"), false)
    print("[ALIFE-REC] write failed: " .. tostring(Rec.lastError))
    Rec.finish("write_failed", true)
    return false
end

function Rec.tick()
    local now = Rec.clock()
    if Rec.state == "rec" then
        if now < Rec.nextAt then return end
        Rec.nextAt = Rec.nextAt + Rec.periodMs
        if Rec.nextAt <= now then Rec.nextAt = now + Rec.periodMs end
        local ok, err = pcall(Rec.sample, now)
        if not ok then
            Rec.metrics.sampleErrors = Rec.metrics.sampleErrors + 1
            Rec.lastError = tostring(err)
            Rec.errors = Rec.errors + 1
            if Rec.errors >= Rec.failuresMax then Rec.stop("error") end
        end
        return
    end
    if Rec.state == "idle" then Rec.poll(now) end
end

function Rec.poll(now)
    Rec.metrics.polls = Rec.metrics.polls + 1
    local player = Rec.player()
    if player == nil then return false end
    local aiming = Rec.flag(player, "isAiming")
    if not aiming then
        Rec.needLower = false
        Rec.aimPolls = 0
        return false
    end
    if Rec.needLower then return false end
    Rec.aimPolls = (Rec.aimPolls or 0) + 1
    if Rec.aimPolls >= 2 then return Rec.start("auto") end
    return false
end

function Rec.setTick(mode)
    local handlers = ProjectALife.Handlers
    if mode == "off" then
        handlers.remove("OnTick", "ALifeManeuverRecTick")
    elseif mode == "idle" then
        handlers.add("OnTick", "ALifeManeuverRecTick", Rec.tick, { every = Rec.pollEvery, live = true })
    else
        handlers.add("OnTick", "ALifeManeuverRecTick", Rec.tick, { every = 1, live = true })
    end
end

function Rec.bindEvents()
    if type(Events) ~= "table" then return false end
    Rec.unbindEvents()
    local swing, hit = Events.OnWeaponSwing, Events.OnHitZombie
    if swing ~= nil and type(swing.Add) == "function" then
        swing.Add(Rec.onSwing)
        Rec.swingEvent = swing
    end
    if hit ~= nil and type(hit.Add) == "function" then
        hit.Add(Rec.onHit)
        Rec.hitEvent = hit
    end
    return true
end

function Rec.unbindEvents()
    if Rec.swingEvent ~= nil and type(Rec.swingEvent.Remove) == "function" then Rec.swingEvent.Remove(Rec.onSwing) end
    if Rec.hitEvent ~= nil and type(Rec.hitEvent.Remove) == "function" then Rec.hitEvent.Remove(Rec.onHit) end
    Rec.swingEvent, Rec.hitEvent = nil, nil
end

function Rec.onSwing(character, weapon)
    if Rec.state ~= "rec" then return end
    local player = Rec.player()
    if character == nil or character ~= player then return end
    local now = Rec.clock()
    local ranged = weapon ~= nil and Rec.flag(weapon, "isRanged")
    local extra = {}
    Rec.ps(extra, "wpn", Rec.call(weapon, "getFullType") or "none")
    Rec.pb(extra, "ranged", ranged)
    if ranged then
        Rec.pn(extra, "ammo", Rec.number(weapon, "getCurrentAmmoCount"), 0)
        if Rec.lastBearing ~= nil and now - Rec.lastAt <= 250 then
            Rec.pn(extra, "off", Rec.lastBearing, 1)
            Rec.pn(extra, "rng", Rec.lastRange, 2)
        end
    end
    Rec.lastShotAt = now
    Rec.event(ranged and "shot" or "swing", now, extra)
end

function Rec.onHit(zombie, wielder, part, weapon)
    if Rec.state ~= "rec" then return end
    local player = Rec.player()
    if wielder == nil or wielder ~= player then return end
    local now = Rec.clock()
    local extra = {}
    Rec.ps(extra, "kind", Rec.isNpc(zombie) and "npc" or "zombie")
    Rec.pb(extra, "target", zombie ~= nil and zombie == Rec.target)
    if Rec.lastShotAt ~= nil then Rec.pn(extra, "sinceShot", now - Rec.lastShotAt, 0) end
    Rec.event("hit", now, extra)
end

function Rec.tag(label)
    if Rec.state ~= "rec" then return false end
    label = string.lower(tostring(label or ""))
    label = string.gsub(label, "[^%w_%-]", "_")
    label = string.sub(label, 1, 24)
    if label == "" then return false end
    local extra = {}
    Rec.ps(extra, "label", label)
    Rec.metrics.tags = Rec.metrics.tags + 1
    Rec.event("tag", Rec.clock(), extra)
    Rec.say(ProjectALife.Text.ui("TAG {label}", { label = label }), true)
    return true
end

function Rec.slotOf(key)
    if type(Keyboard) ~= "table" then return nil end
    for slot = 1, Rec.textSlot do
        if Keyboard["KEY_NUMPAD" .. tostring(slot)] == key then return slot end
    end
    return nil
end

function Rec.onText(target, button)
    Rec.textOpen = false
    if button == nil or button.internal ~= "OK" then return end
    local entry = button.parent ~= nil and button.parent.entry or nil
    local text = Rec.call(entry, "getText")
    if type(text) == "string" then Rec.tag(text) end
end

function Rec.askText()
    if type(ISTextBox) ~= "table" or type(getCore) ~= "function" then return false end
    local core = getCore()
    local width, height = Rec.number(core, "getScreenWidth"), Rec.number(core, "getScreenHeight")
    if width == nil or height == nil then return false end
    local box = ISTextBox:new(math.floor(width / 2 - 150), math.floor(height / 2 - 60), 300, 120,
        ProjectALife.Text.ui("Tag text"), "", nil, Rec.onText, 0)
    box:initialise()
    box:addToUIManager()
    Rec.textOpen = true
    return true
end

function Rec.keyHit(name, key, default)
    local keys = ProjectALife.UI2Keys
    if keys.registered(name) then return keys.pressed(name, key) end
    return type(Keyboard) == "table" and default ~= nil and key == default
end

function Rec.onKey(key)
    if key == nil or Rec.textOpen then return end
    local default = nil
    if type(Keyboard) == "table" then default = Keyboard.KEY_F9 end
    if Rec.keyHit(Rec.keyToggle, key, default) then return Rec.toggle() end
    if Rec.state ~= "rec" then return end
    if type(Keyboard) == "table" then default = Keyboard.KEY_F10 end
    if Rec.keyHit(Rec.keyTag, key, default) then
        local now = Rec.clock()
        if Rec.legendUntil ~= nil and now < Rec.legendUntil then Rec.legendUntil = nil
        else Rec.legendUntil = now + Rec.legendMs end
        Rec.noteAt = 0
        return
    end
    local slot = Rec.slotOf(key)
    if slot == nil then return end
    if slot == Rec.textSlot then return Rec.askText() end
    Rec.tag(Rec.labels[slot])
end

function Rec.toggle()
    if Rec.state == "rec" then return Rec.stop("manual") end
    if Rec.state == "idle" then return Rec.start("manual") end
    return false
end

function Rec.start(how)
    if Rec.state ~= "idle" then return false end
    if not Rec.allowed() then
        Rec.metrics.refused = Rec.metrics.refused + 1
        Rec.say(ProjectALife.Text.ui(Rec.refusal()), false)
        return false
    end
    local player = Rec.player()
    if player == nil then return false end
    local cfg = Rec.config()
    local now = Rec.clock()
    Rec.seq = Rec.seq + 1
    Rec.startedStamp = Rec.stamp()
    Rec.file = "rec_" .. Rec.startedStamp .. "_" .. tostring(Rec.seq) .. ".txt"
    Rec.cfg = cfg
    Rec.capBytes = cfg.maxKB * 1024
    Rec.periodMs = math.floor(1000 / cfg.hz)
    Rec.stopMs = cfg.stopSeconds * 1000
    Rec.auto = how == "auto"
    Rec.t0, Rec.nextAt, Rec.flushAt, Rec.noteAt = now, now, now + Rec.flushMs, now
    Rec.pending, Rec.pendingBytes, Rec.bytes, Rec.samples = {}, 0, 0, 0
    Rec.fileStarted, Rec.writeFailed, Rec.stopping, Rec.errors = false, false, false, 0
    Rec.lastAt, Rec.lastX, Rec.lastY, Rec.target, Rec.targetSource = nil, nil, nil, nil, nil
    Rec.prevAim, Rec.prevCrouch, Rec.prevReload, Rec.prevMove, Rec.prevHealth = nil, nil, nil, nil, nil
    Rec.lastBearing, Rec.lastRange, Rec.lastShotAt, Rec.lastAimAt = nil, nil, nil, now
    Rec.legendUntil = nil
    local indexed, why = Rec.rotate(Rec.file, cfg.maxFiles)
    if not indexed then
        Rec.lastError = why
        Rec.metrics.writeFailures = Rec.metrics.writeFailures + 1
        Rec.say(ProjectALife.Text.ui("REC write failed, stopped"), false)
        print("[ALIFE-REC] cannot write the recording index: " .. tostring(why))
        return false
    end
    Rec.state = "rec"
    Rec.emit(Rec.header(now, cfg, Rec.auto))
    Rec.flush()
    if Rec.writeFailed then return Rec.failed() end
    Rec.bindEvents()
    Rec.setTick("run")
    Rec.metrics.starts = Rec.metrics.starts + 1
    Rec.say(ProjectALife.Text.ui("REC started"), true)
    print("[ALIFE-REC] recording " .. Rec.file .. (Rec.auto and " (aim)" or " (manual)"))
    return true
end

function Rec.finish(why, silent)
    Rec.unbindEvents()
    Rec.state = "idle"
    Rec.target = nil
    Rec.legendUntil = nil
    Rec.textOpen = false
    Rec.pending, Rec.pendingBytes = {}, 0
    local cfg = Rec.cfg
    if cfg ~= nil and cfg.autoOnAim == true then
        Rec.needLower = true
        Rec.aimPolls = 0
        Rec.setTick("idle")
    else
        Rec.setTick("off")
    end
    Rec.lastStop = { why = why, file = Rec.file, samples = Rec.samples, bytes = Rec.bytes }
    Rec.metrics.stops = Rec.metrics.stops + 1
    return true
end

function Rec.stop(why)
    if Rec.state ~= "rec" or Rec.stopping then return false end
    Rec.stopping = true
    local now = Rec.clock()
    local extra = {}
    Rec.ps(extra, "why", why)
    Rec.pn(extra, "samples", Rec.samples, 0)
    Rec.pn(extra, "bytes", Rec.bytes, 0)
    Rec.event("end", now, extra)
    local flushed = Rec.flush()
    local file = Rec.file
    if not flushed then
        Rec.say(ProjectALife.Text.ui("REC write failed, stopped"), false)
        print("[ALIFE-REC] write failed on stop: " .. tostring(Rec.lastError))
    else
        Rec.say(ProjectALife.Text.ui("REC saved {file}", { file = file }), true)
        print("[ALIFE-REC] saved " .. file .. " samples=" .. tostring(Rec.samples) .. " bytes=" .. tostring(Rec.bytes) .. " why=" .. tostring(why))
    end
    Rec.finish(why, true)
    Rec.stopping = false
    return flushed
end

function Rec.arm()
    local handlers = ProjectALife.Handlers
    handlers.add("OnKeyPressed", "ALifeManeuverRecKey", Rec.onKey)
    Rec.registerKeys()
    Rec.state = "idle"
    Rec.cfg = Rec.config()
    Rec.needLower = false
    Rec.aimPolls = 0
    if Rec.cfg.autoOnAim then Rec.setTick("idle") end
    return true
end

function Rec.disarm()
    if Rec.state == "rec" then Rec.stop("disarm") end
    local handlers = ProjectALife.Handlers
    if handlers ~= nil then
        handlers.remove("OnKeyPressed", "ALifeManeuverRecKey")
        handlers.remove("OnTick", "ALifeManeuverRecTick")
    end
    Rec.unbindEvents()
    Rec.state = "off"
end

function Rec.boot()
    Rec.metrics.boots = Rec.metrics.boots + 1
    if Rec.state ~= "off" then Rec.disarm() end
    if not Rec.optBool("Recorder_Enabled", false) then return false end
    if not Rec.devOk() then return false end
    return Rec.arm()
end

function Rec.registerKeys()
    local keys = ProjectALife.UI2Keys
    if type(Keyboard) ~= "table" then return false end
    keys.register(Rec.keyToggle, Keyboard.KEY_F9)
    keys.register(Rec.keyTag, Keyboard.KEY_F10)
    return true
end

ProjectALife.Handlers.add("OnGameStart", "ALifeManeuverRecBoot", Rec.boot)

return Rec
