# Combat Extraction Map — Stay With Me B42.23

Audit branch: `feature/stay-with-me-dual-companion-b42-23`
Scope: client combat, weapon/aim dependencies, and server authority. This is a source-derived extraction map, not a combat implementation claim.

## 1. Verified source surface

| B42.23 source module | Size | Self-state references | Important dependencies |
|---|---:|---:|---|
| `stay/Bridge/common/media/lua/client/combat/BridgeFight.lua` | 153,738 bytes / 3,690 lines | 699 `BridgeFight` refs | `BridgeMove` 49, `BridgeMelee` facade 241, `BridgeGunfight` 20, `BridgeAim` 7, `BridgeSkills` 14, `Bridge.store` 9 |
| `stay/Bridge/common/media/lua/client/combat/BridgeMelee.lua` | 94,233 bytes / 2,175 lines | 135 `BridgeMelee` refs | `BridgeFight` 241, `BridgeMove` 75, `BridgeGunfight` 35, `BridgeAim` 15, `BridgeSkills` 9, `Bridge.store` 4 |
| `stay/Bridge/common/media/lua/client/combat/BridgeGunfight.lua` | 93,120 bytes / 2,351 lines | 1,143 `BridgeGunfight` refs | `BridgeMove` 61, `Bridge.store` 33, `BridgeFight` 31, `BridgeInventory` 10, `BridgeWeapon` 5, `BridgeGunRules` 56 |
| `stay/Bridge/common/media/lua/client/combat/BridgeGunfightFire.lua` | 63,625 bytes / 1,528 lines | 320 `BridgeGunfight` refs | `BridgeInventory` 14, `BridgeGunRules` 80, `BridgeSkills` 12, `Bridge.store` 11, server command 1 |
| `stay/Bridge/common/media/lua/client/combat/BridgeGunfightReload.lua` | 69,368 bytes / 1,582 lines | 656 `BridgeGunfight` refs | `BridgeGunRules` 84, `BridgeMove` 29, `BridgeInventory` 6, `BridgeSkills` 8, server commands 4 |
| `stay/Bridge/common/media/lua/client/combat/BridgeGunfightTarget.lua` | 70,700 bytes / 1,754 lines | 397 `BridgeGunfight` refs | `BridgeMove` 120, `BridgeFight` 62, `BridgeGunRules` 30, `Bridge.store` 2 |
| `stay/Bridge/common/media/lua/client/combat/BridgeWeapon.lua` | 45,476 bytes / 1,392 lines | 319 `BridgeWeapon` refs | `BridgeInventory` 17, `BridgeMove` 14, `BridgeGunfight` 14, `BridgeTask` 4 |
| `stay/Bridge/common/media/lua/client/combat/BridgeAim.lua` | 13,051 bytes / 357 lines | 62 `BridgeAim` refs | `BridgeMove` 34, `BridgeCallout` 5, `BridgeRoute` 4 |
| `stay/Bridge/common/media/lua/server/combat/BridgeGunServer.lua` | 43,621 bytes / 967 lines | server command handlers | `BridgeServer.record/currentBody`, player-keyed reload and magazine state |
| `stay/Bridge/common/media/lua/client/BridgeMain.lua` | 121,946 bytes / 4,497 lines | global server-command dispatcher | routes `gunResult` and `gunReloadResult` to singleton handlers |

## 2. Why direct reuse is unsafe

### Melee: `BridgeFight.lua`

In the B42.23 package, `BridgeFight.update(body)` is only a facade to `BridgeMelee.update(body)`. `BridgeMelee` owns the actual mutable state table `BridgeMelee.s` (phase, target, swing timing, hit confirmation, approach progress, fatigue/flee/step state, shove cooldown and published UI facade). `BridgeMelee.publishFacade` copies selected values back into `BridgeFight.*`, so those facade fields are not independent actor state. Its update path still calls the singleton `BridgeMove`, `BridgeAim`, `BridgeGunfight`, `BridgeSkills`, and owner/store APIs. The module owns more than a target pointer. Its mutable state includes:
- target/state/swing timing/hit confirmation/approach timing/player-target windows;
- weak-key target blacklist, visibility, crowd pressure, target loss timers;
- fatigue, recovery, tired speech, miss chance, hit damage/reaction diagnostics;
- shove streak/cooldown and weapon-buttstroke handoff;
- footwork step targets, bump/action owner, crowd scans, stall timers;
- escape and flee goals, replan timers, cornered state, swing-back and flank state;
- gun-vs-melee sector counters and shared step ownership.

