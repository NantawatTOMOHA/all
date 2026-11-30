require "ProjectALife/Captives/ALifeCaptives"
require "ProjectALife/Talk/ALifeTalkSupplies"
require "ProjectALife/Combat/ALifeHealth"
require "ProjectALife/Core/ALifeMpGate"

ProjectALife = ProjectALife or {}

if ProjectALife.CaptiveCare ~= nil then return ProjectALife.CaptiveCare end

local C = ProjectALife.Captives
local D = ProjectALife.CaptivesData

local Care = { metrics = { fed = 0, refusedFed = 0, missed = 0, treated = 0, escaped = 0 } }
ProjectALife.CaptiveCare = Care

function Care.clamp(value)
    if value < D.mood.min then return D.mood.min end
    if value > D.mood.max then return D.mood.max end
    return value
end

function Care.tierOf(cap)
    local fed = tonumber(cap.fed) or 0
    if fed > D.care.maxTier then return D.care.maxTier end
    if fed < 0 then return 0 end
    return fed
end

function Care.day(hours)
    return math.floor((tonumber(hours) or 0) / D.care.dayHours)
end

function Care.addHealth(shell, fraction)
    local sim = ProjectALife.ShellSimulation
    if sim == nil or shell == nil then return false end
    local maximum = tonumber(sim.maximumFor(shell)) or 0
    local current = tonumber(sim.trueHealth(shell)) or 0
    if maximum <= 0 then return false end
    local target = current + maximum * fraction
    if fraction < 0 then
        target = math.min(current, math.max(maximum * D.care.hpFloor, target))
    else
        target = math.min(maximum, target)
    end
    sim.setHealth(shell, target)
    return true
end

function Care.bump(uid, delta, extra)
    return C.write(uid, function(memory)
        local cap = memory.captive
        if type(cap) ~= "table" then return end
        cap.mood = Care.clamp((tonumber(cap.mood) or 0) + delta)
        if type(extra) == "function" then extra(cap) end
    end)
end

function Care.deed(player, kind, uid, record)
    local personal = ProjectALife.PersonalRep
    local row = D.deeds[kind]
    if personal == nil or row == nil or player == nil or type(personal.onDeed) ~= "function" then return false end
    if type(personal.settings) == "table" and type(personal.settings.deed) == "table" and personal.settings.deed[kind] == nil then
        personal.settings.deed[kind] = row.value
        if type(personal.settings.deedPerDay) == "table" then personal.settings.deedPerDay[kind] = row.perDay end
    end
    local token = "cap:" .. kind .. ":" .. tostring(uid) .. ":" .. tostring(Care.day(C.hours()))
    local ok = pcall(personal.onDeed, kind, C.keyOf(player), record ~= nil and record.factionId or nil, uid, token)
    return ok
end

function Care.found(container, items, depth, out)
    if items == nil or depth > 2 then return end
    local supplies = ProjectALife.TalkSupplies
    local limit = math.min(items:size(), 256) - 1
    for index = 0, limit do
        local item = items:get(index)
        if item ~= nil then
            if out.food == nil and supplies.matches(item, "ASK_FOOD") then out.food = item end
            if out.water == nil and supplies.matches(item, "ASK_WATER") then out.water = item end
            if out.food ~= nil and out.water ~= nil then return end
            if type(instanceof) == "function" and instanceof(item, "InventoryContainer") then
                local inner = item:getInventory()
                if inner ~= nil then Care.found(inner, inner:getItems(), depth + 1, out) end
            end
        end
    end
end

function Care.supplies(player)
    local out = {}
    local inventory = player ~= nil and player:getInventory() or nil
    if inventory == nil then return out end
    Care.found(inventory, inventory:getItems(), 0, out)
    return out
end

function Care.serverSync()
    return type(isServer) == "function" and isServer() == true and ProjectALife.MpGate.row("mpqa_item_sync")
end

function Care.consume(player, food, water)
    local container = food:getContainer() or player:getInventory()
    container:Remove(food)
    if type(isServer) == "function" and isServer() and type(sendRemoveItemFromContainer) == "function" then
        pcall(sendRemoveItemFromContainer, container, food)
    end
    local fluid = water:getFluidContainer()
    local amount = tonumber(fluid:getAmount()) or 0
    local use = math.min(amount, D.care.waterLitres)
    fluid:adjustAmount(amount - use)
    if Care.serverSync() and type(water.syncItemFields) == "function" then pcall(water.syncItemFields, water) end
    return true
