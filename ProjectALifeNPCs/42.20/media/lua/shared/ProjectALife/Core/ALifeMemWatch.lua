require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeDiagGate"
ProjectALife = ProjectALife or {}

if ProjectALife.MemWatch ~= nil then return ProjectALife.MemWatch end

local Watch = {
    rows = {},
    names = {},
    cursor = 0,
    passes = 0,
    visits = 0,
    every = 480,
    entryBudget = 2000,
    tableCap = 5000,
    bytesPerEntry = 56,
    growMin = 25,
    topRows = 6,
    growRows = 6,
    metrics = { calls = 0, tables = 0, capped = 0, spentEntries = 0 },
}
ProjectALife.MemWatch = Watch

function Watch.rowOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("perferr_memwatch") == true
end

function Watch.enabled()
    return Watch.rowOn() and (ProjectALife.DiagGate == nil or ProjectALife.DiagGate.on() == true)
end

function Watch.truthOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf14_memwatch_truth") == true
end

Watch.resume = 0

function Watch.count(tbl)
    local cap, n = Watch.tableCap, 0
    Watch.hitCap = false
    for _ in pairs(tbl) do
        n = n + 1
        if n >= cap then Watch.metrics.capped = Watch.metrics.capped + 1 Watch.hitCap = true break end
    end
    return n
end

