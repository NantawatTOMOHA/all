ProjectALife = ProjectALife or {}

local WarnFix = {
    settings = {
        graceMs = 4000,
        aimHoldMs = 1000,
        aimGapMs = 1000,
        backOffTiles = 3,
        closeInTiles = 2,
        recheckMs = 1000,
        complyCeilingMs = 20000,
        warnMemoryMs = 30000,
        provokeMs = 60000,
        keepMs = 3600000,
        aimRange = 16,
        aimSlackDegrees = 10,
        limit = 512,
    },
    provokeKinds = { aim = true, shot = true, hit = true, kill = true, witness = true },
    warns = {},
    aims = {},
    strikes = {},
    provoked = {},
    logged = {},
    sizes = { warns = 0, aims = 0, strikes = 0, provoked = 0, logged = 0 },
    metrics = { warned = 0, aimHeld = 0, aimWaited = 0, complied = 0, fired = 0, strikes = 0,
        provokedStrikes = 0, defences = 0, witnessDefence = 0 },
}
ProjectALife.WarnFix = WarnFix

function WarnFix.reset()
    WarnFix.warns, WarnFix.aims, WarnFix.strikes, WarnFix.provoked, WarnFix.logged = {}, {}, {}, {}, {}
    WarnFix.sizes = { warns = 0, aims = 0, strikes = 0, provoked = 0, logged = 0 }
    WarnFix.metrics = { warned = 0, aimHeld = 0, aimWaited = 0, complied = 0, fired = 0, strikes = 0,
        provokedStrikes = 0, defences = 0, witnessDefence = 0 }
end

function WarnFix.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function WarnFix.on(row)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(row) == true
end

function WarnFix.graceOn() return WarnFix.on("warnfix_grace") end

function WarnFix.defenceOn() return WarnFix.on("warnfix_selfdefence") end

function WarnFix.put(store, id, value)
    local map = WarnFix[store]
    if map[id] == nil then
        if WarnFix.sizes[store] >= WarnFix.settings.limit then
            map = {}
            WarnFix[store] = map
            WarnFix.sizes[store] = 0
        end
        WarnFix.sizes[store] = WarnFix.sizes[store] + 1
    end
    map[id] = value
    return value
end

function WarnFix.keyOf(player)
    if player == nil then return nil end
    if type(player) == "string" then return player end
    local act = ProjectALife.HostileAct
    if act ~= nil and type(act.keyOf) == "function" then return act.keyOf(player) end
    local reputation = ProjectALife.Reputation
    if reputation ~= nil and type(reputation.playerKey) == "function" then
        local key = reputation.playerKey(player)
        if key ~= nil then return tostring(key) end
    end
    return nil
end

