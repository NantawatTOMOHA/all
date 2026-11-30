require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
ProjectALife = ProjectALife or {}

if ProjectALife.AllocProbe ~= nil then return ProjectALife.AllocProbe end

local Probe = {
    rowName = "perf23_alloc_regress",
    abRow = "perf23_alloc_ab",
    selfLabel = "ALifeAllocProbe EveryOneMinute",
    windowMs = 1000,
    pauseMs = 5000,
    warmWindows = 5,
    epochWindows = 300,
    minWindows = 120,
    track = 8,
    liveTop = 5,
    boxTop = 8,
    rowCap = 64,
    wrapCap = 256,
    heavyMs = 0.5,
    ridge = 0.000001,
    ab = { group = "ALifeAIFence", windowMs = 20000 },
    adapters = {},
    active = false,
    hooked = false,
    accs = {},
    rows = {},
    rowCount = 0,
    win = nil,
    epoch = nil,
    vm = nil,
    abState = nil,
    metrics = { activations = 0, deactivations = 0, passes = 0, wrapped = 0, unwrapped = 0, capped = 0, windows = 0,
        dropped = 0, epochs = 0, overflows = 0, singular = 0 },
}
ProjectALife.AllocProbe = Probe

function Probe.nowMs()
    local fn = Probe.adapters.nowMs
    if fn ~= nil then return fn() end
    return getTimestampMs()
end

function Probe.heapKb()
    local fn = Probe.adapters.heapKb
    if fn ~= nil then return fn() end
    return collectgarbage("count")
end

function Probe.heapReady()
    if Probe.adapters.heapKb ~= nil then return true end
    if type(collectgarbage) ~= "function" or type(getTimestampMs) ~= "function" then return false end
    local ok, kb = pcall(collectgarbage, "count")
    return ok and type(kb) == "number"
end

