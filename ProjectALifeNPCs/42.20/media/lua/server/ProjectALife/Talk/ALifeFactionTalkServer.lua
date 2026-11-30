require "ProjectALife/Talk/ALifeFactionTalkData"
require "ProjectALife/Talk/ALifeFactionTalk"
require "ProjectALife/Talk/ALifeTalkTrees"
require "ProjectALife/Talk/ALifeSpeech"
require "ProjectALife/Talk/ALifeTalk"
require "ProjectALife/Talk/ALifeTalkOrders"
require "ProjectALife/Talk/ALifeTalkQuestions"
require "ProjectALife/Talk/ALifeTalkAskGroup"
require "ProjectALife/Talk/ALifeTalkSupplies"
require "ProjectALife/Decisions/ALifeNpcOpinion"

ProjectALife = ProjectALife or {}

local FT = ProjectALife.FactionTalk
local Data = ProjectALife.FactionTalkData
local Talk = ProjectALife.Talk
local Orders = ProjectALife.TalkOrders

local S = { metrics = { handled = 0, tips = 0, raidInfo = 0, orders = 0, guards = 0, remembered = 0, greeted = 0, kos = 0, hostile = 0, silent = 0 } }
ProjectALife.FactionTalkServer = S

S.followMs, S.holdMs, S.guardHours = 120000, 300000, 3

function S.hours()
    local opinion = ProjectALife.NpcOpinion
    if opinion ~= nil and type(opinion.hours) == "function" then return opinion.hours() end
    return 0
end

function S.opinionValue(record, player)
    local opinion = ProjectALife.NpcOpinion
    if opinion == nil or type(opinion.valueOf) ~= "function" or type(opinion.enabled) ~= "function" or not opinion.enabled() then return 0 end
    return tonumber((opinion.valueOf(record, player))) or 0
end

function S.hasBadge(player)
    if player == nil or type(player.getInventory) ~= "function" then return false end
    local inventory = player:getInventory()
    if inventory == nil or type(inventory.getFirstTypeRecurse) ~= "function" then return false end
    return inventory:getFirstTypeRecurse(Data.kos.badge.item) ~= nil
end

function S.ctx(record, player, info, context)
    local rows = ProjectALife.TalkOrderRows
    local value = S.opinionValue(record, player)
    local level = math.floor(value / 20)
    if level < 0 then level = 0 elseif level > 5 then level = 5 end
    return { profession = info.profession, group = info.group, register = info.register, stance = type(context) == "table" and context.stance or nil,
        repLevel = level, opinion = value, job = rows ~= nil and rows.jobOf(player) or nil, badge = S.hasBadge(player), player = player }
end

function S.say(record, shell, player, key, vars, context, group)
    local records = FT.recordsFor(key, group)
    if records == nil then return nil end
    local text = Talk.speak(record, shell, player, records, context or {}, vars or {})
    if text == nil then
        S.metrics.silent = S.metrics.silent + 1
    end
    return text
end

function S.write(uid, mutate)
    return Talk.writeMemory(uid, mutate)
end

