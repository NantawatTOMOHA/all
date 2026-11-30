require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Behaviours/ALifeInjuryRules"
require "ProjectALife/Behaviours/ALifeInjuredData"
require "ProjectALife/Combat/ALifeHealth"
require "ProjectALife/Combat/ALifeInjury"
require "ProjectALife/Combat/ALifeInjuryAid"
require "ProjectALife/Talk/ALifeSpeech"

ProjectALife = ProjectALife or {}

if ProjectALife.Injured ~= nil then return ProjectALife.Injured end

local D = ProjectALife.InjuredData
local Rules = ProjectALife.InjuryRules
local Injury = ProjectALife.Injury
local Aid = ProjectALife.InjuryAid
local Health = ProjectALife.Health

local I = {
    lastAt = setmetatable({}, { __mode = "k" }),
    holds = {},
    handlers = {},
    metrics = { acts = 0, refused = 0, aided = 0, splinted = 0, comforted = 0, stories = 0, searched = 0, mercy = 0,
        left = 0, bledOut = 0, begged = 0, yielded = 0, cursed = 0, desperate = 0, rewards = 0, tips = 0, marked = 0,
        faults = 0 },
}
ProjectALife.Injured = I

do
    local speech = ProjectALife.Speech
    if type(speech) == "table" and type(speech.downedEvents) == "table" then
        for _, event in ipairs(D.events) do speech.downedEvents[event] = true end
    end
end

function I.on()
    return D.on()
end

function I.keyOf(player)
    local reputation = ProjectALife.Reputation
    if player == nil or reputation == nil or type(reputation.playerKey) ~= "function" then return nil end
    local ok, key = pcall(reputation.playerKey, player)
    if ok then return key end
    return nil
end

function I.inventoryOf(player)
    if player == nil or type(player.getInventory) ~= "function" then return nil end
    local ok, inventory = pcall(player.getInventory, player)
    if ok then return inventory end
    return nil
end

function I.later(delayMs, fn)
    local talk = ProjectALife.Talk
    if talk ~= nil and type(talk.later) == "function" then return talk.later(delayMs, fn) end
    return fn()
end

function I.say(shell, data, event, player)
    return Injury.say(shell, data, event, player)
end

function I.stance(record, player)
    return Aid.stanceOf(record, player)
end

function I.downIn(record, data)
    local memory = type(record) == "table" and record.memory or nil
    local held = type(memory) == "table" and memory.injury or nil
    if type(held) == "table" and held.s == "down" then return true end
    return type(data) == "table" and data.ProjectALifeInjured == "down"
end

function I.patient(player, uid)
    if player == nil or type(uid) ~= "string" or uid == "" or #uid > 64 then return nil, nil, nil, "unavailable" end
    if not Rules.flag("Injury_Enabled", true) or not Injury.multiplayerAllowed() then return nil, nil, nil, "off" end
    local shell = Injury.shellOf(uid)
    local data = Injury.dataOf(shell)
    if shell == nil or data == nil then return nil, nil, nil, "unavailable" end
    local record = Injury.recordOf(data)
    if record == nil or record.lifecycle ~= "active" or record.uid ~= uid then return nil, nil, nil, "unavailable" end
    if not I.downIn(record, data) then return nil, nil, nil, "not_injured" end
    local px, py, pz = Injury.xyz(player)
    local sx, sy, sz = Injury.xyz(shell)
    if px == nil or sx == nil then return nil, nil, nil, "unavailable" end
    local reach = Rules.settings().reachTiles
    if math.abs(sz - pz) > 0.5 or (sx - px) ^ 2 + (sy - py) ^ 2 > reach * reach then return nil, nil, nil, "too_far" end
    data.ProjectALifeInjuryTalkUntilMs = Injury.now() + 20000
    return shell, data, record, nil
end

function I.careOf(record, data)
    local memory = type(record) == "table" and record.memory or nil
    if type(memory) == "table" and type(memory.injuredCare) == "table" then return memory.injuredCare end
    if type(data) == "table" and type(data.ProjectALifeInjuredCare) == "table" then return data.ProjectALifeInjuredCare end
    return {}
