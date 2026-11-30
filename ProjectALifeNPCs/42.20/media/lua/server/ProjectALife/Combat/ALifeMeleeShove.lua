require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeShoveResist"
require "ProjectALife/Shells/ALifeAIFence"
require "ProjectALife/Combat/ALifeCombatCore"
require "ProjectALife/Combat/ALifeMeleeShoveShared"

ProjectALife = ProjectALife or {}

local Shove = ProjectALife.MeleeShove

function Shove.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("melee_jugg_shove") == true
end

function Shove.roll()
    if type(ZombRand) == "function" then return ZombRand(100) end
    return 99
end

function Shove.heavy(shell)
    local jugg = ProjectALife.Juggernaut
    if shell == nil or jugg == nil or type(jugg.heavyBody) ~= "function" then return false end
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("perfc_shove_heavy") == true then
        return jugg.heavyBody(shell) == true
    end
    local ok, heavy = pcall(jugg.heavyBody, shell)
    return ok and heavy == true
end

function Shove.applies(shell)
    return Shove.on() and Shove.heavy(shell)
end

function Shove.chance()
    local s = Shove.settings
    local percent = (tonumber(s.normalStaggerPercent) or 100) * (tonumber(s.juggernautScale) or 0)
    if percent < 0 then return 0 end
    if percent > 100 then return 100 end
    return percent
end

function Shove.decide(data, now, rolled)
    if type(data) ~= "table" then return "resisted" end
    if now < (tonumber(data.ProjectALifeJuggShoveReadyAtMs) or -1e12) then return "cooling" end
    if (tonumber(rolled) or 100) < Shove.chance() then return "staggered" end
    return "resisted"
end

function Shove.open(shell, data, now)
    local s = Shove.settings
    local untilMs = now + (tonumber(s.windowMs) or 1200)
    data.ProjectALifeJuggOpenUntilMs = untilMs
    data.ProjectALifeJuggShoveReadyAtMs = untilMs + (tonumber(s.cooldownMs) or 0)
    if (tonumber(data.ProjectALifeStaggerUntilMs) or -1e12) < untilMs then data.ProjectALifeStaggerUntilMs = untilMs end
    local animations = ProjectALife.Animations
    if animations ~= nil and type(animations.apply) == "function" then
        local hurt = ProjectALife.HurtAnim
        local okHurt, handled = false, false
        if hurt ~= nil then okHurt, handled = pcall(hurt.react, shell, { dir = "front", stagger = true }) end
        if not (okHurt and handled == true) then pcall(animations.apply, shell, "hit_react") end
    end
    return untilMs
end

function Shove.onShove(shell, now, rolled)
    local data = Shove.dataOf(shell)
    if data == nil then return "resisted" end
    local m = Shove.metrics
    m.asked = m.asked + 1
    local verdict = Shove.decide(data, now, rolled)
    if verdict == "staggered" then
        Shove.open(shell, data, now)
        m.staggered = m.staggered + 1
    elseif verdict == "cooling" then
        m.cooling = m.cooling + 1
    else
        m.resisted = m.resisted + 1
    end
    return verdict
end

function Shove.windowOpen(shell, now)
    local data = Shove.dataOf(shell)
    return data ~= nil and (tonumber(now) or 0) < (tonumber(data.ProjectALifeJuggOpenUntilMs) or -1e12)
end

function Shove.holdsFire(shell, now)
    return Shove.applies(shell) and Shove.windowOpen(shell, now)
end

function Shove.damageScale(shell, now)
    if not Shove.holdsFire(shell, now) then return 1 end
    return math.max(1, tonumber(Shove.settings.damageTakenScale) or 1)
end

function Shove.scaleTarget(before, target, scale)
    before, target, scale = tonumber(before), tonumber(target), tonumber(scale) or 1
    if before == nil or target == nil or scale == 1 or target >= before then return target end
    local scaled = before - (before - target) * scale
    if scaled < 0 then scaled = 0 end
    if scaled > before then scaled = before end
    return scaled
end

function Shove.blowScale(shell, wielder, weapon, now)
    local scale = Shove.damageScale(shell, now)
    if scale > 1 then Shove.metrics.bonusHits = Shove.metrics.bonusHits + 1 end
    local duel = ProjectALife.MeleeDuel
    if duel ~= nil and type(duel.parryScale) == "function" then
        local ok, parry = pcall(duel.parryScale, shell, wielder, weapon, now)
        if ok and tonumber(parry) ~= nil and parry < 1 then
            Shove.metrics.parried = Shove.metrics.parried + 1
            scale = scale * parry
        end
    end
    return scale
end

function Shove.identity(shell, data)
    local uid, generation = data.ProjectALifeUID, data.ProjectALifeGeneration
    if uid == nil and type(shell.GetVariable) == "function" then
        local okUid, value = pcall(shell.GetVariable, shell, "ALifeUID")
        local okGen, gen = pcall(shell.GetVariable, shell, "ALifeGeneration")
        if okUid then uid = value end
        if okGen then generation = tonumber(gen) end
    end
    if type(uid) ~= "string" or uid == "" then return nil end
    return uid, generation
end

