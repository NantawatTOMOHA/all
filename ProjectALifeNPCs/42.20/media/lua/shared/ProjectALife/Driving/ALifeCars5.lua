require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}
if ProjectALife.Cars5 then return ProjectALife.Cars5 end

local C5 = {
    data = {
        noProgressMs = 4000,
        stallRetryMs = 4500,
        skillLow = 0.85,
        carefulTiles = 16,
        civilianRule = { ceiling = "normal" },
        tuning = { cornering = 6, precisionKmh = 16, reverseKmh = 9, steeringSlow = 0.5, reverseRetryMs = 1000, partialMs = 700 },
        relaxed = { bend = 0.95, yaw = 0.95, headway = 0.25, decel = 2.4, latMax = 5.4 },
        styles = {
            normal = { bend = 1.04, yaw = 1.03, headway = 0.14, decel = 3, latMax = 6.2 },
            fast = { bend = 1.1, yaw = 1.05, headway = 0.1, decel = 3.4, latMax = 6.4 },
        },
        qa = { timeoutMs = 240000, minRounds = 3, minTopKmh = 25, tickMs = 500 },
    },
    metrics = { noProgress = 0, relaxed = 0, careful = 0, sideFallback = 0, qaRuns = 0, qaPass = 0, qaFail = 0 },
    merged = {},
    qa = nil,
}
ProjectALife.Cars5 = C5

function C5.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name or "cars5_pace") == true
end

function C5.noProgressMs(default)
    if not C5.on("cars5_pace") then return default end
    return C5.data.noProgressMs
end

function C5.stallRetryMs(default)
    if not C5.on("cars5_pace") then return default end
    return C5.data.stallRetryMs
end

function C5.skillLow(default)
    if not C5.on("cars5_pace") then return default end
    return math.max(default, C5.data.skillLow)
end

function C5.tuningDefault(key)
    if not C5.on("cars5_pace") then return nil end
    return C5.data.tuning[key]
end

function C5.roleRule(role, rule)
    if role == "civilian" and C5.on("cars5_pace") then return C5.data.civilianRule end
    return rule
end

function C5.driveByRole(record, role)
    if role == nil and type(record) == "table" and record.hostileScope == true and C5.on("cars5_pace") then return "hostile_active" end
    return role
end

function C5.needsCare(s)
    if s.damageCorner ~= nil or s.reversing then return true end
    local n = s.navigation
    if type(n) ~= "table" then return false end
    if n.tight then return true end
    local o = n.obstacle
    if type(o) == "table" and (tonumber(o.distance) or 1e9) < C5.data.carefulTiles then return true end
    return false
end

function C5.mix(key, base, over)
    local out = C5.merged[key]
    if out ~= nil and out.base == base then return out.params end
    local params = {}
    for k, v in pairs(base) do params[k] = v end
    for k, v in pairs(over) do params[k] = v end
    C5.merged[key] = { base = base, params = params }
    return params
end

function C5.live(s, id, base)
    if type(s) ~= "table" or s.navigation == nil or not C5.on("cars5_pace") then return nil end
    if id == "careful" then
        if C5.needsCare(s) then
            C5.metrics.careful = C5.metrics.careful + 1
            return nil
        end
        C5.metrics.relaxed = C5.metrics.relaxed + 1
        return C5.mix("careful_relaxed", base, C5.data.relaxed)
    end
    local over = C5.data.styles[id]
    if over == nil then return nil end
    return C5.mix(id, base, over)
end

function C5.sideFallback(Server, record, car, seat, want)
    if (want ~= "left" and want ~= "right") or not C5.on("cars5_driveby_side") then return false end
    if (tonumber(seat) or 0) == 0 then return false end
    for _, spec in ipairs(Server.crewOf(record)) do
        local other = tonumber(spec.seat) or 0
        if other ~= 0 and Server.seatSideName(car, other) == want then return false end
    end
    C5.metrics.sideFallback = C5.metrics.sideFallback + 1
    return true
end

function C5.nowMs()
    local server = ProjectALife.CarActionServer
    if server ~= nil and type(server.now) == "function" then return server.now() end
    return 0
end

function C5.qaBegin(player)
    if not C5.on("cars5_driveby_test") then return false end
    local d2 = ProjectALife.Driveby2
    local base = {}
    if d2 ~= nil then for k, v in pairs(d2.metrics) do base[k] = v end end
    C5.qa = { player = player, startMs = C5.nowMs(), base = base, carId = nil, rounds = 0, misses = 0, top = 0,
        phase = "-", nextMs = 0 }
    C5.metrics.qaRuns = C5.metrics.qaRuns + 1
    return true
