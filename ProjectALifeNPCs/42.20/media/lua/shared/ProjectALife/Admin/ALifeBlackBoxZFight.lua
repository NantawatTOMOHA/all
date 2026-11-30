ProjectALife = ProjectALife or {}

local ZF = {
    marker = "[ALIFE-ZFIGHT]",
    settings = {
        windowMs = 30000,
        ringSize = 96,
        nearTiles = 8,
        pressTiles = 2.5,
        nearestPerRow = 4,
        shellRows = 24,
        scanBodies = 6000,
        gateGapMs = 400,
        minuteMs = 60000,
        corpseRadius = 6,
        corpseRows = 3,
        recentLines = 40,
        shellRecent = 8,
        noiseRows = 6,
        noiseUids = 48,
        noiseResetMs = 30000,
        alertWindowMs = 10000,
        alertZombies = 96,
        lungeFarTiles = 8,
    },
    caps = { swing = 90, gate = 60, bite = 90, target = 40, retreat = 20, captive = 24, lunge = 40, assign = 40 },
    histEdges = { 15, 35, 60, 90, 135 },
}
ProjectALife.ZFight = ZF

local function nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function ZF.reset()
    ZF.events, ZF.head, ZF.count = {}, 0, 0
    ZF.budgets, ZF.gapAt, ZF.gapCount = {}, {}, 0
    ZF.via = {}
    ZF.counts = { swing = 0, hit = 0, miss = 0, shove = 0, floor = 0, gateHeld = 0, gateAligned = 0,
        gateTimeout = 0, bite = 0, biteLanded = 0, target = 0, retreat = 0, captive = 0, suppressed = 0 }
    ZF.hist = { 0, 0, 0, 0, 0, 0 }
    ZF.biteKinds, ZF.refused = {}, {}
    ZF.cost = { calls = 0, spentMs = 0, maxMs = 0, dumpMs = 0, scans = 0 }
    ZF.minuteBase = {}
    ZF.nextMinuteAtMs = nil
    ZF.noise, ZF.noiseCount = {}, 0
    ZF.alerts = setmetatable({}, { __mode = "k" })
    ZF.lastAlert = setmetatable({}, { __mode = "k" })
    ZF.alertCount = 0
    ZF.lungeBuckets = { 0, 0, 0 }
    ZF.assignSources = {}
    ZF.counts.noiseEmit, ZF.counts.noiseCoalesced, ZF.counts.alert, ZF.counts.alertReplay = 0, 0, 0, 0
    ZF.counts.lunge, ZF.counts.lungeFar, ZF.counts.lungeOffAxis, ZF.counts.assign = 0, 0, 0, 0
    return true
end

ZF.reset()

function ZF.active()
    local box = ProjectALife.BlackBox
    return box ~= nil and box.enabled == true
end

function ZF.finish(began)
    local spent = nowMs() - began
    local cost = ZF.cost
    cost.calls = cost.calls + 1
    cost.spentMs = cost.spentMs + spent
    if spent > cost.maxMs then cost.maxMs = spent end
end

function ZF.spend(name, now)
    local cap = ZF.caps[name] or 20
    local row = ZF.budgets[name]
    if row == nil then
        row = { atMs = now, used = 0 }
        ZF.budgets[name] = row
    end
    if now < row.atMs or now - row.atMs >= 60000 then row.atMs, row.used = now, 0 end
    if row.used >= cap then
        ZF.counts.suppressed = ZF.counts.suppressed + 1
        return false
    end
    row.used = row.used + 1
    return true
end

function ZF.gapOk(name, uid, now, gapMs)
    local key = name .. "|" .. tostring(uid)
    local last = ZF.gapAt[key]
    if last ~= nil and now >= last and now - last < gapMs then return false end
    if last == nil then
        if ZF.gapCount >= 256 then ZF.gapAt, ZF.gapCount = {}, 0 end
        ZF.gapCount = ZF.gapCount + 1
    end
    ZF.gapAt[key] = now
    return true
end

