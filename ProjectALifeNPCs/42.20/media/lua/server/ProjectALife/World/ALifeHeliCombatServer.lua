require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/World/ALifeHeliCalm"
require "ProjectALife/World/ALifeHeliOrbit"
require "ProjectALife/World/ALifeHeliCombat"

ProjectALife = ProjectALife or {}

local S = {
    adapters = {},
    sendRange = 220,
    pendingCap = 16,
    pending = {},
    crates = {},
    launches = {},
    tickAt = 0,
    tickMs = 250,
    storeKey = "ProjectALifeHeliCombat",
    metrics = { sent = 0, throws = 0, kills = 0, crates = 0, crateItems = 0, crateFails = 0, raidsCounted = 0, raidHelis = 0, raidRefused = 0, liveries = 0 },
}
ProjectALife.HeliCombatServer = S

function S.reset()
    S.adapters, S.pending, S.crates, S.launches, S.tickAt, S.memory = {}, {}, {}, {}, 0, nil
    S.ropeLogged, S.insertTried, S.firstRetry, S.firstAt = {}, {}, {}, 0
    for key in pairs(S.metrics) do S.metrics[key] = 0 end
end

function S.nowMs()
    if type(S.adapters.now) == "function" then return S.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function S.send(payload)
    S.metrics.sent = S.metrics.sent + 1
    if type(S.adapters.send) == "function" then return S.adapters.send(payload) end
    if type(isServer) == "function" and isServer() then
        pcall(function()
            local players = getOnlinePlayers()
            if players == nil then return end
            local limit = S.sendRange * S.sendRange
            for index = 0, players:size() - 1 do
                local player = players:get(index)
                if player ~= nil then
                    local dx, dy = player:getX() - payload.x, player:getY() - payload.y
                    if dx * dx + dy * dy <= limit then sendServerCommand(player, "ProjectALife", "alifeHeliCombat", payload) end
                end
            end
        end)
        return true
    end
    local client = ProjectALife.HeliCombatClient
    if client ~= nil and type(client.onCue) == "function" then pcall(client.onCue, payload) end
    return true
end

function S.markings(car)
    local C = ProjectALife.HeliCombat
    if car == nil or type(car.getPartById) ~= "function" then return false end
    local part = car:getPartById(C.data.markingsPart)
    if part == nil or type(part.setModelVisible) ~= "function" then return false end
    part:setModelVisible(C.data.markingsModel, C.markingsShown(car))
    return true
end

function S.livery(car, info)
    local C = ProjectALife.HeliCombat
    if car == nil or type(info) ~= "table" or not C.row("livery") then return nil end
    local name, value = C.livery(info.model, info.bloc, info.raid)
    local ok = pcall(function()
        if info.model == "blackhawk" then
            if type(car.setSkinIndex) == "function" then car:setSkinIndex(value) end
            if type(car.updateSkin) == "function" then car:updateSkin() end
            S.markings(car)
        elseif type(value) == "table" and type(car.setColorHSV) == "function" then
            car:setColorHSV(value.h, value.s, value.v)
            if type(isServer) == "function" and isServer() and type(car.transmitColorHSV) == "function" then car:transmitColorHSV() end
        end
        local data = type(car.getModData) == "function" and car:getModData() or nil
        if type(data) == "table" then data.ProjectALifeHeliLivery = name end
        if type(isServer) == "function" and isServer() and type(car.transmitModData) == "function" then car:transmitModData() end
    end)
    if not ok then return nil end
    S.metrics.liveries = S.metrics.liveries + 1
    pcall(function()
        S.send({ what = "livery", vid = car:getId(), model = info.model, name = name, x = tonumber(car:getX()) or 0, y = tonumber(car:getY()) or 0 })
    end)
    return name
end

function S.flights()
    local director = ProjectALife.HeliOrbitDirector
    return director ~= nil and director.flights or {}
end

