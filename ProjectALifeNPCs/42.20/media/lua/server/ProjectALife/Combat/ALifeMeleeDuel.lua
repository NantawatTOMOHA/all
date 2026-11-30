require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Behaviours/ALifeModuleRegistry"
require "ProjectALife/Records/ALifeMeleeFaction"

ProjectALife = ProjectALife or {}

local Duel = {
    settings = {
        margin = 0.35,
        tolerance = 0.15,
        band = 0.5,
        farSlack = 0.6,
        minStep = 0.3,
        outStep = 1.0,
        backstep = 1.1,
        backstepWithin = 0.25,
        swingRecentMs = 600,
        circleStep = 0.9,
        circleFlipEvery = 2,
        feintChance = 25,
        feintCooldownMs = 4000,
        feintEdge = 0.1,
        feintReachEdge = 0.15,
        feintHoldMs = 400,
        guardMs = 900,
        tauntChance = 30,
        tauntCooldownMs = 15000,
        parryChance = 20,
        parryScale = 0.25,
        parryCooldownMs = 2500,
        parryConeCos = 0.64,
        unarmedReach = 0.9,
    },
    installed = false,
    metrics = { asked = 0, backsteps = 0, stepOuts = 0, circles = 0, feints = 0, guards = 0, far = 0, blocked = 0,
        parries = 0, parryRolls = 0, feintHolds = 0, taunts = 0 },
}
ProjectALife.MeleeDuel = Duel

