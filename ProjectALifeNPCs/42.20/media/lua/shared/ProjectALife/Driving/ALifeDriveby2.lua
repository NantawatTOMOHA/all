require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local D2 = {
    data = {
        weaveWavelength = 90,
        weaveMaxTiles = 0.9,
        burstMin = 3,
        burstMax = 5,
        burstGapMs = 150,
        burstPauseMs = 1300,
        burstPauseSpreadMs = 700,
        wideMin = 4,
        wideMax = 6,
        widePauseMs = 900,
        widePauseSpreadMs = 400,
        burstMaxWeaponMs = 500,
        fastBeatMs = 120,
        preAimTiles = 42,
        aimRefreshMs = 1200,
        reportMs = 5000,
        reportKeep = 8,
    },
    metrics = {
        adopted = 0, paceCalls = 0, paceApplied = 0, paceHeld = 0, paceNoSession = 0, setMaxKmh = 0, topKmh = 0,
        weaveCapped = 0, fastBeats = 0, fastFires = 0, preAims = 0, windowsPre = 0,
        rounds = 0, bursts = 0, burstRounds = 0, shotAnim = 0, shotAnimSkipped = 0, seatedVarOff = 0,
        passes = 0, breakOffs = 0, pullCrewDown = 0, reports = 0, fresh = 0,
    },
    nextFast = 0,
    nextReport = 0,
}
ProjectALife.Driveby2 = D2

function D2.reset()
    D2.metrics = {
        adopted = 0, paceCalls = 0, paceApplied = 0, paceHeld = 0, paceNoSession = 0, setMaxKmh = 0, topKmh = 0,
        weaveCapped = 0, fastBeats = 0, fastFires = 0, preAims = 0, windowsPre = 0,
        rounds = 0, bursts = 0, burstRounds = 0, shotAnim = 0, shotAnimSkipped = 0, seatedVarOff = 0,
        passes = 0, breakOffs = 0, pullCrewDown = 0, reports = 0, fresh = 0,
    }
    D2.nextFast, D2.nextReport = 0, 0
end

function D2.on(row)
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled(row) == true
end

function D2.weave(wavelength, amplitude)
    if not D2.on("driveby2_fast_line") then return wavelength, amplitude end
    local d = D2.data
    if amplitude > d.weaveMaxTiles then
        amplitude = d.weaveMaxTiles
        D2.metrics.weaveCapped = D2.metrics.weaveCapped + 1
    end
    if wavelength < d.weaveWavelength then wavelength = d.weaveWavelength end
    return wavelength, amplitude
end

function D2.cornerKmh(wavelength, amplitude, cornering)
    if amplitude <= 0 or wavelength <= 0 then return 999 end
    local curvature = amplitude * (2 * math.pi / wavelength) ^ 2
    if curvature <= 0.01 then return 999 end
    return math.sqrt((cornering or 5.5) / curvature) * 3.6
end

function D2.mix(record, uid, n)
    local h = (tonumber(record.vehicleId) or 0) * 7 + n * 13
    local text = tostring(uid)
    for index = 1, #text do h = h + string.byte(text, index) * index end
    return h
end

function D2.weaponMs(shell)
    local ms = 0
    local weapons = ProjectALife.Weapons
    if weapons == nil or type(weapons.current) ~= "function" or type(weapons.fireIntervalMs) ~= "function" then return ms end
    local ok, weapon = pcall(weapons.current, shell)
    if not ok or weapon == nil then return ms end
    local read, value = pcall(weapons.fireIntervalMs, weapon)
    if read then ms = tonumber(value) or 0 end
    return ms
end

function D2.pace(record, shell, uid, interval, now)
    if not D2.on("driveby2_burst") then return interval end
    local d = D2.data
    if D2.weaponMs(shell) > d.burstMaxWeaponMs then return interval end
    record.d2burst = record.d2burst or {}
    local st = record.d2burst[uid]
    if st == nil then
        st = { n = 0, left = 0 }
        record.d2burst[uid] = st
    end
    local low, high, pause, spread = d.burstMin, d.burstMax, d.burstPauseMs, d.burstPauseSpreadMs
    if D2.on("driveby3_cadence") then low, high, pause, spread = d.wideMin, d.wideMax, d.widePauseMs, d.widePauseSpreadMs end
    if st.left <= 0 then
        st.left = low + D2.mix(record, uid, st.n) % (high - low + 1)
        st.n = st.n + 1
    end
    st.left = st.left - 1
    if st.left > 0 then
        D2.metrics.burstRounds = D2.metrics.burstRounds + 1
        return d.burstGapMs
    end
    D2.metrics.bursts = D2.metrics.bursts + 1
    return pause + D2.mix(record, uid, st.n + 5) % (spread + 1)
