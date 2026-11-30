require "ProjectALife/Builder/ALifeDevAccess"
require "ProjectALife/Builder/ALifeDevLimits"
require "ProjectALife/Builder/ALifeBuildFormat"
require "ProjectALife/Builder/ALifeBuildCapture"

ProjectALife = ProjectALife or {}

local Limits = ProjectALife.BuilderLimits

local Session = {
    maxSide = Limits.maxSide,
    maxFloors = Limits.maxFloors,
    minZ = Limits.minZ,
    maxZ = Limits.maxZ,
    kinds = { "post", "entrance", "loot", "route", "note" },
    roles = { "guard", "sniper", "sit", "rest", "guitar", "work", "mechanic", "farm", "patrol", "radio", "window", "roof" },
    conducts = { "none", "leader", "sniper", "medic", "ambusher", "stealth", "gunner" },
    stores = { "munitions", "rations", "medicine", "hardware" },
    fronts = { "N", "E", "S", "W" },
    prefixes = { post = "P", entrance = "E", loot = "L", route = "R", note = "N" },
    kindHelp = {
        post = "A spot where one NPC stands guard or works. Drag to set which way they face.",
        entrance = "The main way in. Drag to set the side. Only one is kept.",
        loot = "A crate that gets stocked. Put it on a container.",
        route = "A point on a patrol path. Place them in walking order.",
        note = "A free text note for whoever reads the blueprint.",
    },
    maxNote = 120,
    maxDraws = 50,
    budgetMs = 8,
    prefsFile = "alife_builder_prefs.txt",
    prefKeys = { "front", "verbose", "font", "x", "y", "w", "h" },
}
ProjectALife.BuilderSession = Session

function Session.allowed(player)
    return ProjectALife.BuilderAccess.allowed(player)
end

function Session.clampZ(z)
    return math.max(Session.minZ, math.min(Session.maxZ, math.floor(tonumber(z) or 0)))
end

function Session.new(playerNum, x, y, z)
    x, y, z = math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0), Session.clampZ(z)
    local state = {
        playerNum = playerNum, name = "", front = "S", verbose = false, markers = {},
        x1 = x, y1 = y, x2 = x, y2 = y, z1 = z, z2 = z,
        ax = x, ay = y, az = z, anchorPicked = false, areaPicked = false,
        message = { kind = "info", text = "" },
        result = nil, stale = false, job = nil,
    }
    Session.refresh(state)
    return state
end

function Session.say(state, kind, text)
    state.message = { kind = kind, text = text }
    if kind == "error" then print(ProjectALife.BuilderFormat.tag .. "warn " .. text) end
end

function Session.touch(state)
    if state.result ~= nil then state.stale = true end
end

function Session.size(state)
    local w, h, floors = state.x2 - state.x1 + 1, state.y2 - state.y1 + 1, state.z2 - state.z1 + 1
    return w, h, floors, w * h * floors
end

function Session.limitText()
    return Session.maxSide .. " x " .. Session.maxSide .. " squares and " .. Session.maxFloors .. " floors"
end

function Session.refresh(state)
    local Format = ProjectALife.BuilderFormat
    local w, h, floors, squares = Session.size(state)
    state.big = w > Session.maxSide or h > Session.maxSide or floors > Session.maxFloors
    local floorWord = " floors"
    if floors == 1 then floorWord = " floor" end
    state.sizeText = Format.int(w) .. " x " .. Format.int(h) .. " squares, " .. Format.int(floors) .. floorWord
        .. " (" .. Format.int(squares) .. " squares)"
    state.sizeProblem = nil
    if state.big then
        state.sizeProblem = "Too big. The most is " .. Session.limitText() .. "."
        if floors > Session.maxFloors then state.sizeProblem = state.sizeProblem .. " Use the floor buttons to lower it." end
    end
    state.areaText = "area " .. Format.int(state.x1) .. "," .. Format.int(state.y1) .. " to "
        .. Format.int(state.x2) .. "," .. Format.int(state.y2)
    state.anchorText = "anchor " .. Format.xyz(state.ax, state.ay, state.az) .. ", front " .. state.front
    if not state.anchorPicked then state.anchorText = state.anchorText .. " (middle of the area)" end
    state.lowText = Format.int(state.z1)
    state.highText = Format.int(state.z2)
