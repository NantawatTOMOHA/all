-- Armed guards: garrison members carry the guns players donated.
-- The armory (server) assigns each donated gun to a guard through their memory
-- (memory.jimmyWeapon = { fullType, rounds, loaded }), which A-Life syncs to whichever
-- machine runs their AI. A-Life plans a loadout from the profile when the shell
-- spawns (ProfileHydrator.plan, on that machine); we swap in the assigned gun and
-- its rounds. Death drops use the same plan, so a guard killed in front of you
-- drops the donated gun. A guard already on screen gets it the next time they spawn.
-- A-Life 1.3.14 lets only NPCs whose profile lists a gun use one: the plan says so for a gun we gave them, also with
-- this feature off (the gun is in their saved weapons all the same: Armory.giveWeapon).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local G = { metrics = { armed = 0 } }
J.ArmedGuards = G

local function weaponOf(actor)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    local weapon = memory and memory.jimmyWeapon
    return type(weapon) == "table" and type(weapon.fullType) == "string" and weapon or nil
end

-- A-Life 1.3.14 bars guns for NPCs whose profile has none (the plan's firearmsAuthored, stamped on the shell as it
-- spawns): they'd carry the gun we gave them (an outpost's armory, a gift) and fight with melee. A melee weapon leaves it
-- as the profile says; a type that can't be told here counts as a gun (ours must never be barred). Not behind the
-- feature's switch: with it off the gun still goes into their saved weapons (Armory.giveWeapon), and A-Life puts it back.
function G.authorize(actor, plan)
    local weapon = weaponOf(actor)
    if type(plan) == "table" and weapon ~= nil and J.isFirearmType(weapon.fullType) ~= false then plan.firearmsAuthored = true end
    return plan
end

-- A numbered gift waiting for them (Armory.pendGift, 0.4.4): the machine running them puts it in their hands
-- (Armory.liveTick, and a server's own copy of their shell), so in the plan as well it would be there twice.
local function giftWaiting(actor)
    local weapon = weaponOf(actor)
    local p = weapon and weapon.pending == true and actor.memory.jimmyGiftPending or nil
    if type(p) ~= "table" then return false end
    for _, g in ipairs(p) do if type(g) == "table" and tonumber(g.n) then return true end end
    return false
end

-- The rounds their gun spawns with when A-Life has nothing saved for them: the spare rounds that came with it plus those
-- loaded in it (memory.jimmyWeapon: rounds, loaded). With a saved list A-Life puts back its own saved rounds in place of
-- the plan's (ShellState.apply, Magazines.restore).
function G.rounds(weapon)
    return math.max(0, math.floor(tonumber(weapon.rounds) or 0)) + math.max(0, math.floor(tonumber(weapon.loaded) or 0))
end

function G.apply(actor, plan)
    local weapon = weaponOf(actor)
    if type(plan) ~= "table" or weapon == nil then return plan end
    if giftWaiting(actor) then return G.authorize(actor, plan) end
    plan.weapons = type(plan.weapons) == "table" and plan.weapons or {}
    plan.weapons.primary = weapon.fullType
    plan.ammo = type(plan.ammo) == "table" and plan.ammo or {}
    plan.ammo.primary = G.rounds(weapon)
    plan.ammoMode = type(plan.ammoMode) == "table" and plan.ammoMode or {}
    plan.ammoMode.primary = "rounds"
    G.authorize(actor, plan)
    G.metrics.armed = G.metrics.armed + 1
    return plan
end

J.feature{
    id = "armed_guards", option = "ArmedGuards_Enabled", default = true,
    diag = function(delta, side)
        return { guards_armed = delta("guards_armed", G.metrics.armed) }
    end,
    install = function()
        J.wrap("armed_guards", "ProjectALife.ProfileHydrator", "plan", function(original)
            return function(actor, ...)
                local plan, why = original(actor, ...)
                if plan ~= nil then
                    local ok, result = pcall(J.enabled("armed_guards") and G.apply or G.authorize, actor, plan)
                    if ok then plan = result end
                end
                return plan, why
            end
        end)
    end,
}

return G
