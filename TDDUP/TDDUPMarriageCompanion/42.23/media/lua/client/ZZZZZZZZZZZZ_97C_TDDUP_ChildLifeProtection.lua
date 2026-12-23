-- HF67G3M0.22 Child Engine-Life Protection
--
-- Purpose:
--   Give the live child IsoPlayer the same *engine-shell* life protection philosophy
--   used by the spouse, while keeping child life protection isolated from spouse systems.
--
-- Rules:
--   * Child still runs away from zombies and keeps normal movement/needs.
--   * Vanilla character health/body damage are compatibility state only.
--   * No spouse incapacitation, rescue-drag, revive, or corpse workflow.
--   * No teleport, no combat, no animation ownership.
--   * Does NOT register the child as a companion or local player.
--
-- Important:
--   This module protects a live child actor. It intentionally does not attempt to
--   resurrect an actor that has already entered the engine's dead/corpse state.
--   Load a pre-death save for the first protected test.

TDDUPChildLifeProtection = TDDUPChildLifeProtection or {}
local C = TDDUPChildLifeProtection

C.VERSION = "0.1-hf67g3m22-child-engine-life-firewall"
C.enabled = true
C.tick = tonumber(C.tick) or 0
C.actor = C.actor or nil
C.protectionPasses = tonumber(C.protectionPasses) or 0
C.bodyRestorePasses = tonumber(C.bodyRestorePasses) or 0
C.lastReason = C.lastReason or "not_run"
C.deadEscapeDetected = C.deadEscapeDetected == true
C.lastLogTick = tonumber(C.lastLogTick) or -99999

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback, b, c end
        return a, b, c
    end
    print("[TDDUPChildLife] " .. tostring(label) .. " failed: " .. tostring(a))
    return fallback
end

local function num(v, fallback)
    if v == nil then return fallback end
    if type(v) == "number" then return v end
    local okText, text = pcall(tostring, v)
    if not okText or text == nil then return fallback end
    local okNum, n = pcall(tonumber, text)
    if okNum and n ~= nil then return n end
    return fallback
end

local function resolveChild()
    if TDDUPChildLocomotion
        and type(TDDUPChildLocomotion.ResolveChild) == "function" then
        local a = select(1, TDDUPChildLocomotion.ResolveChild())
        if a then return a, "ChildLocomotion.ResolveChild" end
    end

    if TDDUPMorph and type(TDDUPMorph.GetLastActor) == "function" then
        local a = safe("TDDUPMorph.GetLastActor",
            function() return TDDUPMorph.GetLastActor() end, nil)
        if a then return a, "TDDUPMorph.GetLastActor" end
    end

    local W = WolfBondChildhood
    if W then
        local P35J = W.P35JPartyStyleChildCreatorAdoptionProbe
        if P35J and P35J.lastActor then
            return P35J.lastActor, "P35J.lastActor"
        end
        local P35D = W.P35DChildIsoPlayerLaneShellRetirement
        if P35D and P35D.activeChildActor then
            return P35D.activeChildActor, "P35D.activeChildActor"
        end
    end

    return nil, "child_not_found"
end

local function actorName(actor)
    if not actor then return "nil" end
    local full = safe("getFullName",
        function()
            if actor.getFullName then return actor:getFullName() end
            return nil
        end, nil)
    if full and tostring(full) ~= "" then return tostring(full) end

    local desc = safe("getDescriptor",
        function()
            if actor.getDescriptor then return actor:getDescriptor() end
            return nil
        end, nil)
    if desc then
        local first = safe("descriptor.forename",
            function()
                if desc.getForename then return desc:getForename() end
                return nil
            end, nil)
        local last = safe("descriptor.surname",
            function()
                if desc.getSurname then return desc:getSurname() end
                return nil
            end, nil)
        local n = tostring(first or "")
        if last and tostring(last) ~= "" then
            n = n .. (n ~= "" and " " or "") .. tostring(last)
        end
        if n ~= "" then return n end
    end

    return tostring(actor)
