ProjectALife = ProjectALife or {}

local Models = {
    adapters = {},
    default = "uh1",
    order = { "uh1", "blackhawk" },
    notInstalled = "The Black Hawk model files are missing from the A-Life install",
    switchedOff = "The Black Hawk helicopter is switched off in the sandbox",
    profiles = {
        uh1 = {
            id = "uh1",
            script = "Base.ALifeHeli",
            label = "Helicopter",
            crewCount = 3,
        },
        blackhawk = {
            id = "blackhawk",
            script = "Base.ALifeBlackHawk",
            verify = true,
            label = "Black Hawk",
            switch = "Helicopter2_Enabled",
            crewCount = 4,
            seatOrder = { 0, 1, 2, 3 },
            dropSeatOrder = { 0, 1, 2, 3 },
            crewLimit = { orbit = 4, passby = 4, drop = 4 },
            rotors = {
                { solid = "ALifeBHMainRotor", blur = "ALifeBHMainBlur" },
                { solid = "ALifeBHTailRotor", blur = "ALifeBHTailBlur" },
            },
            ropes = { "ALifeBHRescueLadder" },
            ropeModel = "Length4",
            ropeSet = { part = "ALifeBHRope", count = 18 },
            stopAnim = "Stop",
            parkAnim = "Park",
            spoolMs = 12000,
            runAnim = "Run",
            spinRefreshMs = 1500,
            gunner = {
                seats = { left = 2, right = 3 },
                parts = { left = "ALifeBHGunRight", right = "ALifeBHGunLeft" },
                aimAnim = "Aim0P0",
                fireAnim = "Fire0P0",
            },
        },
    },
    encounters = {
        heli_orbit = { profile = "uh1", kind = "orbit" },
        heli_pass = { profile = "uh1", kind = "passby" },
        heli_drop = { profile = "uh1", kind = "drop" },
        heli2_orbit = { profile = "blackhawk", kind = "orbit" },
        heli2_pass = { profile = "blackhawk", kind = "passby" },
        heli2_drop = { profile = "blackhawk", kind = "drop" },
    },
    defaultShare = 30,
}
ProjectALife.HeliModels = Models

function Models.reset()
    Models.adapters = {}
    Models.fallbackSeen = {}
end

function Models.get(id)
    return Models.profiles[tostring(id or "")]
end

function Models.forScript(name)
    name = tostring(name or "")
    for _, id in ipairs(Models.order) do
        local profile = Models.profiles[id]
        if profile.script == name then return profile end
    end
    return Models.profiles[Models.default]
end

function Models.forCar(car)
    if car == nil or type(car.getScript) ~= "function" then return Models.profiles[Models.default] end
    local script = car:getScript()
    if script == nil or type(script.getFullName) ~= "function" then return Models.profiles[Models.default] end
    return Models.forScript(script:getFullName())
end

function Models.forEncounter(id)
    local row = Models.encounters[tostring(id or "")]
    if row == nil then return nil, nil end
    return Models.profiles[row.profile], row.kind
end

function Models.scriptExists(script)
    if type(Models.adapters.scriptExists) == "function" then return Models.adapters.scriptExists(script) == true end
    if type(getScriptManager) ~= "function" then return false end
    local manager = getScriptManager()
    if manager == nil or type(manager.getVehicle) ~= "function" then return false end
    return manager:getVehicle(script) ~= nil
end

Models.fallbackSeen = {}

function Models.guardOn()
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" then return true end
    return lab.enabled("heli_visual_guard") == true
end

function Models.isHeliScript(name)
    name = tostring(name or "")
    for _, id in ipairs(Models.order) do
        if Models.profiles[id].script == name then return true end
    end
    return false
end

function Models.wrongOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("bugsui_heli_wrongscript") == true
end

function Models.wrongScript(car)
    if car == nil or type(car.getScript) ~= "function" then return nil end
    local ok, script = pcall(car.getScript, car)
    if not ok or script == nil or type(script.getFullName) ~= "function" then return nil end
    local name = script:getFullName()
    if type(name) ~= "string" or name == "" or Models.isHeliScript(name) then return nil end
    return name
end