end

function C5.qaAbort(reason)
    if C5.qa == nil then return nil end
    return C5.qaFinish(reason, C5.nowMs())
end

function C5.qaTick(Server, now)
    local qa = C5.qa
    if qa == nil or now < qa.nextMs then return end
    qa.nextMs = now + C5.data.qa.tickMs
    if now - qa.startMs > C5.data.qa.timeoutMs then return C5.qaFinish("timeout", now) end
    if qa.carId == nil then
        for id, record in pairs(Server.records) do
            if record.kind == "drive_by" and (tonumber(record.startedAtMs) or 0) >= qa.startMs then
                qa.carId = id
                record.qa = true
                break
            end
        end
        return
    end
    local record = Server.records[qa.carId]
    if record == nil then return C5.qaFinish("record_gone", now) end
    qa.rounds = math.max(qa.rounds, tonumber(record.rounds) or 0)
    qa.misses = math.max(qa.misses, tonumber(record.misses) or 0)
    qa.top = math.max(qa.top, tonumber(record.d2top) or 0)
    qa.phase = record.phase
    if record.phase == "break_off" or record.phase == "chase" or record.phase == "done" then return C5.qaFinish("broke_off", now) end
end

function C5.qaDelta(name)
    local d2 = ProjectALife.Driveby2
    local qa = C5.qa
    if d2 == nil or qa == nil then return 0 end
    return (tonumber(d2.metrics[name]) or 0) - (tonumber(qa.base[name]) or 0)
end

function C5.qaVerdict(why)
    local qa, d = C5.qa, C5.data.qa
    local fails = {}
    if qa.carId == nil then fails[#fails + 1] = "no drive-by started" end
    if qa.carId ~= nil and C5.qaDelta("passes") < 1 then fails[#fails + 1] = "never reached the pass" end
    if qa.rounds < d.minRounds then fails[#fails + 1] = "fewer than " .. d.minRounds .. " rounds" end
    if qa.rounds > 0 and C5.qaDelta("shotAnim") < 1 then fails[#fails + 1] = "no shot animation" end
    if qa.carId ~= nil and qa.top < d.minTopKmh then fails[#fails + 1] = "top speed under " .. d.minTopKmh end
    if qa.carId ~= nil and why ~= "broke_off" then fails[#fails + 1] = "ended by " .. tostring(why) end
    if qa.carId ~= nil and C5.qaDelta("breakOffs") < 1 then fails[#fails + 1] = "never broke off" end
    return #fails == 0, fails
end

function C5.qaLine(why)
    local qa = C5.qa
    local ok, fails = C5.qaVerdict(why)
    local line = string.format("driveby test %s: started=%s passes=%d rounds=%d hits=%d nearMiss=%d anim=%d skipped=%d bursts=%d top=%.0f breakOff=%d why=%s",
        ok and "PASS" or "FAIL", tostring(qa.carId ~= nil), C5.qaDelta("passes"), qa.rounds, math.max(0, qa.rounds - qa.misses), qa.misses,
        C5.qaDelta("shotAnim"), C5.qaDelta("shotAnimSkipped"), C5.qaDelta("bursts"), qa.top, C5.qaDelta("breakOffs"), tostring(why))
    if not ok then line = line .. " problems=" .. table.concat(fails, ", ") end
    return line, ok
end

function C5.qaFinish(why, now)
    local qa = C5.qa
    if qa == nil then return nil end
    local line, ok = C5.qaLine(why)
    C5.qa = nil
    if ok then C5.metrics.qaPass = C5.metrics.qaPass + 1 else C5.metrics.qaFail = C5.metrics.qaFail + 1 end
    print("[ALIFE-DRIVEBY-TEST] " .. line)
    local dump = ProjectALife.CarDump
    if dump ~= nil and type(dump.write) == "function" then pcall(dump.write, "[" .. tostring(now) .. "] DRIVEBYTEST " .. line, now) end
    local player = qa.player
    if player ~= nil and type(player.Say) == "function" then
        pcall(player.Say, player, "A-Life drive-by test " .. (ok and "PASS" or "FAIL") .. ", rounds " .. qa.rounds .. ", hits "
            .. math.max(0, qa.rounds - qa.misses) .. ", near misses " .. qa.misses)
    end
    return line
end

return C5
