# Real Limbs addon API (version 2)

Real Limbs (Steam Workshop mod id `RealLimbs`) gives Project Zomboid's zombies a physical body: 17 parts driven by
muscles, joint limits and a physics solver, posed by the game's animation while they stand and fully simulated when
they stagger, fall, lie, die and get up. This API lets other mods use that body: hit a zombie with physics, hear
every hit, find where a part of the body is, give a zombie a heavier or stronger body.

Everything here keeps its name and meaning across Real Limbs versions: later versions only add. The rest of the mod
(its other Java classes, fields, internal Lua) can change in any version.

This folder holds two files: this guide, and `RealLimbs_API.lua`, a definition file for a Lua language server or an
editor (completion, types, hover text). Copy it into an addon's workspace; the game never loads it.

## Quick start

`mod.info` of the addon:

```
require=\ZombieBuddy,\RealLimbs
loadModAfter=RealLimbs
```

Use an own mod id, an own Lua table and an own prefix for globals. Do not name anything `RealLimbs_*`, do not put
Java classes in the package `reallimbs`, and do not ship a changed copy of the Real Limbs jar.

Check for the API, then for what the addon uses:

```lua
local hasApi = RealLimbs_apiVersion ~= nil and RealLimbs_apiVersion() >= 1
local hasHits = RealLimbs_has ~= nil and RealLimbs_has("RealLimbs_hit")   -- version 2
```

A first hit, from a client file:

```lua
-- a punch to the head of the zombie, from the player, as hard as a punch of Real Limbs' own
RealLimbs_hit(zombie, getPlayer(), "punch", "head", 0, 0, 1, false)
```

## Rules for every call

- Safe with nil or any object that is no zombie, with a dead zombie, with Real Limbs switched off: the call does
  nothing and says so (`false`, nil, `"none"`, or 1 and 1).
- Give every argument, numbers as numbers and `true` or `false` for flags: the game's bridge to Java matches a call by
  its count of arguments.
- Everything runs on the game's main thread, as all of the game's Lua does. Events are called there too.
- Damage and sound stay the addon's. Nothing here hurts, kills or plays a sound.
- Units: distances in meters; the strength of a hit in an event in meters per second of push; world positions in the
  game's coordinates (x and y in tiles, z in floors).
- Several values come back as Lua's multiple returns, not as a table (`RealLimbs_partPos`, `RealLimbs_getBody`).

## Version and features

| Call | Returns | What it does |
|---|---|---|
| `RealLimbs_apiVersion()` | integer | 4 for this version. Only goes up. |
| `RealLimbs_has(name)` | boolean | True when the API has that function or event: `"RealLimbs_hit"`, `"hit"`, `"OnRealLimbsHit"`. Version 1 lacks it: check that it exists. |
| `RealLimbs_on()` | boolean | Real Limbs runs bodies in this game (single player, or this client in multiplayer). |
| `RealLimbs_get(name)` | string | Any setting by name, as text (`"true"`, `"1.6"`); `""` for no such setting. |

## Blows

### RealLimbs_hit(zombie, attacker, kind, part, dx, dy, strength, knockdown) -> boolean

A hit from any mod with Real Limbs physics, through the same path as Real Limbs' own hits of that kind.

| kind | strength 1 is | How it pushes |
|---|---|---|
| `"blunt"` | a baseball bat's blow | staggers, stuns a zombie on its feet and holds its attack a moment; to a person's head it dazes |
| `"blade"` | a machete's swing | as blunt, without the daze (0.15 is about a knife's stab) |
| `"punch"` | a blow with bare hands | as a blow, lighter |
| `"shot"` | a rifle round | enters along a line from the attacker's shoulder (no attacker: from 5 m back along dx, dy) |
| `"blast"` | a pipe bomb going off beside it | from low, so it lifts; lands on the whole body (part is ignored) |

- `attacker`: who hits, or nil. Sets the default direction and where a round comes from.
- `part`: nil for `"gut"`; `"head"`, `"chest"`, `"gut"`, `"legL"`, `"legR"` (the lower legs), `"armL"`, `"armR"`, or
  any part name of `RealLimbs_partPos` (neck counts as the head, a hand as its forearm, a foot as its shin).
