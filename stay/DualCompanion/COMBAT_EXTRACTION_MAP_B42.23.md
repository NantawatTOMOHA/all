# Combat Extraction Map — Stay With Me B42.23

Audit branch: `feature/stay-with-me-dual-companion-b42-23`
Scope: client combat, weapon/aim dependencies, and server authority. This is a source-derived extraction map, not a combat implementation claim.

## 1. Verified source surface

| Module | Size | Self-state references | Important dependencies |
|---|---:|---:|---|
| `client/combat/BridgeFight.lua` | 150,899 bytes / 3,812 lines | 831 `BridgeFight.` refs | `BridgeMove` 53, `BridgeGunfight` 39, `BridgeAim` 15, `BridgeSkills` 15, `BridgeCallout` 16, `BridgeData.owner` 12, `Bridge.store` 6 |
| `client/combat/BridgeGunfight.lua` | 280,455 bytes / 6,857 lines | 2,395 `BridgeGunfight.` refs | `BridgeMove` 162, `Bridge.store` 47, `BridgeFight` 86, `BridgeWeapon` 9, `BridgeInventory` 8, `BridgeRoute` 11, server commands 5 |
| `client/combat/BridgeWeapon.lua` | 45,086 bytes / 1,388 lines | 305 `BridgeWeapon.` refs | `BridgeInventory` 14, `BridgeMove` 8, `BridgeTask` 3, `BridgeGunfight` 9 |
| `client/combat/BridgeAim.lua` | 13,185 bytes / 361 lines | 59 `BridgeAim.` refs | `BridgeMove` 30, `BridgeRoute` 3, `Bridge.store` 1 |

## 2. Why direct reuse is unsafe

### Melee: `BridgeFight.lua`

The module owns more than a target pointer. Its mutable state includes:
- target/state/swing timing/hit confirmation/approach timing/player-target windows;
- weak-key target blacklist, visibility, crowd pressure, target loss timers;
- fatigue, recovery, tired speech, miss chance, hit damage/reaction diagnostics;
- shove streak/cooldown and weapon-buttstroke handoff;
- footwork step targets, bump/action owner, crowd scans, stall timers;
- escape and flee goals, replan timers, cornered state, swing-back and flank state;
- gun-vs-melee sector counters and shared step ownership.

`BridgeFight.update(body)` is body-parameterized at its entry point, but its decisions read singleton `BridgeFight.*`, `Bridge.store`, `BridgeData.owner()`, and call `BridgeMove`, `BridgeGunfight`, `BridgeWeapon`, and `BridgeAim`. A second call with another body would overwrite the first actor's target, swing phase, fatigue, footwork and escape state.

### Firearms: `BridgeGunfight.lua`

There is a hard primary-body guard in `BridgeGunfight.update(body, S)`:
```lua
if Bridge.body ~= nil and body ~= Bridge.body then
    BridgeGunfight.body = nil
    return false
end
```
The module also has global gun assignment, target, aim, pending-shot, shot timing, draw/stow, line-of-fire, friendly list, standoff, reposition, ammo, reload, magazine-care, ejection, and melee-fallback state. The `OnTick` callback calls the singleton `BridgeGunfight.tick`; `pendingShot` and result handlers are singleton-owned.

Client command payloads currently do not identify the firing body:
- `gunShot`: target online ID/NPC ID and target coordinates only.
- `gunReload`: action plus reload arguments.
- `gunLoadOne`: item ID/type and optional magazine ID.
- `gunUnloadOne`: item ID.

`BridgeGunfight.onResult(args)` consumes the single `BridgeGunfight.pendingShot`; `onReloadResult(args)` mutates the single reload state. Two concurrent actors would misattribute late or interleaved responses. `Bridge/common/media/lua/client/BridgeMain.lua` routes `gunResult` and `gunReloadResult` directly to those singleton handlers from its global `OnServerCommand` dispatcher; neither response carries a companion persistent ID or action token.

### Weapon and aim

`BridgeWeapon` and `BridgeAim` are not stateless helpers. Their own tables and cross-calls to inventory, movement, task and gunfight state must be classified function-by-function. Body-explicit arguments do not make shared weapon assignment, hand synchronization, aim progression or movement callbacks independent.

## 3. Server-authority blocker (confirmed)

The server file `Bridge/common/media/lua/server/BridgeServer.lua` has a single companion body per player record:
- `record(who)` returns `ModData.players[who]`.
- `currentBody(who, rec)` resolves `rec.bodyId` and caches one `BridgeServer.bodies[who]`.
- `companionAt(player, args, reach)` calls that single `currentBody`.
- Reload state is stored directly on the same per-player `rec` (for example `gunReloadStage`, `gunReloadUntil`, `gunReloadMagId`, `gunReloadFamily`, `gunReloadRounds`).
- `BridgeServer.magRef` and `BridgeServer.gunDesc` are keyed by player identity, not actor identity.
- `onClientCommand(module, command, player, args)` dispatches by player and command; current client gun payloads contain no secondary persistent body ID or action token.

Server helpers `applyGunHit(body, gun, target, damage, crit)` and `gunExtraCandidates(body, player, primary, modeRange)` accept an explicit body, but the current body resolver and per-player reload protocol select only the primary record. This is a protocol/ownership issue, not a missing UI option.

