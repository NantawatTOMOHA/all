-- TDDUP v1.1.0 - inactive spouse IsoPlayer shell safety.
--
-- This is only inactive-IsoPlayer shell protection, not a gameplay health or treatment system.
-- The spouse is an inactive IsoPlayer shell. Build 42 can let vanilla health/death processing
-- convert that shell into a corpse, which breaks companion ownership. Keep the engine shell
-- alive/invulnerable while leaving native hunger/thirst/fatigue stats untouched.
--
-- No custom wound ledger, treatment state, rescue state, or revive state is created.

TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.Private = TDDUPCompanionCore.Private or {}
local P = TDDUPCompanionCore.Private
local S = TDDUPCompanionCore.state or {}

local JAVA_GUARD_CLASS = "tddup.v28ij.death.TDDUPDeathGuard"

local function once(key, message)
    if P.once then
        P.once(key, message)
    elseif P.log then
        P.log(message)
    else
        print("[TDDUP ShellSafety] " .. tostring(message))
    end
end

local function bodyDamage(npc)
    local bd = nil
    pcall(function()
        if npc and npc.getBodyDamage then bd = npc:getBodyDamage() end
    end)
    return bd
end

function P.resolveSpouseDeathGuardClass()
    if S.deathGuardJavaClassResolved == true then
        return S.deathGuardJavaClass or nil
    end

    S.deathGuardJavaClassResolved = true
    S.deathGuardJavaClass = false

    if not (luajava and luajava.bindClass) then
        once("shell_safety_no_luajava",
            "Java death guard unavailable; Lua shell safety remains active.")
        return nil
    end

    local ok, cls = pcall(function() return luajava.bindClass(JAVA_GUARD_CLASS) end)
    if ok and cls then
        S.deathGuardJavaClass = cls
        once("shell_safety_java_resolved", "Inactive-spouse Java death guard resolved.")
        return cls
    end

    once("shell_safety_java_missing",
        "Java death guard class not found; Lua shell safety remains active.")
    return nil
end

function P.armSpouseDeathGuard(npc, reason)
    if not npc or S.deathGuardEnabled ~= true then return false end
    local cls = P.resolveSpouseDeathGuardClass()
    if not cls then return false end

    local ok, armed = pcall(function()
        return cls:arm(npc, tostring(reason or "shell-safety"))
    end)
    if not ok then
        ok, armed = pcall(function()
            return cls.arm(npc, tostring(reason or "shell-safety"))
        end)
    end

    if ok and armed == true then
        S.deathGuardArmedNpc = npc
        return true
    end

    once("shell_safety_arm_failed",
        "Java death guard resolved but the inactive spouse shell could not be armed.")
    return false
end

function P.maintainSpouseShellSafety(npc, reason)
    if not npc or S.shellSafetyEnabled == false then return false end
    if S.npc and npc ~= S.npc then return false end

    if S.deathGuardArmedNpc ~= npc then
        P.armSpouseDeathGuard(npc, reason or "shell-safety")
    end

    pcall(function()
        if npc.setInvulnerable then npc:setInvulnerable(true) end
    end)
    pcall(function()
        if npc.setHealth then npc:setHealth(1.0) end
    end)

    local bd = bodyDamage(npc)
    if bd then
        pcall(function()
            if bd.RestoreToFullHealth then bd:RestoreToFullHealth() end
        end)
    end

    S.lastShellSafetyTick = tonumber(S.tick) or 0
    S.lastShellSafetyReason = tostring(reason or "tick")
    S.shellSafetyPasses = (tonumber(S.shellSafetyPasses) or 0) + 1
    return true
end

-- Compatibility alias for older external/private helpers. It is shell protection only.
P.maintainAIHealthFirewall = P.maintainSpouseShellSafety

local function onPlayerUpdate(character)
    if not character then return end

    -- Preserve the existing spouse/player collision isolation without creating another hook.
    if P.clearSpouseCausedPlayerBump then
        local active = nil
        pcall(function() if getSpecificPlayer then active = getSpecificPlayer(0) end end)
        if not active then pcall(function() if getPlayer then active = getPlayer() end end) end
        if active then P.clearSpouseCausedPlayerBump(active) end
    end

    if character ~= S.npc then return end
    P.maintainSpouseShellSafety(character, "player-update")
end

function TDDUPCompanionCore.ShellSafetyStatus()
    local npc = S.npc
    local dead, invulnerable = nil, nil
    pcall(function() if npc and npc.isDead then dead = npc:isDead() end end)
    pcall(function() if npc and npc.isInvulnerable then invulnerable = npc:isInvulnerable() end end)
    local status = {
        npc = npc ~= nil,
        dead = dead,
        invulnerable = invulnerable,
        javaResolved = S.deathGuardJavaClassResolved == true and S.deathGuardJavaClass ~= false,
        javaArmed = npc ~= nil and S.deathGuardArmedNpc == npc,
        passes = tonumber(S.shellSafetyPasses) or 0,
        lastReason = S.lastShellSafetyReason,
        medicalSystem = false,
    }
    print("[TDDUP ShellSafety] npc=" .. tostring(status.npc)
        .. " dead=" .. tostring(status.dead)
        .. " invulnerable=" .. tostring(status.invulnerable)
        .. " javaArmed=" .. tostring(status.javaArmed)
        .. " passes=" .. tostring(status.passes)
        .. " gameplayHealthSystem=false")
    return status
end

-- Keep older diagnostic entry points from erroring, but report the new stripped model.
TDDUPCompanionCore.HF62HealthIsolationStatus = TDDUPCompanionCore.ShellSafetyStatus
TDDUPCompanionCore.HF61DeathGuardStatus = TDDUPCompanionCore.ShellSafetyStatus

if Events and Events.OnPlayerUpdate and S.shellSafetyPlayerUpdateHooked ~= true then
    Events.OnPlayerUpdate.Add(onPlayerUpdate)
    S.shellSafetyPlayerUpdateHooked = true
end

if Events and Events.OnPlayerDeath and S.shellSafetyDeathAuditHooked ~= true then
    Events.OnPlayerDeath.Add(function(player)
        if player ~= S.npc then return end
        print("[TDDUP ShellSafety WARNING] inactive spouse reached OnPlayerDeath")
        S.shellSafetyDeathAuditHookedEscape = true
    end)
    S.shellSafetyDeathAuditHooked = true
end

print("[TDDUP ShellSafety v1.1.0] loaded gameplayHealthSystem=false inactiveSpouseProtected=true")
