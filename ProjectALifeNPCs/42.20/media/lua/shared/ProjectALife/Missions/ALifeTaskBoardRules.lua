require "ProjectALife/Missions/ALifeTaskBoardData"
require "ProjectALife/Missions/ALifeTaskRules"
require "ProjectALife/Missions/ALifeMissionDefs"

ProjectALife = ProjectALife or {}

local Rules = {}
ProjectALife.TaskBoardRules = Rules

local Data = ProjectALife.TaskBoardData
local Base = ProjectALife.TaskRules

Rules.stepKinds = { reach = true, hold = true, clear = true, fetch = true, use = true }

Rules.groups = { civ = true, work = true, rescue = true, law = true, mil = true, out = true, raid = true }

Rules.dirs = {
    { 1, 0 }, { 0.92, 0.38 }, { 0.71, 0.71 }, { 0.38, 0.92 }, { 0, 1 }, { -0.38, 0.92 }, { -0.71, 0.71 }, { -0.92, 0.38 },
    { -1, 0 }, { -0.92, -0.38 }, { -0.71, -0.71 }, { -0.38, -0.92 }, { 0, -1 }, { 0.38, -0.92 }, { 0.71, -0.71 }, { 0.92, -0.38 },
}

Rules.names = { "Marta", "Eli", "Josie", "Hank", "Wren", "Cal", "Dora", "Nate", "Ruth", "Gus", "Lena", "Tobias" }

function Rules.roll(key)
    return Base.stableRoll(key)
end

