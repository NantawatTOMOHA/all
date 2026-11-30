-- Intimidation (shared): aim a gun at an A-Life NPC and shout (Q) to make them give up.
-- The client picks who you're aiming at (Intimidation/Client.lua); the server rolls and,
-- if they give in, their crew nearby surrenders (server/.../Intimidation/Server.lua):
--   memory.jimmySurrender = { by, untilHours }, a hold order (memory.jimmyOrder, carried
--   out by Friendlies' sync) and A-Life's robbery truce so they don't attack you.
-- Here, on whichever machine runs their AI: hands up (A-Life's held "surrender" pose)
-- while it lasts, and anyone disarmed (memory.jimmyDisarmed) loses the weapons they
-- carry now and spawns without them from then on.
-- Staying put: the hold order ranks below A-Life's reactions (panic, withdraw, flee...), so
-- they ran about with their hands up. While surrendered, every A-Life routine that moves an
-- NPC is switched off for them (memory.moduleOverrides; the old values come back after), and
-- anyone who drifts more than 1.5 tiles is stopped again, unless they're fighting something.
-- Hands staying up: A-Life's decision loop clears any held pose whenever the NPC notices a
-- threat (for a hostile crew, the player holding the gun counts), every ~300 ms, and we put
-- the surrender pose back each second: their hands bobbed up and down. While surrendered,
-- clearing that pose is refused unless they're fighting or a zombie is within 8 tiles on their
-- floor, and then it isn't put back until that's over (I.yieldPose; the first pose, when they
-- give up, always goes up). Disarmed, they keep bare hands (I.bareHands).
-- Keeping quiet: A-Life's barks and voice lines don't know about surrender ("There he is! Go
-- get him!" with hands up). While surrendered only meek ones get through (pleading, fear,
-- pain, zombie warnings); aggressive ones aimed at you become a plea at most every 20 s, the
-- rest are dropped.
-- On A-Life 1.4 (Intimidation_Mode14, I.mode): by default Q is a shortcut into its own hold-ups (TalkOrders: hands up,
-- then hand over weapons, then empty pockets; Holdups14.lua on the server) with our extras on top; "ours" runs all of
-- this beside its orders as before; "talk" leaves Q the game's shout. Not running ours for any reason, whoever was still
-- held by us is let go (I.standDown here, S.standDown on the server); the disarmed stay disarmed.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local I = J.Intimidation or {}
J.Intimidation = I
I.posed, I.stripped, I.anchor = {}, {}, {}
I.stillModules = { "panic", "withdraw", "flee", "spread", "cover", "weave", "strafe", "flanking", "search", "scavenge",
    "investigate", "regroup", "groupMarch", "patrolRest", "idleLife", "stance", "fortify", "cqbsweep", "doorstack",
    "healing", "medic", "nightHold" }
-- A-Life 1.4's universal modules that move an NPC (BehaviorProfiles): fear (runs from zombies), gunFear (backs away from
-- a raised gun: the one holding them up), plan, activity and home (a squad's goal, work trip or haven elsewhere). Not
-- warning (its "off" is "shoot without a warning") nor zombieAvoid (off: fight zombies on sight). Only on 1.4.
I.stillModules14 = { "fear", "gunFear", "plan", "activity", "home" }
I.drift = 1.5
I.meekBarks = { PLEAD = true, SURRENDER = true, HURT = true, PANIC = true, GUN_FEAR = true, MORALE_LOW = true,
    ZOMBIE_CLOSE = true, CONTACT_INFECTED = true, BEG = true, DONT_SHOOT = true }
I.meekVoices = { SURRENDER = true, HURT = true, PANIC = true, CONTACT_INFECTED = true }
I.pleadInstead = { AIMED_AT = true, SPOT_STRANGER = true, STARE_PLAYER = true, HIT_BY_PLAYER = true, HIT_BY_PLAYER_AGAIN = true,
    MATE_HIT_BY_PLAYER = true, SHOUT_HOSTILE = true, SHOUT_CAREFUL = true, SHOUT_NEUTRAL = true, SHOUT_HEARD_HOSTILE = true,
    SHOUT_HEARD_CAREFUL = true, SHOUT_HEARD_NEUTRAL = true, TALK_IGNORE_HOSTILE = true }
I.pleadEveryMs, I.pleadedAt = 20000, {}
I.gestures = { stop = true, follow = true, salute = true }
I.metrics = I.metrics or { posed = 0, stripped = 0, planned = 0 }

local function enabled() return J.enabled("intimidation") end

-- Which hold-up Q starts: "alife" (the default, Intimidation_Mode14 1: Q gives A-Life's own talk orders), "ours" (2) or
-- "talk" (3: Q is the game's shout, A-Life's orders only from its talk window).
I.modes14 = { "alife", "ours", "talk" }
function I.mode()
    return I.modes14[tonumber(J.opt("Intimidation_Mode14", 1)) or 1] or "alife"
end

-- Our own hold-ups (surrender, captives menu, cover, defiance) run: the feature on, and in "ours" mode.
function I.ours()
    return enabled() and I.mode() == "ours"
end

-- A-Life 1.4 hold-ups this player started (Q in "alife" mode): where the machine shouting knows them from. The server
-- tells it (Holdups14.lua H.tell: held until, steps done, fresh when they just gave in), in single player by calling
-- I.note14 directly.
I.held14, I.done14 = {}, {}
function I.note14(uid, info)
    if type(uid) ~= "string" or type(info) ~= "table" then return end
    if info.free then I.held14[uid], I.done14[uid] = nil, nil return end
    if info.held then I.held14[uid] = J.nowMs() + (tonumber(info.seconds) or 90) * 1000 end
    if info.held and info.fresh == true and type(I.onHeld14) == "function" then pcall(I.onHeld14, uid, info) end   -- (Client.lua)
    if type(info.done) == "string" then
        I.done14[uid] = I.done14[uid] or {}
        I.done14[uid][info.done] = true
    end
end

-- Held by this player through A-Life's own surrender (memory.orderedTo, its TalkOrders.beginSurrender)?
function I.alifeHeldBy(memory, key, nowMs)
    local held = J.alifeOrderOf(memory, nowMs)
    return type(held) == "table" and held.kind == "surrender" and key ~= nil and held.playerKey == key
end

function I.surrendered(memory, hours)
    local s = type(memory) == "table" and memory.jimmySurrender or nil
    return type(s) == "table" and (hours or J.worldHours()) < (tonumber(s.untilHours) or 0)
end

-- Held by this player: surrendered to them or (multiplayer) to someone in their faction.
function I.heldBy(memory, key, hours)
    return I.surrendered(memory, hours) and J.sameSide(memory.jimmySurrender.by, key)
end

-- Disarmed means bare hands, not no hands: A-Life's combat can't even begin without a weapon item (Combat.begin:
-- beginApproach answers false, "combat_engage_failed", a 3.5 s lull, "hold_after_abort", again and again: a disarmed
-- captive never fought a zombie off), so they keep A-Life's own unarmed fallback, the Base.BareHands its hydrator gives
-- anyone whose profile has no melee weapon (ProfileHydrator.plan).
I.bareHands = "Base.BareHands"

-- No weapons in a spawn plan for someone disarmed: bare hands only.
function I.plan(actor, plan)
    local memory = type(actor) == "table" and actor.memory or nil
    if type(plan) ~= "table" or type(memory) ~= "table" or memory.jimmyDisarmed ~= true then return plan end
    plan.weapons = { melee = I.bareHands }
    plan.ammo = { primary = 0, secondary = 0 }
    I.metrics.planned = I.metrics.planned + 1
    return plan
end

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

-- Give a shell A-Life's bare hands if it carries no weapon item at all (the hydrator's slot mark with it). true when added.
function I.giveBareHands(shell)
    local _, inventory = J.call(shell, "getInventory")
    local okItems, items = J.call(inventory, "getItems")
    if not okItems or items == nil then return false end
    local _, size = J.call(items, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        if J.isa(items:get(i), "HandWeapon") then return false end
    end
    local okAdd, item = J.call(inventory, "AddItem", I.bareHands)
    if not okAdd or item == nil then return false end
    local _, data = J.call(item, "getModData")
    if type(data) == "table" then data.ProjectALifeWeaponSlot = "melee" end
    I.metrics.bareHands = (I.metrics.bareHands or 0) + 1
    return true
end

-- Take the weapons off a live shell (bare hands stay, or are given).
function I.strip(shell)
    local _, inventory = J.call(shell, "getInventory")
    local okItems, items = J.call(inventory, "getItems")
    local _, size = J.call(okItems and items or nil, "size")
    local weapons = {}
    for i = 0, (tonumber(size) or 0) - 1 do
        local item = items:get(i)
        local _, t = J.call(item, "getFullType")
        if J.isa(item, "HandWeapon") and t ~= I.bareHands then weapons[#weapons + 1] = item end
    end
    if #weapons > 0 then
        J.call(shell, "setPrimaryHandItem", nil)
        J.call(shell, "setSecondaryHandItem", nil)
        for _, item in ipairs(weapons) do J.removeItem(inventory, item) end
    end
    I.giveBareHands(shell)
    return #weapons
end

-- Stop where they stand: cancel what they're doing and hold (A-Life's own order).
function I.halt(uid, record, shell, memory)
    local ledger, decisions = ProjectALife.ActionLedger, ProjectALife.DecisionLoop
    if ledger and type(ledger.cancelActor) == "function" then pcall(ledger.cancelActor, uid, record and record.generation, "jimmy_surrender") end   -- (by uid and generation, as A-Life keys them)
    J.call(shell, "setMoving", false)
    local movement = ProjectALife.Movement
    if movement and type(movement.stop) == "function" then pcall(movement.stop, shell) end
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if tonumber(x) then I.anchor[uid] = { x = x, y = y } end
    if I.moduleActive() then return end   -- the captive module keeps them there
    if decisions and type(decisions.setOrder) == "function" and tonumber(x) then
        local left = math.max(0, (tonumber(memory.jimmySurrender.untilHours) or 0) - J.worldHours())
        pcall(decisions.setOrder, uid, record.generation, { kind = "hold", anchor = { x = x, y = y, z = z or 0 },
            untilMs = J.nowMs() + left * 3600000, source = "player", quiet = true })   -- not quiet: A-Life's "stop" gesture dropped their hands
    end
end

-- Getting away (they refused an order, or were let go - Server.lua): a quiet A-Life "follow"
-- order to a spot 25 tiles (let go: 30) further from where the player was, until
-- memory.jimmyFlee runs out.
I.fleeTiles, I.fleeing = 25, {}

-- Where to run: tiles from the NPC, straight away from where the player was, if they can get there; else the tile they
-- can reach (J.flood: doors and low fences on the way, as A-Life walks) furthest from the player, within tiles of them.
-- The Full test's third run let one go 30 tiles out from a spot the pathfinder couldn't reach ("path failed"), tried
-- for the whole flight: 6 tiles in 60 s. Nothing loaded to fill: the straight spot.
I.fleeFill = { doors = true, hops = true }
function I.fleeSpotFrom(x, y, z, fromX, fromY, tiles)
    local dx, dy = x - fromX, y - fromY
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.1 then dx, dy, len = 1, 0, 1 end
    local want = { x = x + dx / len * tiles, y = y + dy / len * tiles, z = z }
    local fx, fy, r = math.floor(x), math.floor(y), math.ceil(tiles)
    local ok, dist, order = pcall(J.flood, fx, fy, z, { x1 = fx - r, y1 = fy - r, x2 = fx + r, y2 = fy + r }, I.fleeFill)
    if not ok or type(dist) ~= "table" or type(order) ~= "table" or #order <= 1 then return want end
    if dist[math.floor(want.x) .. "," .. math.floor(want.y)] ~= nil then return want end
    local best, bestD
    for _, p in ipairs(order) do
        if (p.x - fx) ^ 2 + (p.y - fy) ^ 2 <= r * r then
            local d = (p.x + 0.5 - fromX) ^ 2 + (p.y + 0.5 - fromY) ^ 2
            if bestD == nil or d > bestD then best, bestD = p, d end
        end
    end
    if best == nil then return want end
    return { x = best.x + 0.5, y = best.y + 0.5, z = z }
end

local function spot(x, y, z)
    return { getX = function() return x end, getY = function() return y end, getZ = function() return z end,
        isDead = function() return false end, jimmySpot = true }
end

function I.flee(uid, record, shell, memory, hours)
    local f = memory.jimmyFlee
    local decisions = ProjectALife.DecisionLoop
    if decisions == nil or type(decisions.setOrder) ~= "function" then return false end
    if type(f) ~= "table" or hours >= (tonumber(f.untilHours) or 0) then
        if I.fleeing[uid] then
            if type(decisions.orders) == "table" then decisions.orders[uid] = nil end
            I.fleeing[uid] = nil
        end
        return false
    end
    if I.fleeing[uid] == f.untilHours then return false end
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if not tonumber(x) then return false end
    local to = I.fleeSpotFrom(x, y, tonumber(z) or 0, tonumber(f.x) or x, tonumber(f.y) or y, tonumber(f.tiles) or I.fleeTiles)
    local tx, ty = to.x, to.y
    local ledger = ProjectALife.ActionLedger
    if ledger and type(ledger.cancelActor) == "function" then pcall(ledger.cancelActor, uid, record and record.generation, "jimmy_flee") end   -- (by uid and generation, as A-Life keys them)
    pcall(decisions.setOrder, uid, record.generation, { kind = "follow", player = spot(tx, ty, z or 0),
        untilMs = J.nowMs() + 60000, source = "player", quiet = true })
    I.fleeing[uid] = f.untilHours
    return true
end

-- ---------------------------------------------------------------- as an A-Life module
-- "jimmy_captive" (priority 5, ahead of standing orders): a surrendered NPC stays where they gave
-- up; one getting away (memory.jimmyFlee: refused, or let go) runs to a spot 25 tiles (let go: 30)
-- from where the player was, by A-Life's own movement. A-Life's combat response still runs first
-- (they defend themselves). Without the module registry, the old hold / follow orders are used.
I.captiveModule, I.fleeSpot = "jimmy_captive", {}

function I.moduleActive()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    return type(registry) == "table" and type(registry.modules) == "table" and registry.modules[I.captiveModule] ~= nil
end

-- Where a fleeing NPC runs to (worked out once per flight), or nil when not fleeing.
function I.fleeTarget(uid, shell, memory, hours)
    local f = type(memory) == "table" and memory.jimmyFlee or nil
    if type(f) ~= "table" or hours >= (tonumber(f.untilHours) or 0) then I.fleeSpot[uid] = nil return nil end
    local cached = I.fleeSpot[uid]
    if cached and cached.key == f.untilHours then return cached.spot end
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if not tonumber(x) then return nil end
    local target = I.fleeSpotFrom(x, y, tonumber(z) or 0, tonumber(f.x) or x, tonumber(f.y) or y, tonumber(f.tiles) or I.fleeTiles)
    I.fleeSpot[uid] = { key = f.untilHours, spot = target }
    return target
end

function I.evaluateCaptive(actor, shell, context)
    if not I.ours() or type(actor) ~= "table" then return nil end
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local hours, now = J.worldHours(), (context and context.now) or J.nowMs()
    local target = I.fleeTarget(actor.uid, shell, memory, hours)
    if target ~= nil then
        local _, x = J.call(shell, "getX")
        local _, y = J.call(shell, "getY")
        if tonumber(x) and (x - target.x) ^ 2 + (y - target.y) ^ 2 > 4 and context and type(context.startMovement) == "function" then
            local ok, state = pcall(context.startMovement, actor, shell, target, "captive_flee", { pace = "run", timeoutMs = 20000 })
            if ok and state ~= nil then return state end
        end
        return nil
    end
    if not I.surrendered(memory, hours) then return nil end
    J.call(shell, "setMoving", false)
    local movement = ProjectALife.Movement
    if movement and type(movement.stop) == "function" then pcall(movement.stop, shell) end
    if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", "surrendered") end
    return { kind = "idle", intent = "surrendered", cooldownUntilMs = now + 1000 }
end

function I.registerModule()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    if type(registry) ~= "table" or type(registry.register) ~= "function" or I.moduleActive() then return false end
    return J.registerModule({ id = I.captiveModule, kind = "upkeep", priority = 5, defaultEnabled = true,
        label = J.t("IGUI_ALJ_Module_Captive"), summary = J.t("IGUI_ALJ_Module_CaptiveHelp"),
        evaluate = function(actor, shell, context) return I.evaluateCaptive(actor, shell, context) end })
end

-- Is the NPC behind this shell (or record) surrendered right now?
function I.shellSurrendered(record, shell)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local uid = type(record) == "table" and record.uid or nil
    if memory == nil then
        local speech = ProjectALife and ProjectALife.Speech
        if uid == nil and speech and type(speech.variable) == "function" then
            local ok, v = pcall(speech.variable, shell, "ALifeUID")
            if ok and v ~= nil and v ~= "" then uid = tostring(v) end
        end
        if uid == nil then
            local _, data = J.call(shell, "getModData")
            uid = type(data) == "table" and data.ProjectALifeUID or nil
        end
        local actors = ProjectALife and ProjectALife.ActorRegistry
        local fresh = uid and actors and type(actors.read) == "function" and actors.read(uid) or nil
        memory = fresh and fresh.memory or nil
    end
    local relay = type(memory) == "table" and J.relayCopy(memory) or nil
    if relay and relay.jimmySurrender and not (memory and memory.jimmySurrender) then memory = relay end
    return I.surrendered(memory), uid
end

-- A real zombie (not an NPC's shell) within radius tiles of this shell, on its floor (one upstairs or down isn't on
-- them: npcs2 review, it kept a newly surrendered NPC's hands down)?
I.zombieRadius = 8
function I.zombieNear(shell, radius)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, sz = J.call(shell, "getZ")
    if not tonumber(x) then return false end
    local floor = J.floorOf(sz)
    local okCell, cell = pcall(getCell)
    local _, zombies = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(zombies, "size")
    for i = 0, math.min(tonumber(size) or 0, 400) - 1 do
        local z = zombies:get(i)
        local _, zx = J.call(z, "getX")
        local _, zy = J.call(z, "getY")
        local _, zz = J.call(z, "getZ")
        if z ~= shell and tonumber(zx) and (zx - x) ^ 2 + (zy - y) ^ 2 <= radius * radius and J.floorOf(zz) == floor then
            local _, data = J.call(z, "getModData")
            local _, dead = J.call(z, "isDead")
            if not (type(data) == "table" and data.ProjectALifeUID) and dead ~= true then return true end
        end
    end
    return false
end

-- Do a captive's raised hands give way right now: fighting (A-Life's combat state), or a real zombie within
-- zombieRadius? Asked both ways: A-Life may clear the pose (keepPose), and we don't put it back (sync). Putting it
-- back each second while a zombie was close fought A-Life's combat: hands up and down over and over, and the fight
-- kept breaking off ("hold_after_abort"). Once neither holds, the pose comes back.
function I.yieldPose(uid, shell)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = uid and decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
    if type(state) == "table" and state.kind == "combat" then return true end
    return I.zombieNear(shell, I.zombieRadius)
end

-- Should A-Life's request to clear this shell's animation be ignored (a surrendered NPC with
-- their hands up, not fighting)?
function I.keepPose(shell)
    local animations = ProjectALife and ProjectALife.Animations
    local current = animations and type(animations.current) == "table" and animations.current[shell] or nil
    if current ~= "surrender" then return false end
    local ok, surrendered, uid = pcall(I.shellSurrendered, nil, shell)
    if not (ok and surrendered) then return false end
    -- A-Life clears a held pose when it sees a threat (and marks them "alerted", then may fight); refusing every time
    -- looped that forever, so a captive never defended themselves, even from zombies. Fighting, or a zombie close:
    -- let it go (only then - people noticed nearby are why the pose is kept: hands bobbed up and down).
    if I.yieldPose(uid, shell) then
        I.metrics.poseYielded = (I.metrics.poseYielded or 0) + 1
        return false
    end
    I.metrics.keptPose = (I.metrics.keptPose or 0) + 1
    return true
end

-- What a surrendered NPC may bark instead of event: event, "PLEAD" or nil (keep quiet).
function I.barkFor(uid, event, now)
    if I.meekBarks[event] then return event end
    if I.pleadInstead[event] and (now or J.nowMs()) - (I.pleadedAt[uid or "?"] or -1e12) >= I.pleadEveryMs then
        I.pleadedAt[uid or "?"] = now or J.nowMs()
        return "PLEAD"
    end
    return nil
end

-- The modules switched off while they're held: ours, and A-Life's own new ones.
function I.stillList()
    local out = {}
    for _, id in ipairs(I.stillModules) do out[#out + 1] = id end
    for _, id in ipairs(I.stillModules14) do out[#out + 1] = id end
    return out
end

-- Switch A-Life's moving routines off for a surrendered NPC (on = true), or back (false).
function I.still(uid, record, on)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local memory = type(record.memory) == "table" and record.memory or {}
    local saved = memory.jimmyStillSaved
    if on and saved ~= nil then return false end
    if not on and saved == nil then return false end
    if actors == nil or type(actors.update) ~= "function" then return false end
    actors.update(uid, record.revision, function(r)
        r.memory.moduleOverrides = type(r.memory.moduleOverrides) == "table" and r.memory.moduleOverrides or {}
        if on then
            local keep = {}
            for _, id in ipairs(I.stillList()) do
                keep[id] = r.memory.moduleOverrides[id] == nil and "none" or r.memory.moduleOverrides[id]
                r.memory.moduleOverrides[id] = "off"
            end
            r.memory.jimmyStillSaved = keep
        else
            for id, value in pairs(type(r.memory.jimmyStillSaved) == "table" and r.memory.jimmyStillSaved or {}) do
                if value == "none" then r.memory.moduleOverrides[id] = nil else r.memory.moduleOverrides[id] = value end
            end
            r.memory.jimmyStillSaved = nil
        end
    end)
    return true
end

-- Wandered off their spot (and not fighting)? Then stop them again.
function I.holdStill(uid, record, shell, memory)
    local anchor = I.anchor[uid]
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    if anchor == nil or not tonumber(x) then return false end
    if (x - anchor.x) ^ 2 + (y - anchor.y) ^ 2 <= I.drift * I.drift then return false end
    local decisions = ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
    if type(state) == "table" and state.kind == "combat" then return false end
    I.halt(uid, record, shell, memory)
    I.metrics.halted = (I.metrics.halted or 0) + 1
    return true
end

-- Someone disarmed keeps bare hands, every time: they'd draw a backup weapon from their inventory.
function I.keepDisarmed(uid, shell, memory)
    if memory.jimmyDisarmed ~= true or I.giftInHand(memory) then return end
    if I.strip(shell) > 0 then I.metrics.stripped = I.metrics.stripped + 1 end
    I.stripped[uid] = shell
end

-- Is A-Life's order for uid one we gave (the hold where they gave up, or the run from I.flee)?
function I.ourOrder(uid, order)
    if type(order) ~= "table" or order.source ~= "player" then return false end
    local anchor = I.anchor[uid]
    if order.kind == "hold" and anchor ~= nil and type(order.anchor) == "table" then
        return order.anchor.x == anchor.x and order.anchor.y == anchor.y
    end
    return order.kind == "follow" and I.fleeing[uid] ~= nil and type(order.player) == "table" and order.player.jimmySpot == true
end

-- Ours isn't running (the feature off, or A-Life 1.4 outside "ours" mode), for each NPC this machine runs: nobody
-- stays held by us. Hands we put up come down (not a surrender pose A-Life's own talk order holds), the routines we
-- switched off come back (memory.jimmyStillSaved, a save from 0.6 too), our hold or flight order ends. The surrender
-- itself is cleared on the server (S.standDown). Disarmed stays disarmed: they'd re-arm out of nowhere otherwise.
function I.standDown()
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil then return end
    local animations, decisions = ProjectALife.Animations, ProjectALife.DecisionLoop
    local orders = decisions and type(decisions.orders) == "table" and decisions.orders or nil
    for _, uid in ipairs(J.aiUids()) do
        local record = actors.read(uid)
        local shell = record and shellOf(uid)
        if shell ~= nil then
            local memory = record.memory or {}
            local ours = I.posed[uid] ~= nil or memory.jimmySurrender ~= nil or memory.jimmyStillSaved ~= nil
            if ours and animations and type(animations.clear) == "function" then
                local current = type(animations.current) == "table" and animations.current[shell] or nil
                if current == "surrender" and J.alifeOrderOf(memory) == nil then pcall(animations.clear, shell) end
            end
            if orders and I.ourOrder(uid, orders[uid]) then
                orders[uid] = nil
                if type(decisions.states) == "table" then decisions.states[uid] = { kind = "idle", intent = "order_released", cooldownUntilMs = 0 } end
            end
            if memory.jimmyStillSaved ~= nil then pcall(I.still, uid, record, false) end
            if I.posed[uid] ~= nil or I.anchor[uid] ~= nil or I.fleeing[uid] ~= nil then I.metrics.stoodDown = (I.metrics.stoodDown or 0) + 1 end
            I.posed[uid], I.anchor[uid], I.fleeing[uid], I.fleeSpot[uid] = nil, nil, nil, nil
            pcall(I.keepDisarmed, uid, shell, memory)
        end
    end
end

-- For each NPC this machine runs: pose, and strip the disarmed.
function I.sync()
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil then return end
    local animations = ProjectALife.Animations
    local hours = J.worldHours()
    if not I.moduleActive() then pcall(I.registerModule) end
    local viaModule = I.moduleActive()
    for _, uid in ipairs(J.aiUids()) do
        local record = actors.read(uid)
        local shell = record and shellOf(uid)
        if shell ~= nil then
            local memory = record.memory or {}
            if not viaModule then pcall(I.flee, uid, record, shell, memory, hours) end
            if I.surrendered(memory, hours) then
                pcall(I.still, uid, record, true)
                if I.posed[uid] == shell and not viaModule then pcall(I.holdStill, uid, record, shell, memory) end
                local current = animations and type(animations.current) == "table" and animations.current[shell] or nil
                -- Back up only when nothing else is playing (or an order gesture): fighting another
                -- animation every second made their hands bob up and down. Nor while they fight or a
                -- zombie is close (I.yieldPose): up again once it's over. Only once we've put them up:
                -- the first time (just surrendered) they're stopped and posed whatever is about.
                local free = current == nil or I.gestures[current] == true
                local yielding = I.posed[uid] == shell and current ~= "surrender" and I.yieldPose(uid, shell)
                if yielding then I.metrics.poseHeldDown = (I.metrics.poseHeldDown or 0) + 1 end
                if not yielding and (I.posed[uid] ~= shell or (current ~= "surrender" and free)) and animations and type(animations.apply) == "function" then
                    if I.posed[uid] ~= shell then I.halt(uid, record, shell, memory) end
                    if pcall(animations.apply, shell, "surrender") then
                        if I.posed[uid] ~= shell then I.metrics.posed = I.metrics.posed + 1 end
                        I.posed[uid] = shell
                    end
                end
            else
                -- Not surrendered (any more): hands down. Also when another machine put them up (MP: the
                -- captive changed hands, or the pose came over the network) - A-Life's movement never
                -- clears a held surrender pose, so they'd stand frozen with their hands up. Not hands A-Life 1.4's own talk
                -- order holds up (its surrender uses the same pose): that NPC is its, not ours.
                local current = animations and type(animations.current) == "table" and animations.current[shell] or nil
                local stray = current == "surrender" and J.alifeOrderOf(memory) == nil
                if (I.posed[uid] ~= nil or stray) and animations and type(animations.clear) == "function" then
                    pcall(animations.clear, shell)
                    if I.posed[uid] == nil then I.metrics.strayPoses = (I.metrics.strayPoses or 0) + 1 end
                end
                if I.posed[uid] ~= nil or memory.jimmyStillSaved ~= nil then
                    I.posed[uid], I.anchor[uid] = nil, nil
                    pcall(I.still, uid, record, false)
                end
            end
            I.keepDisarmed(uid, shell, memory)
        end
    end
end

-- A weapon this machine has put in the hands of someone disarmed (Armory.liveTick: a store weapon, a captive armed again)
-- that the server hasn't taken off the waiting list yet: it clears the disarm then, and stripping it meanwhile destroyed it.
function I.giftInHand(memory)
    local applied = tonumber(memory.jimmyGiftApplied) or 0
    local p = memory.jimmyGiftPending
    if applied <= 0 or type(p) ~= "table" then return false end
    for _, g in ipairs(p) do if type(g) == "table" and tonumber(g.n) and tonumber(g.n) <= applied then return true end end
    return false
end

J.feature{
    id = "intimidation", option = "Intimidation_Enabled", default = true,
    diag = function(delta, side)
        if side == "ai" then return { surrender_posed = delta("surrender_posed", I.metrics.posed) } end
        local m = I.server and I.server.metrics
        if m == nil then return nil end
        return { intimidate_tries = delta("intimidate_tries", m.tries), intimidate_surrenders = delta("intimidate_surrenders", m.surrenders) }
    end,
    install = function()
        pcall(I.registerModule)
        J.wrap("intimidation", "ProjectALife.Speech", "bark", function(original)
            return function(record, shell, event, ...)
                if I.ours() then
                    local ok, surrendered, uid = pcall(I.shellSurrendered, record, shell)
                    if ok and surrendered then
                        local instead = I.barkFor(uid, event)
                        if instead == nil then I.metrics.hushed = (I.metrics.hushed or 0) + 1 return nil end
                        event = instead
                    end
                end
                return original(record, shell, event, ...)
            end
        end)
        J.wrap("intimidation", "ProjectALife.Animations", "clear", function(original)
            return function(shell, ...)
                if I.ours() and shell ~= nil and I.keepPose(shell) then return true end
                return original(shell, ...)
            end
        end)
        J.wrap("intimidation", "ProjectALife.Voice", "play", function(original)
            return function(shell, event, ...)
                if I.ours() and not I.meekVoices[event] then
                    local ok, surrendered = pcall(I.shellSurrendered, nil, shell)
                    if ok and surrendered then I.metrics.hushed = (I.metrics.hushed or 0) + 1 return false, "surrendered" end
                end
                return original(shell, event, ...)
            end
        end)
        J.wrap("intimidation", "ProjectALife.ProfileHydrator", "plan", function(original)
            return function(actor, ...)
                local plan, why = original(actor, ...)
                if plan ~= nil then   -- (off too: someone disarmed stays so - I.standDown)
                    local ok, result = pcall(I.plan, actor, plan)
                    if ok then plan = result end
                end
                return plan, why
            end
        end)
    end,
}

I.nextSyncMs = 0
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        local now = J.nowMs()
        if now < I.nextSyncMs then return end
        I.nextSyncMs = now + 1000
        if I.ours() then pcall(I.sync) else pcall(I.standDown) end
    end)
end

return I