end

function Care.feed(player, uid)
    if not C.enabled() or not C.on("hostage_care") then return false, "off" end
    local registry = ProjectALife.ActorRegistry
    local record = registry ~= nil and registry.peek(uid) or nil
    local cap = C.entryOf(record)
    if cap == nil then return false, "not_captive" end
    if not C.ownedBy(cap, player) then return false, "not_mine" end
    local shell = C.shellOf(uid)
    if not C.alive(shell) or not C.reach(player, shell, D.limits.feedReach) then return false, "too_far" end
    local hours = C.hours()
    local last = tonumber(cap.lastFed)
    if last ~= nil and hours - last < D.care.feedGapHours then
        Care.metrics.refusedFed = Care.metrics.refusedFed + 1
        return false, "already_fed"
    end
    local found = Care.supplies(player)
    if found.food == nil and found.water == nil then return false, "no_both" end
    if found.food == nil then return false, "no_food" end
    if found.water == nil then return false, "no_water" end
    Care.consume(player, found.food, found.water)
    C.write(uid, function(memory)
        local held = memory.captive
        if type(held) ~= "table" then return end
        held.lastFed = hours
        held.fed = (tonumber(held.fed) or 0) + 1
        held.missed = 0
        held.mood = Care.clamp((tonumber(held.mood) or 0) + D.care.moodFed)
    end)
    Care.addHealth(shell, D.care.feedHpFraction)
    Care.metrics.fed = Care.metrics.fed + 1
    Care.deed(player, "captive_fed", uid, record)
    C.dirty[cap.owner] = true
    return true, nil
end

function Care.treated(record, shell, player)
    Care.addHealth(shell, D.care.treatHpFraction)
    Care.metrics.treated = Care.metrics.treated + 1
    Care.bump(record.uid, D.care.moodTreated)
    local cap = C.entryOf(record)
    if cap ~= nil then C.dirty[cap.owner] = true end
end

function Care.step(uid, record, shell, now)
    if not C.on("hostage_care") then return false end
    local cap = C.entryOf(record)
    if cap == nil then return false end
    local hours = C.hours()
    local last = tonumber(cap.lastFed) or tonumber(cap.since) or hours
    local late = hours - last - D.care.graceHours
    local missedNow = 0
    if late > 0 then missedNow = math.floor(late / D.care.dayHours) + 1 end
    local before = tonumber(cap.missed) or 0
    if missedNow <= before then return false end
    local added = missedNow - before
    C.write(uid, function(memory)
        local held = memory.captive
        if type(held) ~= "table" then return end
        held.missed = missedNow
        held.mood = Care.clamp((tonumber(held.mood) or 0) + D.care.moodMissed * added)
        held.fed = math.max(0, (tonumber(held.fed) or 0) - added)
    end)
    Care.addHealth(shell, -D.care.missedHpFraction * added)
    Care.metrics.missed = Care.metrics.missed + added
    C.dirty[cap.owner] = true
    local player = C.playerByKey(cap.owner)
    if player ~= nil then C.send(player, "captiveResult", { act = "hungry", uid = uid, ok = false, reason = "hungry", missed = missedNow }) end
    if missedNow >= D.care.escapeMissedDays then
        Care.metrics.escaped = Care.metrics.escaped + 1
        C.release(uid, "escaped")
        Care.deed(player, "captive_starved", uid, record)
        if player ~= nil then C.send(player, "captiveResult", { act = "escaped", uid = uid, ok = false, reason = "escaped" }) end
    end
    return true
end

local Health = ProjectALife.Health
if Health ~= nil and type(Health.treatBy) == "function" then
    local previousTreat = Health.treatBy
    function Health.treatBy(player, record, shell, data, list, wanted)
        local reason = previousTreat(player, record, shell, data, list, wanted)
        if not C.holds(record) or not C.on("hostage_noregen") then return reason end
        if reason == nil then
            Care.treated(record, shell, player)
            return nil
        end
        if reason ~= "not_needed" then return reason end
        local ratio = C.healthRatio(shell)
        if ratio == nil or ratio > 0.9 then return reason end
        local item = Health.kitOf(player, type(wanted) == "string" and wanted or nil)
        if item == nil then return "no_kit" end
        Health.useKit(player, item)
        Care.treated(record, shell, player)
        return nil
    end
end

return Care
