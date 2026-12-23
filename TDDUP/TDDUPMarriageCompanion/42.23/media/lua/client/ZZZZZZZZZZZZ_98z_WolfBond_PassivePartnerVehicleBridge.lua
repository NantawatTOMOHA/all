-- WolfBond R14P4: reciprocal passive-partner vehicle bridge.
-- Narrow purpose: when direct-control owns the bonded spouse and the demoted
-- original player is in reciprocal Follow, mirror vehicle entry/exit without
-- adding another runtime event hook or changing R13X7B movement behavior.
WolfBond = WolfBond or {}
WolfBond.PassivePartnerVehicle = WolfBond.PassivePartnerVehicle or {}
local V = WolfBond.PassivePartnerVehicle

V.VERSION = "r14p4-reciprocal-passive-vehicle-follow"
V.state = V.state or {
    lastEnterAttemptTick = -9999,
    lastExitAttemptTick = -9999,
    lastPathTick = -9999,
    lastVehicle = nil,
    lastSeat = -1,
    ownsVehiclePath = false,
    wrapped = false,
    lastLogState = nil,
}

local function log(msg)
    print("[WolfBond PassiveVehicle R14P4] " .. tostring(msg))
end

local function currentTick()
    local st = TDDUPCompanionCore and TDDUPCompanionCore.state or nil
    return tonumber(st and st.tick or 0) or 0
end

local function getVehicle(ch)
    if not ch then return nil end
    local v = nil
    pcall(function()
        if ch.getVehicle then v = ch:getVehicle() end
        if not v and ch.getCurrentVehicle then v = ch:getCurrentVehicle() end
    end)
    return v
end

local function distToVehicle(vehicle, ch)
    local d = 999999
    if not vehicle or not ch then return d end
    pcall(function()
        if vehicle.DistTo then d = tonumber(vehicle:DistTo(ch)) or d end
    end)
    if d >= 999999 then
        pcall(function()
            local dx = (tonumber(vehicle:getX()) or 0) - (tonumber(ch:getX()) or 0)
            local dy = (tonumber(vehicle:getY()) or 0) - (tonumber(ch:getY()) or 0)
            d = math.sqrt(dx * dx + dy * dy)
        end)
    end
    return tonumber(d or 999999) or 999999
end

local function perfCount(name, n)
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then perf.Count(name, n or 1) end
end

local function perfActive(name, n)
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Active then perf.Active(name, n or 1) end
end

local function actorName(ch)
    if not ch then return "nil" end
    local value = nil
    pcall(function()
        if ch.getDescriptor and ch:getDescriptor() and ch:getDescriptor().getForename then
            value = ch:getDescriptor():getForename()
        end
        if (not value or value == "") and ch.getUsername then value = ch:getUsername() end
    end)
    return tostring(value or ch)
end

local function setLogState(state, extra)
    state = tostring(state or "unknown")
    if V.state.lastLogState == state then return end
    V.state.lastLogState = state
    log("state=" .. state .. (extra and (" " .. tostring(extra)) or ""))
end