function Models.narrowOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("carsheli_heli_narrow") == true
end

function Models.scriptResolved(car)
    if car == nil or type(car.getScript) ~= "function" then return true end
    local ok, script = pcall(car.getScript, car)
    if not ok or script == nil or type(script.getFullName) ~= "function" then return false end
    local name = script:getFullName()
    return type(name) == "string" and name ~= ""
end

function Models.carVerdict(car)
    if not Models.guardOn() then
        local wrong = Models.wrongOn() and Models.wrongScript(car) or nil
        if wrong ~= nil then return false, "not_heli_script:" .. wrong end
        return true
    end
    if car == nil then return false, "no_vehicle" end
    if type(car.getScript) ~= "function" then return true end
    local ok, script = pcall(car.getScript, car)
    if not ok or script == nil then return false, "script_unresolved" end
    if type(script.getFullName) ~= "function" then return true end
    local name = script:getFullName()
    if Models.isHeliScript(name) then return true end
    return false, "not_heli_script:" .. tostring(name)
end

function Models.spawnable(script)
    if not Models.guardOn() then return true end
    if not Models.isHeliScript(script) then return false, "not_heli_script:" .. tostring(script) end
    if not Models.scriptExists(script) then return false, "script_missing:" .. tostring(script) end
    return true
end

function Models.fallback(key, reason, flightId, script)
    key = tostring(key)
    if Models.fallbackSeen[key] then return end
    Models.fallbackSeen[key] = true
    Models.fallbackCount = (Models.fallbackCount or 0) + 1
    local line = "heli_visual_fallback " .. tostring(reason) .. " script=" .. tostring(script or key)
    if flightId ~= nil then line = line .. " flight=" .. tostring(flightId) end
    if type(Models.adapters.log) == "function" then return Models.adapters.log(line) end
    print("[ALIFE-HELI] " .. line)
end

function Models.vet(car, script, flightId)
    if car == nil then return nil end
    local ok, why = Models.carVerdict(car)
    if ok then return car end
    pcall(function() if type(car.permanentlyRemove) == "function" then car:permanentlyRemove() end end)
    Models.fallback(tostring(script) .. ":" .. tostring(why), why, flightId, script)
    return nil
end

function Models.installed(profile)
    if type(profile) ~= "table" then return false end
    if profile.verify ~= true then return true end
    return Models.scriptExists(profile.script)
end

function Models.switchOn(profile)
    if type(profile) ~= "table" or profile.switch == nil then return true end
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) ~= "table" then return true end
    local value = vars[profile.switch]
    if value == nil then return true end
    return value == true
end

function Models.usable(profile)
    return Models.installed(profile) and Models.switchOn(profile)
end

function Models.refusal(profile)
    if type(profile) ~= "table" then return "unknown_helicopter" end
    if not Models.installed(profile) then return Models.notInstalled end
    if not Models.switchOn(profile) then return Models.switchedOff end
    return nil
end

function Models.seatOrder(profile, kind)
    if type(profile) ~= "table" then return nil end
    if kind == "drop" then return profile.dropSeatOrder end
    return profile.seatOrder
end

function Models.crewLimit(profile, kind)
    if type(profile) ~= "table" or type(profile.crewLimit) ~= "table" then return nil end
    return profile.crewLimit[kind]
end

function Models.share()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = nil
    if type(vars) == "table" then value = tonumber(vars.Helicopter2_Share) end
    if value == nil then return Models.defaultShare end
    return math.max(0, math.min(100, math.floor(value)))
end

function Models.dropEncounter(roll, crew)
    local profile = Models.profiles.blackhawk
    local limit = Models.crewLimit(profile, "drop")
    if limit == nil or (tonumber(crew) or 0) > limit then return "heli_drop" end
    if not Models.usable(profile) then return "heli_drop" end
    local share = Models.share()
    if share <= 0 then return "heli_drop" end
    if (tonumber(roll) or 1) * 100 < share then return "heli2_drop" end
    return "heli_drop"
end

function Models.encounterReady(definition)
    if type(definition) ~= "table" or definition.aircraftProfile == nil then return true end
    return Models.usable(Models.get(definition.aircraftProfile))
end

return Models