function Watch.refreshNames()
    local names = {}
    for name, value in pairs(ProjectALife) do
        if type(name) == "string" and type(value) == "table" and value ~= Watch then names[#names + 1] = name end
    end
    table.sort(names)
    Watch.names, Watch.cursor = names, 0
end

function Watch.visit(name, module, skip, room)
    local rows, spent, seen = Watch.rows, 0, 0
    skip = skip or 0
    for field, value in pairs(module) do
        if type(field) == "string" and type(value) == "table" then seen = seen + 1 end
        if type(field) == "string" and type(value) == "table" and seen > skip then
            if room ~= nil and spent >= room then return spent, seen - 1 end
            local key = name .. "." .. field
            local n = Watch.count(value)
            local hit = Watch.truth == true and Watch.hitCap == true
            spent = spent + n + 1
            local row = rows[key]
            if row == nil then
                row = { first = n, n = n, peak = n, pass = Watch.passes, capped = hit }
                rows[key] = row
                Watch.metrics.tables = Watch.metrics.tables + 1
                if Watch.orderRows == rows then Watch.track(key, row) end
            else
                row.n = n
                row.capped = hit
                if n > row.peak then row.peak = n end
            end
        end
    end
    Watch.visits = Watch.visits + 1
    return spent
end

function Watch.step()
    if #Watch.names == 0 or Watch.cursor >= #Watch.names then
        if #Watch.names > 0 then Watch.passes = Watch.passes + 1 end
        Watch.refreshNames()
        return 0
    end
    local spent = 0
    while Watch.cursor < #Watch.names and spent < Watch.entryBudget do
        Watch.cursor = Watch.cursor + 1
        local name = Watch.names[Watch.cursor]
        local module = ProjectALife[name]
        local skip = Watch.resume or 0
        Watch.resume = 0
        if type(module) == "table" then
            local ok, used, stop
            if Watch.truth == true then
                ok, used, stop = pcall(Watch.visit, name, module, skip, Watch.entryBudget - spent)
            else
                ok, used = pcall(Watch.visit, name, module)
            end
            if ok then spent = spent + used else spent = spent + 1 end
            if ok and stop ~= nil then Watch.cursor, Watch.resume = Watch.cursor - 1, stop end
        end
    end
    Watch.metrics.spentEntries = Watch.metrics.spentEntries + spent
    return spent
end

function Watch.tick()
    if not Watch.enabled() then return end
    if Watch.live ~= nil and Watch.rankHold() then return end
    if Watch.dumpJob ~= nil and Watch.dumpHold() then return end
    Watch.truth = Watch.truthOn()
    Watch.metrics.calls = Watch.metrics.calls + 1
    Watch.step()
end

function Watch.passAll()
    Watch.refreshNames()
    local saved = Watch.entryBudget
    Watch.entryBudget = math.huge
    Watch.step()
    Watch.entryBudget = saved
    Watch.passes = Watch.passes + 1
    return Watch.metrics.tables
end

function Watch.ranked(by, limit)
    if Watch.topkOn() then return Watch.topk(by, limit) end
    local list = {}
    for key, row in pairs(Watch.rows) do
        local value = by == "grow" and (row.n - row.first) or row.n
        if by ~= "grow" or value >= Watch.growMin then list[#list + 1] = { key = key, value = value, row = row } end
    end
    table.sort(list, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.key < b.key
    end)
    local out = {}
    for index = 1, math.min(limit, #list) do out[index] = list[index] end
    return out
end

Watch.order, Watch.orderRows, Watch.live = {}, Watch.rows, nil
Watch.holdCap = 8

function Watch.topkOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf22_memwatch_topk") == true
end

function Watch.track(key, row)
    if not Watch.topkOn() then
        Watch.orderRows = nil
        return
    end
    local order = Watch.order
    order[#order + 1] = key
    row.oi = #order
end

function Watch.orderSync()
    if Watch.orderRows == Watch.rows then return Watch.order end
    local order = {}
    for key, row in pairs(Watch.rows) do
        order[#order + 1] = key
        row.oi = #order
    end
    Watch.order, Watch.orderRows = order, Watch.rows
    return order
end

function Watch.rankJob(by, limit)
    return { by = by, limit = math.floor(tonumber(limit) or 0), i = 0, c = 0, keys = {}, vals = {}, refs = {}, holds = 0 }
end

function Watch.rankPut(job, key, value, row)
    local c, keys, vals, refs = job.c, job.keys, job.vals, job.refs
    if job.limit < 1 then return end
    if c >= job.limit then
        local lv = vals[c]
        if value < lv or (value == lv and key > keys[c]) then return end
        c = c - 1
    end
    local at = c + 1
    while at > 1 do
        local pv = vals[at - 1]
        if value > pv or (value == pv and key < keys[at - 1]) then
            keys[at], vals[at], refs[at] = keys[at - 1], pv, refs[at - 1]
            at = at - 1
        else
            break
        end
    end
    keys[at], vals[at], refs[at] = key, value, row
    job.c = c + 1
end

function Watch.rankOne(job, key, row)
    if job.by == "grow" then
        local value = row.n - row.first
        if value >= Watch.growMin then Watch.rankPut(job, key, value, row) end
    else
        Watch.rankPut(job, key, row.n, row)
    end
end

function Watch.rankOut(job)
    local out = {}
    for index = 1, job.c do out[index] = { key = job.keys[index], value = job.vals[index], row = job.refs[index] } end
    return out
end

function Watch.topk(by, limit)
    local job = Watch.rankJob(by, limit)
    if job.limit < 1 then return {} end
    for key, row in pairs(Watch.rows) do Watch.rankOne(job, key, row) end
    return Watch.rankOut(job)
end

function Watch.rankNew(by, limit)
    local job = Watch.rankJob(by, limit)
    job.order, job.rows = Watch.orderSync(), Watch.rows
    Watch.live = job
    return job
end

function Watch.rankRun(job, count)
    if job.rows ~= Watch.rows or job.order ~= Watch.order then
        job.stale = true
        return false
    end
    local order, rows = job.order, job.rows
    local stop = job.i + count
    if stop > #order then stop = #order end
    if job.limit >= 1 then
        for index = job.i + 1, stop do
            local key = order[index]
            local row = rows[key]
            if row ~= nil and row.oi == index then Watch.rankOne(job, key, row) end
        end
    end
    job.i = stop
    return stop >= #order
end

function Watch.rankHold()
    local job = Watch.live
    job.holds = job.holds + 1
    if job.holds <= Watch.holdCap then return true end
    job.stale = true
    Watch.live = nil
    return false
end

Watch.dumpSlice = { entries = 1000, rows = 400 }

function Watch.dumpHold()
    local job = Watch.dumpJob
    job.holds = (job.holds or 0) + 1
    if job.holds <= Watch.holdCap then return true end
    job.stale = true
    Watch.dumpJob = nil
    return false
end

function Watch.dumpClaim(job)
    local held = Watch.dumpJob
    if held ~= nil and held ~= job then held.stale = true end
    Watch.dumpJob = job
end

function Watch.dumpPass(job)
    if job.passing == nil then
        job.passing = true
        Watch.dumpClaim(job)
        Watch.refreshNames()
    elseif job.stale == true or Watch.dumpJob ~= job then
        Watch.passAll()
        return false
    end
    local saved = Watch.entryBudget
    Watch.entryBudget = Watch.dumpSlice.entries
    local ok = pcall(Watch.step)
    Watch.entryBudget = saved
    if ok and Watch.cursor < #Watch.names then return true end
    Watch.passes = Watch.passes + 1
    return false
end

function Watch.dumpLine(job, marker)
    local line = job.line
    if line == nil then
        if not Watch.topkOn() or Watch.orderRows ~= Watch.rows then
            if Watch.dumpJob == job then Watch.dumpJob = nil end
            return false, Watch.line(marker)
        end
        line = { order = Watch.order, rows = Watch.rows, i = 0, entries = 0, tables = 0,
            size = Watch.rankJob("size", Watch.topRows), grow = Watch.rankJob("grow", Watch.growRows) }
        job.line = line
        Watch.dumpClaim(job)
        return true
    end
    if job.stale == true or Watch.dumpJob ~= job or line.rows ~= Watch.rows or line.order ~= Watch.order then
        if Watch.dumpJob == job then Watch.dumpJob = nil end
        return false, Watch.line(marker)
    end
    local order, rows = line.order, line.rows
    local stop = math.min(#order, line.i + Watch.dumpSlice.rows)
    for index = line.i + 1, stop do
        local key = order[index]
        local row = rows[key]
        if row ~= nil and row.oi == index then
            line.entries = line.entries + row.n
            line.tables = line.tables + 1
            Watch.rankOne(line.size, key, row)
            Watch.rankOne(line.grow, key, row)
        end
    end
    line.i = stop
    if stop < #order then return true end
    Watch.dumpJob = nil
    return false, Watch.lineFrom(marker, line.entries, line.tables, Watch.rankOut(line.size), Watch.rankOut(line.grow))
end

function Watch.lineFrom(marker, entries, tables, top, grow)
    local parts, gparts = {}, {}
    for index = 1, #top do
        local row, mark = top[index], ""
        if row.row.capped == true then mark = "+" end
        parts[#parts + 1] = row.key .. ":" .. row.value .. mark
    end
    for index = 1, #grow do
        gparts[#gparts + 1] = grow[index].key .. ":+" .. grow[index].value .. "(" .. grow[index].row.first .. ">" .. grow[index].row.n .. ")"
    end
    local heap = Watch.heapMb()
    return (marker or "[ALIFE-BB]") .. " memwatch tables=" .. tables .. " entries=" .. entries
        .. " estMb=" .. string.format("%.1f", entries * Watch.bytesPerEntry / 1048576)
        .. " passes=" .. Watch.passes .. " capped=" .. Watch.metrics.capped
        .. " jvmHeapMb=" .. (heap ~= nil and string.format("%.0f", heap) or "na")
        .. " top=" .. table.concat(parts, ",") .. " grow=" .. table.concat(gparts, ",")
end

function Watch.heapMb()
    if type(collectgarbage) ~= "function" then return nil end
    local ok, kb = pcall(collectgarbage, "count")
    if not ok or type(kb) ~= "number" then return nil end
    return kb / 1024
end

function Watch.line(marker)
    local entries, tables = 0, 0
    for _, row in pairs(Watch.rows) do
        entries = entries + row.n
        tables = tables + 1
    end
    local top, parts = Watch.ranked("size", Watch.topRows), {}
    for index = 1, #top do
        parts[#parts + 1] = top[index].key .. ":" .. top[index].value .. (top[index].row.capped == true and "+" or "")
    end
    local grow, gparts = Watch.ranked("grow", Watch.growRows), {}
    for index = 1, #grow do
        gparts[#gparts + 1] = grow[index].key .. ":+" .. grow[index].value .. "(" .. grow[index].row.first .. ">" .. grow[index].row.n .. ")"
    end
    local heap = Watch.heapMb()
    return (marker or "[ALIFE-BB]") .. " memwatch tables=" .. tables .. " entries=" .. entries
        .. " estMb=" .. string.format("%.1f", entries * Watch.bytesPerEntry / 1048576)
        .. " passes=" .. Watch.passes .. " capped=" .. Watch.metrics.capped
        .. " jvmHeapMb=" .. (heap ~= nil and string.format("%.0f", heap) or "na")
        .. " top=" .. table.concat(parts, ",") .. " grow=" .. table.concat(gparts, ",")
end

ProjectALife.Handlers.add("OnTick", "ALifeMemWatch", Watch.tick, { every = Watch.every })

return Watch