function V.update(activeControlledActor)
    perfCount("passiveVehicle.update", 1)

    local D = WolfBond and WolfBond.DirectControl or nil
    local PP = WolfBond and WolfBond.PassivePartner or nil
    local ps = PP and PP.state or nil

    if not D or D.active ~= true or not activeControlledActor
        or not ps or ps.active ~= true or ps.target ~= activeControlledActor then
        V.state.lastLogState = nil
        return false
    end

    -- R14P4 is intentionally Follow-only. Stay-like passive holds must not
    -- be stolen by vehicle entry.
    if tostring(ps.mode or "") ~= "follow" then
        V.state.lastLogState = nil
        return false
    end

    local passive = ps.actor or D.originalPlayer
    if not passive or passive == activeControlledActor then return false end
    if RR and RR.Household and RR.Household.isHeld(passive) then return false end

    local activeVehicle = getVehicle(activeControlledActor)
    local passiveVehicle = getVehicle(passive)
    local core = TDDUPCompanionCore
    local tick = currentTick()
    if core and core.vehicleBoardHold and core.vehicleBoardHold(passive) then
        if activeVehicle then
            ps.ownsMovement = false
            ps.ownsPathAction = false
            ps.followEngaged = false
            if ps.brain then ps.brain.lastAction = "HF92-vehicle-board-hold" end
            return true
        elseif not passiveVehicle then
            core.vehicleBoardHold(passive, false)
        end
    end

    if activeVehicle then
        perfActive("passiveVehicle.activeVehicle", 1)

        -- Vehicle state owns movement while boarding/riding. The wrapped
        -- R13X7B Follow update is skipped whenever this function returns true.
        if ps.ownsPathAction == true and core and core.safeClearVehicleTimedActions then
            pcall(core.safeClearVehicleTimedActions, passive)
        end
        ps.ownsMovement = false
        ps.ownsPathAction = false
        ps.followEngaged = false
        if ps.brain then ps.brain.lastAction = "reciprocal-vehicle-follow" end

        if passiveVehicle == activeVehicle then
            perfActive("passiveVehicle.riding", 1)
            local seat = -1
            if core and core.vehicleSeatSafe then
                pcall(function() seat = core.vehicleSeatSafe(activeVehicle, passive) end)
            end
            V.state.lastVehicle = activeVehicle
            V.state.lastSeat = tonumber(seat or -1) or -1
            setLogState("riding", "actor=" .. actorName(passive) .. " seat=" .. tostring(V.state.lastSeat))
            return true
        end

        if passiveVehicle and passiveVehicle ~= activeVehicle then
            if core and core.directExitVehicle and (tick - V.state.lastExitAttemptTick) >= 60 then
                V.state.lastExitAttemptTick = tick
                pcall(core.directExitVehicle, passive, nil, passiveVehicle, "reciprocal-switch-vehicle")
                perfCount("passiveVehicle.exitAttempt", 1)
            end
            setLogState("leaving-other-vehicle", "actor=" .. actorName(passive))
            return true
        end

        if not core or type(core.chooseFollowerSeat) ~= "function"
            or type(core.directEnterVehicle) ~= "function" then
            setLogState("helpers-missing")
            return true
        end

        local seat = -1
        pcall(function() seat = core.chooseFollowerSeat(activeVehicle, passive, activeControlledActor) end)
        seat = tonumber(seat or -1) or -1
        if seat < 0 then
            perfActive("passiveVehicle.noSeat", 1)
            setLogState("no-open-seat", "actor=" .. actorName(passive))
            return true
        end

        local d = distToVehicle(activeVehicle, passive)
        local boardDistance = tonumber(core.state and core.state.vehicleBoardingDistance or 6.0) or 6.0
        if d <= boardDistance then
            local retry = tonumber(core.state and core.state.vehicleEnterRetryTicks or 40) or 40
            if (tick - V.state.lastEnterAttemptTick) >= retry then
                V.state.lastEnterAttemptTick = tick
                perfCount("passiveVehicle.enterAttempt", 1)
                local ok, entered = pcall(core.directEnterVehicle, passive, nil, activeVehicle, seat)
                if ok and entered == true then
                    V.state.lastVehicle = activeVehicle
                    V.state.lastSeat = seat
                    V.state.ownsVehiclePath = false
                    perfCount("passiveVehicle.enterSuccess", 1)
                    setLogState("boarded", "actor=" .. actorName(passive)
                        .. " driver=" .. actorName(activeControlledActor)
                        .. " seat=" .. tostring(seat))
                else
                    perfCount("passiveVehicle.enterFailed", 1)
                    setLogState("enter-failed", "actor=" .. actorName(passive)
                        .. " seat=" .. tostring(seat))
                end
            end
            return true
        end

        if type(core.tryPathToVehicleSeat) == "function" and (tick - V.state.lastPathTick) >= 44 then
            V.state.lastPathTick = tick
            local ok, pathing = pcall(core.tryPathToVehicleSeat, passive, activeVehicle, seat)
            if ok and pathing == true then
                V.state.ownsVehiclePath = true
                perfCount("passiveVehicle.pathRequest", 1)
            end
        end
        pcall(function() if passive.setRunning then passive:setRunning(true) end end)
        setLogState("boarding", "actor=" .. actorName(passive)
            .. " seat=" .. tostring(seat)
            .. " d=" .. string.format("%.2f", d))
        return true
    end

    if passiveVehicle then
        perfActive("passiveVehicle.exitPending", 1)
        if core and type(core.directExitVehicle) == "function"
            and (tick - V.state.lastExitAttemptTick) >= 60 then
            V.state.lastExitAttemptTick = tick
            perfCount("passiveVehicle.exitAttempt", 1)
            local ok, exited = pcall(core.directExitVehicle, passive, nil, passiveVehicle, "reciprocal-driver-exit")
            if ok and exited == true then
                perfCount("passiveVehicle.exitSuccess", 1)
                V.state.lastVehicle = nil
                V.state.lastSeat = -1
                V.state.ownsVehiclePath = false
                setLogState("exited", "actor=" .. actorName(passive))
            else
                perfCount("passiveVehicle.exitFailed", 1)
                setLogState("exit-wait", "actor=" .. actorName(passive))
            end
        end
        return true
    end

    -- R14P5 diagnostic: live R14P4 proved boarding, but the passive actor later
    -- returned to on-foot Follow without our explicit exit helper reporting a
    -- success. Record that external/native transition without changing behavior.
    if V.state.lastVehicle ~= nil and passiveVehicle == nil then
        perfCount("passiveVehicle.externalExitObserved", 1)
        setLogState("external-exit-observed", "actor=" .. actorName(passive))
        V.state.lastVehicle = nil
        V.state.lastSeat = -1
    end

    -- If the controlled spouse left before the passive partner boarded, cancel
    -- only the vehicle path action that this bridge itself requested, then hand
    -- movement ownership straight back to untouched R13X7B Follow.
    if V.state.ownsVehiclePath == true then
        if core and core.safeClearVehicleTimedActions then
            pcall(core.safeClearVehicleTimedActions, passive)
        end
        V.state.ownsVehiclePath = false
        perfCount("passiveVehicle.pathCanceled", 1)
    end

    V.state.lastLogState = nil
    return false
