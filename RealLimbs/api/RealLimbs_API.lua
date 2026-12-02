---@meta
-- Real Limbs addon API, version 4.
--
-- Definitions only. This file is for a Lua language server or an editor (completion, types, hover text).
-- The game never loads it and every function body here is empty. The real functions are global Lua
-- functions that the Real Limbs Java part (mod id RealLimbs, Java package reallimbs, needs ZombieBuddy)
-- gives to the game's Lua. The guide with complete example addons is README.md in this folder.
--
-- Rules that hold for every call and event:
--   * Safe with nil or any object that is no zombie, a dead zombie, or Real Limbs switched off: the call does
--     nothing and says so (false, nil, "none", or 1 and 1). Give every argument, numbers as numbers and true or
--     false for flags: the game's bridge to Java matches a call by its count of arguments.
--   * Everything runs on the game's main thread, as all of the game's Lua does. Nothing waits or sleeps.
--   * Multiplayer: a zombie's physics body runs in the game of the player who hit it and is streamed to the
--     players nearby. Call RealLimbs_hit and RealLimbs_kick in that player's own game (client side), never
--     on a server. Reads (state, partPos, getBody) and the events answer for bodies that run in this game.
--   * Units: distances in meters, a hit's strength in an event in meters per second of push, world
--     positions in the game's coordinates (x, y in tiles, z in floors).
--   * Damage and sound stay the addon's: nothing here hurts, kills or plays a sound.
--   * Feature check: RealLimbs_apiVersion() >= 2, or RealLimbs_has("RealLimbs_hit").
--   * The player can switch addon hits and addon bodies off (setting addonBodies) and the kick key's
--     hand-over off (setting kickByAddon). The API obeys both on its own; RealLimbs_get reads them.
--
-- Part names, one per physics body (RealLimbs_partPos, RealLimbs_hit, the part of OnRealLimbsHit):
--   pelvis, gut, chest, neck, head,
--   armL, forearmL, handL, armR, forearmR, handR,
--   thighL, shinL, footL, thighR, shinR, footR
-- legL and legR: the thighs in RealLimbs_partPos; the lower legs in RealLimbs_kick and RealLimbs_hit.

---@alias RealLimbsPart "pelvis"|"gut"|"chest"|"neck"|"head"|"armL"|"forearmL"|"handL"|"armR"|"forearmR"|"handR"|"thighL"|"shinL"|"footL"|"thighR"|"shinR"|"footR"|"legL"|"legR"
---@alias RealLimbsKickPart "head"|"chest"|"gut"|"legL"|"legR"|"armL"|"armR"
---@alias RealLimbsHitKind "blunt"|"blade"|"punch"|"shot"|"blast"
---@alias RealLimbsState "none"|"standing"|"falling"|"lying"|"rising"|"dead"
---@alias RealLimbsHitSource "melee"|"shove"|"kick"|"stomp"|"shot"|"blast"|"car"|"bump"|"other"|"addon"
---@alias RealLimbsMissingPart "head"|"leftArm"|"rightArm"|"leftForearm"|"rightForearm"|"leftHand"|"rightHand"|"leftLeg"|"rightLeg"|"leftShin"|"rightShin"|"leftFoot"|"rightFoot"|"upperBody"|"lowerBody"

-- ---------------------------------------------------------------- version and features

--- The API's version: 4. Later versions only add members; none is ever renamed or removed.
--- Builds of Real Limbs with no API have no such function: check that it exists first.
--- ```lua
--- if RealLimbs_apiVersion and RealLimbs_apiVersion() >= 2 then --[[ use version 2 ]] end
--- ```
---@return integer version
function RealLimbs_apiVersion() end

--- True when the API has a function or an event of that name: the full name ("RealLimbs_hit",
--- "OnRealLimbsHit") or a function's short name ("hit"). Version 1 has no RealLimbs_has: check that it exists.
--- ```lua
--- local canHit = RealLimbs_has and RealLimbs_has("RealLimbs_hit")
--- ```
---@param name string
---@return boolean known
function RealLimbs_has(name) end

--- True when Real Limbs runs physics bodies in this game (single player, or this client in multiplayer).
--- False when the player switched it off, it paused itself, it is not in this save's mod list, or on a server.
---@return boolean on
function RealLimbs_on() end