function S.thrown(player, weapon, now)
    local C, damage = ProjectALife.HeliCombat, ProjectALife.HeliDamage
    if player == nil or damage == nil or not C.on() or not C.row("boom") or not C.explosive(weapon) then return 0 end
    if type(weapon.isRanged) == "function" and weapon:isRanged() == true then return 0 end
    local px, py = tonumber(player:getX()), tonumber(player:getY())
    if px == nil or py == nil then return 0 end
    local e = C.data.explosive
    local queued = 0
    for _, flight in pairs(S.flights()) do
        if damage.live(flight) and (tonumber(flight.heightM) or 0) <= e.throwMaxHeightM and #S.pending < S.pendingCap
                and ProjectALife.HeliOrbit.dist(px, py, flight.x, flight.y) <= e.throwReachTiles then
            S.pending[#S.pending + 1] = { id = flight.id, at = now + e.throwDelayMs, player = player }
            queued = queued + 1
        end
    end
    S.metrics.throws = S.metrics.throws + queued
    return queued
end

function S.detonate(now)
    local damage = ProjectALife.HeliDamage
    local index = 1
    while index <= #S.pending do
        local row = S.pending[index]
        if now >= row.at then
            table.remove(S.pending, index)
            local flight = S.flights()[tostring(row.id)]
            if damage ~= nil and flight ~= nil and damage.live(flight)
                    and damage.hit(flight, (tonumber(flight.hp) or 0) + 1, "player", now, row.player, "explosive") then
                S.metrics.kills = S.metrics.kills + 1
                ProjectALife.HeliCombat.metrics.explosiveKills = ProjectALife.HeliCombat.metrics.explosiveKills + 1
                ProjectALife.HeliCombat.log("helicopter hit by a thrown explosive: flight=" .. tostring(row.id))
            end
        else
            index = index + 1
        end
    end
end

function S.crate(flight, x, y)
    local C = ProjectALife.HeliCombat
    if type(flight) ~= "table" or not C.on() or not C.row("crate") then return false end
    local now = S.nowMs()
    local c = C.data.crate
    S.crates[#S.crates + 1] = { seed = tostring(flight.id), x = tonumber(x) or flight.x, y = tonumber(y) or flight.y,
        at = now + c.delayMs, giveUp = now + c.giveUpMs }
    return true
end

function S.square(x, y)
    if type(S.adapters.square) == "function" then return S.adapters.square(x, y) end
    local square
    pcall(function() square = getCell():getGridSquare(math.floor(x), math.floor(y), 0) end)
    return square
end

function S.known(id)
    if type(S.adapters.known) == "function" then return S.adapters.known(id) end
    local found = false
    pcall(function() found = getScriptManager():FindItem(id) ~= nil end)
    return found
end

function S.free(square)
    if type(square.isFree) ~= "function" then return true end
    return square:isFree(false) == true
end

function S.spawnCrate(square, items, seed)
    if type(S.adapters.spawnCrate) == "function" then return S.adapters.spawnCrate(square, items, seed) end
    local C = ProjectALife.HeliCombat
    local placed = 0
    pcall(function()
        local object = IsoThumpable.new(getCell(), square, C.data.crate.sprite, false, {})
        if type(object.setIsContainer) == "function" then object:setIsContainer(true) end
        square:AddSpecialObject(object)
        local data = type(object.getModData) == "function" and object:getModData() or nil
        if type(data) == "table" then data.ProjectALifeHeliCrate = seed end
        local container = type(object.getContainer) == "function" and object:getContainer() or nil
        if container ~= nil then
            for _, id in ipairs(items) do
                if container:AddItem(id) ~= nil then placed = placed + 1 end
            end
        end
        if type(isServer) == "function" and isServer() and type(object.transmitCompleteItemToClients) == "function" then
            object:transmitCompleteItemToClients()
        end
    end)
    if placed > 0 then return placed end
    for _, id in ipairs(items) do
        if pcall(function() square:AddWorldInventoryItem(id, 0.5, 0.5, 0) end) then placed = placed + 1 end
    end
    return placed
end

function S.placeCrate(row, now)
    local C = ProjectALife.HeliCombat
    for _, offset in ipairs(C.data.crate.offsets) do
        local square = S.square(row.x + offset[1], row.y + offset[2])
        if square ~= nil and S.free(square) then
            local items = C.crateItems(row.seed, S.known)
            local placed = S.spawnCrate(square, items, row.seed)
            if placed > 0 then
                S.metrics.crates = S.metrics.crates + 1
                S.metrics.crateItems = S.metrics.crateItems + placed
                C.metrics.crates = C.metrics.crates + 1
                C.log("crash crate: flight=" .. row.seed .. " at " .. math.floor(row.x + offset[1]) .. "," .. math.floor(row.y + offset[2])
                    .. " items=" .. placed)
                return true
            end
        end
    end
    return false
end

function S.crateStep(now)
    local index = 1
    while index <= #S.crates do
        local row = S.crates[index]
        if now >= row.at then
            if S.placeCrate(row, now) then
                table.remove(S.crates, index)
            elseif now >= row.giveUp then
                table.remove(S.crates, index)
                S.metrics.crateFails = S.metrics.crateFails + 1
                ProjectALife.HeliCombat.log("crash crate given up: flight=" .. row.seed .. " (no loaded free square)")
            else
                row.at = now + ProjectALife.HeliCombat.data.crate.retryMs
                index = index + 1
            end
        else
            index = index + 1
        end
    end
end

function S.store()
    if type(S.adapters.store) == "function" then return S.adapters.store() end
    local data
    if type(ModData) == "table" and type(ModData.getOrCreate) == "function" then
        pcall(function() data = ModData.getOrCreate(S.storeKey) end)
    end
    if type(data) ~= "table" then
        S.memory = S.memory or {}
        data = S.memory
    end
    if type(data.raids) ~= "table" then data.raids = {} end
    return data
end

function S.raidCount(name)
    return tonumber(S.store().raids[tostring(name)]) or 0
end

function S.onRaidStart(player, state)
    local C = ProjectALife.HeliCombat
    if type(state) ~= "table" or not C.on() or not C.row("raid") then return false end
    local r = C.data.raid
    if state.adminPick == true and r.countAdmin ~= true then return false end
    local name = tostring(state.targetUsername or C.keyOf(player))
    local store = S.store()
    local count = (tonumber(store.raids[name]) or 0) + 1
    store.raids[name] = count
    S.metrics.raidsCounted = S.metrics.raidsCounted + 1
    local chance = C.raidChance(count)
    local join = C.seed(tostring(state.raidId) .. ":heli") * 100 < chance
    C.log("full-scale raid " .. tostring(state.raidId) .. " is number " .. count .. " for " .. name .. ": heli chance=" .. chance
        .. " joins=" .. tostring(join))
    if not join then return false end
    S.launches[#S.launches + 1] = { raidId = state.raidId, factionId = state.factionId, name = name, player = player,
        at = S.nowMs() + r.delayMs, tries = 0 }
    return true
end

function S.raidPlayer(row)
    local player = row.player
    if player ~= nil and type(player.isDead) == "function" and player:isDead() ~= true then return player end
    local found
    pcall(function()
        local players = getOnlinePlayers()
        if players == nil then return end
        for index = 0, players:size() - 1 do
            local other = players:get(index)
            if other ~= nil and tostring(other:getUsername()) == row.name then found = other end
        end
    end)
    return found
end

function S.spawn(player, args)
    if type(S.adapters.spawn) == "function" then return S.adapters.spawn(player, args) end
    local service = ProjectALife.DebugService
    if service == nil or type(service.spawnEncounter) ~= "function" then return false, "spawn_service_unavailable" end
    return service.spawnEncounter(player, args, true)
end

function S.launch(row, now)
    local C = ProjectALife.HeliCombat
    local r = C.data.raid
    local raid = ProjectALife.RaidDirector
    local state = raid ~= nil and raid.state or nil
    if state == nil or state.raidId ~= row.raidId then return true, "raid_over" end
    local options = ProjectALife.Options
    if options ~= nil and type(options.heliAllowed) == "function" and not options.heliAllowed() then return true, "helicopters_off" end
    local player = S.raidPlayer(row)
    if player == nil then return true, "target_gone" end
    local models = ProjectALife.HeliModels
    local hawk = models ~= nil and models.profiles.blackhawk or nil
    local useHawk = hawk ~= nil and models.usable(hawk) and C.seed(tostring(row.raidId) .. ":hawk") * 100 < r.hawkPercent
    local profile = models ~= nil and models.get(useHawk and "blackhawk" or "uh1") or nil
    local requestId = "heliraid:" .. tostring(row.raidId) .. ":" .. tostring(row.tries)
    C.tags[requestId] = { raid = true, factionId = row.factionId, raidId = row.raidId }
    local ok, reason = S.spawn(player, {
        requestId = requestId, encounterId = useHawk and "heli2_orbit" or "heli_orbit",
        count = profile ~= nil and profile.crewCount or 3, arrival = "ground", mode = "guard", profile = "patrol",
        factionId = row.factionId, adminPick = true,
    })
    if ok == true then
        S.metrics.raidHelis = S.metrics.raidHelis + 1
        C.log("raid helicopter called: raid=" .. tostring(row.raidId) .. " model=" .. (useHawk and "blackhawk" or "uh1")
            .. " faction=" .. tostring(row.factionId))
        return true, "launched"
    end
    C.tags[requestId] = nil
    row.tries = row.tries + 1
    S.metrics.raidRefused = S.metrics.raidRefused + 1
    if row.tries >= r.tries then return true, "refused:" .. tostring(reason) end
    row.at = now + r.retryMs
    return false, tostring(reason)
end

function S.launchStep(now)
    local index = 1
    while index <= #S.launches do
        local row = S.launches[index]
        if now >= row.at then
            local done, why = S.launch(row, now)
            if done then
                table.remove(S.launches, index)
                if why ~= "launched" then ProjectALife.HeliCombat.log("raid helicopter skipped: raid=" .. tostring(row.raidId) .. " why=" .. tostring(why)) end
            else
                index = index + 1
            end
        else
            index = index + 1
        end
    end
end

function S.oldRope(source, why)
    S.ropeLogged = S.ropeLogged or {}
    local key = tostring(source) .. ":" .. tostring(why)
    S.metrics.oldRope = (S.metrics.oldRope or 0) + 1
    if S.ropeLogged[key] then return false end
    S.ropeLogged[key] = true
    ProjectALife.HeliCombat.log("helicopter insertion fell back to the old rope: source=" .. tostring(source) .. " why=" .. tostring(why))
    return true
end

function S.insertion(args)
    local C = ProjectALife.HeliCombat
    if not C.on() or not C.row("insertion") then return false, "row_off" end
    if not C.hostileAllowed() then return false, "hostile_off" end
    local options = ProjectALife.Options
    if options ~= nil and type(options.heliAllowed) == "function" and not options.heliAllowed() then return false, "helicopters_off" end
    local arrival, models = ProjectALife.HeliArrival, ProjectALife.HeliModels
    if arrival == nil or models == nil or type(arrival.limitFor) ~= "function" then return false, "no_heli_system" end
    local count = tonumber(args.count) or 0
    if count < 2 or count > arrival.limitFor("drop") then return false, "crew_" .. tostring(count) end
    args.encounterId = models.dropEncounter(C.seed(tostring(args.requestId) .. ":model"), count)
    args.arrival = "ground"
    args.rappel = true
    args.spawnDelayMs = 0
    args.carAnchorX, args.carAnchorY = tonumber(args.x), tonumber(args.y)
    return true, args.encounterId
end

function S.rawSpawn(player, args)
    local raid = ProjectALife.RaidDirector
    if raid ~= nil and type(raid.adapters) == "table" and type(raid.adapters.spawn) == "function" then return raid.adapters.spawn(player, args) end
    local service = ProjectALife.DebugService
    if service == nil or type(service.spawnEncounter) ~= "function" then return false, "spawn_service_unavailable" end
    return service.spawnEncounter(player, args)
end

function S.raidWave(player, args)
    local raid = ProjectALife.RaidDirector
    local state = raid ~= nil and raid.state or nil
    if type(args) ~= "table" or state == nil or state.heli ~= true or state.waveNumber ~= 0 or (tonumber(state.waveSpawned) or 0) ~= 0 then
        return S.rawSpawn(player, args)
    end
    S.insertTried = S.insertTried or {}
    if S.insertTried[state.raidId] then
        S.oldRope("raid", "insertion_failed_before")
        return S.rawSpawn(player, args)
    end
    S.insertTried[state.raidId] = true
    local copy = {}
    for key, value in pairs(args) do copy[key] = value end
    local routed, why = S.insertion(copy)
    if not routed then
        S.oldRope("raid", why)
        return S.rawSpawn(player, args)
    end
    local ok, reason, receipt = S.rawSpawn(player, copy)
    if ok then
        S.metrics.insertions = (S.metrics.insertions or 0) + 1
        ProjectALife.HeliCombat.log("raid wave 1 flies in by helicopter: raid=" .. tostring(state.raidId) .. " encounter=" .. tostring(why)
            .. " crew=" .. tostring(copy.count))
        return ok, reason, receipt
    end
    S.oldRope("raid", "heli_refused:" .. tostring(reason))
    return S.rawSpawn(player, args)
end

function S.players()
    if type(S.adapters.players) == "function" then return S.adapters.players() end
    local out = {}
    pcall(function()
        local list = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
        if list ~= nil and list:size() > 0 then
            for index = 0, list:size() - 1 do out[#out + 1] = list:get(index) end
        elseif type(getPlayer) == "function" and getPlayer() ~= nil then
            out[1] = getPlayer()
        end
    end)
    return out
end

function S.worldHours()
    if type(S.adapters.hours) == "function" then return S.adapters.hours() end
    local hours = 0
    pcall(function() hours = getGameTime():getWorldAgeHours() end)
    return tonumber(hours) or 0
end

function S.survived(player)
    local hours = 0
    pcall(function() hours = player:getHoursSurvived() end)
    return tonumber(hours) or 0
end

function S.firstPassLaunch(player, name, tries)
    local C = ProjectALife.HeliCombat
    local f = C.data.firstPass
    local requestId = "helifirst:" .. tostring(name) .. ":" .. tostring(tries)
    C.tags[requestId] = { firstPass = true }
    local mix = ProjectALife.HeliSoundMix
    if mix ~= nil and type(mix.preset) == "function" then mix.preset("heli:" .. requestId, C.firstPassMusic(name)) end
    local ok, reason = S.spawn(player, { requestId = requestId, encounterId = f.encounter, count = f.crew, arrival = "ground",
        mode = "guard", profile = "patrol", factionId = C.crewFaction("uh1", C.seed(requestId)), adminPick = true })
    if ok == true then return true, reason end
    C.tags[requestId] = nil
    if mix ~= nil and type(mix.preset) == "function" then mix.preset("heli:" .. requestId, nil) end
    return false, reason
end

function S.firstPassFor(player, book, hours, now)
    local C = ProjectALife.HeliCombat
    local f = C.data.firstPass
    local name = C.keyOf(player)
    local row = book[name]
    if row == nil then
        local survived = S.survived(player)
        if survived > f.newCharacterHours then
            book[name] = { state = "existing" }
            return 0
        end
        row = { state = "pending", startHour = hours - survived, tries = 0 }
        row.dueHour = C.firstPassDue(name, row.startHour)
        book[name] = row
        C.log("first helicopter pass scheduled: player=" .. name .. " dueHour=" .. string.format("%.2f", row.dueHour))
        return 0
    end
    if row.state ~= "pending" or hours < row.dueHour then return 0 end
    if hours > row.dueHour + f.giveUpHours then
        row.state = "missed"
        C.log("first helicopter pass missed: player=" .. name .. " tries=" .. tostring(row.tries))
        return 0
    end
    local calm = ProjectALife.HeliCalm
    if calm ~= nil and calm.off() then return 0 end
    if calm ~= nil and calm.on() and calm.blocked(hours, true) then
        row.state, row.firedHour, row.counted = "done", hours, true
        C.log("first helicopter pass counted, another helicopter flew within the cooldown: player=" .. name)
        return 0
    end
    S.firstRetry = S.firstRetry or {}
    if now < (S.firstRetry[name] or 0) then return 0 end
    local options = ProjectALife.Options
    if options ~= nil and type(options.heliAllowed) == "function" and not options.heliAllowed() then return 0 end
    if type(player.isDead) == "function" and player:isDead() then return 0 end
    local ok, reason = S.firstPassLaunch(player, name, row.tries)
    row.tries = row.tries + 1
    if not ok then
        S.firstRetry[name] = now + f.retryMs
        C.log("first helicopter pass refused: player=" .. name .. " reason=" .. tostring(reason))
        return 0
    end
    row.state, row.firedHour = "done", hours
    if calm ~= nil and calm.on() then calm.mark(hours) end
    C.log("first helicopter pass flies over: player=" .. name .. " hour=" .. string.format("%.2f", hours))
    return 1
end

function S.firstPassTick(now)
    local C = ProjectALife.HeliCombat
    if not C.on() or not C.row("first") then return 0 end
    now = tonumber(now) or S.nowMs()
    if now < (S.firstAt or 0) then return 0 end
    S.firstAt = now + C.data.firstPass.checkMs
    local store = S.store()
    if type(store.firstPass) ~= "table" then store.firstPass = {} end
    local hours = S.worldHours()
    local fired = 0
    for _, player in ipairs(S.players()) do
        fired = fired + S.firstPassFor(player, store.firstPass, hours, now)
    end
    return fired
end

function S.tick()
    if type(isClient) == "function" and isClient() and not ProjectALife.MpGate.hostRuns() then return end
    if #S.pending == 0 and #S.crates == 0 and #S.launches == 0 then return end
    local now = S.nowMs()
    if now < S.tickAt then return end
    S.tickAt = now + S.tickMs
    if #S.pending > 0 then S.detonate(now) end
    if #S.crates > 0 then S.crateStep(now) end
    if #S.launches > 0 then S.launchStep(now) end
end

function S.qaLine()
    local m, c = S.metrics, ProjectALife.HeliCombat.metrics
    return "[ALIFE-QA] HeliCombat: decided=" .. c.decided .. " armed=" .. c.armed .. " rolled=" .. c.rolled .. " raid=" .. c.raid
        .. " provoked=" .. c.provoked .. " overheats=" .. c.overheats .. " explosiveKills=" .. c.explosiveKills .. " crates=" .. m.crates
        .. " crateFails=" .. m.crateFails .. " raidsCounted=" .. m.raidsCounted .. " raidHelis=" .. m.raidHelis .. " liveries=" .. m.liveries
        .. " cues=" .. c.cues
end

if Events ~= nil and Events.OnTick ~= nil then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeHeliCombatServer", S.tick) else Events.OnTick.Add(S.tick) end
end

return S
