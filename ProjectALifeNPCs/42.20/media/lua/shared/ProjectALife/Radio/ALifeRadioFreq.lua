require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Radio/ALifeRadioReserved"

ProjectALife = ProjectALife or {}

if ProjectALife.RadioFreq ~= nil then return ProjectALife.RadioFreq end

local Reserved = ProjectALife.RadioReserved

local Freq = {
    live = {},
    attempted = {},
    found = {},
    tries = {},
    checked = false,
    shift = nil,
    metrics = { checked = 0, reserved = 0, detected = 0, moved = 0, migrated = 0, unresolved = 0, faults = 0 },
}
ProjectALife.RadioFreq = Freq

function Freq.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function Freq.isClient()
    return type(isClient) == "function" and isClient() == true
end

function Freq.mhz(frequency)
    return string.format("%.1f", (tonumber(frequency) or 0) / 1000)
end

function Freq.radio()
    if type(getZomboidRadio) ~= "function" then return nil end
    return getZomboidRadio()
end

function Freq.sandbox()
    if SandboxVars == nil then return nil end
    local vars = SandboxVars.ALife
    if type(vars) == "table" then return vars end
    return nil
end

function Freq.nominal(row)
    local value = row.frequency
    if row.option ~= nil then
        local vars = Freq.sandbox()
        local picked = nil
        if vars ~= nil then picked = tonumber(vars[row.option]) end
        if picked ~= nil then value = math.floor(picked) end
    end
    return math.max(row.low, math.min(row.high, value))
end

function Freq.enabled(row)
    local gate = row.gate
    if gate == nil then return true end
    if gate.experiment ~= nil and not Freq.on(gate.experiment) then return false end
    if gate.sandbox ~= nil then
        local vars = Freq.sandbox()
        if vars ~= nil and vars[gate.sandbox] == false then return false end
    end
    return true
end

function Freq.modData()
    if type(getGameTime) ~= "function" then return nil end
    local time = getGameTime()
    if time == nil or type(time.getModData) ~= "function" then return nil end
    return time:getModData()
end

function Freq.state(create)
    local data = Freq.modData()
    if data == nil then return nil end
    local state = data[Reserved.stateKey]
    if type(state) ~= "table" then
        if create ~= true then return nil end
        state = { assigned = {}, moved = 0, migrated = 0 }
        data[Reserved.stateKey] = state
    end
    if type(state.assigned) ~= "table" then state.assigned = {} end
    return state
end

function Freq.assigned(key)
    if not Freq.on("radioclash_resolve") then return nil end
    local state = Freq.state(false)
    if state == nil then return nil end
    return tonumber(state.assigned[key])
end

function Freq.target(row)
    local assigned = Freq.assigned(row.key)
    if assigned ~= nil then return assigned end
    return Freq.nominal(row)
end

function Freq.reservedRow(frequency)
    for _, row in ipairs(Reserved.entries) do
        if Freq.enabled(row) and (Freq.nominal(row) == frequency or Freq.target(row) == frequency) then return row end
    end
    return nil
end

function Freq.occupant(radio, manager, frequency, uuid)
    if radio == nil or type(radio.getChannelName) ~= "function" then return nil end
    local name = radio:getChannelName(frequency)
    if name == nil or name == "" then return nil end
    if manager ~= nil then
        local mine = manager:getRadioChannel(uuid)
        if mine ~= nil and mine:GetFrequency() == frequency then return nil end
    end
    return tostring(name)
end