function Duel.row(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Duel.roll()
    if type(ZombRand) == "function" then return ZombRand(100) end
    return 99
end

function Duel.dataOf(body)
    if body == nil or type(body.getModData) ~= "function" then return nil end
    local ok, data = pcall(body.getModData, body)
    if ok and type(data) == "table" then return data end
    return nil
end

function Duel.allowed(actor)
    if type(actor) ~= "table" or not Duel.row("melee_duel") then return false end
    local faction, registry = ProjectALife.MeleeFaction, ProjectALife.ModuleRegistry
    if faction == nil or type(faction.moduleOn) ~= "function" or not faction.moduleOn("footwork") then return false end
    local id = type(faction.modules) == "table" and faction.modules.footwork or nil
    if id == nil or registry == nil then return false end
    if type(registry.isEnabled) == "function" and not registry.isEnabled(id) then return false end
    return type(registry.override) ~= "function" or registry.override(actor, id) ~= "off"
end

function Duel.isPlayer(body)
    return body ~= nil and type(instanceof) == "function" and instanceof(body, "IsoPlayer") == true
end

function Duel.playerArm(player)
    if not Duel.isPlayer(player) or type(player.getPrimaryHandItem) ~= "function" then return nil end
    local ok, item = pcall(player.getPrimaryHandItem, player)
    if not ok or item == nil or instanceof(item, "HandWeapon") ~= true then return "unarmed" end
    if type(item.isAimedFirearm) == "function" and item:isAimedFirearm() == true then return "gun" end
    if type(item.getFullType) == "function" and item:getFullType() == "Base.BareHands" then return "unarmed" end
    return "melee"
end

function Duel.swinging(player)
    if player == nil then return false end
    for _, name in ipairs({ "isPerformingAttackAnimation", "isAttackStarted" }) do
        if type(player[name]) == "function" then
            local ok, value = pcall(player[name], player)
            if ok and value == true then return true end
        end
    end
    return false
end

function Duel.playerReach(player)
    local combat = ProjectALife.Combat
    if player == nil or type(player.getPrimaryHandItem) ~= "function" then return Duel.settings.unarmedReach end
    local ok, item = pcall(player.getPrimaryHandItem, player)
    if ok and item ~= nil and combat ~= nil and type(combat.meleeReach) == "function" then
        local okReach, reach = pcall(combat.meleeReach, item)
        if okReach and tonumber(reach) ~= nil then return tonumber(reach) end
    end
    return Duel.settings.unarmedReach
end

function Duel.observe(aim, target, now)
    if type(aim) ~= "table" or not Duel.row("melee_duel") or not Duel.isPlayer(target) then return end
    if Duel.swinging(target) then aim.meleeDuelSwingAtMs = now end
end

function Duel.plan(i, s)
    s = s or Duel.settings
    local gap, reach = tonumber(i.gap) or 0, tonumber(i.reach) or 1
    local theirs = tonumber(i.playerReach) or s.unarmedReach
    local outer = theirs + s.margin
    local recent = i.swinging == true or (tonumber(i.swungAgoMs) or 1e9) <= s.swingRecentMs
    if recent and gap <= theirs + s.backstepWithin then
        return { kind = "duelBackstep", dir = "away", step = s.backstep, guard = true }
    end
    if gap < outer - s.tolerance then
        local step = math.max(s.minStep, math.min(s.outStep, outer + 0.1 - gap))
        return { kind = "duelStepOut", dir = "away", step = step, guard = true }
    end
    if gap > outer + s.band + s.farSlack then return nil end
    if i.tired ~= true and i.feintReady == true and reach > theirs + s.feintReachEdge
            and (tonumber(i.roll) or 99) < s.feintChance then
        local step = gap - (theirs + s.feintEdge)
        if step >= s.minStep then return { kind = "duelFeint", dir = "in", step = step } end
    end
    if i.last ~= "duelCircle" then
        return { kind = "duelCircle", dir = "side", step = s.circleStep }
    end
    return { kind = "duelGuard", hold = true, guard = true }
end

function Duel.sideOf(aim)
    aim.meleeDuelCircles = (aim.meleeDuelCircles or 0) + 1
    if aim.meleeDuelSide == nil then aim.meleeDuelSide = 1 end
    if aim.meleeDuelCircles % Duel.settings.circleFlipEvery == 0 then aim.meleeDuelSide = -aim.meleeDuelSide end
    return aim.meleeDuelSide
end

function Duel.countKind(kind)
    local m = Duel.metrics
    if kind == "duelBackstep" then m.backsteps = m.backsteps + 1
    elseif kind == "duelStepOut" then m.stepOuts = m.stepOuts + 1
    elseif kind == "duelCircle" then m.circles = m.circles + 1
    elseif kind == "duelFeint" then m.feints = m.feints + 1
    elseif kind == "duelGuard" then m.guards = m.guards + 1 end
end

function Duel.taunt(actor, shell, target, now)
    local s = Duel.settings
    local data = Duel.dataOf(shell)
    if data == nil or now < (tonumber(data.ProjectALifeDuelTauntAtMs) or -1e12) then return false end
    data.ProjectALifeDuelTauntAtMs = now + s.tauntCooldownMs
    if Duel.roll() >= s.tauntChance then return false end
    local barks = ProjectALife.MeleeBarks
    if barks == nil or type(barks.say) ~= "function" then return false end
    if barks.say(actor, shell, "melee_taunt", target, now) ~= nil then
        Duel.metrics.taunts = Duel.metrics.taunts + 1
        return true
    end
    return false
end

function Duel.step(actor, shell, target, aim, now, c)
    if type(aim) ~= "table" or type(c) ~= "table" or c.hold ~= nil then return nil end
    if not Duel.allowed(actor) or Duel.playerArm(target) ~= "melee" then return nil end
    if not Duel.installed then Duel.install() end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.footPoint) ~= "function" then return nil end
    local sx, sy = combat.xyzOf(shell)
    local tx, ty = combat.xyOf(target)
    if sx == nil or tx == nil then return nil end
    local s = Duel.settings
    Duel.metrics.asked = Duel.metrics.asked + 1
    local swingAt = tonumber(aim.meleeDuelSwingAtMs)
    local theirs = Duel.playerReach(target)
    local plan = Duel.plan({
        gap = c.gap, reach = c.reach, playerReach = theirs, swinging = Duel.swinging(target),
        swungAgoMs = swingAt ~= nil and now - swingAt or nil, tired = c.tired == true,
        feintReady = now >= (tonumber(aim.meleeDuelFeintAtMs) or -1e12), roll = Duel.roll(), last = aim.meleeDuelLast,
    }, s)
    if plan == nil then
        Duel.metrics.far = Duel.metrics.far + 1
        return nil
    end
    local data = Duel.dataOf(shell)
    if plan.guard and data ~= nil then data.ProjectALifeDuelGuardUntilMs = now + s.guardMs end
    aim.meleeDuelLast = plan.kind
    Duel.countKind(plan.kind)
    if plan.hold then
        Duel.taunt(actor, shell, target, now)
        return nil, "hold"
    end
    local fx, fy = tx - sx, ty - sy
    local dx, dy = fx, fy
    if plan.dir == "away" then
        dx, dy = -fx, -fy
    elseif plan.dir == "side" then
        local sign = Duel.sideOf(aim)
        dx, dy = -fy * sign, fx * sign
    end
    local fit = (tonumber(theirs) or s.unarmedReach) + s.margin + s.band + s.farSlack
    local point = combat.footPoint(shell, dx, dy, plan.step, target, plan.dir == "in" and nil or fit)
    if point == nil and plan.dir == "side" then
        point = combat.footPoint(shell, -dx, -dy, plan.step, target, fit)
        if point ~= nil then aim.meleeDuelSide = -(aim.meleeDuelSide or 1) end
    end
    if point == nil then
        Duel.metrics.blocked = Duel.metrics.blocked + 1
        return nil, "hold"
    end
    if plan.kind == "duelFeint" then
        aim.meleeDuelFeintAtMs = now + s.feintCooldownMs
        if data ~= nil then
            local ready = type(combat.meleeReadyAtMs) == "function" and tonumber(combat.meleeReadyAtMs(shell)) or nil
            data.ProjectALifeDuelFeintUntilMs = math.max(now, ready or now) + s.feintHoldMs
        end
    end
    return point, plan.kind
