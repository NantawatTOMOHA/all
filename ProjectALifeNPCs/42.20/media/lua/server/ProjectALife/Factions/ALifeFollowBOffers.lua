require "ProjectALife/Factions/ALifeFollowB"
require "ProjectALife/Factions/ALifeFollowBLines"
require "ProjectALife/Talk/ALifeTalkRowHookServer"
require "ProjectALife/Missions/ALifeTaskTalkServer"
require "ProjectALife/Talk/ALifeTalkOrders"

ProjectALife = ProjectALife or {}

local FB = ProjectALife.FollowB
local D = ProjectALife.FollowBData
local Hook = ProjectALife.TalkRowHook
local HS = ProjectALife.TalkRowHookServer
local TS = ProjectALife.TaskTalkServer
local TT = ProjectALife.TaskTalk
local Rules = ProjectALife.TaskRules
local Talk = ProjectALife.Talk
local Orders = ProjectALife.TalkOrders

local O = { active = {}, metrics = { scans = 0, started = 0, delivered = 0, accepted = 0, declined = 0, lapsed = 0, dropped = 0, refused = {} } }
ProjectALife.FollowBOffers = O

function O.refuse(reason)
    O.metrics.refused[reason] = (O.metrics.refused[reason] or 0) + 1
    return nil, reason
end

function O.entry(player)
    return TS.W.entry(player)
end

function O.day()
    return math.floor(FB.hours() / 24)
end

function O.pending(player)
    local entry = O.entry(player)
    local offer = entry ~= nil and entry.fbOffer or nil
    if type(offer) ~= "table" then return nil end
    return offer, entry
end

function O.pendingFor(player, uid)
    local offer, entry = O.pending(player)
    if offer == nil or offer.giver ~= uid then return nil end
    if FB.nowMs() >= (tonumber(offer.untilMs) or 0) then return nil end
    return offer, entry
end

function O.capReached(entry)
    local day = O.day()
    local book = entry.fbDay
    if type(book) ~= "table" or book.day ~= day then return false end
    return (tonumber(book.count) or 0) >= D.offers.dayCap
end

function O.countDay(entry)
    local day = O.day()
    local book = type(entry.fbDay) == "table" and entry.fbDay or nil
    if book == nil or book.day ~= day then book = { day = day, count = 0 } end
    book.count = book.count + 1
    entry.fbDay = book
end

