if not isServer() then return end

BridgeServer = BridgeServer or {}
BridgeServer.version = 38
BridgeServer.bodies = {}
BridgeServer.missing = {}
BridgeServer.offline = {}
BridgeServer.diedCheck = {}
BridgeServer.deadFor = {}
BridgeServer.undriven = {}
BridgeServer.online = {}
BridgeServer.corpseCarry = {}
BridgeServer.panicSaved = {}
BridgeServer.panicKeep = {}
BridgeServer.panicWatch = {}
BridgeServer.verbose = false
BridgeServer.logFailures = true
BridgeServer.failLogged = {}
BridgeServer.touched = {}
BridgeServer.lost = {}
BridgeServer.lostLogged = {}
BridgeServer.issued = nil
BridgeServer.tick = 0




local MISSING_MS = 5000
local OFFLINE_MS = 1000




local DEAD_MS = 30000




local UNDRIVEN_MS = 3000
local DIED_RECHECK_MS = 2000
local HOME_FAR = 45
local MARK = 32768
local ISSUED_KEY = "NotAloneIssued"
local ISSUED_MAX = 1000
local PANIC_RADIUS = 10
local PANIC_BODY_RADIUS = 12
local PANIC_EVERY = 5
local GENDER_SWAP_COOLDOWN = BridgeData.GENDER_SWAP_COOLDOWN or 60

local function log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeServer] " .. tostring(text)) end end
local function logf(fmt, ...)
    if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeServer] " .. string.format(fmt, ...)) end
end
local function warn(text) print("[BridgeServer] " .. tostring(text)) end
local function logFail(text)
    if BridgeServer.logFailures then print("[BridgeServer][FAIL] " .. tostring(text)) end
end
local function logFailOnce(key, text)
    if not BridgeServer.logFailures then return end
    key = tostring(key)
    if BridgeServer.failLogged[key] then return end
    BridgeServer.failLogged[key] = true
    print("[BridgeServer][FAIL] " .. tostring(text))
end
local function tripwire(event, body, reason, caller)
    local sid, oid, pid, ex, inList, asn = nil, nil, nil, nil, nil, nil
    if body ~= nil then
        pcall(function() sid = body:getPersistentOutfitID() end)
        pcall(function() oid = body:getOnlineID() end)
        pcall(function() pid = body:getID() end)
        pcall(function() ex = body:isExistInTheWorld() end)
        pcall(function() asn = body:getActionStateName() end)
        pcall(function()
            local list = getCell():getZombieList()
            inList = list ~= nil and list:contains(body) == true
        end)
    end
    warn(string.format("[SWM-TRIPWIRE] side=server event=%s storeId=%s onlineId=%s id=%s exist=%s inList=%s state=%s reason=%s caller=%s",
        tostring(event), tostring(sid), tostring(oid), tostring(pid), tostring(ex), tostring(inList),
        tostring(asn), tostring(reason), tostring(caller)))
end
local function nowMs()
    local t = 0
    pcall(function() t = getTimestampMs() end)
    return t
end

local function world() return BridgeData.world(nil) end

local function transmit()
    pcall(function() ModData.transmit(BridgeData.KEY) end)
end

local function record(who)
    local md = world()
    if md.players[who] == nil then md.players[who] = {} end
    return md.players[who]
end

local function addHerRecord(player, rec, one, why)
    if one == nil or rec == nil then return false, "no record" end
    if BridgeItems == nil or type(BridgeItems.decode) ~= "function" then return false, "no record" end
    local list = BridgeItems.decode(rec.items or "")
    list[#list + 1] = one
    local encoded = BridgeItems.encode(list)
    if BridgeItems.overBlock() then
        log("her record add skipped (" .. tostring(why) .. "): carrying too much")
        return false, "carrying too much"
    end
    if #BridgeItems.decode(encoded) ~= #list then
        log("her record add skipped (" .. tostring(why) .. "): snapshot full")
        return false, "snapshot full"
    end
    BridgeItems.set(rec, encoded)
    rec.saved = 1
    rec.iseq = (rec.iseq or 0) + 1
    transmit()
    local oneId = -(rec.iseq or 0)
    sendServerCommand(player, "Bridge", "gave", { id = oneId, rec = one, iseq = rec.iseq })
    return true
end




local function findBody(id, onlineId)
    if id == nil then return nil end
    local found = nil
    pcall(function()
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and z:getPersistentOutfitID() == id and not z:isDead()
                and (onlineId == nil or z:getOnlineID() == onlineId) then found = z break end
        end
    end)
    return found
end



function BridgeServer.hasMark(id)
    if type(id) ~= "number" then return false end
    local u = id
    if u < 0 then u = u + 4294967296 end
    return math.floor(u / MARK) % 2 == 1
end


function BridgeServer.markId(id)
    if type(id) ~= "number" or id == 0 then return nil end
    if BridgeServer.hasMark(id) then return id end
    return id + MARK
end



local function issuedStore()
    local s = ModData.getOrCreate(ISSUED_KEY)
    if type(s.ids) ~= "table" then s.ids = {} end
    return s
end

BridgeServer.lookAt = BridgeServer.lookAt or {}
local LOOK_RECLAIM_MS = 60000
local function issuedMap()
    if BridgeServer.issued ~= nil then return BridgeServer.issued end
    local map = {}
    local ok = pcall(function()
        for _, e in ipairs(issuedStore().ids) do
            if type(e) == "table" and e.id ~= nil then map[e.id] = e end
        end
    end)
    if ok then BridgeServer.issued = map end
    return map
end

local function clearDeadWorksRecord(pid)
    if pid == nil then return end
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        on = mods ~= nil and (mods:contains("DeadWorksZeds") or mods:contains("\\DeadWorksZeds"))
    end)
    if not on then return end
    pcall(function()
        local store = ModData.getOrCreate("FPZombiesHD")
        if store ~= nil then store[tostring(pid)] = nil end
    end)
end

local function issue(id, who)
    local s = issuedStore()
    local map = issuedMap()
    local e = map[id]
    if e == nil then
        e = { id = id }
        table.insert(s.ids, e)
        map[id] = e
        while #s.ids > ISSUED_MAX do
            local old = table.remove(s.ids, 1)
            if old ~= nil and old.id ~= nil then map[old.id] = nil end
        end
    end
    e.who = who
    pcall(function() e.t = getGameTime():getWorldAgeHours() end)
    clearDeadWorksRecord(id)
end



function BridgeServer.isCompanionBody(z)
    if z == nil then return false end
    local ours = false
    pcall(function()
        local md = z:getModData()
        ours = md ~= nil and md.notAloneBody == true
    end)
    if ours then return true end
    pcall(function() ours = z:getVariableBoolean("NotAloneBody") == true end)
    if ours then return true end
    local pid = nil
    pcall(function() pid = z:getPersistentOutfitID() end)
    if pid == nil or not BridgeServer.hasMark(pid) then return false end
    pcall(function()
        for _, rec in pairs(world().players) do
            if rec.bodyId == pid then ours = true return end
        end
    end)
    return ours
end

function BridgeServer.isCompanionId(pid)
    if type(pid) ~= "number" or pid == 0 then return false end
    if not BridgeServer.hasMark(pid) then return false end
    local ours = false
    pcall(function()
        for _, rec in pairs(world().players) do
            if rec.bodyId == pid then ours = true return end
        end
    end)
    return ours
end


local function outfitIdTaken(body, pid)
    local md = world()
    for _, rec in pairs(md.players) do
        if rec.bodyId == pid then return true end
    end
    local taken = false
    pcall(function()
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and z ~= body and not z:isDead() and z:getPersistentOutfitID() == pid then taken = true break end
        end
    end)
    return taken
end











local TRIP_IGNORE = 1000000000
local trippingOn = nil

local function tripModOn()
    if trippingOn == nil then
        trippingOn = false
        pcall(function()
            local mods = getActivatedMods()
            trippingOn = mods:contains("TrippingZombies") or mods:contains("\\TrippingZombies")
        end)
        if trippingOn then log("Tripping Zombies detected: companion trip suppression on") end
    end
    return trippingOn
end

local function markHuman(body)
    pcall(function() body:setVariable("SurvivorNPC", true) end)
    pcall(function() body:setVariable("NotAloneBody", true) end)
    pcall(function() body:getModData().notAloneBody = true end)
    pcall(function() if BridgeQuestSurvivors ~= nil then BridgeQuestSurvivors.markCompanion(body) end end)


    pcall(function() body:getModData().arcadiaRVAuthorizedDiscoveryZombie = true end)


    pcall(function() body:getModData().ST_Ignore = true end)

    pcall(function() body:getModData().RandomZedsExcluded = true end)
    pcall(function() body:getModData().tzCooldown = TRIP_IGNORE end)
    if BridgeCompat ~= nil and type(BridgeCompat.rainingApply) == "function" then
        pcall(BridgeCompat.rainingApply, body)
    end
end

local function unmarkHuman(body)
    pcall(function() body:clearVariable("SurvivorNPC") end)
    pcall(function() body:clearVariable("NotAloneBody") end)
    pcall(function() body:getModData().notAloneBody = nil end)
    pcall(function() if BridgeCompanion ~= nil then BridgeCompanion.unmark(body) end end)
    pcall(function() if BridgeQuestSurvivors ~= nil then BridgeQuestSurvivors.clearCompanion(body) end end)
    pcall(function() body:getModData().arcadiaRVAuthorizedDiscoveryZombie = nil end)
    pcall(function() body:getModData().ST_Ignore = nil end)
    pcall(function() body:getModData().RandomZedsExcluded = nil end)
    pcall(function() body:getModData().tzCooldown = nil end)
    if BridgeCompat ~= nil and type(BridgeCompat.rainingClear) == "function" then
        pcall(BridgeCompat.rainingClear, body)
    end
end



local function applyCarry(body, rec)
    if body == nil or rec == nil then return end
    local s = BridgeData.skillsOf(rec)
    local cap = BridgeData.carryForStrengthLevel(BridgeData.levelFromXp("Strength", s and s.Strength))
    if cap == nil then return end

    local setw = nil
    pcall(function() setw = body.setMaxWeight end)
    if setw ~= nil then pcall(function() body:setMaxWeight(cap) end) end
    pcall(function() body:getInventory():setCapacity(cap) end)
end






local function companionFlags(body)
    pcall(function() body:setNoTeeth(true) end)
    pcall(function() body:setUseless(true) end)
    pcall(function() body:setInvulnerable(true) end)
    pcall(function() body:setGodMod(true) end)
    markHuman(body)
    pcall(function() if BridgeCompanion ~= nil then BridgeCompanion.mark(body) end end)
    pcall(BridgeVoice.ensure, body)
    local pid = nil
    pcall(function() pid = body:getPersistentOutfitID() end)
    clearDeadWorksRecord(pid)
end

local function releaseBody(body)
    if body == nil then return end
    tripwire("releaseBody", body, "release", "BridgeServer.releaseBody")
    unmarkHuman(body)
    pcall(function() body:setInvulnerable(false) end)
    pcall(function() body:setGodMod(false) end)
    pcall(function() body:setUseless(false) end)
    pcall(function() body:setNoTeeth(false) end)
    pcall(function() body:setTarget(nil) end)
    pcall(BridgeVoice.restore, body)
end


local function stillBody(body, pid)
    if body == nil or pid == nil then return false end
    local same = false
    pcall(function() same = body:getPersistentOutfitID() == pid end)
    return same
end



local function currentBody(who, rec)
    if rec.bodyId == nil then BridgeServer.bodies[who] = nil BridgeServer.lostLogged[who] = nil return nil end
    local b = BridgeServer.bodies[who]
    local ok = false
    if b ~= nil then


        pcall(function() ok = b:getPersistentOutfitID() == rec.bodyId and not b:isDead() and b:isExistInTheWorld() end)
    end
    if not ok then
        if BridgeServer.lostLogged[who] ~= rec.bodyId then
            BridgeServer.lostLogged[who] = rec.bodyId
            tripwire("currentBody_lost", b, "pid=" .. tostring(rec.bodyId), "BridgeServer.currentBody")
        end
        if b ~= nil then
            local alive, inWorld, ours, pidNow = false, false, false, nil
            pcall(function()
                alive = not b:isDead()
                inWorld = b:isExistInTheWorld()
                pidNow = b:getPersistentOutfitID()
            end)
            pcall(function() ours = BridgeServer.isCompanionBody(b) end)


            local looked = false
            pcall(function()
                local t = BridgeServer.lookAt[who]
                looked = t ~= nil and getTimestampMs() - t <= LOOK_RECLAIM_MS
            end)
            if alive and inWorld and ours and looked and pidNow ~= nil and pidNow ~= rec.bodyId then
                local pid = nil
                pcall(function() pid = BridgeServer.markId(pidNow) end)
                if pid ~= nil and not outfitIdTaken(b, pid) then
                    pcall(function() b:setPersistentOutfitID(pid, b:isPersistentOutfitInit()) end)
                    companionFlags(b)
                    applyCarry(b, rec)
                    rec.bodyId = b:getPersistentOutfitID()
                    rec.onlineId = nil
                    pcall(function() rec.onlineId = b:getOnlineID() end)
                    issue(rec.bodyId, who)
                    BridgeServer.touched[b] = rec.bodyId
                    BridgeServer.bodies[who] = b
                    transmit()
                    log("body of " .. tostring(who) .. " reclaimed after outfit change")
                    return b
                end
            end
        end


        local deadHere = false
        pcall(function() deadHere = b ~= nil and b:isDead() end)
        if deadHere and stillBody(b, rec.bodyId) then releaseBody(b) end
        local old = b
        b = findBody(rec.bodyId, rec.onlineId)
        BridgeServer.bodies[who] = b

        if b ~= nil and b ~= old then
            companionFlags(b)
            applyCarry(b, rec)
            log("body of " .. tostring(who) .. " found again, companion flags restored")
        end
    else
        BridgeServer.lostLogged[who] = nil
    end
    return b
