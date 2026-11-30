ProjectALife = ProjectALife or {}

local BBC = {
    marker = "[ALIFE-BBC]",
    version = 1,
    data = {
        npcCap = 12,
        journalSlots = 12,
        journalUids = 64,
        journalIdleMs = 600000,
        sectionBytes = 40000,
        lineChars = 420,
        threatRadius = 12,
        nearRows = 4,
        enemyRows = 3,
        traceRows = 3,
        traceScan = 1600,
        traceKeep = 120,
        traceStaleMs = 6000,
        damageWindowMs = 60000,
        damageRows = 6,
        stampRows = 10,
        ledgerRows = 4,
        scalarRows = 14,
        snapshotTraceRows = 160,
        rowsEveryMs = 10000,
        standMs = 3000,
        standMeleeMs = 6000,
        standTiles = 4,
        retreatFullHp = 90,
        stuckMs = 5000,
        abortFreshMs = 20000,
        noShotMs = 5000,
        noShotTiles = 14,
        pendingPathMs = 2500,
        flapMs = 8000,
        flapCount = 8,
        pingMs = 6000,
        pingCount = 3,
        minuteKeep = 3,
        nearerSlack = 1,
    },
    prefixes = { "combat", "stance", "bravery", "earlyfix", "clearmod", "towerwar", "floor", "caution", "blackbox2",
        "breach", "flank", "push", "retreat", "withdraw" },
    modules = { "Combat", "CombatLife", "CombatStart", "CombatManeuver", "CombatAlive", "CombatFlow", "CombatNear",
        "FloorFire", "FloorSeek", "StanceDriver", "StancePolicy", "StanceBound", "ShoveResist", "Bravery", "EarlyFight",
        "Caution", "ClearMod", "Suppression", "ModuleWithdraw", "FlankPlan", "PushPlan", "GunDiscipline", "MeleeSlots",
        "HoldAngle", "CombatRecorder", "ModuleFear", "ModuleGunFear", "ModuleHordeRetreat", "Survival" },
    stillOkPhases = { windup = true, recovery = true, reload = true, reload_rack = true, draw = true, draw_reach = true,
        switch = true, unjam = true, jammed = true, cycle_action = true, land = true },
    abortWords = { combat_approach_stuck = true, combat_line_blocked = true, unreachable = true },
    journal = {},
    journalCount = 0,
    idMemo = setmetatable({}, { __mode = "k" }),
    minutes = {},
    lastSnap = nil,
    rowsAt = -1000000000,
    rowsLast = nil,
    errors = 0,
    lastError = nil,
}
ProjectALife.BlackBoxCombat = BBC

function BBC.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function BBC.journalOn()
    local sd = ProjectALife.ServerDiag
    if sd ~= nil and sd.quiet() == true then return false end
    return BBC.on("blackbox2_journal")
end

function BBC.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function BBC.s(value)
    if value == nil then return "-" end
    return tostring(value)
end

function BBC.n(value, digits)
    local number = tonumber(value)
    if number == nil then return "?" end
    if digits == 0 then return tostring(math.floor(number + 0.5)) end
    return string.format("%.1f", number)
end

function BBC.rel(now, stamp)
    local at = tonumber(stamp)
    if at == nil then return "-" end
    if at > now then return "+" .. math.floor(at - now) end
    return "-" .. math.floor(now - at)
end

function BBC.seconds(ms)
    local number = tonumber(ms)
    if number == nil then return "?" end
    return string.format("%.1f", number / 1000)
end

function BBC.fail(where, err)
    BBC.errors = BBC.errors + 1
    BBC.lastError = tostring(where) .. ":" .. string.sub(tostring(err), 1, 120)
end

function BBC.box()
    return ProjectALife.BlackBox
end

function BBC.dataOf(shell)
    local box = ProjectALife.BlackBox
    if box ~= nil and type(box.dataOf) == "function" then return box.dataOf(shell) end
    if shell == nil or type(shell.getModData) ~= "function" then return nil end
    local data = shell:getModData()
    if type(data) == "table" then return data end
    return nil
end

function BBC.xyz(body)
    if body == nil or type(body.getX) ~= "function" or type(body.getY) ~= "function" then return nil end
    local z = 0
    if type(body.getZ) == "function" then z = tonumber(body:getZ()) or 0 end
    return tonumber(body:getX()), tonumber(body:getY()), z
end

function BBC.coreOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function BBC.idOf(body)
    if body == nil then return "-" end
    local memo = BBC.idMemo[body]
    if memo ~= nil then return memo end
    local id
    local box = ProjectALife.BlackBox
    local uid = box ~= nil and type(box.shellUid) == "function" and box.shellUid(body) or nil
    if type(uid) == "string" then
        id = "a" .. string.sub(uid, -6)
    elseif type(body.getID) == "function" then
        local number = tonumber(body:getID())
        if number ~= nil then id = tostring(math.floor(number)) end
    end
    id = id or "?"
    if not BBC.coreOn("core_bbc_idmemo_cap") then
        BBC.idMemo[body] = id
        return id
    end
    if (BBC.idMemoSize or 0) >= 256 then BBC.idMemo, BBC.idMemoSize = {}, 0 end
    BBC.idMemo[body] = id
    BBC.idMemoSize = (BBC.idMemoSize or 0) + 1
    return id
end

function BBC.entry(uid, now)
    local j = BBC.journal[uid]
    if j ~= nil then
        j.lastAt = now
        return j
    end
    if BBC.journalCount >= BBC.data.journalUids then BBC.prune(now) end
    j = { head = 0, count = 0, lastAt = now, ring = {} }
    BBC.journal[uid] = j
    BBC.journalCount = BBC.journalCount + 1
    return j
end