function Shove.push(shell, now)
    local data = Shove.dataOf(shell)
    if data == nil then return false end
    local uid, generation = Shove.identity(shell, data)
    if uid == nil then return false end
    if type(shell.getOwnerPlayer) ~= "function" then return false end
    local okOwner, owner = pcall(shell.getOwnerPlayer, shell)
    if not okOwner or owner == nil then return false end
    local message = { uid = uid, generation = generation,
        ms = math.max(0, (tonumber(data.ProjectALifeJuggOpenUntilMs) or now) - now),
        readyMs = math.max(0, (tonumber(data.ProjectALifeJuggShoveReadyAtMs) or now) - now) }
    local executor = ProjectALife.Executor
    if executor ~= nil and type(executor.adapters) == "table" and type(executor.adapters.sendTo) == "function" then
        executor.adapters.sendTo(owner, "meleeStagger", message)
    elseif type(sendServerCommand) == "function" then
        pcall(sendServerCommand, owner, "ProjectALife", "meleeStagger", message)
    else
        return false
    end
    Shove.metrics.pushed = Shove.metrics.pushed + 1
    return true
end

function Shove.rebuildHealth(shell, player, extra)
    local fence = ProjectALife.AIFence
    if extra <= 0 or fence == nil or type(fence.realHealth) ~= "function" then return end
    local health = math.max(0, fence.realHealth(shell) - extra)
    local simulation = ProjectALife.ShellSimulation
    if simulation ~= nil and type(simulation.setHealth) == "function" then simulation.setHealth(shell, health)
    elseif type(shell.setHealth) == "function" then shell:setHealth(health) end
    if health <= 0 and type(shell.Kill) == "function" then shell:Kill(player) end
end

function Shove.install()
    if Shove.installed then return true end
    local fence, combat, resist = ProjectALife.AIFence, ProjectALife.Combat, ProjectALife.ShoveResist
    if fence == nil or combat == nil or resist == nil then return false end
    if type(fence.playerStagger) ~= "function" or type(fence.remoteShove) ~= "function"
            or type(fence.weighBlow) ~= "function" or type(fence.applyRemoteHit) ~= "function"
            or type(combat.attackIncapacitated) ~= "function" or type(resist.percent) ~= "function" then
        return false
    end
    local percent = resist.percent
    resist.percent = function(shell, value, now)
        if Shove.applies(shell) then
            Shove.metrics.knockdownsRefused = Shove.metrics.knockdownsRefused + 1
            return 0
        end
        return percent(shell, value, now)
    end
    local stagger = fence.playerStagger
    fence.playerStagger = function(shell, shove, weapon, now)
        if shove == true and Shove.applies(shell) then
            return Shove.onShove(shell, tonumber(now) or Shove.now(), Shove.roll()) == "staggered"
        end
        return stagger(shell, shove, weapon, now)
    end
    local remote = fence.remoteShove
    fence.remoteShove = function(shell, player, stomp)
        local dealt = remote(shell, player, stomp)
        if stomp ~= true and Shove.applies(shell) then
            local now = Shove.now()
            if Shove.onShove(shell, now, Shove.roll()) == "staggered" then Shove.push(shell, now) end
        end
        return dealt
    end
    local weigh = fence.weighBlow
    fence.weighBlow = function(shell, wielder, bodyPart, weapon, plain)
        local pending = fence.pendingHit ~= nil and fence.pendingHit[shell] or nil
        local before = pending ~= nil and pending.target or nil
        if before == nil and shell ~= nil and type(fence.realHealth) == "function" then before = fence.realHealth(shell) end
        local target = weigh(shell, wielder, bodyPart, weapon, plain)
        if target == nil or before == nil then return target end
        local used = weapon
        if used == nil and plain ~= true and type(fence.heldWeapon) == "function" then used = fence.heldWeapon(wielder) end
        local scale = Shove.blowScale(shell, wielder, used, Shove.now())
        if scale == 1 then return target end
        local scaled = Shove.scaleTarget(before, target, scale)
        local row = fence.pendingHit ~= nil and fence.pendingHit[shell] or nil
        if row ~= nil and row.target == target then row.target = scaled end
        return scaled
    end
    local applyRemote = fence.applyRemoteHit
    fence.applyRemoteHit = function(shell, player, weapon, bodyPart, shielded)
        local dealt = applyRemote(shell, player, weapon, bodyPart, shielded)
        local scale = Shove.damageScale(shell, Shove.now())
        if (tonumber(dealt) or 0) > 0 and scale > 1 then
            Shove.metrics.bonusHits = Shove.metrics.bonusHits + 1
            local extra = dealt * (scale - 1)
            pcall(Shove.rebuildHealth, shell, player, extra)
            dealt = dealt + extra
        end
        return dealt
    end
    local incapacitated = combat.attackIncapacitated
    combat.attackIncapacitated = function(shell)
        if Shove.holdsFire(shell, Shove.now()) then return true end
        return incapacitated(shell)
    end
    Shove.installed = true
    return true
end

function Shove.qaLine()
    local m = Shove.metrics
    return "[ALIFE-QA] MeleeShove: asked=" .. m.asked .. " staggered=" .. m.staggered .. " resisted=" .. m.resisted
        .. " cooling=" .. m.cooling .. " noKnockdown=" .. m.knockdownsRefused .. " bonusHits=" .. m.bonusHits
        .. " parried=" .. m.parried .. " pushed=" .. m.pushed .. " applied=" .. m.applied
end

Shove.install()

return Shove