function Probe.enabled(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Probe.diagOn()
    local fn = Probe.adapters.diagnostics
    if fn ~= nil then return fn() == true end
    local gate = ProjectALife.DiagGate
    if gate ~= nil and type(gate.on) == "function" and gate.on() == true and gate.why ~= "row_off" and gate.why ~= "no_context" then
        return true
    end
    local prefs = ProjectALife.MenuPrefs
    if type(prefs) == "table" and type(prefs.diagnostics) == "function" and prefs.diagnostics() == true then return true end
    local box = ProjectALife.BlackBox
    if type(box) == "table" and box.enabled == true then return true end
    local sd = ProjectALife.ServerDiag
    if type(sd) == "table" and type(sd.gated) == "function" and sd.gated() == true and type(sd.on) == "function" and sd.on() == true then
        return true
    end
    return false
end

function Probe.wanted()
    return Probe.enabled(Probe.rowName) and Probe.diagOn() and Probe.heapReady()
end

function Probe.newAcc(entry)
    return { label = entry.label, name = entry.name, calls = 0, ms = 0, ems = 0, tms = 0, tcalls = 0,
        heavy = false, dn = 0, dkb = 0, dgc = 0, skip = false, group = false, dead = false }
end

function Probe.done(acc, started, ...)
    local spent = Probe.nowMs() - started
    if spent > 0 then acc.ms = acc.ms + spent end
    acc.calls = acc.calls + 1
    return ...
end

function Probe.heavyDone(acc, started, before, ...)
    local delta = Probe.heapKb() - before
    acc.dn = acc.dn + 1
    if delta < 0 then acc.dgc = acc.dgc + 1 else acc.dkb = acc.dkb + delta end
    return Probe.done(acc, started, ...)
end

function Probe.make(acc, inner)
    return function(...)
        if acc.dead == true then return inner(...) end
        if acc.skip == true then return end
        if acc.heavy == true then return Probe.heavyDone(acc, Probe.nowMs(), Probe.heapKb(), inner(...)) end
        return Probe.done(acc, Probe.nowMs(), inner(...))
    end
end

function Probe.groupOf(entry)
    local group = Probe.ab.group
    return type(group) == "string" and group ~= "" and type(entry.name) == "string"
        and string.sub(entry.name, 1, #group) == group
end

function Probe.wrapEntry(entry, out)
    if entry.label == Probe.selfLabel then return end
    if entry.allocWrap ~= nil and entry.allocSelf ~= entry then
        if entry.original == entry.allocWrap then entry.original = entry.allocInner end
        entry.allocWrap, entry.allocInner = nil, nil
    end
    if entry.fn ~= entry.allocWrap then
        if entry.original ~= nil or entry.allocWrap ~= nil then return end
        if #out >= Probe.wrapCap then
            Probe.metrics.capped = Probe.metrics.capped + 1
            return
        end
        local acc = entry.allocAcc
        if acc == nil or acc.label ~= entry.label then acc = Probe.newAcc(entry) end
        acc.dead = false
        entry.allocAcc, entry.allocInner, entry.allocSelf = acc, entry.fn, entry
        entry.allocWrap = Probe.make(acc, entry.fn)
        entry.fn = entry.allocWrap
        Probe.metrics.wrapped = Probe.metrics.wrapped + 1
    end
    local acc = entry.allocAcc
    acc.dead = false
    acc.group = Probe.groupOf(entry)
    if not acc.group then acc.skip = false end
    out[#out + 1] = acc
end

function Probe.wrapAll()
    local handlers = ProjectALife.Handlers
    local out = {}
    if handlers == nil or type(handlers.events) ~= "table" then return out end
    for _, slot in pairs(handlers.events) do
        local list = slot.list
        for index = 1, slot.count do Probe.wrapEntry(list[index], out) end
    end
    Probe.accs = out
    Probe.metrics.passes = Probe.metrics.passes + 1
    return out
end

function Probe.unwrapEntry(entry)
    local wrap = entry.allocWrap
    if wrap == nil then return end
    local restored = false
    if entry.fn == wrap then entry.fn, restored = entry.allocInner, true end
    if entry.original == wrap then entry.original, restored = entry.allocInner, true end
    if not restored and entry.allocSelf == entry then
        entry.allocAcc.dead = true
        return
    end
    entry.allocWrap, entry.allocInner, entry.allocAcc, entry.allocSelf = nil, nil, nil, nil
    Probe.metrics.unwrapped = Probe.metrics.unwrapped + 1
end

function Probe.unwrapAll()
    local handlers = ProjectALife.Handlers
    if handlers == nil or type(handlers.events) ~= "table" then return end
    for _, slot in pairs(handlers.events) do
        local list = slot.list
        for index = 1, slot.count do Probe.unwrapEntry(list[index]) end
    end
    local muted = handlers.muted
    if type(muted) == "table" then
        for index = 1, #muted do Probe.unwrapEntry(muted[index]) end
    end
end

function Probe.hook(flag)
    if flag == Probe.hooked then return end
    local events = Probe.adapters.events or Events
    if type(events) ~= "table" or events.OnTick == nil then return end
    local method = events.OnTick.Remove
    if flag then method = events.OnTick.Add end
    if type(method) ~= "function" then return end
    method(Probe.frame)
    Probe.hooked = flag
end

function Probe.newWindow(now)
    local win = Probe.win
    if win == nil then
        win = {}
        Probe.win = win
    end
    win.atMs, win.climb, win.gc, win.frames = now, 0, 0, 0
    win.phase = Probe.abState ~= nil and Probe.abState.phase or nil
    win.skip = false
    return win
end

function Probe.activate(now)
    Probe.active = true
    Probe.accs, Probe.rows, Probe.rowCount, Probe.epoch, Probe.abState, Probe.lastFit = {}, {}, 0, nil, nil, nil
    Probe.vm = { kb = 0, ms = 0, gc = 0, liveKb = 0, liveMs = 0, startMs = now, windows = 0 }
    Probe.prevKb, Probe.lastFrameMs = nil, nil
    Probe.newWindow(now)
    Probe.metrics.activations = Probe.metrics.activations + 1
    Probe.hook(true)
end

function Probe.deactivate()
    Probe.hook(false)
    Probe.unwrapAll()
    Probe.active = false
    Probe.accs, Probe.epoch, Probe.abState, Probe.win = {}, nil, nil, nil
    Probe.metrics.deactivations = Probe.metrics.deactivations + 1
end

function Probe.abSwitch(now)
    local on = Probe.enabled(Probe.abRow)
    if not on then
        if Probe.abState ~= nil then
            for index = 1, #Probe.accs do Probe.accs[index].skip = false end
        end
        Probe.abState = nil
        return
    end
    local win = Probe.win
    if Probe.abState == nil then
        Probe.abState = { phase = "A", switchAt = now + Probe.ab.windowMs,
            A = { kb = 0, ms = 0, n = 0 }, B = { kb = 0, ms = 0, n = 0 }, flips = 0 }
        if win ~= nil then win.skip = true end
    end
    local state = Probe.abState
    if now >= state.switchAt then
        if state.phase == "A" then state.phase = "B" else state.phase = "A" end
        state.switchAt, state.flips = now + Probe.ab.windowMs, state.flips + 1
        if win ~= nil then win.skip = true end
    end
    local skip = state.phase == "B"
    for index = 1, #Probe.accs do
        local acc = Probe.accs[index]
        acc.skip = skip and acc.group == true
    end
end

function Probe.refresh()
    local now = Probe.nowMs()
    if Probe.wanted() then
        if not Probe.active then Probe.activate(now) end
        Probe.wrapAll()
        Probe.abSwitch(now)
        return true
    end
    if Probe.active then Probe.deactivate() end
    return false
end

function Probe.frame()
    if not Probe.active then return end
    local now = Probe.nowMs()
    local kb = Probe.heapKb()
    local prev, last = Probe.prevKb, Probe.lastFrameMs
    Probe.prevKb, Probe.lastFrameMs = kb, now
    local win = Probe.win
    if last ~= nil and (now < last or now - last > Probe.pauseMs) then
        Probe.metrics.dropped = Probe.metrics.dropped + 1
        Probe.newWindow(now)
        Probe.clearCalls()
        return
    end
    if prev ~= nil then
        if kb > prev then win.climb = win.climb + (kb - prev) elseif kb < prev then win.gc = win.gc + 1 end
    end
    win.frames = win.frames + 1
    if now - win.atMs >= Probe.windowMs then Probe.closeWindow(now) end
end

function Probe.clearCalls()
    local accs = Probe.accs
    for index = 1, #accs do accs[index].calls, accs[index].ms = 0, 0 end
end

function Probe.closeWindow(now)
    local win = Probe.win
    local len = now - win.atMs
    local accs = Probe.accs
    local y = win.climb * 1000 / len
    local vm = Probe.vm
    vm.kb, vm.ms, vm.gc, vm.windows = vm.kb + win.climb, vm.ms + len, vm.gc + win.gc, vm.windows + 1
    vm.liveKb, vm.liveMs = vm.liveKb + win.climb, vm.liveMs + len
    for index = 1, #accs do
        local acc = accs[index]
        acc.ems, acc.tms, acc.tcalls = acc.ems + acc.ms, acc.tms + acc.ms, acc.tcalls + acc.calls
        acc.heavy = acc.tcalls > 0 and acc.tms / acc.tcalls >= Probe.heavyMs
    end
    local state = Probe.abState
    if state ~= nil and win.skip ~= true and win.phase ~= nil then
        local bucket = state[win.phase]
        bucket.kb, bucket.ms, bucket.n = bucket.kb + win.climb, bucket.ms + len, bucket.n + 1
    end
    if state == nil then Probe.fit(len, y) end
    Probe.metrics.windows = Probe.metrics.windows + 1
    Probe.clearCalls()
    Probe.newWindow(now)
end

function Probe.pickSet()
    local accs, set = Probe.accs, {}
    for index = 1, #accs do
        local acc = accs[index]
        if acc.ems > 0 and acc.skip ~= true then
            local at = #set + 1
            while at > 1 and set[at - 1].ems < acc.ems do
                set[at] = set[at - 1]
                at = at - 1
            end
            set[at] = acc
            if #set > Probe.track then set[#set] = nil end
        end
    end
    for index = 1, #accs do accs[index].ems = 0 end
    return set
end

function Probe.newEpoch(set, now)
    local p = #set + 1
    local epoch = { set = set, p = p, n = 0, xtx = {}, xty = {}, yy = 0, sy = 0, sx = {}, startMs = now }
    for index = 1, p * p do epoch.xtx[index] = 0 end
    for index = 1, p do epoch.xty[index], epoch.sx[index] = 0, 0 end
    Probe.xbuf = Probe.xbuf or {}
    Probe.epoch = epoch
    Probe.metrics.epochs = Probe.metrics.epochs + 1
    return epoch
end

function Probe.fit(len, y)
    local epoch = Probe.epoch
    if epoch == nil then
        if Probe.vm.windows < Probe.warmWindows then return end
        local set = Probe.pickSet()
        if #set == 0 then return end
        Probe.newEpoch(set, Probe.win.atMs)
        return
    end
    local p, x = epoch.p, Probe.xbuf
    x[1] = 1
    for index = 1, p - 1 do x[index + 1] = epoch.set[index].ms * 1000 / len end
    local xtx, xty, sx = epoch.xtx, epoch.xty, epoch.sx
    for i = 1, p do
        local xi = x[i]
        xty[i] = xty[i] + xi * y
        sx[i] = sx[i] + xi
        for j = i, p do xtx[(i - 1) * p + j] = xtx[(i - 1) * p + j] + xi * x[j] end
    end
    epoch.yy, epoch.sy, epoch.n = epoch.yy + y * y, epoch.sy + y, epoch.n + 1
    if epoch.n >= Probe.epochWindows then Probe.closeEpoch() end
end

function Probe.invert(a, p)
    local m = {}
    for i = 1, p do
        for j = 1, p do
            m[(i - 1) * 2 * p + j] = a[(i - 1) * p + j]
            if i == j then m[(i - 1) * 2 * p + p + j] = 1 else m[(i - 1) * 2 * p + p + j] = 0 end
        end
    end
    local w = 2 * p
    for col = 1, p do
        local best, bestAbs = col, math.abs(m[(col - 1) * w + col])
        for row = col + 1, p do
            local v = math.abs(m[(row - 1) * w + col])
            if v > bestAbs then best, bestAbs = row, v end
        end
        if bestAbs < 1e-12 then return nil end
        if best ~= col then
            for j = 1, w do
                local t = m[(col - 1) * w + j]
                m[(col - 1) * w + j] = m[(best - 1) * w + j]
                m[(best - 1) * w + j] = t
            end
        end
        local pivot = m[(col - 1) * w + col]
        for j = 1, w do m[(col - 1) * w + j] = m[(col - 1) * w + j] / pivot end
        for row = 1, p do
            if row ~= col then
                local f = m[(row - 1) * w + col]
                if f ~= 0 then
                    for j = 1, w do m[(row - 1) * w + j] = m[(row - 1) * w + j] - f * m[(col - 1) * w + j] end
                end
            end
        end
    end
    local inv = {}
    for i = 1, p do
        for j = 1, p do inv[(i - 1) * p + j] = m[(i - 1) * w + p + j] end
    end
    return inv
end

function Probe.solve(epoch)
    if epoch == nil or epoch.n < epoch.p + 2 then return nil end
    local p, n = epoch.p, epoch.n
    local a = {}
    for i = 1, p do
        for j = 1, p do
            if j >= i then a[(i - 1) * p + j] = epoch.xtx[(i - 1) * p + j] else a[(i - 1) * p + j] = epoch.xtx[(j - 1) * p + i] end
        end
    end
    for i = 2, p do a[(i - 1) * p + i] = a[(i - 1) * p + i] * (1 + Probe.ridge) + 1e-9 end
    local inv = Probe.invert(a, p)
    if inv == nil then
        Probe.metrics.singular = Probe.metrics.singular + 1
        return nil
    end
    local b = {}
    for i = 1, p do
        local sum = 0
        for j = 1, p do sum = sum + inv[(i - 1) * p + j] * epoch.xty[j] end
        b[i] = sum
    end
    local rss = epoch.yy
    for i = 1, p do rss = rss - 2 * b[i] * epoch.xty[i] end
    for i = 1, p do
        for j = 1, p do rss = rss + b[i] * a[(i - 1) * p + j] * b[j] end
    end
    if rss < 0 then rss = 0 end
    local tss = epoch.yy - epoch.sy * epoch.sy / n
    local s2 = rss / math.max(1, n - p)
    local out = { bg = b[1], n = n, r2 = 0, rows = {} }
    if tss > 0 then out.r2 = 1 - rss / tss end
    for i = 2, p do
        local acc = epoch.set[i - 1]
        local msS = epoch.sx[i] / n
        local var = s2 * inv[(i - 1) * p + i]
        if var < 0 then var = 0 end
        out.rows[#out.rows + 1] = { label = acc.label, kbPerMs = b[i], msS = msS, kbs = b[i] * msS,
            se = math.sqrt(var) * msS }
    end
    table.sort(out.rows, function(left, right)
        if left.kbs ~= right.kbs then return left.kbs > right.kbs end
        return left.label < right.label
    end)
    return out
end

function Probe.store(fit)
    for index = 1, #fit.rows do
        local item = fit.rows[index]
        local row = Probe.rows[item.label]
        if row == nil then
            if Probe.rowCount >= Probe.rowCap then
                Probe.rows, Probe.rowCount = {}, 0
                Probe.metrics.overflows = Probe.metrics.overflows + 1
            end
            row = { label = item.label, kbs = 0, kbPerMs = 0, msS = 0, epochs = 0 }
            Probe.rows[item.label] = row
            Probe.rowCount = Probe.rowCount + 1
        end
        row.kbs, row.kbPerMs, row.msS, row.epochs = item.kbs, item.kbPerMs, item.msS, row.epochs + 1
    end
end

function Probe.closeEpoch()
    local epoch = Probe.epoch
    local fit = Probe.solve(epoch)
    if fit ~= nil then
        Probe.store(fit)
        Probe.lastFit = fit
    end
    Probe.epoch = nil
end

function Probe.currentFit()
    local fit = nil
    local epoch = Probe.epoch
    if epoch ~= nil and (Probe.lastFit == nil or epoch.n >= Probe.minWindows) then fit = Probe.solve(epoch) end
    return fit or Probe.lastFit
end

function Probe.clean(name)
    local log = ProjectALife.PerfLog
    if log ~= nil and type(log.clean) == "function" then return log.clean(name) end
    return (string.gsub(tostring(name), "[%s;:=|]", "/"))
end

function Probe.fmt(value, digits)
    return string.format("%." .. tostring(digits) .. "f", tonumber(value) or 0)
end

function Probe.liveText()
    if not Probe.active then return "alloc=off" end
    local vm = Probe.vm
    local parts = { "vm:" .. (vm.liveMs > 0 and Probe.fmt(vm.liveKb * 1000 / vm.liveMs, 0) or "na") }
    vm.liveKb, vm.liveMs = 0, 0
    if Probe.abState ~= nil then
        parts[#parts + 1] = "ab:" .. Probe.abState.phase
        return "alloc=" .. table.concat(parts, ";")
    end
    local fit = Probe.currentFit()
    if fit == nil then
        parts[#parts + 1] = "warm"
        return "alloc=" .. table.concat(parts, ";")
    end
    parts[#parts + 1] = "bg:" .. Probe.fmt(fit.bg, 0)
    for index = 1, math.min(Probe.liveTop, #fit.rows) do
        local row = fit.rows[index]
        parts[#parts + 1] = Probe.clean(row.label) .. ":" .. Probe.fmt(row.kbs, 1)
    end
    return "alloc=" .. table.concat(parts, ";")
end

function Probe.heavyText()
    local list = {}
    for index = 1, #Probe.accs do
        local acc = Probe.accs[index]
        if acc.dn > 0 then list[#list + 1] = acc end
    end
    table.sort(list, function(left, right)
        local a, b = left.dkb / math.max(1, left.dn - left.dgc), right.dkb / math.max(1, right.dn - right.dgc)
        if a ~= b then return a > b end
        return left.label < right.label
    end)
    local parts = {}
    for index = 1, math.min(Probe.boxTop, #list) do
        local acc = list[index]
        parts[#parts + 1] = acc.label .. "=" .. Probe.fmt(acc.dkb / math.max(1, acc.dn - acc.dgc), 1) .. "KBcall(n="
            .. tostring(acc.dn) .. ",gc=" .. tostring(acc.dgc) .. "," .. Probe.fmt(acc.tms / math.max(1, acc.tcalls), 2) .. "ms)"
    end
    if #parts == 0 then return "none" end
    return table.concat(parts, ",")
end

function Probe.rowsText()
    local list = {}
    for _, row in pairs(Probe.rows) do list[#list + 1] = row end
    table.sort(list, function(left, right)
        if left.kbs ~= right.kbs then return left.kbs > right.kbs end
        return left.label < right.label
    end)
    local parts = {}
    for index = 1, math.min(Probe.boxTop, #list) do
        local row = list[index]
        parts[#parts + 1] = row.label .. "=" .. Probe.fmt(row.kbs, 0) .. "KBs(x" .. tostring(row.epochs) .. ")"
    end
    if #parts == 0 then return "none" end
    return table.concat(parts, ",")
end

function Probe.abText()
    local state = Probe.abState
    if state == nil then return "ab=off" end
    local a, b = state.A, state.B
    local ra = a.ms > 0 and a.kb * 1000 / a.ms or 0
    local rb = b.ms > 0 and b.kb * 1000 / b.ms or 0
    local count = 0
    for index = 1, #Probe.accs do
        if Probe.accs[index].group == true then count = count + 1 end
    end
    return "ab=on group=" .. tostring(Probe.ab.group) .. " handlers=" .. tostring(count) .. " phase=" .. state.phase
        .. " A=" .. Probe.fmt(ra, 0) .. "KBs(n=" .. tostring(a.n) .. ") B=" .. Probe.fmt(rb, 0) .. "KBs(n=" .. tostring(b.n)
        .. ") diff=" .. Probe.fmt(ra - rb, 0) .. "KBs flips=" .. tostring(state.flips)
end

function Probe.wholeText()
    local parts = {}
    local guard = ProjectALife.RamGuard
    local floor = type(guard) == "table" and type(guard.floor) == "table" and guard.floor or nil
    if floor ~= nil and tonumber(floor.startMs) ~= nil and tonumber(floor.lastMs) ~= nil and floor.lastMs > floor.startMs then
        parts[#parts + 1] = "ramguard=" .. Probe.fmt((tonumber(floor.climbKb) or 0) * 1000 / (floor.lastMs - floor.startMs), 0) .. "KBs"
    end
    local diag = ProjectALife.Diag2
    local ram = type(diag) == "table" and type(diag.ram) == "table" and diag.ram or nil
    if ram ~= nil and tonumber(ram.allocMbS) ~= nil then parts[#parts + 1] = "diag2=" .. Probe.fmt(ram.allocMbS * 1024, 0) .. "KBs" end
    if ram ~= nil and tonumber(ram.gcTotal) ~= nil then parts[#parts + 1] = "diag2gc=" .. tostring(ram.gcTotal) end
    if #parts == 0 then return "whole=na" end
    return table.concat(parts, " ")
end

function Probe.boxLine()
    if not Probe.active then
        local why = "diagnostics_off"
        if not Probe.enabled(Probe.rowName) then why = "row_off" end
        return "off(" .. why .. ")"
    end
    local vm = Probe.vm
    local text = "on windowMs=" .. tostring(Probe.windowMs) .. " epochW=" .. tostring(Probe.epochWindows) .. " windows="
        .. tostring(vm.windows) .. " vm=" .. (vm.ms > 0 and Probe.fmt(vm.kb * 1000 / vm.ms, 0) or "na") .. "KBs gcFrames="
        .. tostring(vm.gc) .. " " .. Probe.wholeText() .. " handlers=" .. tostring(#Probe.accs) .. " capped=" .. tostring(Probe.metrics.capped)
    local fit = Probe.currentFit()
    if fit ~= nil then
        local parts = {}
        for index = 1, math.min(Probe.boxTop, #fit.rows) do
            local row = fit.rows[index]
            parts[#parts + 1] = row.label .. "=" .. Probe.fmt(row.kbs, 0) .. "KBs(+-" .. Probe.fmt(row.se, 0) .. ","
                .. Probe.fmt(row.kbPerMs, 1) .. "KBms," .. Probe.fmt(row.msS, 1) .. "mss)"
        end
        text = text .. " | fit n=" .. tostring(fit.n) .. " r2=" .. Probe.fmt(fit.r2, 2) .. " bg=" .. Probe.fmt(fit.bg, 0) .. "KBs top: "
            .. table.concat(parts, ",")
    else
        text = text .. " | fit warm"
    end
    text = text .. " | heavy(>=" .. tostring(Probe.heavyMs) .. "ms): " .. Probe.heavyText()
    text = text .. " | past: " .. Probe.rowsText() .. " rows=" .. tostring(Probe.rowCount) .. "/" .. tostring(Probe.rowCap)
        .. " ovf=" .. tostring(Probe.metrics.overflows)
    return text .. " | " .. Probe.abText()
end

ProjectALife.Handlers.add("EveryOneMinute", "ALifeAllocProbe", Probe.refresh)

return Probe