function S.note(record, player, id, now)
    local key = ProjectALife.Speech.playerKey(player)
    if key == nil then return false end
    local hours = S.hours()
    local written = S.write(record.uid, function(memory)
        local book = type(memory.ftTalk) == "table" and memory.ftTalk or {}
        memory.ftTalk = book
        local row = type(book[key]) == "table" and book[key] or { n = 0, asked = {} }
        book[key] = row
        row.n = (tonumber(row.n) or 0) + 1
        row.at = hours
        row.asked = type(row.asked) == "table" and row.asked or {}
        if id ~= nil then row.asked[id] = hours end
        local count, stale = 0, {}
        for askedId, at in pairs(row.asked) do
            if hours - (tonumber(at) or 0) >= Data.limits.askedHours then stale[#stale + 1] = askedId else count = count + 1 end
        end
        for _, askedId in ipairs(stale) do row.asked[askedId] = nil end
        if count > 16 then row.asked = {} end
    end)
    if written then S.metrics.remembered = S.metrics.remembered + 1 end
    return written
end

function S.book(record, player)
    local key = ProjectALife.Speech.playerKey(player)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local book = memory ~= nil and type(memory.ftTalk) == "table" and memory.ftTalk or nil
    return book ~= nil and key ~= nil and type(book[key]) == "table" and book[key] or nil
end

function S.askedBefore(record, player, id)
    local row = S.book(record, player)
    if row == nil or type(row.asked) ~= "table" then return false end
    local at = tonumber(row.asked[id])
    return at ~= nil and S.hours() - at < Data.limits.askedHours
end

function S.bump(record, player, delta, why)
    if delta == nil or delta == 0 or not FT.enabled("factions2_impact") then return false end
    local opinion = ProjectALife.NpcOpinion
    if opinion == nil or type(opinion.adjust) ~= "function" then return false end
    return opinion.adjust(record, player, delta, why) == true
end

function S.raidFact(player)
    local name = player ~= nil and type(player.getUsername) == "function" and player:getUsername() or nil
    local director = ProjectALife.RaidDirector
    local state = type(director) == "table" and type(director.state) == "table" and director.state or nil
    if state ~= nil and state.factionId ~= nil and (name == nil or state.targetUsername == nil or state.targetUsername == name) then
        return state.factionId
    end
    local persistence = ProjectALife.Persistence
    if persistence == nil or type(persistence.bucket) ~= "function" then return nil end
    local bucket = persistence.bucket("raid", {})
    local scout = type(bucket) == "table" and bucket.scout or nil
    if type(scout) == "table" and (scout.status == "warned" or scout.status == "deployed")
            and (name == nil or scout.targetUsername == nil or scout.targetUsername == name) then
        return scout.factionId
    end
    return nil
end

function S.factionName(factionId)
    local director = ProjectALife.RaidDirector
    if director ~= nil and type(director.factionLabel) == "function" then
        local label = director.factionLabel(factionId)
        if label ~= nil then return label end
    end
    return "a crew from out of town"
end

function S.den(player)
    local rumors, havens = ProjectALife.Rumors, ProjectALife.Havens
    if rumors == nil or type(rumors.den) ~= "function" or type(player.getX) ~= "function" then return nil end
    local den = rumors.den(player:getX(), player:getY())
    if type(den) ~= "table" or tonumber(den.x) == nil then return nil end
    if havens ~= nil and type(havens.sendMarker) == "function" then
        havens.sendMarker(player, { x = math.floor(den.x), y = math.floor(den.y), name = "Crew den" })
    end
    return den
end

function S.finish(row, record, shell, player, ctx, key, vars, delta, why)
    local text = S.say(record, shell, player, key, vars, ctx.speech, ctx.group)
    if text == nil then return nil end
    S.bump(record, player, delta, why)
    if FT.enabled("factions2_impact") then S.note(record, player, row.id) end
    S.metrics.handled = S.metrics.handled + 1
    return text, "answered"
end

S.effects = {}

function S.effects.flavor(row, record, shell, player, ctx)
    return S.finish(row, record, shell, player, ctx, row.id .. ".ok", nil, nil, nil)
end

function S.effects.advice(row, record, shell, player, ctx)
    local fresh = not S.askedBefore(record, player, row.id)
    return S.finish(row, record, shell, player, ctx, row.id .. ".ok", nil, fresh and row.delta or nil, "You asked something they like talking about")
end

function S.effects.unit(row, record, shell, player, ctx)
    local fresh = not S.askedBefore(record, player, row.id)
    local veteran = ctx.job == "military"
    local delta = fresh and (veteran and (row.delta or 1) + 2 or row.delta) or nil
    return S.finish(row, record, shell, player, ctx, row.id .. (veteran and ".vet" or ".ok"), nil, delta, "You share a uniform")
end

function S.effects.raid_info(row, record, shell, player, ctx)
    if not FT.needMet(row.need, ctx) then return S.finish(row, record, shell, player, ctx, "F2_RAID_WARN.cold", nil, nil, nil) end
    local factionId = FT.enabled("factions2_impact") and S.raidFact(player) or nil
    S.metrics.raidInfo = S.metrics.raidInfo + 1
    if factionId == nil then return S.finish(row, record, shell, player, ctx, "F2_RAID_WARN.none", nil, nil, nil) end
    return S.finish(row, record, shell, player, ctx, "F2_RAID_WARN.hit", { faction = S.factionName(factionId) }, 1, "They trusted you with a warning")
end

function S.effects.tip_den(row, record, shell, player, ctx)
    if not FT.needMet(row.need, ctx) then return S.finish(row, record, shell, player, ctx, "F2_RAID_WARN.cold", nil, nil, nil) end
    return S.tipDen(row, record, shell, player, ctx)
end

function S.effects.tip_den_trust(row, record, shell, player, ctx)
    if ctx.repLevel < (row.need and row.need.min or 1) then return S.finish(row, record, shell, player, ctx, "F2_TIP_DEN.none", nil, nil, nil) end
    return S.tipDen(row, record, shell, player, ctx)
end

function S.tipDen(row, record, shell, player, ctx)
    local den = FT.enabled("factions2_impact") and S.den(player) or nil
    if den == nil then return S.finish(row, record, shell, player, ctx, "F2_TIP_DEN.none", nil, nil, nil) end
    S.metrics.tips = S.metrics.tips + 1
    return S.finish(row, record, shell, player, ctx, "F2_TIP_DEN.hit", { where = tostring(den.where or "a house out past the county road") }, 1, "They shared a real tip")
end

function S.effects.alias(row, record, shell, player, ctx, now)
    local supplies = ProjectALife.TalkSupplies
    if supplies == nil or type(supplies.respond) ~= "function" then return nil end
    S.note(record, player, row.id)
    return supplies.respond(record, shell, player, row.alias, now)
end

function S.effects.share(row, record, shell, player, ctx, now)
    local supplies = ProjectALife.TalkSupplies
    if supplies == nil or type(supplies.respond) ~= "function" then return nil end
    local intent = ctx.profession == "medic" and "ASK_MEDS" or "ASK_FOOD"
    S.metrics.orders = S.metrics.orders + 1
    return supplies.respond(record, shell, player, intent, now)
end

function S.crewOf(record, shell)
    if Orders ~= nil and type(Orders.crew) == "function" then return Orders.crew(record, shell) end
    return { { record = record, shell = shell } }
end

function S.refuseOrder(row, record, shell, player, ctx)
    local text = S.say(record, shell, player, row.id .. ".refuse", nil, ctx.speech, ctx.group)
    S.bump(record, player, -1, "You gave them an order they did not like")
    return text, "refused"
end

function S.notCrew(row, record, shell, player, ctx, context)
    if row.crewOnly ~= true then return nil end
    S.metrics.notCrew = (S.metrics.notCrew or 0) + 1
    return S.say(record, shell, player, "F2_ORD.notcrew", nil, context, ctx.group), "refused"
end

function S.ordered(row, record, shell, player, ctx)
    local need = row.need
    if need ~= nil and not FT.needMet(need, ctx) then return false end
    return true
end

function S.effects.follow(row, record, shell, player, ctx, now)
    if not S.ordered(row, record, shell, player, ctx) then return S.refuseOrder(row, record, shell, player, ctx) end
    Orders.followMe(record, shell, player, now)
    S.metrics.orders = S.metrics.orders + 1
    return S.finish(row, record, shell, player, ctx, row.id .. ".ok", nil, nil, nil)
end

function S.effects.hold(row, record, shell, player, ctx, now)
    if not S.ordered(row, record, shell, player, ctx) then return S.refuseOrder(row, record, shell, player, ctx) end
    local key = ProjectALife.Speech.playerKey(player)
    for _, member in ipairs(S.crewOf(record, shell)) do
        Orders.writeOrdered(member.record.uid, { kind = "hold", playerKey = key, untilMs = now + S.holdMs })
    end
    S.metrics.orders = S.metrics.orders + 1
    return S.finish(row, record, shell, player, ctx, row.id .. ".ok", nil, nil, nil)
end

function S.effects.away(row, record, shell, player, ctx, now)
    if ctx.stance ~= "friendly" and ctx.opinion < 0 and FT.roll(50, "away") then return S.refuseOrder(row, record, shell, player, ctx) end
    Orders.sendAway(record, shell, player, now)
    S.metrics.orders = S.metrics.orders + 1
    return S.finish(row, record, shell, player, ctx, row.id .. ".ok", nil, nil, nil)
end

function S.effects.stand(row, record, shell, player, ctx, now)
    local director = ProjectALife.TaskDirector
    for _, member in ipairs(S.crewOf(record, shell)) do
        if type(Orders.endEscort) == "function" then Orders.endEscort(member.record.uid, ProjectALife.Speech.playerKey(player)) end
        Orders.writeOrdered(member.record.uid, nil)
        local held = type(member.record.memory) == "table" and member.record.memory.taskKind or nil
        if held == "order_guard" then
            S.write(member.record.uid, function(memory) memory.taskActivity, memory.taskFrom, memory.taskKind = nil, nil, nil end)
            if director ~= nil and type(director.release) == "function" then director.release(member.record.uid) end
        end
    end
    S.metrics.orders = S.metrics.orders + 1
    return S.finish(row, record, shell, player, ctx, row.id .. ".ok", nil, nil, nil)
end

function S.guardPost(record, shell, player)
    local switch, director, knowledge = ProjectALife.ActivitySwitch, ProjectALife.TaskDirector, ProjectALife.Knowledge
    if switch == nil or director == nil or knowledge == nil or type(player.getX) ~= "function" or type(shell.getX) ~= "function" then return nil, "no_post" end
    local ok, building = pcall(knowledge.buildingNear, math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ()), 14)
    if not ok or building == nil then return nil, "no_building" end
    local here = { x = shell:getX(), y = shell:getY(), z = shell:getZ() }
    local post = switch.manBuilding(record, building, { from = here, taken = director.claimed(),
        accept = function(candidate)
            if type(director.reachable) == "function" and not director.reachable(here, candidate, 0) then return false, "unreachable" end
            return true
        end })
    if post == nil then return nil, "no_post" end
    local task = switch.taskFor("man_building", post, switch.worldHours() + S.guardHours)
    if task == nil then return nil, "no_post" end
    return post, task