- `dx, dy`: the push's direction in the world, any length. `0, 0`: from the attacker to the zombie; no attacker
  either: from in front of it.
- `strength`: times Real Limbs' own hit of that kind; 1 the same, 0.5 half, 3 a heavy one, at most 10.
- `knockdown`: `true` puts it down whatever its balance.

Returns true when the zombie's body took the hit. Returns false when: Real Limbs is off, there is no zombie, it is
dead and its body is no longer in physics (version 4: a dead body still in physics takes hits), the kind is unknown, strength is 0 or less, the player switched that case off (crawlers, zombies eating,
zombies climbing), the player's Gameplay switch for that kind is set to killing blow only (melee hits for blunt, blade
and punch; rifle rounds for shot; explosions for blast; with Knockdowns only on, only a knockdown goes through),
another mod owns the zombie, the body cap is full, or the player's `addonBodies` setting is off.

Side effects: a `RealLimbs_hold` on the zombie ends first; a `RealLimbs_steady` stays (hits rock it, it keeps its feet
unless `knockdown` is true). A zombie with no body gets one (it counts toward the body cap). `OnRealLimbsHit` fires
with source `"addon"`.

### RealLimbs_kick(zombie, from, strength, dx, dy, part, lift, knockdown) -> boolean

A kick or a push, the way the Real Limbs kick lands. `from` (the kicker) is needed; a player's Strength, endurance and
tiredness scale it. `strength`: times the Real Limbs kick of that character (0 to 100). `part`: `"head"`, `"chest"`,
`"gut"`, `"legL"`, `"legR"`, `"armL"`, `"armR"`, nil for the gut. `lift`: 0 to 1, the upward share (0.15 is the Real
Limbs kick's). Ends a hold and a steady on the zombie first, so a finisher lands on a free body. Refused as
`RealLimbs_hit` is, except that `addonBodies` and the Gameplay attack switches do not apply to it.

```lua
RealLimbs_kick(zombie, player, 1.5, 0, 0, "chest", 0.2, false)   -- a strong front kick
RealLimbs_kick(zombie, player, 3, 0, 0, "head", 0.6, true)       -- a finisher that always knocks it down
```

### RealLimbs_kickStrength(from) -> number

Meters per second of push of a strength 1 kick from this character, for the addon's own math.

## Bodies

| Call | Returns | What it does |
|---|---|---|
| `RealLimbs_state(zombie)` | string | `"none"` (the game animates it), `"standing"` (on its feet in its body: staggering, catching itself), `"falling"`, `"lying"`, `"rising"` (getting up), `"dead"` (a corpse still settling). |
| `RealLimbs_inBody(zombie)` | boolean | True unless the state is `"none"`. |
| `RealLimbs_partPos(zombie, part)` | x, y, z or nil | Where that part of the body is at this moment: x and y in tiles, z in floors. Nil without a body or for an unknown part name. |
| `RealLimbs_lastHit(zombie)` | part, dirX, dirY, strength, source, ago or nil | (version 3) The last hit its body took: the part, the push's way on the floor, its strength and kind (as `OnRealLimbsHit`), seconds ago. For wounds and blood where the hit landed, with `RealLimbs_partPos`. Nil without a body or a hit. |
| `RealLimbs_kickCharge(player)` | 0 to 1 or nil | (version 3) How far our kick is charged at that moment (nil: the key is not held). For kick mods that want to match our charge. |
| `OnRealLimbsCorpse(zombie)` | event | (version 3) A body is about to become the game's corpse; its parts are still readable with `RealLimbs_partPos`. |
| `RealLimbs_setBody(zombie, weight, strength)` | boolean | A body of its own for one zombie (see below). |
| `RealLimbs_getBody(zombie)` | weight, strength | As its body uses them: 1 and 1 unless set. |
| `RealLimbs_hold(zombie, seconds)` | boolean | Out of Real Limbs physics for so many seconds of play (at most 60; call again to extend), for an addon's own animation. A body it has goes back to the game at its next update. |
| `RealLimbs_release(zombie)` | | Ends the hold. |
| `RealLimbs_isHeld(zombie)` | boolean | True while held. |
| `RealLimbs_steady(zombie, seconds)` | | On its feet in its body for so many seconds (at most 10): hits rock it, it does not fall on its own. 0 ends it. |
| `RealLimbs_leave(zombie, seconds)` | boolean | Real Limbs leaves the zombie alone for so many seconds, for any mod. The mod data or animation variable `RealLimbsSkip = true` does the same while it is set. |
| `RealLimbs_setMissing(zombie, part, missing)` | boolean | The zombie lost a part (a dismemberment addon): it touches nothing and weighs next to nothing. `missing` false puts it back. Parts: head, leftArm, rightArm, leftForearm, rightForearm, leftHand, rightHand, leftLeg, rightLeg, leftShin, rightShin, leftFoot, rightFoot, upperBody, lowerBody. |
| `RealLimbs_isMissing(zombie, part)` | boolean | Whether Real Limbs counts that part as gone. |

Part names of the body (`RealLimbs_partPos`, `RealLimbs_hit`, `OnRealLimbsHit`): `pelvis`, `gut`, `chest`, `neck`,
`head`, `armL`, `forearmL`, `handL`, `armR`, `forearmR`, `handR`, `thighL`, `shinL`, `footL`, `thighR`, `shinR`,
`footR`. `RealLimbs_partPos` takes `legL` and `legR` as the thighs.

### RealLimbs_setBody(zombie, weight, strength)

Brutes, tanks, runts: each value times the tuned body, 1 and 1 as tuned, kept within 0.25 to 4 (not a number counts
as 1).

- `weight`: every hit, Real Limbs' own and addons', pushes it that much less (2: half as far). It lands and knocks into
  other zombies harder.
- `strength`: its muscles. How firmly it holds its pose and recovers from a hit, how soon it is up again (by the square
  root: 4 gets up twice as fast, 0.25 half as fast).

Read when its body starts and while it runs. Kept per zombie object and never saved: a zombie that leaves the world
(killed, unloaded, reused by the game for another zombie) forgets it. Set it again from `OnZombieCreate`, or whenever
the addon meets a zombie it marked. Returns false, and `RealLimbs_getBody` says 1 and 1, while the player's
`addonBodies` setting is off.

## Moving bodies (version 4)

Drag, pull, tether, carry and throw a body with physics: the living off their feet and the dead alike. Every call
works on a body Real Limbs runs at that moment (`RealLimbs_state` not `"none"`); a calm zombie has none, so knock it
down first (`RealLimbs_kick` with knockdown). The calls that change a body return false while the player's
`addonBodies` setting is off.

| Call | Returns | What it does |
|---|---|---|
| `RealLimbs_bodyPos(zombie)` | x, y, z or nil | Where the body is (its hips): x and y in tiles, z in floors. |
| `RealLimbs_partVel(zombie, part)` | vx, vy, vz or nil | How fast that part moves, in meters per second: along the world's x, along its y, and up. |
| `RealLimbs_parts()` | 17 strings | Every part name, from the hips out. |
| `RealLimbs_count()` | integer | How many bodies Real Limbs runs at this moment. |
| `RealLimbs_bodies()` | zombies | Every zombie with a body at this moment, the living and the dead (multiple returns: `{ RealLimbs_bodies() }`). For finding the dead to drag without scanning the cell. |
| `RealLimbs_push(zombie, part, vx, vy, vz)` | boolean | Sets that part moving (meters per second, each at most 30) on top of how it moves. A body off its feet or dead takes it as it is; one on its feet takes it as a blow of that strength there, and staggers. |
| `RealLimbs_moveBody(zombie, x, y, z)` | boolean | Places the body, as it lies, with its hips at that point (same floor, at most 20 tiles off). Off its feet or dead only. Placed, not dragged: walls between are not met. |
| `RealLimbs_grab(zombie, part, x, y, z, length, pull)` | boolean | Pulls that part toward a point in the world, through the world (walls, furniture and other bodies stop it as they stop a fall). |
| `RealLimbs_attach(zombie, part, character, length, pull)` | boolean | As grab, with the point in that character's hands (half a meter in front of it, at its hips' height), followed every tick. |
| `RealLimbs_letGo(zombie, part)` | | Ends that part's grab; part nil ends every grab of the zombie. |
| `RealLimbs_grabbed(zombie, n)` | part, character, x, y, z or nil | Grab n (1 or 2, nil for 1): the part, the character it follows (nil for a point), and the point. |
| `RealLimbs_keep(zombie, seconds)` | boolean | Keeps the body in physics for so many seconds of play (at most 60; call again to extend; 0 ends it): it never falls asleep or settles, and a dead body's corpse waits. |
| `RealLimbs_isKept(zombie)` | boolean | True while kept, by `RealLimbs_keep` or a grab. |