function WarnFix.crewOf(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory ~= nil and memory.groupId ~= nil then return "g:" .. tostring(memory.groupId) end
    if memory ~= nil and memory.outpostId ~= nil then return "o:" .. tostring(memory.outpostId) end
    return "u:" .. tostring(type(record) == "table" and record.uid or "?")
end

function WarnFix.xy(body)
    if body == nil or type(body.getX) ~= "function" or type(body.getY) ~= "function" then return nil end
    return body:getX(), body:getY()
end

function WarnFix.isPlayer(body)
    if body == nil or type(body) == "string" or type(body) == "table" and type(body.uid) == "string" then return false end
    if type(instanceof) == "function" then return instanceof(body, "IsoPlayer") == true end
    return type(body.getUsername) == "function"
end

function WarnFix.warnFor(record, key, now)
    if type(record) ~= "table" or key == nil then return nil end
    local entry = WarnFix.warns[WarnFix.crewOf(record) .. "|" .. key]
    if entry == nil or now < entry.atMs or now - entry.atMs > WarnFix.settings.warnMemoryMs then return nil end
    return entry
end

function WarnFix.noteWarning(record, player, now)
    if not WarnFix.graceOn() or type(record) ~= "table" then return nil end
    now = tonumber(now) or WarnFix.now()
    local key = WarnFix.keyOf(player)
    if key == nil then return nil end
    local live = WarnFix.warnFor(record, key, now)
    if live ~= nil then return live end
    local px, py = WarnFix.xy(player)
    WarnFix.metrics.warned = WarnFix.metrics.warned + 1
    return WarnFix.put("warns", WarnFix.crewOf(record) .. "|" .. key, { atMs = now, px = px, py = py })
end

function WarnFix.tellLead(leadMs)
    local lead = tonumber(leadMs) or 0
    if not WarnFix.graceOn() then return lead end
    return math.max(lead, WarnFix.settings.graceMs)
end

function WarnFix.aimSample(record, key, aiming, now)
    local id = tostring(record.uid) .. "|" .. key
    local entry = WarnFix.aims[id]
    if aiming ~= true then
        if entry ~= nil then entry.sinceMs = nil end
        return nil
    end
    if entry == nil then entry = WarnFix.put("aims", id, {}) end
    if entry.sinceMs == nil or entry.seenMs == nil or now < entry.seenMs or now - entry.seenMs > WarnFix.settings.aimGapMs then
        entry.sinceMs = now
    end
    entry.seenMs = now
    return entry.sinceMs
end

function WarnFix.aimHeld(record, key, warn, aiming, now)
    local since = WarnFix.aimSample(record, key, aiming, now)
    if since == nil then return false end
    return now - math.max(since, warn.atMs) >= WarnFix.settings.aimHoldMs
end

function WarnFix.aimingAt(player, shell, now)
    local watch = ProjectALife.ThreatWatch
    if watch == nil or type(watch.aimedAt) ~= "function" or type(watch.weaponOf) ~= "function" then return false end
    local weapon, ranged = watch.weaponOf(player)
    if weapon == nil or ranged ~= true then return false end
    if type(watch.aiming) == "function" then
        local speech = ProjectALife.Speech
        local hand = nil
        if speech ~= nil and type(speech.playerKey) == "function" and type(watch.hands) == "table" then
            hand = watch.hands[speech.playerKey(player)]
        end
        if watch.aiming(player, hand, now) ~= true then return false end
    end
    local s = WarnFix.settings
    return watch.aimedAt(player, shell, s.aimRange, s.aimSlackDegrees, 0) == true
end

function WarnFix.complied(player, shell, warn, aiming)
    local s = WarnFix.settings
    local px, py = WarnFix.xy(player)
    local sx, sy = WarnFix.xy(shell)
    if px == nil or sx == nil then return aiming ~= true end
    local nowGap = math.sqrt((px - sx) ^ 2 + (py - sy) ^ 2)
    local thenGap = nowGap
    if warn.px ~= nil then thenGap = math.sqrt((warn.px - sx) ^ 2 + (warn.py - sy) ^ 2) end
    if nowGap - thenGap >= s.backOffTiles then return true end
    if aiming == true then return false end
    return thenGap - nowGap < s.closeInTiles
end

function WarnFix.aimGate(record, shell, player, now)
    if not WarnFix.graceOn() then return true end
    now = tonumber(now) or WarnFix.now()
    local key = WarnFix.keyOf(player)
    if key == nil or type(record) ~= "table" or record.uid == nil then return true end
    local warn = WarnFix.warnFor(record, key, now)
    if warn == nil then
        warn = WarnFix.noteWarning(record, player, now)
        WarnFix.aimSample(record, key, true, now)
        WarnFix.metrics.aimWaited = WarnFix.metrics.aimWaited + 1
        return warn == nil
    end
    if WarnFix.aimHeld(record, key, warn, true, now) then
        WarnFix.metrics.aimHeld = WarnFix.metrics.aimHeld + 1
        return true
    end
    WarnFix.metrics.aimWaited = WarnFix.metrics.aimWaited + 1
    return false
end

function WarnFix.tellHold(actor, shell, player, entry, now)
    if not WarnFix.graceOn() or type(actor) ~= "table" or actor.uid == nil or type(entry) ~= "table" then return nil end
    if entry.kind ~= "shout" then return nil end
    now = tonumber(now) or WarnFix.now()
    local key = WarnFix.keyOf(player)
    local warn = key ~= nil and WarnFix.warnFor(actor, key, now) or nil
    if warn == nil then return nil end
    local aiming = WarnFix.aimingAt(player, shell, now)
    if WarnFix.aimHeld(actor, key, warn, aiming, now) then
        WarnFix.metrics.fired = WarnFix.metrics.fired + 1
        WarnFix.put("provoked", tostring(actor.uid) .. "|" .. key, now)
        return "fire"
    end
    if now < (tonumber(entry.readyAtMs) or 0) then return nil end
    if now - warn.atMs >= WarnFix.settings.complyCeilingMs then return nil end
    if not WarnFix.complied(player, shell, warn, aiming) then return nil end
    entry.readyAtMs = now + WarnFix.settings.recheckMs
    WarnFix.metrics.complied = WarnFix.metrics.complied + 1
    return "hold"
end

function WarnFix.noteProvoked(uids, key, kind, now)
    if not WarnFix.defenceOn() or type(uids) ~= "table" or key == nil or WarnFix.provokeKinds[tostring(kind)] ~= true then
        return 0
    end
    now = tonumber(now) or WarnFix.now()
    for index = 1, #uids do WarnFix.put("provoked", tostring(uids[index]) .. "|" .. key, now) end
    return #uids
end

function WarnFix.provokedBy(record, key, atMs)
    local s = WarnFix.settings
    local stamp = tonumber(WarnFix.provoked[tostring(record.uid) .. "|" .. key])
    if stamp ~= nil and atMs >= stamp and atMs - stamp <= s.provokeMs then return true end
    local memory = type(record.memory) == "table" and record.memory or nil
    local hit = memory ~= nil and type(memory.hitByAt) == "table" and tonumber(memory.hitByAt[key]) or nil
    return hit ~= nil and atMs >= hit and atMs - hit <= s.keepMs
end

function WarnFix.recordOf(body)
    if type(body) == "table" and type(body.uid) == "string" then return body end
    local relations = ProjectALife.Relations
    if relations == nil or type(relations.actorRecord) ~= "function" then return nil end
    return relations.actorRecord(body)
end

function WarnFix.noteStrike(aggressor, victim, now)
    if not WarnFix.defenceOn() or not WarnFix.isPlayer(victim) then return false end
    local record = WarnFix.recordOf(aggressor)
    if type(record) ~= "table" or record.uid == nil then return false end
    local key = WarnFix.keyOf(victim)
    if key == nil then return false end
    now = tonumber(now) or WarnFix.now()
    local keep = WarnFix.settings.keepMs
    local id = tostring(record.uid) .. "|" .. key
    local old = WarnFix.strikes[id]
    if old ~= nil and now >= old.atMs and now - old.atMs <= keep then return false end
    local provoked = WarnFix.provokedBy(record, key, now)
    WarnFix.put("strikes", id, { atMs = now, provoked = provoked })
    local crewId = WarnFix.crewOf(record) .. "|" .. key
    local crew = WarnFix.strikes[crewId]
    if crew == nil or now < crew.atMs or now - crew.atMs > keep then
        WarnFix.put("strikes", crewId, { atMs = now, provoked = provoked })
    end
    WarnFix.metrics.strikes = WarnFix.metrics.strikes + 1
    if provoked then WarnFix.metrics.provokedStrikes = WarnFix.metrics.provokedStrikes + 1 end
    return true
end

function WarnFix.selfDefence(actor, key, now)
    if not WarnFix.defenceOn() or type(actor) ~= "table" or actor.uid == nil or type(key) ~= "string" then return false end
    now = tonumber(now) or WarnFix.now()
    local own = WarnFix.strikes[tostring(actor.uid) .. "|" .. key]
    local entry = own or WarnFix.strikes[WarnFix.crewOf(actor) .. "|" .. key]
    if entry == nil or now < entry.atMs or now - entry.atMs > WarnFix.settings.keepMs then return false end
    if entry.provoked == true then return false end
    if own == nil and WarnFix.provokedBy(actor, key, entry.atMs) then return false end
    WarnFix.metrics.defences = WarnFix.metrics.defences + 1
    return true
end

function WarnFix.witnessDefence(victim, key, now, kind)
    if type(victim) ~= "table" or not WarnFix.selfDefence(victim, key, now) then return false end
    WarnFix.metrics.witnessDefence = WarnFix.metrics.witnessDefence + 1
    local id = tostring(victim.uid) .. "|" .. tostring(kind)
    if WarnFix.logged[id] == nil then
        WarnFix.put("logged", id, true)
        print("[ALIFE-WARNFIX] witness self-defence victim=" .. tostring(victim.uid) .. " faction="
            .. tostring(victim.factionId) .. " kind=" .. tostring(kind) .. " player=" .. tostring(key))
    end
    return true
end

return WarnFix