end

local function forget(who, rec, why)
    local b = BridgeServer.bodies[who]
    tripwire("forget", b, why, "BridgeServer.forget")
    rec.horse = nil
    if stillBody(b, rec.bodyId) then releaseBody(b) end
    if b ~= nil and not stillBody(b, rec.bodyId) then
        pcall(function() if b:hasModData() then b:getModData().RandomZedsExcluded = nil end end)
    end

    if b ~= nil then BridgeServer.touched[b] = nil end
    rec.bodyId = nil
    rec.onlineId = nil
    BridgeServer.bodies[who] = nil
    BridgeServer.missing[who] = nil
    BridgeServer.diedCheck[who] = nil
    BridgeServer.deadFor[who], BridgeServer.undriven[who] = nil, nil
    transmit()
    log("body of " .. tostring(who) .. " forgotten: " .. tostring(why))
end

local function removeBody(who, rec)
    rec.horse = nil
    local body = currentBody(who, rec)
    tripwire("removeBody", body, "who=" .. tostring(who), "BridgeServer.removeBody")
    if body ~= nil then
        pcall(function()
            BridgeData.notePrevBody(rec, body:getPersistentOutfitID(),
                body:getX(), body:getY(), body:getZ(), false)
        end)
        releaseBody(body)
        pcall(function() body:removeFromSquare() end)
        pcall(function() body:removeFromWorld() end)
    end
    return body ~= nil
end

local function refreshOnline()
    local now = {}
    pcall(function()
        local list = getOnlinePlayers()
        for i = 0, list:size() - 1 do
            local p = list:get(i)
            if p ~= nil then now[p:getUsername()] = p end
        end
    end)


    for who in pairs(BridgeServer.panicSaved) do
        if now[who] == nil then BridgeServer.panicSaved[who] = nil BridgeServer.panicKeep[who] = nil end
    end
    BridgeServer.online = now
end

local function dist(a, x, y)
    local dx, dy = a:getX() - x, a:getY() - y
    return math.sqrt(dx * dx + dy * dy)
end

BridgeServer.Commands = {}

BridgeHorseServer = BridgeHorseServer or {}
BridgeHorseServer.disabled = false

local SERVER_RIDE_RANGE = 35

local function horseMounts()
    if BridgeHorseServer.mounts ~= nil then return BridgeHorseServer.mounts end
    local ok, mounts = pcall(require, "HorseMod/Mounts")
    if ok and type(mounts) == "table" then
        BridgeHorseServer.mounts = mounts
        return mounts
    end
    return nil
end

local function horseCommands()
    if BridgeHorseServer.commands ~= nil then return BridgeHorseServer.commands end
    local ok, cmds = pcall(require, "HorseMod/networking/commands")
    if ok and type(cmds) == "table" then
        BridgeHorseServer.commands = cmds
        return cmds
    end
    return nil
end

local function safeFalse(obj, method)
    local value = false
    if obj == nil or obj[method] == nil then return false end
    pcall(function() value = obj[method](obj) == true end)
    return value
end

function BridgeHorseServer.clear(who, rec, why)
    if rec == nil or rec.horse == nil then return false end
    rec.horse = nil
    transmit()
    log("horse association cleared " .. tostring(who) .. ": " .. tostring(why))
    return true
end

function BridgeHorseServer.validate(player, args)
    if player == nil then return nil, "no player" end
    if not BridgeData.horseRidingEnabled() then return nil, "disabled" end
    local who = player:getUsername()
    if BridgeServer.online[who] ~= player then return nil, "not online" end
    local mounts = horseMounts()
    local cmds = horseCommands()
    if mounts == nil or cmds == nil then return nil, "horse mod" end
    local mounted = false
    pcall(function() mounted = mounts.hasMount(player) == true end)
    local animal = nil
    pcall(function() animal = mounts.getMount(player) end)
    if not mounted or animal == nil then return nil, "not mounted" end
    if type(args.animal) ~= "number" then return nil, "bad animal" end
    local id = nil
    pcall(function() id = cmds.getAnimalId(animal) end)
    if id == nil or math.floor(args.animal) ~= id then return nil, "wrong animal" end
    local rec = record(who)
    if rec.bodyId == nil then return nil, "no body record" end
    local body = currentBody(who, rec)
    if body == nil then return nil, "no body" end
    local dead, inWorld, vehicle = false, false, nil
    pcall(function()
        dead = body:isDead()
        inWorld = body:isExistInTheWorld()
        vehicle = body:getVehicle()
    end)
    if dead or not inWorld then return nil, "body invalid" end
    if vehicle ~= nil then return nil, "body in vehicle" end
    if BridgeData.modeOf(rec) ~= "follow" then return nil, "not following" end
    if rec.car ~= nil then return nil, "in car" end
    if rec.horse ~= nil then return nil, "already riding" end
    local bx, by = body:getX(), body:getY()
    local px, py = player:getX(), player:getY()
    local dx, dy = bx - px, by - py
    if dx * dx + dy * dy > SERVER_RIDE_RANGE * SERVER_RIDE_RANGE then return nil, "too far" end
    if math.abs(body:getZ() - player:getZ()) > 0.5 then return nil, "different floor" end
    return id
end

function BridgeHorseServer.tick(who, rec, owner, body)
    if BridgeHorseServer.disabled then return false end
    if rec == nil or rec.horse == nil then return false end
    local mounts = horseMounts()
    local reason = nil
    if not BridgeData.horseRidingEnabled() then
        reason = "disabled"
    elseif owner == nil then
        reason = "owner offline"
    elseif safeFalse(owner, "isDead") then
        reason = "owner dead"
    elseif mounts == nil then
        reason = "horse mod"
    elseif rec.horse.b ~= rec.bodyId then
        reason = "body changed"
    elseif BridgeData.modeOf(rec) ~= "follow" then
        reason = "mode"
    elseif rec.car ~= nil then
        reason = "car"
    elseif body == nil then
        reason = "body"
    else
        local dead, inWorld, vehicle = false, false, nil
        pcall(function()
            dead = body:isDead()
            inWorld = body:isExistInTheWorld()
            vehicle = body:getVehicle()
        end)
        if dead or not inWorld then
            reason = "body"
        elseif vehicle ~= nil then
            reason = "body in vehicle"
        else
            local mount = nil
            pcall(function() mount = mounts.getMount(owner) end)
            if mount == nil then
                reason = "mount"
            else
                local hx, hy = mount:getX(), mount:getY()
                local bx, by = body:getX(), body:getY()
                local dhx, dhy = bx - hx, by - hy
                local dox, doy = bx - owner:getX(), by - owner:getY()
                if dox * dox + doy * doy > 3600 then
                    reason = "owner far"
                elseif dhx * dhx + dhy * dhy > 400 then
                    reason = "horse far"
                end
            end
        end
    end
    if reason ~= nil then
        BridgeHorseServer.clear(who, rec, reason)
        return false
    end
    return true
end

function BridgeHorseServer.onDismount(player, animal)
    if player == nil then return end
    local who = player:getUsername()
    local rec = record(who)
    if rec.horse == nil then return end
    if animal == nil then
        BridgeHorseServer.clear(who, rec, "dismount without animal")
        return
    end
    local cmds = horseCommands()
    local id = nil
    if cmds ~= nil then pcall(function() id = cmds.getAnimalId(animal) end) end
    if id == nil or rec.horse.h == id then
        BridgeHorseServer.clear(who, rec, "dismount")
    end
end

function BridgeHorseServer.install()
    if BridgeHorseServer.installed then return true end
    if BridgeHorseServer.disabled then return false end
    if BridgeData ~= nil and type(BridgeData.horseModActive) == "function" then
        local active = BridgeData.horseModActive()
        if not active and getActivatedMods ~= nil then
            BridgeHorseServer.disabled = true
            return false
        end
    end
    local mounts = horseMounts()
    if mounts == nil or type(mounts.onDismount) ~= "table" or type(mounts.onDismount.add) ~= "function" then
        return false
    end
    mounts.onDismount:add(function(player, animal) BridgeHorseServer.onDismount(player, animal) end)
    BridgeHorseServer.installed = true
    log("horse server hooks installed")
    return true
end

BridgeServer.Commands.horse = function(player, args)
    if BridgeHorseServer.disabled then return end
    local who = player:getUsername()
    local rec = record(who)
    if args.release == true then
        BridgeHorseServer.clear(who, rec, "release request")
        return
    end
    local id, why = BridgeHorseServer.validate(player, args)
    if id == nil then
        sendServerCommand(player, "Bridge", "horse", { ok = false, why = why })
        return
    end
    rec.horse = { h = id, b = rec.bodyId }
    transmit()
    sendServerCommand(player, "Bridge", "horse", { ok = true, h = id, b = rec.bodyId })
    log("horse passenger associated " .. tostring(who) .. " animal=" .. tostring(id))
end

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function() pcall(BridgeHorseServer.install) end)
end
if Events ~= nil and Events.OnServerStarted ~= nil then
    Events.OnServerStarted.Add(function() pcall(BridgeHorseServer.install) end)
end




local function companionOutfit()
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        on = mods ~= nil and (mods:contains("Bandits2") or mods:contains("\\Bandits2")
            or mods:contains("Bandits") or mods:contains("\\Bandits"))
    end)
    if not on then
        pcall(function() on = type(GetBanditClusterData) == "function" end)
    end
    return on and "Bedroom" or "Naked"
end

local function createBody(x, y, z, female)
    local body, failed = nil, nil
    local chance = (female == false) and 0 or 100
    local outfit = companionOutfit()
    for attempt = 1, 8 do
        BridgeServer.creating = true
        local okSpawn, list = pcall(addZombiesInOutfit, x, y, z, 1, outfit, chance, false, false, false, false, false, false, 1)
        BridgeServer.creating = false
        if not okSpawn then return nil, "addZombiesInOutfit failed: " .. tostring(list) end
        if list == nil or list:size() == 0 then return nil, "addZombiesInOutfit returned nothing" end
        local candidate = list:get(0)


        local pid = nil
        pcall(function() pid = BridgeServer.markId(candidate:getPersistentOutfitID()) end)
        local marked = false
        if pid ~= nil and not outfitIdTaken(candidate, pid) then
            pcall(function() candidate:setPersistentOutfitID(pid, candidate:isPersistentOutfitInit()) end)
            pcall(function() marked = candidate:getPersistentOutfitID() == pid end)
            if not marked then
                pcall(function() candidate:setPersistentOutfitID(pid) end)
                pcall(function() marked = candidate:getPersistentOutfitID() == pid end)
            end
        end
        if marked then





            pcall(function()
                local oc, op = candidate:getOwner(), candidate:getOwnerPlayer()
                if oc ~= nil or op ~= nil then
                    local was = "connection"
                    pcall(function() if op ~= nil then was = op:getUsername() end end)
                    candidate:setOwner(nil)
                    candidate:setOwnerPlayer(nil)
                    log("new body object came with an owner (" .. tostring(was) .. "), cleared")
                end
            end)
            pcall(BridgeVoice.ensure, candidate)
            return candidate, nil
        end



        unmarkHuman(candidate)
        if not BridgeData.foreign(candidate) then
            pcall(function() candidate:removeFromSquare() end)
            pcall(function() candidate:removeFromWorld() end)
        end
    end
    return nil, "no unique marked outfit id"
end


BridgeServer.Commands.spawn = function(player, args)
    local who = player:getUsername()
    local rec = record(who)
    if rec.horse ~= nil then
        rec.horse = nil
        transmit()
    end



    local newLife = args.newLife == true
    if newLife then
        rec.mode, rec.waitX, rec.waitY, rec.waitZ = "follow", nil, nil, nil
        log("new life for " .. tostring(who) .. ": follow, waiting place dropped")
    end
    if rec.bodyId ~= nil and currentBody(who, rec) ~= nil then
        if newLife then transmit() end
        sendServerCommand(player, "Bridge", "spawned", { id = rec.bodyId, existed = true, iseq = rec.iseq, newLife = newLife or nil })
        return
    end
    local x, y, z = math.floor(args.x or player:getX()), math.floor(args.y or player:getY()), math.floor(args.z or player:getZ())

    if dist(player, x, y) > 60 then
        x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    end
    local failed = nil
    local ok, err = pcall(function()
        local body, why = createBody(x, y, z, BridgeData.isFemale(rec))
        if body == nil then failed = why return end
        pcall(function() body:setTarget(player) end)
        companionFlags(body)
        applyCarry(body, rec)
        rec.parked = nil
        rec.bodyId = body:getPersistentOutfitID()
        issue(rec.bodyId, who)
        BridgeServer.touched[body] = rec.bodyId
        rec.onlineId = nil
        pcall(function() rec.onlineId = body:getOnlineID() end)
        rec.want = true
        rec.saved = rec.saved or 0
        BridgeServer.bodies[who] = body
        BridgeServer.missing[who] = nil
        BridgeServer.offline[who] = nil
        pcall(BridgeServer.suppressPanic, who, player, body)
        transmit()
        log("spawned body id=" .. tostring(rec.bodyId) .. " online=" .. tostring(rec.onlineId) .. " for " .. tostring(who) .. " at " .. x .. " " .. y .. " " .. z)
        sendServerCommand(player, "Bridge", "spawned", { id = rec.bodyId, iseq = rec.iseq, newLife = newLife or nil })
    end)
    if not ok or failed ~= nil then
        warn("spawn failed: " .. tostring(failed or err))
        sendServerCommand(player, "Bridge", "error", { text = "spawn failed: " .. tostring(failed or err) })
    end