function Rules.styleList(def)
    local out = {}
    for _, style in ipairs(Data.styles) do
        if type(def.paths) == "table" and def.paths[style] ~= nil then out[#out + 1] = style end
    end
    return out
end

function Rules.itemCount(world, player, entry)
    return world.count(player, entry.t, entry.filled == true, entry.water == true)
end

function Rules.haveAll(world, player, items)
    for _, entry in ipairs(items or {}) do
        if Rules.itemCount(world, player, entry) < entry.n - 0.000001 then return false, entry end
    end
    return true, nil
end

function Rules.takeAll(world, player, items)
    local ok = Rules.haveAll(world, player, items)
    if not ok then return false end
    for _, entry in ipairs(items or {}) do
        if world.take(player, entry.t, entry.n, entry.filled == true, entry.water == true) ~= true then return false end
    end
    return true
end

function Rules.eligible(def, ctx)
    local ok = false
    for _, group in ipairs(def.giver) do
        if group == ctx.group then ok = true end
    end
    if not ok then return false, "group" end
    if (tonumber(ctx.repLevel) or 0) < def.repMin then return false, "rep" end
    local entry = ctx.entry or {}
    if def.needs ~= nil and not (type(entry.unlocks) == "table" and entry.unlocks[def.needs] == true) then return false, "needs" end
    local doneAt = type(entry.done) == "table" and tonumber(entry.done[def.id]) or nil
    if doneAt ~= nil and ctx.hours - doneAt < Data.limits.repeatHours then return false, "repeat" end
    return true, nil
end

function Rules.mapSkip(def)
    local Defs = ProjectALife.MissionDefs
    if not Defs.fallbackOn() then return false end
    local lab = ProjectALife.Experiments
    if lab ~= nil and type(lab.enabled) == "function" and lab.enabled(Defs.nomap.arrowRow) == true then return false end
    local ring, named = 0, 0
    for _, path in pairs(def.paths or {}) do
        for _, step in ipairs(path.steps or {}) do
            local spec = step.place ~= nil and Data.places[step.place] or nil
            if spec ~= nil and spec.here ~= true then
                if spec.names ~= nil then named = named + 1 else ring = ring + 1 end
            end
        end
    end
    return ring > 0 and named == 0
end

function Rules.candidates(ctx)
    local out = {}
    for _, id in ipairs(Data.order) do
        local def = Data.byId[id]
        if Rules.eligible(def, ctx) and not Rules.mapSkip(def) then out[#out + 1] = def end
    end
    return out
end

function Rules.pick(ctx, key)
    local list = Rules.candidates(ctx)
    if #list == 0 then return nil end
    local index = math.floor(Rules.roll("tbpick:" .. tostring(key)) * #list) + 1
    if index > #list then index = #list end
    return list[index]
end

function Rules.groupReady(board, groupKey, hours)
    local groups = type(board) == "table" and board.groups or nil
    local untilHours = type(groups) == "table" and tonumber(groups[groupKey]) or nil
    return untilHours == nil or hours >= untilHours
end

function Rules.markGroup(board, groupKey, hours, mult)
    board.groups = type(board.groups) == "table" and board.groups or {}
    board.groups[groupKey] = hours + Data.limits.groupCooldownHours * (tonumber(mult) or 1)
    local count = 0
    for key, untilHours in pairs(board.groups) do
        if hours >= (tonumber(untilHours) or 0) then board.groups[key] = nil else count = count + 1 end
    end
    return count
end

function Rules.flat(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

function Rules.ringSite(spec, anchor, seed)
    local dir = Rules.dirs[math.floor(Rules.roll(seed .. ":dir") * #Rules.dirs) + 1] or Rules.dirs[1]
    local low, high = spec.ring[1], spec.ring[2]
    local far = low + (high - low) * Rules.roll(seed .. ":far")
    return { x = math.floor(anchor.x + dir[1] * far), y = math.floor(anchor.y + dir[2] * far), z = 0, word = spec.word, ring = true }
end

function Rules.poiSite(spec, anchor, seed, world, taken)
    if type(world.poi) ~= "function" or spec.names == nil then return nil end
    local rows = world.poi(anchor.x, anchor.y, math.min(spec.max, Data.limits.poiRadius + 60), spec.names) or {}
    local fits = {}
    for _, row in ipairs(rows) do
        local d = Rules.flat(row.x, row.y, anchor.x, anchor.y)
        local apart = true
        for _, other in ipairs(taken) do
            if Rules.flat(row.x, row.y, other.x, other.y) < 25 then apart = false end
        end
        if d >= spec.min and d <= spec.max and (tonumber(row.z) or 0) == 0 and apart then fits[#fits + 1] = row end
        if #fits >= 6 then break end
    end
    if #fits == 0 then return nil end
    local row = fits[math.floor(Rules.roll(seed .. ":poi") * #fits) + 1] or fits[1]
    return { x = math.floor(row.x), y = math.floor(row.y), z = 0, word = spec.word }
end

function Rules.siteFor(placeKey, anchor, seed, world, prev, taken)
    local spec = Data.places[placeKey]
    if spec == nil then return nil end
    if spec.here == true then return { x = math.floor(anchor.x), y = math.floor(anchor.y), z = 0, word = spec.word } end
    local from = (spec.fromPrev == true and prev ~= nil) and prev or anchor
    if spec.ring ~= nil then return Rules.ringSite(spec, from, seed) end
    local site = Rules.poiSite(spec, anchor, seed, world, taken)
    if site ~= nil then return site end
    local fallback = { word = spec.word, ring = { spec.min, math.min(spec.max, spec.min + 70) } }
    local out = Rules.ringSite(fallback, anchor, seed)
    out.fallback = true
    return out
end

function Rules.rollReward(classId, mult, seed)
    local class = Data.rewards[classId]
    if class == nil then return {} end
    local pool, out, used = class.pool, {}, {}
    local want = math.min(class.picks, #pool)
    local guard = 0
    while #out < want and guard < 24 do
        guard = guard + 1
        local index = math.floor(Rules.roll(seed .. ":rw" .. guard) * #pool) + 1
        if index > #pool then index = #pool end
        if used[index] ~= true then
            used[index] = true
            local count = math.max(1, math.floor(pool[index][2] * (tonumber(mult) or 1) + 0.5))
            out[#out + 1] = { pool[index][1], count }
        end
    end
    return out
end

function Rules.newName(seed)
    return Rules.names[math.floor(Rules.roll(seed .. ":name") * #Rules.names) + 1] or Rules.names[1]
end

function Rules.build(def, style, ctx)
    local path = def.paths[style]
    if path == nil then return nil, "no_path" end
    local seed = tostring(ctx.seedKey) .. ":" .. def.id
    local job = {
        id = def.id, style = style, giver = ctx.giverUid, group = ctx.group, faction = ctx.faction, state = "active", stage = 1,
        startHours = ctx.hours, untilHours = ctx.hours + def.hours, lastHours = ctx.hours, seed = seed, auto = ctx.auto == true or nil,
        sites = {}, prog = {}, name = Rules.newName(seed),
    }
    local prev
    local taken = {}
    for index, step in ipairs(path.steps) do
        job.prog[index] = {}
        if step.place ~= nil then
            local site = Rules.siteFor(step.place, ctx.anchor, seed .. ":s" .. index, ctx.world, prev, taken)
            if site == nil then return nil, "no_site" end
            job.sites[index] = site
            prev = site
            taken[#taken + 1] = site
        end
    end
    job.reward = Rules.rollReward(def.reward, path.mult, seed .. ":" .. style)
    if #path.steps == 0 then job.state = "ready" end
    return job, nil
end

function Rules.pathOf(job, def)
    if type(job) ~= "table" or type(def) ~= "table" or type(def.paths) ~= "table" then return nil end
    return def.paths[job.style]
end

function Rules.near(pos, site, radius)
    return Rules.flat(pos.x, pos.y, site.x, site.y) <= radius
end

function Rules.spawnLanded(p, made)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("bugsui_clear_spawn_retry") ~= true then return true end
    if type(made) ~= "number" or made > 0 then return true end
    p.spawnTries = (tonumber(p.spawnTries) or 0) + 1
    return p.spawnTries >= 8
end

function Rules.stepTick(job, step, index, pos, world, player, hours, events)
    local limits = Data.limits
    local p = job.prog[index]
    if type(p) ~= "table" then p = {}; job.prog[index] = p end
    local site = job.sites[index]
    local d = site ~= nil and Rules.flat(pos.x, pos.y, site.x, site.y) or math.huge
    local radius = step.r or limits.reachRadius
    if step.k == "reach" then
        if step.spawn ~= nil and p.spawned ~= true and d <= limits.spawnRange then
            if Rules.spawnLanded(p, world.spawn(site, step.spawn)) then p.spawned = true end
        end
        if step.alarm == true and d > radius and hours >= (tonumber(p.noiseAt) or 0) and type(world.noise) == "function" then
            world.noise(site)
            p.noiseAt = hours + limits.alarmHours
        end
        if d <= radius then
            if p.arrived ~= true then
                p.arrived = true
                if step.give ~= nil then world.give(player, step.give) end
            end
            return true
        end
        return false
    end
    if step.k == "hold" then
        if d > limits.reachRadius * 2 then return false end
        local gap = hours - (tonumber(job.lastHours) or hours)
        if gap > 0 and gap < limits.holdGap then p.held = (tonumber(p.held) or 0) + gap end
        if step.wave ~= nil and hours >= (tonumber(p.waveAt) or hours) then
            if p.waveAt ~= nil then world.spawn(site, step.wave) end
            p.waveAt = hours + limits.waveHours
        end
        if step.noise == true and hours >= (tonumber(p.noiseAt) or 0) and type(world.noise) == "function" then
            world.noise(site)
            p.noiseAt = hours + limits.noiseHours
        end
        return (tonumber(p.held) or 0) >= step.hours
    end
    if step.k == "clear" then
        local area = step.r or limits.clearRadius
        if p.spawned ~= true and d <= limits.spawnRange then
            if Rules.spawnLanded(p, world.spawn(site, step.spawn)) then
                p.spawned = true
                p.spawnedAt = hours
            end
        end
        if d <= area then p.engaged = true end
        if p.engaged == true and p.spawned == true and hours - (tonumber(p.spawnedAt) or hours) >= 0.005
                and world.zombies(site, area) <= step.max then
            return true
        end
        return false
    end
    if step.k == "fetch" then
        return (Rules.haveAll(world, player, step.items))
    end
    if step.k == "use" then
        if d > radius then return false end
        if not Rules.haveAll(world, player, step.items) then return false end
        if step.keep ~= true and not Rules.takeAll(world, player, step.items) then return false end
        if step.give ~= nil then world.give(player, step.give) end
        return true
    end
    return false
end

function Rules.markReady(job, hours, events)
    job.state = "ready"
    job.untilHours = math.max(job.untilHours, hours + Data.limits.claimHours)
    events[#events + 1] = { kind = "ready" }
end

function Rules.advance(job, def, pos, world, player, hours)
    local events = {}
    if type(job) ~= "table" or job.state ~= "active" then return events end
    local path = Rules.pathOf(job, def)
    if path == nil then
        job.state = "failed"
        job.why = "stale"
        events[1] = { kind = "fail", why = "stale" }
        return events
    end
    local guard = 0
    while job.state == "active" and guard < 4 do
        guard = guard + 1
        local step = path.steps[job.stage]
        if step == nil then
            Rules.markReady(job, hours, events)
            break
        end
        if not Rules.stepTick(job, step, job.stage, pos, world, player, hours, events) then break end
        events[#events + 1] = { kind = "step", stage = job.stage, last = path.steps[job.stage + 1] == nil }
        job.stage = job.stage + 1
        if path.steps[job.stage] == nil then Rules.markReady(job, hours, events) end
    end
    job.lastHours = hours
    return events
end

function Rules.cargoLost(job, def, world, player)
    local path = Rules.pathOf(job, def)
    if path == nil or path.carry == nil or job.state ~= "active" then return false end
    for index = job.stage, #path.steps do
        local step = path.steps[index]
        if step.k == "use" then
            for _, entry in ipairs(step.items) do
                for _, carried in ipairs(path.carry) do
                    if entry.t[1] == carried[1] and world.count(player, entry.t, false) < entry.n then return true end
                end
            end
        end
    end
    return false
end

function Rules.failCheck(job, ctx)
    if type(job) ~= "table" or (job.state ~= "active" and job.state ~= "ready") then return nil end
    if ctx.hours >= job.untilHours then return "expired" end
    if ctx.giverGone == true and job.auto ~= true then return "giver_lost" end
    if ctx.hostile == true and job.auto ~= true then return "rep_lost" end
    return nil
end

function Rules.reportCheck(job, def, world, player)
    if type(job) ~= "table" or job.state ~= "ready" then return false, "not_ready" end
    local path = Rules.pathOf(job, def)
    if path == nil then return false, "stale" end
    local ok, entry = Rules.haveAll(world, player, path.turn)
    if not ok then return false, "missing", entry end
    return true, nil
end

function Rules.report(job, def, world, player)
    local ok, why, entry = Rules.reportCheck(job, def, world, player)
    if not ok then return false, why, entry end
    local path = Rules.pathOf(job, def)
    if not Rules.takeAll(world, player, path.turn) then return false, "missing", nil end
    return true, nil
end

function Rules.handIn(job, def, world, player)
    if type(job) ~= "table" or job.state ~= "ready" then return false, 0, nil, "not_ready" end
    local path = Rules.pathOf(job, def)
    if path == nil then return false, 0, nil, "stale" end
    if type(job.handed) ~= "table" then job.handed = {} end
    local took, short = 0, nil
    for _, entry in ipairs(path.turn or {}) do
        local key = tostring(entry.t[1])
        local have = tonumber(job.handed[key]) or 0
        local give = math.min(entry.n - have, world.count(player, entry.t, entry.filled == true, entry.water == true))
        if give > 0.000001 and world.take(player, entry.t, give, entry.filled == true, entry.water == true) == true then
            have = have + give
            took = took + give
            job.handed[key] = have
        end
        if have < entry.n - 0.000001 and short == nil then short = entry end
    end
    return short == nil, took, short, nil
end

function Rules.canOwn(def, world, player)
    local path = def.paths.own
    if path == nil then return false end
    return (Rules.haveAll(world, player, path.turn))
end

function Rules.vars(job, index, pos)
    local site = job.sites[index]
    local out = { place = "spot", dist = "?", dir = "out there", where = "out there", name = job.name }
    if site == nil or pos == nil then return out end
    local d = Rules.flat(pos.x, pos.y, site.x, site.y)
    local Defs = ProjectALife.MissionDefs
    out.place = site.word
    out.dist = tostring(math.max(10, math.floor(d / 10 + 0.5) * 10))
    out.dir = Defs.direction(pos.x, pos.y, site.x, site.y)
    out.where = "the " .. site.word .. ", about " .. out.dist .. " meters " .. out.dir
    if Defs.fallbackOn() then
        local phrase = Defs.townPhrase(site.x, site.y)
        if phrase ~= nil then out.where = "the " .. site.word .. " " .. phrase .. ", about " .. out.dist .. " meters " .. out.dir end
        out.line = Defs.whereLine(pos.x, pos.y, site.x, site.y)
    end
    return out
end

function Rules.firstSite(job)
    for index = 1, #job.prog do
        if job.sites[index] ~= nil then return index, job.sites[index] end
    end
    return nil, nil
end

function Rules.currentSite(job)
    for index = job.stage, #job.prog do
        if job.sites[index] ~= nil then return index, job.sites[index] end
    end
    return nil, nil
end

function Rules.progressText(job, step)
    if step == nil then return "" end
    if step.k == "hold" then
        local p = job.prog[job.stage] or {}
        local left = math.max(0, step.hours - (tonumber(p.held) or 0))
        return "About " .. tostring(math.max(1, math.ceil(left * 60))) .. " minutes left on site"
    end
    if step.k == "fetch" then return "Keep them in your pack" end
    if step.k == "use" then return "Bring them to the spot" end
    if step.k == "clear" then return "Kill what is there" end
    return ""
end

function Rules.digest(job)
    if type(job) ~= "table" then return "" end
    local p = job.prog[job.stage] or {}
    return tostring(job.id) .. ":" .. tostring(job.state) .. ":" .. tostring(job.stage) .. ":" .. tostring(math.floor((tonumber(p.held) or 0) * 20))
end

function Rules.lint(def)
    local bad = {}
    local function add(text) bad[#bad + 1] = tostring(def.id) .. ": " .. text end
    local function stop(text)
        return type(text) ~= "string" or text == "" or string.sub(text, -1) == "." or string.find(text, "\226\128\148", 1, true) ~= nil
    end
    if type(def.id) ~= "string" or string.find(def.id, "^[a-z][a-z_]*$") == nil then add("bad id") end
    if Data.glyphs[def.glyph] ~= true then add("bad glyph") end
    if type(def.family) ~= "string" then add("no family") end
    if type(def.giver) ~= "table" or #def.giver == 0 then add("no giver") else
        for _, group in ipairs(def.giver) do if Rules.groups[group] ~= true then add("bad giver " .. tostring(group)) end end
    end
    if type(def.repMin) ~= "number" or def.repMin < 0 or def.repMin > 5 then add("bad repMin") end
    if type(def.hours) ~= "number" or def.hours < 6 or def.hours > Data.limits.taskMaxHours then add("bad hours") end
    if Data.rewards[def.reward] == nil then add("bad reward class") end
    if def.unlock ~= nil and Data.unlockLabels[def.unlock] == nil then add("unlock has no label") end
    if def.needs ~= nil then
        local made = false
        for _, other in ipairs(Data.tasks) do if other.unlock == def.needs then made = true end end
        if not made then add("needs an unlock nobody grants") end
    end
    if stop(def.title) or #def.title > 30 then add("bad title") end
    if stop(def.summary) then add("bad summary") end
    if stop(def.ask) or #def.ask > 62 then add("bad ask") end
    if stop(def.report) or #def.report > 62 then add("bad report") end
    if stop(def.impact) or #def.impact > 58 then add("bad impact") end
    local styles = 0
    for style, path in pairs(def.paths or {}) do
        styles = styles + 1
        local known = false
        for _, name in ipairs(Data.styles) do if name == style then known = true end end
        if not known then add("unknown style " .. tostring(style)) end
        if type(path.rep) ~= "number" or type(path.mult) ~= "number" or path.mult <= 0 or path.mult > 2 then add(style .. ": bad rep or mult") end
        local provided, needed = {}, {}
        for _, carry in ipairs(path.carry or {}) do provided[carry[1]] = true end
        for index, step in ipairs(path.steps) do
            if Rules.stepKinds[step.k] ~= true then add(style .. " step " .. index .. ": bad kind") end
            if stop(step.label) then add(style .. " step " .. index .. ": bad label") end
            if step.k ~= "fetch" and Data.places[step.place] == nil then add(style .. " step " .. index .. ": bad place") end
            if step.k == "hold" and (type(step.hours) ~= "number" or step.hours <= 0 or step.hours > Data.limits.stepMaxHours) then add(style .. " step " .. index .. ": bad hold hours") end
            if step.k == "clear" and (type(step.spawn) ~= "number" or type(step.max) ~= "number" or step.max >= step.spawn) then add(style .. " step " .. index .. ": bad clear") end
            for _, give in ipairs(step.give or {}) do provided[give[1]] = true end
            if step.k == "fetch" or step.k == "use" then
                if type(step.items) ~= "table" or #step.items == 0 then add(style .. " step " .. index .. ": no items") else
                    for _, entry in ipairs(step.items) do
                        if type(entry.t) ~= "table" or type(entry.n) ~= "number" or entry.n < 1 then add(style .. " step " .. index .. ": bad item") else
                            for _, typeId in ipairs(entry.t) do
                                if string.find(typeId, "^Base%.") == nil then add(style .. " step " .. index .. ": item id " .. typeId) end
                            end
                            if step.k == "fetch" then for _, typeId in ipairs(entry.t) do provided[typeId] = true end
                            else needed[#needed + 1] = entry end
                        end
                    end
                end
            end
        end
        for _, entry in ipairs(needed) do
            if provided[entry.t[1]] ~= true then add(style .. ": use item " .. entry.t[1] .. " is never provided") end
        end
        for _, entry in ipairs(path.turn or {}) do
            local ok = false
            for _, typeId in ipairs(entry.t) do if provided[typeId] == true then ok = true end end
            if not ok and style ~= "own" then add(style .. ": turn item " .. entry.t[1] .. " is never provided") end
        end
        if #path.steps == 0 and style ~= "own" then add(style .. ": no steps") end
    end
    if styles < 2 then add("fewer than two paths") end
    if def.paths ~= nil and def.paths.soft == nil and def.paths.hard == nil then add("no soft or hard path") end
    return bad
end

function Rules.lintAll()
    local bad, seen = {}, {}
    for _, def in ipairs(Data.tasks) do
        if seen[def.id] then bad[#bad + 1] = def.id .. ": duplicate id" end
        seen[def.id] = true
        for _, line in ipairs(Rules.lint(def)) do bad[#bad + 1] = line end
    end
    return bad
end

return Rules