Although `BridgeFight.update(body)` accepts a body, the B42.23 implementation delegates to the singleton `BridgeMelee.update(body)`, which reads/writes `BridgeMelee.s` and publishes selected fields back to `BridgeFight.*`. A second update would overwrite the same melee phase, target, swing, fatigue, footwork and flee state.

### Firearms: `BridgeGunfight.lua`

There is a hard primary-body guard in `BridgeGunfight.update(body, S)`:
```lua
if Bridge.body ~= nil and body ~= Bridge.body then
    BridgeGunfight.body = nil
    return false
end
```
The B42.23 package splits gun behavior across `BridgeGunfight.lua`, `BridgeGunfightTarget.lua`, `BridgeGunfightFire.lua`, and `BridgeGunfightReload.lua`; these files all mutate the shared `BridgeGunfight` table and share one target, gun assignment, aim, pending-shot, shot timing, draw/stow, line-of-fire, friendly list, standoff, reposition, ammo, reload, magazine-care, ejection, and melee-fallback state. The `OnTick` callback calls the singleton `BridgeGunfight.tick`; `pendingShot` and result handlers are singleton-owned.

Client command payloads currently do not identify the firing body:
- `gunShot`: target online ID/NPC ID and target coordinates only.
- `gunReload`: action plus reload arguments.
- `gunLoadOne`: item ID/type and optional magazine ID.
- `gunUnloadOne`: item ID.

`BridgeGunfight.onResult(args)` in `BridgeGunfightFire.lua` consumes the single `BridgeGunfight.pendingShot`; `onReloadResult(args)` in `BridgeGunfightReload.lua` mutates the single reload state. Two concurrent actors would misattribute late or interleaved responses. `stay/Bridge/common/media/lua/client/BridgeMain.lua` routes `gunResult` and `gunReloadResult` directly to those singleton handlers from its global `OnServerCommand` dispatcher; neither response carries a companion persistent ID or action token.

### Weapon and aim

`BridgeWeapon` and `BridgeAim` are not stateless helpers. Their own tables and cross-calls to inventory, movement, task and gunfight state must be classified function-by-function. Body-explicit arguments do not make shared weapon assignment, hand synchronization, aim progression or movement callbacks independent.

## 2A. Melee hit-execution blockers (verified at function level)

The source-level call graph was inspected before any secondary hit call was added:

- `BridgeMelee.beginSwing(body,t,opts)` writes `BridgeMelee.s` fields and calls `publishFacade`; it also uses global `BridgeMove.stopPath`, global pose ownership and the shared `BridgeFight` facade. It is not safe to call for slot 2.
- `BridgeMelee.swingTick(body,red,mode,S,now)` reads and mutates `BridgeMelee.s.pub`, `BridgeMelee.s.phase`, and global swing timing. At the hit moment it calls `BridgeFight.hitTarget` or `BridgeFight.shoveResolve`.
- `BridgeFight.hitTarget` is body-explicit but not actor-pure. It reads/writes `BridgeFight.fatigue`, `BridgeFight.crowd`, `BridgeFight.lastReaction`, `BridgeFight.lastHeadSound`; it derives victim reaction from `BridgeMelee.s.pub.anim`; it calls shared `BridgeFight.confirmKill`, `BridgeMelee.clearShoveStreak`, and the shared fatigue/damage helpers. Two actors can therefore cross-contaminate hit reactions, fatigue, animation selection, shove state and diagnostics.
- `BridgeFight.weapon(body)`, `attackAnims`, and `weaponReach` contain body/item-explicit portions, but they do not provide a complete actor-owned attack transaction. `critRoll`, `swingFrames`, `tire`, `computeSwing`, and shove resolution depend on global skills/profile/fatigue/diagnostic state.
- The secondary implementation must not call `BridgeMelee.beginSwing`, `BridgeMelee.swingTick`, `BridgeFight.hitTarget`, `BridgeFight.shoveResolve`, `BridgeFight.update`, or `BridgeFight.reset` until the dependent formulas, reaction context, kill-credit side effects, fatigue/skill updates and action cleanup have been ported behind actor-owned interfaces.

