-- A woodcutter's axe hits on a tree (Residents/Felling.lua on the server): the ChopTree sound from their body (else from
-- the tree's square) for a player near, and the tree's shudder on the machine running them, sent as "felling_hit"
-- { uid, x, y, z, fell } (to the players near and to whoever runs them). In single player the server side calls FX.play
-- here directly, and plays the fall too: the game's topple with no character is silent there (spike T1).
-- The shudder is IsoTree:WeaponHitEffects(player, nil), the call vanilla's chop makes on an MP client for someone else's
-- hit (ISChopTreeAction:animEvent): it never touches the tree's health (that's WeaponHit, the server's). With a player and
-- no weapon it plays no sound of its own, adds the game's chopping noise for zombies (20 tiles, as a player's chop; an MP
-- client sends it to the server) and sets the tree's Hit_Tree_Shudder render effect, which the game's Lua can't reach any
-- other way (RenderEffectType isn't exposed). So only the machine running the woodcutter calls it: one noise a hit, as a
-- player chopping makes, and the shake shows on that machine only.
-- The carried log: while the woodcutter walks the load to the materials store (the stow phase) the server sends
-- "felling_carry" { uid, on } to the players near, every game minute, and { uid, on = false } to everyone when the stow
-- ends (stowed, another phase, the felling over, they stopped working, died). Each client attaches a Base.Log to its own
-- copy of their body's right hand (Acts' prop helpers: attached only, never in the inventory, which A-Life arms them
-- from), so every player near sees it whoever runs the NPC; it goes when the server says, when no "on" came for
-- FX.carryHoldHours (a lost message, a server restart), when the body dies or is no longer theirs (unloaded, reused), and
-- for as long as A-Life has them ready to fight (FX.fighting: the log off, their weapon free to come out).
-- A body saved with one of our props on (single player: a reload mid-walk or mid-act) has it taken off the first time it's
-- seen here (FX.sweep): our prop slots hold only what this machine put there.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Acts"
local J = ProjectALifeJimmy