Grabs in detail:

- `length`: a rope of that many meters (0 holds the part at the point itself; at most 20). Slack pulls nothing.
- `pull`: how firmly, 0 to 1 (1 a firm hold; nil or 0 gives 0.6).
- Two grabs at most per body. Grabbing a part that is held already moves its grab; a third part is refused.
- `RealLimbs_grab` holds its point where it is set: call it again to move the point (every tick for a moving hand).
  `RealLimbs_attach` follows its character by itself.
- A grabbed body stays in physics. A dead one is not made into a corpse while any grab holds it or `RealLimbs_keep`
  keeps it; once both are over it settles and the game makes the corpse where and as it lies, with its loot.
- A part held out of reach (caught on a wall, a fence, a car: 1.5 m past its rope for half a second) lets go by itself.
  So does every grab of a character that dies or leaves the world, and every grab of a body that ends.
  `OnRealLimbsLetGo` says which and why.
- Corpses the game has made are not bodies: grab a body while it dies or lies dead in physics (`OnRealLimbsBody` with
  state `"dead"`), or keep it with `RealLimbs_keep` from that moment.

## Events

### OnRealLimbsHit(zombie, part, strength, source)

Every hit that reaches a Real Limbs body, once per hit.

- `part`: the body part it landed on (the part names above; never legL or legR).
- `strength`: meters per second of push the hit carries: a rifle round 1.6, a baseball bat's blow 1.6, the Real Limbs
  kick about 2.6, a pipe bomb beside it 3.5.