The current addon therefore intentionally stops at target ownership and safe candidate discovery. It now also exposes an actor-owned melee action reservation lifecycle built on `ActorRegistry.beginAction/validateAction/renewAction/finishAction/cancelAction`. The reservation binds slot 2's persistent ID, generation, current target ID and a unique action token; it can be renewed only after actor/target validation, expires, automatically recovers on the next begin request after stale-token cleanup, and cancels/cleans up with target release or actor invalidation. This is only a transaction boundary for a future executor: it does not start a swing animation, calculate damage, or invoke upstream hit methods. A target lease is not permission to apply damage. The next implementation unit is an actor-owned `MeleeHitContext` (actor identity + generation + target identity + action token + fatigue/crowd snapshot + animation/reaction metadata), followed by independently tested damage and hit-confirmation helpers. Do not copy the 2,175-line singleton module wholesale and do not temporarily swap any global tables.

## 3. Server-authority blocker (confirmed)

The B42.23 server file `stay/Bridge/common/media/lua/server/BridgeServer.lua` has a single companion body per player record:
- `record(who)` returns `ModData.players[who]`.
- `currentBody(who, rec)` resolves `rec.bodyId` and caches one `BridgeServer.bodies[who]`.
- `companionAt(player, args, reach)` calls that single `currentBody`.
- Reload state is stored directly on the same per-player `rec` (for example `gunReloadStage`, `gunReloadUntil`, `gunReloadMagId`, `gunReloadFamily`, `gunReloadRounds`).
- `BridgeServer.magRef` and `BridgeServer.gunDesc` are keyed by player identity, not actor identity.
- `onClientCommand(module, command, player, args)` dispatches by player and command; current client gun payloads contain no secondary persistent body ID or action token.

Server helpers `applyGunHit(body, gun, target, damage, crit)` and `gunExtraCandidates(body, player, primary, modeRange)` accept an explicit body, but the current body resolver and per-player reload protocol select only the primary record. This is a protocol/ownership issue, not a missing UI option.

The command registration is located in `stay/Bridge/common/media/lua/server/combat/BridgeGunServer.lua`. Note: `Bridge/common` is a separate older source snapshot (`modversion=0.7`, minimum B42.21), not a byte-identical mirror of the B42.23 package (`stay/Bridge/common`, `modversion=0.7.8.1`, minimum B42.23); audit and patch the latter for this addon. `Events.OnGameStart` and `Events.OnServerStarted` call `register()`, which attaches `gunShot`, `gunReload`, `gunLoadOne`, and `gunUnloadOne` handlers to `BridgeServer.Commands`. `BridgeServer.lua` dispatches `OnClientCommand` by command name through that table. The `gunShot` handler resolves only `rec.bodyId` via `BridgeServer.currentBody(who, rec)`, validates the target and consumes ammo, then replies with `gunResult`; reload handlers mutate the same player record and reply with `gunReloadResult`. This confirms the server-side actor-identity gap is in the command payload/record/handler contract, not merely in an unlocated registration. Do not route slot 2 through the current handler or temporarily overwrite `rec.bodyId` to impersonate it.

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

In the B42.23 package, `BridgeFight.update(body)` delegates directly to `BridgeMelee.update(body)`. `BridgeMelee.s` is the actual singleton state owner and publishes compatibility fields to `BridgeFight`. `BridgeMelee` also uses `BridgeMove` for approach, retreat, footwork, and fence climbing; `BridgeAim` for aim bump/pose behavior; and `BridgeGunfight` for gun handoff/shove behavior. The gun controller is split into target, fire, and reload submodules but shares the same `BridgeGunfight` table. The actor-isolation boundary therefore includes `BridgeMelee.s`, the published `BridgeFight` facade, all `BridgeMove` state touched by combat, `BridgeAim`, and all four gunfight modules—not merely `BridgeFight.update`.

