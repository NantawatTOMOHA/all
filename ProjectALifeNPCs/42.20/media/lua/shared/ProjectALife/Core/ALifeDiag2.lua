require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeDiagGate"
ProjectALife = ProjectALife or {}

if ProjectALife.Diag2 ~= nil then return ProjectALife.Diag2 end

local Diag2 = {
    settings = {
        every = 30,
        sampleMs = 1000,
        slowMs = 5000,
        trackMs = 30000,
        size = 60,
        bucketMs = 5000,
        buckets = 12,
        warmup = 10,
        topRows = 10,
        worstRows = 3,
        maxRows = 96,
        gcDropKb = 8192,
        leakMbMin = 5,
        heavyMsS = 100,
        heavyOverruns = 5,
        lowFps = 20,
        windowKeepMs = 65000,
        worstKeepMs = 125000,
        windowCap = 8,
        windowMaxRows = 80,
    },
    side = nil,
    n = 0,
    startMs = nil,
    lastMs = nil,
    lastSlowMs = nil,
    lastTrackMs = nil,
    selfMs = 0,
    selfN = 0,
    cpu = { rows = {}, names = {}, total = nil, overrun = nil, ticks = 0, overruns = 0, maxTickMs = 0, lastTickMs = 0,
        bucketAt = nil, hitchSeen = 0, worstSaved = nil, worstAt = nil, wins = {}, lastWin = nil },
    frame = { fps = nil, minEver = nil, cpuTime = nil, gpuTime = nil, cpuWait = nil, gpuWait = nil },
    ram = { heap = nil, alloc = nil, gc = nil, prevKb = nil, kb = nil, peakKb = 0, gcTotal = 0, tracked = nil },
    load = {},
    cache = { n = -1, snap = nil },
}
ProjectALife.Diag2 = Diag2

function Diag2.on(row)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(row) == true
end

function Diag2.nowMs()
    local probe = ProjectALife.Profiler
    if probe ~= nil and type(probe.nowMs) == "function" then return probe.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Diag2.sideOf()
    if Diag2.side ~= nil then return Diag2.side end
    local probe = ProjectALife.Profiler
    if probe ~= nil and type(probe.side) == "function" then Diag2.side = probe.side() end
    return Diag2.side or "sp"
end

function Diag2.newRing(size)
    return { at = 0, fill = 0, sum = 0, size = size or Diag2.settings.size }
end

function Diag2.put(ring, value)
    local size = ring.size
    local at = ring.at % size + 1
    local old = ring[at]
    if old ~= nil then ring.sum = ring.sum - old end
    ring[at] = value
    ring.sum = ring.sum + value
    if ring.sum < 0 then ring.sum = 0 end
    ring.at = at
    if ring.fill < size then ring.fill = ring.fill + 1 end
end

function Diag2.avg(ring)
    if ring == nil or ring.fill == 0 then return nil end
    return ring.sum / ring.fill
end

function Diag2.peak(ring)
    if ring == nil or ring.fill == 0 then return nil end
    local best = ring[1]
    for index = 2, ring.fill do
        local value = ring[index]
        if value > best then best = value end
    end
    return best
end

function Diag2.oldest(ring)
    if ring.fill < ring.size then return ring[1] end
    return ring[ring.at % ring.size + 1]
end

function Diag2.number(fn)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn)
    if ok and type(value) == "number" and value == value then return value end
    return nil
end

function Diag2.count(tbl, limit)
    if type(tbl) ~= "table" then return nil end
    local n = 0
    for _ in pairs(tbl) do
        n = n + 1
        if limit ~= nil and n >= limit then break end
    end
    return n
end

function Diag2.clean(name)
    return (string.gsub(tostring(name), "[%s,=;:|]", "/"))
end

function Diag2.item(value, missing)
    if value == nil then return missing or "na" end
    return tostring(value)
end

function Diag2.fmt(value, digits)
    if type(value) ~= "number" then return "na" end
    return string.format("%." .. tostring(digits or 1) .. "f", value)
end

