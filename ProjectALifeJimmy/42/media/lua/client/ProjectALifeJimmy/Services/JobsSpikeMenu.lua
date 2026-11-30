-- The jobs spikes (docs/jobs-plan.md §4): admin right-click a tree > [A-Life Jimmy] > Debug > Jobs (spike). T1: fell it
-- from the server with no character (Damage, as an axe's hits would, or a plain topple), and see that every player sees
-- it go and its logs land; T2: the chop's hit effects (the ChopTree sound, the tree's shudder, the noise zombies hear) as
-- the machine running the nearest NPC would play them. The acts themselves (chop, saw, hammer, forage, the tool in the
-- right hand: T2, T3) are in Animations (spike). On a container, T4: a harvest made into it on the server, for a
-- second player to open and a relog to keep; on an empty outdoor square, T5: a young tree planted there on the server,
-- to see on every client and watch grow. Results: "[ALIFE-JIMMY] jobs spike:" lines in console.txt.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/SelfTest"
local J = ProjectALifeJimmy

local JS = J.JobsSpike or {}
J.JobsSpike = JS

local function treeOn(square)
    local _, tree = J.call(square, "getTree")
    return tree
end

local function hasContainer(square)
    local _, objects = J.call(square, "getObjects")
    local _, n = J.call(objects, "size")
    for i = 0, (tonumber(n) or 0) - 1 do
        local _, object = J.call(objects, "get", i)
        local _, container = J.call(object, "getContainer")
        if container ~= nil then return true end
    end
    return false
end

local function tileOf(square)
    local _, x = J.call(square, "getX")
    local _, y = J.call(square, "getY")
    local _, z = J.call(square, "getZ")
    return { x = x, y = y, z = z }
end

-- T2: the hit effects, from the nearest NPC's body (an IsoZombie: the sound on its emitter, no weapon needed).
function JS.effects(player, square)
    local tree = treeOn(square)
    local npc = J.ActsTest and J.ActsTest.npcNear(square, 12) or nil
    local shell = npc and (npc.shell or J.shellOf(npc.uid)) or nil
    if tree == nil or shell == nil then
        J.log("jobs spike: effects - " .. (tree == nil and "no tree on that square" or "no NPC within 12 tiles"))
        return
    end
    local ok, err = pcall(function() tree:WeaponHitEffects(shell, nil) end)
    J.log(string.format("jobs spike: effects - WeaponHitEffects from %s: %s", tostring(npc.name or npc.uid), ok and "played" or tostring(err)))
end

J.Menu.provide(91, function(ctx)
    local square, player = ctx.square, ctx.player
    if square == nil then return end
    local tree, container = treeOn(square) ~= nil, hasContainer(square)
    local _, outside = J.call(square, "isOutside")
    local bare = not tree and not container and outside == true   -- (the server checks the rest: JSS.blocker)
    if not tree and not container and not bare then return end
    local debug = ctx.debug()
    if debug == nil then return end
    local option = debug:addOption(J.t("ContextMenu_ALJ_JobsSpike_Menu"))
    local sub = ISContextMenu:getNew(debug)
    debug:addSubMenu(option, sub)
    if tree then
        sub:addOption(J.t("ContextMenu_ALJ_JobsSpike_FellDamage"), player, function(p)
            local t = tileOf(square)
            J.SelfTest.send(p, "jobspike_fell", { x = t.x, y = t.y, z = t.z, how = "damage" })
        end)
        sub:addOption(J.t("ContextMenu_ALJ_JobsSpike_FellTopple"), player, function(p)
            local t = tileOf(square)
            J.SelfTest.send(p, "jobspike_fell", { x = t.x, y = t.y, z = t.z, how = "topple" })
        end)
        sub:addOption(J.t("ContextMenu_ALJ_JobsSpike_Effects"), player, function(p) JS.effects(p, square) end)
    end
    if container then
        sub:addOption(J.t("ContextMenu_ALJ_JobsSpike_Harvest"), player, function(p)
            local t = tileOf(square)
            J.SelfTest.send(p, "jobspike_harvest", { x = t.x, y = t.y, z = t.z })
        end)
    end
    if bare then
        sub:addOption(J.t("ContextMenu_ALJ_JobsSpike_Plant"), player, function(p)
            local t = tileOf(square)
            J.SelfTest.send(p, "jobspike_plant", { x = t.x, y = t.y, z = t.z })
        end)
    end
end)

return JS
