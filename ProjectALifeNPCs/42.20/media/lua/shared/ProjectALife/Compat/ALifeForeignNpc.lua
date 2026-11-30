require "ProjectALife/Compat/ALifeModCompat"

ProjectALife = ProjectALife or {}
if ProjectALife.ForeignNpc ~= nil then return ProjectALife.ForeignNpc end
local Foreign = { installed = false, started = false, variables = { "SurvivorNPC", "NotAloneBody" }, dataKeys = { "notAloneBody" },
    markerVerified = false, fragments = { "staywithme", "stay_with_me" }, exact = { bridge = true }, via = "none",
    metrics = { skipped = 0, spared = 0, hostile = 0, drivesRefused = 0, orphanSkips = 0 } }
ProjectALife.ForeignNpc = Foreign

function Foreign.row()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("compat_foreign_npc") == true
end

function Foreign.swmRow()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("compat_swm") == true
end

function Foreign.flagged(body)
    if type(body.getVariableBoolean) == "function" then
        for index = 1, #Foreign.variables do
            local ok, value = pcall(body.getVariableBoolean, body, Foreign.variables[index])
            if ok and value == true then return true end
        end
    end
    if not Foreign.swmRow() or type(body.getModData) ~= "function" then return false end
    if type(body.hasModData) == "function" then
        local hasOk, has = pcall(body.hasModData, body)
        if not hasOk or has ~= true then return false end
    end
    local ok, data = pcall(body.getModData, body)
    if not ok or type(data) ~= "table" then return false end
    for index = 1, #Foreign.dataKeys do
        if data[Foreign.dataKeys[index]] == true then return true end
    end
    return false
end

function Foreign.is(body)
    if not Foreign.installed or body == nil then return false end
    local kind = type(body)
    if kind ~= "table" and kind ~= "userdata" then return false end
    if Foreign.flagged(body) then
        Foreign.metrics.skipped = Foreign.metrics.skipped + 1
        return true
    end
    return false
end

function Foreign.ownerOf(body)
    local api = BridgeData
    if type(api) == "table" and type(api.owner) == "function" then
        local ok, owner = pcall(api.owner, body)
        if ok and owner ~= nil then return owner end
    end
    if type(isClient) == "function" and isClient() then return nil end
    if type(isServer) == "function" and isServer() then return nil end
    if type(getNumActivePlayers) ~= "function" or type(getSpecificPlayer) ~= "function" then return nil end
    if getNumActivePlayers() ~= 1 then return nil end
    return getSpecificPlayer(0)
end

function Foreign.protects(target, actor)
    if not Foreign.swmRow() or not Foreign.is(target) then return false end
    local owner = Foreign.ownerOf(target)
    local relations = ProjectALife.Relations
    if owner ~= nil and type(actor) == "table" and relations ~= nil and type(relations.hostileToPlayer) == "function" then
        local ok, hostile = pcall(relations.hostileToPlayer, actor, owner)
        if ok and hostile == true then
            Foreign.metrics.hostile = Foreign.metrics.hostile + 1
            return false
        end
    end
    Foreign.metrics.spared = Foreign.metrics.spared + 1
    return true
end

function Foreign.refusesDrive(shell)
    if not Foreign.swmRow() or not Foreign.is(shell) then return false end
    Foreign.metrics.drivesRefused = Foreign.metrics.drivesRefused + 1
    return true
end

function Foreign.orphanSkip(shell)
    if not Foreign.swmRow() or not Foreign.is(shell) then return false end
    Foreign.metrics.orphanSkips = Foreign.metrics.orphanSkips + 1
    return true
end

function Foreign.exactRow()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("compat_exact_ids") == true
end

function Foreign.detect()
    if not Foreign.row() then return false end
    local compat = ProjectALife.ModCompat
    local active = compat ~= nil and compat.activeSet() or nil
    if type(active) ~= "table" then return false end
    local exact = Foreign.exactRow()
    for id in pairs(active) do
        local low = string.lower(tostring(id))
        if exact and Foreign.exact[low] == true then
            Foreign.via = "exact"
            return true
        end
        for index = 1, #Foreign.fragments do
            if string.find(low, Foreign.fragments[index], 1, true) ~= nil then
                Foreign.via = "fragment"
                return true
            end
        end
    end
    return false
end

function Foreign.start()
    if Foreign.started then return Foreign.installed end
    Foreign.started = true
    local compat = ProjectALife.ModCompat
    if compat ~= nil and type(compat.refreshActiveSet) == "function" then compat.refreshActiveSet() end
    local ok, found = pcall(Foreign.detect)
    Foreign.installed = ok and found == true
    print("[A-Life] compat foreign NPC guard=" .. (Foreign.installed and ("applied via " .. Foreign.via) or "absent")
        .. " swm=" .. tostring(Foreign.swmRow())
        .. " (body marker " .. table.concat(Foreign.variables, ",") .. "," .. table.concat(Foreign.dataKeys, ",")
        .. " not verified against the mod source)")
    return Foreign.installed
end

function Foreign.undo()
    Foreign.installed = false
    Foreign.started = false
end

function Foreign.qaLine()
    local m = Foreign.metrics
    return "[ALIFE-QA] ForeignNpc: installed=" .. tostring(Foreign.installed) .. " via=" .. Foreign.via
        .. " markerVerified=" .. tostring(Foreign.markerVerified) .. " skipped=" .. tostring(m.skipped)
        .. " spared=" .. tostring(m.spared) .. " hostile=" .. tostring(m.hostile)
        .. " drivesRefused=" .. tostring(m.drivesRefused) .. " orphanSkips=" .. tostring(m.orphanSkips)
end

if type(Events) == "table" then
    for _, name in ipairs({ "OnGameStart", "OnServerStarted" }) do
        local event = Events[name]
        if event ~= nil and type(event.Add) == "function" then event.Add(Foreign.start) end
    end
end

return Foreign