end

local function isDead(actor)
    if not actor then return false end
    if actor.isDead then
        return safe("isDead", function() return actor:isDead() end, false) == true
    end
    return false
end

local function getBodyDamage(actor)
    if not actor or not actor.getBodyDamage then return nil end
    return safe("getBodyDamage", function() return actor:getBodyDamage() end, nil)
end

local function restoreEngineBody(actor)
    local bd = getBodyDamage(actor)
    if not bd then return false, "no_bodydamage" end

    if bd.RestoreToFullHealth then
        local ok = safe("BodyDamage.RestoreToFullHealth",
            function()
                bd:RestoreToFullHealth()
                return true
            end, false)
        if ok == true then
            C.bodyRestorePasses = C.bodyRestorePasses + 1
            return true, "RestoreToFullHealth"
        end
    end

    if bd.getBodyParts then
        local restored = safe("BodyDamage.parts",
            function()
                local parts = bd:getBodyParts()
                if not parts then return false end
                for i = 0, parts:size() - 1 do
                    local bp = parts:get(i)
                    if bp and bp.RestoreToFullHealth then
                        bp:RestoreToFullHealth()
                    end
                end
                return true
            end, false)
        if restored == true then
            C.bodyRestorePasses = C.bodyRestorePasses + 1
            return true, "part_restore"
        end
    end

    return false, "restore_unavailable"
end

local function markProtected(actor, reason)
    if not actor or not actor.getModData then return end
    local md = safe("getModData", function() return actor:getModData() end, nil)
    if not md then return end

    md.TDDUPChildLifeProtected = true
    md.TDDUPChildLifeProtectionVersion = C.VERSION
    md.TDDUPChildEngineHealthAuthority = false
    md.TDDUPChildLifeProtectionReason = tostring(reason or "unspecified")
end

-- Fast pass: keep the two engine-level invariants asserted continuously.
-- This is intentionally separate from the slower BodyDamage cleanup.
local function assertEngineLife(actor, reason)
    if not C.enabled or not actor then return false, "disabled_or_missing" end

    if isDead(actor) then
        C.deadEscapeDetected = true
        C.actor = actor
        C.lastReason = "already_dead:" .. tostring(reason or "unknown")
        return false, "already_dead"
    end

    if actor.setInvulnerable then
        safe("setInvulnerable(true)",
            function()
                actor:setInvulnerable(true)
                return true
            end, false)
    end

    if actor.setHealth then
        safe("setHealth(1.0)",
            function()
                actor:setHealth(1.0)
                return true
            end, false)
    end

    markProtected(actor, reason)

    C.actor = actor
    C.protectionPasses = C.protectionPasses + 1
    C.lastReason = tostring(reason or "unspecified")
    return true, "engine_life_asserted"
end

function C.Protect(actor, reason, restoreBody)
    actor = actor or select(1, resolveChild())
    if not actor then return false, "child_not_found" end

    local ok, why = assertEngineLife(actor, reason)
    if ok ~= true then return ok, why end

    if restoreBody == true then
        restoreEngineBody(actor)
    end

    return true, why
end