function Diag2.sampleCpu(now)
    local cpu = Diag2.cpu
    local settings = Diag2.settings
    local runtime = ProjectALife.Runtime
    local metrics = runtime ~= nil and type(runtime.metrics) == "table" and runtime.metrics or nil
    if cpu.total == nil then
        cpu.total, cpu.overrun = Diag2.newRing(settings.buckets), Diag2.newRing(settings.buckets)
    end
    if metrics ~= nil then
        cpu.ticks, cpu.overruns = metrics.ticks or 0, metrics.overruns or 0
        cpu.maxTickMs, cpu.lastTickMs = metrics.maximumTickMs or 0, metrics.lastTickMs or 0
        local hitches = metrics.hitchCount or 0
        if hitches ~= cpu.hitchSeen then
            cpu.hitchSeen = hitches
            if hitches > 0 then Diag2.saveWorst(now, metrics.hitches) end
        end
    end
    if cpu.bucketAt ~= nil and now - cpu.bucketAt < settings.bucketMs then return end
    local subs = metrics ~= nil and type(metrics.subsystems) == "table" and metrics.subsystems or nil
    Diag2.rotateCpu(now, subs)
end

function Diag2.rotateCpu(now, subs)
    local cpu = Diag2.cpu
    local size = Diag2.settings.buckets
    local maxRows = Diag2.settings.maxRows
    local first = cpu.bucketAt == nil
    local scale = first and 0 or 1000 / (now - cpu.bucketAt)
    cpu.bucketAt = now
    local rows, names = cpu.rows, cpu.names
    local total = 0
    if subs ~= nil then
        for name, timing in pairs(subs) do
            local sum = timing.totalMs or 0
            local row = rows[name]
            if row ~= nil then
                local rate = (sum - row.prev) * scale
                row.prev = sum
                if rate < 0 then rate = 0 end
                total = total + rate
                local at = row.at + 1
                if at > size then at = 1 end
                local old = row[at]
                if old ~= nil then row.sum = row.sum - old end
                row[at] = rate
                row.sum = row.sum + rate
                row.at = at
                if row.fill < size then row.fill = row.fill + 1 end
            elseif #names < maxRows then
                row = Diag2.newRing(size)
                row.prev = sum
                rows[name] = row
                names[#names + 1] = name
            end
        end
    end
    if first then return end
    Diag2.put(cpu.total, total)
    Diag2.put(cpu.overrun, cpu.overruns)
end

function Diag2.saveWorst(now, hitches)
    if type(hitches) ~= "table" then return end
    local list = {}
    for name, row in pairs(hitches) do Diag2.pushTop(list, Diag2.settings.worstRows, name, row.maximumMs or 0) end
    if #list == 0 then return end
    for index = 1, #list do
        local row = hitches[list[index].key]
        list[index].over16, list[index].over33, list[index].over50, list[index].over100 = row[1] or 0, row[2] or 0, row[3] or 0, row[4] or 0
    end
    Diag2.cpu.worstSaved, Diag2.cpu.worstAt = list, now
end

function Diag2.pullProfiler(now)
    local cpu = Diag2.cpu
    local probe = ProjectALife.Profiler
    local last = probe ~= nil and probe.last or nil
    if type(last) ~= "table" or last.atMs == cpu.lastWin or type(last.handlers) ~= "table" then return end
    cpu.lastWin = last.atMs
    local settings = Diag2.settings
    local win = { atMs = now, s = tonumber(last.windowS) or 1, hnd = {}, ui = {}, hndTotal = 0, uiTotal = 0 }
    for index = 1, math.min(#last.handlers, settings.windowMaxRows) do
        local row = last.handlers[index]
        local rate = tonumber(row.perSec) or 0
        win.hnd[#win.hnd + 1] = { name = row.name, rate = rate, max = tonumber(row.max) or 0 }
        win.hndTotal = win.hndTotal + rate
    end
    for index = 1, math.min(type(last.ui) == "table" and #last.ui or 0, settings.windowMaxRows) do
        local row = last.ui[index]
        local rate = tonumber(row.perSec) or 0
        win.ui[#win.ui + 1] = { name = row.name, rate = rate, max = tonumber(row.max) or 0 }
        win.uiTotal = win.uiTotal + rate
    end
    if type(last.gapP95) == "number" then win.gapP95, win.gapMax, win.fps = last.gapP95, tonumber(last.gapMax), tonumber(last.fps) end
    cpu.wins[#cpu.wins + 1] = win
    while #cpu.wins > settings.windowCap do table.remove(cpu.wins, 1) end
end

function Diag2.liveWindows(now)
    local out = {}
    local wins = Diag2.cpu.wins
    for index = 1, #wins do
        if now - wins[index].atMs <= Diag2.settings.windowKeepMs then out[#out + 1] = wins[index] end
    end
    return out
end

function Diag2.sampleFrame()
    local frame = Diag2.frame
    if frame.fps == nil then frame.fps = Diag2.newRing() end
    local fps = Diag2.number(getAverageFPS)
    if fps ~= nil and fps > 0 then
        Diag2.put(frame.fps, fps)
        if frame.minEver == nil or fps < frame.minEver then frame.minEver = fps end
    end
    frame.cpuTime = Diag2.number(getCPUTime)
    frame.gpuTime = Diag2.number(getGPUTime)
    frame.cpuWait = Diag2.number(getCPUWait)
    frame.gpuWait = Diag2.number(getGPUWait)
end

function Diag2.heapKb()
    local guard = ProjectALife.RamGuard
    if guard ~= nil and type(guard.heapKb) == "function" then return guard.heapKb() end
    if type(collectgarbage) ~= "function" then return nil end
    local ok, kb = pcall(collectgarbage, "count")
    if ok and type(kb) == "number" then return kb end
    return nil
end

function Diag2.sampleRam(now)
    local ram = Diag2.ram
    if ram.heap == nil then ram.heap, ram.alloc, ram.gc = Diag2.newRing(), Diag2.newRing(), Diag2.newRing() end
    local guard = ProjectALife.RamGuard
    if guard ~= nil and type(guard.floorTick) == "function" and not guard.on("ram_counter") then guard.floorTick(now) end
    local kb = Diag2.heapKb()
    if kb == nil then return end
    local prev = ram.prevKb
    ram.prevKb, ram.kb = kb, kb
    if kb > ram.peakKb then ram.peakKb = kb end
    Diag2.put(ram.heap, kb)
    local climb, drop = 0, 0
    if prev ~= nil then
        if kb > prev then climb = kb - prev end
        if prev - kb >= Diag2.settings.gcDropKb then drop = 1 end
    end
    ram.gcTotal = ram.gcTotal + drop
    Diag2.put(ram.alloc, climb)
    Diag2.put(ram.gc, drop)
end

function Diag2.pushTop(list, limit, key, value)
    local count = #list
    if count >= limit then
        local last = list[count]
        if value < last.value or (value == last.value and key > last.key) then return end
        count = count - 1
        list[count + 1] = nil
    end
    local at = count + 1
    list[at] = { key = key, value = value }
    while at > 1 do
        local above = list[at - 1]
        if value > above.value or (value == above.value and key < above.key) then
            list[at - 1], list[at] = list[at], above
            at = at - 1
        else
            break
        end
    end
end

function Diag2.sampleTracked(now)
    local ram = Diag2.ram
    local watch = ProjectALife.MemWatch
    if watch == nil or type(watch.enabled) ~= "function" or watch.enabled() ~= true or type(watch.ranked) ~= "function" then
        ram.tracked = nil
        return
    end
    local entries, tables = 0, 0
    local list, limit = {}, Diag2.settings.topRows
    for key, row in pairs(watch.rows) do
        local n = tonumber(row.n) or 0
        entries = entries + n
        tables = tables + 1
        Diag2.pushTop(list, limit, key, n)
    end
    local per = tonumber(watch.bytesPerEntry) or 56
    for index = 1, #list do list[index].n = list[index].value end
    ram.tracked = { tables = tables, entries = entries, estMb = entries * per / 1048576, perEntry = per, top = list }
    if tables > 0 then Diag2.lastTrackMs = now end
end

function Diag2.windowCount()
    local count = 0
    local console = ProjectALife.AdminConsole
    if console ~= nil and type(console.windows) == "table" then count = count + Diag2.count(console.windows) end
    if type(ALifeDebugSpawnerWindow) == "table" and ALifeDebugSpawnerWindow.instance ~= nil then count = count + 1 end
    if type(ALifeStatusWindow) == "table" and ALifeStatusWindow.instance ~= nil then count = count + 1 end
    local talk = ProjectALife.UI2Talk
    if talk ~= nil and talk.active ~= nil then count = count + 1 end
    local quick = ProjectALife.UI2QuickSpawn
    if quick ~= nil and quick.window ~= nil then count = count + 1 end
    return count
end

function Diag2.sampleLoad(now)
    local load = Diag2.load
    local fence = ProjectALife.AIFence
    load.bodies = fence ~= nil and Diag2.count(fence.owned) or nil
    local ledger = ProjectALife.SquadLedger
    load.squads, load.offline, load.carsPromoted = nil, nil, nil
    if ledger ~= nil and type(ledger.eachLive) == "function" then
        local total, offline, promoted = 0, 0, 0
        local vt = ProjectALife.VirtualTraffic
        local tag = vt ~= nil and type(vt.settings) == "table" and vt.settings.tag or nil
        ledger.eachLive(function(squad)
            total = total + 1
            if squad.state == "offline" then offline = offline + 1 end
            if tag ~= nil and type(squad.cs) == "table" and squad.cs.tag == tag then promoted = promoted + 1 end
        end)
        load.squads, load.offline, load.carsPromoted = total, offline, promoted
    end
    local cell = type(getCell) == "function" and getCell() or nil
    load.zed, load.veh = nil, nil
    if cell ~= nil then
        local zeds = type(cell.getZombieList) == "function" and cell:getZombieList() or nil
        local cars = type(cell.getVehicles) == "function" and cell:getVehicles() or nil
        if zeds ~= nil and type(zeds.size) == "function" then load.zed = zeds:size() end
        if cars ~= nil and type(cars.size) == "function" then load.veh = cars:size() end
    end
    load.carsVirtual = nil
    local vt = ProjectALife.VirtualTraffic
    if vt ~= nil and type(vt.store) == "function" then
        local store = vt.store()
        if store ~= nil then load.carsVirtual = Diag2.count(store.cars) end
    end
    local budget = ProjectALife.SoundBudget
    load.emitters = nil
    if budget ~= nil and type(budget.live) == "function" and type(budget.nowMs) == "function" then load.emitters = budget.live(budget.nowMs()) end
    load.windows = Diag2.windowCount()
    local trees = ProjectALife.DialogueTrees
    local registry = ProjectALife.TreeRegistry
    local scenes = nil
    if trees ~= nil and type(trees.order) == "table" then scenes = #trees.order end
    if registry ~= nil and type(registry.trees) == "table" then scenes = (scenes or 0) + #registry.trees end
    load.scenes = scenes
end

function Diag2.guarded(label, fn, a, b)
    local ok, err = pcall(fn, a, b)
    if not ok then
        Diag2.failures = (Diag2.failures or 0) + 1
        Diag2.lastError = label .. ":" .. string.sub(tostring(err), 1, 120)
    end
end

function Diag2.sample(now)
    if Diag2.startMs == nil then Diag2.startMs = now end
    Diag2.lastMs = now
    Diag2.n = Diag2.n + 1
    if Diag2.on("diag2_cpu") then
        Diag2.guarded("cpu", Diag2.sampleCpu, now)
        Diag2.guarded("profiler", Diag2.pullProfiler, now)
    end
    if Diag2.on("diag2_frame") then Diag2.guarded("frame", Diag2.sampleFrame) end
    if Diag2.on("diag2_ram") then Diag2.guarded("ram", Diag2.sampleRam, now) end
    if Diag2.lastSlowMs == nil or now - Diag2.lastSlowMs >= Diag2.settings.slowMs then
        Diag2.lastSlowMs = now
        if Diag2.on("diag2_load") then Diag2.guarded("load", Diag2.sampleLoad, now) end
    end
    if Diag2.on("diag2_ram") and (Diag2.lastTrackMs == nil or now - Diag2.lastTrackMs >= Diag2.settings.trackMs) then
        Diag2.guarded("tracked", Diag2.sampleTracked, now)
    end
end

function Diag2.tick()
    if not (ProjectALife.DiagGate == nil or ProjectALife.DiagGate.on() == true) then return end
    local now = Diag2.nowMs()
    local last = Diag2.lastMs
    if last ~= nil and now >= last and now - last < Diag2.settings.sampleMs then return end
    Diag2.sample(now)
    local spent = Diag2.nowMs() - now
    if spent > 0 then Diag2.selfMs = Diag2.selfMs + spent end
    Diag2.selfN = Diag2.selfN + 1
end

function Diag2.rankedCpu(now)
    local cpu = Diag2.cpu
    local wins = Diag2.liveWindows(now)
    local out = { src = "sub", total = 0, rows = {} }
    local subTotal = Diag2.avg(cpu.total)
    out.sub = subTotal
    local limit = Diag2.settings.topRows
    local top = {}
    if #wins > 0 then
        local weight, sums, peaks, total, uiTotal = 0, {}, {}, 0, 0
        for index = 1, #wins do
            local win = wins[index]
            weight = weight + win.s
            for at = 1, #win.hnd do
                local row = win.hnd[at]
                sums[row.name] = (sums[row.name] or 0) + row.rate * win.s
                if row.rate > (peaks[row.name] or 0) then peaks[row.name] = row.rate end
            end
            total = total + win.hndTotal * win.s
            uiTotal = uiTotal + win.uiTotal * win.s
        end
        if weight > 0 then
            out.src, out.total, out.ui = "hnd", total / weight, uiTotal / weight
            for name, sum in pairs(sums) do Diag2.pushTop(top, limit, name, sum / weight) end
            for index = 1, #top do top[index].peak = peaks[top[index].key] end
        end
    end
    if out.src == "sub" then
        out.total = #cpu.names > 0 and subTotal or nil
        for index = 1, #cpu.names do
            local name = cpu.names[index]
            Diag2.pushTop(top, limit, name, Diag2.avg(cpu.rows[name]) or 0)
        end
        for index = 1, #top do top[index].peak = Diag2.peak(cpu.rows[top[index].key]) end
    end
    for index = 1, #top do out.rows[index] = { name = top[index].key, avg = top[index].value, peak = top[index].peak } end
    return out
end

function Diag2.worstTicks(now)
    local cpu = Diag2.cpu
    local out = {}
    local saved = cpu.worstSaved
    if saved == nil or cpu.worstAt == nil or now - cpu.worstAt > Diag2.settings.worstKeepMs then return out end
    local ago = math.floor((now - cpu.worstAt) / 1000)
    for index = 1, #saved do
        local row = saved[index]
        out[index] = { name = row.key, ms = row.value, ago = ago, over16 = row.over16, over33 = row.over33, over50 = row.over50, over100 = row.over100 }
    end
    return out
end

function Diag2.frameInfo(now)
    local frame = Diag2.frame
    local out = { cpuTime = frame.cpuTime, gpuTime = frame.gpuTime, cpuWait = frame.cpuWait, gpuWait = frame.gpuWait }
    local ring = frame.fps
    if ring ~= nil and ring.fill > 0 then
        local fill = ring.fill
        local lowest, highest, times = ring[1], ring[1], {}
        for index = 1, fill do
            local value = ring[index]
            if value < lowest then lowest = value end
            if value > highest then highest = value end
            times[index] = 1000 / value
        end
        table.sort(times)
        local at50, at95 = math.ceil(fill * 0.5), math.ceil(fill * 0.95)
        if at50 < 1 then at50 = 1 end
        if at95 < 1 then at95 = 1 end
        out.fpsAvg, out.fpsMin, out.fpsMax, out.fpsEver = ring.sum / fill, lowest, highest, frame.minEver
        out.msP50, out.msP95 = times[at50], times[at95]
    end
    local wins = Diag2.liveWindows(now)
    local latest = wins[#wins]
    if latest ~= nil and latest.gapP95 ~= nil then out.gapP95, out.gapMax = latest.gapP95, latest.gapMax end
    return out
end

function Diag2.ramInfo()
    local ram = Diag2.ram
    local out = { jvmMb = ram.kb ~= nil and ram.kb / 1024 or nil, peakMb = ram.peakKb > 0 and ram.peakKb / 1024 or nil, gcTotal = ram.gcTotal,
        tracked = ram.tracked }
    if ram.heap ~= nil and ram.heap.fill > 1 then
        local oldest = Diag2.oldest(ram.heap)
        local newest = ram.heap[ram.heap.at]
        out.trendMbMin = (newest - oldest) / 1024 / ((ram.heap.fill - 1) / 60)
        out.allocMbS = ram.alloc.sum / 1024 / math.max(1, ram.alloc.fill - 1)
        out.gc60 = ram.gc.sum
    end
    local guard = ProjectALife.RamGuard
    if guard ~= nil and type(guard.floorSlopeKbMin) == "function" and guard.on("perfg_ram_floor") then
        local lows = guard.floor.lows
        local low = lows[#lows]
        out.floorMb = low ~= nil and low[2] / 1024 or nil
        local slope = guard.floorSlopeKbMin()
        out.slopeMbMin = slope ~= nil and slope / 1024 or nil
    end
    return out
end

function Diag2.verdictOf(snap)
    if Diag2.n < Diag2.settings.warmup then return "warming up" end
    local settings = Diag2.settings
    local parts = {}
    local ram, cpu, frame = snap.ram, snap.cpu, snap.frame
    if ram ~= nil and ram.slopeMbMin ~= nil and ram.slopeMbMin >= settings.leakMbMin then
        parts[#parts + 1] = string.format("game heap growth (whole JVM, not A-Life): slope %.1f MB/min", ram.slopeMbMin)
    end
    if cpu ~= nil then
        local top = cpu.top[1]
        if cpu.msS ~= nil and cpu.msS >= settings.heavyMsS and top ~= nil then
            parts[#parts + 1] = string.format("heavy CPU: %s (%.0f ms/s)", Diag2.clean(top.name), top.avg)
        elseif (cpu.overruns60 or 0) >= settings.heavyOverruns then
            local worst = cpu.worst[1]
            parts[#parts + 1] = "tick overruns: " .. tostring(cpu.overruns60) .. "/min" .. (worst ~= nil and (" worst " .. Diag2.clean(worst.name)) or "")
        end
    end
    if frame ~= nil and frame.fpsAvg ~= nil and frame.fpsAvg < settings.lowFps then
        parts[#parts + 1] = string.format("low FPS: avg %.0f", frame.fpsAvg)
    end
    if #parts == 0 then return "OK" end
    return table.concat(parts, "; ")
end

function Diag2.build()
    local now = Diag2.nowMs()
    local snap = { side = Diag2.sideOf(), samples = Diag2.n, atMs = now, windowS = math.min(Diag2.n, Diag2.settings.size) }
    if Diag2.startMs ~= nil then snap.upS = (now - Diag2.startMs) / 1000 end
    snap.selfMsS = (Diag2.startMs ~= nil and now > Diag2.startMs) and Diag2.selfMs * 1000 / (now - Diag2.startMs) or 0
    if Diag2.on("diag2_cpu") and Diag2.cpu.total ~= nil then
        local ranked = Diag2.rankedCpu(now)
        local cpu = { src = ranked.src, msS = ranked.total, subMsS = ranked.sub, uiMsS = ranked.ui, top = ranked.rows,
            worst = Diag2.worstTicks(now), ticks = Diag2.cpu.ticks, overruns = Diag2.cpu.overruns,
            maxTickMs = Diag2.cpu.maxTickMs, lastTickMs = Diag2.cpu.lastTickMs }
        if cpu.msS ~= nil then cpu.share = cpu.msS / 1000 end
        local ring = Diag2.cpu.overrun
        if ring ~= nil and ring.fill > 1 then cpu.overruns60 = Diag2.cpu.overruns - Diag2.oldest(ring) end
        snap.cpu = cpu
    end
    if Diag2.on("diag2_frame") then snap.frame = Diag2.frameInfo(now) end
    if Diag2.on("diag2_ram") and Diag2.ram.heap ~= nil then snap.ram = Diag2.ramInfo() end
    if Diag2.on("diag2_load") and Diag2.lastSlowMs ~= nil then snap.load = Diag2.load end
    snap.verdict = Diag2.on("diag2_verdict") and Diag2.verdictOf(snap) or "off"
    return snap
end

function Diag2.snapshot()
    local cache = Diag2.cache
    if cache.n == Diag2.n and cache.snap ~= nil then return cache.snap end
    local ok, snap = pcall(Diag2.build)
    if not ok then
        Diag2.failures = (Diag2.failures or 0) + 1
        Diag2.lastError = "build:" .. string.sub(tostring(snap), 1, 120)
        return { side = Diag2.sideOf(), samples = Diag2.n, verdict = "unavailable" }
    end
    cache.n, cache.snap = Diag2.n, snap
    return snap
end

function Diag2.verdict()
    return Diag2.snapshot().verdict or "off"
end

function Diag2.topText(rows)
    local parts = {}
    for index = 1, #rows do
        parts[#parts + 1] = Diag2.clean(rows[index].name) .. ":" .. Diag2.fmt(rows[index].avg, 1) .. "/" .. Diag2.fmt(rows[index].peak, 1)
    end
    if #parts == 0 then return "-" end
    return table.concat(parts, ",")
end

function Diag2.worstText(rows)
    local parts = {}
    for index = 1, #rows do
        parts[#parts + 1] = Diag2.clean(rows[index].name) .. ":" .. Diag2.fmt(rows[index].ms, 0) .. "ms(>16:" .. tostring(rows[index].over16)
            .. ",>33:" .. tostring(rows[index].over33) .. ",>50:" .. tostring(rows[index].over50) .. ",>100:" .. tostring(rows[index].over100)
            .. ")@-" .. tostring(rows[index].ago) .. "s"
    end
    if #parts == 0 then return "-" end
    return table.concat(parts, ",")
end

function Diag2.cpuLine(marker, snap)
    local cpu = snap.cpu
    if cpu == nil then return nil end
    return marker .. " perf2 cpu src=" .. tostring(cpu.src) .. " window=" .. tostring(snap.windowS) .. "s msS=" .. Diag2.fmt(cpu.msS, 1)
        .. " share=" .. Diag2.fmt(cpu.share ~= nil and cpu.share * 100 or nil, 2) .. "%"
        .. " runtimeMsS=" .. Diag2.fmt(cpu.subMsS, 1) .. " uiMsS=" .. Diag2.fmt(cpu.uiMsS, 1)
        .. " ticks=" .. tostring(cpu.ticks) .. " lastTickMs=" .. Diag2.fmt(cpu.lastTickMs, 0) .. " maxTickMs=" .. Diag2.fmt(cpu.maxTickMs, 0)
        .. " overruns=" .. tostring(cpu.overruns) .. " overruns60=" .. tostring(cpu.overruns60 or 0)
        .. " worst=" .. Diag2.worstText(cpu.worst) .. " top(avg/peak ms/s)=" .. Diag2.topText(cpu.top)
end

function Diag2.frameLine(marker, snap)
    local frame = snap.frame
    if frame == nil then return nil end
    return marker .. " perf2 frame fpsAvg=" .. Diag2.fmt(frame.fpsAvg, 1) .. " fpsMin=" .. Diag2.fmt(frame.fpsMin, 1)
        .. " fpsMax=" .. Diag2.fmt(frame.fpsMax, 1) .. " fpsMinSession=" .. Diag2.fmt(frame.fpsEver, 1)
        .. " frameMsP50=" .. Diag2.fmt(frame.msP50, 1) .. " frameMsP95=" .. Diag2.fmt(frame.msP95, 1)
        .. " gapP95=" .. Diag2.fmt(frame.gapP95, 0) .. " gapMax=" .. Diag2.fmt(frame.gapMax, 0)
        .. " cpuTime=" .. Diag2.fmt(frame.cpuTime, 1) .. " gpuTime=" .. Diag2.fmt(frame.gpuTime, 1)
        .. " cpuWait=" .. Diag2.fmt(frame.cpuWait, 1) .. " gpuWait=" .. Diag2.fmt(frame.gpuWait, 1)
        .. " note=fps is a once-a-second engine average, frameMs is 1000/fps of those samples"
end

function Diag2.ramLine(marker, snap)
    local ram = snap.ram
    if ram == nil then return nil end
    local tracked = ram.tracked
    local topParts = {}
    if tracked ~= nil then
        for index = 1, #tracked.top do
            topParts[#topParts + 1] = tracked.top[index].key .. ":" .. tostring(tracked.top[index].n) .. "(~"
                .. Diag2.fmt(tracked.top[index].n * tracked.perEntry / 1024, 0) .. "KB)"
        end
    end
    return marker .. " perf2 ram scope=whole-game-JVM(not-only-A-Life) jvmUsedMb=" .. Diag2.fmt(ram.jvmMb, 0) .. " jvmPeakMb=" .. Diag2.fmt(ram.peakMb, 0)
        .. " jvmMaxMb=na floorMb=" .. Diag2.fmt(ram.floorMb, 0) .. " floorSlopeMbMin=" .. Diag2.fmt(ram.slopeMbMin, 1)
        .. " trendMbMin60=" .. Diag2.fmt(ram.trendMbMin, 1) .. " allocMbS=" .. Diag2.fmt(ram.allocMbS, 1)
        .. " gc60=" .. Diag2.fmt(ram.gc60, 0) .. " gcTotal=" .. tostring(ram.gcTotal)
        .. " trackedMb=" .. Diag2.fmt(tracked ~= nil and tracked.estMb or nil, 1) .. " trackedTables=" .. tostring(tracked ~= nil and tracked.tables or "na")
        .. " trackedTop=" .. (#topParts > 0 and table.concat(topParts, ",") or "-")
end

function Diag2.loadLine(marker, snap)
    local load = snap.load
    if load == nil then return nil end
    local item = Diag2.item
    return marker .. " perf2 load bodies=" .. item(load.bodies) .. " squads=" .. item(load.squads) .. " offlineSquads=" .. item(load.offline)
        .. " zombiesLoaded=" .. item(load.zed) .. " vehiclesLoaded=" .. item(load.veh)
        .. " carsReal=" .. item(load.carsPromoted) .. " carsVirtual=" .. item(load.carsVirtual)
        .. " soundEmitters=" .. item(load.emitters) .. " uiWindows=" .. item(load.windows) .. " dialogueScenes=" .. item(load.scenes)
end

function Diag2.lines(marker)
    marker = marker or "[ALIFE-BB]"
    local snap = Diag2.snapshot()
    local out = { marker .. " perf2 verdict=" .. tostring(snap.verdict) .. " side=" .. tostring(snap.side) .. " samples=" .. tostring(snap.samples)
        .. " selfMsS=" .. Diag2.fmt(snap.selfMsS, 3) }
    local builders = { Diag2.cpuLine, Diag2.frameLine, Diag2.ramLine, Diag2.loadLine }
    for index = 1, #builders do
        local text = builders[index](marker, snap)
        if text ~= nil then out[#out + 1] = text end
    end
    return out
end

function Diag2.cardLines()
    local snap = Diag2.snapshot()
    local out = {}
    local cpu, frame, ram, load = snap.cpu, snap.frame, snap.ram, snap.load
    if cpu ~= nil then
        local top = cpu.top[1]
        out[#out + 1] = "CPU " .. Diag2.fmt(cpu.msS, 1) .. " ms/s (" .. Diag2.fmt(cpu.share ~= nil and cpu.share * 100 or nil, 1) .. "% of frame time)"
            .. (top ~= nil and (", top " .. Diag2.clean(top.name) .. " " .. Diag2.fmt(top.avg, 1)) or "")
    end
    if frame ~= nil then
        out[#out + 1] = "FPS " .. Diag2.fmt(frame.fpsAvg, 0) .. " avg, " .. Diag2.fmt(frame.fpsMin, 0) .. " min, frame p95 " .. Diag2.fmt(frame.msP95, 0) .. " ms"
    end
    if ram ~= nil then
        out[#out + 1] = "Game heap " .. Diag2.fmt(ram.jvmMb, 0) .. " MB (whole game), floor " .. Diag2.fmt(ram.floorMb, 0)
            .. " MB, slope " .. Diag2.fmt(ram.slopeMbMin, 1) .. " MB/min, alloc " .. Diag2.fmt(ram.allocMbS, 1) .. " MB/s"
    end
    if load ~= nil then
        local item = Diag2.item
        out[#out + 1] = "Load: " .. item(load.bodies, "?") .. " bodies, " .. item(load.squads, "?") .. " squads (" .. item(load.offline, "?") .. " offline), "
            .. item(load.zed, "?") .. " zombies, cars " .. item(load.carsPromoted, "?") .. " real / " .. item(load.carsVirtual, "?") .. " virtual"
    end
    return out, snap.verdict
end

function Diag2.hudLines()
    local snap = Diag2.snapshot()
    local cache = Diag2.cache
    if cache.hudSnap == snap and cache.hud ~= nil then return cache.hud end
    local out = { "A-Life perf: " .. tostring(snap.verdict) }
    cache.hudSnap, cache.hud = snap, out
    local cpu, frame, ram, load = snap.cpu, snap.frame, snap.ram, snap.load
    if cpu ~= nil then
        local top = cpu.top[1]
        out[#out + 1] = "CPU " .. Diag2.fmt(cpu.msS, 1) .. " ms/s " .. Diag2.fmt(cpu.share ~= nil and cpu.share * 100 or nil, 1) .. "%"
            .. (top ~= nil and (" " .. Diag2.clean(top.name)) or "")
    end
    if frame ~= nil then out[#out + 1] = "FPS " .. Diag2.fmt(frame.fpsAvg, 0) .. " min " .. Diag2.fmt(frame.fpsMin, 0) end
    if ram ~= nil then out[#out + 1] = "Heap " .. Diag2.fmt(ram.jvmMb, 0) .. " MB slope " .. Diag2.fmt(ram.slopeMbMin, 1) .. "/min" end
    if load ~= nil then
        out[#out + 1] = "NPC " .. tostring(load.bodies or "?") .. " zed " .. tostring(load.zed or "?") .. " cars " .. tostring(load.carsVirtual or "?")
    end
    return out
end

function Diag2.payload()
    local snap = Diag2.snapshot()
    local lines, verdict = Diag2.cardLines()
    return { side = snap.side, verdict = verdict or snap.verdict, lines = lines, samples = snap.samples }
end

function Diag2.reset()
    Diag2.n, Diag2.startMs, Diag2.lastMs, Diag2.lastSlowMs, Diag2.lastTrackMs, Diag2.selfMs, Diag2.selfN = 0, nil, nil, nil, nil, 0, 0
    Diag2.cpu = { rows = {}, names = {}, total = nil, overrun = nil, ticks = 0, overruns = 0, maxTickMs = 0, lastTickMs = 0,
        bucketAt = nil, hitchSeen = 0, worstSaved = nil, worstAt = nil, wins = {}, lastWin = nil }
    Diag2.frame = { fps = nil, minEver = nil }
    Diag2.ram = { heap = nil, alloc = nil, gc = nil, prevKb = nil, kb = nil, peakKb = 0, gcTotal = 0, tracked = nil }
    Diag2.load = {}
    Diag2.cache = { n = -1, snap = nil }
end

ProjectALife.Handlers.add("OnTick", "ALifeDiag2", Diag2.tick, { every = Diag2.settings.every })

return Diag2