--- Any Real Limbs setting by its name, as text: "true", "false", "1.6". An empty string when there is no such
--- setting. The ones about addons: addonBodies (addon hits and bodies) and kickByAddon (the kick key goes to an
--- addon's kick). Cheap; the value can change while the game runs (the player's settings window).
--- ```lua
--- if RealLimbs_get("addonBodies") == "false" then print("Real Limbs: addon hits are off in its settings") end
--- ```
---@param name string
---@return string value
function RealLimbs_get(name) end

-- ---------------------------------------------------------------- blows

--- A hit from any mod with Real Limbs physics. It goes through the same path as Real Limbs' own hits of that kind.
--- kind, and what strength 1 means:
---   "blunt"  a baseball bat's blow: staggers, stuns a zombie on its feet and holds its attack a moment, as Real
---            Limbs' own melee blows do; to a person's head (an NPC) it dazes
---   "blade"  a machete's swing (about 0.15 is a knife's stab)
---   "punch"  a blow with bare hands
---   "shot"   a rifle round, entering along a line from the attacker's shoulder (no attacker: from 5 m back along dx, dy)
---   "blast"  a pipe bomb going off beside it: from low, so it lifts; it lands on the whole body (part is ignored)
--- Refused (returns false): Real Limbs off, no zombie, a dead zombie, an unknown kind, strength 0 or less, a case the
--- player switched off (crawlers, eaters, climbers), the player's Gameplay switch for that kind set to killing blow
--- only (melee hits for blunt, blade and punch; rifle rounds for shot; explosions for blast; with Knockdowns only on,
--- only a knockdown goes through), another mod owns the zombie, the body cap is full, or the player's addonBodies
--- setting is off.
--- Side effects: ends a RealLimbs_hold on the zombie first; a RealLimbs_steady stays (hits rock it, it keeps its feet
--- unless knockdown is true). Starts a physics body when the zombie has none (it counts toward the body cap).
--- Fires OnRealLimbsHit with source "addon". No damage, no sound: deal them after the call if the hit should hurt.
--- ```lua
--- RealLimbs_hit(zombie, player, "punch", "head", 0, 0, 1, false)   -- a punch to the head, away from the player
--- RealLimbs_hit(zombie, nil, "blast", nil, 1, 0, 0.6, true)         -- a blast pushing it east, off its feet
--- RealLimbs_hit(zombie, shooter, "shot", "thighL", 0, 0, 0.5, false) -- a light round into the left thigh
--- ```
---@param zombie IsoZombie
---@param attacker IsoGameCharacter|nil who hits: the default direction, and where a round comes from
---@param kind RealLimbsHitKind
---@param part RealLimbsKickPart|RealLimbsPart|nil nil: "gut". legL, legR: the lower legs. neck counts as the head, a hand as its forearm, a foot as its shin
---@param dx number push direction x in the world; 0, 0: from the attacker to the zombie (no attacker either: from in front of it)
---@param dy number push direction y in the world (any length; only the direction counts)
---@param strength number times Real Limbs' own hit of that kind: 1 is the same, 0.5 half, 3 a heavy one; above 10 counts as 10
---@param knockdown boolean true: it goes down whatever its balance
---@return boolean took true when the zombie's body took the hit
function RealLimbs_hit(zombie, attacker, kind, part, dx, dy, strength, knockdown) end