function BBC.prune(now)
    local drop, count, oldestUid, oldestAt = {}, 0, nil, nil
    for uid, j in pairs(BBC.journal) do
        if now - j.lastAt > BBC.data.journalIdleMs then
            drop[#drop + 1] = uid
        else
            count = count + 1
            if oldestAt == nil or j.lastAt < oldestAt then oldestUid, oldestAt = uid, j.lastAt end
        end
    end
    for index = 1, #drop do BBC.journal[drop[index]] = nil end
    if count >= BBC.data.journalUids and oldestUid ~= nil then
        BBC.journal[oldestUid] = nil
        count = count - 1
    end
    BBC.journalCount = count
end

function BBC.push(j, now, kind, a, b, c)
    local size = BBC.data.journalSlots
    local head = j.head + 1
    if head > size then head = 1 end
    j.head = head
    local slot = j.ring[head]
    if slot == nil then
        slot = {}
        j.ring[head] = slot
    end
    slot.atMs, slot.kind, slot.a, slot.b, slot.c = now, kind, a, b, c
    if j.count < size then j.count = j.count + 1 end
end

function BBC.noteDecision(uid, now, choice, reason, threat, kind)
    if uid == nil or not BBC.journalOn() then return end
    local target = threat ~= nil and BBC.idOf(threat) or "-"
    local j = BBC.journal[uid]
    if j ~= nil and j.dChoice == choice and j.dReason == reason and j.dTarget == target then return end
    j = j or BBC.entry(uid, now)
    j.lastAt = now
    if j.dTarget ~= nil and j.dTarget ~= target and j.dChoice == choice and j.dReason == reason then
        BBC.push(j, now, "target", j.dTarget, target, kind)
    else
        BBC.push(j, now, "decide", choice, reason, target .. ":" .. BBC.s(kind))
    end
    j.dChoice, j.dReason, j.dTarget = choice, reason, target
end

function BBC.noteState(uid, kind, intent, reason)
    if uid == nil or not BBC.journalOn() then return end
    local j = BBC.journal[uid]
    if j ~= nil and j.sKind == kind and j.sIntent == intent and j.sReason == reason then return end
    local now = BBC.nowMs()
    j = j or BBC.entry(uid, now)
    j.lastAt = now
    BBC.push(j, now, "state", kind, intent, reason)
    j.sKind, j.sIntent, j.sReason = kind, intent, reason
end

function BBC.notePhase(uid, phase, tactic, distance)
    if uid == nil or not BBC.journalOn() then return end
    local now = BBC.nowMs()
    local j = BBC.journal[uid] or BBC.entry(uid, now)
    j.lastAt = now
    BBC.push(j, now, "phase", phase, tactic, distance)
end

function BBC.noteRetreat(uid, reason, distance)
    if uid == nil or not BBC.journalOn() then return end
    local now = BBC.nowMs()
    local j = BBC.journal[uid] or BBC.entry(uid, now)
    j.lastAt = now
    BBC.push(j, now, "retreat", reason, distance, nil)
end

function BBC.noteAbort(uid, reason, distance)
    if uid == nil or not BBC.journalOn() then return end
    local now = BBC.nowMs()
    local j = BBC.journal[uid] or BBC.entry(uid, now)
    j.lastAt = now
    BBC.push(j, now, "abort", reason, distance, nil)
end

function BBC.journalText(slot, now)
    local ago = "-" .. math.floor(now - slot.atMs) .. "ms"
    local kind = slot.kind
    if kind == "decide" then
        return ago .. " decide " .. BBC.s(slot.a) .. "/" .. BBC.s(slot.b) .. " tgt=" .. BBC.s(slot.c)
    elseif kind == "target" then
        return ago .. " target " .. BBC.s(slot.a) .. "->" .. BBC.s(slot.b) .. " kind=" .. BBC.s(slot.c)
    elseif kind == "state" then
        return ago .. " state " .. BBC.s(slot.a) .. "/" .. BBC.s(slot.b) .. (slot.c ~= nil and (" why=" .. tostring(slot.c)) or "")
    elseif kind == "phase" then
        return ago .. " phase " .. BBC.s(slot.a) .. " tac=" .. BBC.s(slot.b) .. " d=" .. BBC.n(slot.c)
    elseif kind == "retreat" then
        return ago .. " retreat reason=" .. BBC.s(slot.a) .. " away=" .. BBC.n(slot.b)
    elseif kind == "abort" then
        return ago .. " abort reason=" .. BBC.s(slot.a) .. " d=" .. BBC.n(slot.b)
    end
    return ago .. " " .. BBC.s(kind)
end

function BBC.journalOrder(uid)
    local j = BBC.journal[uid]
    local list = {}
    if j == nil then return list, j end
    local size = BBC.data.journalSlots
    for offset = 0, j.count - 1 do
        local index = j.head - offset
        if index < 1 then index = index + size end
        local slot = j.ring[index]
        if slot ~= nil and slot.atMs ~= nil then list[#list + 1] = slot end
    end
    return list, j
end

function BBC.flat(module)
    for _, key in ipairs({ "metrics", "m", "counts", "stats" }) do
        local source = module[key]
        if type(source) == "table" then
            local out = {}
            for name, value in pairs(source) do
                if type(name) == "string" and type(value) == "number" then out[name] = value end
            end
            return out
        end
    end
    return nil
end

function BBC.sampleModules()
    local all = {}
    for _, name in ipairs(BBC.modules) do
        local module = ProjectALife[name]
        if type(module) == "table" then
            local flat = BBC.flat(module)
            if flat ~= nil then all[name] = flat end
        end
    end
    return all
end

function BBC.afterMinute(now)
    if not BBC.on("blackbox2_combat") then return end
    local list = BBC.minutes
    list[#list + 1] = { atMs = now, mods = BBC.sampleModules() }
    if #list > BBC.data.minuteKeep then table.remove(list, 1) end
end

function BBC.baseline(now)
    local list = BBC.minutes
    if list[1] ~= nil then return list[1].mods, now - list[1].atMs, "minutes" end
    if BBC.lastSnap ~= nil then return BBC.lastSnap.mods, now - BBC.lastSnap.atMs, "snapshot" end
    return nil, nil, "total"
end

function BBC.modLines(now, add)
    local current = BBC.sampleModules()
    local base, window, source = BBC.baseline(now)
    local parts, absent = {}, {}
    for _, name in ipairs(BBC.modules) do
        local flat = current[name]
        if flat == nil then
            absent[#absent + 1] = name
        else
            local before = base ~= nil and base[name] or nil
            local keys, sum = {}, 0
            for key, value in pairs(flat) do
                local delta = value - ((before ~= nil and before[key]) or 0)
                if delta > 0 then
                    keys[#keys + 1] = { key = key, delta = delta }
                    sum = sum + delta
                end
            end
            table.sort(keys, function(a, b)
                if a.delta ~= b.delta then return a.delta > b.delta end
                return a.key < b.key
            end)
            if sum <= 0 then
                parts[#parts + 1] = name .. ":idle"
            else
                local top = {}
                for index = 1, math.min(4, #keys) do top[index] = keys[index].key .. "+" .. BBC.n(keys[index].delta, 0) end
                parts[#parts + 1] = name .. ":+" .. BBC.n(sum, 0) .. "{" .. table.concat(top, ",") .. "}"
            end
        end
    end
    add(BBC.marker .. " mods window=" .. (window ~= nil and (math.floor(window) .. "ms") or "total")
        .. " from=" .. source .. " " .. table.concat(parts, " "))
    if #absent > 0 then
        local shown = {}
        for index = 1, math.min(12, #absent) do shown[index] = absent[index] end
        add(BBC.marker .. " mods absent=" .. #absent .. ":" .. table.concat(shown, ",") .. (#absent > 12 and ",..." or ""))
    end
    BBC.lastSnap = { atMs = now, mods = current }
end

function BBC.watched(name)
    for _, prefix in ipairs(BBC.prefixes) do
        if string.sub(name, 1, #prefix) == prefix then return true end
    end
    return false
end

function BBC.rowsText()
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.list) ~= "function" then return nil end
    if type(lab.features) == "table" and type(lab.enabled) == "function" and lab.enabled("perf3_rec_rows") == true then
        local names, features = {}, lab.features
        for name in pairs(features) do
            if type(name) == "string" and BBC.watched(name) then names[#names + 1] = name end
        end
        table.sort(names)
        for index = 1, #names do
            local name = names[index]
            names[index] = name .. ":" .. (features[name].enabled == true and 1 or 0)
        end
        return table.concat(names, ",")
    end
    local parts = {}
    for _, row in ipairs(lab.list()) do
        if BBC.watched(row.name) then parts[#parts + 1] = row.name .. ":" .. (row.enabled and 1 or 0) end
    end
    return table.concat(parts, ",")
end

function BBC.headerTail()
    if not BBC.on("blackbox2_tags") then return "" end
    local text = BBC.rowsText()
    if text == nil then return "" end
    BBC.rowsLast = text
    return " rows=" .. text
end

function BBC.rowsNote(rec, clock)
    if not BBC.on("blackbox2_tags") then return end
    if clock - BBC.rowsAt < BBC.data.rowsEveryMs then return end
    BBC.rowsAt = clock
    local text = BBC.rowsText()
    if text == nil or text == BBC.rowsLast then return end
    BBC.rowsLast = text
    rec.push("ROWS T" .. tostring(clock - (rec.skew or 0) - (rec.startAt or 0)) .. " " .. text)
end

function BBC.rowTags(shell, target, now)
    if not BBC.on("blackbox2_tags") then return nil end
    local data = BBC.dataOf(shell)
    if data == nil then return nil end
    local text = "pa=" .. (data.ProjectALifePathActive == true and 1 or 0) .. " tg=" .. BBC.idOf(target)
    local reason = data.ProjectALifeCombatAbortReason
    if reason ~= nil and (tonumber(data.ProjectALifeCombatAbortUntilMs) or 0) > now then
        text = text .. " ab=" .. tostring(reason)
    end
    local withdraw = ProjectALife.ModuleWithdraw
    local plans = withdraw ~= nil and type(withdraw.plans) == "table" and withdraw.plans or nil
    local plan = plans ~= nil and data.ProjectALifeUID ~= nil and plans[data.ProjectALifeUID] or nil
    if type(plan) == "table" and plan.reason ~= nil and now < (tonumber(plan.untilMs) or -1e12) then
        text = text .. " wd=" .. tostring(plan.reason)
    end
    return text
end

function BBC.players()
    local locator = ProjectALife.PlayerLocator
    if locator ~= nil and type(locator.list) == "function" then
        local ok, list = pcall(locator.list)
        if ok and type(list) == "table" and list[1] ~= nil then return list end
    end
    local list = {}
    if type(getSpecificPlayer) == "function" then
        local player = getSpecificPlayer(0)
        if player ~= nil then list[1] = player end
    end
    return list
end

function BBC.liveShell(shell)
    if shell == nil then return false end
    if type(shell.isDead) == "function" and shell:isDead() == true then return false end
    return true
end

function BBC.gather(now)
    local found, seen = {}, {}
    local players = BBC.players()
    local function addShell(shell)
        if shell == nil or seen[shell] ~= nil or not BBC.liveShell(shell) then return end
        local data = BBC.dataOf(shell)
        local uid = data ~= nil and data.ProjectALifeUID or nil
        if type(uid) ~= "string" then return end
        seen[shell] = true
        local x, y, z = BBC.xyz(shell)
        if x == nil then return end
        local best
        for index = 1, #players do
            local px, py = BBC.xyz(players[index])
            if px ~= nil then
                local d2 = (px - x) ^ 2 + (py - y) ^ 2
                if best == nil or d2 < best then best = d2 end
            end
        end
        local aim = type(ProjectALife.Combat) == "table" and type(ProjectALife.Combat.aimState) == "table"
            and ProjectALife.Combat.aimState[shell] or nil
        local kind = data.ProjectALifeBehaviorState
        local fighting = aim ~= nil or kind == "combat" or kind == "retreat" or kind == "recovering"
        found[#found + 1] = { shell = shell, data = data, uid = uid, x = x, y = y, z = z,
            pd = best ~= nil and math.sqrt(best) or 1e9, combat = fighting }
    end
    local executor = ProjectALife.Executor
    if executor ~= nil and type(executor.executed) == "table" then
        for _, entry in pairs(executor.executed) do
            if type(entry) == "table" then addShell(entry.shell) end
        end
    end
    local watchdog = ProjectALife.Watchdog
    local experiments = ProjectALife.Experiments
    if watchdog ~= nil and type(watchdog.bindings) == "table"
            and (experiments == nil or type(experiments.enabled) ~= "function" or experiments.enabled("ghsync_snapshot_sp")) then
        for _, binding in pairs(watchdog.bindings) do
            if type(binding) == "table" then addShell(binding.shell) end
        end
    end
    local box = ProjectALife.BlackBox
    if box ~= nil and type(box.tracked) == "table" then
        for shell in pairs(box.tracked) do addShell(shell) end
    end
    table.sort(found, function(a, b)
        if a.combat ~= b.combat then return a.combat end
        if a.pd ~= b.pd then return a.pd < b.pd end
        return a.uid < b.uid
    end)
    return found
end

function BBC.traceRows(wanted)
    local rec = ProjectALife.CombatRecorder
    local out = {}
    if rec == nil or type(rec.ring) ~= "table" or type(rec.seq) ~= "number" or type(rec.ringCap) ~= "number" then
        return out, 0
    end
    local low = math.max(1, rec.seq - rec.ringCap + 1, rec.seq - BBC.data.traceScan + 1)
    local scanned = 0
    for seq = rec.seq, low, -1 do
        local line = rec.ring[seq % rec.ringCap + 1]
        scanned = scanned + 1
        if type(line) == "string" then
            local short = string.match(line, " u=(%S+) ")
            if short ~= nil and wanted[short] ~= nil and string.find(line, " FIGHT ", 1, true) == nil then
                local list = out[short]
                if list == nil then
                    list = {}
                    out[short] = list
                end
                if #list < BBC.data.traceKeep then list[#list + 1] = line end
            end
        end
    end
    return out, scanned
end

function BBC.field(line, key)
    return string.match(line, " " .. key .. "=(%S+)")
end

function BBC.stampOf(line)
    return tonumber(string.match(line, "^T(%d+)"))
end

function BBC.traceNow(rec)
    if rec == nil or rec.startAt == nil or type(rec.clock) ~= "function" then return nil end
    return rec.clock() - (rec.skew or 0) - rec.startAt
end

function BBC.rowFacts(rows, nowT)
    local f = { count = #rows, hits = {} }
    local first = rows[1]
    if first == nil then return f end
    local t0 = BBC.stampOf(first)
    f.t0 = t0
    f.age = nowT ~= nil and t0 ~= nil and (nowT - t0) or nil
    f.stale = f.age ~= nil and f.age > BBC.data.traceStaleMs
    f.phase, f.tactic, f.why = BBC.field(first, "ph"), BBC.field(first, "tac"), BBC.field(first, "why")
    f.dist, f.mv, f.ln, f.vis = tonumber(BBC.field(first, "d")), BBC.field(first, "mv"), BBC.field(first, "ln"), BBC.field(first, "vis")
    f.ammo, f.hp, f.wc = tonumber(BBC.field(first, "am")), tonumber(BBC.field(first, "hp")), BBC.field(first, "wc")
    f.stn, f.int, f.tk = BBC.field(first, "stn"), BBC.field(first, "int"), BBC.field(first, "tk")
    local oldest = t0
    for index = 1, #rows do
        local row = rows[index]
        if BBC.field(row, "mv") ~= "0" then break end
        oldest = BBC.stampOf(row) or oldest
    end
    f.stillMs = t0 ~= nil and oldest ~= nil and (t0 - oldest) or 0
    local idle = t0
    for index = 1, #rows do
        local row = rows[index]
        local ammo = tonumber(BBC.field(row, "am"))
        if string.find(row, " shots=", 1, true) ~= nil or (f.ammo ~= nil and ammo ~= nil and ammo ~= f.ammo) then break end
        idle = BBC.stampOf(row) or idle
    end
    f.shotsIdleMs = t0 ~= nil and idle ~= nil and (t0 - idle) or 0
    local events = {}
    for index = #rows - 1, 1, -1 do
        local older, newer = rows[index + 1], rows[index]
        local before, after = tonumber(BBC.field(older, "hp")), tonumber(BBC.field(newer, "hp"))
        local at = BBC.stampOf(newer)
        if before ~= nil and after ~= nil and after < before and at ~= nil
                and (nowT == nil or nowT - at <= BBC.data.damageWindowMs) then
            events[#events + 1] = { at = at, drop = before - after, dist = tonumber(BBC.field(older, "d")),
                phase = BBC.field(older, "ph"), moving = BBC.field(older, "mv") }
        end
    end
    f.hits = events
    return f
end

function BBC.threatScan(info, now, ctx)
    local t = { z3 = 0, z6 = 0, z12 = 0, allies = 0, near = {}, enemies = {}, scanned = 0 }
    local perception = ProjectALife.Perception
    if perception == nil or type(perception.snapshotFor) ~= "function" then return t end
    local snapshot = ctx.snapshot
    if snapshot == nil then
        local ok, value = pcall(perception.snapshotFor, now)
        snapshot = ok and type(value) == "table" and value or false
        ctx.snapshot = snapshot
    end
    if snapshot == false then return t end
    local radius = BBC.data.threatRadius
    local limit = radius * radius
    local x, y, z = info.x, info.y, info.z
    local bodies = type(snapshot.bodies) == "table" and snapshot.bodies or {}
    local rowsMax = BBC.data.nearRows
    for index = 1, #bodies do
        local row = bodies[index]
        local bx, by, bz = row.x, row.y, row.z
        if type(bx) == "number" and type(by) == "number" and math.abs((bz or 0) - z) < 1 then
            local flat = (bx - x) ^ 2 + (by - y) ^ 2
            if flat <= limit then
                t.scanned = t.scanned + 1
                t.z12 = t.z12 + 1
                if flat <= 36 then t.z6 = t.z6 + 1 end
                if flat <= 9 then t.z3 = t.z3 + 1 end
                local list = t.near
                local at = #list + 1
                if at <= rowsMax or flat < list[#list].flat then
                    if at > rowsMax then at = rowsMax end
                    list[at] = { flat = flat, body = row.body, x = bx, y = by }
                    while at > 1 and list[at - 1].flat > list[at].flat do
                        list[at - 1], list[at] = list[at], list[at - 1]
                        at = at - 1
                    end
                end
            end
        end
    end
    local combat = ProjectALife.Combat
    local actor = info.actor
    local actors = type(snapshot.actors) == "table" and snapshot.actors or {}
    local function classify(body, bx, by)
        local flat = (bx - x) ^ 2 + (by - y) ^ 2
        if flat > limit then return end
        local hostile = false
        if actor ~= nil and combat ~= nil and type(combat.hostileToActor) == "function" then
            hostile = combat.hostileToActor(actor, body, info.shell) == true
        end
        if hostile then
            local list = t.enemies
            if #list < BBC.data.enemyRows then
                list[#list + 1] = { flat = flat, body = body }
                table.sort(list, function(a, b) return a.flat < b.flat end)
            elseif flat < list[#list].flat then
                list[#list] = { flat = flat, body = body }
                table.sort(list, function(a, b) return a.flat < b.flat end)
            end
        elseif flat <= 36 then
            t.allies = t.allies + 1
        end
    end
    for index = 1, #actors do
        local row = actors[index]
        if row.body ~= info.shell and type(row.x) == "number" and type(row.y) == "number"
                and math.abs((row.z or 0) - z) < 1 and actor ~= nil then
            classify(row.body, row.x, row.y)
        end
    end
    for _, player in ipairs(ctx.players) do
        local px, py, pz = BBC.xyz(player)
        if px ~= nil and math.abs(pz - z) < 1 then classify(player, px, py) end
    end
    return t
end

function BBC.zombieMode(body, shell)
    local zfight = ProjectALife.ZFight
    local mode = zfight ~= nil and type(zfight.engagementOf) == "function" and zfight.engagementOf(body, shell) or nil
    local low = zfight ~= nil and type(zfight.lowOf) == "function" and zfight.lowOf(body) == true
    return (low and ":low" or "") .. (mode ~= nil and (":" .. tostring(mode)) or "")
end

function BBC.isStamp(key)
    return string.sub(key, -7) == "UntilMs" or string.sub(key, -4) == "AtMs" or string.sub(key, -7) == "SinceMs"
end

function BBC.scalars(source, now, limit)
    if type(source) ~= "table" then return "-" end
    local keys = {}
    for key, value in pairs(source) do
        local kind = type(value)
        if type(key) == "string" and (kind == "number" or kind == "boolean" or kind == "string") then keys[#keys + 1] = key end
    end
    table.sort(keys)
    local parts = {}
    for index = 1, math.min(limit, #keys) do
        local key = keys[index]
        local value = source[key]
        if type(value) == "number" then
            if BBC.isStamp(key) then value = BBC.rel(now, value) else value = BBC.n(value) end
        end
        parts[index] = key .. "=" .. string.sub(tostring(value), 1, 40)
    end
    if #keys > limit then parts[#parts + 1] = "+" .. (#keys - limit) end
    return #parts > 0 and table.concat(parts, " ") or "-"
end

function BBC.stamps(data, now)
    local list = {}
    for key, value in pairs(data) do
        if type(key) == "string" and type(value) == "number" and BBC.isStamp(key) then
            local short = string.gsub(key, "^ProjectALife", "")
            if string.sub(short, -7) == "UntilMs" and value > now then
                list[#list + 1] = { name = short, left = value - now }
            elseif string.sub(short, -4) == "AtMs" and now - value >= 0 and now - value <= 5000 then
                list[#list + 1] = { name = short, left = value - now }
            end
        end
    end
    table.sort(list, function(a, b)
        if (a.left > 0) ~= (b.left > 0) then return a.left > 0 end
        return a.name < b.name
    end)
    local parts = {}
    for index = 1, math.min(BBC.data.stampRows, #list) do
        local row = list[index]
        parts[index] = row.name .. (row.left > 0 and ("+" .. math.floor(row.left)) or tostring(math.floor(row.left)))
    end
    if #list > BBC.data.stampRows then parts[#parts + 1] = "+" .. (#list - BBC.data.stampRows) .. "more" end
    return #parts > 0 and table.concat(parts, " ") or "none"
end

function BBC.ledgerIndex()
    local ledger = ProjectALife.ActionLedger
    local index, total = {}, 0
    if ledger == nil or type(ledger.order) ~= "table" or type(ledger.entries) ~= "table" then return index, 0, ledger end
    for position = 1, #ledger.order do
        local action = ledger.entries[ledger.order[position]]
        if type(action) == "table" and type(action.uid) == "string" then
            total = total + 1
            local list = index[action.uid]
            if list == nil then
                list = {}
                index[action.uid] = list
            end
            list[#list + 1] = action
        end
    end
    return index, total, ledger
end

function BBC.ledgerLine(action, now)
    local id = string.sub(tostring(action.operationId), -14)
    local text = "op=" .. BBC.s(action.kind) .. " id=" .. id .. " st=" .. BBC.s(action.status)
        .. " age=" .. BBC.n(now - (tonumber(action.startedAtMs) or now), 0)
    if action.status == "running" then
        text = text .. " ttl=" .. BBC.n((tonumber(action.deadlineAtMs) or now) - now, 0)
    else
        text = text .. " ended=" .. BBC.n(now - (tonumber(action.finishedAtMs) or now), 0) .. "ms_ago res=" .. BBC.s(action.result)
    end
    text = text .. " rec=" .. BBC.s(action.recoveryAttempts) .. "/" .. BBC.s(action.maximumRecoveries)
    if action.phase ~= nil then text = text .. " ph=" .. tostring(action.phase) end
    if action.tactic ~= nil then text = text .. " tac=" .. tostring(action.tactic) end
    if action.pace ~= nil then text = text .. " pace=" .. tostring(action.pace) end
    if action.abortReason ~= nil then text = text .. " abort=" .. tostring(action.abortReason) end
    if type(action.target) == "table" and type(action.target.x) == "number" then
        text = text .. " goal=" .. BBC.n(action.target.x) .. "," .. BBC.n(action.target.y)
    end
    if action.lastError ~= nil then text = text .. " err=" .. string.sub(tostring(action.lastError), 1, 60) end
    return text
end

function BBC.groupIndex(infos)
    local wanted, groups = {}, {}
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.peek) ~= "function" then return groups end
    for _, info in ipairs(infos) do
        local actor = registry.peek(info.uid)
        info.actor = actor
        local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
        local gid = memory ~= nil and (memory.groupId or memory.squadId) or nil
        info.gid = gid
        if gid ~= nil then wanted[gid] = true end
    end
    if type(registry.each) ~= "function" then return groups end
    registry.each(function(record)
        local memory = type(record.memory) == "table" and record.memory or nil
        local gid = memory ~= nil and (memory.groupId or memory.squadId) or nil
        if gid ~= nil and wanted[gid] == true then
            local group = groups[gid]
            if group == nil then
                group = { n = 0, active = 0, list = {} }
                groups[gid] = group
            end
            group.n = group.n + 1
            if record.lifecycle == "active" then group.active = group.active + 1 end
            if memory.conduct == "leader" then group.leader = record.uid end
            group.list[#group.list + 1] = record
        end
        return false
    end)
    return groups
end

function BBC.weaponOf(shell)
    if type(shell.getPrimaryHandItem) ~= "function" then return nil end
    return shell:getPrimaryHandItem()
end

function BBC.facts(info, now, ctx, traces)
    local f = { uid = info.uid, short = string.sub(info.uid, -6), data = info.data }
    local data, shell = info.data, info.shell
    local actor = info.actor
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or {}
    f.faction = type(actor) == "table" and actor.factionId or nil
    f.profile = type(actor) == "table" and actor.profileId or nil
    f.conduct = memory.conduct
    f.gid = info.gid
    local weapon = BBC.weaponOf(shell)
    local rec = ProjectALife.CombatRecorder
    f.wc = rec ~= nil and type(rec.weaponClass) == "function" and rec.weaponClass(weapon) or "?"
    f.melee = f.wc == "melee" or f.wc == "unarmed"
    local combat = ProjectALife.Combat
    f.ammo = -1
    if not f.melee and combat ~= nil and type(combat.currentAmmo) == "function" and weapon ~= nil then
        f.ammo = tonumber(combat.currentAmmo(weapon)) or -1
    end
    f.hpPct = rec ~= nil and type(rec.healthOf) == "function" and rec.healthOf(shell) or -1
    f.hp = type(shell.getHealth) == "function" and tonumber(shell:getHealth()) or nil
    f.hpMax = tonumber(data.ProjectALifeMaximumHealth)
    local loop = ProjectALife.DecisionLoop
    local state = loop ~= nil and type(loop.states) == "table" and loop.states[info.uid] or nil
    f.state = type(state) == "table" and state or nil
    f.engage = memory.engagementDecision
    f.engageReason = memory.engagementReason
    f.facts = type(memory.engagementFacts) == "table" and memory.engagementFacts or nil
    f.phase, f.tactic = data.ProjectALifeCombatPhase, data.ProjectALifeTacticalRole
    f.beh, f.intent = data.ProjectALifeBehaviorState, data.ProjectALifeBehaviorIntent
    local rows = traces[f.short] or {}
    f.rows = rows
    f.trace = BBC.rowFacts(rows, ctx.traceNow)
    local tr = f.trace
    f.stillMs = tr.stale and 0 or (tr.stillMs or 0)
    local box = ProjectALife.BlackBox
    local entry = box ~= nil and type(box.tracked) == "table" and box.tracked[shell] or nil
    if entry ~= nil and entry.lastMoveAtMs ~= nil then
        f.stillMs = math.max(f.stillMs, now - entry.lastMoveAtMs)
        f.tracked = true
    end
    f.shotsIdleMs = tr.stale and 0 or (tr.shotsIdleMs or 0)
    f.threat = BBC.threatScan(info, now, ctx)
    local nearest = f.threat.near[1]
    f.nearestZ = nearest ~= nil and math.sqrt(nearest.flat) or nil
    local enemy = f.threat.enemies[1]
    f.nearestEnemy = enemy ~= nil and math.sqrt(enemy.flat) or nil
    local threatBody = f.state ~= nil and f.state.threat or nil
    local tx, ty, tkind, tbody, seenAt, remembered
    if box ~= nil and type(box.hostileOf) == "function" then tx, ty, tkind, tbody, seenAt, remembered = box.hostileOf(data) end
    if threatBody == nil then threatBody = tbody end
    f.target = threatBody
    if threatBody ~= nil then
        local bx, by = BBC.xyz(threatBody)
        if bx ~= nil then f.targetDist = math.sqrt((bx - info.x) ^ 2 + (by - info.y) ^ 2) end
    end
    f.targetKind = (f.state ~= nil and f.state.threatKind) or tkind
    f.targetRemembered = remembered == true
    f.pathActive = data.ProjectALifePathActive == true
    f.request = box ~= nil and type(box.combatRequest) == "function" and box.combatRequest(shell) or nil
    f.pendingMs = nil
    if f.request ~= nil and tonumber(f.request.atMs) ~= nil and not f.pathActive then f.pendingMs = now - f.request.atMs end
    f.abort = data.ProjectALifeCombatAbortReason
    f.abortAge = nil
    local abortUntil = tonumber(data.ProjectALifeCombatAbortUntilMs)
    if f.abort ~= nil and abortUntil ~= nil and combat ~= nil and type(combat.settings) == "table" then
        local cool = tonumber(combat.settings.unreachableCooldownMs)
        if cool ~= nil then f.abortAge = now - (abortUntil - cool) end
    end
    f.stuckMs = tonumber(data.ProjectALifeStuckSinceMs) ~= nil and (now - data.ProjectALifeStuckSinceMs) or nil
    local aim = combat ~= nil and type(combat.aimState) == "table" and combat.aimState[shell] or nil
    f.aim = type(aim) == "table" and aim or nil
    local driver = ProjectALife.StanceDriver
    local st = driver ~= nil and type(driver.states) == "table" and driver.states[shell] or nil
    f.stance = type(st) == "table" and st or nil
    local withdraw = ProjectALife.ModuleWithdraw
    local plan = withdraw ~= nil and type(withdraw.plans) == "table" and withdraw.plans[info.uid] or nil
    f.withdraw = type(plan) == "table" and now < (tonumber(plan.untilMs) or -1e12) and plan or nil
    local bravery = ProjectALife.Bravery
    f.bravery = bravery ~= nil and type(bravery.states) == "table" and bravery.states[info.uid] or nil
    f.ledger = ctx.ledger[info.uid] or {}
    f.journal, f.j = BBC.journalOrder(info.uid)
    return f
end

function BBC.verdict(f, now)
    local d = BBC.data
    local flags = {}
    local function flag(text) flags[#flags + 1] = text end
    local tr = f.trace
    local threat = f.nearestZ
    if f.nearestEnemy ~= nil and (threat == nil or f.nearestEnemy < threat) then threat = f.nearestEnemy end
    local phaseOk = BBC.stillOkPhases[tostring(f.phase)] == true
    if threat ~= nil and threat <= d.standTiles and not phaseOk and not tr.stale then
        local need = f.melee and d.standMeleeMs or d.standMs
        local idle = f.melee and f.stillMs or math.min(f.stillMs, f.shotsIdleMs)
        if idle >= need then flag("STANDING_WITH_THREAT(" .. BBC.seconds(idle) .. "s," .. BBC.n(threat) .. "m)") end
    end
    if not f.melee and f.ammo ~= 0 and f.targetDist ~= nil and f.targetDist <= d.noShotTiles
            and f.shotsIdleMs >= d.noShotMs and tr.ln == "1" and not tr.stale and f.phase ~= "reload" and f.phase ~= "reload_rack" then
        flag("NO_SHOTS(" .. BBC.seconds(f.shotsIdleMs) .. "s,target " .. BBC.n(f.targetDist) .. "m)")
    end
    local kind = f.state ~= nil and f.state.kind or f.beh
    local retreating = kind == "retreat" or f.withdraw ~= nil
    if retreating and f.hpPct >= d.retreatFullHp then
        local why = f.state ~= nil and f.state.reason or (f.withdraw ~= nil and f.withdraw.reason) or "?"
        flag("RETREAT_AT_FULL_HP(" .. tostring(f.hpPct) .. "%," .. tostring(why) .. ")")
    end
    if f.abort ~= nil and BBC.abortWords[tostring(f.abort)] == true and f.abortAge ~= nil and f.abortAge <= d.abortFreshMs then
        flag("STUCK_APPROACH(abort=" .. tostring(f.abort) .. "," .. BBC.seconds(f.abortAge) .. "s_ago)")
    elseif f.pathActive and f.stuckMs ~= nil and f.stuckMs >= d.stuckMs and f.stillMs >= d.stuckMs then
        flag("STUCK_APPROACH(path_on_no_progress," .. BBC.seconds(f.stuckMs) .. "s)")
    end
    if f.pendingMs ~= nil and f.pendingMs >= d.pendingPathMs then
        flag("PATH_PENDING(" .. BBC.seconds(f.pendingMs) .. "s)")
    end
    local running = 0
    for _, action in ipairs(f.ledger) do
        if action.status == "running" then running = running + 1 end
    end
    if running > 1 then flag("DOUBLE_CONTROL(" .. running .. "_running_actions)") end
    if kind == "retreat" and f.aim ~= nil then flag("DOUBLE_CONTROL(retreat_with_combat_aim_state)") end
    if f.withdraw ~= nil and kind == "combat" then flag("DOUBLE_CONTROL(withdraw_plan_and_combat_state)") end
    local flips, swaps = 0, 0
    for _, slot in ipairs(f.journal) do
        if now - slot.atMs <= d.flapMs then flips = flips + 1 end
        if slot.kind == "target" and now - slot.atMs <= d.pingMs then swaps = swaps + 1 end
    end
    if flips >= d.flapCount then flag("FLAPPING(" .. flips .. "_changes_in_" .. BBC.seconds(d.flapMs) .. "s)") end
    if swaps >= d.pingCount then flag("TARGET_PINGPONG(" .. swaps .. "_switches)") end
    if f.targetDist ~= nil and f.nearestZ ~= nil and f.targetKind == "zombie"
            and f.targetDist > f.nearestZ + d.nearerSlack + 1 and f.nearestZ <= 3 then
        flag("NEARER_ZOMBIE_IGNORED(target " .. BBC.n(f.targetDist) .. "m,nearest " .. BBC.n(f.nearestZ) .. "m)")
    end
    local policy = ProjectALife.StancePolicy
    if f.stance ~= nil and policy ~= nil and type(policy.recentChanges) == "function" and type(policy.limits) == "table" then
        local changes = policy.recentChanges(f.stance, now)
        if changes >= (tonumber(policy.limits.maxChangesPerMinute) or 6) then flag("STANCE_CHURN(" .. changes .. "/min)") end
    end
    return flags
end

function BBC.summary(f)
    local parts = {}
    local still = f.stillMs or 0
    local label = f.tactic or f.phase or f.beh or "?"
    if f.trace.stale or f.trace.count == 0 then
        parts[#parts + 1] = "no fresh trace rows, state " .. BBC.s(f.beh) .. "/" .. BBC.s(f.intent)
    elseif still >= 1000 then
        parts[#parts + 1] = "standing " .. BBC.seconds(still) .. " s in " .. tostring(label)
    else
        parts[#parts + 1] = "moving in " .. tostring(label)
    end
    if f.nearestZ ~= nil then
        parts[#parts + 1] = "zombie at " .. BBC.n(f.nearestZ) .. " tiles"
    elseif f.nearestEnemy ~= nil then
        parts[#parts + 1] = "enemy at " .. BBC.n(f.nearestEnemy) .. " tiles"
    else
        parts[#parts + 1] = "no threat within " .. BBC.data.threatRadius
    end
    if f.pathActive then
        parts[#parts + 1] = "path on"
    elseif f.pendingMs ~= nil then
        parts[#parts + 1] = "path pending " .. BBC.seconds(f.pendingMs) .. " s"
    else
        parts[#parts + 1] = "no path"
    end
    parts[#parts + 1] = "stance " .. (f.stance ~= nil and tostring(f.stance.pose or "stand") or "stand")
    return table.concat(parts, ", ")
end

function BBC.render(info, f, now, ctx, add)
    local marker = BBC.marker
    local data = info.data
    add(marker .. " npc " .. f.short .. " uid=" .. info.uid .. " fac=" .. BBC.s(f.faction) .. " prof=" .. BBC.s(f.profile)
        .. " wc=" .. BBC.s(f.wc) .. " am=" .. BBC.s(f.ammo) .. " hp=" .. BBC.n(f.hp) .. "/" .. BBC.n(f.hpMax) .. "(" .. BBC.s(f.hpPct) .. "%)"
        .. " pos=" .. BBC.n(info.x) .. "," .. BBC.n(info.y) .. "," .. BBC.n(info.z, 0) .. " pd=" .. BBC.n(info.pd)
        .. " combat=" .. tostring(info.combat) .. " cond=" .. BBC.s(f.conduct))
    add(marker .. "  sum " .. BBC.summary(f))
    local lifeBox = ProjectALife.NpcPurpose
    local lifeWhy = lifeBox ~= nil and lifeBox.whyOf(info.uid) or nil
    if lifeWhy ~= nil then add(marker .. "  purpose " .. lifeWhy) end
    local flags = BBC.verdict(f, now)
    add(marker .. "  verdict " .. (#flags > 0 and table.concat(flags, " ") or "ok"))
    local state = f.state
    add(marker .. "  state beh=" .. BBC.s(f.beh) .. "/" .. BBC.s(f.intent) .. " ph=" .. BBC.s(f.phase) .. " tac=" .. BBC.s(f.tactic)
        .. " tgtd=" .. BBC.n(data.ProjectALifeTargetDistance) .. " kind=" .. BBC.s(state ~= nil and state.kind or nil)
        .. " reason=" .. BBC.s(state ~= nil and state.reason or nil) .. " abort=" .. BBC.s(f.abort)
        .. (f.abortAge ~= nil and ("@" .. math.floor(f.abortAge) .. "ms") or "")
        .. " engage=" .. BBC.s(f.engage) .. "/" .. BBC.s(f.engageReason))
    if f.facts ~= nil then
        local on = {}
        for key, value in pairs(f.facts) do
            if value == true then on[#on + 1] = key end
        end
        table.sort(on)
        add(marker .. "  facts mission=" .. BBC.s(f.facts.mission) .. " rel=" .. BBC.s(f.facts.relation) .. " on=" .. (#on > 0 and table.concat(on, ",") or "-"))
    end
    local lines = 0
    for _, slot in ipairs(f.journal) do
        add(marker .. "  chain " .. BBC.journalText(slot, now))
        lines = lines + 1
    end
    if lines == 0 then
        add(marker .. "  chain none (journal " .. (BBC.on("blackbox2_journal") and "on, no changes yet" or "off") .. ")")
    end
    local t = f.threat
    local near = {}
    for _, row in ipairs(t.near) do
        near[#near + 1] = BBC.n(math.sqrt(row.flat)) .. "m" .. BBC.zombieMode(row.body, info.shell)
    end
    local enemies = {}
    for _, row in ipairs(t.enemies) do
        enemies[#enemies + 1] = BBC.idOf(row.body) .. "@" .. BBC.n(math.sqrt(row.flat)) .. "m"
    end
    add(marker .. "  threat z3=" .. t.z3 .. " z6=" .. t.z6 .. " z12=" .. t.z12 .. " allies6=" .. t.allies
        .. " nearZ=[" .. table.concat(near, " ") .. "] enemies=[" .. table.concat(enemies, " ") .. "]")
    local perception = ProjectALife.Perception
    local ignored = {}
    local set = perception ~= nil and type(perception.ignored) == "table" and perception.ignored[info.uid] or nil
    if type(set) == "table" then
        for body, untilMs in pairs(set) do
            if type(untilMs) == "number" and untilMs > now and #ignored < 4 then
                ignored[#ignored + 1] = BBC.idOf(body) .. BBC.rel(now, untilMs)
            end
        end
    end
    local zfight = ProjectALife.ZFight
    local via = zfight ~= nil and type(zfight.via) == "table" and zfight.via[info.uid] or nil
    add(marker .. "  target id=" .. (f.target ~= nil and BBC.idOf(f.target) or "-") .. " kind=" .. BBC.s(f.targetKind)
        .. " d=" .. BBC.n(f.targetDist) .. " remembered=" .. tostring(f.targetRemembered)
        .. " via=" .. BBC.s(type(via) == "table" and via.via or nil)
        .. " ignore=[" .. table.concat(ignored, " ") .. "] suppressLvl=" .. BBC.suppressLevel(info.shell, now)
        .. " suppressUntil=" .. BBC.rel(now, data.ProjectALifeSuppressUntilMs)
        .. " holdFire=" .. BBC.rel(now, data.ProjectALifeHoldFireUntilMs))
    local box = ProjectALife.BlackBox
    local goal, hold = "?", "?"
    if box ~= nil and type(box.goalText) == "function" and type(box.holdText) == "function" and box.drivenHere(info.shell) then
        local okGoal, text = pcall(box.goalText, info.shell, data, now, info.x, info.y)
        goal = okGoal and tostring(text) or "?"
        local okHold, hold1 = pcall(box.holdText, info.shell, now)
        hold = okHold and tostring(hold1) or "?"
    end
    local moving = type(info.shell.isMoving) == "function" and info.shell:isMoving() == true
    add(marker .. "  move path=" .. (f.pathActive and "on" or "off") .. " why=" .. BBC.s(data.ProjectALifePathWhy)
        .. " pace=" .. BBC.s(data.ProjectALifePace) .. " moving=" .. tostring(moving) .. " stillMs=" .. math.floor(f.stillMs or 0)
        .. " stuck=" .. (f.stuckMs ~= nil and (math.floor(f.stuckMs) .. "ms") or "-")
        .. " pending=" .. (f.pendingMs ~= nil and (math.floor(f.pendingMs) .. "ms") or "-")
        .. " leashR=" .. BBC.n(data.ProjectALifeLeashRadius) .. " goal=[" .. goal .. "] hold=[" .. hold .. "]")
    add(marker .. "  aim " .. BBC.scalars(f.aim, now, BBC.data.scalarRows))
    local bound = ProjectALife.StanceBound
    local bst = bound ~= nil and type(bound.byUid) == "table" and bound.byUid[info.uid] or nil
    local policy = ProjectALife.StancePolicy
    local st = f.stance
    if st ~= nil then
        add(marker .. "  stance pose=" .. BBC.s(st.pose) .. " reason=" .. BBC.s(st.lastReason) .. " group=" .. BBC.s(st.group)
            .. " class=" .. BBC.s(st.klass) .. " want=" .. BBC.s(st.lastWant) .. " holdLeft=" .. BBC.rel(now, st.holdUntil)
            .. " nextChange=" .. BBC.rel(now, st.nextChangeAt) .. " changes/min="
            .. (policy ~= nil and type(policy.recentChanges) == "function" and policy.recentChanges(st, now) or "?")
            .. "/" .. BBC.s(policy ~= nil and type(policy.limits) == "table" and policy.limits.maxChangesPerMinute or nil)
            .. " episode=" .. BBC.s(st.episode)
            .. (policy ~= nil and type(policy.lockText) == "function" and policy.lockText(st, now) or "")
            .. " bound=[" .. BBC.scalars(bst, now, 8) .. "]")
    else
        add(marker .. "  stance none (driver has no state for this body) sneak=" .. BBC.s(data.ProjectALifeStanceSneak)
            .. " bound=[" .. BBC.scalars(bst, now, 8) .. "]")
    end
    local shown = 0
    for _, action in ipairs(f.ledger) do
        if shown < BBC.data.ledgerRows then
            add(marker .. "  book " .. BBC.ledgerLine(action, now))
            shown = shown + 1
        end
    end
    if shown == 0 then add(marker .. "  book none (no ledger entry for this actor)") end
    local slots = ProjectALife.MeleeSlots
    local slot = slots ~= nil and type(slots.slotOf) == "table" and slots.slotOf[info.uid] or nil
    local plan = f.withdraw
    local bv = f.bravery
    local life = ProjectALife.CombatLife
    local book = f.gid ~= nil and life ~= nil and type(life.roleBook) == "table" and life.roleBook[f.gid] or nil
    add(marker .. "  book2 slot=" .. (type(slot) == "table" and (BBC.s(slot.index) .. "@" .. BBC.idOf(slot.target)) or "-")
        .. " withdraw=" .. (plan ~= nil and (BBC.s(plan.reason) .. BBC.rel(now, plan.untilMs)) or "-")
        .. " bravery=" .. (bv ~= nil and ("shatter=" .. BBC.n(bv.shatter) .. " broken=" .. tostring(bv.broken) .. " bonus=" .. BBC.n(bv.bonus)
            .. " allies=" .. BBC.s(bv.allyCount) .. " leader=" .. tostring(bv.leaderNear)) or "-")
        .. " fearUntil=" .. BBC.rel(now, data.ProjectALifeFearUntilMs) .. " fearOf=" .. BBC.s(data.ProjectALifeFearOf)
        .. " roleBook=" .. BBC.s(type(book) == "table" and type(book.order) == "table" and book.order[info.uid] or nil))
    add(marker .. "  stamps " .. BBC.stamps(data, now))
    local faceBox = ProjectALife.AIFence
    if faceBox ~= nil and type(faceBox.faceTraceLine) == "function" then
        local faceLine = faceBox.faceTraceLine(info.shell)
        if faceLine ~= nil then add(marker .. "  facing " .. faceLine) end
    end
    local group = f.gid ~= nil and ctx.groups[f.gid] or nil
    if group ~= nil then
        local names = {}
        for index = 1, math.min(6, #group.list) do
            local record = group.list[index]
            names[#names + 1] = string.sub(record.uid, -6) .. (record.memory.conduct ~= nil and ("(" .. tostring(record.memory.conduct) .. ")") or "")
        end
        add(marker .. "  squad id=" .. string.sub(tostring(f.gid), -10) .. " n=" .. group.n .. " active=" .. group.active
            .. " leader=" .. (group.leader ~= nil and string.sub(group.leader, -6) or "-") .. " role=" .. BBC.s(f.conduct)
            .. " members=" .. table.concat(names, ","))
    else
        add(marker .. "  squad none")
    end
    local tr = f.trace
    local biteTry, biteHit, swings = BBC.zfightCounts(info.uid, now)
    local dmgParts = {}
    local lost = 0
    for index = 1, #tr.hits do
        local hit = tr.hits[index]
        lost = lost + hit.drop
        if #dmgParts < BBC.data.damageRows then
            dmgParts[#dmgParts + 1] = "-" .. BBC.n(hit.drop, 0) .. "hp@" .. BBC.n(hit.dist) .. "m/" .. BBC.s(hit.phase)
                .. (hit.moving == "0" and "/still" or "/moving")
        end
    end
    add(marker .. "  dmg windowS=" .. math.floor(BBC.data.damageWindowMs / 1000) .. " lostPct=" .. BBC.n(lost, 0) .. " hits=" .. #tr.hits
        .. " zfight(bite=" .. BBC.s(biteTry) .. " landed=" .. BBC.s(biteHit) .. " swings=" .. BBC.s(swings) .. ")"
        .. " lastHit=" .. BBC.rel(now, data.ProjectALifeLastHitAtMs) .. " lastBite=" .. BBC.rel(now, data.ProjectALifeLastBiteAtMs)
        .. " attack=" .. BBC.s(data.ProjectALifeLastAttackKind) .. " wound=" .. BBC.s(data.ProjectALifeLastWound)
        .. " events=[" .. table.concat(dmgParts, " ") .. "]")
    if zfight ~= nil and type(zfight.eventLines) == "function" then
        local events = {}
        zfight.eventLines(now, events, info.uid, 3)
        for _, text in ipairs(events) do add(marker .. "  zev " .. (string.gsub(text, "^%[ALIFE%-ZFIGHT%] ev ", ""))) end
    end
    for index = 1, math.min(BBC.data.traceRows, #f.rows) do
        add(marker .. "  row " .. f.rows[index])
    end
    if #f.rows == 0 then add(marker .. "  row none (no trace rows for this body)") end
end

function BBC.suppressLevel(shell, now)
    local suppression = ProjectALife.Suppression
    if suppression == nil or type(suppression.level) ~= "function" then return "-" end
    return BBC.n(suppression.level(shell, now))
end

function BBC.zfightCounts(uid, now)
    local zfight = ProjectALife.ZFight
    local box = ProjectALife.BlackBox
    if zfight == nil or box == nil or box.enabled ~= true or type(zfight.events) ~= "table" then return nil, nil, nil end
    local tries, landed, swings = 0, 0, 0
    local size = zfight.settings.ringSize
    for offset = 0, (zfight.count or 0) - 1 do
        local index = zfight.head - offset
        if index < 1 then index = index + size end
        local slot = zfight.events[index]
        if slot ~= nil and slot.atMs ~= nil and now - slot.atMs <= BBC.data.damageWindowMs and slot.uid == uid then
            if slot.kind == "bite" then tries = tries + 1
            elseif slot.kind == "bitehit" then landed = landed + 1
            elseif slot.kind == "swing" or slot.kind == "floor" or slot.kind == "shove" then swings = swings + 1 end
        end
    end
    return tries, landed, swings
end

function BBC.add(out, text)
    local limit = BBC.data.lineChars
    if #text > limit then text = string.sub(text, 1, limit) .. "~" end
    if out.bytes + #text + 1 > BBC.data.sectionBytes then
        out.truncated = (out.truncated or 0) + 1
        return false
    end
    out.lines[#out.lines + 1] = text
    out.bytes = out.bytes + #text + 1
    return true
end

function BBC.sectionText(now, options)
    if not BBC.on("blackbox2_combat") then return nil, 0 end
    now = tonumber(now) or BBC.nowMs()
    local out = { lines = {}, bytes = 0 }
    local function addLine(text) return BBC.add(out, text) end
    local infos = BBC.gather(now)
    local live = #infos
    local cap = BBC.data.npcCap
    local picked = {}
    for index = 1, math.min(cap, live) do picked[index] = infos[index] end
    local ctx = { players = BBC.players(), ledger = nil, groups = nil, snapshot = nil }
    local okIndex, ledgerIndex, ledgerTotal, ledger = pcall(BBC.ledgerIndex)
    ctx.ledger = okIndex and ledgerIndex or {}
    ctx.groups = {}
    local okGroups, groups = pcall(BBC.groupIndex, picked)
    if okGroups and type(groups) == "table" then ctx.groups = groups else BBC.fail("groups", groups) end
    local wanted, any = {}, false
    for _, info in ipairs(picked) do
        wanted[string.sub(info.uid, -6)] = true
        any = true
    end
    local traces, scanned = {}, 0
    if any then
        local okRows, rows, count = pcall(BBC.traceRows, wanted)
        if okRows then traces, scanned = rows, count else BBC.fail("traces", rows) end
    end
    local rec = ProjectALife.CombatRecorder
    ctx.traceNow = BBC.traceNow(rec)
    local box = ProjectALife.BlackBox
    local zfight = ProjectALife.ZFight
    addLine(BBC.marker .. " section begin v" .. BBC.version .. " now=" .. math.floor(now) .. " live=" .. live .. " shown=" .. #picked
        .. " cap=" .. cap .. " trace=" .. (rec ~= nil and "on" or "off") .. " scanned=" .. scanned
        .. " journal=" .. (BBC.on("blackbox2_journal") and "on" or "off") .. " tags=" .. (BBC.on("blackbox2_tags") and "on" or "off")
        .. " diagnostics=" .. ((box ~= nil and box.enabled == true) and "on" or "off")
        .. " zfight=" .. ((zfight ~= nil and box ~= nil and box.enabled == true) and "on" or "off")
        .. " snapshot=" .. tostring(options ~= nil and options.snapshot == true))
    local rowsText = BBC.rowsText()
    if rowsText ~= nil then addLine(BBC.marker .. " rows " .. (string.gsub(rowsText, ",", " "))) end
    local okMods, modErr = pcall(BBC.modLines, now, addLine)
    if not okMods then BBC.fail("mods", modErr) end
    if ledger ~= nil and type(ledger.metrics) == "table" then
        local refused = {}
        if type(ledger.metrics.refused) == "table" then
            for reason, count in pairs(ledger.metrics.refused) do refused[#refused + 1] = tostring(reason) .. ":" .. tostring(count) end
        end
        table.sort(refused)
        addLine(BBC.marker .. " ledger entries=" .. tostring(ledgerTotal) .. " begins=" .. BBC.s(ledger.metrics.begins)
            .. " refused=" .. (#refused > 0 and table.concat(refused, ",") or "-"))
    end
    addLine(BBC.marker .. " budgets " .. BBC.budgetText(ledgerTotal, ledger))
    local align = ProjectALife.AimAlign
    if align ~= nil and type(align.line) == "function" then addLine(BBC.marker .. " " .. align.line()) end
    local shown = 0
    for _, info in ipairs(picked) do
        local ok, err = pcall(function()
            local f = BBC.facts(info, now, ctx, traces)
            local before = #out.lines
            BBC.render(info, f, now, ctx, addLine)
            return before
        end)
        if ok then
            shown = shown + 1
        else
            BBC.fail("npc", err)
            addLine(BBC.marker .. " npc " .. string.sub(info.uid, -6) .. " error=" .. string.sub(tostring(err), 1, 140))
        end
    end
    local tail = BBC.marker .. " section end shown=" .. shown .. " errors=" .. BBC.errors .. " lastError=" .. BBC.s(BBC.lastError)
        .. " bytes=" .. out.bytes .. (out.truncated ~= nil and (" truncatedLines=" .. out.truncated) or "")
    out.lines[#out.lines + 1] = tail
    return table.concat(out.lines, "\n"), shown
end

function BBC.budgetText(ledgerTotal, ledger)
    local parts = {}
    parts[#parts + 1] = "ledger=" .. BBC.s(ledgerTotal) .. "/" .. BBC.s(ledger ~= nil and ledger.maximumEntries or nil)
    local seek = ProjectALife.FloorSeek
    if seek ~= nil and type(seek.budget) == "table" and type(seek.data) == "table" then
        parts[#parts + 1] = "floorSeek=" .. BBC.s(seek.budget.used) .. "/" .. BBC.s(seek.data.decisionsPerMinute) .. "perMin"
    end
    local policy = ProjectALife.StancePolicy
    if policy ~= nil and type(policy.limits) == "table" then
        parts[#parts + 1] = "stanceChanges=" .. BBC.s(policy.limits.maxChangesPerMinute) .. "perMin"
    end
    local rec = ProjectALife.CombatRecorder
    if rec ~= nil and type(rec.seq) == "number" and type(rec.flushed) == "number" then
        parts[#parts + 1] = "traceRing=" .. (rec.seq - rec.flushed) .. "/" .. BBC.s(rec.ringCap) .. " dropped=" .. BBC.s(rec.dropped)
    end
    parts[#parts + 1] = "journalUids=" .. BBC.journalCount .. "/" .. BBC.data.journalUids
    return table.concat(parts, " ")
end

function BBC.traceTail(rows)
    local rec = ProjectALife.CombatRecorder
    local lines = {}
    if rec == nil or type(rec.ring) ~= "table" or type(rec.seq) ~= "number" or type(rec.ringCap) ~= "number" then return lines end
    local low = math.max(1, rec.seq - rec.ringCap + 1, rec.seq - rows + 1)
    for seq = low, rec.seq do
        local line = rec.ring[seq % rec.ringCap + 1]
        if type(line) == "string" then lines[#lines + 1] = line end
    end
    return lines
end

function BBC.snapshotNow(reason)
    if not BBC.on("blackbox2_combat") then return 0 end
    local now = BBC.nowMs()
    local text, shown = BBC.sectionText(now, { snapshot = true })
    if text == nil then return 0 end
    local parts = { "=== COMBAT SNAPSHOT reason=" .. BBC.s(reason) .. " ===", text, "", "=== COMBAT MODULES ===" }
    for _, name in ipairs(BBC.modules) do
        local module = ProjectALife[name]
        if type(module) == "table" and type(module.qaLine) == "function" then
            local ok, line = pcall(module.qaLine)
            if ok and type(line) == "string" then parts[#parts + 1] = line end
        end
    end
    local rec = ProjectALife.CombatRecorder
    if rec ~= nil and type(rec.flush) == "function" and type(rec.clock) == "function" then pcall(rec.flush, rec.clock(), true) end
    parts[#parts + 1] = ""
    parts[#parts + 1] = "=== COMBAT TRACE TAIL ==="
    for _, line in ipairs(BBC.traceTail(BBC.data.snapshotTraceRows)) do parts[#parts + 1] = line end
    local report = table.concat(parts, "\n")
    local box = ProjectALife.BlackBox
    local saved = box ~= nil and type(box.saveReport) == "function" and box.saveReport("combat", report) == true
    print(BBC.marker .. " snapshot reason=" .. BBC.s(reason) .. " npcs=" .. BBC.s(shown) .. " bytes=" .. #report
        .. " saved=" .. tostring(saved) .. " file=alife_combat_snapshot.txt")
    return shown
end

function BBC.reset()
    BBC.journal, BBC.journalCount = {}, 0
    if BBC.coreOn("core_bbc_idmemo_cap") then
        BBC.idMemo, BBC.idMemoSize = {}, 0
    else
        BBC.idMemo = setmetatable({}, { __mode = "k" })
    end
    BBC.minutes, BBC.lastSnap = {}, nil
    BBC.rowsAt, BBC.rowsLast = -1000000000, nil
    BBC.errors, BBC.lastError = 0, nil
end

function BBC.qaLine()
    return "[ALIFE-QA] BlackBoxCombat: journalUids=" .. BBC.journalCount .. " minutes=" .. #BBC.minutes
        .. " errors=" .. BBC.errors .. " lastError=" .. BBC.s(BBC.lastError)
end

return BBC
