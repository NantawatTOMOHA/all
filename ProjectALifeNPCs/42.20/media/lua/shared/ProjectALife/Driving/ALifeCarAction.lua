ProjectALife = ProjectALife or {}

local Car = {
    settings = {
        passReach = 25,
        passCorridor = 9,
        lapCap = 2,
        lapGapMs = 9000,
        approachMs = 30000,
        runMs = 20000,
        brakeMs = 12000,
        parkMs = 6000,
        dismountMs = 9000,
        coverMs = 15000,
        lossShare = 0.4,
        callCap = 2,
        callCooldownHours = 6,
        callPendingMs = 180000,
        odds = 2.5,
        oddsHoldMs = 6000,
        boardReach = 12,
        boardMs = 15000,
        leaveMs = 60000,
        pursuedLeaveMs = 300000,
        contactReach = 3,
        wakeReach = 60,
        approachKmh = 55,
        exitKmh = 75,
        shotMinMs = 350,
        recordCap = 6,
        beatMs = 500,
        staleMs = 240000,
        chaseMs = 320000,
        chaseKmh = 75,
    },
    kinds = { drive_by = true, pull_up = true, reinforce = true, drive_off = true },
    phases = {
        drive_by = { "approach", "run", "break_off", "chase", "done" },
        pull_up = { "brake", "park", "dismount", "cover", "outcome", "done" },
        reinforce = { "call", "pending", "arrived", "done" },
        drive_off = { "call", "board", "leave", "done" },
    },
    switchFor = {
        drive_by = "carDriveBy",
        pull_up = "carPullUp",
        reinforce = "carReinforcements",
        drive_off = "carDriveOff",
    },
    metrics = {},
}
ProjectALife.CarAction = Car

function Car.reset()
    Car.metrics = { started = 0, refused = 0, refusedBy = {}, fired = 0, held = 0,
        calls = 0, leaves = 0, expired = 0 }
end

Car.reset()

function Car.count(name, bucket)
    Car.metrics[name] = (Car.metrics[name] or 0) + 1
    if bucket == nil then return end
    local by = Car.metrics.refusedBy
    by[bucket] = (by[bucket] or 0) + 1
end

function Car.reach()
    local fx = ProjectALife.CarsFx
    if fx ~= nil then return fx.reach(Car.settings.passReach) end
    return Car.settings.passReach
end

function Car.number(value, fallback)
    value = tonumber(value)
    if value == nil or value ~= value then return fallback end
    return value
end

function Car.stamp(record, field, now, ms)
    if type(record) ~= "table" then return end
    record[field] = Car.number(now, 0) + Car.number(ms, 0)
end

function Car.leased(record, field, now)
    if type(record) ~= "table" then return false end
    local until_ = tonumber(record[field])
    if until_ == nil then return false end
    return Car.number(now, 0) < until_
end

function Car.phaseIndex(kind, phase)
    local list = Car.phases[kind]
    if list == nil then return nil end
    for index = 1, #list do
        if list[index] == phase then return index end
    end
    return nil
end