--- A kick or a push, through the body the way the Real Limbs kick lands: it staggers, steps or falls.
--- Side effects: ends a RealLimbs_hold and a RealLimbs_steady on that zombie first, so a finisher lands on a free
--- body. Fires OnRealLimbsHit with source "addon". No damage, no sound.
--- Refused (returns false): Real Limbs off, no zombie, no kicker, a dead zombie, a case the player switched off
--- (crawlers, eaters, climbers), another mod owns the zombie, or the body cap is full.
--- ```lua
--- RealLimbs_kick(zombie, player, 1.5, 0, 0, "chest", 0.2, false)   -- a strong front kick
--- RealLimbs_kick(zombie, player, 3, 0, 0, "head", 0.6, true)       -- a finisher that always knocks it down
--- ```
---@param zombie IsoZombie
---@param from IsoGameCharacter the kicker (needed); a player's Strength, endurance and tiredness scale the kick
---@param strength number times the Real Limbs kick of that character: 1 the same, 0.5 a nudge, 3 a heavy finisher; 0 to 100
---@param dx number push direction x in the world; 0, 0: from the kicker to the zombie
---@param dy number push direction y in the world
---@param part RealLimbsKickPart|nil nil: "gut". legL, legR: the lower legs
---@param lift number 0 to 1, the upward share of the push (0.15 is the Real Limbs kick's)
---@param knockdown boolean true: it goes down whatever its balance
---@return boolean took true when the zombie's body took the kick
function RealLimbs_kick(zombie, from, strength, dx, dy, part, lift, knockdown) end

--- Meters per second of push of a strength 1 RealLimbs_kick from this character, for an addon's own math.
--- Follows a player's Strength, endurance and tiredness and the player's kick setting; anyone else counts as rested.
---@param from IsoGameCharacter|nil
---@return number metresPerSecond
function RealLimbs_kickStrength(from) end

-- ---------------------------------------------------------------- bodies

--- What the zombie's physics body is doing:
---   "none"      no Real Limbs body: the game animates the zombie
---   "standing"  on its feet in its body (staggering, catching itself, walking it off)
---   "falling"   going down
---   "lying"     on the ground
---   "rising"    getting up
---   "dead"      a corpse still settling in its body
--- Cheap (a lookup).
---@param zombie IsoZombie|nil
---@return RealLimbsState state
function RealLimbs_state(zombie) end

--- True while the zombie is in a physics body (RealLimbs_state is not "none"). Cheap.
---@param zombie IsoZombie|nil
---@return boolean inBody
function RealLimbs_inBody(zombie) end

--- Where one part of the zombie's physics body is at this moment, in world coordinates.
--- Returns three numbers (Lua's multiple returns, not a table): x and y in tiles, z in floors (1.5: halfway up
--- the first floor above the ground). Returns nothing (nil) when the zombie has no Real Limbs body (state "none")
--- or the part has no such name. Cheap (a lookup): fine every frame for a few zombies.
--- ```lua
--- local x, y, z = RealLimbs_partPos(zombie, "head")
--- if x then
---     local sq = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z))
---     if sq then addBloodSplat(sq, 2) end
--- end
--- ```
---@param zombie IsoZombie
---@param part RealLimbsPart legL, legR: the thighs here
---@return number|nil x
---@return number|nil y
---@return number|nil z
function RealLimbs_partPos(zombie, part) end

--- (version 3) The last hit the zombie's body took, for gore and blood mods: which part, which way it pushed, how hard, what
--- kind, and how long ago. Nil when its body has taken no hit since it started (or it has no body of ours).
--- ```lua
--- local part, dx, dy, strength, source, ago = RealLimbs_lastHit(zombie)
--- if part and ago < 0.1 then local x, y, z = RealLimbs_partPos(zombie, part) end   -- a wound where it landed
--- ```
---@param zombie IsoZombie
---@return RealLimbsPart|nil part
---@return number|nil dirX the push's way on the floor (a unit vector, world x)
---@return number|nil dirY world y
---@return number|nil strength m/s of push, as OnRealLimbsHit
---@return RealLimbsHitSource|nil source
---@return number|nil ago seconds since the hit
function RealLimbs_lastHit(zombie) end

--- (version 3) How far Real Limbs' kick is charged at that moment, 0 to 1; nil when the kick key is not held. A kick mod can scale its own
--- kick by it, so both kicks feel the same.
---@param player IsoPlayer
---@return number|nil charge
function RealLimbs_kickCharge(player) end

--- (version 3) Event: a body of Real Limbs is about to become the game's corpse. Its parts are still where they lie: read them with
--- RealLimbs_partPos to put wounds, blood or cut pieces on the final pose.
--- ```lua
--- Events.OnRealLimbsCorpse.Add(function(zombie) local x, y, z = RealLimbs_partPos(zombie, "head") end)
--- ```
---@param zombie IsoZombie
function OnRealLimbsCorpse(zombie) end

--- Gives one zombie a body of its own: weight and strength, each times the tuned body (1 and 1 is as tuned,
--- each kept within 0.25 to 4; not a number counts as 1).
---   weight    heavier: every hit (Real Limbs' own and addons') pushes it that much less (2: half as far), and it
---             lands and knocks into other zombies harder. Lighter: the other way.
---   strength  its muscles: how firmly it holds its pose and recovers from a hit, and how soon it is up again
---             (by the square root: 4 gets up twice as fast, 0.25 half as fast).
--- Read when its body starts and while it runs. Kept per zombie object and never saved: a zombie that leaves the
--- world (killed, unloaded, reused by the game for another zombie) forgets it, so set it again from OnZombieCreate
--- or whenever the addon meets its marked zombie. Multiplayer: set it in every player's game.
--- Refused (returns false): no zombie, or the player's addonBodies setting is off.
--- ```lua
--- RealLimbs_setBody(zombie, 2.5, 1.6)   -- a brute
--- RealLimbs_setBody(zombie, 1, 1)       -- back to the tuned body
--- ```
---@param zombie IsoZombie
---@param weight number 0.25 to 4, 1 as tuned
---@param strength number 0.25 to 4, 1 as tuned
---@return boolean set
function RealLimbs_setBody(zombie, weight, strength) end

--- The zombie's weight and strength as its body uses them: two numbers (multiple returns, not a table).
--- 1 and 1 when no addon set them, for nil, and while the player's addonBodies setting is off. Cheap.
--- ```lua
--- local weight, strength = RealLimbs_getBody(zombie)
--- ```
---@param zombie IsoZombie|nil
---@return number weight
---@return number strength
function RealLimbs_getBody(zombie) end

--- Takes the zombie out of Real Limbs physics for so many seconds of play (at most 60; call again to extend):
--- no body starts on it, and a body it has goes back to the game at its next update (falling or lying: it ends up
--- down where the body is). For grabs, finishers, any addon animation that moves the zombie.
--- RealLimbs_kick and RealLimbs_hit end the hold first. 0 or less: the same as RealLimbs_release.
---@param zombie IsoZombie
---@param seconds number
---@return boolean held true when taken
function RealLimbs_hold(zombie, seconds) end

--- Ends a RealLimbs_hold of this API (a RealLimbs_leave of another mod stays).
---@param zombie IsoZombie
function RealLimbs_release(zombie) end

--- True while the zombie is held by RealLimbs_hold.
---@param zombie IsoZombie|nil
---@return boolean held
function RealLimbs_isHeld(zombie) end

--- Keeps the zombie on its feet inside its body for so many seconds of play (at most 10): hits still rock it
--- and it staggers and steps, but it does not fall on its own. 0: as usual again. RealLimbs_kick ends it;
--- RealLimbs_hit keeps it (a knockdown still puts it down).
---@param zombie IsoZombie
---@param seconds number
function RealLimbs_steady(zombie, seconds) end

--- Real Limbs leaves this zombie alone for so many seconds of play, the same as RealLimbs_hold for any mod
--- (the mod data or animation variable RealLimbsSkip = true does the same for as long as it is set).
--- 0 or less: physics on it again.
---@param zombie IsoZombie
---@param seconds number
---@return boolean taken
function RealLimbs_leave(zombie, seconds) end

--- Tells Real Limbs that the zombie lost a part (a dismemberment addon): its body has no such part from then on,
--- it touches nothing and weighs next to nothing. A third argument false puts it back. Kept in the zombie's mod
--- data under RealLimbsMissing. True for a part name it knows.
---@param zombie IsoZombie
---@param part RealLimbsMissingPart
---@param missing boolean|nil nil or true: gone; false: back
---@return boolean known
function RealLimbs_setMissing(zombie, part, missing) end

--- True when Real Limbs counts that part of the zombie as gone (cut by a mod it knows, the game's own signs, or
--- RealLimbs_setMissing).
---@param zombie IsoZombie
---@param part RealLimbsMissingPart
---@return boolean missing
function RealLimbs_isMissing(zombie, part) end

-- ---------------------------------------------------------------- the kick key

--- An addon with its own kick takes the Real Limbs kick key (id: the addon's mod id). With the player's
--- kickByAddon setting on (the default), the key then does no kick, charge or slowdown of Real Limbs and fires
--- OnRealLimbsKickKey(player) instead. True when the key belongs to this id (the first claim keeps it).
--- ```lua
--- if RealLimbs_claimKick and RealLimbs_claimKick("MyKickMod") then
---     Events.OnRealLimbsKickKey.Add(function(player) MyKickMod.kick(player) end)
--- end
--- ```
---@param id string
---@return boolean claimed
function RealLimbs_claimKick(id) end

--- Gives the kick key back (only the id that claimed it can).
---@param id string
function RealLimbs_releaseKick(id) end

--- The id that claimed the kick key, or nil.
---@return string|nil id
function RealLimbs_kickClaimedBy() end

--- The addon's kick animation runs for so many seconds (0: it ended early): no Real Limbs kick starts meanwhile
--- and the kick key's charge never slows the player during it.
---@param seconds number at most 30
function RealLimbs_kickBusy(seconds) end

-- ---------------------------------------------------------------- events

---@class RealLimbsEvent
---@field Add fun(callback: function)
---@field Remove fun(callback: function)

Events = Events or {}

--- A Real Limbs body changed state (states as RealLimbs_state; "none" when the game has the zombie again).
--- Called on the game's thread, once per change. Keep the function short.
--- Java: reallimbs.AddonApi.listen((zombie, state, previous) -> ...) and unlisten.
--- ```lua
--- Events.OnRealLimbsBody.Add(function(zombie, state, previous)
---     if state == "lying" and previous == "falling" then --[[ it landed ]] end
--- end)
--- ```
---@type RealLimbsEvent
Events.OnRealLimbsBody = {}
---@alias RealLimbsBodyCallback fun(zombie: IsoZombie, state: RealLimbsState, previous: RealLimbsState)

--- Every hit that reaches a Real Limbs body, once per hit, on the game's thread:
---   part      the body part it landed on (the part names above, legL and legR never)
---   strength  meters per second of push the hit carries (a rifle round 1.6, a baseball bat 1.6, the Real Limbs
---             kick about 2.6, a pipe bomb beside it 3.5)
---   source    "melee", "shove", "kick", "stomp", "shot", "blast", "car", "bump" (a falling body ran into it),
---             "other" (another mod's push), "addon" (RealLimbs_hit and RealLimbs_kick of any addon)
--- Costs nothing while no function is added. A hit that a listener deals is not told again (no loops).
--- Add the function in a client file or later. Java: reallimbs.AddonApi.listenHits((zombie, part, strength, source) -> ...)
--- and unlistenHits.
--- ```lua
--- Events.OnRealLimbsHit.Add(function(zombie, part, strength, source)
---     if part == "head" and strength > 1 then --[[ a hard hit to the head ]] end
--- end)
--- ```
---@type RealLimbsEvent
Events.OnRealLimbsHit = {}
---@alias RealLimbsHitCallback fun(zombie: IsoZombie, part: RealLimbsPart, strength: number, source: RealLimbsHitSource)

--- The Real Limbs kick key, pressed while an addon claimed it (RealLimbs_claimKick) and the player's kickByAddon
--- setting is on. The key's binding, modifiers and text-box checks are Real Limbs'.
---@type RealLimbsEvent
Events.OnRealLimbsKickKey = {}
---@alias RealLimbsKickKeyCallback fun(player: IsoPlayer)

-- ---------------------------------------------------------------- moving bodies (version 4)
-- Drag, pull, tether, carry and throw a body with physics, the living off their feet and the dead alike. Every call works
-- on a body Real Limbs runs at that moment (RealLimbs_state not "none"); a calm zombie has none (knock it down first with
-- RealLimbs_kick). The calls that change a body return false while the player's addonBodies setting is off.

--- (version 4) Where the body is (its hips): x and y in tiles, z in floors. Nil without a body.
---@param zombie IsoZombie
---@return number|nil x
---@return number|nil y
---@return number|nil z
function RealLimbs_bodyPos(zombie) end

--- (version 4) How fast that part moves, in meters per second: along the world's x, along its y, and up. Nil without a body.
---@param zombie IsoZombie
---@param part RealLimbsPart
---@return number|nil vx
---@return number|nil vy
---@return number|nil vz up
function RealLimbs_partVel(zombie, part) end

--- (version 4) Every part name, 17 strings from the hips out (multiple returns).
--- ```lua
--- local names = { RealLimbs_parts() }
--- ```
---@return RealLimbsPart ...
function RealLimbs_parts() end

--- (version 4) How many bodies Real Limbs runs at this moment, the living and the dead.
---@return integer
function RealLimbs_count() end

--- (version 4) Every zombie with a Real Limbs body at this moment, the living and the dead (multiple returns). For finding the dead
--- to drag without scanning the cell.
--- ```lua
--- for _, zombie in ipairs({ RealLimbs_bodies() }) do if RealLimbs_state(zombie) == "dead" then --[[ ... ]] end end
--- ```
---@return IsoZombie ...
function RealLimbs_bodies() end

--- (version 4) Sets that part moving, on top of how it moves: vx, vy along the world's x and y, vz up, in meters per second (each
--- at most 30). A body off its feet or dead takes it as it is; one on its feet takes it as a blow of that strength at that part,
--- and staggers. True when taken.
--- ```lua
--- RealLimbs_push(zombie, "chest", 0, 0, 4)   -- a body tossed up off the floor
--- ```
---@param zombie IsoZombie
---@param part RealLimbsPart
---@param vx number m/s along world x
---@param vy number m/s along world y
---@param vz number m/s up
---@return boolean
function RealLimbs_push(zombie, part, vx, vy, vz) end

--- (version 4) Places the body, as it lies, with its hips at x, y (tiles) on floor z. Off its feet or dead only, on the floor it
--- is on, at most 20 tiles off; it goes on moving from there. Placed, not dragged: walls between are not met (for a pull through
--- the world use RealLimbs_grab). True when placed.
---@param zombie IsoZombie
---@param x number tiles
---@param y number tiles
---@param z number floors
---@return boolean
function RealLimbs_moveBody(zombie, x, y, z) end

--- (version 4) Pulls that part toward a point in the world (x, y in tiles, z in floors), through the world: walls, furniture and
--- other bodies stop it as they stop a fall.
---   length  a rope of that many meters (0: the part held at the point itself; at most 20). Slack pulls nothing.
---   pull    how firmly, 0 to 1 (1: a firm hold; nil or 0: 0.6)
--- The point stays where it is set: call again to move it (every tick for a moving hand). Two grabs at most per body; grabbing a
--- part held already moves its grab. While grabbed the body stays in physics, and a dead body is made into the game's corpse only
--- once every grab and RealLimbs_keep are over, where and as it lies. A part held out of reach (1.5 m past its rope for half a
--- second: caught on a wall) lets go by itself (OnRealLimbsLetGo). True when taken.
--- ```lua
--- local x, y, z = RealLimbs_bodyPos(zombie)
--- RealLimbs_grab(zombie, "head", x, y, z + 0.6, 0, 1)   -- lifted by the head, about 1.5 m up
--- ```
---@param zombie IsoZombie
---@param part RealLimbsPart
---@param x number tiles
---@param y number tiles
---@param z number floors
---@param length number meters of rope, 0 for a firm point
---@param pull number 0..1
---@return boolean
function RealLimbs_grab(zombie, part, x, y, z, length, pull) end

--- (version 4) As RealLimbs_grab, the point in that character's hands (half a meter in front of it, at its hips' height),
--- followed every tick: drag a body by an ankle, lead one on a rope. It lets go when the character dies or leaves the world.
--- ```lua
--- RealLimbs_attach(zombie, "footR", getPlayer(), 0.2, 0.7)   -- dragged by the right ankle
--- ```
---@param zombie IsoZombie
---@param part RealLimbsPart
---@param character IsoGameCharacter not the zombie itself
---@param length number meters of rope, 0 for a firm hold
---@param pull number 0..1
---@return boolean
function RealLimbs_attach(zombie, part, character, length, pull) end

--- (version 4) Ends that part's grab; part nil ends every grab of the zombie. OnRealLimbsLetGo fires for each, why "letGo".
---@param zombie IsoZombie
---@param part RealLimbsPart|nil
function RealLimbs_letGo(zombie, part) end

--- (version 4) Grab n of the zombie (1 or 2; nil: 1): the part, the character it follows (nil for a point), and the point.
--- Nil when it has no such grab.
---@param zombie IsoZombie
---@param n integer|nil
---@return RealLimbsPart|nil part
---@return IsoGameCharacter|nil character
---@return number|nil x
---@return number|nil y
---@return number|nil z
function RealLimbs_grabbed(zombie, n) end

--- (version 4) Keeps the body in physics for so many seconds of play (at most 60; call again to extend; 0 ends it): it never falls
--- asleep or settles, and a dead body's corpse waits. Grabs keep it by themselves. True when kept.
---@param zombie IsoZombie
---@param seconds number
---@return boolean
function RealLimbs_keep(zombie, seconds) end

--- (version 4) True while the body is kept in physics (RealLimbs_keep, or a grab).
---@param zombie IsoZombie
---@return boolean
function RealLimbs_isKept(zombie) end

---@alias RealLimbsLetGoReason "letGo"|"snapped"|"gone"

--- (version 4) A grab ended: why "letGo" (an addon's RealLimbs_letGo), "snapped" (held out of reach), "gone" (the character it
--- followed died or left, or the body ended).
---@type RealLimbsEvent
Events.OnRealLimbsLetGo = {}
---@alias RealLimbsLetGoCallback fun(zombie: IsoZombie, part: RealLimbsPart, why: RealLimbsLetGoReason)

--- (version 4) A body's trunk hit the floor or a wall hard, once per fall: speed in meters per second, and where (x, y in tiles,
--- z in floors). For impact sounds, blood on the floor, fall damage.
---@type RealLimbsEvent
Events.OnRealLimbsThud = {}
---@alias RealLimbsThudCallback fun(zombie: IsoZombie, speed: number, x: number, y: number, z: number)
