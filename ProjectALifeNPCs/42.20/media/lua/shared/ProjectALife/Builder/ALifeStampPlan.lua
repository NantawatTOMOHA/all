require "ProjectALife/Builder/ALifeDevLimits"
require "ProjectALife/Builder/ALifeBuildFormat"

ProjectALife = ProjectALife or {}

local Plan = {
    supported = { floor = true, tile = true, light = true, stairs = true, container = true },
    reasons = {
        unloaded = "the area is not loaded",
        safehouse = "inside a safehouse",
        items = "items lie on the square",
        built = "a player built object is there",
        occupied = "something is already there",
        blocked = "an object that cannot be removed is in the way",
        rotation = "has no sprite for this turn",
        sprite = "the game does not know this sprite",
        height = "outside the floors the game has",
        unsupported = "cannot be built from a sprite name",
        lost = "the area unloaded while placing",
        failed = "the game refused it",
        changed = "the square changed while placing",
    },
    unsupportedOps = {
        generator = "generators", radio = "radios", vehicle = "vehicles", items = "loose items",
    },
    specialContainers = {
        stove = true, clothingdryer = true, clothingwasher = true, combinationwasherdryer = true,
        fireplace = true, barbecue = true, microwave = true, toaster = true, coffeemaker = true, television = true,
    },
    sampleLimit = 60,
    chunkLimit = 40,
    chunkSize = 8,
    checkEvery = 24,
}
ProjectALife.BuilderPlan = Plan

function Plan.turn(dx, dy, rot)
    for _ = 1, rot do dx, dy = -dy, dx end
    return dx, dy
end

function Plan.turnEdge(dx, dy, edge, rot)
    for _ = 1, rot do
        if edge == "N" then
            dx, dy, edge = 1 - dy, dx, "W"
        elseif edge == "W" then
            dx, dy, edge = -dy, dx, "N"
        elseif edge == "NW" then
            dx, dy = 1 - dy, dx
        else
            dx, dy = -dy, dx
        end
    end
    return dx, dy, edge
end

function Plan.key(x, y, z)
    return string.format("%d,%d,%d", x, y, z)
end