end



BridgeServer.Commands.despawn = function(player, args)
    local who = player:getUsername()
    local rec = record(who)
    local function storeItems()
        local items = BridgeItems.text(args.items)
        if type(items) == "string" and #items <= BridgeItems.MAX_LENGTH and BridgeItems.text(rec.items) ~= items then
            BridgeItems.set(rec, items)
            rec.saved = 1
            transmit()
        end
    end
    if args.byCommand then rec.want = false end

    if args.id ~= nil and rec.bodyId ~= nil and args.id ~= rec.bodyId then
        if args.byCommand then transmit() end
        sendServerCommand(player, "Bridge", "despawned", { found = false })
        return
    end
    storeItems()
    if rec.bodyId == nil then

        if args.byCommand then transmit() end
        sendServerCommand(player, "Bridge", "despawned", { found = false })
        return
    end
    local id = rec.bodyId
    tripwire("despawn", currentBody(who, rec), "owner", "BridgeServer.Commands.despawn")
    local found = removeBody(who, rec)


    if not found then
        local n = -1
        pcall(function() n = getCell():getZombieList():size() end)
        log("despawn: body id=" .. tostring(id) .. " not found, zombies=" .. tostring(n) .. ", left to lost body check")
    end
    forget(who, rec, "despawn by owner")
    sendServerCommand(player, "Bridge", "despawned", { found = found })
end







BridgeServer.Commands.respawn = function(player, args)
    local who = player:getUsername()
    local rec = record(who)
    if args.id ~= nil and rec.bodyId ~= nil and args.id ~= rec.bodyId then return end
    if rec.bodyId ~= nil then
        local body = currentBody(who, rec)
        tripwire("respawn", body, "client_missed", "BridgeServer.Commands.respawn")
        local online, owner = "?", "?"
        if body ~= nil then
            pcall(function() online = tostring(body:getOnlineID()) end)
            pcall(function()
                local op = body:getOwnerPlayer()
                owner = op ~= nil and tostring(op:getUsername()) or "none"
            end)
        end
        log("respawn for " .. tostring(who) .. ": client did not receive body id=" .. tostring(rec.bodyId)
            .. " online=" .. online .. " owner=" .. owner .. " found=" .. tostring(body ~= nil) .. " ask=" .. tostring(args.n))
        local oldId = rec.bodyId
        removeBody(who, rec)
        forget(who, rec, "respawn: client did not receive it")




        sendServerCommand("Bridge", "stale", { id = oldId })
    end
    BridgeServer.Commands.spawn(player, args)
end



BridgeServer.Commands.died = function(player, args)
    local who, rec = BridgeData.ownerOf(world(), args.id)
    if who == nil then return end
    if currentBody(who, rec) == nil then
        forget(who, rec, "died, reported by " .. tostring(player:getUsername()))
    else
        BridgeServer.diedCheck[who] = nowMs() + DIED_RECHECK_MS
    end
end














local SNAP_SKIP = { p = true, h = true, w = true, as = true }

local STABLE_SKIP = { p = true, h = true, w = true, as = true, a = true, u = true, fa = true, md = true, bl = true, di = true }
local NEST_MAX = 16



local function snapMd(md)
    if type(md) ~= "table" then return nil end
    local out, any = {}, false
    for k, v in pairs(md) do
        if k ~= "Tooltip" then
            out[k] = v
            any = true
        end
    end
    if not any then return nil end
    local packed = BridgeItems.packTable(out)
    if packed == nil or #BridgeItems.esc(packed) > BridgeItems.MD_MAX then return nil end
    return out
end


