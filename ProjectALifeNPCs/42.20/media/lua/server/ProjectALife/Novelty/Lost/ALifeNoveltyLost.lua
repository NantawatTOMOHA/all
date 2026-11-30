require "ProjectALife/Novelty/Core/ALifeNoveltyHub"
require "ProjectALife/Novelty/Lost/ALifeNoveltyLostData"

ProjectALife = ProjectALife or {}

local Novelty = ProjectALife.Novelty
local World = ProjectALife.NoveltyWorld
local Hub = ProjectALife.NoveltyHub

local Lost = {
    id = "lost",
    recent = {},
    metrics = { offered = 0, returned = 0, expired = 0, refused = 0, refusedBy = {}, checks = 0 },
}
ProjectALife.NoveltyLost = Lost
Novelty.register("lost", Lost)

function Lost.num(name) return Novelty.number("lost", name, 0) end

function Lost.slot()
    local slot = Hub.slot("lost")
    if type(slot.active) ~= "table" then slot.active = {} end
    if type(slot.last) ~= "table" then slot.last = {} end
    slot.seq = tonumber(slot.seq) or 0
    return slot
end

function Lost.reset()
    Lost.recent = {}
    Lost.metrics = { offered = 0, returned = 0, expired = 0, refused = 0, refusedBy = {}, checks = 0 }
end

function Lost.refuse(reason)
    local m = Lost.metrics
    m.refused = m.refused + 1
    m.refusedBy[reason] = (m.refusedBy[reason] or 0) + 1
    return nil, reason
end

function Lost.walkNeeded()
    return Novelty.count(Lost.slot().active) > 0
end

function Lost.tierOk(entry, factionId)
    local tiers = ProjectALife.NoveltyData.lost.tiers
    local rank = tiers[World.tier(entry.player, factionId)] or 1
    return rank >= Lost.num("minTier")
end

