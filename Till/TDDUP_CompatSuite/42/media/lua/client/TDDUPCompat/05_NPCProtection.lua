require "TDDUPCompat/00_Core"
local C = TDDUPCompat
if C.NPCProtection then return end
local G = {}
C.NPCProtection = G

local function active()
    return Theodore ~= nil or BTF ~= nil or ProjectALife ~= nil
        or Bridge ~= nil or BridgeSeatPuppet ~= nil
end

G.active = active

local function ask(fn, ...)
    if type(fn) == "function" then
        local ok, value = pcall(fn, ...)
        if ok then return value end
    end
end

-- Stay With Me v0.6.8: body and vehicle render puppet are distinct IsoZombies.
-- Do not infer allegiance from invulnerability, outfit, gender or actor class.
local function variable(z, key)
    local ok, value = pcall(function() return z:getVariableBoolean(key) end)
    return ok and value == true
end

local function data(z)
    local ok, md = pcall(function()
        if z:hasModData() then return z:getModData() end
    end)
    if ok then return md end
end

function G.isStayWithMe(z)
    if not z or not C.isSP() then return false end
    -- Explicit Stay With Me body markers are authoritative even when the optional
    -- Lua bridge has not initialized (or is absent). Bridge APIs are extra evidence.
    if variable(z, "NotAloneBody") or variable(z, "SWMSeatPuppet") then return true end
    local md = data(z)
    if md and (md.notAloneBody == true or md.swmSeatPuppet == true) then return true end
    if Bridge and ask(Bridge.isCompanion, z) == true then return true end
    return BridgeSeatPuppet ~= nil and ask(BridgeSeatPuppet.is, z) == true
end

-- Re-evaluate allegiance on every decision. Both BTF and A-Life can reuse bodies.
function G.protected(z)
    if not z then return false end
    -- Check explicit SWM identity before provider activation gates. A missing
    -- optional bridge must never turn a known companion into a valid attack target.
    if G.isStayWithMe(z) then return true end
    if not active() then return false end
    local md = data(z)
    if Theodore and ((md and md.isTheodore == true) or ask(Theodore.isHisZombie, z)) then
        return true
    end
    if BTF and ((md and md.BTF_NpcId ~= nil) or ask(BTF.Npc and BTF.Npc.isNpcZombie,z)==true) then
        local link = BTF.PetsLink
        local hostile=ask(link and link.hostile,z)
        if hostile~=nil then return hostile~=true end
        -- A missing record during spawn/restore is not permission to attack.
        return ask(link and link.friendly, z) ~= false
    end
    if ProjectALife then
        local interop = ProjectALife.Interop
        if (md and (md.ProjectALifeOwned == true or md.ProjectALifeActor == true))
            or ask(interop and interop.isNpc, z) then
            local a = ProjectALife.CompanionDogsAdapter
            local player = C.getControl()
            if not a or not player or ask(a.stanceOf, z, player) ~= "hostile" then return true end
            -- Require explicit clearance from all three exceptions on a hostile body.
            return ask(a.ownedBy, z, player, ask(a.nowMs) or 0) ~= false
                or ask(a.surrendered, z) ~= false or ask(a.injuredDown, z) ~= false
        end
    end
    return false
end

local function spouse(attacker)
    local state = TDDUPCompanionCore and TDDUPCompanionCore.state
    return attacker ~= nil and state ~= nil and state.npc == attacker
        and attacker ~= C.getControl() and not state.directControlActive
end

local function blockedHit(z, attacker)
    return spouse(attacker) and G.protected(z)
end

local installed = {}
local function wrap(t, name, factory)
    if t and type(t[name]) == "function" and not installed[name] then
        t[name] = factory(t[name])
        installed[name] = true
    end
end

-- P16.10: HF91's local charge scan calls Private.supportIsZombie dynamically.
-- Scope the eligibility filter to that synchronous routine only. Do not change
-- the ordinary classifier, engine collision, or any charge mechanics elsewhere.
local function installCharge(p)
    if not p or type(p.supportIsZombie) ~= "function" then return end
    wrap(p, "updateChargeZombieImpact", function(original)
        return function(npc, brain, player)
            -- Keep the protected-body filter active even when the optional provider bridge is absent.
            local classifier = p.supportIsZombie
            if type(classifier) ~= "function" then return false, "compat-charge-no-classifier" end
            p.supportIsZombie = function(z)
                -- Never throw into HF91's classifier: it would use its class-name
                -- fallback and could accidentally admit a protected body.
                local ok, eligible = pcall(function()
                    if classifier(z) ~= true then return false end
                    if G.protected(z) then return false end
                    return type(p.zombieIsValid) == "function" and p.zombieIsValid(z) == true
                end)
                return ok == true and eligible == true
            end
            local ok, result, reason = pcall(original, npc, brain, player)
            p.supportIsZombie = classifier
            if not ok then error(result) end
            return result, reason
        end
    end)