local function flatten(r, parent, out)
    local copy = {}
    for k, v in pairs(r) do
        if k ~= "in" and k ~= "p" then copy[k] = v end
    end
    copy.md = snapMd(r.md)
    copy.p = parent
    out[#out + 1] = copy
    local me = #out
    if type(r["in"]) == "table" then
        for _, child in ipairs(r["in"]) do flatten(child, me, out) end
    end
end


local function subtree(list, idx)
    local function build(i, depth)
        local copy = {}
        for k, v in pairs(list[i]) do
            if k ~= "p" then copy[k] = v end
        end
        if depth < NEST_MAX then
            local kids = nil
            for j, x in ipairs(list) do
                if j ~= i and x.p == i then
                    kids = kids or {}
                    kids[#kids + 1] = build(j, depth + 1)
                end
            end
            copy["in"] = kids
        end
        return copy
    end
    return build(idx, 0)
end


local function removeSubtree(list, idx)
    local gone = { [idx] = true }
    local changed = true
    while changed do
        changed = false
        for j, x in ipairs(list) do
            if not gone[j] and x.p ~= nil and gone[x.p] then
                gone[j] = true
                changed = true
            end
        end
    end
    local map, out = {}, {}
    for j, x in ipairs(list) do
        if not gone[j] then
            out[#out + 1] = x
            map[j] = #out
        end
    end
    for _, x in ipairs(out) do
        if x.p ~= nil then x.p = map[x.p] end
    end
    return out
end


local function fieldsKey(x, skip)
    local copy = {}
    for k, v in pairs(x) do
        if k ~= "in" then copy[k] = v end
    end
    if type(copy.md) == "table" then copy.md = snapMd(copy.md) end
    return BridgeItems.encode({ copy }, skip)
end


local function kidsKey(types)
    table.sort(types)
    return table.concat(types, ",")
end
local function nestedKids(r, out, depth)
    out = out or {}
    depth = depth or 0
    if type(r["in"]) == "table" and depth < NEST_MAX then
        for _, c in ipairs(r["in"]) do
            out[#out + 1] = tostring(c.t)
            nestedKids(c, out, depth + 1)
        end
    end
    return out
end
local function flatKids(list, idx)
    local inside, out = { [idx] = true }, {}

    for j = idx + 1, #list do
        local x = list[j]
        if x.p ~= nil and inside[x.p] then
            inside[j] = true
            out[#out + 1] = tostring(x.t)
        end
    end
    return out
end




local function matchRecord(list, r, flags)
    local stable, full = fieldsKey(r, STABLE_SKIP), fieldsKey(r, SNAP_SKIP)
    local kids = kidsKey(nestedKids(r))
    local best, bestScore = nil, -1
    for i, x in ipairs(list) do
        if x.t == r.t then
            local score = 0
            if kidsKey(flatKids(list, i)) == kids then score = score + 8 end
            if fieldsKey(x, STABLE_SKIP) == stable then score = score + 4 end
            if fieldsKey(x, SNAP_SKIP) == full then score = score + 2 end
            if type(flags) == "table" then
                if (x.w == true) == (flags.w == true) then score = score + 1 end
                if (tonumber(x.h) or 0) == (tonumber(flags.h) or 0) then score = score + 1 end
                if (x.p == nil) == (flags.top == true) then score = score + 1 end
            end
            if score > bestScore then best, bestScore = i, score end
        end
    end
    return best
end
BridgeServer.snap = { flatten = flatten, subtree = subtree, removeSubtree = removeSubtree, match = matchRecord }












local JOURNAL_KEEP = 20000
local JOURNAL_KEY = "NotAloneJournal"
BridgeServer.journal = { epoch = nil, pending = {}, reconciled = {} }

local function journalStore()
    local s = ModData.getOrCreate(JOURNAL_KEY)
    if type(s.pending) ~= "table" then s.pending = {} end
    return s
end


local function jesc(who)
    return (string.gsub(BridgeItems.esc(who), "[ \t]", function(ch) return ch == " " and "%20" or "%09" end))
end
local function junesc(text)
    local plain = string.gsub(text, "%%(%x%x)", function(hex)
        if hex == "20" then return " " end
        if hex == "09" then return "\t" end
        return "%" .. hex
    end)
    return BridgeItems.unesc(plain)
end

local function journalFile()
    local key = "world"
    pcall(function() key = tostring(getWorld():getWorld()) end)
    return "bridge/server_journal_" .. string.gsub(key, "[^%w%-_]", "_") .. ".txt"
end

local function journalWrite(lines, append)
    local ok, err = pcall(function()
        local storage = getModStorage()
        local w
        if append == true then w = storage:appender(journalFile()) else w = storage:writer(journalFile()) end
        w:write(table.concat(lines, "\n") .. "\n")
        w:close()
    end)
    if not ok then warn("journal write failed: " .. tostring(err)) end
    return ok
end


local function journalNote(kind, who, rec, itemId, list)
    local epoch = BridgeServer.journal.epoch
    if epoch == nil then return end
    journalWrite({ string.format("%s %s %s %s %s %s", kind, tostring(epoch), jesc(who), tostring(rec.iseq or 0),
        tostring(itemId), BridgeItems.encode(list)) }, true)
end

local function journalRead()
    local lines = {}
    pcall(function()
        local r = getModStorage():reader(journalFile())
        if r == nil then return end
        while true do
            local line = r:readLine()
            if line == nil then break end
            if line ~= "" then lines[#lines + 1] = line end
        end
        r:close()
    end)
    return lines
end





local function journalStart(md)
    local J = BridgeServer.journal
    local store = journalStore()
    local prev = md.journalEpoch
    local pending = {}
    for who, list in pairs(store.pending) do
        if type(list) == "table" and #list > 0 then pending[who] = list end
    end
    local keep, seen = {}, false
    if prev ~= nil then
        for _, line in ipairs(journalRead()) do
            local mark = string.match(line, "^R (%S+)$")
            if mark ~= nil then
                if mark == tostring(prev) then seen = true end
                if seen then keep[#keep + 1] = line end
            elseif seen then
                local kind, ep, whoEsc, iseq, id, items = string.match(line, "^([GT]) (%S+) (%S+) (%S+) (%S+) ?(.*)$")
                if kind ~= nil and tonumber(id) ~= nil then
                    local who = junesc(whoEsc)
                    local rec = md.players[who]
                    local saved = (rec ~= nil and type(rec.iseq) == "number") and rec.iseq or 0
                    if ep ~= tostring(prev) or (tonumber(iseq) or 0) > saved then
                        keep[#keep + 1] = line
                        pending[who] = pending[who] or {}
                        pending[who][#pending[who] + 1] = { kind = kind, id = tonumber(id), items = BridgeItems.store(items) }
                    end
                end
            end
        end
    end
    if #keep > JOURNAL_KEEP then
        local cut = {}
        for i = #keep - JOURNAL_KEEP + 1, #keep do cut[#cut + 1] = keep[i] end
        keep = cut
    end
    J.epoch = nil
    pcall(function() J.epoch = getTimestampMs() end)
    if J.epoch == nil or J.epoch == 0 then J.epoch = 1 end

    if type(prev) == "number" and J.epoch <= prev then J.epoch = prev + 1 end
    keep[#keep + 1] = "R " .. tostring(J.epoch)
    journalWrite(keep, false)
    md.journalEpoch = J.epoch
    store.pending = pending
    J.pending, J.reconciled = pending, {}
    local n = 0
    for _, list in pairs(pending) do n = n + #list end
    if n > 0 then log("journal: " .. tostring(n) .. " transfers after the last world save wait for their players") end
end




local function journalReconcile(who, player)
    local J = BridgeServer.journal
    if J.reconciled[who] then return end
    J.reconciled[who] = true
    local list = J.pending[who]
    J.pending[who] = nil
    pcall(function() journalStore().pending[who] = nil end)
    if list == nil or #list == 0 then return end
    local rec = record(who)
    local items = BridgeItems.decode(rec.items or "")
    local added, removed, took = 0, 0, {}
    for _, e in ipairs(list) do
        local has = false
        if e.id ~= nil then
            pcall(function() has = player:getInventory():getItemWithIDRecursiv(e.id) ~= nil end)
        end
        local recs = BridgeItems.decode(e.items or "")
        if e.kind == "T" and e.id ~= nil then took[e.id] = true end
        if e.kind == "G" and not has and not took[e.id] and #recs > 0 then

            local base = #items
            for _, x in ipairs(recs) do
                if x.p ~= nil then x.p = x.p + base end
                items[#items + 1] = x
            end
            added = added + 1
        elseif e.kind == "T" and has and #recs > 0 then

            local idx = matchRecord(items, subtree(recs, 1), nil)
            if idx ~= nil then
                items = removeSubtree(items, idx)
                removed = removed + 1
            end
        end
    end
    if added + removed > 0 then
        local text = BridgeItems.encode(items)
        local fit = #BridgeItems.decode(text)
        if fit < #items then log("journal: " .. tostring(who) .. " snapshot full, " .. tostring(#items - fit) .. " records cut") end
        BridgeItems.set(rec, text)
        rec.saved = 1
        rec.iseq = (rec.iseq or 0) + 1
        transmit()
        log(string.format("journal: %s after server stop: %d given back to her, %d taken removed from her", tostring(who), added, removed))
    end
end
BridgeServer.journalStart, BridgeServer.journalReconcile = journalStart, journalReconcile


local function gunItemFor(body, rec)
    if body == nil or rec == nil then return nil end
    return BridgeGunRules.findGunItem(body, rec.gunId, rec.gunType)
end


local function syncGunState(who, rec)
    if rec == nil then return nil end
    if BridgeServer.magRef ~= nil then BridgeServer.magRef[tostring(who or "")] = nil end
    if BridgeServer.gunDesc ~= nil then BridgeServer.gunDesc[tostring(who or "")] = nil end
    rec.gunReloadStage, rec.gunReloadUntil, rec.gunReloadMagId, rec.gunReloadFamily = nil, nil, nil, nil
    rec.gunReloadRounds = nil
    rec.gunReloadVirtual = nil
    rec.gunReloadSavedRounds = nil
    rec.gunReloadBaseRounds = nil
    rec.gunEjectId, rec.gunEjectFamily, rec.gunEjectType = nil, nil, nil
    rec.gunEjectRound = nil
    rec.gunEjectRoundsLeft = nil
    local body = currentBody(who, rec)
    local item = gunItemFor(body, rec)
    if item == nil then
        rec.gunRounds = tonumber(rec.gunRounds) or 0
        return nil
    end
    rec.gunRounds = BridgeGunRules.roundsOf(item)
    return item
end


local function serverHome(h)
    if type(h) ~= "table" then return nil end
    local z1, z2 = h.z1, h.z2
    if type(z1) ~= "number" or type(z2) ~= "number" then
        z1, z2 = h.z, h.z
    end
    z1, z2 = math.floor(z1), math.floor(z2)
    if z1 > h.z then z1 = h.z end
    if z2 < h.z then z2 = h.z end
    if (z2 - z1 + 1) > BridgeData.HOME_MAX_FLOORS then z2 = z1 + BridgeData.HOME_MAX_FLOORS - 1 end
    local out = { x = h.x, y = h.y, z = h.z, w = h.w, h = h.h }
    if z1 < z2 then
        out.z1, out.z2 = z1, z2
    else
        out.z1, out.z2 = h.z, h.z
    end

    local cell = nil
    pcall(function() cell = getCell() end)
    if cell ~= nil and h.bld ~= nil then
        local sq = nil
        pcall(function() sq = cell:getGridSquare(h.x, h.y, h.z) end)
        local got = BridgeData.buildingIdOf(sq)
        if got ~= nil and got == h.bld then
            out.bld = h.bld
            local def = nil
            pcall(function()
                local b = sq ~= nil and sq:getBuilding() or nil
                def = b ~= nil and b:getDef() or nil
            end)
            if def ~= nil then
                local minZ, maxZ = nil, nil
                pcall(function() minZ, maxZ = def:getMinLevel(), def:getMaxLevel() end)
                if minZ ~= nil and maxZ ~= nil then
                    if out.z1 < minZ then out.z1 = minZ end
                    if out.z2 > maxZ then out.z2 = maxZ end
                end
            end
        end
    end
    if out.z1 > h.z or out.z2 < h.z or out.z1 >= out.z2 then
        out.z1, out.z2 = h.z, h.z
    end
    local clean = BridgeData.cleanHome(out)
    if clean ~= nil then
        if clean.z1 ~= h.z1 or clean.z2 ~= h.z2 or clean.bld ~= h.bld then
            log(string.format("home clamp %d,%d z%s..z%s bld=%s (was z%s..z%s bld=%s)",
                clean.x, clean.y, tostring(clean.z1), tostring(clean.z2), tostring(clean.bld),
                tostring(h.z1), tostring(h.z2), tostring(h.bld)))
        end
        return clean
    end
    log("home clamp failed: keeping the request")
    return h
end


BridgeServer.GIFTS = { ["Base.WaterBottle"] = true, ["Base.GranolaBar"] = true, ["Base.Crisps"] = true,
    ["Base.BeefJerky"] = true, ["Base.Chocolate_Candy"] = true, ["Base.Gum"] = true,
    ["Base.LighterDisposable"] = true, ["Base.CigarettePack"] = true }

local function inCarWith(player, rec)
    local c = rec and rec.car
    if type(c) ~= "table" or not c.inside then return false end
    local yes = false
    pcall(function()
        local v = player:getVehicle()
        yes = v ~= nil and v:getId() == c.v
    end)
    return yes
end

BridgeServer.moodTalkAt = {}
BridgeServer.moodAt = {}
local MOOD_GAP_MS = 2000
BridgeServer.wakeAt = {}
local WAKE_GAP_MS = 2000
local claimAt = {}
local function staleNearSpot(spots, z, radius)
    if spots == nil or z == nil then return false end
    local x, y, zz = nil, nil, nil
    pcall(function() x, y, zz = z:getX(), z:getY(), z:getZ() end)
    if x == nil or y == nil then return false end
    for _, s in ipairs(spots) do
        local e = s.e
        if e.x ~= nil and e.y ~= nil and math.abs(zz - (e.z or 0)) < 1.0 then
            local dx, dy = x - e.x, y - e.y
            if math.sqrt(dx * dx + dy * dy) <= radius then return true end
        end
    end
    return false
end

local function staleRemoveBody(z, batch)
    if z == nil then return nil end
    tripwire("staleRemoveBody", z, "batch", "BridgeServer.staleRemoveBody")
    local pid, oid, x, y, zz = nil, nil, nil, nil, nil
    pcall(function()
        pid = z:getPersistentOutfitID()
        oid = z:getOnlineID()
        x, y, zz = z:getX(), z:getY(), z:getZ()
    end)
    releaseBody(z)
    pcall(function() z:removeFromSquare() end)
    pcall(function() z:removeFromWorld() end)
    BridgeServer.touched[z] = nil
    if pid ~= nil then
        local out = { id = pid, oid = oid, x = x, y = y, z = zz }
        if batch ~= nil then batch[#batch + 1] = out
        else sendServerCommand("Bridge", "stale", out) end
    end
    return pid
end

local function staleLastRecord(md, pid)
    for who, rec in pairs(md.players) do
        if rec.bodyId == nil and rec.lastBodyId == pid then return who, rec end
    end
    return nil, nil
end

function BridgeServer.removeStray(id, by, x1, y1, x2, y2, oid, x, y, z)
    if id == nil and oid == nil and x == nil then return false end
    local md = world()
    if id ~= nil then
        for _, rec in pairs(md.players) do
            if rec.bodyId == id then return false end
        end
    end
    local prev, spots = BridgeData.prevIndex(md.players, BridgeData.prevNow())
    local byId = id ~= nil and BridgeServer.hasMark(id) and issuedMap()[id] ~= nil
    local byNote = id ~= nil and prev[id] ~= nil
    local target = nil
    if id ~= nil then target = findBody(id, oid) end
    if target == nil and oid ~= nil then
        pcall(function()
            local list = getCell():getZombieList()
            if list == nil then return end
            for i = 0, list:size() - 1 do
                local b = list:get(i)
                local bid = nil
                pcall(function() bid = b:getOnlineID() end)
                if bid ~= nil and bid == oid and not b:isDead() then target = b break end
            end
        end)
    end
    if target == nil and x ~= nil and y ~= nil then
        local best, bestD = nil, nil
        pcall(function()
            local list = getCell():getZombieList()
            if list == nil then return end
            for i = 0, list:size() - 1 do
                local b = list:get(i)
                local bx, by, bz = b:getX(), b:getY(), b:getZ()
                if math.abs(bz - (z or 0)) < 1.0 then
                    local dx, dy = bx - x, by - y
                    local d = math.sqrt(dx * dx + dy * dy)
                    if d <= 2 and (bestD == nil or d < bestD) then best, bestD = b, d end
                end
            end
        end)
        target = best
    end
    if target == nil then return false end
    local accepted = byId or byNote or staleNearSpot(spots, target, 2)
    if not accepted then
        local comp = false
        pcall(function() comp = BridgeServer.isCompanionBody(target) == true end)
        accepted = comp
    end
    if not accepted and (oid ~= nil or x ~= nil) then accepted = true end
    if not accepted then return false end
    if BridgeData.foreign(target) then return false end
    if x1 ~= nil then
        local tx, ty = nil, nil
        pcall(function() tx, ty = target:getX(), target:getY() end)
        if tx == nil or tx < x1 or tx >= x2 or ty < y1 or ty >= y2 then return false end
    end
    local pid = staleRemoveBody(target)
    log("stray body id=" .. tostring(pid or id) .. " removed, reported by " .. tostring(by))
    return true
end
local LOOK_NEAR = 60
BridgeServer.gunAt = BridgeServer.gunAt or {}
BridgeServer.gunDesc = BridgeServer.gunDesc or {}
BridgeServer.magRef = BridgeServer.magRef or {}

local function gunDescFor(who, gunType, item)
    if BridgeServer.gunDesc == nil then BridgeServer.gunDesc = {} end
    local key = tostring(who or "")
    local hit = BridgeServer.gunDesc[key]
    if hit ~= nil and hit.type == gunType then return hit.desc end
    local gun = item
    if gun == nil and gunType ~= nil then
        pcall(function() gun = instanceItem(gunType) end)
    end
    if gun == nil then return nil end
    local desc = BridgeGunRules.describe(gun)
    BridgeServer.gunDesc[key] = { type = gunType, desc = desc }
    return desc
end

local function gunPeaceful(z, player)
    local compat = rawget(_G, "BridgeALifeCompat")
    if type(compat) == "table" and type(compat.peaceful) == "function" then
        local ok, answer = pcall(compat.peaceful, z, player)
        if ok then return answer end
    end
    local ok, answer = pcall(BridgeData.foreignPeaceful, z, player)
    if ok then return answer end
    return nil
end

local function gunTarget(player, args)
    local target = nil
    local tid = tonumber(args and args.targetId)
    if tid ~= nil then
        pcall(function()
            local list = getCell():getZombieList()
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= nil then
                    local oid = nil
                    pcall(function() oid = z:getOnlineID() end)
                    if oid == tid then target = z break end
                end
            end
        end)
    end
    if target == nil then
        local x, y, zz = tonumber(args and args.x), tonumber(args and args.y), tonumber(args and args.z)
        if x ~= nil and y ~= nil and zz ~= nil then
            pcall(function()
                local list = nil
                if BridgeZScan ~= nil then list = BridgeZScan.near(x, y, 3.0, { tag = "gun.target" }) end
                if list == nil then list = getCell():getZombieList() end
                if list == nil then return end
                for i = 0, list:size() - 1 do
                    local z = list:get(i)
                    if z ~= nil and math.abs(z:getZ() - zz) < 0.5 and dist(z, x, y) <= 1.0 then
                        target = z
                        break
                    end
                end
            end)
        end
    end
    if target == nil then
        pcall(function()
            if tid ~= nil and BridgeAnimalScan ~= nil and type(BridgeAnimalScan.byOnlineId) == "function" then
                target = BridgeAnimalScan.byOnlineId(tid, { tag = "server" })
            end
            if target == nil then
                local x, y, zz = tonumber(args.x), tonumber(args.y), tonumber(args.z)
                if x == nil or y == nil or zz == nil then return end
                if BridgeAnimalScan == nil or type(BridgeAnimalScan.find) ~= "function" then return end
                local found = BridgeAnimalScan.find(function(e)
                    return e.a ~= nil and math.abs(e.a:getZ() - zz) < 0.5 and dist(e.a, x, y) <= 1.0
                end, 1, { tag = "server" })
                if found[1] ~= nil then target = found[1].a end
            end
        end)
    end
    if target == nil and BridgeKnoxNpc ~= nil then
        pcall(function()
            local id = tonumber(args and args.npcId)
            if id == nil then return end
            local npc = BridgeKnoxNpc.byId(id)
            if npc ~= nil and BridgeKnoxNpc.hostile(npc, player) then target = npc end
            if target ~= nil then return end
            local x, y, zz = tonumber(args.x), tonumber(args.y), tonumber(args.z)
            if x == nil or y == nil or zz == nil then return end
            local list = BridgeKnoxNpc.near(x, y, 1.5, player)
            for i = 1, #list do
                local n = list[i]
                if n ~= nil and math.abs(n:getZ() - zz) < 0.5 and dist(n, x, y) <= 1.0 then
                    target = n
                    return
                end
            end
        end)
    end
    return target
end


local function applyGunHit(body, gun, target, damage, crit)
    if body == nil or gun == nil or target == nil then return false, 0, 0, false, nil end
    if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.isNpc(target) then
        local ok, hpB, hpA, killed = BridgeKnoxNpc.hit(target, body, gun, damage, crit)
        return ok, hpB, hpA, killed, nil
    end
    if instanceof(target, "IsoAnimal") then
        local hpBefore = 0
        pcall(function() hpBefore = target:getHealth() end)
        if BridgeAnimals ~= nil then BridgeAnimals.apply(target, damage, body) end
        local hpAfter = hpBefore
        pcall(function() hpAfter = target:getHealth() end)
        local killed = false
        pcall(function() killed = target:isDead() == true or target:getHealth() <= 0 end)
        return true, hpBefore, hpAfter, killed, nil
    end
    local hpBefore = 0
    pcall(function() hpBefore = target:getHealth() end)
    local fake = nil
    pcall(function() fake = getCell():getFakeZombieForHit() end)
    local attacker = fake or body
    local reaction = BridgeGunRules.shotReaction(body, target, crit)
    pcall(function() attacker:setVariable("ZombieHitReaction", reaction) end)
    pcall(function() body:setVariable("ZombieHitReaction", reaction) end)
    pcall(function() target:setHitFromBehind(body:isBehind(target)) end)
    pcall(function() target:setAttackedBy(attacker) end)
    pcall(function() target:setPlayerAttackPosition(target:testDotSide(body)) end)
    pcall(function() target:setHitHeadWhileOnFloor(0) end)
    pcall(function() target:setHitLegsWhileOnFloor(false) end)
    pcall(function() body:setCriticalHit(crit) end)
    local ok, err = pcall(function() target:Hit(gun, attacker, damage, false, 1, false) end)
    pcall(function() body:setCriticalHit(false) end)
    if not ok then log("gunShot Hit failed: " .. tostring(err)) end
    local hpAfter = hpBefore
    pcall(function() hpAfter = target:getHealth() end)
    local killed = false
    pcall(function() killed = target:isDead() == true or target:getHealth() <= 0 end)
    return ok, hpBefore, hpAfter, killed, reaction
end


local function gunExtraCandidates(body, player, primary, modeRange)
    local out = {}
    local cell = getCell()
    if cell == nil then return out end
    local friendlies = {}
    for _, p in pairs(BridgeServer.online or {}) do
        if p ~= nil then friendlies[#friendlies + 1] = p end
    end
    local list = nil
    if BridgeZScan ~= nil then
        list = BridgeZScan.near(body:getX(), body:getY(), modeRange + 1, { tag = "gun.extra" })
    end
    if list == nil then list = cell:getZombieList() end
    if list == nil then return out end
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z ~= nil and z ~= body and BridgeServer.isCompanionBody(z) then
            friendlies[#friendlies + 1] = z
        end
    end
    local allowedFor = function(z) return gunPeaceful(z, player) end
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z ~= nil and z ~= body and z ~= primary and z ~= player
            and not BridgeServer.isCompanionBody(z)
            and (BridgeGunRules.foreignGunAllowed(z, allowedFor)
                or (BridgeBandits ~= nil and BridgeBandits.hostileTarget(z)))
            and not BridgeData.dragged(z) and not BridgeData.friendlyNpc(z) then
            local alive = false
            pcall(function() alive = z:isAlive() and z:getHealth() > 0 and not z:isOnKillDone() end)
            if alive and math.abs(z:getZ() - body:getZ()) < 0.8 then
                local zd = dist(body, z:getX(), z:getY())
                if zd <= modeRange + 1 then
                    local clear = false
                    pcall(function()
                        clear = BridgeGunRules.fireLineClear(cell, body:getX(), body:getY(), body:getZ(),
                            z:getX(), z:getY(), z:getZ()) == true
                    end)
                    if clear and BridgeGunRules.friendlyInLine(body, z, friendlies) == nil then
                        out[#out + 1] = z
                    end
                end
            end
        end
    end
    return out
end


local function clearReload(rec, who)
    if BridgeServer.magRef ~= nil then BridgeServer.magRef[tostring(who or "")] = nil end
    if BridgeServer.gunDesc ~= nil then BridgeServer.gunDesc[tostring(who or "")] = nil end
    rec.gunReloadStage, rec.gunReloadUntil, rec.gunReloadMagId = nil, nil, nil
    rec.gunReloadFamily, rec.gunReloadRounds = nil, nil
    rec.gunReloadUsed = nil
    rec.gunReloadVirtual = nil
    rec.gunReloadClientAmmo = nil
    rec.gunReloadSavedRounds, rec.gunReloadBaseRounds = nil, nil
    rec.gunEjectId, rec.gunEjectFamily, rec.gunEjectType = nil, nil, nil
    rec.gunEjectRound = nil
    rec.gunEjectRoundsLeft = nil
end


local function reloadStale(rec)
    if rec.gunReloadStage == nil then return false end
    local untilMs = tonumber(rec.gunReloadUntil) or 0
    if untilMs <= 0 then return true end
    return getTimestampMs() > untilMs + 2000
end


local RELOAD_TICK_MS = 1000 / 60

local function reloadLevel(rec)
    local skills = BridgeData.skillsOf(rec) or {}
    return BridgeData.levelFromXp("Reloading", skills.Reloading or 0)
end

local function reloadTotalMs(desc, needed, level)
    local factor = BridgeGunRules.reloadFactor(level)
    local family = desc.reloadFamily or "handgun"
    local base = 0
    if desc.external == true then
        local unload = (family == "rifle") and 45 or 36
        local load = (family == "rifle") and 81 or 66
        local rack = (family == "rifle") and 30 or 21
        base = unload + load + rack
    else
        local per = 35
        if family == "shotgun" then per = 50 elseif family == "revolver" then per = 57 end
        local rack = (family == "rifle_nomag") and 30 or 21
        base = per * math.max(1, needed) + rack
    end
    return (base / factor) * RELOAD_TICK_MS
end

local function companionAt(player, args, reach)
    local who = player:getUsername()
    local rec = record(who)
    if rec.bodyId == nil then return nil, nil end
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
    if x == nil or y == nil or z == nil then return nil, nil end
    if dist(player, x + 0.5, y + 0.5) > 60 then return nil, nil end
    local body = currentBody(who, rec)
    if body == nil then return nil, nil end
    if dist(body, x + 0.5, y + 0.5) > (reach or 6) then return nil, nil end
    if math.abs(body:getZ() - z) >= 1 then return nil, nil end
    local sq = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z))
    if sq == nil then return nil, nil end
    return body, sq
end





local function companionAtRelaxed(player, args, reach)
    local body, sq = companionAt(player, args, reach)
    if body ~= nil and sq ~= nil then return body, sq end
    local who = player:getUsername()
    local rec = record(who)
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
    if rec.bodyId == nil or x == nil or y == nil or z == nil
            or dist(player, x + 0.5, y + 0.5) > 60 then
        return nil, nil
    end
    body = BridgeServer.bodies[who] or currentBody(who, rec)
    sq = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z))
    if body == nil or sq == nil then return nil, nil end



    if math.abs(body:getZ() - z) >= 1 then return nil, nil end
    return body, sq
end

local function actorReach(player, body, args, tx, ty)
    local bx, by = tonumber(args.bx), tonumber(args.by)
    if bx ~= nil and by ~= nil and dist(player, bx, by) <= 60 then
        local dx, dy = bx - tx, by - ty
        return math.sqrt(dx * dx + dy * dy)
    end
    return dist(body, tx, ty)
end

local function animalReach(player, body, args, animal)
    return actorReach(player, body, args, animal:getX(), animal:getY())
end

BridgeServer.animalHolds = BridgeServer.animalHolds or {}

local function serverCorpseOn(sq, cx, cy)
    local best, bestD = nil, nil
    if sq == nil then return nil end
    pcall(function()
        local mv = sq:getStaticMovingObjects()
        if mv == nil then return end
        for i = 0, mv:size() - 1 do
            local c = mv:get(i)
            if c ~= nil and instanceof(c, "IsoDeadBody") and not c:isAnimal() then
                local d = 0
                if cx ~= nil and cy ~= nil then d = (c:getX() - cx) ^ 2 + (c:getY() - cy) ^ 2 end
                if bestD == nil or d < bestD then best, bestD = c, d end
            end
        end
    end)
    return best
end

function BridgeServer.resolveRef(sq, ref, player)
    local c = nil
    pcall(function()
        if sq == nil or type(ref) ~= "table" then return end
        if ref.kind == "veh" then
            local v = nil
            pcall(function() v = getVehicleById(ref.v) end)
            if v ~= nil then
                local part = nil
                pcall(function() part = v:getPartById(ref.p) end)
                if part ~= nil then
                    local okAccess = true
                    if player ~= nil then
                        pcall(function() okAccess = v:canAccessContainer(part:getIndex(), player) ~= false end)
                    end
                    if okAccess then pcall(function() c = part:getItemContainer() end) end
                end
            end
        elseif ref.kind == "floor" then
            local wobs = nil
            pcall(function() wobs = sq:getWorldObjects() end)
            if wobs ~= nil then
                for k = 0, wobs:size() - 1 do
                    local it = nil
                    pcall(function() it = wobs:get(k):getItem() end)
                    if it ~= nil then
                        pcall(function() c = it:getContainer() end)
                        if c ~= nil then break end
                    end
                end
            end
            if c == nil then pcall(function() c = sq:getFloor() end) end
        elseif ref.kind == "body" then
            local mv = sq:getStaticMovingObjects()
            if mv ~= nil then
                for k = 0, mv:size() - 1 do
                    local cand = mv:get(k)
                    local ci = -1
                    pcall(function() ci = cand:getStaticMovingObjectIndex() end)
                    if ci == ref.i or k == ref.i then
                        c = cand:getContainer()
                        break
                    end
                end
            end
        else
            local objs = nil
            pcall(function() objs = sq:getObjects() end)
            local o = BridgeData.objAtIndex(objs, ref.o)
            if o ~= nil then
                local cidx = tonumber(ref.c)
                if cidx == nil or cidx < 0 then
                    pcall(function() c = o:getContainer() end)
                else
                    c = BridgeData.containerAtIndex(o, cidx)
                end
            end
            if c == nil then
                local on, cn = 0, 0
                pcall(function() if objs ~= nil then on = objs:size() end end)
                pcall(function() if o ~= nil then cn = o:getContainerCount() end end)
                log(string.format("ref rejected: kind=%s x=%s y=%s z=%s o=%s c=%s objects=%d containers=%d",
                    tostring(ref.kind), tostring(ref.x), tostring(ref.y), tostring(ref.z),
                    tostring(ref.o), tostring(ref.c), on, cn))
            end
        end
    end)
    return c
end





BridgeServer.Commands.parked = function(player, args)
    local who = player:getUsername()
    local rec = record(who)
    local on = args.on == true
    if rec.parked ~= on then
        rec.parked = on or nil
        transmit()
    end
    log("parked " .. tostring(who) .. "=" .. tostring(on))
end


local FETCH_MARGIN = 6


local function homeRectOf(rec, allFloors)
    local h = rec ~= nil and rec.home or nil
    if type(h) ~= "table" then return nil end
    if type(h.x) ~= "number" or type(h.y) ~= "number" or type(h.z) ~= "number"
        or type(h.w) ~= "number" or type(h.h) ~= "number" then return nil end
    local z1, z2 = BridgeData.homeRange(h, allFloors == true)
    if z1 == nil then z1, z2 = h.z, h.z end
    return h, h.x, h.y, h.x + h.w - 1, h.y + h.h - 1, z1, z2
end


local function homeFloors(h, z1, z2, body)
    local out = {}
    if z1 == nil or z2 == nil then return out end
    local base = nil
    if body ~= nil then pcall(function() base = math.floor(body:getZ()) end) end
    base = base or h.z
    for z = z1, z2 do out[#out + 1] = z end
    table.sort(out, function(a, c)
        local da, dc = math.abs(a - base), math.abs(c - base)
        if da == dc then return a > c end
        return da < dc
    end)
    return out
end


local function findHomeItem(rec, body, player, wantId)
    local all = BridgeData.optionOf(rec, "homeAllFloors")
    local h, x1, y1, x2, y2, z1, z2 = homeRectOf(rec, all)
    if h == nil or wantId == nil then return nil, nil end
    local found, foundC = nil, nil
    local seen = {}
    local floors = homeFloors(h, z1, z2, body)
    for fi = 1, #floors do
        if found ~= nil then break end
        local z = floors[fi]
        for x = x1, x2 do
            if found ~= nil then break end
            for y = y1, y2 do
                if found ~= nil then break end
                local sq = nil
                pcall(function() sq = getCell():getGridSquare(x, y, z) end)
                if sq ~= nil and BridgeData.homeBuildingOk(h, sq) then
                    local function scan(objs)
                        if objs == nil or found ~= nil then return end
                        for i = 0, objs:size() - 1 do
                            if found ~= nil then return end
                            local o = objs:get(i)
                            if o ~= nil then
                                local n = 0
                                pcall(function() n = o:getContainerCount() end)
                                for j = 0, n - 1 do
                                    if found ~= nil then return end
                                    local c = nil
                                    pcall(function() c = o:getContainerByIndex(j) end)
                                    if c ~= nil and not seen[c] then
                                        seen[c] = true
                                        local skip = false
                                        pcall(function() skip = body ~= nil and c == body:getInventory() end)
                                        if not skip then
                                            pcall(function()
                                                if instanceof(o, "IsoThumpable") and o:isLockedToCharacter(player) then skip = true end
                                            end)
                                        end
                                        if not skip then
                                            local list = nil
                                            pcall(function() list = c:getItems() end)
                                            if list ~= nil then
                                                for k = 0, list:size() - 1 do
                                                    local it = list:get(k)
                                                    local id = nil
                                                    pcall(function() if it ~= nil then id = it:getID() end end)
                                                    if id ~= nil and id == wantId then
                                                        found, foundC = it, c
                                                        return
                                                    end
                                                end
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                    pcall(function() scan(sq:getObjects()) end)
                    pcall(function() scan(sq:getSpecialObjects()) end)
                    pcall(function() scan(sq:getStaticMovingObjects()) end)
                end
            end
        end
    end
    return found, foundC
end


local function collectHomeItems(rec, body, player, fullType, want)
    local all = BridgeData.optionOf(rec, "homeAllFloors")
    local h, x1, y1, x2, y2, z1, z2 = homeRectOf(rec, all)
    local out, total = {}, 0
    local wanted = nil
    if type(fullType) == "string" then
        wanted = { [fullType] = true }
    elseif type(fullType) == "table" then
        wanted = {}
        for i = 1, #fullType do
            if type(fullType[i]) == "string" then wanted[fullType[i]] = true end
        end
    end
    if h == nil or wanted == nil then return out, total end
    local need = math.floor(tonumber(want) or 0)
    if need <= 0 then need = 1 end
    local seen = {}
    local floors = homeFloors(h, z1, z2, body)
    for fi = 1, #floors do
        if total >= need then break end
        local z = floors[fi]
        for x = x1, x2 do
            if total >= need then break end
            for y = y1, y2 do
                if total >= need then break end
                local sq = nil
                pcall(function() sq = getCell():getGridSquare(x, y, z) end)
                if sq ~= nil and BridgeData.homeBuildingOk(h, sq) then
                    local function scan(objs)
                        if objs == nil or total >= need then return end
                        for i = 0, objs:size() - 1 do
                            if total >= need then return end
                            local o = objs:get(i)
                            if o ~= nil then
                                local n = 0
                                pcall(function() n = o:getContainerCount() end)
                                for j = 0, n - 1 do
                                    if total >= need then return end
                                    local c = nil
                                    pcall(function() c = o:getContainerByIndex(j) end)
                                    if c ~= nil and not seen[c] then
                                        seen[c] = true
                                        local skip = false
                                        pcall(function() skip = body ~= nil and c == body:getInventory() end)
                                        if not skip then
                                            pcall(function()
                                                if instanceof(o, "IsoThumpable") and o:isLockedToCharacter(player) then skip = true end
                                            end)
                                        end
                                        if not skip then
                                            local list = nil
                                            pcall(function() list = c:getItems() end)
                                            if list ~= nil then
                                                for k = 0, list:size() - 1 do
                                                    if total >= need then return end
                                                    local it = list:get(k)
                                                    local full = nil
                                                    pcall(function() if it ~= nil then full = it:getFullType() end end)
                                                    if full ~= nil and wanted[full] then
                                                        local cnt = 0
                                                        pcall(function() cnt = it:getCount() end)
                                                        cnt = math.floor(tonumber(cnt) or 1)
                                                        if cnt < 1 then cnt = 1 end
                                                        out[#out + 1] = { item = it, container = c, count = cnt }
                                                        total = total + cnt
                                                    end
                                                end
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                    pcall(function() scan(sq:getObjects()) end)
                    pcall(function() scan(sq:getSpecialObjects()) end)
                    pcall(function() scan(sq:getStaticMovingObjects()) end)
                end
            end
        end
    end
    return out, total
end


local function splitHomePacket(player, container, item, info)
    if container == nil or item == nil or info == nil then return false end
    local seedProbe = instanceItem(info.seed)
    local emptyProbe = instanceItem(info.empty)
    if seedProbe == nil or emptyProbe == nil then return false end
    local per = BridgeGardening.SEEDS_PER_PACKET or 5
    pcall(function()
        if container:hasRoomFor(player, seedProbe) == false then error("no room") end
    end)
    local removed, added, addedCount = false, nil, 0
    local ok, err = pcall(function()
        container:Remove(item)
        removed = true
        sendRemoveItemFromContainer(container, item)
        pcall(function() added = container:AddItems(info.seed, per) end)
        if added ~= nil then pcall(function() addedCount = added:size() end) end
        if addedCount < per then error("seeds rejected " .. tostring(addedCount)) end
        pcall(function() sendAddItemsToContainer(container, added) end)
        local empty = nil
        pcall(function() empty = container:AddItem(info.empty) end)
        if empty == nil then error("empty packet rejected") end
        pcall(function() sendAddItemToContainer(container, empty) end)
    end)
    if not ok then
        pcall(function()
            if added ~= nil then
                for i = addedCount - 1, 0, -1 do
                    local one = added:get(i)
                    if one ~= nil then container:Remove(one) end
                end
            end
            if removed then
                container:AddItem(item)
                sendAddItemToContainer(container, item)
            end
        end)
        log("fetchSeeds: opening " .. tostring(info.seed) .. " packet failed: " .. tostring(err))
        return false
    end
    return true
end

local function onClientCommand(module, command, player, args)
    if module ~= "Bridge" then return end
    local handler = BridgeServer.Commands[command]
    if handler == nil then return end

    pcall(function() journalReconcile(player:getUsername(), player) end)
    local ok, err = pcall(handler, player, args or {})
    if not ok then warn("command " .. tostring(command) .. " failed: " .. tostring(err)) end
end








local function onZombieCreate(z)
    if z == nil then return end


    if BridgeServer.touched[z] ~= nil then
        BridgeServer.touched[z] = nil
        unmarkHuman(z)
        pcall(function() z:setUseless(false) end)
        pcall(function() z:setGodMod(false) end)
        pcall(function() z:setInvulnerable(false) end)
        pcall(function() z:setNoTeeth(false) end)
    end
    if BridgeServer.creating then
        markHuman(z)
        pcall(BridgeVoice.ensure, z)
    end
    local pid = nil
    pcall(function() pid = z:getPersistentOutfitID() end)

    if not BridgeServer.hasMark(pid) or issuedMap()[pid] == nil then return end
    BridgeServer.lost[#BridgeServer.lost + 1] = { z = z, pid = pid }
end





local function removeLost()
    local list = BridgeServer.lost
    BridgeServer.lost = {}
    local md = world()
    for _, p in ipairs(list) do
        local z, pid = p.z, p.pid



        local listed = false
        pcall(function() listed = getCell():getZombieList():contains(z) end)
        local where = ""
        pcall(function() where = string.format(" at %.1f %.1f %.0f", z:getX(), z:getY(), z:getZ()) end)
        local e = issuedMap()[pid]
        local owner = e and e.who or nil
        if BridgeData.foreign(z) then
            log("lost body id=" .. tostring(pid) .. " is a body of another NPC mod now, left" .. where)
        elseif stillBody(z, pid) and listed then
            releaseBody(z)
            pcall(function() z:removeFromSquare() end)
            pcall(function() z:removeFromWorld() end)
            BridgeServer.touched[z] = nil
            log("removed lost body id=" .. tostring(pid) .. " of " .. tostring(owner) .. where)
            for who, rec in pairs(md.players) do
                if rec.bodyId == pid then
                    local b = BridgeServer.bodies[who]
                    local alive = false
                    pcall(function()
                        alive = b ~= nil and b ~= z and b:isExistInTheWorld() and not b:isDead() and b:getPersistentOutfitID() == pid
                    end)
                    if not alive then forget(who, rec, "lost body came back from population") end
                end
            end
        else
            log("lost body id=" .. tostring(pid) .. " of " .. tostring(owner) .. " not in zombie list at tick, left" .. where)
        end
    end
end

local function tickPlayer(who, rec)


    if rec.car ~= nil and not rec.testGuest and BridgeServer.online[who] == nil then
        rec.car = nil
        transmit()
        log("car seat of " .. tostring(who) .. " cleared: owner offline")
    end
    if rec.bodyId == nil then
        if rec.horse ~= nil then BridgeHorseServer.clear(who, rec, "no body record") end
        return
    end


    if rec.testGuest then
        currentBody(who, rec)
        return
    end
    local owner = BridgeServer.online[who]
    local body = currentBody(who, rec)
    if not BridgeHorseServer.disabled then
        BridgeHorseServer.tick(who, rec, owner, body)
    end
    local now = nowMs()
    local check = BridgeServer.diedCheck[who]
    if check ~= nil and now >= check then
        BridgeServer.diedCheck[who] = nil
        local dead = body == nil
        local seenDead = false
        pcall(function() seenDead = body ~= nil and body:isDead() end)
        if dead or seenDead then
            forget(who, rec, "died, confirmed")
            return
        end
    end
    if body == nil then

        if owner ~= nil then
            BridgeServer.missing[who] = BridgeServer.missing[who] or now
            if now - BridgeServer.missing[who] >= MISSING_MS then
                BridgeServer.missing[who] = nil
                forget(who, rec, "missing while owner online")
            end
        end
        return
    end
    BridgeServer.missing[who] = nil
    if BridgeServer.newSecond then
        pcall(function() rec.lastX, rec.lastY, rec.lastZ = body:getX(), body:getY(), body:getZ() end)
    end
    if owner == nil then

        BridgeServer.offline[who] = BridgeServer.offline[who] or now
        if now - BridgeServer.offline[who] >= OFFLINE_MS then
            BridgeServer.offline[who] = nil
            removeBody(who, rec)
            forget(who, rec, "owner offline")
        end
        return
    end
    BridgeServer.offline[who] = nil
    local ownerDead = false
    pcall(function() ownerDead = owner:isDead() end)
    if ownerDead then
        BridgeServer.deadFor[who] = BridgeServer.deadFor[who] or now
        if now - BridgeServer.deadFor[who] >= DEAD_MS then
            BridgeServer.deadFor[who], BridgeServer.undriven[who] = nil, nil
            removeBody(who, rec)
            forget(who, rec, "owner dead for 30 s")
            return
        end
        local driver = nil
        pcall(function() driver = body:getOwnerPlayer() end)
        if driver ~= owner then
            BridgeServer.undriven[who] = BridgeServer.undriven[who] or now
            if now - BridgeServer.undriven[who] >= UNDRIVEN_MS then
                BridgeServer.deadFor[who], BridgeServer.undriven[who] = nil, nil
                removeBody(who, rec)
                forget(who, rec, "owner dead, body driven by another client")
                return
            end
        else
            BridgeServer.undriven[who] = nil
        end
    else
        BridgeServer.deadFor[who], BridgeServer.undriven[who] = nil, nil
    end


    if rec.horse == nil then
        if BridgeData.modeOf(rec) == "follow" and BridgeServer.newSecond
            and dist(owner, body:getX(), body:getY()) > HOME_FAR * 2 then
            removeBody(who, rec)
            forget(who, rec, "owner far from following companion")
            return
        end
        if BridgeData.modeOf(rec) ~= "follow" and BridgeServer.newSecond then


            if dist(owner, body:getX(), body:getY()) > HOME_FAR then
                if rec.waitX == nil then rec.waitX, rec.waitY, rec.waitZ = body:getX(), body:getY(), body:getZ() end
                removeBody(who, rec)
                forget(who, rec, "owner far from waiting companion")
                return
            end
        end
        pcall(function()
            if body:getTarget() ~= owner then body:setTarget(owner) end
        end)
    end
end










local function restorePanic(who, p)
    local v = BridgeServer.panicSaved[who]
    if v == nil then return end
    BridgeServer.panicSaved[who] = nil
    if p == nil then return end
    pcall(function() p:getBodyDamage():setPanicIncreaseValue(v) end)
end

local function bodyNear(p, bodies)
    for b in pairs(bodies) do
        local near = false
        pcall(function()
            near = math.abs(b:getZ() - p:getZ()) < 0.8 and dist(p, b:getX(), b:getY()) < PANIC_BODY_RADIUS
        end)
        if near then return true end
    end
    return false
end

local othersMemo = { tick = nil, p = nil, bodies = nil, value = false }

local function othersNear(p, bodies)
    local tick = BridgeServer.tick
    if othersMemo.tick == tick and othersMemo.p == p and othersMemo.bodies == bodies then
        return othersMemo.value
    end
    local found = false
    pcall(function()
        local px, py, pz = p:getX(), p:getY(), p:getZ()
        local list = nil
        if BridgeZScan ~= nil then
            list = BridgeZScan.near(px, py, PANIC_RADIUS, { tag = "server.othersNear" })
        end
        if list == nil then list = getCell():getZombieList() end
        for i = 0, list:size() - 1 do
            local z = list:get(i)

            if z ~= nil and not bodies[z] and z:isAlive() and math.abs(z:getZ() - pz) < 0.8
                and not BridgeData.harmless(z) then
                local dx, dy = z:getX() - px, z:getY() - py
                if dx * dx + dy * dy < PANIC_RADIUS * PANIC_RADIUS then found = true return end
            end
        end
    end)
    othersMemo.tick, othersMemo.p, othersMemo.bodies, othersMemo.value = tick, p, bodies, found
    return found
end










function BridgeServer.suppressPanic(who, p, body)
    if p == nil or body == nil then return end
    local bodies = {}
    for _, b in pairs(BridgeServer.bodies) do bodies[b] = true end
    bodies[body] = true
    local near = bodyNear(p, { [body] = true })
    local others = othersNear(p, bodies)
    local keep = (not near) or others
    BridgeServer.panicKeep[who] = keep
    local level = "?"
    pcall(function() level = string.format("%.1f", p:getStats():get(CharacterStat.PANIC)) end)
    if keep then

        local why = others and "others" or "far"
        if not near then pcall(function() why = why .. string.format(" d=%.1f", dist(p, body:getX(), body:getY())) end) end
        log("panic at spawn for " .. tostring(who) .. ": kept as in game (" .. why .. "), level=" .. level)
    else
        pcall(function()
            local bd = p:getBodyDamage()
            if BridgeServer.panicSaved[who] == nil then
                BridgeServer.panicSaved[who] = bd:getPanicIncreaseValue()
                bd:setPanicIncreaseValue(0)
            end
        end)
        log("panic at spawn for " .. tostring(who) .. ": increase off, level=" .. level)
    end

    local now = nil
    pcall(function() now = getTimestampMs() end)
    if now ~= nil and BridgeServer.verbose then BridgeServer.panicWatch[who] = { untilMs = now + 5000, nextMs = now + 500 } end





    for other, op in pairs(BridgeServer.online) do
        if other ~= who and op ~= nil and op ~= p then
            local okN, errN = pcall(function()
                if not bodyNear(op, { [body] = true }) then return end
                local othersN = othersNear(op, bodies)
                BridgeServer.panicKeep[other] = othersN
                local levelN = "?"
                pcall(function() levelN = string.format("%.1f", op:getStats():get(CharacterStat.PANIC)) end)
                if othersN then
                    log("panic at spawn for " .. tostring(who) .. ": neighbour " .. tostring(other) .. " kept as in game (others), level=" .. levelN)
                    return
                end
                local bd = op:getBodyDamage()
                if BridgeServer.panicSaved[other] == nil then
                    BridgeServer.panicSaved[other] = bd:getPanicIncreaseValue()
                    bd:setPanicIncreaseValue(0)
                end
                log("panic at spawn for " .. tostring(who) .. ": neighbour " .. tostring(other) .. " increase off, level=" .. levelN)
                if now ~= nil and BridgeServer.verbose then BridgeServer.panicWatch[other] = { untilMs = now + 5000, nextMs = now + 500 } end
            end)
            if not okN then warn("panic at spawn: neighbour " .. tostring(other) .. " failed: " .. tostring(errN)) end
        end
    end
end

local function watchPanic(who, p)
    local w = BridgeServer.panicWatch[who]
    if w == nil then return end
    if not BridgeServer.verbose then BridgeServer.panicWatch[who] = nil return end
    local now = nil
    pcall(function() now = getTimestampMs() end)
    if now == nil or now > w.untilMs then BridgeServer.panicWatch[who] = nil return end
    if now < w.nextMs then return end
    w.nextMs = now + 500
    local level, inc = "?", "?"
    pcall(function() level = string.format("%.1f", p:getStats():get(CharacterStat.PANIC)) end)
    pcall(function() inc = tostring(p:getBodyDamage():getPanicIncreaseValue()) end)
    log("panic watch " .. tostring(who) .. ": level=" .. level .. " increase=" .. inc .. " keep=" .. tostring(BridgeServer.panicKeep[who]))
end

local function tickPanic(who, p, bodies)
    pcall(watchPanic, who, p)
    if BridgeServer.panicKeep[who] == nil or BridgeServer.tick % PANIC_EVERY == 0 then
        BridgeServer.panicKeep[who] = (not bodyNear(p, bodies)) or othersNear(p, bodies)
    end
    if BridgeServer.panicKeep[who] then restorePanic(who, p) return end


    pcall(function()
        local bd = p:getBodyDamage()
        if BridgeServer.panicSaved[who] == nil then
            BridgeServer.panicSaved[who] = bd:getPanicIncreaseValue()
            bd:setPanicIncreaseValue(0)
        end
    end)
end










local ANIMAL_NEAR = 12
BridgeServer.animalFlag = {}
BridgeServer.animalScan = false

local function animalFlagOff()
    for b in pairs(BridgeServer.animalFlag) do
        pcall(function() b:setReanimatedForGrappleOnly(false) end)
    end
    BridgeServer.animalFlag = {}
end
BridgeServer.animalFlagOff = animalFlagOff

local function animalFlagOn()
    if not BridgeServer.animalScan then return end
    animalFlagOff()
    local online = 0
    pcall(function() online = getOnlinePlayers():size() end)
    if online == 0 then return end
    local animals = {}
    if BridgeAnimalScan ~= nil and type(BridgeAnimalScan.each) == "function" then
        pcall(function()
            BridgeAnimalScan.each(function(e)
                local a = e.a
                if a ~= nil then
                    local dead = false
                    pcall(function() dead = a:isDead() == true end)
                    if not dead then animals[#animals + 1] = { x = e.x, y = e.y, z = a:getZ() } end
                end
            end, { tag = "server" })
        end)
    end
    if #animals == 0 then return end
    for who, rec in pairs(world().players) do
        local b = BridgeServer.bodies[who]
        local ok, bx, by, bz = false, 0, 0, 0
        pcall(function()
            ok = b ~= nil and rec.bodyId ~= nil and not b:isDead() and b:getCurrentSquare() ~= nil
                and b:getPersistentOutfitID() == rec.bodyId and not b:isReanimatedForGrappleOnly()
            if ok then bx, by, bz = b:getX(), b:getY(), b:getZ() end
        end)
        if ok then
            for _, a in ipairs(animals) do
                local dx, dy = a.x - bx, a.y - by
                if math.abs(a.z - bz) <= 1 and dx * dx + dy * dy <= ANIMAL_NEAR * ANIMAL_NEAR then
                    local set = pcall(function() b:setReanimatedForGrappleOnly(true) end)
                    if set then BridgeServer.animalFlag[b] = true end
                    break
                end
            end
        end
    end
end
BridgeServer.animalFlagOn = animalFlagOn









local GUEST = "test.guest"
BridgeServer.GUEST = GUEST
local function guestWanted()
    local want = nil
    pcall(function()
        local r = getModStorage():reader("bridge/test_guest.txt")
        if r == nil then return end
        for _ = 1, 5 do
            local line = r:readLine()
            if line == nil then break end

            if string.byte(line, 1) == 65279 then line = string.sub(line, 2) end
            line = string.gsub(line, "^\239\187\191", "")
            line = string.gsub(line, "^%s+", "")
            line = string.gsub(line, "%s+$", "")
            if line ~= "" then
                want = line
                break
            end
        end
        r:close()
    end)
    return want
end

local GUEST_SPOTS = { { 2, 0 }, { 0, 2 }, { -2, 0 }, { 0, -2 }, { 2, 1 }, { 1, 2 }, { -1, 2 }, { -2, 1 },
    { 2, -1 }, { 1, -2 }, { -1, -2 }, { -2, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

local function guestSpot(x, y, z)
    local cell = getCell()
    local own = cell:getGridSquare(x, y, z)
    if own == nil then return x, y end
    local room = own:getRoom()
    for _, d in ipairs(GUEST_SPOTS) do
        local sq = cell:getGridSquare(x + d[1], y + d[2], z)
        if sq ~= nil and sq:getRoom() == room and sq:isFree(false) then return x + d[1], y + d[2] end
    end
    return x, y
end
BridgeServer.guestSpot = guestSpot
local function guestTick()
    if BridgeBuild == nil or BridgeBuild.test ~= true then return end
    local want = guestWanted()
    local md = world()
    local rec = md.players[GUEST]
    if rec ~= nil and not rec.testGuest then
        if not BridgeServer.guestClash then
            BridgeServer.guestClash = true
            log("test guest: record " .. GUEST .. " is not a guest, left alone")
        end
        return
    end
    local function off(why)
        if rec == nil then return end
        if rec.bodyId ~= nil then removeBody(GUEST, rec) end
        forget(GUEST, rec, why)
        md.players[GUEST] = nil
        transmit()
        log("test guest removed")
    end
    if want == nil then return off("test guest off") end

    if rec ~= nil and rec.guestOf ~= want then off("test guest moves to " .. tostring(want)) rec = nil end
    if rec ~= nil and rec.bodyId ~= nil and currentBody(GUEST, rec) ~= nil then return end
    local p = BridgeServer.online[want]
    if p == nil then
        if BridgeServer.guestAbsent ~= want then
            BridgeServer.guestAbsent = want
            log("test guest: player " .. tostring(want) .. " is not online")
        end
        return
    end
    BridgeServer.guestAbsent = nil
    local x, y, z = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())

    local gx, gy = x + 2, y
    pcall(function() gx, gy = guestSpot(x, y, z) end)
    local body, why = createBody(gx, gy, z)
    if body == nil then body, why = createBody(x, y, z) end
    if body == nil then
        log("test guest failed: " .. tostring(why))
        return
    end
    rec = record(GUEST)
    rec.testGuest = true
    rec.guestOf = want
    companionFlags(body)
    applyCarry(body, rec)
    rec.bodyId = body:getPersistentOutfitID()
    issue(rec.bodyId, GUEST)
    BridgeServer.touched[body] = rec.bodyId
    rec.onlineId = nil
    pcall(function() rec.onlineId = body:getOnlineID() end)
    rec.want = true
    BridgeServer.bodies[GUEST] = body

    for w in pairs(BridgeServer.online) do BridgeServer.panicKeep[w] = nil end
    transmit()
    log("test guest body id=" .. tostring(rec.bodyId) .. " near " .. tostring(want) .. " at " .. tostring(x) .. " " .. tostring(y) .. " " .. tostring(z)
        .. ", guest at " .. tostring(gx) .. " " .. tostring(gy))
end
BridgeServer.guestTick = guestTick

function BridgeServer.sweepStaleBodies(reason)
    local md = world()
    if md == nil or md.players == nil then return 0 end
    local prev, spots = BridgeData.prevIndex(md.players, BridgeData.prevNow())
    local removed, reclaimed, kept = 0, 0, 0
    local batch = {}
    local changed = false
    local toRemove = {}
    local issued = nil
    pcall(function() issued = issuedMap() end)
    local list = nil
    pcall(function() list = getCell():getZombieList() end)
    if list == nil then return 0 end
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z ~= nil then
            local pid = nil
            pcall(function() pid = z:getPersistentOutfitID() end)
            if pid ~= nil then
                local hasMark = BridgeServer.hasMark(pid) == true
                local marked = hasMark and issued ~= nil and issued[pid] ~= nil
                local candidate = marked or (prev[pid] ~= nil and staleNearSpot(spots, z, 10))
                if not candidate then
                    local mdFlag = false
                    local varBody = false
                    pcall(function()
                        local m = z:getModData()
                        mdFlag = m ~= nil and m.notAloneBody == true
                    end)
                    if not mdFlag then
                        pcall(function() varBody = z:getVariableBoolean("NotAloneBody") == true end)
                    end
                    local varSurvivor = false
                    if not mdFlag and not varBody then
                        pcall(function() varSurvivor = z:getVariableBoolean("SurvivorNPC") == true end)
                    end
                    candidate = mdFlag or varBody or varSurvivor
                end
                if not candidate and hasMark then
                    kept = kept + 1
                end
                if candidate then
                    local dead, foreign, dragged, reanim = false, false, false, false
                    pcall(function() dead = z:isDead() == true end)
                    pcall(function() foreign = BridgeData.foreign(z) == true end)
                    pcall(function() dragged = BridgeData.dragged(z) == true end)
                    pcall(function() reanim = z:isReanimatedPlayer() == true end)
                    if not dead and not foreign and not dragged and not reanim then
                        local who, rec = BridgeData.ownerOf(md, pid)
                        if rec == nil then
                            local lwho, lrec = staleLastRecord(md, pid)
                            if lrec ~= nil then
                                lrec.bodyId = pid
                                lrec.onlineId = nil
                                pcall(function() lrec.onlineId = z:getOnlineID() end)
                                companionFlags(z)
                                applyCarry(z, lrec)
                                BridgeServer.touched[z] = pid
                                BridgeServer.bodies[lwho] = z
                                issue(pid, lwho)
                                changed = true
                                reclaimed = reclaimed + 1
                            else
                                tripwire("sweepStale", z, reason, "BridgeServer.sweepStaleBodies")
                                toRemove[#toRemove + 1] = z
                            end
                        end
                    end
                end
            end
        end
    end
    for _, z in ipairs(toRemove) do
        if staleRemoveBody(z, batch) ~= nil then
            removed = removed + 1
        end
    end
    if #batch > 0 then sendServerCommand("Bridge", "stale", { items = batch }) end
    if changed then transmit() end
    if removed > 0 or reclaimed > 0 then
        log(string.format("stale sweep %s: removed=%d reclaimed=%d", tostring(reason), removed, reclaimed))
    end
    if kept > 0 then
        local now = nowMs()
        if BridgeServer.keptAt == nil or now - BridgeServer.keptAt >= 60000 then
            BridgeServer.keptAt = now
            log(string.format("stale sweep %s: kept %d marked body(ies) with no issued record", tostring(reason), kept))
        end
    end
    return removed + reclaimed
end

function BridgeServer.restartPass()
    local md = world()
    local prev, spots = BridgeData.prevIndex(md.players, BridgeData.prevNow())
    local seenBefore = BridgeServer.restartSeen or {}
    local seenNow = {}
    local now = nowMs()
    local active = {}
    for _, s in ipairs(spots) do
        local e = s.e
        if e.s == true then
            local loaded = false
            if e.x ~= nil and e.y ~= nil then
                pcall(function() loaded = getCell():getGridSquare(math.floor(e.x), math.floor(e.y), math.floor(e.z or 0)) ~= nil end)
            end
            if loaded then active[#active + 1] = s end
        end
    end
    local best, bestD = {}, {}
    if #active > 0 then
        pcall(function()
            local list = getCell():getZombieList()
            if list == nil then return end
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= nil then
                    local zx, zy, zz = nil, nil, nil
                    pcall(function() zx, zy, zz = z:getX(), z:getY(), z:getZ() end)
                    if zx ~= nil then
                        for k, s in ipairs(active) do
                            local e = s.e
                            if math.abs(zz - (e.z or 0)) < 1.0 then
                                local dx, dy = zx - e.x, zy - e.y
                                local d = math.sqrt(dx * dx + dy * dy)
                                if d <= 1.5 and (bestD[k] == nil or d < bestD[k]) then
                                    best[k], bestD[k] = z, d
                                end
                            end
                        end
                    end
                end
            end
        end)
    end
    local done = 0
    local batch = {}
    local changed = false
    local used = {}
    for k, s in ipairs(active) do
        local rec, e = s.rec, s.e
        local found = best[k]
        if found ~= nil and used[found] then found = nil end
        if found ~= nil then
            local pid, dead, foreign, dragged, reanim = nil, false, false, false, false
            pcall(function() pid = found:getPersistentOutfitID() end)
            pcall(function() dead = found:isDead() == true end)
            pcall(function() foreign = BridgeData.foreign(found) == true end)
            pcall(function() dragged = BridgeData.dragged(found) == true end)
            pcall(function() reanim = found:isReanimatedPlayer() == true end)
            if pid ~= nil and not dead and not foreign and not dragged and not reanim then
                local who, own = BridgeData.ownerOf(md, pid)
                if own ~= nil then
                    e.s = nil
                elseif rec.bodyId == nil and rec.lastBodyId == pid then
                    rec.bodyId = pid
                    rec.onlineId = nil
                    pcall(function() rec.onlineId = found:getOnlineID() end)
                    companionFlags(found)
                    applyCarry(found, rec)
                    BridgeServer.touched[found] = pid
                    BridgeServer.bodies[s.who] = found
                    issue(pid, s.who)
                    changed = true
                    done = done + 1
                    used[found] = true
                    e.s = nil
                    log("restart pass: reclaimed body id=" .. tostring(pid) .. " for " .. tostring(s.who))
                else
                    tripwire("restartPass", found, "restart", "BridgeServer.restartPass")
                    local did = staleRemoveBody(found, batch)
                    if did ~= nil then done = done + 1 end
                    used[found] = true
                    e.s = nil
                    log("restart pass: removed body id=" .. tostring(did))
                end
            end
        end
        if e.s == true then
            local seen = seenBefore[e] or now
            if now - seen >= 5000 then
                e.s = nil
                log("restart note id=" .. tostring(e.pid) .. " expired without a body")
            else
                seenNow[e] = seen
            end
        end
    end
    if #batch > 0 then sendServerCommand("Bridge", "stale", { items = batch }) end
    if changed then transmit() end
    BridgeServer.restartSeen = seenNow
    return done
end

local function onTick()

    pcall(animalFlagOff)
    BridgeServer.tick = BridgeServer.tick + 1
    if BridgeServer.tick % 600 == 0 and not BridgeHorseServer.installed and not BridgeHorseServer.disabled then
        pcall(BridgeHorseServer.install)
    end

    if BridgeServer.tick % 15 == 0 and BridgeVoice ~= nil then
        for _, b in pairs(BridgeServer.bodies) do
            pcall(BridgeVoice.ensure, b)
        end
    end

    local sec = math.floor(nowMs() / 1000)
    BridgeServer.newSecond = sec ~= BridgeServer.lastSecond
    BridgeServer.lastSecond = sec


    if #BridgeServer.lost > 0 then
        local ok, err = pcall(removeLost)
        if not ok then warn("remove lost failed: " .. tostring(err)) end
    end

    if BridgeServer.newSecond and sec % 10 == 0 then
        local on = false
        pcall(function()
            local reader = getModStorage():reader("bridge/verbose.txt")
            if reader ~= nil then
                on = true
                reader:close()
            end
        end)
        if on ~= BridgeServer.verbose then
            BridgeServer.verbose = on
            log("verbose log " .. (on and "on" or "off"))
        end
        local failOn = true
        pcall(function()
            local reader = getModStorage():reader("bridge/failures-off.txt")
            if reader ~= nil then
                failOn = false
                reader:close()
            end
        end)
        BridgeServer.logFailures = failOn
    end

    if BridgeServer.newSecond and sec % 10 == 0 and tripModOn() then
        for _, b in pairs(BridgeServer.bodies) do
            pcall(function() b:getModData().tzCooldown = TRIP_IGNORE end)
        end
    end


    local count = nil
    pcall(function() count = getOnlinePlayers():size() end)
    if BridgeServer.tick % 10 == 0 or (count ~= nil and count ~= BridgeServer.onlineCount) then
        if count ~= nil and BridgeServer.onlineCount ~= nil and count ~= BridgeServer.onlineCount then
            log("players online " .. tostring(BridgeServer.onlineCount) .. " -> " .. tostring(count) .. ", list refreshed at once")
        end
        BridgeServer.onlineCount = count
        refreshOnline()
    end

    if BridgeServer.tick > 200 and BridgeServer.newSecond and sec % 5 == 0 then
        for who, carry in pairs(BridgeServer.corpseCarry) do
            if BridgeServer.online[who] == nil and carry ~= nil then
                BridgeServer.corpseCarry[who] = nil
                if carry.item ~= nil then
                    pcall(function()
                        local sq = getCell():getGridSquare(carry.x, carry.y, carry.z)
                        if sq ~= nil then sq:tryAddCorpseToWorld(carry.item, 0.5, 0.5) end
                    end)
                end
                log("corpseDrop: returned an orphaned body for offline " .. tostring(who))
            end
        end
    end
    if BridgeServer.newSecond and sec % 10 == 0 then
        for _, b in pairs(BridgeServer.bodies) do
            pcall(function() b:getModData().RandomZedsExcluded = true end)
        end
        if BridgeCompat ~= nil then pcall(BridgeCompat.install) end
    end

    if BridgeServer.newSecond and sec % 10 == 0 then
        local okG, errG = pcall(guestTick)
        if not okG then warn("test guest failed: " .. tostring(errG)) end
    end
    local md = world()
    local bodies = {}
    for who, rec in pairs(md.players) do
        local ok, err = pcall(tickPlayer, who, rec)
        if not ok and BridgeServer.tick % 600 == 0 then warn("tick " .. tostring(who) .. " failed: " .. tostring(err)) end
        local b = BridgeServer.bodies[who]
        if b ~= nil and rec.bodyId ~= nil then bodies[b] = true end
    end
    for who, p in pairs(BridgeServer.online) do
        local ok, err = pcall(tickPanic, who, p, bodies)
        if not ok and BridgeServer.tick % 600 == 0 then warn("panic " .. tostring(who) .. " failed: " .. tostring(err)) end
    end

    if BridgeServer.tick % 60 == 30 then
        pcall(BridgeServer.sweepStaleBodies, "tick")
    end
    if BridgeServer.tick % 30 == 15 then
        pcall(BridgeServer.restartPass)
    end
    if BridgeServer.animalHolds ~= nil then
        local now = getTimestampMs()
        for animal, hold in pairs(BridgeServer.animalHolds) do
            if hold["until"] ~= nil and now > hold["until"] then
                BridgeServer.animalHolds[animal] = nil
                pcall(function()
                    local b = animal:getBehavior()
                    if b ~= nil then b:setBlockMovement(false) end
                end)
                if hold.action == "pet" then
                    pcall(function()
                        if animal:getVariableString("idleAction") == "petting" then
                            animal:clearVariable("idleAction")
                        end
                    end)
                end
            end
        end
    end
end

local function onInit()
    local md = world()
    BridgeServer.issued = nil

    local guests = {}
    for who, rec in pairs(md.players) do
        if rec.testGuest then guests[#guests + 1] = who end
    end
    for _, who in ipairs(guests) do md.players[who] = nil end
    local n = 0



    for who, rec in pairs(md.players) do
        n = n + 1
        if rec.horse ~= nil then rec.horse = nil end
        if rec.bodyId ~= nil then
            BridgeData.notePrevBody(rec, rec.bodyId, rec.lastX, rec.lastY, rec.lastZ, true)
            rec.lastBodyId = rec.bodyId
        end
        rec.bodyId = nil
        rec.onlineId = nil
        rec.oldBodyId = nil

        rec.car = nil


        rec.oldIds = nil
    end
    local migrated, salvaged, preset, failed = 0, 0, 0, 0
    if BridgeGunRules ~= nil and type(BridgeGunRules.efzMigrateRecord) == "function" then
        for who, rec in pairs(md.players) do
            local ok, changed, stats = pcall(BridgeGunRules.efzMigrateRecord, rec)
            if not ok then
                failed = failed + 1
            else
                if type(changed) == "number" then migrated = migrated + changed end
                if type(stats) == "table" then
                    salvaged = salvaged + (stats.salvaged or 0)
                    preset = preset + (stats.preset or 0)
                    failed = failed + (stats.failed or 0)
                end
            end
        end
    end
    if migrated > 0 or failed > 0 then
        log(string.format("EFZ gun migration: migrated=%d salvaged=%d preset=%d failed=%d",
            migrated, salvaged, preset, failed))
    end
    transmit()
    local ids = 0
    pcall(function() ids = #issuedStore().ids end)
    log("store ready, players=" .. tostring(n) .. ", issued body ids=" .. tostring(ids))

    local okJ, errJ = pcall(journalStart, md)
    if not okJ then warn("journal start failed: " .. tostring(errJ)) end
end


BridgeServer.helpers = BridgeServer.helpers or {}
BridgeServer.GENDER_SWAP_COOLDOWN = GENDER_SWAP_COOLDOWN
BridgeServer.MOOD_GAP_MS = MOOD_GAP_MS
BridgeServer.WAKE_GAP_MS = WAKE_GAP_MS
BridgeServer.LOOK_NEAR = LOOK_NEAR
BridgeServer.FETCH_MARGIN = FETCH_MARGIN
BridgeServer.claimAt = claimAt
BridgeServer.actorReach = actorReach
BridgeServer.addHerRecord = addHerRecord
BridgeServer.animalById = function(id)
    if BridgeAnimalScan == nil or type(BridgeAnimalScan.byOnlineId) ~= "function" then return nil end
    return BridgeAnimalScan.byOnlineId(id, { tag = "server" })
end
BridgeServer.animalFlagOff = animalFlagOff
BridgeServer.animalFlagOn = animalFlagOn
BridgeServer.animalReach = animalReach
BridgeServer.applyCarry = applyCarry
BridgeServer.applyGunHit = applyGunHit
BridgeServer.bodyNear = bodyNear
BridgeServer.clearDeadWorksRecord = clearDeadWorksRecord
BridgeServer.clearReload = clearReload
BridgeServer.collectHomeItems = collectHomeItems
BridgeServer.companionAt = companionAt
BridgeServer.companionAtRelaxed = companionAtRelaxed
BridgeServer.companionFlags = companionFlags
BridgeServer.companionOutfit = companionOutfit
BridgeServer.createBody = createBody
BridgeServer.currentBody = currentBody
BridgeServer.dist = dist
BridgeServer.fieldsKey = fieldsKey
BridgeServer.findBody = findBody
BridgeServer.findHomeItem = findHomeItem
BridgeServer.flatKids = flatKids
BridgeServer.flatten = flatten
BridgeServer.forget = forget
BridgeServer.guestSpot = guestSpot
BridgeServer.guestTick = guestTick
BridgeServer.guestWanted = guestWanted
BridgeServer.gunDescFor = gunDescFor
BridgeServer.gunExtraCandidates = gunExtraCandidates
BridgeServer.gunItemFor = gunItemFor
BridgeServer.gunPeaceful = gunPeaceful
BridgeServer.gunTarget = gunTarget
BridgeServer.homeFloors = homeFloors
BridgeServer.homeRectOf = homeRectOf
BridgeServer.horseCommands = horseCommands
BridgeServer.horseMounts = horseMounts
BridgeServer.inCarWith = inCarWith
BridgeServer.issue = issue
BridgeServer.issuedMap = issuedMap
BridgeServer.issuedStore = issuedStore
BridgeServer.jesc = jesc
BridgeServer.journalFile = journalFile
BridgeServer.journalNote = journalNote
BridgeServer.journalRead = journalRead
BridgeServer.journalReconcile = journalReconcile
BridgeServer.journalStart = journalStart
BridgeServer.journalStore = journalStore
BridgeServer.journalWrite = journalWrite
BridgeServer.junesc = junesc
BridgeServer.kidsKey = kidsKey
BridgeServer.log = log
BridgeServer.logf = logf
BridgeServer.logFail = logFail
BridgeServer.logFailOnce = logFailOnce
BridgeServer.markHuman = markHuman
BridgeServer.matchRecord = matchRecord
BridgeServer.nestedKids = nestedKids
BridgeServer.nowMs = nowMs
BridgeServer.onClientCommand = onClientCommand
BridgeServer.onInit = onInit
BridgeServer.onTick = onTick
BridgeServer.onZombieCreate = onZombieCreate
BridgeServer.othersNear = othersNear
BridgeServer.outfitIdTaken = outfitIdTaken
BridgeServer.record = record
BridgeServer.refreshOnline = refreshOnline
BridgeServer.releaseBody = releaseBody
BridgeServer.reloadLevel = reloadLevel
BridgeServer.reloadStale = reloadStale
BridgeServer.reloadTotalMs = reloadTotalMs
BridgeServer.removeBody = removeBody
BridgeServer.removeLost = removeLost
BridgeServer.removeSubtree = removeSubtree
BridgeServer.restorePanic = restorePanic
BridgeServer.safeFalse = safeFalse
BridgeServer.serverCorpseOn = serverCorpseOn
BridgeServer.serverHome = serverHome
BridgeServer.snapMd = snapMd
BridgeServer.splitHomePacket = splitHomePacket
BridgeServer.staleLastRecord = staleLastRecord
BridgeServer.staleNearSpot = staleNearSpot
BridgeServer.staleRemoveBody = staleRemoveBody
BridgeServer.stillBody = stillBody
BridgeServer.subtree = subtree
BridgeServer.syncGunState = syncGunState
BridgeServer.tickPanic = tickPanic
BridgeServer.tickPlayer = tickPlayer
BridgeServer.transmit = transmit
BridgeServer.tripModOn = tripModOn
BridgeServer.unmarkHuman = unmarkHuman
BridgeServer.warn = warn
BridgeServer.watchPanic = watchPanic
BridgeServer.world = world

Events.OnClientCommand.Add(onClientCommand)
Events.OnInitGlobalModData.Add(onInit)
Events.OnTick.Add(onTick)
Events.OnTickEvenPaused.Add(function()
    if not BridgeServer.animalScan then return end
    local ok, err = pcall(animalFlagOn)
    if not ok then warn("animals flag failed: " .. tostring(err)) end
end)
Events.OnZombieCreate.Add(onZombieCreate)

if BridgeZScan ~= nil then
    BridgeZScan.tickOf = function() return BridgeServer.tick end
    BridgeZScan.isCompanionOf = function(z) return BridgeServer.isCompanionBody(z) == true end
    BridgeZScan.isRemoteOf = function() return false end
    BridgeZScan.cellOf = function() return getCell() end
end

log("loaded v" .. tostring(BridgeServer.version))