end

function Session.centre(state)
    state.ax = math.floor((state.x1 + state.x2) / 2)
    state.ay = math.floor((state.y1 + state.y2) / 2)
    state.az = state.z1
end

function Session.anchorInside(state)
    return state.ax >= state.x1 and state.ax <= state.x2 and state.ay >= state.y1 and state.ay <= state.y2
end

function Session.setArea(state, ax, ay, bx, by)
    state.x1, state.x2 = math.min(ax, bx), math.max(ax, bx)
    state.y1, state.y2 = math.min(ay, by), math.max(ay, by)
    state.areaPicked = true
    if not state.anchorPicked or not Session.anchorInside(state) then
        state.anchorPicked = false
        Session.centre(state)
    end
    Session.touch(state)
    Session.refresh(state)
end

function Session.shiftFloor(state, which, delta)
    if which == "low" then
        state.z1 = Session.clampZ(state.z1 + delta)
        if state.z1 > state.z2 then state.z2 = state.z1 end
    else
        state.z2 = Session.clampZ(state.z2 + delta)
        if state.z2 < state.z1 then state.z1 = state.z2 end
    end
    if not state.anchorPicked then
        state.az = state.z1
    else
        state.az = math.max(state.z1, math.min(state.z2, state.az))
    end
    Session.touch(state)
    Session.refresh(state)
end

function Session.setFloors(state, low, high)
    state.z1 = Session.clampZ(math.min(low, high))
    state.z2 = Session.clampZ(math.max(low, high))
    if not state.anchorPicked then
        state.az = state.z1
    else
        state.az = math.max(state.z1, math.min(state.z2, state.az))
    end
    Session.touch(state)
    Session.refresh(state)
end

function Session.setAnchor(state, x, y, z)
    state.ax, state.ay = math.floor(x), math.floor(y)
    state.az = math.max(state.z1, math.min(state.z2, math.floor(tonumber(z) or state.z1)))
    state.anchorPicked = true
    Session.touch(state)
    Session.refresh(state)
end

function Session.setFront(state, front)
    for index = 1, #Session.fronts do
        if Session.fronts[index] == front and state.front ~= front then
            state.front = front
            Session.touch(state)
        end
    end
    Session.refresh(state)
end

function Session.setName(state, name)
    name = tostring(name or "")
    if name ~= state.name then
        state.name = name
        Session.touch(state)
    end
end

function Session.sideOf(x, y, rx, ry)
    if rx == nil or ry == nil then return nil end
    local dx, dy = rx - x, ry - y
    if dx == 0 and dy == 0 then return nil end
    if math.abs(dx) >= math.abs(dy) then
        if dx > 0 then return "E" end
        return "W"
    end
    if dy > 0 then return "S" end
    return "N"
end

function Session.pick(list, value, fallback)
    for index = 1, #list do
        if list[index] == value then return value end
    end
    return fallback
end

function Session.removeWhere(state, kind, x, y, z)
    for index = #state.markers, 1, -1 do
        local m = state.markers[index]
        if m.kind == kind and (x == nil or (m.x == x and m.y == y and m.z == z)) then table.remove(state.markers, index) end
    end
end

