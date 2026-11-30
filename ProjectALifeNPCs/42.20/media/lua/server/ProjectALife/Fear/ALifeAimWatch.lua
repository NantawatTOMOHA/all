require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Compat/ALifeFeatureGate"
require "ProjectALife/Fear/ALifeThreatWatch"
require "ProjectALife/Decisions/ALifeHostileAct"

ProjectALife = ProjectALife or {}

local Aim = {
    option = "Combat_AimCancelsStandoff",
    settings = {
        tickMs = 100,
        enterMs = 150,
        exitMs = 700,
        rangedTiles = 16,
        rangedSlackDegrees = 12,
        meleeTiles = 4,
        meleeSlackDegrees = 30,
        meleeFightMs = 500,
        swingMemoryMs = 1500,
        blockMs = 6000,
        reapplyMs = 2500,
        logGapMs = 4000,
        pruneMs = 60000,
        scanTiles = 20,
        cowerMs = 3000,
    },
    rows = {},
    swung = {},
    blockedUntil = {},
    loggedAt = {},
    lastTickAtMs = 0,
    nextPruneAtMs = 0,
    metrics = { scans = 0, latched = 0, applied = 0, cancelled = 0, blocked = 0, covered = 0, fought = 0,
        fled = 0, lowered = 0, cowered = 0, stood = 0, melee = 0, byState = {} },
}
ProjectALife.AimWatch = Aim

function Aim.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Aim.enabled()
    local gate = ProjectALife.FeatureGate
    if gate == nil or type(gate.flag) ~= "function" then return true end
    return gate.flag(Aim.option, true)
end

function Aim.reset()
    Aim.rows, Aim.swung, Aim.blockedUntil, Aim.loggedAt = {}, {}, {}, {}
    Aim.lastTickAtMs, Aim.nextPruneAtMs = 0, 0
    Aim.metrics = { scans = 0, latched = 0, applied = 0, cancelled = 0, blocked = 0, covered = 0, fought = 0,
        fled = 0, lowered = 0, cowered = 0, stood = 0, melee = 0, byState = {} }
end

function Aim.keys(player)
    local act, speech = ProjectALife.HostileAct, ProjectALife.Speech
    local rkey = act ~= nil and type(act.keyOf) == "function" and act.keyOf(player) or nil
    local skey = speech ~= nil and type(speech.playerKey) == "function" and speech.playerKey(player) or nil
    return rkey, skey
end

function Aim.alive(body)
    if body == nil then return false end
    local ok, dead = pcall(function() return body:isDead() end)
    return ok and dead ~= true
end

function Aim.raised(player, skey, now)
    local watch = ProjectALife.ThreatWatch
    if watch == nil or type(watch.weaponOf) ~= "function" then return nil end
    local weapon, ranged = watch.weaponOf(player)
    if weapon == nil then return nil end
    local entry = type(watch.hands) == "table" and skey ~= nil and watch.hands[skey] or nil
    if type(watch.aiming) == "function" and watch.aiming(player, entry, now) == true then
        return ranged and "ranged" or "melee"
    end
    if not ranged and skey ~= nil then
        local at = Aim.swung[skey]
        if at ~= nil and now >= at and now - at <= Aim.settings.swingMemoryMs then return "melee" end
    end
    return nil
end

function Aim.pointed(player, shell, kind)
    local watch = ProjectALife.ThreatWatch
    if watch == nil or type(watch.aimedAt) ~= "function" then return false end
    local s = Aim.settings
    if kind == "melee" then
        return watch.aimedAt(player, shell, s.meleeTiles, s.meleeSlackDegrees, 0) == true
    end
    return watch.aimedAt(player, shell, s.rangedTiles, s.rangedSlackDegrees, 0) == true
end

function Aim.touch(uid, rkey, pointed, kind, now)
    local id = tostring(uid) .. "|" .. tostring(rkey)
    local row = Aim.rows[id]
    local s = Aim.settings
    if pointed then
        if row == nil or now < row.seenMs or now - row.seenMs > s.exitMs then
            row = { sinceMs = now, seenMs = now, latched = false, uid = uid, rkey = rkey }
            Aim.rows[id] = row
        end
        row.seenMs, row.kind = now, kind
        if not row.latched and now - row.sinceMs >= s.enterMs then
            row.latched = true
            Aim.metrics.latched = Aim.metrics.latched + 1
        end
        return row
    end
    if row ~= nil and (now < row.seenMs or now - row.seenMs > s.exitMs) then
        Aim.rows[id] = nil
        return nil
    end
    return row