end

local function install()
    if not C.isSP() then return end
    local p = TDDUPCompanionCore and TDDUPCompanionCore.Private
    installCharge(p)
    if not p then return end
    wrap(p, "zombieIsValid", function(original)
        return function(z)
            return original(z) and not G.protected(z)
        end
    end)
    local function clearProtectedTarget(npc, brain)
        local state = TDDUPCompanionCore.state
        state.pendingHit = nil
        state.supportTargetZombieRef = nil
        state.lastTargetZombieRef = nil
        state.lastTargetId = nil
        if brain then
            brain.targetZombie = nil
            brain.attackConfirmed = false
            brain.lastAction = "compat-protected-npc"
        end
        if p.clearHeldAttackState then pcall(p.clearHeldAttackState, npc) end
    end
    wrap(p, "attackZombie", function(original)
        return function(npc, brain, z, ...)
            if G.protected(z) then clearProtectedTarget(npc, brain); return end
            return original(npc, brain, z, ...)
        end
    end)
    wrap(p, "javaCombatTick", function(original)
        return function(npc, brain, z, ...)
            if G.protected(z) then
                clearProtectedTarget(npc, brain)
                return false, "protected-npc"
            end
            return original(npc, brain, z, ...)
        end
    end)
    wrap(p, "finalizeZombieDeath", function(original)
        return function(npc, z, ...)
            if G.protected(z) then return false end
            return original(npc, z, ...)
        end
    end)
    -- HF91's "supportMode and false or nil" evaluates to nil. Supply an explicit
    -- false so Java cannot acquire a second target outside the filtered Lua scan.
    wrap(p, "javaCompanionAuthorityTick", function(original)
        return function(npc, brain, player, override)
            -- Filter Java-side target acquisition even when no optional provider bridge is active.
            local state = TDDUPCompanionCore.state
            if not state.supportCombatEnabled and state.protect and override ~= false then
                local z, distance = p.findNearestZombie(npc)
                if z then
                    p.attackZombie(npc, brain, z, distance)
                    return true, "compat-filtered-combat"
                end
                if p.isJavaCombatTaskActive(npc) then p.clearHeldAttackState(npc) end
            end
            return original(npc, brain, player, false)
        end
    end)

    if not active() then return end
    local h = BTF and BTF.Combat and BTF.Combat.Health
    wrap(h, "damage", function(original)
        return function(z, rec, amount, kind, attacker, ...)
            if blockedHit(z, attacker) then return false end
            return original(z, rec, amount, kind, attacker, ...)
        end
    end)
    wrap(h, "forgiven", function(original)
        return function(rec, attacker, dead)
            if spouse(attacker) and rec then
                local r = BTF.Npc and BTF.Npc.Registry
                if r and r.live and G.protected(r.live[rec.id]) then return true end
            end
            return original(rec, attacker, dead)
        end
    end)
    local fence = ProjectALife and ProjectALife.AIFence
    wrap(fence, "companionSpared", function(original)
        return function(z, attacker)
            return blockedHit(z, attacker) or original(z, attacker)
        end
    end)
end

if C.isSP() then
    Events.OnGameStart.Add(function()
        install()
        print("[CompatSuite P16.11] charge protection: installed=" .. tostring(installed.updateChargeZombieImpact == true)
            .. " scope=charge-only providerActive=" .. tostring(active()))
        if active() then
            print("[CompatSuite P16.11] NPC protection: selection=" .. tostring(installed.zombieIsValid == true)
                .. " attack=" .. tostring(installed.attackZombie == true)
                .. " SWM=" .. tostring(Bridge ~= nil)
                .. " java=" .. tostring(installed.javaCompanionAuthorityTick == true)
                .. " BTF damage=" .. tostring(installed.damage == true)
                .. " A-Life damage=" .. tostring(installed.companionSpared == true))
        end
    end)
    Events.OnCreatePlayer.Add(install)
    -- Per actual victim, including a second body in the same swing. Providers'
    -- separate Lua health records are protected above. No global hit hook.
    Events.OnHitZombie.Add(function(z, attacker)
        if blockedHit(z, attacker) and z.setAvoidDamage then z:setAvoidDamage(true) end
    end)
end