end

function I.mark(record, data, mutate)
    if type(data) == "table" then
        local local_ = type(data.ProjectALifeInjuredCare) == "table" and data.ProjectALifeInjuredCare or {}
        data.ProjectALifeInjuredCare = local_
        mutate(local_)
    end
    local talk = ProjectALife.Talk
    if type(record) ~= "table" or talk == nil or type(talk.writeMemory) ~= "function" then return false end
    local ok, wrote = pcall(talk.writeMemory, record.uid, function(memory)
        local care = type(memory.injuredCare) == "table" and memory.injuredCare or {}
        memory.injuredCare = care
        mutate(care)
    end)
    return ok and wrote == true
end

function I.deed(player, kind, record, tag)
    local key = I.keyOf(player)
    if key == nil or type(record) ~= "table" then return false end
    local token = "inj:" .. kind .. ":" .. tostring(record.uid) .. ":" .. tostring(tag or "")
    local personal, standing = ProjectALife.PersonalRep, ProjectALife.Standing
    local done = false
    if personal ~= nil and type(personal.onDeed) == "function" then
        local ok, good = pcall(personal.onDeed, kind, key, record.factionId, record.uid, token)
        done = ok and good == true
    end
    if standing ~= nil and type(standing.onDeed) == "function" then
        pcall(standing.onDeed, kind, key, record.factionId, record.uid, token)
    end
    return done
end

function I.marker(player, x, y, name)
    if player == nil or tonumber(x) == nil or tonumber(y) == nil then return false end
    local marker = { x = math.floor(x), y = math.floor(y), name = name }
    I.metrics.marked = I.metrics.marked + 1
    if type(isServer) == "function" and isServer() == true then
        if type(sendServerCommand) ~= "function" then return false end
        pcall(sendServerCommand, player, "ProjectALife", "havenMarker", marker)
        return true
    end
    local client = ProjectALife.SafehouseClient
    if client == nil or type(client.mark) ~= "function" then return false end
    local ok, done = pcall(client.mark, marker, player)
    return ok and done == true
end

function I.campOf(record)
    local memory = type(record) == "table" and record.memory or nil
    local sites = ProjectALife.OutpostRegistry
    if type(memory) ~= "table" or memory.outpostId == nil or sites == nil or type(sites.read) ~= "function" then return nil end
    local ok, site = pcall(sites.read, tostring(memory.outpostId))
    if not ok or type(site) ~= "table" or tonumber(site.x) == nil or tonumber(site.y) == nil then return nil end
    return site
end

function I.extend(record, data, hours)
    hours = tonumber(hours) or 0
    if hours <= 0 then return 0 end
    local extra = (tonumber(data.ProjectALifeInjuredExtraHours) or tonumber(I.careOf(record, data).extra) or 0) + hours
    data.ProjectALifeInjuredExtraHours = extra
    I.mark(record, data, function(care) care.extra = extra end)
    return extra
end

function I.addHealth(shell, fraction)
    local sim = ProjectALife.ShellSimulation
    if sim == nil then return false end
    local maximum = tonumber(sim.maximumFor(shell)) or 0
    local current = tonumber(sim.trueHealth(shell)) or 0
    if maximum <= 0 then return false end
    sim.setHealth(shell, math.min(maximum, current + maximum * fraction))
    return true
end

function I.found(items, depth, out)
    if items == nil or depth > 2 then return end
    local supplies = ProjectALife.TalkSupplies
    if supplies == nil or type(supplies.matches) ~= "function" then return end
    for index = 0, math.min(items:size(), 256) - 1 do
        local item = items:get(index)
        if item ~= nil then
            if out.food == nil and supplies.matches(item, "ASK_FOOD") then out.food = item end
            if out.water == nil and supplies.matches(item, "ASK_WATER") then out.water = item end
            if out.food ~= nil and out.water ~= nil then return end
            if type(instanceof) == "function" and instanceof(item, "InventoryContainer") then
                local inner = item:getInventory()
                if inner ~= nil then I.found(inner:getItems(), depth + 1, out) end
            end
        end
    end