end

function Duel.facing(shell, wielder)
    if type(shell.getForwardDirectionX) ~= "function" or type(shell.getForwardDirectionY) ~= "function" then return false end
    local okX, fx = pcall(shell.getForwardDirectionX, shell)
    local okY, fy = pcall(shell.getForwardDirectionY, shell)
    if not okX or not okY or tonumber(fx) == nil or tonumber(fy) == nil then return false end
    local dx, dy = wielder:getX() - shell:getX(), wielder:getY() - shell:getY()
    local length = math.sqrt(dx * dx + dy * dy)
    local flength = math.sqrt(fx * fx + fy * fy)
    if length < 0.05 or flength < 0.05 then return true end
    return (fx * dx + fy * dy) / (length * flength) >= Duel.settings.parryConeCos
end

function Duel.parryScale(shell, wielder, weapon, now)
    if shell == nil or not Duel.row("melee_parry") or not Duel.isPlayer(wielder) then return 1 end
    if weapon == nil or (type(weapon.isAimedFirearm) == "function" and weapon:isAimedFirearm() == true) then return 1 end
    local data = Duel.dataOf(shell)
    if data == nil or now >= (tonumber(data.ProjectALifeDuelGuardUntilMs) or -1e12) then return 1 end
    if now < (tonumber(data.ProjectALifeDuelParryReadyAtMs) or -1e12) then return 1 end
    if now < (tonumber(data.ProjectALifeStaggerUntilMs) or -1e12) then return 1 end
    local combat = ProjectALife.Combat
    local own = combat ~= nil and type(combat.weaponFor) == "function" and combat.weaponFor(shell) or nil
    if own == nil or type(combat.isRanged) ~= "function" or combat.isRanged(own) then return 1 end
    if type(combat.isUnarmed) == "function" and combat.isUnarmed(own) then return 1 end
    if not Duel.facing(shell, wielder) then return 1 end
    local s = Duel.settings
    data.ProjectALifeDuelParryReadyAtMs = now + s.parryCooldownMs
    Duel.metrics.parryRolls = Duel.metrics.parryRolls + 1
    if Duel.roll() >= s.parryChance then return 1 end
    Duel.metrics.parries = Duel.metrics.parries + 1
    local animations = ProjectALife.Animations
    if animations ~= nil and type(animations.apply) == "function" and type(combat.shovePreset) == "function" then
        local okPreset, preset = pcall(combat.shovePreset, shell, own)
        if okPreset and type(preset) == "string" then pcall(animations.apply, shell, preset) end
    end
    return s.parryScale
end

function Duel.feintHeld(shell, target, now)
    if not Duel.row("melee_duel") or not Duel.isPlayer(target) then return false end
    local data = Duel.dataOf(shell)
    if data == nil then return false end
    local untilMs = tonumber(data.ProjectALifeDuelFeintUntilMs)
    if untilMs == nil then return false end
    if now >= untilMs then
        data.ProjectALifeDuelFeintUntilMs = nil
        return false
    end
    Duel.metrics.feintHolds = Duel.metrics.feintHolds + 1
    return true
end

function Duel.install()
    if Duel.installed then return true end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.strikeHeld) ~= "function" or type(combat.nowMs) ~= "function" then return false end
    local held = combat.strikeHeld
    combat.strikeHeld = function(actor, shell, target, now)
        if Duel.feintHeld(shell, target, tonumber(now) or combat.nowMs()) then return true end
        return held(actor, shell, target, now)
    end
    Duel.installed = true
    return true
end

function Duel.qaLine()
    local m = Duel.metrics
    return "[ALIFE-QA] MeleeDuel: asked=" .. m.asked .. " backsteps=" .. m.backsteps .. " stepOuts=" .. m.stepOuts
        .. " circles=" .. m.circles .. " feints=" .. m.feints .. " guards=" .. m.guards .. " far=" .. m.far
        .. " blocked=" .. m.blocked .. " parries=" .. m.parries .. "/" .. m.parryRolls .. " taunts=" .. m.taunts
end

Duel.install()

return Duel