function C.Status()
    local actor = C.actor or select(1, resolveChild())
    local invulnerable = nil
    local health = nil
    local dead = nil
    local bodyHealth = nil

    if actor then
        if actor.isInvulnerable then
            invulnerable = safe("status.isInvulnerable",
                function() return actor:isInvulnerable() end, nil)
        end
        if actor.getHealth then
            health = num(safe("status.getHealth",
                function() return actor:getHealth() end, nil), nil)
        end
        dead = isDead(actor)
        local bd = getBodyDamage(actor)
        if bd then
            if bd.getOverallBodyHealth then
                bodyHealth = num(safe("status.getOverallBodyHealth",
                    function() return bd:getOverallBodyHealth() end, nil), nil)
            elseif bd.getHealth then
                bodyHealth = num(safe("status.getBodyHealth",
                    function() return bd:getHealth() end, nil), nil)
            end
        end
    end

    local s = {
        version = C.VERSION,
        actor = actor,
        actorName = actorName(actor),
        invulnerable = invulnerable,
        health = health,
        bodyHealth = bodyHealth,
        dead = dead,
        protectionPasses = C.protectionPasses,
        bodyRestorePasses = C.bodyRestorePasses,
        javaDeathGuard = false,
        lastReason = C.lastReason,
    }

    print("[TDDUPChildLife] STATUS"
        .. " version=" .. tostring(s.version)
        .. " actor=" .. tostring(s.actorName)
        .. " invulnerable=" .. tostring(s.invulnerable)
        .. " health=" .. tostring(s.health)
        .. " bodyHealth=" .. tostring(s.bodyHealth)
        .. " dead=" .. tostring(s.dead)
        .. " passes=" .. tostring(s.protectionPasses)
        .. " bodyRestores=" .. tostring(s.bodyRestorePasses)
        .. " javaDeathGuard=false"
        .. " reason=" .. tostring(s.lastReason))

    return s
end

function TDDUP_ChildLifeProtection_Status()
    return C.Status()
end

local function onPlayerUpdate(character)
    if not C.enabled or not character then return end
    if TDDUPChildPassive_IsSuspended and TDDUPChildPassive_IsSuspended() == true then return end

    local child = C.actor
    if not child then
        child = select(1, resolveChild())
    end
    if not child or character ~= child then return end

    -- Cheap every-update assertion. BodyDamage cleanup is handled by OnTick.
    assertEngineLife(child, "OnPlayerUpdate")
end

local function onTick()
    C.tick = C.tick + 1
    if not C.enabled then return end
    local passiveSuspended = TDDUPChildPassive_IsSuspended and TDDUPChildPassive_IsSuspended() == true
    if passiveSuspended and (C.tick % 30) ~= 0 then return end

    local child = C.actor
    if not child or C.tick % 15 == 0 then
        local resolved = select(1, resolveChild())
        if resolved then child = resolved end
    end
    if not child then return end

    -- Assert invulnerability/character-health every tick so the protection exists
    -- even for an unregistered/non-local child IsoPlayer.
    local ok, why = assertEngineLife(child, "OnTick")
    if ok ~= true then
        if why == "already_dead" and C.tick - C.lastLogTick >= 120 then
            C.lastLogTick = C.tick
            print("[TDDUPChildLife] WARNING child actor is already dead; "
                .. "load a pre-death save before testing life protection actor="
                .. actorName(child))
        end
        return
    end

    -- Clear any vanilla wound/body-damage residue periodically. Child gameplay
    -- wounds are not authoritative for the protected child shell.
    if (passiveSuspended and C.tick % 120 == 0) or ((not passiveSuspended) and C.tick % 12 == 0) then
        restoreEngineBody(child)
    end

    if C.tick % 600 == 0 then
        print("[TDDUPChildLife] protected actor=" .. actorName(child)
            .. " invulnerable=true engineHealthAuthority=false"
            .. " isolatedLifeProtection=true")
    end
end

local function onPlayerDeath(player)
    local child = C.actor or select(1, resolveChild())
    if not player or not child or player ~= child then return end

    C.deadEscapeDetected = true
    print("[TDDUPChildLife] HARD FAILURE child reached OnPlayerDeath"
        .. " actor=" .. actorName(player)
        .. " isolatedLifeProtection=true")
end

if Events and Events.OnPlayerUpdate then
    Events.OnPlayerUpdate.Add(onPlayerUpdate)
end
if Events and Events.OnTick then
    Events.OnTick.Add(onTick)
end
if Events and Events.OnPlayerDeath then
    Events.OnPlayerDeath.Add(onPlayerDeath)
end

print("[TDDUPChildLife] loaded " .. C.VERSION
    .. " engineInvulnerable=true"
    .. " engineHealthNeutralized=true"
    .. " bodyDamageNeutralized=true"
    .. " javaDeathGuard=false"
    .. " teleport=false"
    .. " combat=false")