function Lost.offer(entry, hours, force)
    local data = ProjectALife.NoveltyData.lost
    local slot = Lost.slot()
    if slot.active[entry.key] ~= nil then return Lost.refuse("active") end
    local names = ProjectALife.Names
    local bodies = World.bodies(entry, Lost.num("listenTiles"))
    local body
    for index = 1, #bodies do
        local candidate = bodies[index]
        local named = names ~= nil and names.of(candidate.record) or nil
        if named ~= nil and not World.devHidden(candidate.record, entry.player)
                and World.friendly(candidate) and World.sees(entry.player, candidate.shell)
                and (force or Lost.tierOk(entry, candidate.factionId)) then
            body = candidate
            body.name = named
            break
        end
    end
    if body == nil then return Lost.refuse("no_giver") end
    local spot = World.spot(entry, Lost.num("spotMin"), Lost.num("spotMax"), World.random() < 0.5)
        or World.spot(entry, Lost.num("spotMin"), Lost.num("spotMax"), false)
    if spot == nil then return Lost.refuse("no_spot") end
    local thing = data.things[math.floor(World.random() * #data.things) + 1] or data.things[1]
    slot.seq = slot.seq + 1
    local id = "pl" .. tostring(slot.seq) .. "_" .. tostring(math.floor(hours))
    local label = Novelty.text(data.itemName, { name = body.name, thing = Novelty.text(thing.thing) })
    local handle = World.place(spot, thing.type, label, { PALId = id }, id)
    if handle == nil then return Lost.refuse("place_failed") end
    local row = { id = id, uid = body.uid, factionId = body.factionId or "", name = body.name, thing = thing.thing,
        handle = handle, hours = hours, x = spot.x, y = spot.y }
    slot.active[entry.key] = row
    slot.last[entry.key] = hours
    local where = Novelty.where(spot.x, spot.y, entry.x, entry.y)
    local ask = Novelty.pickFresh(data.ask, World.random, Lost.recent, 2)
    World.say(body.shell, Novelty.text(ask, { thing = Novelty.text(thing.thing), where = where }))
    World.card(entry.player, Novelty.card("lost", Novelty.text(data.cards.offer),
        Novelty.text(data.cards.offerText, { name = body.name, thing = Novelty.text(thing.thing), where = where }),
        { label = Novelty.text(data.cards.label), tone = "warn", icon = "task", key = "novelty:" .. id }))
    Lost.metrics.offered = Lost.metrics.offered + 1
    Hub.touch()
    return row
end

function Lost.complete(entry, row, body, item)
    local data = ProjectALife.NoveltyData.lost
    World.take(entry.player, item)
    local total = 0
    for index = 1, #data.reward do total = total + data.reward[index][2] end
    local give = {}
    for _ = 1, data.rewardRolls do
        local pick = World.random() * total
        for index = 1, #data.reward do
            pick = pick - data.reward[index][2]
            if pick <= 0 then give[#give + 1] = { data.reward[index][1], 1 } break end
        end
    end
    World.give(entry.player, give)
    World.deed(entry.player, row.factionId, data.numbers.deed, "novelty_lost:" .. row.id, row.uid)
    local thanks = Novelty.pickFresh(data.thanks, World.random, Lost.recent, 2)
    World.say(body.shell, Novelty.text(thanks))
    World.card(entry.player, Novelty.card("lost", Novelty.text(data.cards.done),
        Novelty.text(data.cards.doneText, { name = row.name, thing = Novelty.text(row.thing) }),
        { label = Novelty.text(data.cards.label), tone = "good", icon = "check", key = "novelty:" .. row.id .. ":done" }))
    local rumors = ProjectALife.NoveltyRumors
    if rumors ~= nil and Novelty.enabled("rumors") then
        rumors.add("returned", { factionId = row.factionId, faction = World.factionLabel(row.factionId), name = row.name,
            x = entry.x, y = entry.y }, World.hours())
    end
    Hub.release(row.handle)
    Lost.slot().active[entry.key] = nil
    Lost.metrics.returned = Lost.metrics.returned + 1
    Hub.touch()
    return true
end

function Lost.walk(ctx)
    local slot = Lost.slot()
    for _, entry in ipairs(ctx.players) do
        local row = slot.active[entry.key]
        if row ~= nil then
            Lost.metrics.checks = Lost.metrics.checks + 1
            local bodies = World.bodies(entry, Lost.num("handTiles"))
            local body
            for index = 1, #bodies do
                if bodies[index].uid == row.uid then body = bodies[index] break end
            end
            if body ~= nil then
                local item = World.findCarried(entry.player, row.id)
                if item ~= nil then Lost.complete(entry, row, body, item) end
            end
        end
    end
end

function Lost.hourly(ctx)
    local slot = Lost.slot()
    for key, row in pairs(slot.active) do
        if ctx.hours - row.hours > Lost.num("expireDays") * 24 then
            Hub.release(row.handle)
            slot.active[key] = nil
            Lost.metrics.expired = Lost.metrics.expired + 1
            Hub.touch()
        end
    end
    for _, entry in ipairs(ctx.players) do
        local last = tonumber(slot.last[entry.key]) or -1e9
        if slot.active[entry.key] == nil and ctx.hours - last >= Lost.num("offerEveryHours")
                and World.random() < Lost.num("chance") then
            Lost.offer(entry, ctx.hours, false)
        end
    end
end

function Lost.clean()
    local slot = Lost.slot()
    local count = 0
    for key, row in pairs(slot.active) do
        Hub.release(row.handle)
        slot.active[key] = nil
        count = count + 1
    end
    Hub.touch()
    return count
end

function Lost.admin(action, entry)
    if action == "list" then return true, "Lost requests: " .. Novelty.count(Lost.slot().active) end
    if action == "force" then
        local row, why = Lost.offer(entry, World.hours(), true)
        if row == nil then return false, "Lost request refused: " .. tostring(why) end
        return true, "Lost request: " .. row.name .. " lost " .. row.thing .. " at " .. row.x .. "," .. row.y
    end
    return false, "Unknown lost action"
end

function Lost.qa()
    local m = Lost.metrics
    return "active=" .. Novelty.count(Lost.slot().active) .. " offered=" .. m.offered .. " returned=" .. m.returned
        .. " expired=" .. m.expired .. " checks=" .. m.checks .. " refused=" .. m.refused
end

return Lost
