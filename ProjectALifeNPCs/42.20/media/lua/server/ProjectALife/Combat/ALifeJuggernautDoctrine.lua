require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Behaviours/ALifeModuleRegistry"
require "ProjectALife/Combat/ALifeJuggernaut"
require "ProjectALife/Combat/ALifeSquadTactics"
require "ProjectALife/Combat/ALifeCombatDiscipline"
require "ProjectALife/Combat/ALifeCombatFlow"
require "ProjectALife/Combat/ALifeCombatLife"

ProjectALife = ProjectALife or {}

local Doctrine = {
    vetoModules = {
        fear = true, panic = true, flee = true, withdraw = true, hordeRetreat = true,
        gunFear = true, cover = true, regroup = true,
    },
    forceModules = { gunner = true, suppression = true },
    installed = false,
    metrics = { refused = {}, vetoed = 0, forced = 0, gunFirst = 0 },
}
ProjectALife.JuggernautDoctrine = Doctrine

function Doctrine.jugg()
    return ProjectALife.Juggernaut
end

function Doctrine.rowOn(row)
    local jugg = Doctrine.jugg()
    return jugg ~= nil and type(jugg.fixOn) == "function" and jugg.fixOn(row) == true
end

function Doctrine.heavy(shell)
    local jugg = Doctrine.jugg()
    return shell ~= nil and jugg ~= nil and type(jugg.heavyBody) == "function" and jugg.heavyBody(shell) == true
end

function Doctrine.holdsGround(shell)
    return Doctrine.rowOn("juggfix_doctrine") and Doctrine.heavy(shell)
end

function Doctrine.refuse(kind)
    local key = tostring(kind or "unknown")
    Doctrine.metrics.refused[key] = (Doctrine.metrics.refused[key] or 0) + 1
    return nil
end

function Doctrine.gun(shell)
    local weapons = ProjectALife.Weapons
    if weapons == nil or type(weapons.bestReloadableRanged) ~= "function" then return nil end
    local ok, gun = pcall(weapons.bestReloadableRanged, shell)
    if ok then return gun end
    return nil
end

function Doctrine.gunFirst(shell)
    if not Doctrine.rowOn("juggfix_m60fire") or not Doctrine.heavy(shell) then return false end
    return Doctrine.gun(shell) ~= nil
end

function Doctrine.preferredWeapon(shell, weapon)
    Doctrine.metrics.gunFirst = Doctrine.metrics.gunFirst + 1
    local gun = Doctrine.gun(shell)
    if gun == nil or gun == weapon then return nil end
    return gun
end

function Doctrine.actorHeavy(actor)
    local memory = type(actor) == "table" and actor.memory or nil
    return type(memory) == "table" and memory.juggernaut == true
end

function Doctrine.veto(actor, id)
    if not Doctrine.actorHeavy(actor) or not Doctrine.rowOn("juggfix_doctrine") then return nil end
    if Doctrine.vetoModules[id] == true then
        Doctrine.metrics.vetoed = Doctrine.metrics.vetoed + 1
        return false
    end
    local registry = ProjectALife.ModuleRegistry
    if Doctrine.forceModules[id] == true and registry ~= nil and type(registry.isEnabled) == "function"
            and registry.isEnabled(id) then
        Doctrine.metrics.forced = Doctrine.metrics.forced + 1
        return true
    end
    return nil
end

Doctrine.awayTactics = { fall_back = true, fallback = true, retreat = true, withdraw = true, flee = true,
    kite = true, back = true, cover = true, seek_cover = true, break_contact = true }
Doctrine.awaySlack = 0.25

function Doctrine.noRetreat(actor, shell)
    if not Doctrine.rowOn("juggfix2_noretreat") then return false end
    return Doctrine.actorHeavy(actor) or Doctrine.heavy(shell)
end

function Doctrine.xy(o)
    if o == nil then return nil, nil end
    local ok, x, y = pcall(function()
        if type(o.getX) == "function" then return o:getX(), o:getY() end
        return tonumber(o.x), tonumber(o.y)
    end)
    if not ok then return nil, nil end
    return tonumber(x), tonumber(y)