The command registration is now located in `Bridge/common/media/lua/server/combat/BridgeGunServer.lua` (also mirrored under `stay/Bridge/common/media/lua/server/combat/BridgeGunServer.lua`). `Events.OnGameStart` and `Events.OnServerStarted` call `register()`, which attaches `gunShot`, `gunReload`, `gunLoadOne`, and `gunUnloadOne` handlers to `BridgeServer.Commands`. `BridgeServer.lua` dispatches `OnClientCommand` by command name through that table. The `gunShot` handler resolves only `rec.bodyId` via `BridgeServer.currentBody(who, rec)`, validates the target and consumes ammo, then replies with `gunResult`; reload handlers mutate the same player record and reply with `gunReloadResult`. This confirms the server-side actor-identity gap is in the command payload/record/handler contract, not merely in an unlocated registration. Do not route slot 2 through the current handler or temporarily overwrite `rec.bodyId` to impersonate it.

## 4. Required actor-owned combat context

Each actor needs its own state object with no nested aliases:
```lua
combat = {
  mode = "defend",
  target = nil,
  targetId = nil,
  targetGeneration = nil,
  phase = "idle",
  phaseAt = 0,
  hitConfirmed = false,
  cooldowns = {},
  fatigue = 0,
  crowd = 0,
  missChance = 0,
  blacklist = {},
  visibility = {},
  footwork = {
    owner = nil, phase = "idle", goal = nil, startedAt = 0,
    retryAt = 0, stallAt = 0, escape = nil, flee = nil,
  },
  shove = { streak = 0, readyAt = 0 },
  weapon = {
    assignedItemId = nil, gunItemId = nil, targetId = nil,
    aimUntil = 0, nextShotAt = 0, pendingShot = nil,
    reload = {}, magazineCare = {}, ejection = {},
  },
}
```
The structure above is a contract; it is not yet wired to live attacks. All object references must be transient and revalidated. Persistent data should store only stable item/actor IDs and safe settings, never Java object references or active timed actions.

## 5. Extraction order

1. **Actor identity and target reservation** — exact body ID + generation, actor-local target state, shared target lease, friendly-fire filter. No attack side effects yet.
2. **Melee pure helpers** — extract/port only functions proven pure (damage/miss calculations, range checks, threat scoring). Preserve formulas and callout/skill semantics.
3. **Melee action state machine** — target acquire, approach, swing, hit confirmation, recovery, shove, fatigue, target loss, interruption, death and cancellation. Route all movement through actor-owned movement/traversal APIs, never `BridgeMove` singleton state.
4. **Footwork and escape** — step/escape/flee are separate actor-owned phases. Do not port shared `BridgeFight.step*` state as a single global.
5. **Weapon/equipment adapter** — exact item identity and hand state through the inventory controller; no shared `BridgeWeapon` or `BridgeGunfight` mutation.
6. **Firearm controller** — independent aim/line/friendly checks, standoff, shot sequence, pending result, reload, magazine care, eject and melee fallback.
7. **Server protocol** — add owner-validated actor ID + action token to shot/reload/load/unload requests; keep reload and magazine state keyed by actor; echo identity/token in every response; reject stale/duplicate/out-of-owner requests.
8. **Primary regression** — ensure slot 1 retains the existing Stay With Me path and no temporary global swaps are introduced.

## 6. Required concurrency and failure tests

- C1 and C2 attack different targets concurrently without sharing target, swing, fatigue, footwork or cooldown state.
- Both select the same target: one obtains the target lease; the other selects another target or waits without stealing.
- One actor is reloading while the other performs melee; one actor fires while the other changes weapons.
- A target dies, despawns, changes identity, moves out of range, becomes friendly, or is blocked by a wall during approach/shot.
- Late, duplicate, out-of-order, or wrong-actor shot/reload responses cannot mutate the other actor.
- Death, chunk unload/reload, identity ambiguity, weapon removal, full inventory, failed reload, interrupted timed action and mode change all release only the correct actor's resources.
- Single-player and multiplayer paths are tested separately; the current user environment is single-player, but server command ownership must remain correct if MP support is retained.

## 7. Current status

The addon now has an actor-local combat context schema and a first target-ownership API:
- target type/hostility, companion exclusion, health, floor, range, and actor visibility checks;
- stable runtime target identity, actor generation binding, and a shared target lease;
- primary-target conflict rejection, lease renewal/loss handling, and cleanup on passive mode or actor invalidation.

The current policy flag is limited to `defend` and `passive`; it is not an attack behavior selector yet. The addon also exposes an explicit `Combat.findTarget` operation: it queries the upstream spatial index around the actor and player, ranks valid threats using player/self distance and the upstream speed score, skips targets leased by another owner, throttles scans, and caps the full-list fallback. This selector is not yet called by an autonomous combat tick. It still does not approach targets, swing, confirm hits, manage fatigue/footwork, fire guns, reload, or process server shot/reload responses. The server's single-body record and client singleton result handlers remain confirmed blockers. Do not claim combat parity until the complete melee/firearm state machines and, where applicable, actor-aware server protocol pass the tests above.


## 8. Main melee update call path (verified)

Within `BridgeFight.update(body)`:
- `BridgeAim.refresh(red)` refreshes a singleton aim zone using the player owner.
- `BridgeAim.step(body, red)` advances the singleton aim state for whichever body is currently being updated.
- `BridgeGunfight.update(body, S)` is invoked through `pcall`; its explicit `Bridge.body` guard prevents slot 2 from entering the gun controller.
- The melee path calls `BridgeWeapon.fight(body)`, but also checks `BridgeWeapon.busy()` without an actor argument. Weapon state therefore remains shared even where a body parameter exists.

This means the extraction boundary is not just `BridgeFight.update`: aim-zone refresh, weapon busy state, gun handoff, and movement/footwork all need actor-owned interfaces before two combat updates can run concurrently.