end

function S.effects.guard(row, record, shell, player, ctx, now)
    if not S.ordered(row, record, shell, player, ctx) then return S.refuseOrder(row, record, shell, player, ctx) end
    local post, task = S.guardPost(record, shell, player)
    if post == nil then return S.finish(row, record, shell, player, ctx, row.id .. ".no_post", nil, nil, nil) end
    local director = ProjectALife.TaskDirector
    local written = director.write(record.uid, function(memory)
        memory.taskActivity, memory.taskFrom, memory.taskKind = task, "player", "order_guard"
    end)
    if written == nil then return S.finish(row, record, shell, player, ctx, row.id .. ".no_post", nil, nil, nil) end
    director.claim(post, record.uid)
    S.metrics.guards = S.metrics.guards + 1
    S.metrics.orders = S.metrics.orders + 1
    return S.finish(row, record, shell, player, ctx, row.id .. ".ok", nil, nil, nil)
end

function S.hostileTurn(record, shell, player)
    S.metrics.hostile = S.metrics.hostile + 1
    if Orders ~= nil and type(Orders.turnCrew) == "function" then Orders.turnCrew(record, shell, player) end
end

function S.kosRow(kind)
    return function(row, record, shell, player, ctx, now)
        local outcome = FT.kosOutcome(kind, ctx)
        S.metrics.kos = S.metrics.kos + 1
        if outcome.reason == "no_badge" then return S.refuseOrder({ id = row.id }, record, shell, player, ctx) end
        local suffix = outcome.effect
        if outcome.effect == "hostile" then suffix = kind == "badge" and "fail" or "mad" end
        local text = S.say(record, shell, player, row.id .. "." .. suffix, nil, ctx.speech, ctx.group)
        S.bump(record, player, outcome.delta, kind == "badge" and "You showed a badge" or "You claimed you did time")
        if outcome.effect == "hostile" then
            S.hostileTurn(record, shell, player)
            return text, "hostile"
        end
        local key = ProjectALife.Speech.playerKey(player)
        if outcome.effect == "relax" and key ~= nil then Talk.tolerate(record, key, now + 240000) end
        if outcome.effect == "back_off" then Orders.sendAway(record, shell, player, now) end
        S.note(record, player, row.id)
        return text, "answered"
    end