end

function Aim.latched(uid, rkey, now)
    local row = Aim.rows[tostring(uid) .. "|" .. tostring(rkey)]
    if row == nil or row.latched ~= true then return false end
    return now >= row.seenMs and now - row.seenMs <= Aim.settings.exitMs
end

function Aim.blocks(uid, rkey, now)
    if rkey == nil or not Aim.enabled() then return false end
    now = tonumber(now) or Aim.now()
    if Aim.latched(uid, rkey, now) then
        Aim.metrics.blocked = Aim.metrics.blocked + 1
        return true
    end
    local untilMs = Aim.blockedUntil[tostring(uid) .. "|" .. tostring(rkey)]
    if untilMs ~= nil and now < untilMs then
        Aim.metrics.blocked = Aim.metrics.blocked + 1
        return true
    end
    return false
end

function Aim.blocksFor(uid, player, now)
    if player == nil or not Aim.enabled() then return false end
    local rkey = Aim.keys(player)
    return Aim.blocks(uid, rkey, now)
end

function Aim.stanceOf(record, player)
    local relations = ProjectALife.Relations
    if relations == nil or type(relations.playerStance) ~= "function" then return "neutral" end
    local ok, stance = pcall(relations.playerStance, record, player)
    if ok and type(stance) == "string" then return stance end
    return "neutral"
end

function Aim.sameCrew(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    if a.uid == b.uid then return true end
    local ma = type(a.memory) == "table" and a.memory or {}
    local mb = type(b.memory) == "table" and b.memory or {}
    if ma.groupId ~= nil and ma.groupId == mb.groupId then return true end
    return ma.outpostId ~= nil and ma.outpostId == mb.outpostId
end

function Aim.cancelAsk(record, player)
    local channel = ProjectALife.AnswerChannel
    if channel == nil or type(channel.liveFor) ~= "function" or type(channel.close) ~= "function" then return false end
    local live = channel.liveFor(player)
    if type(live) ~= "table" then return false end
    local registry = ProjectALife.ActorRegistry
    local asker = live.uid == record.uid and record
        or (registry ~= nil and (registry.peek or registry.read)(live.uid) or nil)
    if not Aim.sameCrew(record, asker) then return false end
    return channel.close(player, live.id, "done") == true
end

function Aim.cancelOrders(record, player)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.orders) ~= "table" or type(talk.orderKey) ~= "function"
            or type(talk.clearOrders) ~= "function" then return false end
    if talk.orders[talk.orderKey(player, record.uid)] == nil then return false end
    talk.clearOrders(player, record.uid)
    return true
end

function Aim.cancelPending(record, skey)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.states) ~= "table" or skey == nil then return false end
    local state = talk.states[tostring(skey) .. ":" .. tostring(record.uid)]
    if type(state) ~= "table" or type(state.pending) ~= "string" then return false end
    state.pending = nil
    return true
end

function Aim.cancelHold(record, skey, now)
    local talk = ProjectALife.Talk
    local memory = type(record.memory) == "table" and record.memory or {}
    if talk == nil or type(talk.releaseHold) ~= "function" or skey == nil then return false end
    if memory.talkHoldPlayerKey == nil or tostring(memory.talkHoldPlayerKey) ~= tostring(skey) then return false end
    if (tonumber(memory.talkHoldUntilMs) or 0) <= now then return false end
    talk.releaseHold(record.uid, memory.talkHoldPlayerKey)
    return true
end

function Aim.cancelVisit(record, player, skey)
    local memory = type(record.memory) == "table" and record.memory or {}
    if type(memory.visit) ~= "table" and type(memory.guest) ~= "table" then return false end
    local done = false
    local offers = ProjectALife.VisitorOffers
    if offers ~= nil and type(offers.gifts) == "table" and type(offers.keyOf) == "function" then
        local key = offers.keyOf(record.uid, player)
        if offers.gifts[key] ~= nil then
            offers.gifts[key] = nil
            done = true
        end
    end
    local react = ProjectALife.VisitorReact
    if react ~= nil and type(react.state) == "table" and type(react.endConversation) == "function" and skey ~= nil then
        local row = react.state[tostring(record.uid) .. ":" .. tostring(skey)]
        if type(row) == "table" and ((tonumber(row.cp) or 0) ~= 0 or (tonumber(row.cm) or 0) ~= 0) then
            react.endConversation(record.uid, skey)
            done = true
        end
    end
    return done