end

function D2.shot(record, shell)
    local m = D2.metrics
    m.rounds = m.rounds + 1
    if shell == nil then return false end
    if type(shell.getVariableBoolean) == "function" then
        local ok, seated = pcall(shell.getVariableBoolean, shell, "ALifeDrivingSeated")
        if ok and seated ~= true then m.seatedVarOff = m.seatedVarOff + 1 end
    end
    local anim = ProjectALife.Anim3
    if D2.on("driveby2_shot_anim") and anim ~= nil and type(anim.driveShot) == "function" then
        local ok, played = pcall(anim.driveShot, shell)
        if ok and played == true then
            m.shotAnim = m.shotAnim + 1
            return true
        end
    end
    m.shotAnimSkipped = m.shotAnimSkipped + 1
    return false
end

function D2.adopted(record)
    D2.metrics.adopted = D2.metrics.adopted + 1
    D2.nextReport = 0
end

function D2.paced(record, kmh, applied)
    local m = D2.metrics
    m.paceCalls = m.paceCalls + 1
    record.d2want = kmh
    if applied then
        m.paceApplied = m.paceApplied + 1
        if kmh > m.setMaxKmh then m.setMaxKmh = kmh end
    elseif record.speedKmh == kmh then
        m.paceHeld = m.paceHeld + 1
    else
        m.paceNoSession = m.paceNoSession + 1
    end
end

function D2.holdAim(record)
    return record.d2aim == true and D2.on("driveby2_pre_aim")
end

function D2.phase(record, before, after, now)
    if before == "approach" and after == "run" then D2.metrics.passes = D2.metrics.passes + 1 end
    if after == "break_off" or after == "chase" or after == "done" then
        if before == "run" then D2.metrics.breakOffs = D2.metrics.breakOffs + 1 end
        record.d2aim = false
        record.d2burst = nil
    end
    D2.nextReport = 0
end

function D2.gap(Server, record, car)
    local sx, sy = Server.xy(car)
    local tx, ty = Server.targetPoint(record)
    if sx == nil or tx == nil then return nil end
    return math.sqrt((tx - sx) ^ 2 + (ty - sy) ^ 2)
end

function D2.preAim(Server, record, car, now)
    if Server.attackOwns and Server.attackOwns(record) then return 0 end
    local fireServer = ProjectALife.CarFireServer
    if fireServer == nil or type(fireServer.aimFor) ~= "function" then return 0 end
    if Server.refreshScope(record, now) ~= true then return 0 end
    if record.windowsDown ~= true then
        if Server.windowsDown(record, car) > 0 then D2.metrics.windowsPre = D2.metrics.windowsPre + 1 end
    end
    record.fireRows = record.fireRows or {}
    local raised = 0
    local tx, ty, tz = Server.targetPoint(record)
    local target = tx and { x = tx, y = ty, z = tz or 0 } or nil
    for _, spec in ipairs(Server.crewOf(record)) do
        if (tonumber(spec.seat) or 0) ~= 0 then
            local shell = Server.shellFor(spec.uid, spec.generation)
            if shell ~= nil then
                local rs = record.fireRows[spec.uid]
                if rs == nil then
                    rs = { nextShot = 0 }
                    record.fireRows[spec.uid] = rs
                end
                if rs.aimed ~= true or (rs.aimUntil or 0) - now < D2.data.aimRefreshMs then
                    if fireServer.aimFor(rs, shell, now, target) then raised = raised + 1 end
                end
            end
        end
    end
    if raised > 0 then D2.metrics.preAims = D2.metrics.preAims + raised end
    record.d2aim = true
    return raised
end

function D2.due(record, Server, now)
    local shots = record.nextShotMs or {}
    for _, spec in ipairs(Server.crewOf(record)) do
        if (tonumber(spec.seat) or 0) ~= 0 and now >= (shots[spec.uid] or 0) then return true end
    end
    return false
end

function D2.beat(Server, record, car, now)
    if Server.attackOwns and Server.attackOwns(record) then return end
    local m = D2.metrics
    local kmh = Server.speedKmh(car)
    if kmh > (record.d2top or 0) then record.d2top = kmh end
    if kmh > m.topKmh then m.topKmh = kmh end
    local gap = D2.gap(Server, record, car)
    record.d2gap = gap
    if record.phase == "approach" then
        local aimTiles = D2.data.preAimTiles
        if ProjectALife.CarsFx ~= nil then aimTiles = ProjectALife.CarsFx.reach(aimTiles) end
        if gap ~= nil and gap <= aimTiles and D2.on("driveby2_pre_aim") then D2.preAim(Server, record, car, now) end
        return
    end
    if record.phase ~= "run" then return end
    if D2.on("driveby2_pre_aim") then D2.preAim(Server, record, car, now) end
    if D2.due(record, Server, now) then
        m.fastFires = m.fastFires + 1
        Server.fireWindow(record, car)
    end