end

function V.install()
    local PP = WolfBond and WolfBond.PassivePartner or nil
    if not PP or type(PP.update) ~= "function" then
        return false, "passive_partner_missing"
    end
    if PP.__R14P4VehicleWrapped == true then
        V.state.wrapped = true
        return true, "already_wrapped"
    end

    local rawUpdate = PP.update
    PP.update = function(activeControlledActor)
        local handled = false
        local ok, result = pcall(V.update, activeControlledActor)
        if ok then
            handled = result == true
        else
            log("update failed fail-open reason=" .. tostring(result))
        end
        if handled then return end
        return rawUpdate(activeControlledActor)
    end
    PP.__R14P4VehicleWrapped = true
    V.state.wrapped = true
    return true, "wrapped"
end

local okInstall, whyInstall = V.install()
if not okInstall and Events and Events.OnGameStart then
    Events.OnGameStart.Add(function()
        local ok, why = V.install()
        log("late install result=" .. tostring(ok) .. " reason=" .. tostring(why))
    end)
end

log("loaded " .. V.VERSION
    .. " followOnly=true"
    .. " noNewTick=true"
    .. " wrapsPassiveUpdate=true"
    .. " initialInstall=" .. tostring(okInstall)
    .. " reason=" .. tostring(whyInstall))