end

function I.supply(player, kind)
    local inventory = I.inventoryOf(player)
    if inventory == nil then return nil end
    if kind == "pills" then return D.firstOf(inventory, D.pills) end
    local out = {}
    I.found(inventory:getItems(), 0, out)
    return out[kind]
end

function I.use(player, item, kind)
    if kind == "water" and type(item.getFluidContainer) == "function" then
        local fluid = item:getFluidContainer()
        if fluid ~= nil then
            local amount = tonumber(fluid:getAmount()) or 0
            fluid:adjustAmount(amount - math.min(amount, 0.25))
            if type(isServer) == "function" and isServer() and type(item.syncItemFields) == "function" then
                pcall(item.syncItemFields, item)
            end
            return true
        end
    end
    Health.useKit(player, item)
    return true
end

function I.armed(shell)
    local ok, armed = pcall(function()
        local items = shell:getInventory():getItems()
        for index = 0, math.min(items:size(), 64) - 1 do
            local item = items:get(index)
            if item ~= nil and instanceof(item, "HandWeapon") and item:isRanged() then return true end
        end
        return false
    end)
    return ok and armed == true
end

function I.syncOwner(shell, data)
    local current = Injury.recordOf(data)
    local stored = current ~= nil and type(current.memory) == "table" and current.memory.injury or nil
    pcall(Health.syncOwner, shell, stored or false)
end

function I.reward(player, shell, data, record, settings)
    local care = I.careOf(record, data)
    local key = I.keyOf(player)
    if care.rewarded == true then return nil end
    if key ~= nil and type(care.robbedBy) == "table" and care.robbedBy[key] == true then return nil end
    I.mark(record, data, function(row) row.rewarded = true end)
    local rolled = Injury.roll(100)
    if rolled < settings.rewardItemPercent then
        local orders = ProjectALife.TalkOrders
        if orders ~= nil and type(orders.frisk) == "function" then
            local ok, taken = pcall(orders.frisk, record, shell, player, "items", 1)
            if ok and type(taken) == "table" and #taken > 0 then
                I.metrics.rewards = I.metrics.rewards + 1
                I.later(1800, function() I.say(shell, data, "INJURED_REWARD", player) end)
                return "item", taken[1]
            end
        end
    end
    if rolled < settings.rewardItemPercent + settings.rewardTipPercent then
        local site = I.campOf(record)
        if site ~= nil and I.marker(player, site.x, site.y, D.markerNames.camp) then
            I.metrics.tips = I.metrics.tips + 1
            I.later(1800, function() I.say(shell, data, "INJURED_TIP", player) end)
            return "tip", nil
        end
    end
    return nil
end

function I.handlers.aid(player, shell, data, record, now, settings)
    local inventory = I.inventoryOf(player)
    local item, kit = D.firstOf(inventory, D.dressings)
    if item == nil then return false, "no_kit" end
    Health.useKit(player, item)
    local fraction = kit.heal
    local cleaner = D.firstOf(inventory, D.cleaners)
    if cleaner ~= nil then
        Health.useKit(player, cleaner)
        fraction = fraction + D.cleanBonus
    end
    if I.careOf(record, data).splinted == true then fraction = fraction + D.splintBonus end
    fraction = math.min(0.9, math.max(fraction, Rules.settings().aidFraction))
    local hostile = I.stance(record, player) == "hostile"
    if hostile then Aid.convert(record, player, now) end
    Injury.recover(shell, data, now, "aided", fraction, true)
    if hostile then Aid.sendAway(shell, data, player, now, Rules.settings()) end
    I.syncOwner(shell, data)
    I.deed(player, "treated_wounded", record, "aid")
    if type(addXp) == "function" and Perks ~= nil and Perks.Doctor ~= nil then pcall(addXp, player, Perks.Doctor, 5) end
    local companions = ProjectALife.Companions
    if companions ~= nil and type(companions.deedBy) == "function" then pcall(companions.deedBy, player, record.uid, "bandaged") end
    Injury.metrics.aided = Injury.metrics.aided + 1
    I.metrics.aided = I.metrics.aided + 1
    I.say(shell, data, "INJURED_THANKS", player)
    local reward = I.reward(player, shell, data, record, settings)
    return true, nil, { item = kit.item, hostile = hostile, reward = reward }
