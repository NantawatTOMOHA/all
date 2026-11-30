ProjectALife = ProjectALife or {}

local Doctor = { metrics = { runs = 0 } }
ProjectALife.SpawnDoctor = Doctor

Doctor.levels = { blocker = 1, limit = 2, note = 3 }

Doctor.hints = {
    { key = "livingfactions", name = "Living Factions" },
    { key = "companiondog", name = "Companion Dogs" },
}

Doctor.reasons = {
    no_point = "no free spot found",
    no_faction = "no faction fits the day",
    no_capacity = "the census has no room",
    no_profiles = "no free NPC profile",
    no_group = "no group could be built",
    group_empty = "the group came out empty",
    service_unavailable = "the spawn service is not ready",
}

function Doctor.normalize(text)
    return (string.gsub(string.lower(tostring(text or "")), "[^%w]", ""))
end

function Doctor.reasonText(code)
    local raw = tostring(code or "")
    if raw == "" or raw == "none" then return nil end
    local head = string.match(raw, "^(%S+)") or raw
    return Doctor.reasons[head] or raw
end

function Doctor.modHints(mods)
    local found, seen = {}, {}
    for _, mod in ipairs(mods or {}) do
        local haystack = Doctor.normalize(tostring(mod.id) .. tostring(mod.name))
        for _, hint in ipairs(Doctor.hints) do
            if not seen[hint.key] and string.find(haystack, hint.key, 1, true) ~= nil then
                seen[hint.key] = true
                found[#found + 1] = hint.name
            end
        end
    end
    return found
end

local function add(list, id, level, text, fix)
    list[#list + 1] = { id = id, level = level, text = text, fix = fix }
end

local function number(value, default)
    local n = tonumber(value)
    if n == nil or n ~= n then return default end
    return n
end

function Doctor.diagnose(facts)
    Doctor.metrics.runs = Doctor.metrics.runs + 1
    local out = {}
    local status, opt = facts.status, facts.opt or {}
    if facts.hasPlayer == false then
        add(out, "no_player", "blocker", "No player in the world yet", "Load into a save first")
    end
    for _, name in ipairs(facts.clashes or {}) do
        add(out, "clash", "blocker", "Mod clash: " .. tostring(name), "Enable only one A-Life build")
    end
    if status == nil then
        add(out, "no_status", "note", "No answer from the server yet", "Wait a moment, then check again")
    else
        if status.runtimeEnabled == false then
            add(out, "runtime_off", "blocker", "The A-Life runtime is off", "Turn the runtime on in Admin > World")
        elseif status.runtimeStarted == false then
            add(out, "runtime_starting", "limit", "The runtime has not started yet", "Wait for the world to finish loading")
        end
    end
    if opt.World_HostileEnabled == false then
        add(out, "hostile_off", "note", "Hostile groups are off", "Friendly and neutral groups still spawn")
    end
    local blocs = {}
    for _, row in ipairs(Doctor.blocs) do
        if opt[row[1]] == false then blocs[#blocs + 1] = row[2] end
    end
    if #blocs > 0 then
        add(out, "blocs_off", "note", "Faction blocs are off: " .. table.concat(blocs, ", "),
            "Turn them back on in Sandbox, War and reinforcements")
    end
    if opt.Encounters_Enabled == false then
        add(out, "encounters_off", "limit", "Random encounters are off", "Turn Encounters on in Sandbox")
    end
    if number(opt.Population_RatePercent, 200) <= 25 then
        add(out, "rate_min", "limit", "Population rate is at its minimum", "Raise Population rate in Sandbox")
    end
    if number(opt.Population_PopulateOnStart, 3) == 1 then
        add(out, "residents_off", "note", "Starting building residents are off", "Set Starting residents to Rare or more")
    end
    if number(opt.World_Mode, 1) == 2 then
        add(out, "local_only", "note", "World mode is Local only", "Distant groups do not roam; set Full for roaming")
    end
    local cap = number(opt.Offline_SquadCap, 45)
    if cap <= 0 then
        add(out, "cap_zero", "limit", "Distant group limit is 0", "Raise the distant travelling group limit in Sandbox")
    elseif status ~= nil and number(status.offlineSquads, 0) >= cap then
        add(out, "cap_full", "limit", "Distant group limit reached: " .. tostring(number(status.offlineSquads, 0)) .. " of " .. tostring(cap),
            "Raise the distant travelling group limit in Sandbox")
    end
    if status ~= nil then
        local why = Doctor.reasonText(status.offlineRefusedWhy)
        if why ~= nil and number(status.offlineFounded, 0) == 0 and number(status.offlineRefused, 0) > 0 then
            add(out, "offline_refused", "limit", "No squad founded: " .. why, "Wait, or check the squad cap and census")
        end
        local pressure = Doctor.reasonText(status.worldPressureReason)
        if pressure ~= nil and number(status.worldPressureCommitted, 0) == 0 and number(status.worldPressureRefused, 0) > 0 then
            add(out, "pressure_refused", "limit", "World spawns refused: " .. pressure, "Wait, or check the census size")
        end
        local size = number(status.censusSetting, 0)
        if size > 0 and status.censusRoom ~= nil and number(status.censusRoom, 1) <= 0 then
            add(out, "census_full", "limit", "No survivors left to place (pool of " .. tostring(size) .. ")", "Raise Census size in Sandbox")
        end
        if number(status.active, 0) == 0 and number(status.dormant, 0) > 0 then
            add(out, "far_away", "note", tostring(number(status.dormant, 0)) .. " NPCs exist but none are near you",
                "Move toward them or raise Simulation radius (" .. tostring(number(opt.World_SimRadius, 90)) .. ")")
        elseif number(status.total, 0) == 0 and number(status.pendingSpawns, 0) == 0 then
            add(out, "none_yet", "note", "No NPCs exist yet", "Groups arrive over time; try Admin > Spawn to test")
        end
        if number(status.noSpawnZones, 0) > 0 then
            add(out, "no_spawn_zones", "note", tostring(number(status.noSpawnZones, 0)) .. " no-spawn zones are set",
                "Admin > World lists them")
        end
    end
    local offset = number(opt.Funnel_DayOffset, 0)
    if offset ~= 0 and opt.Funnel_Enabled ~= false then
        add(out, "funnel_offset", "note", "Faction day is shifted by " .. tostring(offset), "Set Funnel day offset to 0 for a normal start")
    end
    if type(facts.map) == "table" and facts.map.mode == "unknown" then
        add(out, "map_not_knox", "note", "This map is not Knox County, towns come from the map's own zones (" .. tostring(number(facts.map.regions, 0)) .. " found)",
            "Needs town zones or buildings and zombie spawns on the map; the console has an [ALIFE-MAP] line")
    end
    for _, name in ipairs(facts.hints or {}) do
        add(out, "hint", "note", "Players report no NPCs with " .. tostring(name) .. " (not proven)",
            "Test without it to be sure")
    end
    table.sort(out, function(left, right)
        local a, b = Doctor.levels[left.level] or 9, Doctor.levels[right.level] or 9
        if a ~= b then return a < b end
        if left.id ~= right.id then return left.id < right.id end
        return left.text < right.text
    end)
    return out
end

function Doctor.summary(findings)
    local first = findings ~= nil and findings[1] or nil
    if first == nil then return nil end
    return first.text
end

Doctor.blocs = { { "Factions_Law", "law" }, { "Factions_Military", "military" }, { "Factions_Rescue", "rescue" },
    { "Factions_Towns", "towns" }, { "Factions_Outlaws", "outlaws" } }

function Doctor.blockers(findings)
    local count = 0
    for _, finding in ipairs(findings or {}) do
        if finding.level == "blocker" then count = count + 1 end
    end
    return count
end

function Doctor.keys()
    return { "World_HostileEnabled", "Encounters_Enabled", "Population_RatePercent", "Population_PopulateOnStart",
        "World_Mode", "Offline_SquadCap", "World_SimRadius", "Funnel_Enabled", "Funnel_DayOffset",
        "Factions_Law", "Factions_Military", "Factions_Rescue", "Factions_Towns", "Factions_Outlaws" }
end

function Doctor.collect()
    local facts = { opt = {}, clashes = {}, hints = {}, hasPlayer = true }
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) == "table" then
        for _, key in ipairs(Doctor.keys()) do facts.opt[key] = vars[key] end
    end
    local store = ProjectALife.StatusStore
    if type(store) == "table" then facts.status = store.value end
    if type(getPlayer) == "function" then facts.hasPlayer = getPlayer() ~= nil end
    local map = ProjectALife.MapCompat
    if type(map) == "table" and map.mode() == "unknown" then
        facts.map = { mode = "unknown", regions = #ProjectALife.TownRegions.definitions }
    end
    local compat = ProjectALife.ModCompat
    if type(compat) == "table" and type(compat.activeSet) == "function" then
        local mods, named = {}, {}
        for id, on in pairs(compat.activeSet()) do
            if on == true then
                local entry = type(compat.known) == "table" and compat.known[id] or nil
                local pairActive = type(entry) == "table" and (entry.pair == nil or compat.isActive(entry.pair))
                if pairActive and entry.verdict == "incompatible" and not named[tostring(entry.name or id)] then
                    named[tostring(entry.name or id)] = true
                    facts.clashes[#facts.clashes + 1] = tostring(entry.name or id)
                end
                mods[#mods + 1] = { id = id, name = type(compat.displayName) == "function" and compat.displayName(id) or id }
            end
        end
        table.sort(facts.clashes)
        facts.hints = Doctor.modHints(mods)
        table.sort(facts.hints)
    end
    return facts
end

function Doctor.run()
    return Doctor.diagnose(Doctor.collect())
end

return Doctor