function Freq.sequence(key)
    local row = Reserved.entry(key)
    if row == nil then return {} end
    local list, seen = {}, {}
    local function add(value)
        value = tonumber(value)
        if value ~= nil and seen[value] == nil then
            seen[value] = true
            list[#list + 1] = value
        end
    end
    local nominal = Freq.nominal(row)
    if not Freq.on("radioclash_resolve") then
        add(nominal)
        for _, value in ipairs(row.alternates) do add(value) end
        return list
    end
    add(Freq.assigned(key))
    add(nominal)
    for _, value in ipairs(row.alternates) do add(value) end
    local step = Reserved.step
    local base = math.floor(nominal / step + 0.5) * step
    for distance = 1, 40 do
        local up, down = base + distance * step, base - distance * step
        if up >= row.low and up <= row.high then add(up) end
        if down >= row.low and down <= row.high then add(down) end
    end
    return list
end

function Freq.log(text)
    print("[ALIFE-RADIO] " .. text)
end

function Freq.fault(stage, err)
    Freq.metrics.faults = Freq.metrics.faults + 1
    if Freq.metrics.faults <= 3 then Freq.log("frequency " .. tostring(stage) .. " failed: " .. string.sub(tostring(err), 1, 160)) end
end

function Freq.noteManager(manager)
    if manager ~= nil then Freq.manager = manager end
end

function Freq.refreshShift()
    Freq.shift = nil
    if not Freq.on("radioclash_resolve") then return end
    for _, row in ipairs(Reserved.entries) do
        local live = Freq.live[row.key]
        if row.label ~= nil and live ~= nil and Freq.mhz(live) ~= row.label then
            Freq.shift = { from = row.label, to = Freq.mhz(live) }
        end
    end
end

function Freq.settle(row, frequency, nominal, occupant)
    Freq.live[row.key] = frequency
    if Freq.on("radioclash_resolve") then
        if frequency == nominal then
            local state = Freq.state(false)
            if state ~= nil then state.assigned[row.key] = nil end
        else
            local state = Freq.state(true)
            if state ~= nil and tonumber(state.assigned[row.key]) ~= frequency then
                state.assigned[row.key] = frequency
                state.moved = (tonumber(state.moved) or 0) + 1
            end
            Freq.metrics.moved = Freq.metrics.moved + 1
            Freq.log(row.name .. " moved from " .. Freq.mhz(nominal) .. " to " .. Freq.mhz(frequency)
                .. " MHz (" .. tostring(occupant or "taken") .. " sits on " .. Freq.mhz(nominal) .. ")")
        end
    end
    Freq.refreshShift()
end

function Freq.attempt(key, manager)
    Freq.noteManager(manager)
    Freq.attempted[key] = true
end

function Freq.claim(key, manager, make)
    local row = Reserved.entry(key)
    if row == nil or type(make) ~= "function" then return nil end
    Freq.attempt(key, manager)
    local radio = Freq.radio()
    local nominal = Freq.nominal(row)
    local resolving = Freq.on("radioclash_resolve")
    local nominalOccupant = nil
    for _, frequency in ipairs(Freq.sequence(key)) do
        local occupant = nil
        if resolving then occupant = Freq.occupant(radio, manager, frequency, row.uuid) end
        if occupant ~= nil then
            if frequency == nominal then
                nominalOccupant = occupant
                Freq.metrics.detected = Freq.metrics.detected + 1
            end
        else
            local channel = make(frequency)
            if channel ~= nil then
                local actual = frequency
                if type(channel.GetFrequency) == "function" then actual = tonumber(channel:GetFrequency()) or frequency end
                Freq.settle(row, actual, nominal, nominalOccupant)
                return channel, actual
            end
            if frequency == nominal then
                Freq.metrics.detected = Freq.metrics.detected + 1
                nominalOccupant = nominalOccupant or "another channel"
            end
        end
    end
    return nil
end

function Freq.scan(row)
    if Freq.found[row.key] ~= nil then return Freq.found[row.key] end
    local attempts = Freq.tries[row.key] or 0
    if attempts >= 3 then return nil end
    Freq.tries[row.key] = attempts + 1
    local radio = Freq.radio()
    if radio == nil or type(radio.getChannelName) ~= "function" then return nil end
    for frequency = row.low, row.high, Reserved.step do
        if radio:getChannelName(frequency) == row.name then
            Freq.found[row.key] = frequency
            return frequency
        end
    end
    return nil
end

function Freq.get(key)
    local row = Reserved.entry(key)
    if row == nil then return nil end
    if Freq.live[key] ~= nil then return Freq.live[key] end
    if Freq.on("radioclash_resolve") then
        if Freq.isClient() then
            local seen = Freq.scan(row)
            if seen ~= nil then return seen end
        end
        local assigned = Freq.assigned(key)
        if assigned ~= nil then return assigned end
    end
    return Freq.nominal(row)
end

function Freq.label(key)
    return Freq.mhz(Freq.get(key))
end

function Freq.relabel(text)
    local shift = Freq.shift
    if shift == nil or type(text) ~= "string" then return text end
    local out, at = {}, 1
    while true do
        local first, last = string.find(text, shift.from, at, true)
        if first == nil then break end
        local before = nil
        if first > 1 then before = string.byte(text, first - 1) end
        local after = string.byte(text, last + 1)
        local digitBefore = before ~= nil and before >= 48 and before <= 57
        local digitAfter = after ~= nil and after >= 48 and after <= 57
        if digitBefore or digitAfter then
            out[#out + 1] = string.sub(text, at, last)
        else
            out[#out + 1] = string.sub(text, at, first - 1) .. shift.to
        end
        at = last + 1
    end
    out[#out + 1] = string.sub(text, at)
    return table.concat(out)
end

function Freq.vanillaRow()
    local data = Freq.modData()
    if data == nil then return nil end
    local list = data.dynamicRadio
    if type(list) ~= "table" then return nil end
    for _, row in ipairs(list) do
        if type(row) == "table" and row.uuid == Reserved.vanillaUuid then return row end
    end
    return nil
end

function Freq.pickVanilla(radio, old)
    local low, high = Reserved.vanillaLow, Reserved.vanillaHigh
    for _ = 1, 12 do
        local pick = tonumber(radio:getRandomFrequency(low, high))
        if pick ~= nil and pick ~= old and Freq.reservedRow(pick) == nil and radio:getChannelName(pick) == nil then return pick end
    end
    local step = Reserved.step
    for distance = 1, 100 do
        for _, pick in ipairs({ old + distance * step, old - distance * step }) do
            if pick >= low and pick <= high and Freq.reservedRow(pick) == nil and radio:getChannelName(pick) == nil then return pick end
        end
    end
    return nil
end

function Freq.migrate(radio)
    local saved = Freq.vanillaRow()
    if saved == nil then return nil end
    local old = tonumber(saved.freq)
    if old == nil or not Freq.on("radioclash_resolve") then return old end
    local hit = Freq.reservedRow(old)
    if hit == nil then return old end
    local pick = Freq.pickVanilla(radio, old)
    if pick == nil then return old end
    saved.freq = pick
    Freq.metrics.detected = Freq.metrics.detected + 1
    Freq.metrics.migrated = Freq.metrics.migrated + 1
    local state = Freq.state(true)
    if state ~= nil then state.migrated = (tonumber(state.migrated) or 0) + 1 end
    Freq.log("emergency broadcast moved from " .. Freq.mhz(old) .. " to " .. Freq.mhz(pick) .. " MHz, " .. hit.name .. " keeps " .. Freq.mhz(old))
    return pick
end

function Freq.before(manager)
    local plan = { placed = {} }
    Freq.noteManager(manager)
    Freq.live, Freq.attempted, Freq.checked, Freq.shift = {}, {}, false, nil
    local radio = Freq.radio()
    if radio == nil or type(radio.addChannelName) ~= "function" then return plan end
    local savedFreq = Freq.migrate(radio)
    if Freq.on("radioclash_reserve") then
        for _, row in ipairs(Reserved.entries) do
            if Freq.enabled(row) then
                local frequency = Freq.target(row)
                if frequency ~= savedFreq and radio:getChannelName(frequency) == nil then
                    radio:addChannelName(row.name, frequency, row.category)
                    plan.placed[#plan.placed + 1] = { frequency = frequency, name = row.name }
                    Freq.metrics.reserved = Freq.metrics.reserved + 1
                end
            end
        end
    end
    return plan
end

function Freq.after(manager, plan)
    local radio = Freq.radio()
    if radio ~= nil and type(plan) == "table" then
        for _, placed in ipairs(plan.placed) do
            if radio:getChannelName(placed.frequency) == placed.name then radio:removeChannelName(placed.frequency) end
        end
    end
    if manager ~= nil then
        local channel = manager:getRadioChannel(Reserved.vanillaUuid)
        if channel ~= nil then Freq.vanillaFrequency = channel:GetFrequency() end
    end
end

function Freq.entry(manager, isNewGame)
    local planned, plan = pcall(Freq.before, manager)
    if not planned then
        Freq.fault("reserve", plan)
        plan = { placed = {} }
    end
    local ok, err = pcall(Freq.original, manager, isNewGame)
    local released, why = pcall(Freq.after, manager, plan)
    if not released then Freq.fault("release", why) end
    if not ok then error(err, 0) end
end

function Freq.install()
    if Freq.installed == true then return true end
    if Freq.isClient() then return false end
    if type(DynamicRadio) ~= "table" or type(DynamicRadio.OnLoadRadioScripts) ~= "function" then return false end
    if type(Events) ~= "table" or Events.OnLoadRadioScripts == nil then return false end
    Freq.original = DynamicRadio.OnLoadRadioScripts
    Events.OnLoadRadioScripts.Remove(Freq.original)
    DynamicRadio.OnLoadRadioScripts = Freq.entry
    Events.OnLoadRadioScripts.Add(Freq.entry)
    Freq.installed = true
    return true
end

function Freq.uninstall()
    if Freq.installed ~= true then return false end
    Events.OnLoadRadioScripts.Remove(Freq.entry)
    DynamicRadio.OnLoadRadioScripts = Freq.original
    Events.OnLoadRadioScripts.Add(Freq.original)
    Freq.installed = false
    return true
end

function Freq.selfCheck()
    if Freq.isClient() or Freq.checked == true then return false end
    if not (Freq.on("radioclash_reserve") or Freq.on("radioclash_resolve")) then return false end
    local manager = Freq.manager
    if manager == nil then return false end
    Freq.checked = true
    local count, bad, notes = 0, 0, {}
    local vanilla = manager:getRadioChannel(Reserved.vanillaUuid)
    local vanillaFreq = nil
    if vanilla ~= nil then vanillaFreq = vanilla:GetFrequency() end
    for _, row in ipairs(Reserved.entries) do
        if Freq.enabled(row) and Freq.attempted[row.key] == true then
            count = count + 1
            local channel = manager:getRadioChannel(row.uuid)
            local live = nil
            if channel ~= nil then live = channel:GetFrequency() end
            if live == nil then
                bad = bad + 1
                notes[#notes + 1] = row.name .. " not registered on " .. Freq.mhz(Freq.nominal(row))
            elseif vanillaFreq ~= nil and live == vanillaFreq then
                bad = bad + 1
                notes[#notes + 1] = row.name .. " shares " .. Freq.mhz(live) .. " with the emergency broadcast"
            end
        end
    end
    Freq.metrics.checked = count
    Freq.metrics.unresolved = bad
    Freq.log("freq check: " .. tostring(count) .. " channels, collisions=" .. tostring(bad))
    if #notes > 0 then Freq.log("freq check detail: " .. table.concat(notes, "; ")) end
    return true
end

function Freq.blackboxText()
    local m = Freq.metrics
    if Freq.checked ~= true and m.detected == 0 and m.moved == 0 and m.migrated == 0 then return nil end
    local emergency = "n/a"
    if Freq.vanillaFrequency ~= nil then emergency = Freq.mhz(Freq.vanillaFrequency) end
    return "[ALIFE-BB] radio freq channels=" .. tostring(m.checked) .. " collisions=" .. tostring(m.unresolved)
        .. " detected=" .. tostring(m.detected) .. " moved=" .. tostring(m.moved)
        .. " migrated=" .. tostring(m.migrated) .. " emergency=" .. emergency
end

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Freq.selfCheck) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(Freq.selfCheck) end
end

return Freq