end

function I.handlers.splint(player, shell, data, record, now, settings)
    if I.careOf(record, data).splinted == true then return false, "given" end
    local inventory = I.inventoryOf(player)
    local item = inventory ~= nil and inventory:getFirstTypeRecurse("Base.Splint") or nil
    if item == nil then return false, "no_splint" end
    local list = Health.injuriesOf(shell, data)
    local broken = false
    for _, injury in ipairs(list or {}) do
        if injury.k == "fracture" and injury.sp ~= true then broken = true end
    end
    if broken then Health.splintBy(player, data, list) else Health.useKit(player, item) end
    I.mark(record, data, function(care) care.splinted = true end)
    I.extend(record, data, settings.comfortHours)
    I.metrics.splinted = I.metrics.splinted + 1
    I.say(shell, data, "INJURED_COMFORT", player)
    return true, nil, nil
end

function I.comfort(kind, player, shell, data, record, settings)
    local care = I.careOf(record, data)
    if type(care.given) == "table" and care.given[kind] == true then return false, "given" end
    local item = I.supply(player, kind)
    if item == nil then return false, "no_" .. kind end
    I.use(player, item, kind)
    I.mark(record, data, function(row)
        row.given = type(row.given) == "table" and row.given or {}
        row.given[kind] = true
    end)
    I.extend(record, data, settings.comfortHours)
    if kind == "pills" then I.addHealth(shell, D.pillsHeal) end
    I.metrics.comforted = I.metrics.comforted + 1
    I.say(shell, data, "INJURED_COMFORT", player)
    return true, nil, nil
end

function I.handlers.pills(player, shell, data, record, now, settings)
    return I.comfort("pills", player, shell, data, record, settings)
end

function I.handlers.food(player, shell, data, record, now, settings)
    return I.comfort("food", player, shell, data, record, settings)
end

function I.handlers.water(player, shell, data, record, now, settings)
    return I.comfort("water", player, shell, data, record, settings)
end

function I.handlers.story(player, shell, data, record)
    if I.careOf(record, data).told == true then return false, "told" end
    local class = Aid.attackerOf(shell, data)
    local event = D.stories[class] or D.stories.unknown
    I.mark(record, data, function(care) care.told = true end)
    local text = I.say(shell, data, event, player)
    local marked = false
    local attacker = Health.lastAttacker[shell]
    if class == "survivor" and attacker ~= nil and attacker ~= shell then
        local ax, ay = Injury.xyz(attacker)
        if ax ~= nil then marked = I.marker(player, ax, ay, D.markerNames.attacker) end
    end
    I.metrics.stories = I.metrics.stories + 1
    return true, nil, { text = text, class = class, marked = marked }
end