## 9. Latest hardening — candidate-source integrity

Candidate discovery now treats list metadata and indexed reads as part of the trust boundary:

- A Java/JNI `size()` call must succeed and return a finite, non-negative integer. A thrown call, NaN, infinity, negative or fractional size aborts the scan instead of pretending the source is empty.
- Every Java/JNI `get(index)` is protected. If a later index read throws after earlier candidates were read, the entire scan is abandoned before any candidate lease is acquired. The addon does not silently fall back to a Lua table index for a failed Java getter.
- Animal-provider list sizes and entries use the same guards.
- Knox NPC providers must return a dense numeric Lua array. Sparse arrays, metadata keys, or unreadable entries are rejected; raw indexed reads avoid invoking an untrusted `__index` metamethod.
- The combined candidate cap remains in force across all providers.

Regression coverage includes malformed NaN sizes, primary-list JNI entry failure, animal-list JNI entry failure, sparse Knox arrays, per-source overflow and combined overflow. These checks protect candidate discovery only; they do not create a live melee executor.

## 10. Latest hardening — target safety boundary

The Dual Companion target-ownership layer was tightened without introducing any upstream singleton combat calls:

- Companion exclusion uses BridgeCompanion.bodies() as its canonical enumeration. The optional upstream isBody helper is deliberately bypassed because some implementations assume a zombie ModData shape and may throw for animal/NPC wrappers. A present authoritative BridgeServer.isCompanionBody adapter must return a readable boolean; an exception or malformed result rejects the candidate. Missing or malformed canonical enumeration also fails closed.
- isDead() must exist and return an explicit boolean. A missing method, JNI exception, or non-boolean result is an unreadable target state and blocks acquisition.
- isOnKillDone() must likewise exist and return an explicit boolean; an unreadable kill-animation state is not treated as false.
- Zombie hostility filtering requires readable harmless/friendlyNpc/dragged predicates and a readable ownerRisen result. Missing, throwing, or non-boolean results reject the candidate; no absent filter is silently treated as false.
- Lifecycle regressions exercise each failure path. These changes harden target ownership only; they do not add autonomous melee/firearm execution.



## 11. Latest hardening — traversal lease exception

The owner-cleanup exception for an engine-owned climb now requires a structurally valid exact reservation: matching owner and token, a normalized primitive task ID, a finite non-negative acquisition timestamp, and a finite expiry strictly later than acquisition. If the monotonic clock is readable, an expired lease is not preserved. If the clock is unavailable, the coordinator conservatively retains only that exact valid reservation because it cannot prove the engine climb has ended. Malformed task IDs and expired reservations are removed with the owner's other leases. Regression tests cover expired leases, malformed task/acquisition metadata, and clock loss during an active climb.

This is a lease-lifecycle correction only. It does not add new traversal types or claim full stairs/high-fence/vehicle parity.


## 12. Latest hardening — authoritative lease record validation

The coordinator now treats the lease table as authoritative and the owner index as a repairable cache. Pruning rejects malformed target keys, non-normalized owner/task identities, non-finite or incorrectly typed acquisition/expiry timestamps, expiry values earlier than acquisition, expired leases, and invalid integer tokens. Lease removal tolerates a malformed per-owner index entry and removes the authoritative lease without throwing. Numeric-string timestamps are not coerced into trusted metadata. Regression tests cover the newly guarded corruption paths.

A zero-duration reservation (`expiresAt == acquiredAt`) is never retained, including when the clock cannot be read. Preservation requires a strictly positive lease interval.

The canonical `validLeaseRecord` helper is used by both normal pruning and the traversal exception. This avoids duplicating identity/token/timestamp validation in two cleanup paths and keeps their acceptance criteria identical.

Explicit pruning timestamps are not coerced with `tonumber`: callers must supply a finite numeric monotonic timestamp. This prevents untrusted string input from becoming expiry authority.