end

function Doctrine.gap(a, b)
    local ax, ay = Doctrine.xy(a)
    local bx, by = Doctrine.xy(b)
    if ax == nil or ay == nil or bx == nil or by == nil then return nil end
    return math.sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by))
end

function Doctrine.movesAway(shell, target, point)
    local now, after = Doctrine.gap(shell, target), Doctrine.gap(point, target)
    return now ~= nil and after ~= nil and after > now + Doctrine.awaySlack
end

function Doctrine.destination(base, actor, shell, target, ...)
    local destination, pace, tactic = base(actor, shell, target, ...)
    if not Doctrine.noRetreat(actor, shell) then return destination, pace, tactic end
    if Doctrine.awayTactics[tostring(tactic)] == true
            or (destination ~= nil and Doctrine.movesAway(shell, target, destination)) then
        Doctrine.refuse("tactic_" .. tostring(tactic))
        return nil, "walk", "hold"
    end
    if pace == "run" or pace == "sprint" then pace = "walk" end
    return destination, pace, tactic
end

function Doctrine.step(base, actor, shell, target, ...)
    local step = base(actor, shell, target, ...)
    if step == nil or not Doctrine.noRetreat(actor, shell) then return step end
    if type(step) == "table" and (Doctrine.awayTactics[tostring(step.reason)] == true
            or Doctrine.movesAway(shell, target, step)) then
        return Doctrine.refuse("step_" .. tostring(step.reason))
    end
    if type(step) == "table" and (step.pace == "run" or step.pace == "sprint") then step.pace = "walk" end
    return step
end

function Doctrine.wrapOffer(module, name, kind)
    if type(module) ~= "table" or type(module[name]) ~= "function" then return false end
    local base = module[name]
    if kind == "destination" then
        module[name] = function(actor, shell, target, ...) return Doctrine.destination(base, actor, shell, target, ...) end
    else
        module[name] = function(actor, shell, target, ...) return Doctrine.step(base, actor, shell, target, ...) end
    end
    return true
end

function Doctrine.fireOnMove(base, actor, shell, target, weapon, aim, now, distance)
    if Doctrine.rowOn("juggfix2_fire") and Doctrine.heavy(shell) then
        local combat = ProjectALife.Combat
        local data = combat ~= nil and type(combat.dataOf) == "function" and combat.dataOf(shell) or nil
        if type(data) == "table" then data.ProjectALifeAimWalk = true end
        Doctrine.metrics.heavyFire = (Doctrine.metrics.heavyFire or 0) + 1
    end
    return base(actor, shell, target, weapon, aim, now, distance)
end

function Doctrine.wrapCombat()
    if Doctrine.combatWrapped then return true end
    local tactics, combat = ProjectALife.SquadTactics, ProjectALife.Combat
    if tactics == nil or combat == nil or type(combat.fireOnMove) ~= "function" then return false end
    Doctrine.wrapOffer(tactics, "combatDestination", "destination")
    Doctrine.wrapOffer(ProjectALife.CombatFlow, "offer", "step")
    Doctrine.wrapOffer(ProjectALife.CombatLife, "offer", "step")
    local fire = combat.fireOnMove
    combat.fireOnMove = function(actor, shell, target, weapon, aim, now, distance)
        return Doctrine.fireOnMove(fire, actor, shell, target, weapon, aim, now, distance)
    end
    Doctrine.combatWrapped = true
    return true
end

function Doctrine.install()
    if Doctrine.installed then return true end
    Doctrine.wrapCombat()
    local registry = ProjectALife.ModuleRegistry
    if registry == nil then return false end
    local previous = registry.veto
    registry.veto = function(actor, id)
        local verdict = Doctrine.veto(actor, id)
        if verdict ~= nil then return verdict end
        if type(previous) == "function" then return previous(actor, id) end
        return nil
    end
    Doctrine.installed = true
    return true
end

Doctrine.install()

return Doctrine