function I.handlers.search(player, shell, data, record, now, settings)
    local orders = ProjectALife.TalkOrders
    if orders == nil or type(orders.frisk) ~= "function" then return false, "unavailable" end
    local taken = orders.frisk(record, shell, player, nil, settings.searchItems)
    if type(taken) ~= "table" or #taken == 0 then return false, "empty" end
    local hostile = I.stance(record, player) == "hostile"
    local key = I.keyOf(player)
    I.mark(record, data, function(care)
        care.robbedBy = type(care.robbedBy) == "table" and care.robbedBy or {}
        if key ~= nil then care.robbedBy[key] = true end
    end)
    local penalised = false
    if not hostile then penalised = I.deed(player, "robbery", record, "search") end
    I.metrics.searched = I.metrics.searched + 1
    I.say(shell, data, "INJURED_ROBBED", player)
    return true, nil, { n = #taken, penalised = penalised, hostile = hostile }
end

function I.finish(uid, player)
    local shell = Injury.shellOf(uid)
    if shell == nil then return false end
    local data = Injury.dataOf(shell)
    Health.lastAttacker[shell] = player
    if type(shell.setAttackedBy) == "function" then pcall(function() shell:setAttackedBy(player) end) end
    pcall(function() ProjectALife.ShellSimulation.setHealth(shell, 0) end)
    pcall(function() shell:Kill(player) end)
    if data ~= nil then pcall(Injury.onDeath, shell, data) end
    I.metrics.mercy = I.metrics.mercy + 1
    return true
end

function I.handlers.mercy(player, shell, data, record)
    local hostile = I.stance(record, player) == "hostile"
    I.say(shell, data, hostile and "INJURED_MERCY_SPIT" or "INJURED_MERCY_ASK", player)
    local uid = record.uid
    I.later(D.mercyDelayMs, function() I.finish(uid, player) end)
    return true, nil, { hostile = hostile }
end

function I.handlers.leave(player, shell, data, record)
    I.metrics.left = I.metrics.left + 1
    I.say(shell, data, "INJURED_LEFT", player)
    return true, nil, nil
end

function I.act(player, args)
    local act = type(args) == "table" and tostring(args.act or "") or ""
    local uid = type(args) == "table" and tostring(args.uid or "") or ""
    local payload = { kind = "injured", act = act, uid = uid, ok = false }
    if not I.on() then payload.reason = "off"; return payload end
    if D.acts[act] ~= true or type(I.handlers[act]) ~= "function" then payload.reason = "unavailable"; return payload end
    local now = Injury.now()
    if now < (I.lastAt[player] or 0) then payload.reason = "busy"; return payload end
    I.lastAt[player] = now + D.gapMs
    local shell, data, record, why = I.patient(player, uid)
    if shell == nil then
        I.metrics.refused = I.metrics.refused + 1
        payload.reason = why
        return payload
    end
    I.metrics.acts = I.metrics.acts + 1
    local ok, reason, extra = I.handlers[act](player, shell, data, record, now, D.settings())
    payload.ok = ok == true
    if not payload.ok then
        payload.reason = reason or "unavailable"
        I.metrics.refused = I.metrics.refused + 1
    end
    if type(extra) == "table" then
        for name, value in pairs(extra) do payload[name] = value end
    end
    Injury.log("injured act=" .. act .. " uid=" .. uid .. " ok=" .. tostring(payload.ok) .. " reason=" .. tostring(payload.reason))
    return payload
end

function I.reply(player, payload)
    if type(isServer) == "function" and isServer() == true then
        if type(sendServerCommand) == "function" then pcall(sendServerCommand, player, "ProjectALife", "injuredResult", payload) end
        return true
    end
    local receive = ProjectALife.InjuredClientReceive
    if type(receive) == "function" then
        receive(payload)
        return true
    end
    return false
end

function I.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "injuredAct" or player == nil then return end
    local ok, payload = pcall(I.act, player, args)
    if not ok then
        I.metrics.faults = I.metrics.faults + 1
        I.lastFault = tostring(payload)
        payload = { kind = "injured", ok = false, reason = "unavailable", uid = type(args) == "table" and args.uid or nil }
    end
    I.reply(player, payload)
end

function I.holdBleed(uid, untilMs)
    if type(uid) ~= "string" then return false end
    I.holds[uid] = tonumber(untilMs)
    return true
end

function I.bleedOut(shell, data)
    I.say(shell, data, "INJURED_DEATH", nil)
    local attacker = Health.lastAttacker[shell] or shell
    pcall(function() ProjectALife.ShellSimulation.setHealth(shell, 0) end)
    pcall(function() shell:Kill(attacker) end)
    Injury.onDeath(shell, data)
    I.metrics.bledOut = I.metrics.bledOut + 1
    Injury.log("state uid=" .. tostring(data.ProjectALifeUID) .. " bled out")
    return true
end

function I.bleedCheck(shell, data, now)
    if data.ProjectALifeInjured ~= "down" or data.ProjectALifeInjuryAided == true then return false end
    local uid = data.ProjectALifeUID
    local rescue = ProjectALife.InjuryRescue
    if uid ~= nil and rescue ~= nil and type(rescue.active) == "table" and rescue.active[uid] ~= nil then return false end
    if uid ~= nil and (tonumber(now) or 0) < (tonumber(I.holds[uid]) or 0) then return false end
    local extra = math.max(tonumber(data.ProjectALifeInjuredExtraHours) or 0,
        tonumber(I.careOf(Injury.recordOf(data), nil).extra) or 0)
    data.ProjectALifeInjuredExtraHours = extra
    local left = D.bleedLeft(data.ProjectALifeInjurySinceHours, Injury.hours(), D.settings().bleedOutHours, extra)
    if left == nil or left > 0 then return false end
    return I.bleedOut(shell, data)
end

function I.desperate(shell, data, player)
    if data.ProjectALifeInjuredDrawRolled == true then return false end
    local settings = D.settings()
    local sx, sy = Injury.xyz(shell)
    local px, py = Injury.xyz(player)
    if sx == nil or px == nil then return false end
    if (sx - px) ^ 2 + (sy - py) ^ 2 > settings.sidearmTiles * settings.sidearmTiles then return false end
    data.ProjectALifeInjuredDrawRolled = true
    if not I.armed(shell) or Injury.roll(100) >= settings.sidearmPercent then return false end
    Injury.recover(shell, data, Injury.now(), "desperate", nil, false)
    I.metrics.desperate = I.metrics.desperate + 1
    return true
end

function I.reaction(shell, data, player)
    local record = Injury.recordOf(data)
    if record == nil then return nil end
    if I.stance(record, player) ~= "hostile" then
        I.metrics.begged = I.metrics.begged + 1
        return "INJURED_HELPME"
    end
    if I.desperate(shell, data, player) then return "INJURED_DESPERATE" end
    if Injury.roll(100) < 55 then
        I.metrics.yielded = I.metrics.yielded + 1
        return "INJURED_YIELD"
    end
    I.metrics.cursed = I.metrics.cursed + 1
    return "INJURED_CURSE"
end

I.baseSay = Injury.say
function Injury.say(shell, data, event, player)
    if event == "INJURED_BEG" and player ~= nil and I.on() then
        local ok, swapped = pcall(I.reaction, shell, data, player)
        if ok and type(swapped) == "string" then event = swapped end
    end
    return I.baseSay(shell, data, event, player)
end

I.baseTickLying = Injury.tickLying
function Injury.tickLying(shell, data, now)
    if I.on() and type(data) == "table" and data.ProjectALifeInjured == "down" then
        local ok, died = pcall(I.bleedCheck, shell, data, now)
        if ok and died == true then return true end
        if not ok then
            I.metrics.faults = I.metrics.faults + 1
            I.lastFault = tostring(died)
        end
    end
    return I.baseTickLying(shell, data, now)
end

function I.qaLine()
    local m = I.metrics
    return "[ALIFE-QA] Injured: on=" .. tostring(I.on()) .. " acts=" .. m.acts .. " refused=" .. m.refused
        .. " aided=" .. m.aided .. " splinted=" .. m.splinted .. " comforted=" .. m.comforted .. " stories=" .. m.stories
        .. " searched=" .. m.searched .. " mercy=" .. m.mercy .. " bledOut=" .. m.bledOut .. " begged=" .. m.begged
        .. " yielded=" .. m.yielded .. " cursed=" .. m.cursed .. " desperate=" .. m.desperate .. " rewards=" .. m.rewards
        .. " tips=" .. m.tips .. " faults=" .. m.faults
end

if type(Events) == "table" and Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function" then
    Events.OnClientCommand.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("OnClientCommand:I.onClientCommand", I.onClientCommand) or I.onClientCommand)
end

return I