function Plan.split(text, sep)
    local parts = {}
    local pos = 1
    while true do
        local at = string.find(text, sep, pos, true)
        if at == nil then
            parts[#parts + 1] = string.sub(text, pos)
            return parts
        end
        parts[#parts + 1] = string.sub(text, pos, at - 1)
        pos = at + #sep
    end
end

function Plan.startsAny(text, prefixes)
    if type(text) ~= "string" then return false end
    for index = 1, #prefixes do
        if string.sub(text, 1, #prefixes[index]) == prefixes[index] then return true end
    end
    return false
end

function Plan.limits(bp, opts)
    local L = ProjectALife.BuilderLimits
    if bp == nil or bp.box == nil then return "the blueprint has no rows" end
    if #bp.rows > L.maxRows then return "the blueprint has too many rows" end
    if bp.w > L.maxSide or bp.h > L.maxSide then
        return "the blueprint is " .. Plan.int(bp.w) .. " x " .. Plan.int(bp.h) .. " squares; the most is "
            .. Plan.int(L.maxSide) .. " x " .. Plan.int(L.maxSide)
    end
    if bp.floors > L.maxFloors then
        return "the blueprint has " .. Plan.int(bp.floors) .. " floors; the most is " .. Plan.int(L.maxFloors)
    end
    local low, high = opts.z + opts.dz + bp.box.dz1, opts.z + opts.dz + bp.box.dz2
    if low < L.minZ or high > L.maxZ then return "the floors would end up outside " .. Plan.int(L.minZ) .. " to " .. Plan.int(L.maxZ) end
    return nil
end

function Plan.int(value)
    return string.format("%d", math.floor(tonumber(value) or 0))
end

function Plan.empty(ctx)
    return {
        rows = ctx.bp ~= nil and #ctx.bp.rows or 0, place = 0, same = 0, skip = 0, unsupported = 0, removes = 0,
        cleared = 0, unloaded = 0, notTurned = 0, why = {}, whyOrder = {}, ops = {}, opOrder = {}, samples = {},
        chunks = {}, chunkSeen = {},
    }
end

function Plan.begin(bp, opts, world)
    local ctx = {
        bp = bp, opts = opts, world = world, phase = "map", cursor = 1, squares = {}, index = {}, itemCount = 0,
        order = 0,
    }
    ctx.stats = Plan.empty(ctx)
    ctx.stats.rot = opts.rot
    local why = Plan.limits(bp, opts)
    if why ~= nil then
        ctx.phase = "failed"
        ctx.failure = why
    end
    return ctx
end

function Plan.tally(stats, map, order, key)
    if map[key] == nil then
        map[key] = 0
        order[#order + 1] = key
    end
    map[key] = map[key] + 1
end

function Plan.sample(stats, item, why, other)
    if #stats.samples >= Plan.sampleLimit then return end
    stats.samples[#stats.samples + 1] = {
        x = item.x, y = item.y, z = item.z, why = why, sprite = item.sprite, other = other,
    }
end

function Plan.drop(ctx, item, why, other)
    local stats = ctx.stats
    item.status, item.why = "skip", why
    stats.skip = stats.skip + 1
    Plan.tally(stats, stats.why, stats.whyOrder, why)
    Plan.sample(stats, item, why, other)
    if item.x ~= nil and not item.attached then Plan.attach(ctx, item) end
end

function Plan.bounds(stats, x, y, z)
    if stats.x1 == nil then
        stats.x1, stats.x2, stats.y1, stats.y2, stats.z1, stats.z2 = x, x, y, y, z, z
        return
    end
    if x < stats.x1 then stats.x1 = x end
    if x > stats.x2 then stats.x2 = x end
    if y < stats.y1 then stats.y1 = y end
    if y > stats.y2 then stats.y2 = y end
    if z < stats.z1 then stats.z1 = z end
    if z > stats.z2 then stats.z2 = z end
end

function Plan.classOf(ctx, row)
    local world = ctx.world
    local op = row.op
    if op == "floor" then return { class = "floor" } end
    if op == "light" then return { class = "light" } end
    if op == "stairs" then return { class = "plain", stairs = true } end
    if op == "container" then
        local ctype = string.lower(tostring(row.ctype or ""))
        if Plan.specialContainers[ctype] then return { class = "unsupported", note = "a " .. ctype } end
        return { class = "plain", container = true }
    end
    local info = world.classify(row.sprite)
    if info == nil then return { class = "plain" } end
    return info
end

function Plan.mapRow(ctx, index)
    local bp, opts, stats, world = ctx.bp, ctx.opts, ctx.stats, ctx.world
    local row = bp.rows[index]
    local op = row.op
    local item = { idx = index, op = op, sprite = row.sprite, edge = row.edge, level = row.level }
    if not Plan.supported[op] then
        local label = Plan.unsupportedOps[op] or ("rows of kind " .. tostring(op))
        stats.unsupported = stats.unsupported + 1
        Plan.tally(stats, stats.ops, stats.opOrder, label)
        return
    end
    if row.built == true then
        stats.unsupported = stats.unsupported + 1
        Plan.tally(stats, stats.ops, stats.opOrder, "player built objects")
        return
    end
    if type(row.sprite) ~= "string" or #row.sprite > 120 or string.find(row.sprite, "^[%w_%-%.]+$") == nil then
        stats.unsupported = stats.unsupported + 1
        Plan.tally(stats, stats.ops, stats.opOrder, "rows without a sprite")
        return
    end
    local rx, ry = Plan.turn(row.dx, row.dy, opts.rot)
    local edge = row.edge
    if edge ~= nil and edge ~= "N" and edge ~= "W" and edge ~= "NW" then edge = nil end
    if edge ~= nil then rx, ry, edge = Plan.turnEdge(row.dx, row.dy, edge, opts.rot) end
    item.x, item.y, item.z = opts.x + rx, opts.y + ry, opts.z + opts.dz + row.dz
    item.edge = edge
    Plan.bounds(stats, item.x, item.y, item.z)
    local L = ProjectALife.BuilderLimits
    if item.z < L.minZ or item.z > L.maxZ then
        Plan.drop(ctx, item, "height")
        return
    end
    if not world.known(row.sprite) then
        Plan.drop(ctx, item, "sprite")
        return
    end
    local info = Plan.classOf(ctx, row)
    if info.class == "unsupported" then
        Plan.drop(ctx, item, "unsupported", info.note)
        return
    end
    item.class, item.container, item.north = info.class, info.container, info.north
    if info.stairs and opts.rot ~= 0 then
        Plan.drop(ctx, item, "rotation", "stairs only go the way they were built")
        return
    end
    if edge ~= nil and row.edge ~= nil and edge ~= row.edge and edge ~= "NW" then
        local swapped = world.swap(row.sprite, edge)
        if swapped == nil then
            Plan.drop(ctx, item, "rotation", row.sprite)
            return
        end
        item.sprite = swapped
        if item.class ~= "floor" then
            local again = world.classify(swapped)
            if again ~= nil then
                item.class, item.north = again.class, again.north
            end
        end
    end
    if opts.rot ~= 0 and edge == nil and item.class ~= "floor" and world.facing(row.sprite) ~= nil then
        stats.notTurned = stats.notTurned + 1
    end
    Plan.attach(ctx, item)
end

function Plan.attach(ctx, item)
    item.attached = true
    local key = Plan.key(item.x, item.y, item.z)
    local entry = ctx.index[key]
    if entry == nil then
        entry = { x = item.x, y = item.y, z = item.z, items = {} }
        ctx.index[key] = entry
        ctx.squares[#ctx.squares + 1] = entry
    end
    if item.op == "floor" then
        table.insert(entry.items, 1, item)
    else
        entry.items[#entry.items + 1] = item
    end
    ctx.itemCount = ctx.itemCount + 1
end

function Plan.visible(state, placed, key)
    local list = {}
    for index = 1, #state.objects do
        local desc = state.objects[index]
        if not desc.gone and (placed == nil or not placed[key .. "|" .. tostring(desc.sprite)]) then
            list[#list + 1] = desc
        end
    end
    return list
end

function Plan.judgeFloor(ctx, item, state, objects, opts)
    local world = ctx.world
    local cur = nil
    for index = 1, #objects do
        if objects[index].floor then cur = objects[index] end
    end
    local removes = {}
    for index = 1, #objects do
        local desc = objects[index]
        if desc.kind == "tree" then return "skip", "blocked", removes, desc.sprite end
        if desc.nature and not desc.floor then removes[#removes + 1] = desc end
    end
    if cur == nil then return "place", nil, removes end
    if cur.sprite == item.sprite then return "same", nil, removes end
    if cur.built and not opts.replace then return "skip", "built", removes, cur.sprite end
    if world.natural(cur.sprite) or opts.replace then return "place", nil, removes end
    return "skip", "occupied", removes, cur.sprite
end

function Plan.rivalsFor(item, objects)
    local rivals, natureList = {}, {}
    for index = 1, #objects do
        local desc = objects[index]
        if not desc.floor then
            if desc.nature then
                if item.edge == nil then natureList[#natureList + 1] = desc end
            elseif item.edge ~= nil then
                if desc.edge == item.edge then rivals[#rivals + 1] = desc end
            elseif desc.edge == nil then
                rivals[#rivals + 1] = desc
            end
        end
    end
    return rivals, natureList
end

function Plan.judgeTile(ctx, item, state, objects, opts)
    local rivals, natureList = Plan.rivalsFor(item, objects)
    for index = 1, #rivals do
        local desc = rivals[index]
        if desc.sprite == item.sprite and desc.edge == item.edge then return "same", nil, {} end
    end
    if item.edge == nil then
        for index = 1, #objects do
            if objects[index].kind == "tree" then return "skip", "blocked", {}, objects[index].sprite end
        end
    end
    local removes = {}
    for index = 1, #natureList do removes[#removes + 1] = natureList[index] end
    for index = 1, #rivals do
        local desc = rivals[index]
        if desc.built and not opts.replace then return "skip", "built", {}, desc.sprite end
    end
    if #rivals > 0 and not opts.replace then return "skip", "occupied", {}, rivals[1].sprite end
    for index = 1, #rivals do
        local desc = rivals[index]
        if not desc.removable then return "skip", "blocked", {}, desc.sprite end
        removes[#removes + 1] = desc
    end
    return "place", nil, removes
end

function Plan.judge(ctx, item, state, placed)
    local opts = ctx.opts
    if state == nil then return "skip", "unloaded", {} end
    if not state.exists then return "place", nil, {} end
    if state.safehouse and not opts.replace then return "skip", "safehouse", {} end
    if state.items and not opts.replace then return "skip", "items", {} end
    local key = Plan.key(item.x, item.y, item.z)
    local objects = Plan.visible(state, placed, key)
    if item.op == "floor" then return Plan.judgeFloor(ctx, item, state, objects, opts) end
    return Plan.judgeTile(ctx, item, state, objects, opts)
end

function Plan.chunkOf(stats, x, y)
    local size = Plan.chunkSize
    local cx, cy = math.floor(x / size), math.floor(y / size)
    local key = Plan.key(cx, cy, 0)
    if stats.chunkSeen[key] then return end
    stats.chunkSeen[key] = true
    if #stats.chunks < Plan.chunkLimit then
        stats.chunks[#stats.chunks + 1] = { x1 = cx * size, y1 = cy * size, x2 = cx * size + size - 1, y2 = cy * size + size - 1 }
    end
    stats.chunkCount = (stats.chunkCount or 0) + 1
end

function Plan.judgeSquare(ctx, entry)
    local stats = ctx.stats
    local pending = {}
    for index = 1, #entry.items do
        if entry.items[index].status == nil then pending[#pending + 1] = entry.items[index] end
    end
    if #pending == 0 then return end
    local state = ctx.world.read(entry.x, entry.y, entry.z)
    if state == nil then
        for index = 1, #pending do
            stats.unloaded = stats.unloaded + 1
            Plan.drop(ctx, pending[index], "unloaded")
        end
        Plan.chunkOf(stats, entry.x, entry.y)
        return
    end
    for index = 1, #pending do
        local item = pending[index]
        local status, why, removes, other = Plan.judge(ctx, item, state, nil)
        if status == "place" then
            item.status = "place"
            item.removes = #removes
            stats.place = stats.place + 1
            for r = 1, #removes do
                if removes[r].nature then
                    stats.cleared = stats.cleared + 1
                else
                    stats.removes = stats.removes + 1
                end
            end
        elseif status == "same" then
            item.status = "same"
            stats.same = stats.same + 1
        else
            Plan.drop(ctx, item, why, other)
        end
    end
end

function Plan.step(ctx, budgetMs)
    if ctx.phase == "done" or ctx.phase == "failed" then return true end
    local world = ctx.world
    local deadline = nil
    if budgetMs ~= nil then deadline = world.now() + budgetMs end
    local count = 0
    while ctx.phase ~= "done" do
        if ctx.phase == "map" then
            if ctx.cursor > #ctx.bp.rows then
                ctx.phase = "judge"
                ctx.cursor = 1
            else
                Plan.mapRow(ctx, ctx.cursor)
                ctx.cursor = ctx.cursor + 1
            end
        else
            if ctx.cursor > #ctx.squares then
                ctx.phase = "done"
            else
                Plan.judgeSquare(ctx, ctx.squares[ctx.cursor])
                ctx.cursor = ctx.cursor + 1
            end
        end
        count = count + 1
        if deadline ~= nil and count % Plan.checkEvery == 0 and world.now() >= deadline and ctx.phase ~= "done" then
            return false
        end
    end
    Plan.finish(ctx)
    return true
end

function Plan.progress(ctx)
    local total = #ctx.bp.rows + math.max(1, #ctx.squares)
    if ctx.phase == "map" then return ctx.cursor / total end
    if ctx.phase == "judge" then return (#ctx.bp.rows + ctx.cursor) / total end
    return 1
end

function Plan.finish(ctx)
    local stats = ctx.stats
    stats.squares = #ctx.squares
    stats.ok = stats.unloaded == 0 and stats.place > 0
    stats.canPlace = stats.ok
    if stats.unloaded > 0 then
        stats.blocker = "unloaded"
    elseif stats.place == 0 then
        stats.blocker = "nothing"
    end
    table.sort(stats.whyOrder, function(left, right)
        if stats.why[left] ~= stats.why[right] then return stats.why[left] > stats.why[right] end
        return left < right
    end)
    table.sort(stats.opOrder, function(left, right)
        if stats.ops[left] ~= stats.ops[right] then return stats.ops[left] > stats.ops[right] end
        return left < right
    end)
    ctx.phase = "done"
end

function Plan.run(bp, opts, world)
    local ctx = Plan.begin(bp, opts, world)
    Plan.step(ctx, nil)
    return ctx
end

function Plan.summary(ctx)
    local stats = ctx.stats
    local out = {
        failure = ctx.failure, rows = stats.rows, place = stats.place, same = stats.same, skip = stats.skip,
        unsupported = stats.unsupported, removes = stats.removes, cleared = stats.cleared, unloaded = stats.unloaded,
        notTurned = stats.notTurned, rot = stats.rot, squares = stats.squares or 0, canPlace = stats.canPlace == true,
        blocker = stats.blocker, x1 = stats.x1, y1 = stats.y1, x2 = stats.x2, y2 = stats.y2, z1 = stats.z1, z2 = stats.z2,
        chunkCount = stats.chunkCount or 0,
    }
    if ctx.failure ~= nil then
        out.canPlace = false
        out.blocker = "limits"
    end
    out.why, out.ops, out.samples, out.chunks = {}, {}, {}, {}
    for index = 1, #stats.whyOrder do
        out.why[index] = { why = stats.whyOrder[index], count = stats.why[stats.whyOrder[index]] }
    end
    for index = 1, #stats.opOrder do
        out.ops[index] = { op = stats.opOrder[index], count = stats.ops[stats.opOrder[index]] }
    end
    for index = 1, #stats.samples do out.samples[index] = stats.samples[index] end
    for index = 1, #stats.chunks do out.chunks[index] = stats.chunks[index] end
    return out
end

function Plan.beginApply(ctx)
    return {
        ctx = ctx, cursor = 1, placed = {}, journal = {}, done = 0, total = ctx.stats.place, added = 0,
        replaced = 0, removed = 0, cleared = 0, same = 0, skipped = 0, failed = 0, lost = 0, errors = {},
        finished = false, items = 0,
    }
end

function Plan.fail(job, item, why)
    job.failed = job.failed + 1
    if #job.errors < 10 then
        job.errors[#job.errors + 1] = Plan.int(item.x) .. "," .. Plan.int(item.y) .. "," .. Plan.int(item.z) .. " "
            .. tostring(item.sprite) .. ": " .. tostring(why)
    end
end

function Plan.applyItem(job, item, state)
    local ctx = job.ctx
    local world = ctx.world
    local key = Plan.key(item.x, item.y, item.z)
    local status, why, removes = Plan.judge(ctx, item, state, job.placed)
    if status == "same" then
        job.same = job.same + 1
        return
    end
    if status ~= "place" then
        job.skipped = job.skipped + 1
        return
    end
    for index = 1, #removes do
        local desc = removes[index]
        local entry, err = world.remove(state, item, desc)
        if entry == nil then
            Plan.fail(job, item, err or "could not remove the old object")
            return
        end
        job.journal[#job.journal + 1] = entry
        if desc.nature then
            job.cleared = job.cleared + 1
        else
            job.removed = job.removed + 1
        end
    end
    local entry, err
    if item.op == "floor" then
        entry, err = world.placeFloor(state, item)
    else
        entry, err = world.addObject(state, item)
    end
    if entry == nil then
        Plan.fail(job, item, err or "could not place it")
        return
    end
    job.journal[#job.journal + 1] = entry
    job.placed[key .. "|" .. tostring(item.sprite)] = true
    job.added = job.added + 1
end

function Plan.stepApply(job, budgetMs)
    if job.finished then return true end
    local ctx = job.ctx
    local world = ctx.world
    local deadline = nil
    if budgetMs ~= nil then deadline = world.now() + budgetMs end
    while job.cursor <= #ctx.squares do
        local entry = ctx.squares[job.cursor]
        local wanted = false
        for index = 1, #entry.items do
            if entry.items[index].status == "place" then wanted = true end
        end
        if wanted then
            local state = world.read(entry.x, entry.y, entry.z)
            for index = 1, #entry.items do
                local item = entry.items[index]
                if item.status == "place" then
                    job.done = job.done + 1
                    if state == nil then
                        job.lost = job.lost + 1
                    else
                        local ok, err = pcall(Plan.applyItem, job, item, state)
                        if not ok then Plan.fail(job, item, err) end
                    end
                end
            end
        end
        job.cursor = job.cursor + 1
        if deadline ~= nil and world.now() >= deadline and job.cursor <= #ctx.squares then return false end
    end
    return Plan.closeApply(job)
end

function Plan.closeApply(job)
    job.finished = true
    return true
end

function Plan.applyProgress(job)
    local total = math.max(1, #job.ctx.squares)
    return math.min(1, (job.cursor - 1) / total)
end

function Plan.undoParts(entry)
    local parts = Plan.split(entry, "|")
    local x, y, z = tonumber(parts[2]), tonumber(parts[3]), tonumber(parts[4])
    if x == nil or y == nil or z == nil or parts[1] == nil then return nil end
    return { kind = parts[1], x = x, y = y, z = z, sprite = parts[5], extra = parts[6], edge = parts[7] }
end

function Plan.beginUndo(world, entries)
    return { world = world, entries = entries, cursor = #entries, undone = 0, missing = 0, failed = 0, pending = {},
        errors = {}, finished = false, total = #entries, bad = 0 }
end

function Plan.undoOne(job, entry)
    local world = job.world
    local part = Plan.undoParts(entry)
    if part == nil then
        job.bad = job.bad + 1
        return
    end
    local state = world.read(part.x, part.y, part.z)
    if state == nil then
        job.pending[#job.pending + 1] = entry
        return
    end
    local result, err = world.undo(state, part)
    if result == "done" then
        job.undone = job.undone + 1
    elseif result == "missing" then
        job.missing = job.missing + 1
    else
        job.failed = job.failed + 1
        if #job.errors < 10 then job.errors[#job.errors + 1] = tostring(entry) .. ": " .. tostring(err) end
    end
end

function Plan.stepUndo(job, budgetMs)
    if job.finished then return true end
    local world = job.world
    local deadline = nil
    if budgetMs ~= nil then deadline = world.now() + budgetMs end
    local count = 0
    while job.cursor >= 1 do
        local ok, err = pcall(Plan.undoOne, job, job.entries[job.cursor])
        if not ok then
            job.failed = job.failed + 1
            if #job.errors < 10 then job.errors[#job.errors + 1] = tostring(err) end
        end
        job.cursor = job.cursor - 1
        count = count + 1
        if deadline ~= nil and count % Plan.checkEvery == 0 and world.now() >= deadline and job.cursor >= 1 then
            return false
        end
    end
    job.finished = true
    return true
end

function Plan.undoProgress(job)
    if job.total <= 0 then return 1 end
    return (job.total - job.cursor) / job.total
end

return Plan
