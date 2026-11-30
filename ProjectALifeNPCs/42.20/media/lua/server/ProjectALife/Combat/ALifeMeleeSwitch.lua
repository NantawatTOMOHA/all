require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Behaviours/ALifeModuleRegistry"

ProjectALife = ProjectALife or {}

local Switch = {
    settings = {
        checkMs = 250,
        memoryMs = 15000,
        decideCooldownMs = 20000,
        switchRadius = 14,
        allInBase = 45,
        temperament = { fresh = -20, seasoned = 0, veteran = 15, predator = 25 },
        bloc = { raider = 15, elite = 15, crime = 10, gang = 10, club = 10, prison = 10, military = 10,
            law = -5, worker = -10, civilian = -15, rescue = -20 },
        allyRadius = 8,
        perAlly = 6,
        allyCap = 4,
        healthWeight = 40,
        closeTiles = 3,
        closeBonus = 15,
        farTiles = 7,
        farPenalty = -15,
        minChance = 5,
        maxChance = 95,
        surrenderBase = 25,
        surrenderBloc = { law = 25, civilian = 20, rescue = 20, worker = 15, crime = -5, raider = -10,
            military = -15, elite = -25 },
        surrenderWoundedBelow = 0.4,
        surrenderWounded = 20,
        surrenderClose = 15,
        surrenderFresh = 10,
        surrenderMax = 90,
        fleeMs = 12000,
        allInMs = 6000,
        crewRadius = 10,
        crewMax = 4,
        crewEcho = 15,
        crewEchoMs = 8000,
        joinPercent = 40,
    },
    vetoModules = { fear = true, panic = true, flee = true, withdraw = true, gunFear = true, cover = true, regroup = true },
    allInUntil = {},
    echo = {},
    installed = false,
    metrics = { switches = 0, allIn = 0, fled = 0, surrendered = 0, juggernaut = 0, armed = 0, far = 0, cooling = 0,
        joined = 0, shaken = 0, vetoed = 0 },
}
ProjectALife.MeleeSwitch = Switch