end

function Aim.cancelEmote(skey)
    local talk = ProjectALife.Talk
    if talk == nil or type(talk.emotes) ~= "table" or skey == nil then return false end
    local entry = talk.emotes[skey]
    if type(entry) ~= "table" or entry.handsUpAt == nil then return false end
    entry.handsUpAt = nil
    return true
end

function Aim.cancel(record, shell, player, rkey, skey, now)
    local tags = {}
    local function note(name, done)
        if done == true then
            tags[#tags + 1] = name
            local by = Aim.metrics.byState
            by[name] = (by[name] or 0) + 1
        end
    end
    note("ask", Aim.cancelAsk(record, player))
    note("order", Aim.cancelOrders(record, player))
    note("demand", Aim.cancelPending(record, skey))
    note("talk", Aim.cancelHold(record, skey, now))
    note("visit", Aim.cancelVisit(record, player, skey))
    if #tags > 0 then note("handsup", Aim.cancelEmote(skey)) end
    Aim.metrics.cancelled = Aim.metrics.cancelled + #tags
    return tags
end

function Aim.spread(record, shell, player, rkey, skey, now)
    local ask = ProjectALife.GroupAsk
    if ask == nil then return 0 end
    local cancelled = 0
    for _, mate in ipairs(ask.standDown(record, shell, player, now)) do
        local other = mate.record
        if mate.shell ~= nil and Aim.alive(mate.shell) and not Aim.trusted(other, player) then
            local stance = Aim.stanceOf(other, player)
            if stance ~= "hostile" and stance ~= "careful" then
                local tags = Aim.cancel(other, mate.shell, player, rkey, skey, now)
                cancelled = cancelled + #tags
                if stance == "friendly" then
                    Aim.lower(other, mate.shell, now)
                elseif #tags > 0 then
                    local fled = Aim.frighten(other, mate.shell, player, now)
                    if not fled then
                        Aim.lower(other, mate.shell, now)
                        Aim.cower(mate.shell)
                    end
                end
                Aim.blockedUntil[tostring(other.uid) .. "|" .. tostring(rkey)] = now + Aim.settings.blockMs
            end
        end
    end
    return cancelled
end

function Aim.say(record, tags, stance, kind, reaction, now)
    local id = tostring(record.uid)
    local last = Aim.loggedAt[id]
    if last ~= nil and now >= last and now - last < Aim.settings.logGapMs then return end
    Aim.loggedAt[id] = now
    pcall(print, "[ALIFE] aimcancel uid=" .. id .. " stance=" .. tostring(stance) .. " kind=" .. tostring(kind)
        .. " cancelled=" .. (#tags > 0 and table.concat(tags, ",") or "-") .. " reaction=" .. tostring(reaction))
end

function Aim.lower(record, shell, now)
    local watch = ProjectALife.ThreatWatch
    local data = type(shell.getModData) == "function" and shell:getModData() or nil
    if watch == nil or type(watch.lower) ~= "function" or type(data) ~= "table" then return false end
    watch.lower(record, shell, data, now)
    Aim.metrics.lowered = Aim.metrics.lowered + 1
    return true
end

function Aim.frighten(record, shell, player, now)
    local gunFear = ProjectALife.ModuleGunFear
    if gunFear == nil or type(gunFear.onAimedAt) ~= "function" then return false, "no_module" end
    local ok, fled, why = pcall(gunFear.onAimedAt, record, shell, player, now)
    if ok and fled == true then return true, "flee" end
    return false, ok and why or "error"
end

function Aim.cower(shell)
    local animations = ProjectALife.Animations
    if animations == nil or type(animations.fearPose) ~= "function" then return false end
    local ok = pcall(animations.fearPose, shell, Aim.settings.cowerMs)
    return ok
end

function Aim.trusted(record, player)
    local party, companions = ProjectALife.Party, ProjectALife.Companions
    if party ~= nil and type(party.friendly) == "function" and party.friendly(record, player) == true then return true end
    if companions ~= nil and type(companions.playerStance) == "function" then
        local ok, own = pcall(companions.playerStance, record, player)
        if ok and own ~= nil then return true end
    end
    return false
end

function Aim.coveredFor(act, record, shell, player, rkey, kind, now)
    if kind == "melee" and type(act.coveredWithin) == "function" and type(act.crossfireOn) == "function" and act.crossfireOn() then
        return act.coveredWithin(record, shell, player, rkey, now, Aim.settings.meleeSlackDegrees, "m") == true
    end
    return type(act.covered) == "function" and act.covered(record, shell, player, rkey, now) == true
end

function Aim.fleeing(act, record, now)
    if type(act.crossfireOn) ~= "function" or not act.crossfireOn() then return false end
    local health = ProjectALife.Health
    return health ~= nil and type(health.fleeing) == "function" and health.fleeing(record.uid, now) == true
end

function Aim.apply(record, shell, player, rkey, skey, kind, row, now)
    local metrics = Aim.metrics
    local watch, act = ProjectALife.ThreatWatch, ProjectALife.HostileAct
    if watch == nil or act == nil then return nil end
    if type(watch.fightingOther) == "function" and skey ~= nil and watch.fightingOther(record, skey, now) == true then
        return nil
    end
    if Aim.coveredFor(act, record, shell, player, rkey, kind, now) then
        metrics.covered = metrics.covered + 1
        return nil
    end
    local stance = Aim.stanceOf(record, player)
    local label = act.scope(record, player, rkey, now)
    if label ~= nil then
        if kind == "melee" and now - row.sinceMs >= Aim.settings.meleeFightMs and not Aim.fleeing(act, record, now) then
            if act.turn(record, shell, player, "aim", now) == true then
                metrics.fought = metrics.fought + 1
                metrics.melee = metrics.melee + 1
                Aim.say(record, {}, stance, kind, "fight:" .. tostring(label), now)
                return "fight"
            end
        end
        return nil
    end
    if stance == "hostile" or stance == "careful" then return nil end
    if Aim.trusted(record, player) then return nil end
    local tags = Aim.cancel(record, shell, player, rkey, skey, now)
    local friendly = stance == "friendly"
    local mates = Aim.spread(record, shell, player, rkey, skey, now)
    if #tags == 0 and mates == 0 and not friendly then return nil end
    metrics.applied = metrics.applied + 1
    local reaction
    if friendly then
        Aim.lower(record, shell, now)
        reaction = "lower"
    else
        local fled, why = Aim.frighten(record, shell, player, now)
        if fled then
            metrics.fled = metrics.fled + 1
            reaction = "flee"
        else
            Aim.lower(record, shell, now)
            if Aim.cower(shell) then
                metrics.cowered = metrics.cowered + 1
                reaction = "cower"
            else
                metrics.stood = metrics.stood + 1
                reaction = "stand:" .. tostring(why)
            end
        end
    end
    local blockKey = tostring(record.uid) .. "|" .. tostring(rkey)
    Aim.blockedUntil[blockKey] = now + Aim.settings.blockMs
    Aim.say(record, tags, stance, kind, reaction, now)
    return reaction
end

function Aim.consult(record, player, now)
    if type(record) ~= "table" or record.uid == nil or player == nil or not Aim.enabled() then return false end
    now = tonumber(now) or Aim.now()
    local rkey, skey = Aim.keys(player)
    if rkey == nil then return false end
    local id = tostring(record.uid) .. "|" .. tostring(rkey)
    local row = Aim.rows[id]
    if row == nil or not Aim.latched(record.uid, rkey, now) then return false end
    if row.appliedAtMs == nil or now < row.appliedAtMs or now - row.appliedAtMs >= Aim.settings.reapplyMs then
        local act = ProjectALife.HostileAct
        local shell = act ~= nil and act.shellFor(record.uid) or nil
        if shell ~= nil and Aim.alive(shell) then
            local ok, reaction = pcall(Aim.apply, record, shell, player, rkey, skey, row.kind or "ranged", row, now)
            if ok and reaction ~= nil then row.appliedAtMs = now end
        end
    end
    return true
end

function Aim.scan(player, rkey, skey, kind, now)
    local registry, act = ProjectALife.ActorRegistry, ProjectALife.HostileAct
    if registry == nil or type(registry.each) ~= "function" or act == nil then return 0 end
    local px, py = act.xy(player)
    if px == nil then return 0 end
    Aim.metrics.scans = Aim.metrics.scans + 1
    local reach = Aim.settings.scanTiles
    local applied = 0
    registry.each(function(record)
        if type(record) ~= "table" or record.lifecycle ~= "active" or record.uid == nil then return end
        local where = record.worldPosition
        if type(where) == "table" and where.x ~= nil then
            if (tonumber(where.x) - px) ^ 2 + (tonumber(where.y) - py) ^ 2 > (reach + 12) ^ 2 then return end
        end
        local shell = act.shellFor(record.uid)
        if shell == nil or not Aim.alive(shell) then return end
        local sx, sy = act.xy(shell)
        if sx == nil or (sx - px) ^ 2 + (sy - py) ^ 2 > reach * reach then return end
        local pointed = Aim.pointed(player, shell, kind)
        local row = Aim.touch(record.uid, rkey, pointed, kind, now)
        if pointed and row ~= nil and row.latched == true and kind == "ranged" and type(act.noteAim) == "function" then
            act.noteAim(record, shell, player, now)
        end
        if row ~= nil and row.latched == true
                and (row.appliedAtMs == nil or now < row.appliedAtMs or now - row.appliedAtMs >= Aim.settings.reapplyMs) then
            local ok, reaction = pcall(Aim.apply, record, shell, player, rkey, skey, kind, row, now)
            if ok and reaction ~= nil then
                row.appliedAtMs = now
                applied = applied + 1
            end
        end
    end)
    return applied
end

function Aim.prune(now)
    if now < Aim.nextPruneAtMs then return end
    Aim.nextPruneAtMs = now + Aim.settings.pruneMs
    for id, row in pairs(Aim.rows) do
        if now < row.seenMs or now - row.seenMs > Aim.settings.pruneMs then Aim.rows[id] = nil end
    end
    for id, untilMs in pairs(Aim.blockedUntil) do
        if now >= untilMs then Aim.blockedUntil[id] = nil end
    end
    for id, at in pairs(Aim.loggedAt) do
        if now < at or now - at > Aim.settings.pruneMs then Aim.loggedAt[id] = nil end
    end
    for id, at in pairs(Aim.swung) do
        if now < at or now - at > Aim.settings.pruneMs then Aim.swung[id] = nil end
    end
end

function Aim.tick(now)
    if not Aim.enabled() then return 0 end
    now = tonumber(now) or Aim.now()
    if now - Aim.lastTickAtMs < Aim.settings.tickMs then return 0 end
    Aim.lastTickAtMs = now
    Aim.prune(now)
    local speech = ProjectALife.Speech
    if speech == nil or type(speech.authoritative) ~= "function" or not speech.authoritative() then return 0 end
    local watch = ProjectALife.ThreatWatch
    local presence = ProjectALife.ModuleTalkPresence
    if watch == nil or presence == nil or type(presence.players) ~= "function" then return 0 end
    local applied = 0
    for _, player in ipairs(presence.players()) do
        if Aim.alive(player) then
            local rkey, skey = Aim.keys(player)
            local kind = rkey ~= nil and Aim.raised(player, skey, now) or nil
            if kind ~= nil then applied = applied + Aim.scan(player, rkey, skey, kind, now) end
        end
    end
    return applied
end

function Aim.onWeaponSwing(character, weapon)
    if character == nil or type(instanceof) ~= "function" or instanceof(character, "IsoPlayer") ~= true then return end
    local _, skey = Aim.keys(character)
    if skey == nil then return end
    if weapon ~= nil and type(weapon.isRanged) == "function" and weapon:isRanged() == true then return end
    Aim.swung[skey] = Aim.now()
end

function Aim.qaLine()
    local m = Aim.metrics
    local states = {}
    for name, count in pairs(m.byState) do states[#states + 1] = name .. "=" .. count end
    table.sort(states)
    return string.format("[ALIFE-QA] AimWatch: scans=%d latched=%d applied=%d cancelled=%d blocked=%d covered=%d fought=%d "
        .. "fled=%d lowered=%d cowered=%d stood=%d melee=%d states=%s", m.scans, m.latched, m.applied, m.cancelled,
        m.blocked, m.covered, m.fought, m.fled, m.lowered, m.cowered, m.stood, m.melee,
        #states > 0 and table.concat(states, ",") or "-")
end

if type(Events) == "table" and Events.OnWeaponSwing ~= nil and type(Events.OnWeaponSwing.Add) == "function" then
    Events.OnWeaponSwing.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnWeaponSwing:Aim.onWeaponSwing", Aim.onWeaponSwing) or Aim.onWeaponSwing)
end

return Aim
