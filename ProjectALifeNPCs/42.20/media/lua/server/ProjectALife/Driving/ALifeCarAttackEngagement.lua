require "ProjectALife/Decisions/ALifeTargetPolicy"

ProjectALife = ProjectALife or {}
local E = {}
ProjectALife.CarAttackEngagement = E

function E.passenger(actor, shell)
    if type(actor) ~= "table" or type(actor.uid) ~= "string" or type(actor.generation) ~= "number" or not shell or shell:isDead()
            or actor.lifecycle ~= nil and actor.lifecycle ~= "active" then return false end
    local data = shell:getModData()
    if data.ProjectALifeUID ~= actor.uid or data.ProjectALifeGeneration ~= actor.generation then return false end
    local seats = ProjectALife.DrivingSeats
    local car = seats and seats.vehicle(shell) or shell:getVehicle()
    if not car or getVehicleById(car:getId()) ~= car then return false end
    local seat = car:getSeat(shell)
    if not seat or seat <= 0 or car:getCharacter(seat) ~= shell then return false end
    return car
end

function E.warningHeld(actor, shell, player, now, retaliating)
    local standoff, robbery = ProjectALife.Standoff, ProjectALife.ModuleRobbery
    local reputation = ProjectALife.Reputation
    local key = reputation and reputation.playerKey(player)
    if standoff and type(standoff.keyOf) == "function" then key = standoff.keyOf(player) end
    if standoff and type(standoff.holdsFor) == "function" and standoff.holdsFor(actor.memory, key, now) then
        return "standoff"
    end
    if robbery and type(robbery.activeFor) == "function" and robbery.activeFor(actor, key) then return "robbery" end
    if not retaliating and standoff and type(standoff.consider) == "function"
            and standoff.consider(actor, shell, player, now) then
        return "warning_pending"
    end
end

function E.engages(actor, shell, player, now, visibleRequired)
    local car = E.passenger(actor, shell)
    if not car or not player or player:isDead() or player:getVehicle() == car then return false, "passenger_or_target" end
    if math.abs(shell:getZ() - player:getZ()) > 0.5 then return false, "other_floor" end
    local perception, relations, policy = ProjectALife.Perception, ProjectALife.Relations, ProjectALife.TargetPolicy
    local combat, decisions = ProjectALife.Combat, ProjectALife.DecisionLoop
    if not perception or not relations or not policy or not combat or not decisions
            or type(combat.canBegin) ~= "function" or type(decisions.engagement) ~= "function" then return false, "unavailable" end
    now = now or getTimestampMs()
    local grudge = type(perception.retaliationTarget) == "function" and perception.retaliationTarget(actor.uid, now)
    local retaliating = grudge == player
    if not retaliating and not relations.hostileToPlayer(actor, player) then return false, "not_hostile" end
    local allowed, why = policy.canAttack(player, nil, actor)
    if not allowed then return false, why end
    if type(decisions.noncombat) == "function" and decisions.noncombat(actor) then return false, "noncombat" end
    if visibleRequired ~= false and (type(perception.visible) ~= "function" or not perception.visible(shell, player)) then
        return false, "not_visible"
    end
    allowed, why = combat.canBegin(actor, player, now, shell)
    if not allowed then return false, why end
    local choice = decisions.engagement(actor, shell, player, "player", decisions.states and decisions.states[actor.uid], now)
    if choice ~= "commit" and choice ~= "defend" then return false, choice or "not_engaging" end
    local held = E.warningHeld(actor, shell, player, now, retaliating)
    if held then return false, held end
    if type(combat.strikeRefusal) == "function" then
        held = combat.strikeRefusal(actor, shell, player, now)
        if held then return false, held end
    end
    return true
end

function E.pick(actor, shell, now)
    if not E.passenger(actor, shell) then return end
    local perception = ProjectALife.Perception
    if not perception or type(perception.findThreat) ~= "function" then return end
    local catalog, programs = ProjectALife.Catalog, ProjectALife.Programs
    local faction = catalog and catalog.faction(actor.factionId)
    local mode = faction and faction.spawn and string.lower(tostring(faction.spawn.program or "patrol")) or "patrol"
    if programs and type(programs.mode) == "function" then mode = programs.mode(actor, mode) end
    local target, _, kind = perception.findThreat(actor, shell, mode)
    if kind == "player" and E.engages(actor, shell, target, now, true) then return target end
end

return E