local FX = J.FellingFx or {}
J.FellingFx = FX
FX.hitSound, FX.fallSound = "ChopTree", "FallingTree"
FX.carryType = "Base.Log"
FX.carryHoldHours = 10 / 60  -- an "on" is good for this many game minutes (the server sends one each minute)
FX.carryEveryMs = 1000       -- the carried logs are looked after this often
FX.carrying = FX.carrying or {}   -- uid -> { untilH, shell, prop, propType, propHand, busyUntil } (Acts' prop fields)
FX.swept = FX.swept or {}         -- uid -> the body last swept for stale props (single player)
FX.metrics = FX.metrics or { shudders = 0, carried = 0, dropped = 0, paused = 0, swept = 0 }

local function A() return J.Acts end
local function localPlayer()
    if type(getSpecificPlayer) ~= "function" then return nil end
    local ok, p = pcall(getSpecificPlayer, 0)
    return ok and p or nil
end

-- The tree's shudder on this machine, nothing else: true when shown.
function FX.shudder(sq)
    local _, tree = J.call(sq, "getTree")
    local player = localPlayer()
    if tree == nil or player == nil then return false end
    local ok = J.call(tree, "WeaponHitEffects", player, nil)
    if ok then FX.metrics.shudders = FX.metrics.shudders + 1 end
    return ok == true
end

function FX.play(args)
    if type(args) ~= "table" then return false end
    local okCell, cell = pcall(getCell)
    local _, sq = J.call(okCell and cell or nil, "getGridSquare", math.floor(tonumber(args.x) or 0), math.floor(tonumber(args.y) or 0),
        math.floor(tonumber(args.z) or 0))
    local shell = type(args.uid) == "string" and J.shellOf(args.uid) or nil
    local played = shell ~= nil and J.call(shell, "playSound", FX.hitSound) or false
    if not played and sq ~= nil then played = J.call(sq, "playSound", FX.hitSound) end
    -- (the killing hit's tree is already down)
    if args.fell ~= true and sq ~= nil and shell ~= nil and A().runsHere(args.uid, shell) then FX.shudder(sq) end
    local mp = type(isClient) == "function" and isClient() == true
    if args.fell == true and not mp and sq ~= nil then J.call(sq, "playSound", FX.fallSound) end
    return played == true
end

-- ---------------------------------------------------------------- the carried log
-- Take the log off (and the hands free; A-Life puts the weapon back where it belongs on the machine running them).
function FX.drop(uid, why)
    local c = FX.carrying[uid]
    if c == nil then return false end
    FX.carrying[uid] = nil
    local shell = c.shell
    if shell ~= nil then
        A().takeProp(shell, c, why)
        if A().freeHands(shell, c) and why ~= "dead" and A().runsHere(uid, shell) then A().refreshWeapon(shell) end
    end
    FX.metrics.dropped = FX.metrics.dropped + 1
    return true
end

-- Is A-Life holding them ready to fight (its combat hold, the ready carry)? The log mustn't keep their weapon away then.
function FX.fighting(shell)
    local anim = ProjectALife and ProjectALife.Animations
    if type(anim) == "table" then
        if type(anim.combatHold) == "table" and anim.combatHold[shell] == true then return true end
        if type(anim.readyCarry) == "table" and anim.readyCarry[shell] == true then return true end
    end
    local _, data = J.call(shell, "getModData")
    return type(data) == "table" and data.ProjectALifeReadyCarry == true
end

-- The log off their body for now (kept in FX.carrying: it comes back when they're calm again).
local function letGo(uid, c, why)
    local shell = c.shell
    c.shell = nil
    if shell == nil then return false end
    A().takeProp(shell, c, why)
    if A().freeHands(shell, c) and A().runsHere(uid, shell) then A().refreshWeapon(shell) end
    return true
end

-- The log on their body now (again after a model reset or a new body). false: no body here, dead, ready to fight, or an
-- act's tool in that hand (it comes back when the act is over).
function FX.hold(uid, c, now)
    local shell = J.shellOf(uid)
    if c.shell ~= nil and c.shell ~= shell then
        A().takeProp(c.shell, c, "body changed")   -- (a body the game reuses must not keep it)
        A().freeHands(c.shell, c)
        c.shell = nil
    end
    if shell == nil then return false end
    local _, dead = J.call(shell, "isDead")
    if dead == true then return false end
    if FX.fighting(shell) then
        if letGo(uid, c, "fighting") then FX.metrics.paused = FX.metrics.paused + 1 end
        return false
    end
    local held = A().attachedAt(shell, "right")
    if held ~= nil and held ~= c.prop then return false end
    if not A().giveProp(shell, c, FX.carryType, nil, "right") then return false end
    if c.shell == nil then FX.metrics.carried = FX.metrics.carried + 1 end
    c.shell = shell
    A().busyHands(shell, c, now or J.nowMs())
    return true
end

-- "felling_carry" { uid, on }: on (for FX.carryHoldHours from now) or off.
function FX.carry(args, nowH)
    if type(args) ~= "table" or type(args.uid) ~= "string" then return false end
    if args.on ~= true then return FX.drop(args.uid, "stowed") end
    local c = FX.carrying[args.uid] or {}
    FX.carrying[args.uid] = c
    c.untilH = (nowH or J.worldHours()) + FX.carryHoldHours
    return FX.hold(args.uid, c)
end

-- Once a second: lapsed ones off, the rest kept in hand.
function FX.tick(nowH, now)
    nowH = nowH or J.worldHours()
    for uid, c in pairs(FX.carrying) do
        if nowH > (c.untilH or 0) then FX.drop(uid, "lapsed") else FX.hold(uid, c, now) end
    end
end

-- Our prop slots on a body: anything there that no live act or carried log of this machine's holds is taken off. Returns
-- how many.
function FX.sweep(shell)
    local mine = {}
    for _, c in pairs(FX.carrying) do if c.prop ~= nil then mine[c.prop] = true end end
    local act = A().live and A().live[shell] or nil
    if type(act) == "table" then
        if act.prop ~= nil then mine[act.prop] = true end
        if act.prop2 ~= nil then mine[act.prop2] = true end
    end
    local n = 0
    for hand in pairs(A().propLocations) do
        local item = A().attachedAt(shell, hand)
        if item ~= nil and not mine[item] then
            J.call(shell, "removeAttachedItem", item)
            n = n + 1
        end
    end
    if n > 0 then
        J.call(shell, "resetModelNextFrame")
        FX.metrics.swept = FX.metrics.swept + n
    end
    return n
end

-- Single player (the only place a body is saved with what we attached): each NPC body is swept once, when first seen.
function FX.sweepNew(now)
    if J.isMultiplayerClient() then return 0 end
    local n = 0
    for _, e in ipairs(J.npcShells(now)) do
        if FX.swept[e.uid] ~= e.shell then
            FX.swept[e.uid] = e.shell
            n = n + FX.sweep(e.shell)
        end
    end
    return n
end

function FX.onDeath(shell)
    for uid, c in pairs(FX.carrying) do if c.shell ~= nil and c.shell == shell then FX.drop(uid, "dead") end end
end

if Events ~= nil then
    if Events.OnServerCommand then
        Events.OnServerCommand.Add(function(module, command, args)
            if module ~= J.MODULE then return end
            if command == "felling_hit" then pcall(FX.play, args)
            elseif command == "felling_carry" then pcall(FX.carry, args) end
        end)
    end
    if Events.OnTick then
        local nextMs = 0
        Events.OnTick.Add(function()
            local now = J.nowMs()
            if now < nextMs then return end
            nextMs = now + FX.carryEveryMs
            pcall(FX.sweepNew, now)
            if not J.isEmpty(FX.carrying) then pcall(FX.tick, nil, now) end
        end)
    end
    if Events.OnZombieDead then Events.OnZombieDead.Add(function(zombie) pcall(FX.onDeath, zombie) end) end
end

return FX