end

S.effects.kos_badge = S.kosRow("badge")
S.effects.kos_didtime = S.kosRow("didtime")

function S.handlerFor(row)
    return function(record, shell, player, context, now)
        local flag = row.tab == "Orders" and "factions2_orders" or "factions2_questions"
        if not FT.enabled(flag) then return nil end
        if row.flag ~= nil and not FT.enabled(row.flag) then return nil end
        if (row.effect == "kos_badge" or row.effect == "kos_didtime") and not FT.enabled("factions2_kos") then return nil end
        local info = FT.info(record)
        local ctx = S.ctx(record, player, info, context)
        if not FT.gate(row, ctx) then return nil end
        if not FT.crewAllows(row, record, player, nil) then return S.notCrew(row, record, shell, player, ctx, context) end
        if row.tree ~= nil and row.need ~= nil and not FT.needMet(row.need, ctx) then return nil end
        ctx.speech = context
        local effect = S.effects[row.effect]
        if effect == nil then return nil end
        return effect(row, record, shell, player, ctx, now)
    end
end

function S.install()
    for _, row in ipairs(Data.rows) do
        Talk.choiceHandlers[row.id] = S.handlerFor(row)
    end
end

S.install()

function S.stateFor(uid, player)
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and type(registry.read) == "function" and registry.read(uid) or nil
    if type(record) ~= "table" then return nil end
    local row = S.book(record, player)
    local asked = {}
    if row ~= nil and type(row.asked) == "table" then
        for id, at in pairs(row.asked) do
            if S.hours() - (tonumber(at) or 0) < Data.limits.askedHours then asked[#asked + 1] = id end
        end
    end
    table.sort(asked)
    local memory = type(record.memory) == "table" and record.memory or {}
    local held = type(memory.orderedTo) == "table" and memory.orderedTo.kind or nil
    if memory.taskKind == "order_guard" then held = "guard" end
    return { asked = asked, order = held, talked = row ~= nil and tonumber(row.n) or 0, profession = FT.info(record).profession }
end

local previousReply = Talk.choiceReply
function Talk.choiceReply(player, payload)
    if type(payload) == "table" and payload.uid ~= nil and FT.enabled("factions2_questions") then
        local state = S.stateFor(tostring(payload.uid), player)
        if state ~= nil then payload.ftState = state end
    end
    return previousReply(player, payload)
end

local previousStep = Orders.memberStep
function Orders.memberStep(actor, shell, context, now)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    local held = memory ~= nil and memory.orderedTo or nil
    if type(held) == "table" and held.kind == "hold" and FT.enabled("factions2_orders") then
        if now >= (tonumber(held.untilMs) or 0) then return nil end
        local player = Orders.playerByKey(held.playerKey)
        if player ~= nil then ProjectALife.Speech.face(shell, player) end
        return { kind = "idle", intent = "ordered_hold", cooldownUntilMs = now + 500 }
    end
    return previousStep(actor, shell, context, now)
end

local previousGreet = Orders.greet
function Orders.greet(record, shell, player, context, now)
    if FT.enabled("factions2_impact") and type(context) == "table" and (context.stance == "friendly" or context.stance == "neutral") then
        local row = S.book(record, player)
        if row ~= nil and (tonumber(row.n) or 0) > 0 and S.hours() - (tonumber(row.at) or -1e9) < 240 and FT.roll(70, "greet") then
            local opinion = ProjectALife.NpcOpinion
            local tone = opinion ~= nil and type(opinion.greetTone) == "function" and opinion.greetTone(record, player) or "plain"
            local key = tone == "warm" and "GREET_AGAIN.warm" or (tone == "cold" and "GREET_AGAIN.cold" or "GREET_AGAIN.same")
            local text = S.say(record, shell, player, key, nil, context, FT.info(record).group)
            if text ~= nil then
                S.metrics.greeted = S.metrics.greeted + 1
                return text
            end
        end
    end
    return previousGreet(record, shell, player, context, now)
end

local Questions = ProjectALife.TalkQuestions
if Questions ~= nil and type(Questions.start) == "function" then
    local previousStart = Questions.start
    function Questions.start(record, shell, player, state, context, now)
        if FT.enabled("factions2_questions") and not FT.canAsk(FT.info(record)) then return nil end
        return previousStart(record, shell, player, state, context, now)
    end
end

return S