- `source`: `"melee"`, `"shove"`, `"kick"`, `"stomp"`, `"shot"`, `"blast"`, `"car"`, `"bump"` (a falling body ran
  into it), `"other"` (another mod's push), `"addon"` (`RealLimbs_hit` and `RealLimbs_kick` of any addon).

It costs nothing while no function is added. A hit that a listener deals is not told again (no loops). Add the
function in a client file or later.

### OnRealLimbsBody(zombie, state, previous)

A body changed state (states as `RealLimbs_state`; `"none"` when the game has the zombie again). Once per change.

```lua
Events.OnRealLimbsBody.Add(function(zombie, state, previous)
    if state == "lying" and previous == "falling" then
        -- it landed
    end
end)
```

### OnRealLimbsLetGo(zombie, part, why)

(version 4) A grab ended. `why`: `"letGo"` (an addon called `RealLimbs_letGo`), `"snapped"` (the part is held out of
reach), `"gone"` (the character it followed died or left, or the body ended).

### OnRealLimbsThud(zombie, speed, x, y, z)

(version 4) A body's trunk hit the floor or a wall hard, once per fall: `speed` in meters per second, `x, y, z` where
(tiles, tiles, floors). For impact sounds, blood on the floor, fall damage.

### OnRealLimbsKickKey(player)

The Real Limbs kick key, pressed while an addon claimed it (see below).

### From Java

`reallimbs.AddonApi`: every function above is a public static method of it (`RealLimbs_hit` is `hit`, and so on),
`AddonApi.VERSION` is the version. Listeners: `AddonApi.listen((zombie, state, previous) -> ...)` and `unlisten` for
body states, `AddonApi.listenHits((zombie, part, strength, source) -> ...)` and `unlistenHits` for hits. Called on
the game's thread; a listener that throws is logged once and keeps being called. Find the class with
`Class.forName("reallimbs.AddonApi")` or compile against the Real Limbs jar.

## The kick key

An addon with its own kick can take the Real Limbs kick key, so the two do not both fire:

```lua
if RealLimbs_claimKick and RealLimbs_claimKick("MyKickMod") then
    Events.OnRealLimbsKickKey.Add(function(player) MyKickMod.kick(player) end)
end
```

`RealLimbs_releaseKick(id)` gives it back, `RealLimbs_kickClaimedBy()` says who has it (or nil). With the player's
`kickByAddon` setting on (the default) the key then does no kick, charge or slowdown of Real Limbs and fires
`OnRealLimbsKickKey(player)`. With it off a claim gets nothing. While the addon's kick animation runs, call
`RealLimbs_kickBusy(seconds)` (0 when it ends early): no Real Limbs kick starts and the key's charge never slows the
player meanwhile.

## Settings addons should respect

The player can switch addon features off. The API obeys on its own; read them with `RealLimbs_get` to tell the
player why something does nothing.

- `addonBodies` (on by default): addon hits (`RealLimbs_hit`) and addon bodies (`RealLimbs_setBody`). Off: both
  return false and every body is as tuned. Events, states, `RealLimbs_partPos` and `RealLimbs_getBody` keep working.
- `kickByAddon` (on by default): the kick key goes to an addon that claimed it.

```lua
if RealLimbs_get and RealLimbs_get("addonBodies") == "false" then
    print("MyAddon: Real Limbs addon hits are off in its settings (Other mods, Addon bodies)")
end
```

## Multiplayer

A zombie's body runs in the game of the player who hit it and is streamed to the players nearby. Call
`RealLimbs_hit` and `RealLimbs_kick` in that player's own game (client side), never on a server. `OnRealLimbsHit`,
`RealLimbs_state` and `RealLimbs_partPos` answer in the game that runs the body. Set `RealLimbs_setBody` in every
player's game.

## Example addons

Each one is a single client file (`media/lua/client/` of the addon) with the `mod.info` lines of the quick start.

### 1. A punch on a key

G punches the zombie in front of the player: Real Limbs pushes the body, the addon deals the sound and the damage.

```lua
MyPunch = MyPunch or {}

local function zombieInFront(player, reach)
    local f = player:getForwardDirection()
    local best, bestD
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        local dx, dy = z:getX() - player:getX(), z:getY() - player:getY()
        local d = math.sqrt(dx * dx + dy * dy)
        if d > 0.01 and d < reach and math.abs(z:getZ() - player:getZ()) < 0.5
            and (dx * f:getX() + dy * f:getY()) / d > 0.6 and (not bestD or d < bestD) then
            best, bestD = z, d
        end
    end
    return best
end

function MyPunch.punch(player)
    local z = zombieInFront(player, 1.2)
    if not z or z:isDead() then return end
    local part = ZombRand(3) == 0 and "head" or "chest"
    if RealLimbs_hit then
        RealLimbs_hit(z, player, "punch", part, 0, 0, 1, false)   -- false: no body (off, switched off, full); it still hurts
    end
    z:playSound("BareHandsHit")
    z:setHealth(z:getHealth() - 0.05)
    if z:getHealth() <= 0 then z:Kill(player) end
end

Events.OnKeyPressed.Add(function(key)
    local player = getPlayer()
    if key == Keyboard.KEY_G and player and not player:isDead() then MyPunch.punch(player) end
end)
```

### 2. Blood where the hit lands

Every hard hit leaves blood under the part of the body it struck.

```lua
if RealLimbs_has and RealLimbs_has("OnRealLimbsHit") then
    Events.OnRealLimbsHit.Add(function(zombie, part, strength, source)
        if strength < 1 or source == "bump" or source == "shove" then return end
        local x, y, z = RealLimbs_partPos(zombie, part)
        if not x then return end
        local sq = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z))
        if sq then addBloodSplat(sq, part == "head" and 4 or 2) end
    end)
end
```

### 3. Brutes

One zombie in twenty is a brute: hits push it less than half as far, it holds itself firmer and gets up sooner.
Single player as written (on a server, decide the brute where every player's game agrees).

```lua
local function brute(zombie)
    RealLimbs_setBody(zombie, 2.5, 1.6)
end

Events.OnZombieCreate.Add(function(zombie)
    if not RealLimbs_setBody then return end
    local data = zombie:getModData()
    if data.MyBrute == nil then data.MyBrute = ZombRand(20) == 0 end
    if data.MyBrute then brute(zombie) end
end)

-- the body is kept per zombie object, never in a save: give it again to a brute that lost it
Events.OnZombieUpdate.Add(function(zombie)
    if RealLimbs_getBody and zombie:getModData().MyBrute and RealLimbs_getBody(zombie) == 1 then brute(zombie) end
end)
```

### 4. Dragging the dead

G grabs the nearest dead body still in physics (within 2 m) by its nearest ankle or wrist, G again lets go. The body
comes along through the world; the corpse is made where it is let go.

```lua
local dragged

local function nearestLimb(zombie, x, y)
    local best, bestD
    for _, part in ipairs({ "footL", "footR", "handL", "handR" }) do
        local px, py = RealLimbs_partPos(zombie, part)
        if px then
            local d = (px - x) ^ 2 + (py - y) ^ 2
            if not bestD or d < bestD then best, bestD = part, d end
        end
    end
    return best
end

local function nearestDead(player)
    local list, best, bestD = getCell():getZombieList(), nil, 4
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if RealLimbs_state(z) == "dead" then
            local d = (z:getX() - player:getX()) ^ 2 + (z:getY() - player:getY()) ^ 2
            if d < bestD then best, bestD = z, d end
        end
    end
    return best
end

Events.OnKeyPressed.Add(function(key)
    if key ~= Keyboard.KEY_G or not (RealLimbs_has and RealLimbs_has("attach")) then return end
    local player = getPlayer()
    if dragged then
        RealLimbs_letGo(dragged, nil)
        dragged = nil
        return
    end
    local zombie = nearestDead(player)
    local part = zombie and nearestLimb(zombie, player:getX(), player:getY())
    if part and RealLimbs_attach(zombie, part, player, 0.2, 0.7) then dragged = zombie end
end)

Events.OnRealLimbsLetGo.Add(function(zombie, part, why)
    if zombie == dragged then dragged = nil end   -- snapped on a wall, or the body ended
end)
```

## What stays stable

- The Java class `reallimbs.AddonApi`: everything public in it.
- The Lua functions `RealLimbs_apiVersion`, `RealLimbs_has`, `RealLimbs_on`, `RealLimbs_get`, `RealLimbs_hit`,
  `RealLimbs_kick`, `RealLimbs_kickStrength`, `RealLimbs_state`, `RealLimbs_inBody`, `RealLimbs_partPos`,
  `RealLimbs_setBody`, `RealLimbs_getBody`, `RealLimbs_hold`, `RealLimbs_release`, `RealLimbs_isHeld`,
  `RealLimbs_steady`, `RealLimbs_leave`, `RealLimbs_setMissing`, `RealLimbs_isMissing`, `RealLimbs_claimKick`,
  `RealLimbs_releaseKick`, `RealLimbs_kickClaimedBy`, `RealLimbs_kickBusy`, `RealLimbs_lastHit`, `RealLimbs_kickCharge`,
  and the moving bodies of version 4: `RealLimbs_bodyPos`, `RealLimbs_partVel`, `RealLimbs_parts`, `RealLimbs_count`,
  `RealLimbs_push`, `RealLimbs_moveBody`, `RealLimbs_grab`, `RealLimbs_attach`, `RealLimbs_letGo`, `RealLimbs_grabbed`,
  `RealLimbs_keep`, `RealLimbs_isKept`, `RealLimbs_bodies`.
- The events `OnRealLimbsBody`, `OnRealLimbsHit`, `OnRealLimbsKickKey`, `OnRealLimbsCorpse`, `OnRealLimbsLetGo`,
  `OnRealLimbsThud`.
- `RealLimbsKick.kick(player)` (an addon may put its own kick there) and the `RealLimbsSkip` flag.

Anything else (other classes, fields, Lua functions not listed here) is internal. An addon that reaches into it by
reflection or patches it will break some day; ask for what is missing and it gets added to the API.
