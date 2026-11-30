-- Traders at the door (server, A-Life 1.4): with a base adopted as one of A-Life's houses (BaseAreas/Houses.lua, key
-- "jimmy:<base id>"), our traders come to its door as A-Life's own visitors do. The choosing stays ours (Visits.lua:
-- V.director's roll, V.refusal's rules, bans, cooldowns and day caps, V.pickFaction, the stock from TraderGoods); the
-- walking, knocking, talking through the door, inviting in and leaving are A-Life's (SafehouseDirector / SafehouseVisit):
--   queue     V.startAlife composes a "trader" visit on the house (its trader row), with our faction and our people
--             (pending.person.carriers: the trader and up to two guards, A-Life's party cap of 3), marks it ours
--             (pending.jimmyVisit), and queues and delivers it as its director does. Its Safehouse_TraderVisits option is
--             for its own traders: for ours the row is asked as if it were on (the rowOpen wrap in Visits.lua, V.forOurs).
--             Its compose casts one of its visitor persons first and refuses the visit without one; ours never uses that
--             cast, so the composePerson wrap hands it ours (V.ourCast): no wait for its visitor files to load
--             ("visitor_cast_loading" right after a load), and no refusal with its Visitors_Persons off.
--             The managers hear "on the way" only once A-Life has started the visit (V.alifeUnderWay: pending.started, or
--             past its queue): its gates (residents away, zombies inside, a crowd, no stand square, expiry) can hold a visit
--             back for good. One that never brings anyone closes as a no-show, with "turned back" if they'd been announced
--             (whatever ended it),
--             and counts for nothing (V.uncount: no cap, no cooldown); the log line names A-Life's last reason.
--   wait      if compose still refuses for a moment (V.transient: its visitor files loading), the visit waits (V.waiting)
--             and V.retryWaiting asks again each game minute for up to V.C.alifeWaitMs (5 real minutes); after that, or
--             when its cast can't work at all ("visitor_cast_persons_off", no people), ours walks up (Visits.lua).
--   admit     when A-Life lets the party in (Visit.admit), their uids become the visit's members: our Trade window
--             (HandGifts/TraderTrade.lua, J.TraderStock.visitOf) sells to them unchanged, at the door or inside.
--   door      A-Life's own one-swap DOOR_TRADE is hidden for ours; "Let's trade" (JIMMY_DOOR_TRADE, Traders.lua) opens our
--             Trade window instead, once they're face to face (the door open, or the player stepped out to them:
--             TraderStock.doorShut) and once they're inside. Through a shut door it's A-Life's door talk only.
--   invite    A-Life's trader row gets a guest rule ({ hours = Traders_StayHours, outcome = "ignored" }), so "You can
--             come inside" and "How long do you need to stay?" are there for every trader, A-Life's own as well. A stay
--             ends as "ignored", which its leave turns into the fair trade only when a trade was made: no house deed for
--             a trader let in and traded nothing with.
--   settle    A-Life's outcome closes our visit (the Visit.settle wrap): history, cooldown. Hurting, holding up or killing
--             one still bans the base (V.flee), and the rest are sent off (V.endAlife). Its own tick settles a visit the
--             moment one of them dies or turns on a resident, before our once-a-minute step looks: the wrap reads their
--             records first (V.scanAlife), and a visit ended that way stays open for V.C.alifeGraceHours so our word of
--             the harm or the death (npcHarmed, judged a moment later; actorDied) still finds it.
-- One trader at a time: A-Life's own hold (one live visit across houses sharing a resident) and its "running" gate, our
-- V.alifeTrader and the rowOpen wrap. Without a house for the base, with A-Life's safehouse events off, or with more
-- zombies around the house than its trader row allows (its density "low": V.startAlife's "alife_density"), the visit is
-- ours from start to end (Visits.lua).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/TraderGoods"
require "ProjectALifeJimmy/Services/TraderStock"
require "ProjectALifeJimmy/Features/Traders/Traders"
require "ProjectALifeJimmy/Features/Traders/Visits"
local J = ProjectALifeJimmy
local T, S, Goods = J.Traders, J.TraderStock, J.TraderGoods
local V = T.visits

local D = { houseKey = "jimmy:", maxParty = 3, choice = "JIMMY_DOOR_TRADE", join = "JIMMY_DOOR_JOIN", away = "JIMMY_DOOR_TURN_AWAY",
    -- its settle reasons (and outcome) for a visit cut short by a death or a turn: ours stays open a moment (V.C.alifeGraceHours)
    trouble = { actor_inactive_or_generation_changed = true, shell_dead_missing_or_unloaded = true,
        hostile_or_relation_unavailable = true, guest_turned = true },
    -- its settle reasons after a load (A-Life's "unrestored_visit"): ours walks the party off (V.walkOffAlife) before it closes
    walkOff = { unrestored_visit = true },
    alifeTrade = { DOOR_TRADE = true, DOOR_TRADE_CONFIRM = true, DOOR_TRADE_CANCEL = true },
    phases = { queued = "arriving", approach = "arriving", at_door = "waiting", talking = "waiting", invited = "inside",
        inside = "inside", leaves = "leaving" } }
V.door = D

local function alife(name)
    local t = type(ProjectALife) == "table" and ProjectALife[name] or nil
    return type(t) == "table" and t or nil
end

local function contains(list, value)
    for _, v in ipairs(type(list) == "table" and list or {}) do if v == value then return true end end
    return false
end

local function opt(name, default) return J.opt("Traders_" .. name, default) end
local function num(name, default) return tonumber(opt(name, default)) or default end

-- How long a refugee party waits at the door before giving up (Refugees_StayHours, from their arrival).
local function refugeeStay() return math.max(0, tonumber(J.opt("Refugees_StayHours", 6)) or 6) end

-- A-Life's clock (world hours), else ours.
local function alifeNow(d, hours)
    if d ~= nil and type(d.hours) == "function" then
        local ok, h = pcall(d.hours)
        if ok and tonumber(h) then return tonumber(h) end
    end
    return tonumber(hours) or J.worldHours()
end

-- Call an A-Life function on behalf of one of our door visits (V.forOurs: the rowOpen wrap answers for ours).
function V.forOursCall(fn, ...)
    local was = V.forOurs
    V.forOurs = true
    local ok, a, b, c = pcall(fn, ...)
    V.forOurs = was
    if not ok then
        J.log("traders: A-Life door call failed: " .. tostring(a))
        return nil, "error"
    end
    return a, b, c
end

-- A-Life's pieces for a door visit to this base: { d, visit, row, house }, or nil (our own visit instead): A-Life 1.4, its
-- safehouse events on here, base houses on, and the base adopted as a house.
-- kind: "trader" (A-Life's trader row) or "refugees" (our own row, V.refugeeRowId, registered by V.registerRefugeeRow).
function V.alifeRoute(base, kind)
    if type(base) ~= "table" or not J.enabled("base_houses") then return nil end
    local rowId = kind == "refugees" and V.refugeeRowId or (kind == nil or kind == "trader") and "trader" or nil
    if rowId == nil then return nil end
    local d, visit, ev = alife("SafehouseDirector"), alife("SafehouseVisit"), alife("SafehouseEvents")
    if d == nil or visit == nil or ev == nil or type(ev.row) ~= "function" then return nil end
    for _, fn in ipairs({ "compose", "enqueue", "deliver", "store", "enabledHere", "factionTier", "rowOpen" }) do
        if type(d[fn]) ~= "function" then return nil end
    end
    for _, fn in ipairs({ "leave", "settle", "live" }) do
        if type(visit[fn]) ~= "function" then return nil end
    end
    local okOn, on = pcall(d.enabledHere)
    if not okOn or on ~= true then return nil end
    local okRow, row = pcall(ev.row, rowId)
    if not okRow or type(row) ~= "table" then return nil end
    local okStore, store = pcall(d.store)
    local houses = okStore and type(store) == "table" and type(store.houses) == "table" and store.houses or nil
    local house = houses and houses[D.houseKey .. tostring(base.id)] or nil
    if type(house) ~= "table" then return nil end
    return { d = d, visit = visit, row = row, house = house, kind = kind or "trader" }
end

-- Our refugee row, added to A-Life's safehouse events once (weight 0: its own rolls never pick it, and only the rowOpen
-- wrap in Visits.lua opens it, for our visit). No guest, needs or deeds: no invite, no deed, no cooldown of its own.
function V.registerRefugeeRow()
    local ev = alife("SafehouseEvents")
    if ev == nil or type(ev.rows) ~= "table" then return false end
    for _, row in ipairs(ev.rows) do
        if type(row) == "table" and row.id == V.refugeeRowId then return true end
    end
    ev.rows[#ev.rows + 1] = { id = V.refugeeRowId, lane = "visit", weight = 0, count = { 1, D.maxParty },
        counters = { "talk_through_door", "do_not_answer" } }
    return true
end

-- Which factions fit A-Life's trader row at this house: its blocs, and the tier the faction has there among its tiers.
-- (Refugees' row has neither: the faction pick is the one of V.pickFaction alone.)
function V.rowFit(route, now)
    local row, d, house = route.row, route.d, route.house
    if route.kind == "refugees" then return nil end
    return function(faction, bloc)
        if type(row.blocs) == "table" and not contains(row.blocs, bloc) then return false end
        if type(row.tiers) == "table" then
            local ok, tier = pcall(d.factionTier, house, faction.id, now)
            if not ok or not contains(row.tiers, tier) then return false end
        end
        return true
    end
end

-- A compose refusal that passes in a moment: its visitor files (the person index, a card or dialogue shard) are still
-- loading, a few game ticks per file after the first ask (VisitorText.ensure / pump).
function V.transient(why)
    return type(why) == "string" and string.find(why, "loading", 1, true) ~= nil
end

-- A refusal from its visitor cast that waiting won't fix (its persons off, no people, a broken card): our walk-up visit.
function V.castBroken(why)
    return type(why) == "string" and string.sub(why, 1, 13) == "visitor_cast_" and not V.transient(why)
end

-- Visits waiting for A-Life to load its visitors, by base id: { sinceMs, opts, why, tries }. Dropped once any visit to
-- that base sets out (V.start), so a retry never reports a visit under way as refused. Not saved: after a load the
-- director rolls again.
V.waiting = V.waiting or {}

-- Queue our visit at the house's door. Returns the visit, or nil and why ("alife_busy": a visit is under way or held
-- there; "alife_closed": its trader row is shut now, e.g. outside its visiting hours 9-17; "alife_density": more zombies
-- around than its row allows, which its readiness check would hold the visit back for until it expired: V.start walks
-- ours up instead; "alife_loading": its visitors are still loading, the visit waits in V.waiting; "alife_no_cast": its
-- visitor cast can't work here, V.start walks ours up; "alife_refused").
function V.startAlife(base, hours, players, opts, route)
    opts = opts or {}
    local d, house, row = route.d, route.house, route.row
    local now = alifeNow(d, hours)
    local kind = route.kind or "trader"
    local refugee = kind == "refugees"
    if not opts.force then
        if type(d.hasPending) == "function" then
            local ok, busy = pcall(d.hasPending, house)
            if ok and busy ~= nil then return nil, "alife_busy" end
        end
        if type(d.visitHold) == "function" then
            local ok, held = pcall(d.visitHold, house, now)
            if ok and held == true then return nil, "alife_busy" end
        end
        if V.forOursCall(d.rowOpen, house, row, now, true) ~= true then return nil, "alife_closed" end
        -- (refugees' row has no density of its own: they're held back by a crowd of zombies all the same)
        if (row.density == "low" or refugee) and type(d.densityBand) == "function" then
            local ok, band = pcall(d.densityBand, house, now)
            if ok and band ~= "low" then return nil, "alife_density" end
        end
    end
    local data = S.data()
    -- (a refugee visit keeps no trader memory: its faction isn't rotated with the traders')
    local memory = refugee and {} or S.base(base.id)
    local party = math.max(1, math.min(D.maxParty, math.floor(tonumber(opts.party) or num("PartySize", 2))))
    local id = "t" .. (data.seq + 1)
    local seed = "trader:" .. tostring(base.id) .. ":" .. id .. ":" .. math.floor(hours)
    local who, whyNot = V.pickFaction(base, V.keysFor(base, V.box(base.id), players), seed, party, memory, V.rowFit(route, now), kind)
    if who == nil then
        if whyNot == "no_faction" then V.metrics.noFaction = V.metrics.noFaction + 1 end
        return nil, whyNot
    end
    local archetype = (opts.archetype and Goods.archetypes[opts.archetype]) and opts.archetype or who.archetype
    local carriers = {}
    for i = 1, party do carriers[i] = who.profiles[((i - 1) % #who.profiles) + 1] end
    local okTier, tier = pcall(d.factionTier, house, who.factionId, now)
    V.ourCast = { carrierProfileIds = carriers, factionId = who.factionId, via = "jimmy", returning = false }
    local pending, whyCompose = V.forOursCall(d.compose, house, row, { factionId = who.factionId, tier = okTier and tier or nil }, now, false)
    V.ourCast = nil
    if type(pending) ~= "table" then
        local wait = V.waiting[base.id]
        if V.transient(whyCompose) and not refugee then
            if wait == nil then
                wait = { sinceMs = J.nowMs(), opts = opts, tries = 0 }
                V.waiting[base.id] = wait
                J.log(string.format("traders: A-Life's visitors are still loading (%s) for a door visit to %s at its house %s: asking again each game minute for up to %d real minutes",
                    tostring(whyCompose), tostring(base.id), tostring(house.key), math.floor(V.C.alifeWaitMs / 60000)))
            end
            wait.why, wait.tries = whyCompose, wait.tries + 1
            return nil, "alife_loading"
        end
        J.log("traders: A-Life wouldn't compose a door visit for " .. tostring(base.id) .. " at its house " .. tostring(house.key) .. ": " .. tostring(whyCompose))
        if V.castBroken(whyCompose) then return nil, "alife_no_cast" end
        return nil, "alife_refused"
    end
    data.seq = data.seq + 1
    -- (its compose may cast a visitor person of its own, faction and all: the visit is ours)
    pending.faction, pending.factionTier = who.factionId, okTier and tier or nil
    pending.person = { carriers = carriers, via = "jimmy" }
    pending.jimmyVisit = id
    if type(d.nobodyHome) == "function" then
        local ok, away = pcall(d.nobodyHome, house, now)
        if ok then pending.homeAtRoll = away ~= true end
    end
    local visit = { id = id, baseId = base.id, kind = kind, via = "alife", houseKey = house.key, pendingId = pending.id, factionId = who.factionId,
        faction = V.factionName(who.factionId), archetype = archetype, seed = seed, phase = "arriving", createdHours = hours,
        party = party, members = {}, sold = 0, bought = 0, trades = 0, told = {}, toldComing = false }
    -- (refugees have no stock: nothing to trade)
    visit.stock = refugee and {} or Goods.roll(archetype, seed, { guns = opt("Guns", true) ~= false, members = party, exists = V.itemExists })
    data.visits[id] = visit
    local queued = V.forOursCall(d.enqueue, house, pending, now)
    if queued == nil and not contains(house.pending, pending) then
        data.visits[id] = nil
        return nil, "alife_refused"
    end
    V.counted(memory, who.factionId, archetype, hours, kind)
    J.log(string.format("traders: %s from %s (%s, %s) queued at the door of %s (%s), %d people, %d kinds of goods",
        id, tostring(who.factionId), tostring(who.bloc), tostring(archetype), tostring(base.id), tostring(pending.id), party, #visit.stock))
    J.emit("traderComing", { baseId = base.id, visitId = id, faction = visit.faction, archetype = archetype })
    -- (delivered now if it can be; else A-Life's tick tries again. Refused outright, its settle closes ours.)
    local delivered, heldWhy = V.forOursCall(d.deliver, house, pending, now, opts.force == true)
    if delivered ~= true and type(heldWhy) == "string" then visit.alifeWhy = heldWhy end
    if visit.phase == "closed" then return nil, "alife_refused" end
    -- (the word on the road waits until A-Life has taken the visit up: V.alifeUnderWay)
    V.alifeUnderWay(visit, pending, players)
    return visit
end

-- A-Life has taken a trader visit up: its party is spawning (pending.started) or past the queue, so they are coming. Only
-- then do the managers hear of them: a visit its gates hold back (residents away, zombies inside, a crowd, no stand square)
-- may never set out, and the word would be for nobody. Once per visit; false while it still waits in the queue.
function V.alifeUnderWay(visit, pending, players)
    -- (toldComing is false on a visit made by this version until it's told; one saved by an older version has none, and was
    -- told when it was made)
    if visit.kind == "refugees" or visit.toldComing ~= false or type(pending) ~= "table" then return false end
    if pending.started ~= true and tostring(pending.state) == "queued" then return false end
    visit.toldComing = true
    local base = J.BaseAreas.base(visit.baseId)
    V.tell(visit, players or V.players(), "IGUI_ALJ_Traders_OnTheWay", visit.faction, "IGUI_ALJ_Traders_Archetype_" .. tostring(visit.archetype),
        tostring(base and (base.name or base.id) or visit.baseId))
    return true
end

-- A trader visit that never came (no one of the party ever stood in the world): it isn't a visit, so it takes nothing off
-- today's cap and starts no cooldown for the base (V.close).
function V.uncount(visit)
    if not Goods.isTrader(visit.kind) or visit.uncounted == true then return end
    local data = S.data()
    if data.day.n == V.worldDay(visit.createdHours) and (tonumber(data.day.count) or 0) > 0 then data.day.count = data.day.count - 1 end
    V.metrics.started = math.max(0, V.metrics.started - 1)
    visit.uncounted = true
end

-- Once a game minute (V.tick): each visit waiting for A-Life's visitors asked again. Queued, or refused for good: no
-- longer waiting (refused: the admin who asked is told). Still loading after V.C.alifeWaitMs: ours walks up instead.
function V.retryWaiting(hours, players)
    local ids = {}
    for id in pairs(V.waiting) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) return tostring(a) < tostring(b) end)
    local now = J.nowMs()
    for _, id in ipairs(ids) do
        local wait = V.waiting[id]
        local base = J.BaseAreas.base(id)
        if base == nil or not J.enabled("traders") then
            V.waiting[id] = nil
        else
            local late = now - wait.sinceMs >= V.C.alifeWaitMs
            local opts = {}
            for k, v in pairs(wait.opts or {}) do opts[k] = v end
            opts.walkUp = late or nil
            local visit, why = V.start(base, hours, players, opts)
            if visit ~= nil or why ~= "alife_loading" then
                V.waiting[id] = nil
                local minutes = string.format("%.1f", (now - wait.sinceMs) / 60000)
                if visit ~= nil and late then
                    J.log(string.format("traders: gave up waiting for A-Life's visitors at %s after %s real minutes (%s): %s walks up instead",
                        tostring(id), minutes, tostring(wait.why), tostring(visit.id)))
                elseif visit ~= nil then
                    J.log(string.format("traders: A-Life's visitors loaded after %s real minutes: %s on its way to %s", minutes, tostring(visit.id), tostring(id)))
                else
                    J.log(string.format("traders: gave up on a visit to %s that waited %s real minutes for A-Life's visitors: %s", tostring(id), minutes, tostring(why)))
                    if wait.opts and wait.opts.requester ~= nil then
                        J.notice(wait.opts.requester, "IGUI_ALJ_Traders_Refused", "IGUI_ALJ_Traders_Why_" .. tostring(why))
                    end
                end
            end
        end
    end
end

-- Our visit's A-Life visit and its house (nil: gone).
function V.pendingOf(visit)
    local d = alife("SafehouseDirector")
    if d == nil or type(d.store) ~= "function" or type(visit) ~= "table" then return nil end
    local ok, store = pcall(d.store)
    local house = ok and type(store) == "table" and type(store.houses) == "table" and store.houses[visit.houseKey] or nil
    if type(house) ~= "table" then return nil end
    for _, pending in ipairs(type(house.pending) == "table" and house.pending or {}) do
        if type(pending) == "table" and pending.id == visit.pendingId then return pending, house end
    end
    return nil, house
end

-- The party A-Life let in: the trader first, then the guards (the order of our carriers).
function V.alifeAdmitted(visit, pending)
    if type(visit) ~= "table" or type(pending) ~= "table" or type(pending.uids) ~= "table" then return false end
    if #visit.members > 0 then return false end
    for i, uid in ipairs(pending.uids) do visit.members[i] = { uid = uid, role = i == 1 and "trader" or "guard" } end
    visit.admittedHours = J.worldHours()
    J.log(string.format("traders: %s at %s's door: %s", visit.id, tostring(visit.baseId), table.concat(pending.uids, ", ")))
    return true
end

-- What a door visitor's record carries for our hover line and the right-click wording (relayed in MP). No waiting spot:
-- our module leaves them to A-Life.
function V.alifeInfo(visit, member)
    return { visit = visit.id, kind = visit.kind or "trader", role = member.role, phase = visit.phase, archetype = visit.archetype,
        untilHours = visit.untilHours, baseId = visit.baseId, alife = true }
end

function V.stampAlife(visit, member, record)
    local info = V.alifeInfo(visit, member)
    local have = type(record.memory) == "table" and record.memory.jimmyTrader or nil
    if type(have) == "table" and have.visit == info.visit and have.kind == info.kind and have.role == info.role and have.phase == info.phase
            and have.untilHours == info.untilHours and have.baseId == info.baseId and have.alife == true then return false end
    local reg = alife("ActorRegistry")
    if reg == nil or type(reg.update) ~= "function" then return false end
    local ok, done = pcall(reg.update, record.uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        r.memory.jimmyTrader = info
    end)
    return ok and done ~= nil
end

-- Our marks off them once our visit is over (they're A-Life's to walk off and retire).
function V.unstampAlife(visit)
    local reg = alife("ActorRegistry")
    if reg == nil or type(reg.read) ~= "function" or type(reg.update) ~= "function" then return 0 end
    local n = 0
    for _, member in ipairs(visit.members or {}) do
        local record = reg.read(member.uid)
        local info = record and type(record.memory) == "table" and record.memory.jimmyTrader or nil
        if type(info) == "table" and info.visit == visit.id then
            local ok, done = pcall(reg.update, record.uid, record.revision, function(r)
                if type(r.memory) == "table" then r.memory.jimmyTrader = nil end
            end)
            if ok and done ~= nil then n = n + 1 end
        end
    end
    return n
end

-- Send them off: leaving from the door, or a guest's stay ended. now: purge, settled at once and taken off the map.
function V.endAlife(visit, outcome, now)
    local Visit = alife("SafehouseVisit")
    local pending, house = V.pendingOf(visit)
    if Visit == nil or pending == nil or pending.resolved == true then return false end
    local hours = alifeNow(alife("SafehouseDirector"), nil)
    if now then
        Visit.settle(house, pending, outcome or "cancelled", nil, hours, "jimmy_admin")
        if type(Visit.retireLeavers) == "function" then pcall(Visit.retireLeavers, pending) end
        return true
    end
    if pending.state == "leaves" then return false end
    if pending.state == "queued" or pending.uids == nil then
        Visit.settle(house, pending, outcome or "cancelled", nil, hours, "jimmy_cancelled")
        return true
    end
    if type(Visit.guestState) == "function" and Visit.guestState(pending) and type(Visit.guestEnd) == "function" then
        Visit.guestEnd(pending, outcome or "cancelled", nil, hours)
    else
        Visit.leave(pending, outcome or "cancelled", nil, hours)
    end
    return true
end

-- A-Life settled their visit: ours closes with its outcome (fled: why they ran; all of them dead: "killed").
function V.closeAlife(visit, hours, players, outcome)
    if type(visit) ~= "table" or visit.phase == "closed" or S.data().visits[visit.id] ~= visit then return false end
    local killed = 0
    for _, member in ipairs(visit.members) do if member.dead then killed = killed + 1 end end
    local reason = (visit.phase == "fled" and visit.leftReason) or visit.stopReason or (#visit.members == 0 and "no_show")
        or tostring(outcome or "left")
    -- a refugee party A-Life let stay out its time ("ignored") gave up: News says so (refugeesLeft "time")
    if visit.kind == "refugees" and visit.stopReason == nil and (tostring(outcome) == "ignored" or reason == "no_show") then reason = "time" end
    if #visit.members > 0 and killed == #visit.members then
        reason = "killed"
        V.tell(visit, players or V.players(), "IGUI_ALJ_Traders_AllDead", visit.faction, tostring((J.BaseAreas.base(visit.baseId) or {}).name or visit.baseId))
    end
    pcall(V.unstampAlife, visit)
    if #visit.members == 0 and Goods.isTrader(visit.kind) then
        J.log(string.format("traders: %s never came to %s: A-Life settled its visit as %s (%s); last held back by: %s", visit.id, tostring(visit.baseId),
            tostring(outcome), tostring(visit.alifeReason or "no reason given"), tostring(visit.alifeWhy or "nothing")))
        V.uncount(visit)
        -- (they were told the traders were coming, and none came: for whatever reason it ended, a raid or the base gone too)
        if visit.toldComing ~= false then
            local base = J.BaseAreas.base(visit.baseId)
            V.tell(visit, players or V.players(), "IGUI_ALJ_Traders_TurnedBack", tostring(base and (base.name or base.id) or visit.baseId))
        end
    end
    V.close(visit, hours or J.worldHours(), reason)
    return true
end

-- Their records read: one dead (its record, or its body in the world) falls (V.died); one provoked or held up sends them
-- running and bans the base (V.flee).
function V.scanAlife(visit, hours, players)
    local reg = alife("ActorRegistry")
    local Visit = alife("SafehouseVisit")
    for i, member in ipairs(visit.members) do
        local record = (not member.dead and not member.gone and reg) and reg.read(member.uid) or nil
        local shell
        if record ~= nil and record.lifecycle ~= "dead" and Visit ~= nil and type(Visit.shell) == "function" then
            local okShell, s = pcall(Visit.shell, member.uid)
            local _, dead = J.call(okShell and s or nil, "isDead")
            if dead == true then shell = s end
        end
        if shell ~= nil then
            local _, x = J.call(shell, "getX")
            local _, y = J.call(shell, "getY")
            local _, z = J.call(shell, "getZ")
            V.died(visit, i, tonumber(x), tonumber(y), tonumber(z) or 0)
        elseif record ~= nil and record.lifecycle == "dead" then
            local x, y = J.xy(record.worldPosition)
            V.died(visit, i, x, y, type(record.worldPosition) == "table" and record.worldPosition.z or 0)
        elseif record ~= nil then
            local m = type(record.memory) == "table" and record.memory or {}
            if visit.phase ~= "fled" and type(m.hostileToPlayerKeys) == "table" then   -- provoked (a refused hold-up, a fight)
                for key, on in pairs(m.hostileToPlayerKeys) do
                    if on == true and visit.phase ~= "fled" then V.flee(visit, hours, players, key, "provoked") end
                end
            end
            if m.jimmySurrender ~= nil and visit.phase ~= "fled" then
                V.flee(visit, hours, players, type(m.jimmySurrender) == "table" and m.jimmySurrender.by or nil, "held_up")
            end
        end
    end
end

-- Where the party's spokesperson stands (their body, else the record): the ask is said from there.
local function spokespersonSpot(visit, reg)
    for _, member in ipairs(visit.members) do
        local record = (not member.dead and not member.gone and reg) and reg.read(member.uid) or nil
        if record ~= nil then
            local x, y = V.livePosition(record)
            if x ~= nil then return { x = x, y = y } end
        end
    end
    return nil
end

-- A load settled the visit without us (D.walkOff): the party is ours still, so they walk off as the walk-up does
-- (V.depart: one on screen is stored away from the players, a stored one removed). True once all of them are gone.
function V.walkOffAlife(visit, hours, players)
    local reg = alife("ActorRegistry")
    local left = true
    for _, member in ipairs(visit.members) do
        if not member.dead and not member.gone then
            local record = (reg and reg.read(member.uid)) or nil
            if not V.depart(visit, member, record, players, hours) then left = false end
        end
    end
    return left
end

-- Once a game minute (V.tick): our visit kept in step with A-Life's.
function V.stepAlife(visit, hours, players, now)
    local pending, house = V.pendingOf(visit)
    if visit.alifeSettledHours ~= nil and (pending == nil or pending.resolved == true) then
        V.scanAlife(visit, hours, players)
        if hours - visit.alifeSettledHours < V.C.alifeGraceHours then return false end
        if visit.alifeWalkOff == true and not V.walkOffAlife(visit, hours, players) then return false end
        return V.closeAlife(visit, hours, players, visit.alifeOutcome or "lost")
    end
    if pending == nil or pending.resolved == true then return V.closeAlife(visit, hours, players, visit.alifeOutcome or "lost") end
    if #visit.members == 0 then
        local wait = pending.wait or (house and house.lastVisitWhy)
        if wait ~= nil then visit.alifeWhy = tostring(wait) end
    end
    V.alifeUnderWay(visit, pending, players)
    if type(pending.uids) == "table" and #visit.members == 0 then V.alifeAdmitted(visit, pending) end
    local reg = alife("ActorRegistry")
    V.scanAlife(visit, hours, players)
    local phase = D.phases[tostring(pending.state)] or visit.phase
    if visit.phase ~= "fled" and visit.phase ~= phase then
        if (phase == "waiting" or phase == "inside") and visit.arrivedHours == nil then
            visit.arrivedHours = hours
            V.metrics.arrived = V.metrics.arrived + 1
            local base = J.BaseAreas.base(visit.baseId)
            local baseName = tostring(base and (base.name or base.id) or visit.baseId)
            if visit.kind == "refugees" then
                -- they knock and wait Refugees_StayHours from here (A-Life's own door wait is shorter)
                pending.untilHours = math.max(tonumber(pending.untilHours) or 0, hours + refugeeStay())
                J.emit("refugeesArrived", { baseId = visit.baseId, visitId = visit.id, faction = visit.faction, baseName = baseName })
            else
                V.tell(visit, players, "IGUI_ALJ_Traders_AtDoor", visit.faction, "IGUI_ALJ_Traders_Archetype_" .. tostring(visit.archetype), baseName)
                J.emit("traderArrived", { baseId = visit.baseId, visitId = visit.id, faction = visit.faction, archetype = visit.archetype, kind = visit.kind })
            end
        end
        V.setPhase(visit, phase, hours, phase == "leaving" and tostring(pending.outcome or "left") or nil)
    end
    visit.untilHours = tonumber(visit.phase == "inside" and pending.guestUntil or pending.untilHours) or visit.untilHours
    -- Refugees at the door: the managers who come within range hear they're there, once each (News), and the spokesperson
    -- asks to be let in (V.ask keeps its own once-per-manager memory; the ask is said from the spokesperson's place)
    if visit.kind == "refugees" and visit.phase == "waiting" then
        V.announce(visit, players)
        pcall(V.ask, visit, players, now, spokespersonSpot(visit, reg))
    end
    if visit.phase == "waiting" or visit.phase == "inside" or visit.phase == "arriving" then
        -- Switched off, trading off, or the base is gone: they head off.
        -- (refugees: their option and residents, not the traders' or hand gifts)
        local off
        if visit.kind == "refugees" then off = not (J.enabled("refugees") and J.enabled("residents"))
        else off = not J.enabled("traders") or not J.enabled("hand_gifts") end
        local why = (off and "off") or (J.BaseAreas.base(visit.baseId) == nil and "base_gone") or nil
        if why ~= nil then
            visit.stopReason = visit.stopReason or why
            pcall(V.endAlife, visit, visit.trades and visit.trades > 0 and "fair_trade" or "cancelled")
        elseif visit.phase == "waiting" then
            -- Sold out at the door: they pack up soon after.
            if Goods.isTrader(visit.kind) and S.left(visit) <= 0 then visit.soldOutHours = visit.soldOutHours or hours else visit.soldOutHours = nil end
            if visit.soldOutHours and hours - visit.soldOutHours >= V.C.soldOutLeaveHours then
                visit.stopReason = visit.stopReason or "sold_out"
                pcall(V.endAlife, visit, "fair_trade")
            end
        end
    end
    for _, member in ipairs(visit.members) do
        local record = (not member.dead and not member.gone and reg) and reg.read(member.uid) or nil
        if record ~= nil and record.lifecycle ~= "dead" then V.stampAlife(visit, member, record) end
    end
    return house ~= nil
end

-- Turned away at the door: A-Life's leave, "refused" (no deed). Visits.lua has set our visit leaving already.
J.on("refugeesTurnedAway", function(e)
    if not J.isAuthority() or type(e) ~= "table" then return end
    local visit = S.data().visits[e.visitId]
    if visit == nil or visit.via ~= "alife" then return end
    local pending = V.pendingOf(visit)
    local Visit = alife("SafehouseVisit")
    if pending == nil or pending.resolved == true or Visit == nil or type(Visit.leave) ~= "function" then return end
    local ok, err = pcall(Visit.leave, pending, "refused", e.by, alifeNow(alife("SafehouseDirector"), nil))
    if not ok then J.log("traders: sending " .. tostring(visit.id) .. " off at the door failed: " .. tostring(err)) end
end)

-- A trade with them: A-Life's own word for how the visit went (fair_trade, its house reputation deed when they leave),
-- and a little longer at the door so they don't walk off mid-deal.
J.on("traderTraded", function(e)
    if type(e) ~= "table" or not J.isAuthority() then return end
    local visit = S.visit(e.visitId)
    if visit == nil or visit.via ~= "alife" then return end
    local pending = V.pendingOf(visit)
    if pending == nil or pending.resolved == true then return end
    pending.completedOutcome, pending.completedBy = "fair_trade", e.key
    local now = alifeNow(alife("SafehouseDirector"), nil)
    if pending.state == "at_door" or pending.state == "talking" then
        pending.untilHours = math.max(tonumber(pending.untilHours) or now, now + V.C.tradeDelayHours)
    end
end)

-- ---------------------------------------------------------------- the door
-- The door choices for one of ours: A-Life's single swap out, our Trade window in. Through a shut door only the talk
-- (who, what they want, search, invite, send off): "Let's trade" once they're face to face (the door open and them in
-- reach, or the player stepped out to them: S.doorShut) or let in.
function V.doorChoices(choices, pending, uid, player)
    if type(choices) ~= "table" or type(pending) ~= "table" or pending.jimmyVisit == nil then return choices end
    for intent in pairs(D.alifeTrade) do choices[intent] = nil end
    local visit = S.visit(pending.jimmyVisit)
    local state = tostring(pending.state)
    if visit ~= nil and visit.kind == "refugees" then
        -- take them in or turn them away at the door; rude leave is a deed of A-Life's, so it's hidden
        choices.DOOR_LEAVE_RUDE = nil
        if visit.phase ~= "fled" and (state == "at_door" or state == "talking") then choices[D.join], choices[D.away] = true, true end
        return choices
    end
    if visit == nil or visit.phase == "fled" or not J.enabled("hand_gifts") then return choices end
    if state == "invited" or state == "inside" then
        choices[D.choice] = true
    elseif (state == "at_door" or state == "talking") and player ~= nil and not S.doorShut(player, uid) then
        choices[D.choice] = true
    end
    return choices
end

-- "You can stay with us." / "Sorry, we can't take anyone." at the door: the refugee answer (RefugeeJoin.lua, which settles
-- and emits). Returns ok and the refugee's line.
function V.refugeeDoor(player, uid, yes)
    local RJ = J.RefugeeJoin
    if RJ == nil or type(RJ.answer) ~= "function" then return false, "unavailable" end
    -- face to face only, as "Let's trade." (V.doorTrade): a forged command from further off is refused with the far line
    local Visit = alife("SafehouseVisit")
    local okPeer, listener = pcall(function() return Visit.doorPeer(player, uid) end)
    if not okPeer or listener == nil then
        if type(RJ.refuse) == "function" then RJ.refuse(player, "far") end
        return false, "far"
    end
    local ok, done, _, line = pcall(RJ.answer, player, uid, yes)
    if not ok then J.log("traders: refugee door answer failed: " .. tostring(done)) return false, "unavailable" end
    return done == true, line
end

-- Taken in at the door: A-Life's visit is settled by us as "jimmy_joined", which clears the visit and the guests' marks but
-- retires nobody (its retire is for visitors only, and the new residents aren't). Called by Visits.lua before our visit
-- closes "joined" (so the outcome reads as ours); its settle wrap then closes ours. Never V.endAlife(..., now): that retires.
function V.alifeJoined(visit, e)
    local Visit = alife("SafehouseVisit")
    local pending, house = V.pendingOf(visit)
    if Visit == nil or type(Visit.settle) ~= "function" or pending == nil or pending.resolved == true then return false end
    visit.stopReason = visit.stopReason or "joined"
    -- Settling asks A-Life's visitor director to release our person (releasePerson, because pending.person is a table), which
    -- would retire every uid of a visitor-only faction. Its Visitors.release returns 0 at once when person.released is set
    -- (ALifeVisitorDirector.lua:606): the new residents are never its visitors, so nothing of theirs is retired.
    if type(pending.person) == "table" then pending.person.released = true end
    local now = alifeNow(alife("SafehouseDirector"), nil)
    return Visit.settle(house, pending, "jimmy_joined", type(e) == "table" and e.by or nil, now, "jimmy_joined") == true
end

-- "Let's trade" at the door: our Trade window opens (HandGifts, on traderDoorTrade), and they say so.
function V.doorTrade(player, uid)
    local Visit = alife("SafehouseVisit")
    if Visit == nil or type(Visit.doorPeer) ~= "function" then return false, "trade_unavailable" end
    local listener, pending = Visit.doorPeer(player, uid)
    if listener == nil then return false, "not_door_peer" end
    local visit = type(pending) == "table" and pending.jimmyVisit ~= nil and S.visit(pending.jimmyVisit) or nil
    if visit == nil or visit.phase == "fled" or not J.enabled("hand_gifts") then return false, "trade_unavailable" end
    if type(Visit.hostile) == "function" and Visit.hostile(listener.record, player) ~= false then return false, "visitor_hostile" end
    -- (a choice list sent before the door shut again, or the prompt's Trade button a moment late: a word, no window)
    if S.doorShut(player, uid) then return true, J.t("IGUI_ALJ_Traders_OpenUp") end
    local guest = type(Visit.guestState) == "function" and Visit.guestState(pending)
    if not guest and type(Visit.talking) == "function" then Visit.talking(pending) end
    J.emit("traderDoorTrade", { player = player, uid = uid, visitId = visit.id })
    local lines = J.lines("IGUI_ALJ_Traders_Welcome")
    if #lines == 0 then return true, "" end
    return true, lines[math.floor(J.hash01(tostring(uid) .. ":" .. tostring(J.nowMs())) * #lines) + 1]
end

-- A-Life's trader row lets traders in as guests (its own too): Traders_StayHours inside. The stay ends "ignored", which
-- its leave swaps for the visit's completed outcome (fair_trade once something was traded); a deed outcome here would be
-- a house deed for every trader let in. Left alone if A-Life's row has a guest rule of its own.
function V.guestRow()
    local ev = alife("SafehouseEvents")
    if ev == nil or type(ev.row) ~= "function" then return false end
    local ok, row = pcall(ev.row, "trader")
    if not ok or type(row) ~= "table" then return false end
    if row.guest ~= nil and not (type(row.guest) == "table" and row.guest.jimmy == true) then return false end
    row.guest = { hours = math.max(1, num("StayHours", 6)), outcome = "ignored", jimmy = true }
    return true
end

J.addInstaller("traders_door", function()
    if not J.isAuthority() then return J.NOTHING_TO_INSTALL end
    local function ours(pending) return type(pending) == "table" and pending.jimmyVisit ~= nil end
    -- its readiness check for ours asks the trader row as ours (V.forOurs)
    J.wrap("traders_door", "ProjectALife.SafehouseVisit", "eventReady", function(original)
        return function(house, pending, ...)
            if not ours(pending) then return original(house, pending, ...) end
            local ready, why = V.forOursCall(original, house, pending, ...)
            if ready == nil and why == "error" then return false, "jimmy_error" end
            return ready, why
        end
    end)
    -- its compose casts a visitor person of its own before it makes a visit, and refuses without one; for ours (V.ourCast,
    -- set only around our compose) the cast is our people, which it attaches and we keep
    J.wrap("traders_door", "ProjectALife.SafehouseDirector", "composePerson", function(original)
        return function(house, row, pick, now, ...)
            if V.forOurs and type(V.ourCast) == "table" then return V.ourCast end
            return original(house, row, pick, now, ...)
        end
    end)
    J.wrap("traders_door", "ProjectALife.SafehouseVisit", "admit", function(original)
        return function(house, pending, uids, now, ...)
            local admitted, why = original(house, pending, uids, now, ...)
            if admitted == true and ours(pending) then
                local visit = S.visit(pending.jimmyVisit)
                if visit ~= nil then pcall(V.alifeAdmitted, visit, pending) end
            end
            return admitted, why
        end
    end)
    J.wrap("traders_door", "ProjectALife.SafehouseVisit", "settle", function(original)
        return function(house, pending, outcome, by, now, reason, ...)
            local settled = original(house, pending, outcome, by, now, reason, ...)
            if settled == true and ours(pending) then
                local visit = S.visit(pending.jimmyVisit)
                if visit ~= nil then
                    visit.alifeOutcome = tostring(outcome)
                    visit.alifeReason = tostring(reason or outcome)
                    if visit.alifeWhy == nil and (pending.wait ~= nil or (house and house.lastVisitWhy ~= nil)) then
                        visit.alifeWhy = tostring(pending.wait or house.lastVisitWhy)
                    end
                    if type(pending.uids) == "table" and #visit.members == 0 then pcall(V.alifeAdmitted, visit, pending) end
                    local hours, players = J.worldHours(), V.players()
                    local okScan, errScan = pcall(V.scanAlife, visit, hours, players)
                    if not okScan then J.log("traders: reading " .. tostring(visit.id) .. " failed: " .. tostring(errScan)) end
                    if visit.phase ~= "fled" and #visit.members > 0 and (D.trouble[tostring(reason)] or D.trouble[tostring(outcome)]) then
                        visit.alifeSettledHours = hours   -- (V.stepAlife closes it after V.C.alifeGraceHours)
                        V.setPhase(visit, "leaving", hours, tostring(outcome))
                    elseif visit.phase ~= "fled" and #visit.members > 0 and D.walkOff[tostring(reason)] == true then
                        visit.alifeSettledHours, visit.alifeWalkOff = hours, true   -- (V.stepAlife walks them off, then closes)
                        V.setPhase(visit, "leaving", hours, tostring(reason))
                    else
                        local ok, err = pcall(V.closeAlife, visit, hours, players, outcome)
                        if not ok then J.log("traders: closing " .. tostring(visit.id) .. " failed: " .. tostring(err)) end
                    end
                end
            end
            return settled
        end
    end)
    J.wrap("traders_door", "ProjectALife.SafehouseVisit", "choices", function(original)
        return function(uid, player, ...)
            local choices = original(uid, player, ...)
            local Visit = alife("SafehouseVisit")
            local ok, pending = pcall(Visit.live, uid)
            if ok and ours(pending) then
                local okC, out = pcall(V.doorChoices, choices, pending, uid, player)
                if okC then return out end
            end
            return choices
        end
    end)
    J.wrap("traders_door", "ProjectALife.SafehouseVisit", "handles", function(original)
        return function(intent, record, ...)
            if intent == D.choice or intent == D.join or intent == D.away then
                local ok, pending = pcall(alife("SafehouseVisit").live, type(record) == "table" and record.uid or nil)
                return ok and ours(pending)
            end
            return original(intent, record, ...)
        end
    end)
    J.wrap("traders_door", "ProjectALife.SafehouseVisit", "choose", function(original)
        return function(player, uid, intent, ...)
            if intent == D.join or intent == D.away then return V.refugeeDoor(player, uid, intent == D.join) end
            if intent == "DOOR_LEAVE_RUDE" then
                -- a forged command still reaches here: a rude leave on our row would earn A-Life's rude_no deed
                local Visit = alife("SafehouseVisit")
                local okL, pending = pcall(function() return Visit.live(uid) end)
                if okL and type(pending) == "table" and pending.event == V.refugeeRowId then return false, "invalid_choice" end
            end
            if intent ~= D.choice then return original(player, uid, intent, ...) end
            local ok, done, words = pcall(V.doorTrade, player, uid)
            if not ok then J.log("traders: door trade failed: " .. tostring(done)) return false, "trade_unavailable" end
            return done, words
        end
    end)
    if J.enabled("traders") and not V.guestRow() then J.log("traders: A-Life's trader row has a guest rule of its own; left as it is") end
    V.registerRefugeeRow()
end)

return V