end

function D2.tick(Server, now)
    if ProjectALife.Cars5 ~= nil then ProjectALife.Cars5.qaTick(Server, now) end
    if now < D2.nextFast then return end
    D2.nextFast = now + D2.data.fastBeatMs
    local live = false
    for _, record in pairs(Server.records) do
        if record.kind == "drive_by" then
            live = true
            if record.phase == "approach" or record.phase == "run" then
                local car = Server.vehicle(record.vehicleId)
                if car ~= nil then
                    D2.metrics.fastBeats = D2.metrics.fastBeats + 1
                    if D2.on("driveby2_burst") then D2.beat(Server, record, car, now) end
                end
            end
        end
    end
    if live and now >= D2.nextReport then
        D2.nextReport = now + D2.data.reportMs
        D2.report(Server, now)
    end
end

function D2.recordLine(Server, record)
    local car = Server.vehicle(record.vehicleId)
    local kmh = car ~= nil and Server.speedKmh(car) or 0
    return string.format("car=%s phase=%s kmh=%.1f want=%s set=%s top=%.1f gap=%s rounds=%s misses=%s",
        tostring(record.vehicleId), tostring(record.phase), kmh, tostring(record.d2want and math.floor(record.d2want) or "-"),
        tostring(record.speedKmh and math.floor(record.speedKmh) or "-"), record.d2top or 0,
        record.d2gap and string.format("%.0f", record.d2gap) or "-", tostring(record.rounds or 0), tostring(record.misses or 0))
end

function D2.report(Server, now)
    D2.metrics.reports = D2.metrics.reports + 1
    local lines = {}
    for _, record in pairs(Server.records) do
        if record.kind == "drive_by" and #lines < D2.data.reportKeep then lines[#lines + 1] = D2.recordLine(Server, record) end
    end
    local text = "DRIVEBY2 " .. table.concat(lines, " | ") .. " || " .. D2.qaLine()
    local dump = ProjectALife.CarDump
    if dump ~= nil and type(dump.write) == "function" then pcall(dump.write, "[" .. tostring(now) .. "] " .. text, now) end
    D2.say("[ALIFE-DRIVEBY2] " .. text)
    return text
end

function D2.say(line)
    local sd = ProjectALife.ServerDiag
    if sd ~= nil and type(sd.route) == "function" then return sd.route("DRIVE", line) end
    print(line)
    return true
end

function D2.pullReason(record, Server, car)
    if not D2.on("driveby2_pullup_out") then return nil end
    local seated = Server.seatedCount(record, car)
    if record.d2seated == nil or seated > record.d2seated then
        record.d2seated = seated
        return nil
    end
    if seated < record.d2seated then
        D2.metrics.pullCrewDown = D2.metrics.pullCrewDown + 1
        return "crew_down"
    end
    return nil
end

function D2.fresh(car)
    if car == nil or not D2.on("driveby2_heli_fresh") then return false end
    local body = ProjectALife.HeliBody
    if body == nil or type(body.rope) ~= "function" then return false end
    local ok = pcall(body.rope, car, false, nil, true)
    if ok then D2.metrics.fresh = D2.metrics.fresh + 1 end
    return ok
end

function D2.qaLine()
    local m = D2.metrics
    local pull = ProjectALife.CarPullUpServer
    local bailed = pull ~= nil and type(pull.metrics) == "table" and pull.metrics.bailed or 0
    return "driveby2 qa: adopted=" .. m.adopted .. " pace=" .. m.paceApplied .. "/" .. m.paceCalls .. " held=" .. m.paceHeld
        .. " noSession=" .. m.paceNoSession .. " setMax=" .. math.floor(m.setMaxKmh) .. " top=" .. math.floor(m.topKmh)
        .. " weaveCapped=" .. m.weaveCapped .. " passes=" .. m.passes .. " breakOffs=" .. m.breakOffs
        .. " preAims=" .. m.preAims .. " windows=" .. m.windowsPre .. " fastBeats=" .. m.fastBeats .. " fastFires=" .. m.fastFires
        .. " rounds=" .. m.rounds .. " bursts=" .. m.bursts .. " burstRounds=" .. m.burstRounds
        .. " shotAnim=" .. m.shotAnim .. " shotAnimSkipped=" .. m.shotAnimSkipped .. " seatedVarOff=" .. m.seatedVarOff
        .. " pullBails=" .. bailed .. " crewDown=" .. m.pullCrewDown .. " heliFresh=" .. m.fresh
end

return D2