function ZF.record(now, uid, kind, text)
    local size = ZF.settings.ringSize
    local head = ZF.head + 1
    if head > size then head = 1 end
    ZF.head = head
    local slot = ZF.events[head]
    if slot == nil then
        slot = {}
        ZF.events[head] = slot
    end
    slot.atMs, slot.uid, slot.kind, slot.text = now, uid, kind, text
    if ZF.count < size then ZF.count = ZF.count + 1 end
end

function ZF.uidOf(shell)
    local box = ProjectALife.BlackBox
    if box == nil then return nil end
    return box.shellUid(shell)
end

function ZF.xyOf(object)
    local box = ProjectALife.BlackBox
    if box == nil then return nil end
    return box.xyOf(object)
end

function ZF.faceDegrees(shell, x, y)
    if shell == nil or shell.getForwardDirection == nil then return nil end
    local sx, sy = ZF.xyOf(shell)
    if sx == nil or x == nil then return nil end
    local ok, forward = pcall(shell.getForwardDirection, shell)
    if not ok or forward == nil then return nil end
    local fx, fy = forward:getX(), forward:getY()
    local dx, dy = x - sx, y - sy
    local reach, facing = math.sqrt(dx * dx + dy * dy), math.sqrt(fx * fx + fy * fy)
    if reach < 0.05 or facing < 0.01 then return nil end
    local cosine = (fx * dx + fy * dy) / (reach * facing)
    if cosine > 1 then cosine = 1 elseif cosine < -1 then cosine = -1 end
    return math.deg(math.acos(cosine))
end

function ZF.lowOf(body)
    if body == nil then return false end
    if body.isCrawling ~= nil then
        local ok, value = pcall(body.isCrawling, body)
        if ok and value == true then return true end
    end
    if body.isOnFloor ~= nil then
        local ok, value = pcall(body.isOnFloor, body)
        if ok and value == true then return true end
    end
    return false
end

function ZF.engagementOf(zombie, shell)
    local horde = ProjectALife.HordeRelations
    if horde == nil or type(horde.engagement) ~= "function" then return nil end
    local ok, value = pcall(horde.engagement, zombie, shell)
    if ok then return value end
    return nil
end

function ZF.bucketOf(degrees)
    local edges = ZF.histEdges
    for index = 1, #edges do
        if degrees < edges[index] then return index end
    end
    return #edges + 1
end