function Session.addMarker(state, kind, x, y, z, rx, ry, options)
    options = options or {}
    kind = Session.pick(Session.kinds, kind, nil)
    if kind == nil then return nil end
    local marker = { kind = kind, x = math.floor(x), y = math.floor(y), z = math.floor(z) }
    if kind == "post" then
        marker.role = Session.pick(Session.roles, options.role, "guard")
        marker.conduct = Session.pick(Session.conducts, options.conduct, "none")
        marker.hold = options.hold == true
        if rx ~= nil and ry ~= nil and (rx ~= x or ry ~= y) then marker.fx, marker.fy = math.floor(rx), math.floor(ry) end
    elseif kind == "entrance" then
        marker.side = Session.sideOf(x, y, rx, ry) or state.front
        Session.removeWhere(state, "entrance")
    elseif kind == "loot" then
        marker.store = Session.pick(Session.stores, options.store, "munitions")
        marker.draws = math.max(1, math.min(Session.maxDraws, math.floor(tonumber(options.draws) or 3)))
        Session.removeWhere(state, "loot", marker.x, marker.y, marker.z)
    elseif kind == "note" then
        marker.text = ProjectALife.BuilderFormat.clean(options.text, Session.maxNote)
        if marker.text == "" then marker.text = "note" end
    end
    state.markers[#state.markers + 1] = marker
    Session.relabel(state)
    Session.touch(state)
    return marker
end

function Session.removeMarker(state, index)
    if state.markers[index] == nil then return false end
    table.remove(state.markers, index)
    Session.relabel(state)
    Session.touch(state)
    return true
end

function Session.undoMarker(state)
    local count = #state.markers
    if count == 0 then return false end
    return Session.removeMarker(state, count)
end

function Session.clearMarkers(state)
    state.markers = {}
    Session.relabel(state)
    Session.touch(state)
end

function Session.relabel(state)
    local Format = ProjectALife.BuilderFormat
    local numbers = {}
    for index = 1, #state.markers do
        local m = state.markers[index]
        numbers[m.kind] = (numbers[m.kind] or 0) + 1
        local text = Session.prefixes[m.kind] .. Format.int(numbers[m.kind]) .. " " .. m.kind .. " "
            .. Format.xyz(m.x, m.y, m.z)
        if m.kind == "post" then
            text = text .. " " .. m.role .. "/" .. m.conduct
            if m.hold then text = text .. " hold" end
            if m.fx ~= nil then text = text .. " face " .. Format.int(m.fx) .. "," .. Format.int(m.fy) end
        elseif m.kind == "entrance" then
            text = text .. " side " .. m.side
        elseif m.kind == "loot" then
            text = text .. " " .. m.store .. " x" .. Format.int(m.draws)
        elseif m.kind == "note" then
            text = text .. " " .. m.text
        end
        m.label = text
    end
end

function Session.markerCounts(list)
    local counts = {}
    for index = 1, #list do
        local kind = list[index].kind
        counts[kind] = (counts[kind] or 0) + 1
    end
    return counts
end

function Session.author(player)
    if player ~= nil and type(player.getUsername) == "function" then
        local ok, name = pcall(player.getUsername, player)
        if ok and name ~= nil then
            local clean = ProjectALife.BuilderFormat.clean(name, 40)
            if clean ~= "" then return clean end
        end
    end
    return "unknown"
end

function Session.date()
    if type(os) == "table" and type(os.date) == "function" then
        local ok, text = pcall(os.date, "%Y-%m-%d %H:%M")
        if ok and type(text) == "string" then return text end
    end
    return "unknown"
end

function Session.spec(state, player, stem, sync)
    local label = ProjectALife.BuilderFormat.clean(state.name, 60)
    if label == "" then label = stem end
    local markers = {}
    for index = 1, #state.markers do markers[index] = state.markers[index] end
    return {
        stem = stem, label = label, author = Session.author(player), captured = Session.date(),
        x1 = state.x1, y1 = state.y1, x2 = state.x2, y2 = state.y2, z1 = state.z1, z2 = state.z2,
        ax = state.ax, ay = state.ay, az = state.az, front = state.front,
        markers = markers, verbose = state.verbose == true, sync = sync == true,
    }
end

function Session.problem(state)
    if state.job ~= nil then return "A capture is already running." end
    if not state.areaPicked then return "Pick an area first: press Drag area in the world, then drag over the ground." end
    if state.big then return state.sizeProblem end
    return nil
end

function Session.availability(state, env)
    env = env or {}
    local Format = ProjectALife.BuilderFormat
    local a = {}
    local why = Session.problem(state)
    a.capture = { ok = why == nil, why = why }
    local noResult, resultWhy = state.result == nil, nil
    if state.job ~= nil then
        resultWhy = "Wait for the capture to finish."
    elseif noResult then
        resultWhy = "Capture the area first (step 3)."
    elseif state.stale then
        resultWhy = "The area, floors, name or markers changed. Capture again (step 3)."
    end
    a.save = { ok = resultWhy == nil, why = resultWhy }
    a.copy = { ok = resultWhy == nil, why = resultWhy }
    if a.copy.ok and env.clipboard == false then
        a.copy = { ok = false, why = Format.reason("no_clipboard") }
    end
    if a.copy.ok and state.result.bytes > Format.clipboardBytes then
        a.copy = { ok = false, why = Format.reason("too_big") }
    end
    local saved = state.result ~= nil and state.result.saved == true and not state.stale
    local savedWhy = nil
    if not saved then savedWhy = "Save to file first (step 4)." end
    a.copyPath = { ok = saved and env.clipboard ~= false, why = savedWhy }
    if saved and env.clipboard == false then a.copyPath.why = Format.reason("no_clipboard") end
    a.openFolder = { ok = env.folder ~= false, why = nil }
    if env.folder == false then a.openFolder.why = Format.reason("no_folder_opener") end
    local count = #state.markers
    local none = nil
    if count == 0 then none = "There are no markers yet." end
    a.undo = { ok = count > 0, why = none }
    a.clear = { ok = count > 0, why = none }
    return a
end

function Session.hint(state)
    if state.job ~= nil then return "Capturing. You can keep playing; it will finish in a moment." end
    if not state.areaPicked then return "Next: press Drag area in the world, then drag over the ground." end
    if state.big then return "Next: make the area smaller." end
    if state.result == nil then return "Next: press Capture area." end
    if state.stale then return "Something changed. Press Capture area again." end
    return "Next: press Copy to clipboard, or Save to file."
end

function Session.start(state, player, sync)
    local Format = ProjectALife.BuilderFormat
    local why = Session.problem(state)
    if why ~= nil then
        Session.say(state, "error", why)
        return false, why
    end
    local stem = Format.uniqueStem(Format.sanitize(state.name))
    if stem == nil then stem = Format.sanitize(state.name) end
    local spec = Session.spec(state, player, stem, sync)
    local ok, ctx = pcall(ProjectALife.BuilderCapture.begin, spec)
    if not ok then
        why = "Capture could not start: " .. tostring(ctx)
        Session.say(state, "error", why)
        return false, why
    end
    state.job = { ctx = ctx, spec = spec, stem = stem }
    state.result, state.stale = nil, false
    Session.say(state, "info", "Capturing...")
    return true
end

function Session.progress(state)
    if state.job == nil then return nil end
    return ProjectALife.BuilderCapture.progress(state.job.ctx)
end

function Session.cancel(state)
    if state.job == nil then return false end
    state.job = nil
    Session.say(state, "info", "Capture cancelled.")
    return true
end

function Session.pump(state, budgetMs)
    local job = state.job
    if job == nil then return false end
    local ok, done = pcall(ProjectALife.BuilderCapture.step, job.ctx, budgetMs or Session.budgetMs)
    if not ok then
        state.job = nil
        Session.say(state, "error", "Capture failed: " .. tostring(done))
        return false
    end
    if done then
        state.job = nil
        Session.finish(state, job)
    end
    return done == true
end

function Session.finish(state, job)
    local Format = ProjectALife.BuilderFormat
    local cap = job.ctx
    local ok, lines = pcall(Format.blueprint, cap)
    if not ok then
        Session.say(state, "error", "Could not build the blueprint text: " .. tostring(lines))
        return
    end
    Format.console(cap.console)
    local text = table.concat(lines, "\n") .. "\n"
    local floors = cap.z2 - cap.z1 + 1
    local warnings = {}
    for index = 1, #cap.warnLines do warnings[index] = cap.warnLines[index] end
    local kinds = {}
    for index = 1, #cap.kindOrder do kinds[#kinds + 1] = { kind = cap.kindOrder[index], count = cap.kinds[cap.kindOrder[index]] } end
    state.result = {
        text = text, bytes = #text, stem = job.stem, lines = lines, log = cap.log,
        rows = #cap.rows, markers = #cap.markers, kinds = kinds,
        markerKinds = Session.markerCounts(job.spec.markers),
        w = cap.x2 - cap.x1 + 1, h = cap.y2 - cap.y1 + 1, floors = floors,
        squares = cap.counts.squares, unloaded = cap.counts.unloaded, empty = cap.counts.empty,
        unloadedChunks = cap.unloadedList,
        skipped = cap.counts.skipped, lossy = cap.counts.lossy, built = cap.counts.built,
        people = cap.counts.people, corpses = cap.counts.corpses,
        ms = cap.ms or 0, warnings = warnings, saved = false,
    }
    state.stale = false
    local word = "ok"
    if cap.counts.unloaded > 0 then word = "warn" end
    Session.say(state, word, Session.doneText(state.result))
end

function Session.doneText(result)
    local Format = ProjectALife.BuilderFormat
    local text = "Captured " .. Format.int(result.rows) .. " rows in " .. Format.int(result.ms) .. " ms ("
        .. Format.int(math.floor(result.bytes / 1024 + 0.5)) .. " KB)."
    if result.unloaded > 0 then
        text = text .. " " .. Format.int(result.unloaded) .. " squares were not loaded" .. Session.chunkText(result)
            .. ". Walk closer and capture again."
    end
    return text
end

function Session.chunkText(result)
    local Format = ProjectALife.BuilderFormat
    local list = result.unloadedChunks
    if type(list) ~= "table" or #list == 0 then return "" end
    local parts = {}
    for index = 1, math.min(#list, 3) do
        local c = list[index]
        parts[#parts + 1] = Format.int(c.x1) .. "," .. Format.int(c.y1) .. ".." .. Format.int(c.x2) .. "," .. Format.int(c.y2)
    end
    local text = " (around " .. table.concat(parts, "; ")
    if #list > 3 then text = text .. "; and " .. Format.int(#list - 3) .. " more parts" end
    return text .. ")"
end

function Session.capture(state, player)
    local ok, why = Session.start(state, player, true)
    if not ok then return { ok = false, reason = why } end
    while state.job ~= nil do Session.pump(state, 1000000000) end
    if state.result == nil then return { ok = false, reason = state.message.text } end
    return { ok = true, result = state.result }
end

function Session.summaryLines(state)
    local Format = ProjectALife.BuilderFormat
    local r = state.result
    if r == nil then return {} end
    local lines = {}
    lines[#lines + 1] = Format.int(r.w) .. " x " .. Format.int(r.h) .. " squares, " .. Format.int(r.floors)
        .. " floor(s), " .. Format.int(r.squares) .. " squares looked at, " .. Format.int(r.ms) .. " ms"
    local parts = {}
    for index = 1, #r.kinds do parts[#parts + 1] = r.kinds[index].kind .. " " .. Format.int(r.kinds[index].count) end
    lines[#lines + 1] = "Rows " .. Format.int(r.rows) .. ": " .. table.concat(parts, ", ")
    local mparts = {}
    for index = 1, #Session.kinds do
        local kind = Session.kinds[index]
        if r.markerKinds[kind] ~= nil then mparts[#mparts + 1] = kind .. " " .. Format.int(r.markerKinds[kind]) end
    end
    local markerText = "none"
    if #mparts > 0 then markerText = table.concat(mparts, ", ") end
    lines[#lines + 1] = "Markers " .. Format.int(r.markers) .. ": " .. markerText
    lines[#lines + 1] = "Size " .. Format.int(math.floor(r.bytes / 1024 + 0.5)) .. " KB. Skipped " .. Format.int(r.skipped)
        .. ", lossy " .. Format.int(r.lossy) .. ", player-built " .. Format.int(r.built)
    if r.unloaded > 0 then
        lines[#lines + 1] = "WARNING: " .. Format.int(r.unloaded) .. " squares were not loaded" .. Session.chunkText(r)
            .. ". Walk closer and capture again."
    end
    if r.built > 0 then
        lines[#lines + 1] = "WARNING: " .. Format.int(r.built) .. " player-built tiles. The gate refuses these in presets."
    end
    if state.stale then lines[#lines + 1] = "OUT OF DATE: change detected. Capture again." end
    if r.saved then lines[#lines + 1] = "Saved as " .. r.blueprintName .. " and " .. r.logName end
    return lines
end

function Session.save(state)
    local Format = ProjectALife.BuilderFormat
    local av = Session.availability(state, {})
    if not av.save.ok then
        Session.say(state, "error", "Cannot save: " .. av.save.why)
        return { ok = false, reason = av.save.why }
    end
    local r = state.result
    local blueprintName, logName = Format.fileNames(r.stem)
    local wroteBlueprint, blueprintWhy = Format.writeLines(blueprintName, r.lines)
    if not wroteBlueprint then
        local text = "Save failed: " .. Format.reason(blueprintWhy) .. " You can still use Copy to clipboard."
        Session.say(state, "error", text)
        return { ok = false, reason = text }
    end
    local wroteLog, logWhy = Format.writeLines(logName, r.log)
    Format.indexAdd(r.stem)
    r.saved, r.blueprintName, r.logName = true, blueprintName, logName
    r.blueprintPath = Format.filePath(blueprintName)
    print(Format.tag .. "saved file=" .. blueprintName .. " log=" .. logName .. " bytes=" .. Format.int(r.bytes)
        .. " log_written=" .. tostring(wroteLog))
    if not wroteLog then
        Session.say(state, "warn", "Saved " .. blueprintName .. ". The log file failed: " .. Format.reason(logWhy))
    else
        Session.say(state, "ok", "Saved " .. blueprintName .. " and " .. logName .. ".")
    end
    return { ok = true, blueprint = blueprintName, log = logName, bytes = r.bytes }
end

function Session.copy(state)
    local Format = ProjectALife.BuilderFormat
    local av = Session.availability(state, {})
    if not av.copy.ok then
        Session.say(state, "error", "Cannot copy: " .. av.copy.why)
        return false, av.copy.why
    end
    local ok, why = Format.setClipboard(state.result.text)
    if ok then
        Session.say(state, "ok", "Copied " .. Format.int(math.floor(state.result.bytes / 1024 + 0.5))
            .. " KB to the clipboard. Paste it into ALifeBlueprintData.lua.")
    else
        Session.say(state, "error", "Not copied: " .. Format.reason(why))
    end
    return ok, why
end

function Session.copyPath(state)
    local Format = ProjectALife.BuilderFormat
    local av = Session.availability(state, {})
    if not av.copyPath.ok then
        Session.say(state, "error", "Cannot copy the path: " .. av.copyPath.why)
        return false, av.copyPath.why
    end
    local path = state.result.blueprintPath
    if path == nil then
        Session.say(state, "error", "The game did not tell where the file is. Look in the Zomboid/Lua folder.")
        return false, "no_folder_path"
    end
    local ok, why = Format.setClipboard(path)
    if ok then
        Session.say(state, "ok", "Copied the file path to the clipboard.")
    else
        Session.say(state, "error", "Not copied: " .. Format.reason(why))
    end
    return ok, why
end

function Session.openFolder(state)
    local Format = ProjectALife.BuilderFormat
    local ok, info = Format.openFolder()
    if ok then
        Session.say(state, "ok", "Opened " .. tostring(info))
    else
        local dir = Format.luaDir()
        local text = "Could not open the folder: " .. Format.reason(info)
        if dir ~= nil then text = text .. " It is " .. dir end
        Session.say(state, "error", text)
    end
    return ok, info
end

function Session.prefs()
    local lines = ProjectALife.BuilderFormat.readLines(Session.prefsFile)
    local prefs = {}
    if lines == nil then return prefs end
    for index = 1, #lines do
        local key, value = string.match(lines[index], "^(%a+)=(.*)$")
        if key ~= nil and Session.pick(Session.prefKeys, key, nil) ~= nil then prefs[key] = value end
    end
    return prefs
end

function Session.savePrefs(prefs)
    local lines = {}
    for index = 1, #Session.prefKeys do
        local key = Session.prefKeys[index]
        if prefs[key] ~= nil then lines[#lines + 1] = key .. "=" .. tostring(prefs[key]) end
    end
    return ProjectALife.BuilderFormat.writeLines(Session.prefsFile, lines)
end

function Session.applyPrefs(state, prefs)
    if prefs.front ~= nil then Session.setFront(state, prefs.front) end
    if prefs.verbose ~= nil then state.verbose = prefs.verbose == "true" end
end

return Session