function Switch.row(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Switch.roll()
    if type(ZombRand) == "function" then return ZombRand(100) end
    return 99
end

function Switch.dataOf(body)
    if body == nil or type(body.getModData) ~= "function" then return nil end
    local ok, data = pcall(body.getModData, body)
    if ok and type(data) == "table" then return data end
    return nil
end

function Switch.clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
end

function Switch.heavy(actor, shell)
    if type(actor) == "table" and type(actor.memory) == "table" and actor.memory.juggernaut == true then return true end
    local jugg = ProjectALife.Juggernaut
    if shell == nil or jugg == nil or type(jugg.heavyBody) ~= "function" then return false end
    local ok, heavy = pcall(jugg.heavyBody, shell)
    return ok and heavy == true
end

function Switch.armed(shell)
    local combat, weapons = ProjectALife.Combat, ProjectALife.Weapons
    if combat ~= nil and type(combat.weaponFor) == "function" and type(combat.isRanged) == "function" then
        local current = combat.weaponFor(shell)
        if current ~= nil and combat.isRanged(current) then return true end
    end
    if weapons ~= nil and type(weapons.bestReloadableRanged) == "function" then
        local ok, gun = pcall(weapons.bestReloadableRanged, shell)
        if ok and gun ~= nil then return true end
    end
    return false
end

function Switch.decide(i, s)
    s = s or Switch.settings
    if i.juggernaut == true then return nil, "juggernaut" end
    if i.armed == true then return nil, "armed" end
    local health = tonumber(i.health) or 1
    local distance = tonumber(i.distance) or 0
    local score = s.allInBase + (s.temperament[tostring(i.temperament)] or 0) + (s.bloc[tostring(i.bloc)] or 0)
    score = score + math.min(tonumber(i.allies) or 0, s.allyCap) * s.perAlly
    score = score + (health - 0.5) * s.healthWeight
    if distance <= s.closeTiles then score = score + s.closeBonus
    elseif distance > s.farTiles then score = score + s.farPenalty end
    score = score + (tonumber(i.echo) or 0)
    local chance = Switch.clamp(score, s.minChance, s.maxChance)
    if (tonumber(i.roll) or 99) < chance then return "all_in", chance end
    local give = s.surrenderBase + (s.surrenderBloc[tostring(i.bloc)] or 0)
    if health < s.surrenderWoundedBelow then give = give + s.surrenderWounded end
    if distance <= s.closeTiles then give = give + s.surrenderClose end
    if i.temperament == "fresh" then give = give + s.surrenderFresh end
    give = Switch.clamp(give, 0, s.surrenderMax)
    if (tonumber(i.surrenderRoll) or 99) < give then return "fear_surrender", chance end
    return "fear_flee", chance
end

function Switch.temperament(actor, now)
    local risk = ProjectALife.Risk
    if risk == nil or type(risk.temperament) ~= "function" or type(actor) ~= "table" or actor.uid == nil then return "seasoned" end
    local ok, value = pcall(risk.temperament, actor, now)
    if ok and type(value) == "string" then return value end
    return "seasoned"
end

function Switch.bloc(actor)
    local barks = ProjectALife.MeleeBarks
    if barks ~= nil and type(barks.blocOf) == "function" then return barks.blocOf(actor) end
    return nil
end

function Switch.mates(actor, x, y, radius)
    local tactics = ProjectALife.SquadTactics
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if memory == nil or memory.groupId == nil or tactics == nil or type(tactics.livingMembers) ~= "function" then return 0, {} end
    local ok, count, list = pcall(tactics.livingMembers, memory.groupId, actor.uid, x, y, radius)
    if not ok then return 0, {} end
    return tonumber(count) or 0, type(list) == "table" and list or {}
end

function Switch.echoFor(actor, now)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    local row = memory ~= nil and memory.groupId ~= nil and Switch.echo[tostring(memory.groupId)] or nil
    if row == nil or now >= row.untilMs then return 0 end
    return row.score
end

function Switch.facts(actor, shell, player, distance, now)
    local survival = ProjectALife.Survival
    local health = 1
    if survival ~= nil and type(survival.healthRatio) == "function" then
        local ok, value = pcall(survival.healthRatio, actor, shell)
        if ok and tonumber(value) ~= nil then health = tonumber(value) end
    end
    local allies = Switch.mates(actor, shell:getX(), shell:getY(), Switch.settings.allyRadius)
    return { juggernaut = Switch.heavy(actor, shell), armed = Switch.armed(shell), temperament = Switch.temperament(actor, now),
        bloc = Switch.bloc(actor), allies = allies, health = health, distance = distance, echo = Switch.echoFor(actor, now),
        roll = Switch.roll(), surrenderRoll = Switch.roll() }
end

function Switch.bark(actor, shell, key, player, now)
    local barks = ProjectALife.MeleeBarks
    if barks ~= nil and type(barks.say) == "function" then return barks.say(actor, shell, key, player, now) end
    return nil
end

function Switch.allIn(actor, shell, player, now, distance)
    local s = Switch.settings
    local untilMs = now + s.allInMs
    Switch.allInUntil[tostring(actor.uid)] = untilMs
    local data = Switch.dataOf(shell)
    if data ~= nil then
        data.ProjectALifeAllInUntilMs = untilMs
        if (tonumber(data.ProjectALifeChargeRunUntilMs) or -1e12) < untilMs then data.ProjectALifeChargeRunUntilMs = untilMs end
    end
    local gait = ProjectALife.Gait
    if gait ~= nil and type(gait.grantBurst) == "function" then pcall(gait.grantBurst, actor, shell, player, now, distance, 1.5) end
    Switch.metrics.allIn = Switch.metrics.allIn + 1
    return untilMs
end

function Switch.flee(actor, shell, player, now)
    local orders, survival = ProjectALife.TalkOrders, ProjectALife.Survival
    if orders ~= nil and type(orders.runAway) == "function" then pcall(orders.runAway, actor, shell, player, now) end
    if survival ~= nil and type(survival.beginDisengage) == "function" then
        pcall(survival.beginDisengage, actor, shell, player, now, Switch.settings.fleeMs)
    end
    Switch.metrics.fled = Switch.metrics.fled + 1
    return true
end

function Switch.surrender(actor, shell, player, now)
    local orders = ProjectALife.TalkOrders
    if orders == nil or type(orders.beginSurrender) ~= "function" then return false end
    local ok, done = pcall(orders.beginSurrender, actor, shell, player, now, "surrender")
    if not ok or done ~= true then return false end
    Switch.metrics.surrendered = Switch.metrics.surrendered + 1
    return true
end

function Switch.rally(actor, shell, player, kind, now)
    if not Switch.row("melee_crew_react") then return 0 end
    local s = Switch.settings
    local memory = type(actor.memory) == "table" and actor.memory or {}
    if memory.groupId ~= nil then
        Switch.echo[tostring(memory.groupId)] = { score = kind == "all_in" and s.crewEcho or -s.crewEcho, untilMs = now + s.crewEchoMs }
    end
    local _, list = Switch.mates(actor, shell:getX(), shell:getY(), s.crewRadius)
    local reacted, speaker = 0, nil
    local bravery = ProjectALife.Bravery
    for _, entry in ipairs(list) do
        if reacted >= s.crewMax then break end
        local mate, body = entry.actor, entry.shell
        if type(mate) == "table" and body ~= nil and not Switch.heavy(mate, body) then
            if kind == "all_in" then
                if not Switch.armed(body) and Switch.roll() < s.joinPercent then
                    local dx, dy = body:getX() - player:getX(), body:getY() - player:getY()
                    Switch.allIn(mate, body, player, now, math.sqrt(dx * dx + dy * dy))
                    Switch.metrics.joined = Switch.metrics.joined + 1
                    reacted = reacted + 1
                    if speaker == nil then speaker = entry end
                end
            else
                if bravery ~= nil and type(bravery.hit) == "function" and type(bravery.on) == "function"
                        and type(bravery.rows) == "table" and bravery.on(bravery.rows.shatter) then
                    local amount = 0.15
                    if type(bravery.data) == "table" and tonumber(bravery.data.cascade) ~= nil then
                        amount = tonumber(bravery.data.cascade)
                    end
                    pcall(bravery.hit, mate, amount, now)
                end
                Switch.metrics.shaken = Switch.metrics.shaken + 1
                reacted = reacted + 1
                if speaker == nil then speaker = entry end
            end
        end
    end
    if speaker ~= nil then
        Switch.bark(speaker.actor, speaker.shell, kind == "all_in" and "crew_charge_join" or "crew_fear_react", player, now)
    end
    return reacted
end

function Switch.act(verdict, actor, shell, player, now, distance)
    if verdict == "all_in" then
        Switch.allIn(actor, shell, player, now, distance)
        Switch.bark(actor, shell, "all_in_charge", player, now)
        Switch.rally(actor, shell, player, "all_in", now)
        return false
    end
    if verdict == "fear_surrender" and Switch.surrender(actor, shell, player, now) then
        Switch.bark(actor, shell, "fear_surrender", player, now)
    else
        Switch.flee(actor, shell, player, now)
        Switch.bark(actor, shell, "fear_break", player, now)
    end
    Switch.rally(actor, shell, player, "fear", now)
    return true
end

function Switch.graced(shell)
    local safe = ProjectALife.LoadSafe
    if safe == nil or type(safe.graced) ~= "function" then return false end
    local ok, graced = pcall(safe.graced, shell)
    return ok and graced == true
end

function Switch.watch(actor, shell, target, aim, now)
    if type(aim) ~= "table" or shell == nil or target == nil then return false end
    local duel = ProjectALife.MeleeDuel
    if duel ~= nil and type(duel.observe) == "function" then duel.observe(aim, target, now) end
    if not Switch.row("melee_gunswitch") then return false end
    if now < (tonumber(aim.meleeSwitchAtMs) or -1e12) then return false end
    local s = Switch.settings
    aim.meleeSwitchAtMs = now + s.checkMs
    if duel == nil or type(duel.playerArm) ~= "function" then return false end
    local arm = duel.playerArm(target)
    if arm == nil then return false end
    local previous = aim.meleeSwitchArm
    aim.meleeSwitchArm = arm
    if arm == "melee" then
        aim.meleeSwitchMeleeAtMs = now
        return false
    end
    if arm ~= "gun" or previous ~= "melee" then return false end
    if now - (tonumber(aim.meleeSwitchMeleeAtMs) or -1e12) > s.memoryMs then return false end
    Switch.metrics.switches = Switch.metrics.switches + 1
    if now < (tonumber(aim.meleeSwitchDecidedAtMs) or -1e12) then
        Switch.metrics.cooling = Switch.metrics.cooling + 1
        return false
    end
    local dx, dy = shell:getX() - target:getX(), shell:getY() - target:getY()
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance > s.switchRadius or Switch.graced(shell) then
        Switch.metrics.far = Switch.metrics.far + 1
        return false
    end
    aim.meleeSwitchDecidedAtMs = now + s.decideCooldownMs
    local verdict, why = Switch.decide(Switch.facts(actor, shell, target, distance, now), s)
    if verdict == nil then
        if why == "juggernaut" then Switch.metrics.juggernaut = Switch.metrics.juggernaut + 1
        else Switch.metrics.armed = Switch.metrics.armed + 1 end
        return false
    end
    aim.meleeSwitchVerdict = verdict
    return Switch.act(verdict, actor, shell, target, now, distance)
end

function Switch.veto(actor, id)
    if type(actor) ~= "table" or Switch.vetoModules[id] ~= true then return nil end
    local untilMs = Switch.allInUntil[tostring(actor.uid)]
    if untilMs == nil then return nil end
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    if now >= untilMs then
        Switch.allInUntil[tostring(actor.uid)] = nil
        return nil
    end
    Switch.metrics.vetoed = Switch.metrics.vetoed + 1
    return false
end

function Switch.install()
    if Switch.installed then return true end
    local registry = ProjectALife.ModuleRegistry
    if registry == nil then return false end
    local previous = registry.veto
    registry.veto = function(actor, id)
        local verdict = Switch.veto(actor, id)
        if verdict ~= nil then return verdict end
        if type(previous) == "function" then return previous(actor, id) end
        return nil
    end
    Switch.installed = true
    return true
end

function Switch.qaLine()
    local m = Switch.metrics
    return "[ALIFE-QA] MeleeSwitch: switches=" .. m.switches .. " allIn=" .. m.allIn .. " fled=" .. m.fled
        .. " surrendered=" .. m.surrendered .. " juggernaut=" .. m.juggernaut .. " armed=" .. m.armed .. " far=" .. m.far
        .. " cooling=" .. m.cooling .. " joined=" .. m.joined .. " shaken=" .. m.shaken .. " vetoed=" .. m.vetoed
end

Switch.install()

return Switch