function ZF.nearest(shell, radius, limit, now)
    local perception = ProjectALife.Perception
    if perception == nil or type(perception.snapshotFor) ~= "function" then return nil, 0 end
    local x, y = ZF.xyOf(shell)
    if x == nil then return nil, 0 end
    local okZ, z = pcall(shell.getZ, shell)
    local sz = okZ and tonumber(z) or 0
    local ok, snapshot = pcall(perception.snapshotFor, now)
    if not ok or type(snapshot) ~= "table" or type(snapshot.bodies) ~= "table" then return nil, 0 end
    ZF.cost.scans = ZF.cost.scans + 1
    local bodies = snapshot.bodies
    local worst = radius * radius
    local rows, total = {}, 0
    local cap = math.min(#bodies, ZF.settings.scanBodies)
    for index = 1, cap do
        local row = bodies[index]
        local bx, by, bz = row.x, row.y, row.z
        if type(bx) == "number" and type(by) == "number" and math.abs((bz or 0) - sz) < 1 then
            local dx, dy = bx - x, by - y
            local flat = dx * dx + dy * dy
            if flat <= worst then
                total = total + 1
                local at = #rows + 1
                if at <= limit or flat < rows[#rows].flat then
                    if at > limit then at = limit end
                    rows[at] = { flat = flat, body = row.body, x = bx, y = by }
                    while at > 1 and rows[at - 1].flat > rows[at].flat do
                        rows[at - 1], rows[at] = rows[at], rows[at - 1]
                        at = at - 1
                    end
                end
            end
        end
    end
    return rows, total
end

function ZF.nearText(shell, now)
    local rows, total = ZF.nearest(shell, ZF.settings.nearTiles, ZF.settings.nearestPerRow, now)
    if rows == nil or total == 0 then return nil, 0, 0 end
    local parts, pressing = {}, 0
    local press = ZF.settings.pressTiles * ZF.settings.pressTiles
    for index = 1, #rows do
        local row = rows[index]
        local degrees = ZF.faceDegrees(shell, row.x, row.y)
        local mode = ZF.engagementOf(row.body, shell)
        parts[#parts + 1] = string.format("%.1fm@%s%s%s", math.sqrt(row.flat),
            degrees ~= nil and string.format("%.0f", degrees) or "?",
            ZF.lowOf(row.body) and ":low" or "", mode ~= nil and (":" .. mode) or "")
        if row.flat <= press then pressing = pressing + 1 end
    end
    return table.concat(parts, " "), total, pressing
end

function ZF.noteTarget(actor, shell, target, kind, via, now)
    if kind ~= "zombie" or not ZF.active() then return false end
    local uid = type(actor) == "table" and actor.uid or ZF.uidOf(shell)
    if uid == nil then return false end
    local began = nowMs()
    now = now or began
    ZF.via[uid] = { via = tostring(via or "pick"), atMs = now }
    if ZF.spend("target", now) and ZF.gapOk("target", uid, now, 1500) then
        local box = ProjectALife.BlackBox
        local tx, ty = ZF.xyOf(target)
        local degrees = ZF.faceDegrees(shell, tx, ty)
        ZF.counts.target = ZF.counts.target + 1
        ZF.record(now, uid, "target", string.format("target tid=%s via=%s face=%s%s", box.targetId(target),
            tostring(via or "pick"), degrees ~= nil and string.format("%.0f", degrees) or "?",
            ZF.lowOf(target) and " low" or ""))
    end
    ZF.finish(began)
    return true
end

function ZF.noteGate(shell, target, kind, degrees, waitedMs, limit)
    if not ZF.active() then return false end
    local began = nowMs()
    local counts = ZF.counts
    local uid = ZF.uidOf(shell)
    if kind == "held" then
        counts.gateHeld = counts.gateHeld + 1
    elseif kind == "aligned" then
        counts.gateAligned = counts.gateAligned + 1
    else
        counts.gateTimeout = counts.gateTimeout + 1
    end
    if uid ~= nil and (kind ~= "held" or ZF.gapOk("gate", uid, began, ZF.settings.gateGapMs))
            and ZF.spend("gate", began) then
        local box = ProjectALife.BlackBox
        ZF.record(began, uid, "gate", string.format("gate %s err=%s limit=%s waited=%dms tid=%s", kind,
            degrees ~= nil and string.format("%.0f", degrees) or "?", tostring(limit),
            math.floor(tonumber(waitedMs) or 0), box.targetId(target)))
    end
    ZF.finish(began)
    return true
end

function ZF.noteSwing(actor, shell, target, mode, hit, degrees, now)
    if not ZF.active() then return false end
    local began = nowMs()
    now = now or began
    local counts = ZF.counts
    local uid = type(actor) == "table" and actor.uid or ZF.uidOf(shell)
    counts.swing = counts.swing + 1
    if mode == "shove" then counts.shove = counts.shove + 1
    elseif mode == "floor" then counts.floor = counts.floor + 1 end
    if hit == true then counts.hit = counts.hit + 1 else counts.miss = counts.miss + 1 end
    if degrees ~= nil then
        local bucket = ZF.bucketOf(degrees)
        ZF.hist[bucket] = ZF.hist[bucket] + 1
    end
    if uid ~= nil and ZF.spend("swing", now) then
        local box = ProjectALife.BlackBox
        local near, total, pressing = ZF.nearText(shell, now)
        local why = ZF.via[uid]
        ZF.record(now, uid, "swing", string.format("%s hit=%d err=%s tid=%s near=%d press=%d why=%s%s", mode,
            hit == true and 1 or 0, degrees ~= nil and string.format("%.0f", degrees) or "?", box.targetId(target),
            total, pressing, why ~= nil and why.via or "-", ZF.lowOf(target) and " low" or ""))
    end
    ZF.finish(began)
    return true
end

function ZF.noteRefused(reason)
    if not ZF.active() then return false end
    local key = tostring(reason)
    ZF.refused[key] = (ZF.refused[key] or 0) + 1
    return true
end

function ZF.noteBite(actor, zombie, kind, low, now)
    if not ZF.active() then return false end
    local began = nowMs()
    now = now or began
    local name = tostring(kind or "bite")
    ZF.counts.bite = ZF.counts.bite + 1
    ZF.biteKinds[name] = (ZF.biteKinds[name] or 0) + 1
    local uid = ZF.uidOf(actor)
    if uid ~= nil and ZF.spend("bite", now) then
        local box = ProjectALife.BlackBox
        local zx, zy = ZF.xyOf(zombie)
        local degrees = ZF.faceDegrees(actor, zx, zy)
        ZF.record(now, uid, "bite", string.format("bite %s zid=%s face=%s%s", name, box.targetId(zombie),
            degrees ~= nil and string.format("%.0f", degrees) or "?", low == true and " victim_down" or ""))
    end
    ZF.finish(began)
    return true
end

function ZF.noteBiteLanded(actor, zombie, remaining, outcome, now)
    if not ZF.active() then return false end
    local began = nowMs()
    now = now or began
    ZF.counts.biteLanded = ZF.counts.biteLanded + 1
    local uid = ZF.uidOf(actor)
    if uid ~= nil and ZF.spend("bite", now) then
        local box = ProjectALife.BlackBox
        ZF.record(now, uid, "bitehit", string.format("bite landed zid=%s left=%s outcome=%s", box.targetId(zombie),
            tonumber(remaining) ~= nil and string.format("%.1f", remaining) or "?", tostring(outcome or "hit")))
    end
    ZF.finish(began)
    return true
end

function ZF.noteDecision(shell, kind, detail)
    if not ZF.active() then return false end
    local began = nowMs()
    local uid = ZF.uidOf(shell)
    if uid ~= nil and ZF.spend("retreat", began) then
        ZF.counts.retreat = ZF.counts.retreat + 1
        ZF.record(began, uid, "decide", "decide " .. tostring(kind) .. " " .. tostring(detail or ""))
    end
    ZF.finish(began)
    return true
end

function ZF.noteCaptive(uid, event, detail)
    if not ZF.active() or uid == nil then return false end
    local began = nowMs()
    if ZF.spend("captive", began) then
        ZF.counts.captive = ZF.counts.captive + 1
        ZF.record(began, uid, "captive", "captive " .. tostring(event) .. " " .. tostring(detail or ""))
    end
    ZF.finish(began)
    return true
end

function ZF.noteNoise(shell, verdict)
    if not ZF.active() then return false end
    local began = nowMs()
    local uid = ZF.uidOf(shell)
    if uid == nil then return false end
    local row = ZF.noise[uid]
    if row == nil or began - row.lastMs > ZF.settings.noiseResetMs or began < row.lastMs then
        if row == nil then
            if ZF.noiseCount >= ZF.settings.noiseUids then ZF.noise, ZF.noiseCount = {}, 0 end
            ZF.noiseCount = ZF.noiseCount + 1
        end
        row = { firstMs = began, lastMs = began, emit = 0, merged = 0, coalesced = 0, capped = 0, shots = 0 }
        ZF.noise[uid] = row
    end
    row.lastMs = began
    row.shots = row.shots + 1
    if verdict == "emit" then
        row.emit = row.emit + 1
        ZF.counts.noiseEmit = ZF.counts.noiseEmit + 1
    else
        ZF.counts.noiseCoalesced = ZF.counts.noiseCoalesced + 1
        if verdict == "merged" then row.merged = row.merged + 1
        elseif verdict == "capped" then row.capped = row.capped + 1
        else row.coalesced = row.coalesced + 1 end
    end
    ZF.finish(began)
    return true
end

function ZF.noteZombieState(zombie, state, now)
    if not ZF.active() or zombie == nil then return false end
    local alert = string.sub(tostring(state), 1, 11) == "turnalerted"
    local was = ZF.lastAlert[zombie]
    local lab = ProjectALife.Experiments
    if alert or lab == nil or lab.enabled("audfix_a12_zfight_sweep") ~= true then
        ZF.lastAlert[zombie] = alert
    else
        ZF.lastAlert[zombie] = nil
    end
    if not alert or was == true then return false end
    local began = nowMs()
    now = now or began
    local row = ZF.alerts[zombie]
    ZF.counts.alert = ZF.counts.alert + 1
    if row == nil or now - row.lastMs > ZF.settings.alertWindowMs or now < row.lastMs then
        if row == nil then ZF.alertCount = ZF.alertCount + 1 end
        row = { firstMs = now, lastMs = now, n = 1 }
        ZF.alerts[zombie] = row
    else
        row.n = row.n + 1
        row.lastMs = now
        ZF.counts.alertReplay = ZF.counts.alertReplay + 1
    end
    ZF.finish(began)
    return true
end

function ZF.noteLunge(zombie, actor, flat, degrees, now)
    if not ZF.active() then return false end
    local began = nowMs()
    now = now or began
    local distance = math.sqrt(tonumber(flat) or 0)
    local far = ZF.settings.lungeFarTiles
    local bucket = 1
    if distance > far then bucket = 3 elseif distance > 3.5 then bucket = 2 end
    ZF.lungeBuckets[bucket] = ZF.lungeBuckets[bucket] + 1
    ZF.counts.lunge = ZF.counts.lunge + 1
    if bucket == 3 then ZF.counts.lungeFar = ZF.counts.lungeFar + 1 end
    if degrees ~= nil and degrees > 90 then ZF.counts.lungeOffAxis = ZF.counts.lungeOffAxis + 1 end
    local uid = ZF.uidOf(actor)
    if ZF.spend("lunge", now) then
        local box = ProjectALife.BlackBox
        ZF.record(now, uid or "-", "lunge", string.format("lunge zid=%s dist=%.1f angle=%s", box.targetId(zombie), distance,
            degrees ~= nil and string.format("%.0f", degrees) or "?"))
    end
    ZF.finish(began)
    return true
end

function ZF.noteAssign(zombie, actor, source, flat, now)
    if not ZF.active() then return false end
    local began = nowMs()
    now = now or began
    local name = tostring(source or "?")
    ZF.assignSources[name] = (ZF.assignSources[name] or 0) + 1
    ZF.counts.assign = ZF.counts.assign + 1
    local uid = ZF.uidOf(actor)
    if ZF.spend("assign", now) then
        local box = ProjectALife.BlackBox
        ZF.record(now, uid or "-", "assign", string.format("zombie target zid=%s reason=%s dist=%.1f", box.targetId(zombie), name,
            math.sqrt(tonumber(flat) or 0)))
    end
    ZF.finish(began)
    return true
end

function ZF.noiseLines(now, lines)
    local rows = {}
    for uid, row in pairs(ZF.noise) do
        if now - row.lastMs <= ZF.settings.noiseResetMs then rows[#rows + 1] = { uid = uid, row = row } end
    end
    table.sort(rows, function(a, b)
        if a.row.shots ~= b.row.shots then return a.row.shots > b.row.shots end
        return tostring(a.uid) < tostring(b.uid)
    end)
    local counts = ZF.counts
    lines[#lines + 1] = string.format("%s noise emitted=%d suppressed=%d uids=%d", ZF.marker, counts.noiseEmit,
        counts.noiseCoalesced, #rows)
    for index = 1, math.min(#rows, ZF.settings.noiseRows) do
        local row = rows[index].row
        local seconds = math.max(1, (row.lastMs - row.firstMs) / 1000)
        lines[#lines + 1] = string.format("%s noise uid=%s shots=%d emit=%d merged=%d coalesced=%d capped=%d shotsPerSec=%.1f emitPerSec=%.2f",
            ZF.marker, tostring(rows[index].uid), row.shots, row.emit, row.merged, row.coalesced, row.capped,
            row.shots / seconds, row.emit / seconds)
    end
end

function ZF.reactionLines(now, lines)
    local counts = ZF.counts
    local replaying, worst = 0, 0
    for _, row in pairs(ZF.alerts) do
        if now - row.lastMs <= ZF.settings.alertWindowMs and row.n > 1 then replaying = replaying + 1 end
        if row.n > worst then worst = row.n end
    end
    lines[#lines + 1] = string.format("%s zombieAlerts turnalerted=%d replays=%d replayingNow=%d worstPerZombie=%d", ZF.marker,
        counts.alert, counts.alertReplay, replaying, worst)
    local buckets = ZF.lungeBuckets
    local sources = {}
    for name, count in pairs(ZF.assignSources) do sources[#sources + 1] = name .. "=" .. tostring(count) end
    table.sort(sources)
    lines[#lines + 1] = string.format("%s lunges total=%d within3.5=%d to8=%d over8=%d offAxis=%d assigns=%d sources=%s", ZF.marker,
        counts.lunge, buckets[1], buckets[2], buckets[3], counts.lungeOffAxis, counts.assign,
        #sources > 0 and table.concat(sources, ",") or "none")
end

function ZF.countCorpses(x, y, z, radius)
    local cell = type(getCell) == "function" and getCell() or nil
    if cell == nil then return 0 end
    local total = 0
    local fx, fy = math.floor(x), math.floor(y)
    for dx = -radius, radius do
        for dy = -radius, radius do
            local square = cell:getGridSquare(fx + dx, fy + dy, z)
            if square ~= nil and square.getDeadBodys ~= nil then
                local list = square:getDeadBodys()
                if list ~= nil then total = total + list:size() end
            end
        end
    end
    return total
end

function ZF.corpseText(shell)
    local x, y = ZF.xyOf(shell)
    if x == nil then return "n/a" end
    local okZ, z = pcall(shell.getZ, shell)
    local ok, total = pcall(ZF.countCorpses, x, y, okZ and math.floor(tonumber(z) or 0) or 0, ZF.settings.corpseRadius)
    if not ok then return "n/a" end
    return tostring(total)
end

function ZF.captiveRows(now)
    local orders = ProjectALife.TalkOrders
    if orders == nil or type(orders.captiveRows) ~= "function" then return {} end
    local ok, rows = pcall(orders.captiveRows, now)
    if ok and type(rows) == "table" then return rows end
    return {}
end

function ZF.captiveLines(now, lines)
    local rows = ZF.captiveRows(now)
    local orders = ProjectALife.TalkOrders
    local metrics = type(orders) == "table" and type(orders.metrics) == "table" and orders.metrics or {}
    lines[#lines + 1] = ZF.marker .. " captives live=" .. tostring(#rows)
        .. " surrendered=" .. tostring(metrics.surrendered or 0) .. " released=" .. tostring(metrics.released or 0)
        .. " orphanReleased=" .. tostring(metrics.orphanReleased or 0)
        .. " captorGone=" .. tostring(metrics.captorGone or 0)
    for index = 1, math.min(#rows, 8) do
        local row = rows[index]
        lines[#lines + 1] = string.format("%s captive uid=%s kind=%s owner=%s heldFor=%ds left=%ds captorSeen=%ds",
            ZF.marker, tostring(row.uid), tostring(row.kind), tostring(row.owner),
            math.floor((tonumber(row.heldMs) or 0) / 1000), math.floor((tonumber(row.leftMs) or 0) / 1000),
            math.floor((tonumber(row.seenMs) or 0) / 1000))
    end
end

function ZF.shellText(shell, now)
    local uid = ZF.uidOf(shell)
    if uid == nil then return nil end
    local near, total, pressing = ZF.nearText(shell, now)
    if near == nil then return nil end
    local data = ProjectALife.BlackBox.dataOf(shell) or {}
    local tx, ty
    local decisions = ProjectALife.DecisionLoop
    local state = decisions ~= nil and type(decisions.states) == "table" and decisions.states[uid] or nil
    local threat = type(state) == "table" and state.threat or nil
    if threat ~= nil then tx, ty = ZF.xyOf(threat) end
    local degrees = ZF.faceDegrees(shell, tx, ty)
    local x, y = ZF.xyOf(shell)
    local why = ZF.via[uid]
    local hit = tonumber(data.ProjectALifeBiteUntilMs)
    return string.format("%s npc uid=%s pos=%s,%s phase=%s zombies=%d pressing=%d faceToTarget=%s targetVia=%s bitten=%s near=[%s]",
        ZF.marker, tostring(uid), x ~= nil and string.format("%.0f", x) or "?", y ~= nil and string.format("%.0f", y) or "?",
        tostring(data.ProjectALifeCombatPhase), total, pressing, degrees ~= nil and string.format("%.0f", degrees) or "-",
        why ~= nil and why.via or "-", tostring(hit ~= nil and hit > now), near), total
end

function ZF.eventLines(now, lines, uid, limit)
    local window = ZF.settings.windowMs
    local size = ZF.settings.ringSize
    local shown = 0
    for offset = 0, ZF.count - 1 do
        local index = ZF.head - offset
        if index < 1 then index = index + size end
        local slot = ZF.events[index]
        if slot == nil or slot.atMs == nil or now - slot.atMs > window then break end
        if uid == nil or slot.uid == uid then
            shown = shown + 1
            if shown > limit then break end
            lines[#lines + 1] = string.format("%s ev -%5dms uid=%s %s", ZF.marker, math.max(0, now - slot.atMs),
                tostring(slot.uid), slot.text)
        end
    end
    return shown
end

function ZF.summaryLines(now, lines)
    local counts, cost = ZF.counts, ZF.cost
    local combat = ProjectALife.Combat
    local faceOn, angle = "n/a", "n/a"
    if combat ~= nil and type(combat.faceBeforeSwing) == "function" then
        faceOn = tostring(combat.faceBeforeSwing())
        angle = tostring(combat.swingAngleDegrees())
    end
    lines[#lines + 1] = string.format("%s state window=%ds ring=%d/%d suppressed=%d cost calls=%d spentMs=%d maxMs=%d dumpMs=%d scans=%d",
        ZF.marker, math.floor(ZF.settings.windowMs / 1000), ZF.count, ZF.settings.ringSize, counts.suppressed,
        cost.calls, cost.spentMs, cost.maxMs, cost.dumpMs, cost.scans)
    lines[#lines + 1] = string.format("%s gate faceBeforeSwing=%s angle=%s held=%d aligned=%d timeout=%d", ZF.marker, faceOn,
        angle, counts.gateHeld, counts.gateAligned, counts.gateTimeout)
    local hist = ZF.hist
    lines[#lines + 1] = string.format("%s swings total=%d hit=%d miss=%d shove=%d floor=%d facingErr 0-15=%d 15-35=%d 35-60=%d 60-90=%d 90-135=%d 135+=%d",
        ZF.marker, counts.swing, counts.hit, counts.miss, counts.shove, counts.floor,
        hist[1], hist[2], hist[3], hist[4], hist[5], hist[6])
    local kinds = {}
    for name, count in pairs(ZF.biteKinds) do kinds[#kinds + 1] = name .. "=" .. tostring(count) end
    table.sort(kinds)
    lines[#lines + 1] = string.format("%s bites received=%d landed=%d kinds=%s retreats=%d", ZF.marker, counts.bite,
        counts.biteLanded, #kinds > 0 and table.concat(kinds, ",") or "none", counts.retreat)
    local attackAnim = ProjectALife.ZombieAttackAnim
    if attackAnim ~= nil then lines[#lines + 1] = ZF.marker .. " " .. attackAnim.qa() end
    local refused = {}
    for name, count in pairs(ZF.refused) do refused[#refused + 1] = name .. "=" .. tostring(count) end
    table.sort(refused)
    lines[#lines + 1] = string.format("%s swingRefused %s", ZF.marker, #refused > 0 and table.concat(refused, ",") or "none")
    ZF.noiseLines(now, lines)
    ZF.reactionLines(now, lines)
    local dir = ProjectALife.ZombieDir
    if dir ~= nil and type(dir.lines) == "function" then pcall(dir.lines, now, lines) end
end

function ZF.dumpLines(now)
    local began = nowMs()
    local lines = {}
    ZF.summaryLines(now, lines)
    local box = ProjectALife.BlackBox
    local rows, shown = 0, 0
    if box ~= nil and type(box.tracked) == "table" then
        local corpses = 0
        for shell in pairs(box.tracked) do
            rows = rows + 1
            if rows > ZF.settings.shellRows then break end
            local ok, text, total = pcall(ZF.shellText, shell, now)
            if ok and type(text) == "string" then
                shown = shown + 1
                if corpses < ZF.settings.corpseRows then
                    corpses = corpses + 1
                    text = text .. " corpses" .. tostring(ZF.settings.corpseRadius) .. "=" .. ZF.corpseText(shell)
                end
                lines[#lines + 1] = text
            end
        end
    end
    lines[#lines + 1] = string.format("%s npcsInFight=%d scanned=%d", ZF.marker, shown, math.min(rows, ZF.settings.shellRows))
    ZF.captiveLines(now, lines)
    local events = ZF.eventLines(now, lines, nil, ZF.settings.recentLines)
    lines[#lines + 1] = string.format("%s events shown=%d window=%ds", ZF.marker, events, math.floor(ZF.settings.windowMs / 1000))
    ZF.cost.dumpMs = ZF.cost.dumpMs + (nowMs() - began)
    return lines
end

function ZF.dumpText(now)
    local lines = ZF.dumpLines(now or nowMs())
    return table.concat(lines, "\n")
end

function ZF.shellLines(shell, now, lines)
    if not ZF.active() then return 0 end
    local uid = ZF.uidOf(shell)
    if uid == nil then return 0 end
    local text = ZF.shellText(shell, now)
    local added = 0
    if text ~= nil then
        lines[#lines + 1] = text
        added = 1
    end
    return added + ZF.eventLines(now, lines, uid, ZF.settings.shellRecent)
end

function ZF.minuteText(now)
    local counts = ZF.counts
    local base = ZF.minuteBase
    local fields = { "swing", "hit", "miss", "gateHeld", "gateTimeout", "bite", "biteLanded", "retreat", "captive",
        "noiseEmit", "noiseCoalesced", "alert", "alertReplay", "lunge", "lungeFar" }
    local parts, moved = {}, 0
    for index = 1, #fields do
        local name = fields[index]
        local delta = counts[name] - (base[name] or 0)
        base[name] = counts[name]
        if delta ~= 0 then moved = moved + 1 end
        parts[#parts + 1] = name .. "=" .. tostring(delta)
    end
    if moved == 0 then return nil end
    return ZF.marker .. " minute " .. table.concat(parts, " ") .. " ring=" .. tostring(ZF.count)
        .. " spentMs=" .. tostring(ZF.cost.spentMs)
end

function ZF.sweepAlerts(now)
    if type(now) ~= "number" then return 0 end
    local stale = {}
    for zombie, row in pairs(ZF.alerts) do
        if now - row.lastMs > 60000 or now < row.lastMs then stale[#stale + 1] = zombie end
    end
    for index = 1, #stale do
        ZF.alerts[stale[index]] = nil
        ZF.lastAlert[stale[index]] = nil
    end
    ZF.alertCount = math.max(0, ZF.alertCount - #stale)
    return #stale
end

function ZF.afterMinute(now)
    if not ZF.active() then return 0 end
    local lab = ProjectALife.Experiments
    if lab ~= nil and lab.enabled("audfix_a12_zfight_sweep") == true then ZF.sweepAlerts(now) end
    local text = ZF.minuteText(now)
    if text == nil then return 0 end
    print(text)
    return 1
end

return ZF