function O.kindFor(uid)
    local kinds = D.offers.kinds
    local pick = Rules.stableRoll("fbkind:" .. tostring(uid) .. ":" .. tostring(O.day()))
    local index = math.floor(pick * #kinds) + 1
    if index > #kinds then index = #kinds end
    return kinds[index]
end

function O.giverOk(record, shell, player)
    if type(record) ~= "table" or record.lifecycle ~= "active" then return false, "not_active" end
    local memory = type(record.memory) == "table" and record.memory or nil
    if memory == nil or type(memory.taskGiver) ~= "table" then return false, "not_giver" end
    if memory.companion ~= nil or memory.taskActivity ~= nil then return false, "busy" end
    local at = tonumber(memory.fbOfferAt)
    if at ~= nil and FB.hours() - at < D.offers.cooldownHours then return false, "cooldown" end
    if O.active[record.uid] ~= nil then return false, "walking" end
    if Talk ~= nil and type(Talk.inCombat) == "function" and Talk.inCombat(record) then return false, "fighting" end
    local stance = Talk ~= nil and type(Talk.stance) == "function" and Talk.stance(record, player) or nil
    if stance ~= "friendly" and stance ~= "neutral" then return false, "stance" end
    local director = ProjectALife.TaskDirector
    if director ~= nil and type(director.alive) == "function" and not director.alive(shell) then return false, "no_shell" end
    return true
end

function O.findGiver(player, px, py, pz)
    local bindings = FB.bindings()
    if bindings == nil then return nil end
    local best, bestD, bestShell = nil, nil, nil
    local seen = 0
    for uid, binding in pairs(bindings) do
        seen = seen + 1
        if seen > D.offers.bindingCap then break end
        local shell = type(binding) == "table" and binding.shell or nil
        local sx, sy, sz = FB.xy(shell)
        if sx ~= nil and math.floor(sz) == math.floor(pz) then
            local dist = FB.flat(px, py, sx, sy)
            if dist <= D.offers.radius and (bestD == nil or dist < bestD) then
                local record = FB.read(uid)
                if O.giverOk(record, shell, player) then best, bestD, bestShell = record, dist, shell end
            end
        end
    end
    return best, bestShell
end

function O.feasible(player)
    local px, py, pz = FB.xy(player)
    if px == nil then return false end
    return TS.W.building(px, py, pz, TT.data.offerSearch) ~= nil
end

function O.consider(player, now)
    local key = TS.W.key(player)
    if key == nil then return O.refuse("no_key") end
    local entry = O.entry(player)
    if entry == nil then return O.refuse("no_entry") end
    if TS.jobOf(player) ~= nil then return O.refuse("has_job") end
    if O.pending(player) ~= nil then return O.refuse("pending") end
    for _, walk in pairs(O.active) do
        if walk.key == key then return O.refuse("walker_out") end
    end
    if O.capReached(entry) then return O.refuse("day_cap") end
    local last = tonumber(entry.fbLastHours)
    if last ~= nil and FB.hours() - last < D.offers.playerGapHours then return O.refuse("player_gap") end
    if Hook.share(HS.score(player)) < D.offers.minShare then return O.refuse("rep_gate") end
    local px, py, pz = FB.xy(player)
    if px == nil then return O.refuse("no_player") end
    local record, shell = O.findGiver(player, px, py, pz)
    if record == nil then return O.refuse("no_giver") end
    if not O.feasible(player) then return O.refuse("no_building") end
    local kind = O.kindFor(record.uid)
    Orders.writeOrdered(record.uid, { kind = "follow", playerKey = key, untilMs = now + D.offers.walkMs })
    FB.write(record.uid, function(memory) memory.fbOfferAt = FB.hours() end)
    O.active[record.uid] = { uid = record.uid, key = key, kind = kind, phase = "walk", untilMs = now + D.offers.walkMs }
    O.metrics.started = O.metrics.started + 1
    return true
end

function O.drop(uid, reason, release)
    local walk = O.active[uid]
    O.active[uid] = nil
    if walk ~= nil and release ~= false then Orders.writeOrdered(uid, nil) end
    if reason == "lapsed" then O.metrics.lapsed = O.metrics.lapsed + 1
    elseif reason ~= nil and reason ~= "resolved" then O.metrics.dropped = O.metrics.dropped + 1 end
    return reason
end

function O.deliver(walk, record, shell, player, now)
    local entry = O.entry(player)
    if entry == nil then return O.drop(walk.uid, "no_entry") end
    local stance = Talk.stance(record, player)
    local ctx = HS.ctx(record, shell, player, { stance = stance })
    ctx.stance = stance
    local text = HS.say(ctx, "FB_OFFER." .. walk.kind)
    if text == nil then return O.drop(walk.uid, "silent") end
    entry.fbOffer = { giver = walk.uid, kind = walk.kind, untilMs = now + D.offers.pendingMs }
    entry.fbLastHours = FB.hours()
    O.countDay(entry)
    local toast = D.toasts.offer
    TS.W.event(player, "new", toast.title, toast.text)
    Orders.writeOrdered(walk.uid, { kind = "hold", playerKey = walk.key, untilMs = now + D.offers.holdMs })
    walk.phase, walk.untilMs = "wait", now + D.offers.pendingMs
    O.metrics.delivered = O.metrics.delivered + 1
    return true
end

function O.advance(now)
    for uid, walk in pairs(O.active) do
        local record = FB.read(uid)
        local shell = type(Talk.shellFor) == "function" and Talk.shellFor(uid) or nil
        local player = Orders.playerByKey(walk.key)
        if record == nil or shell == nil or player == nil then
            O.drop(uid, "gone", false)
        elseif walk.phase == "walk" then
            local px, py = FB.xy(player)
            local sx, sy = FB.xy(shell)
            if now >= walk.untilMs then
                O.drop(uid, "lapsed")
            elseif Talk.inCombat(record) then
                O.drop(uid, "fighting")
            elseif FB.flat(px, py, sx, sy) <= D.offers.meetTiles then
                O.deliver(walk, record, shell, player, now)
            end
        else
            local offer = O.pendingFor(player, uid)
            if offer == nil then
                local entry = O.entry(player)
                if entry ~= nil and type(entry.fbOffer) == "table" and entry.fbOffer.giver == uid then entry.fbOffer = nil end
                O.drop(uid, now >= walk.untilMs and "lapsed" or "resolved")
            end
        end
    end
end

function O.tick(now)
    if not FB.on("followb_offers") or not FB.on("talk2_hook") or not FB.authoritative() then return end
    O.advance(now)
    local count = 0
    for _, player in ipairs(FB.players()) do
        count = count + 1
        if count > 4 then break end
        O.metrics.scans = O.metrics.scans + 1
        O.consider(player, now)
    end
end

function O.gate(ctx, def)
    local offer = O.pendingFor(ctx.player, ctx.record.uid)
    if offer == nil then return false, "no_offer" end
    return true
end

function O.finish(player)
    local offer, entry = O.pending(player)
    if entry ~= nil then entry.fbOffer = nil end
    return offer
end

function O.handleYes(def, record, shell, player, ctx, now)
    local offer = O.pendingFor(player, record.uid)
    if offer == nil then return nil end
    local row = { kind = offer.kind }
    local text, reason = TS.handleOffer(row, record, shell, player, ctx, now)
    O.finish(player)
    O.drop(record.uid, "resolved")
    if TS.jobOf(player) ~= nil then
        O.metrics.accepted = O.metrics.accepted + 1
        FB.write(record.uid, function(memory) memory.fbOfferAt = FB.hours() end)
    end
    return text, reason
end

function O.handleNo(def, record, shell, player, ctx, now)
    local offer = O.pendingFor(player, record.uid)
    if offer == nil then return nil end
    O.finish(player)
    O.drop(record.uid, "resolved")
    O.metrics.declined = O.metrics.declined + 1
    return HS.say(ctx, "FB_OFFER_NO.ok"), "answered"
end

function O.register()
    for index, row in ipairs(D.offerRows) do
        local yes = row.id == "FB_OFFER_YES"
        Hook.register({ id = row.id, text = row.text, impact = row.impact, risk = row.risk, tab = "Personal", priority = index,
            experiment = "followb_offers", group = row.id, cooldownHours = 0, stances = { friendly = true, neutral = true },
            tone = yes and "important" or nil, gate = O.gate,
            handler = yes and O.handleYes or O.handleNo })
    end
end

function O.reset()
    O.active = {}
    O.metrics = { scans = 0, started = 0, delivered = 0, accepted = 0, declined = 0, lapsed = 0, dropped = 0, refused = {} }
end

function O.qaLine()
    local m = O.metrics
    local parts = {}
    for reason, count in pairs(m.refused) do parts[#parts + 1] = reason .. "=" .. tostring(count) end
    table.sort(parts)
    return "[ALIFE-QA] FollowBOffers: started=" .. m.started .. " delivered=" .. m.delivered .. " accepted=" .. m.accepted
        .. " declined=" .. m.declined .. " lapsed=" .. m.lapsed .. " dropped=" .. m.dropped .. " refused{" .. table.concat(parts, ",") .. "}"
end

O.register()
FB.every("offers", D.offers.tickMs, O.tick)

return O