function Car.nextPhase(kind, phase)
    local index = Car.phaseIndex(kind, phase)
    local list = Car.phases[kind]
    if index == nil or list == nil then return nil end
    return list[math.min(#list, index + 1)]
end

function Car.switchOn(facts, kind)
    local switches
    if type(facts) == "table" then switches = facts.switches end
    local name = Car.switchFor[kind]
    if type(switches) ~= "table" or name == nil then return true end
    local value = switches[name]
    if value == nil then return true end
    return value == true
end

function Car.carUsable(facts)
    if type(facts) ~= "table" then return false, "no_facts" end
    if facts.carLoaded == false then return false, "car_unloaded" end
    if facts.carPlayerOwned == true then return false, "player_car" end
    if facts.carWrecked == true then return false, "car_wrecked" end
    return true
end

function Car.drivable(facts)
    local usable, reason = Car.carUsable(facts)
    if not usable then return false, reason end
    if facts.carUpright == false then return false, "car_on_roof" end
    if Car.number(facts.carFuel, 0) <= 0 then return false, "car_dry_tank" end
    if facts.carEngineWorks == false then return false, "car_engine_dead" end
    if Car.number(facts.freeSeats, 0) <= 0 then return false, "car_no_seat" end
    return true
end

function Car.mayStart(kind, facts, now)
    if Car.kinds[kind] ~= true then return false, "unknown_kind" end
    facts = type(facts) == "table" and facts or {}
    if not Car.switchOn(facts, kind) then return false, "switch_off" end
    if facts.moduleAllows == false then return false, "module_off" end
    if Car.number(facts.liveRecords, 0) >= Car.settings.recordCap then return false, "record_cap" end
    if facts.hasRecord == true then return false, "already_running" end
    if Car.number(facts.crewSize, 0) <= 0 then return false, "no_crew" end
    if kind == "drive_off" then
        local ok, reason = Car.carUsable(facts)
        if not ok then return false, reason end
    elseif kind ~= "reinforce" then
        local ok, reason = Car.drivable(facts)
        if not ok then return false, reason end
    end
    if kind == "drive_by" or kind == "pull_up" then
        if Car.number(facts.seatedCrew, 0) <= 0 then return false, "crew_not_aboard" end
        if facts.targetKnown ~= true then return false, "no_target" end
        if facts.hostileScope ~= true then return false, "not_hostile" end
    end
    if kind == "drive_by" then
        if Car.number(facts.shooters, 0) <= 0 then return false, "no_shooter" end
        if Car.number(facts.corridorDistance, 1e9) > Car.settings.passCorridor then
            return false, "no_road_corridor"
        end
    end
    if kind == "reinforce" then
        local allowed, why = Car.callAllowed(facts, now)
        if not allowed then return false, why end
    end
    if kind == "drive_off" then
        if Car.leaveReason(facts, now) == nil then return false, "no_reason_to_leave" end
        if Car.number(facts.carDistance, 1e9) > Car.settings.boardReach then return false, "car_too_far" end
    end
    return true
end

function Car.begin(kind, facts, now)
    local allowed, reason = Car.mayStart(kind, facts, now)
    if not allowed then
        Car.count("refused", reason)
        return nil, reason
    end
    local record = {
        kind = kind,
        phase = Car.phases[kind][1],
        startedAtMs = Car.number(now, 0),
        laps = 0,
    }
    if type(facts) == "table" then
        record.groupId = facts.groupId
        record.playerKey = facts.playerKey
    end
    Car.stamp(record, "phaseUntilMs", now, Car.phaseMs(kind, record.phase))
    Car.stamp(record, "staleAtMs", now, Car.settings.staleMs)
    if kind == "drive_off" then record.leaveReason = Car.leaveReason(facts, now) end
    Car.count("started")
    return record
end

function Car.phaseMs(kind, phase)
    local s = Car.settings
    if kind == "drive_by" then
        if phase == "approach" then return s.approachMs end
        if phase == "run" then return s.runMs end
        if phase == "break_off" then return s.lapGapMs end
        if phase == "chase" then return s.chaseMs end
    elseif kind == "pull_up" then
        if phase == "brake" then return s.brakeMs end
        if phase == "park" then return s.parkMs end
        if phase == "dismount" then return s.dismountMs end
        if phase == "cover" then return s.coverMs end
    elseif kind == "reinforce" then
        if phase == "call" then return s.callPendingMs end
        if phase == "pending" then return s.callPendingMs end
    elseif kind == "drive_off" then
        if phase == "call" then return s.boardMs end
        if phase == "board" then return s.boardMs end
        if phase == "leave" then return s.leaveMs end
    end
    return s.staleMs
end

function Car.expired(record, now)
    if type(record) ~= "table" then return true end
    if record.phase == "done" then return true end
    return not Car.leased(record, "staleAtMs", now)
end

function Car.firing(record, facts, now)
    if type(record) ~= "table" or record.kind ~= "drive_by" then return false, "wrong_kind" end
    if record.phase ~= "run" and not (record.phase == "chase" and record.pursuitEncounter) then return false, "not_on_the_run" end
    facts = type(facts) == "table" and facts or {}
    if facts.seatIsDriver == true then return false, "driver_never_fires" end
    if facts.windowSideOpen ~= true then return false, "no_window_on_that_side" end
    local fire = ProjectALife.CarFire
    if fire ~= nil then
        local ok, _, why = fire.rule({ seat = 1, speedKmh = facts.speedKmh, windowOpen = true, weaponKind = facts.weaponKind or "long",
            hostileScope = facts.hostileScope == true, exiting = facts.exiting, pursuit = record.pursuitEncounter ~= nil }, facts.fireMode)
        if not ok then
            if why == "scope" then why = "not_hostile" end
            return false, why
        end
    end
    if facts.hostileScope ~= true then return false, "not_hostile" end
    if facts.lineOfSight ~= true then return false, "no_line" end
    if Car.number(facts.targetDistance, 1e9) > Car.reach() then return false, "out_of_reach" end
    Car.count("fired")
    return true
end

function Car.outcome(facts)
    facts = type(facts) == "table" and facts or {}
    if facts.warningOn ~= true then return "combat", "kill_on_sight" end
    if facts.playerDangerous == true then return "combat", "player_dangerous" end
    if facts.robberyBloc == true and facts.robberyReady == true then return "holdup", "crime_bloc" end
    return "talk", "call_out"
end

function Car.callAllowed(facts, now)
    facts = type(facts) == "table" and facts or {}
    if facts.hasRadio ~= true then return false, "no_radio" end
    if facts.raidWaves == true then return false, "raid_owns_waves" end
    if facts.callPending == true then return false, "call_in_flight" end
    if Car.number(facts.callsMade, 0) >= Car.settings.callCap then return false, "call_cap" end
    local hours = Car.number(facts.hoursSinceCall, 1e9)
    if hours < Car.settings.callCooldownHours then return false, "call_cooldown" end
    if facts.worldSlots ~= nil and Car.number(facts.worldSlots, 0) <= 0 then return false, "world_full" end
    if facts.roadReaches == false then return false, "no_road_to_scene" end
    local lost = Car.number(facts.lostShare, 0)
    if lost < Car.settings.lossShare and facts.leaderDown ~= true then return false, "losses_too_light" end
    if facts.holdingField ~= true then return false, "not_holding_field" end
    return true
end

function Car.leaveReason(facts, now)
    facts = type(facts) == "table" and facts or {}
    if facts.mission == "drop" then return "drop_done" end
    if facts.moraleBroken == true then return "morale" end
    if facts.dry == true then return "dry" end
    local odds = Car.number(facts.odds, 0)
    if odds >= Car.settings.odds and Car.number(facts.oddsHeldMs, 0) >= Car.settings.oddsHoldMs then
        return "outnumbered"
    end
    return nil
end

function Car.boardable(record, facts)
    local ok, reason = Car.drivable(facts)
    if not ok then return false, reason end
    facts = type(facts) == "table" and facts or {}
    if Car.number(facts.carDistance, 1e9) > Car.settings.boardReach then return false, "car_too_far" end
    if facts.inContact == true and facts.disengaged ~= true then return false, "still_in_contact" end
    return true
end

function Car.protectedCar(record, now)
    if type(record) ~= "table" then return false end
    if record.phase == "done" then return false end
    if record.kind ~= "drive_off" and record.kind ~= "pull_up" then return false end
    return Car.leased(record, "staleAtMs", now)
end

function Car.advance(record, facts, now)
    if type(record) ~= "table" then return nil, "no_record" end
    facts = type(facts) == "table" and facts or {}
    if Car.expired(record, now) then
        if record.phase ~= "done" then Car.count("expired") end
        record.phase = "done"
        return "done", "expired"
    end
    local kind, phase = record.kind, record.phase
    if facts.abort == true then
        record.phase = "done"
        return "done", "aborted"
    end
    local holding = Car.leased(record, "phaseUntilMs", now)

    if kind == "drive_by" then
        if phase == "approach" then
            if facts.onPassLeg == true then return Car.enter(record, "run", now) end
            if not holding then return Car.enter(record, "break_off", now) end
            return phase, "closing"
        end
        if phase == "run" then
            if facts.passDone == true or not holding then
                record.laps = Car.number(record.laps, 0) + 1
                return Car.enter(record, "break_off", now)
            end
            return phase, "firing_window"
        end
        if phase == "break_off" then
            if Car.number(record.laps, 0) < Car.settings.lapCap and facts.canLapAgain == true then
                if not holding then return Car.enter(record, "approach", now) end
                return phase, "turning_round"
            end
            if facts.chase == true and not record.chased then
                record.chased = true
                return Car.enter(record, "chase", now)
            end
            record.phase = "done"
            return "done", "broke_off"
        end
        if phase == "chase" then
            if facts.chaseOver == true or not holding then
                record.phase = "done"
                return "done", facts.chaseWhy or "chase_over"
            end
            return phase, "chasing"
        end
    elseif kind == "pull_up" then
        if phase == "brake" then
            if facts.stopped == true then return Car.enter(record, "park", now) end
            if not holding then return Car.enter(record, "done", now) end
            return phase, "braking"
        end
        if phase == "park" then
            if facts.parked == true or not holding then return Car.enter(record, "dismount", now) end
            return phase, "parking"
        end
        if phase == "dismount" then
            if facts.allOut == true or not holding then return Car.enter(record, "cover", now) end
            return phase, "getting_out"
        end
        if phase == "cover" then
            if facts.inCover == true or not holding then
                record.outcome = Car.outcome(facts)
                Car.count("held")
                return Car.enter(record, "outcome", now)
            end
            return phase, "taking_cover"
        end
        if phase == "outcome" then
            if facts.outcomeDone == true then
                record.phase = "done"
                return "done", record.outcome or "resolved"
            end
            return phase, record.outcome or "resolving"
        end
    elseif kind == "reinforce" then
        if phase == "call" then
            Car.count("calls")
            record.calledAtMs = Car.number(now, 0)
            return Car.enter(record, "pending", now)
        end
        if phase == "pending" then
            if facts.backupArrived == true then return Car.enter(record, "arrived", now) end
            if not holding then
                record.phase = "done"
                return "done", "backup_never_came"
            end
            return phase, "waiting"
        end
        if phase == "arrived" then
            record.phase = "done"
            return "done", "backup_joined"
        end
    elseif kind == "drive_off" then
        if phase == "call" then
            if facts.crewCalled == true or not holding then return Car.enter(record, "board", now) end
            return phase, "calling_in"
        end
        if phase == "board" then
            local ok, reason = Car.boardable(record, facts)
            if not ok then
                if not holding then
                    record.phase = "done"
                    return "done", reason
                end
                return phase, reason
            end
            if facts.aboard == true then
                Car.count("leaves")
                return Car.enter(record, "leave", now)
            end
            if not holding then
                record.phase = "done"
                return "done", "boarding_timed_out"
            end
            return phase, "boarding"
        end
        if phase == "leave" then
            if facts.gone == true then
                record.phase = "done"
                return "done", "left"
            end
            if not holding then
                record.leaveStartedMs = record.leaveStartedMs or Car.number(now, 0)
                if facts.pursued == true and Car.number(now, 0) - record.leaveStartedMs < Car.settings.pursuedLeaveMs then
                    Car.stamp(record, "phaseUntilMs", now, Car.settings.leaveMs)
                    Car.stamp(record, "staleAtMs", now, Car.settings.leaveMs + 20000)
                    return phase, "pursued"
                end
                record.phase = "done"
                return "done", "left"
            end
            return phase, "driving_away"
        end
    end
    record.phase = "done"
    return "done", "unknown_phase"
end

function Car.enter(record, phase, now)
    record.phase = phase
    Car.stamp(record, "phaseUntilMs", now, Car.phaseMs(record.kind, phase))
    if phase == "chase" then Car.stamp(record, "staleAtMs", now, Car.settings.chaseMs + 20000) end
    return phase, "entered"
end

return Car
