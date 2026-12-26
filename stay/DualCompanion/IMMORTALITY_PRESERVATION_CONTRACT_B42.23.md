# Companion Immortality Preservation Contract — B42.23

Status: LOCKED REQUIREMENT for Stay With Me – Dual Companion / Sim Life Ultimate.

## 1. Required outcome

Companion 1 and Companion 2 must retain the same immortality / protection-from-death behavior supplied by the installed Stay With Me Original version. Adding Dual Companion or any Sim Life feature must not make either companion killable.

This contract preserves the upstream behavior. It does not authorize inventing a second health system, replacing the upstream protection mechanism, or assuming how that mechanism works before auditing the exact B42.23 source.

## 2. Ownership

- Stay With Me Original remains the owner of its companion lifecycle, health/injury behavior, damage handling, and existing immortality implementation.
- Dual Companion may read validated status for decisions, diagnostics, and safe action gating.
- Dual Companion must not replace, bypass, weaken, or independently reimplement the Original immortality mechanism.
- Companion 2 must receive the same protection as Companion 1 through a verified actor-aware integration path. A primary-only singleton check is not proof that Companion 2 is protected.
- No temporary swap of Bridge.body, Bridge.store, combat globals, or other upstream singleton is permitted to make a secondary actor appear to be the primary.

## 3. Forbidden side effects

No Dual Companion / Sim Life feature may cause or enable companion death through:

- melee or firearm combat, friendly fire, explosions, environmental damage, or zombie attacks;
- autonomous survival, needs, fatigue, mood, weather, routine, hobby, or home-life logic;
- task execution, inventory transactions, first-aid/medical interactions, equipment changes, or appearance changes;
- save/load, migration, chunk unload/reload, stale-wrapper recovery, actor-generation invalidation, or compatibility adapters;
- optional integrations such as Project Viewpoint, Lifestyle: Hobbies, Lean & Lie, Project A-Life, ZombieBuddy, or TDDUP.

Do not write companion health, death, reanimation, or damage state as a shortcut for implementing combat, injury, needs, or recovery. Do not add a competing immortality toggle or silently change the Original's configured behavior.

## 4. Death-state reads and lifecycle semantics

- A read of isDead() may be used as a defensive lifecycle/identity check; it is not permission to create a death path.
- An unreadable or ambiguous death-state result must fail closed for control and destructive operations. It must not be interpreted as permission to kill, remove, respawn, or overwrite the saved identity.
- A confirmed death result must follow the exact existing Stay With Me lifecycle semantics and be reported for investigation; the addon must not silently clear the persistent identity or auto-respawn a replacement.
- Explicit Remove Companion is an administrative removal operation, not a combat death and not a change to immortality.
- Wait, Stay, Follow, combat interruption, task cancellation, and chunk unload must never be treated as death.

## 4A. Verified B42.23 Original source behavior and addon gap

The repository's bundled B42.23 Stay With Me source was inspected on the PR branch:

- `stay/Bridge/common/media/lua/client/BridgeMain.lua`, `humanize(body)`: sets `setShootable(false)`, `setInvulnerable(true)`, `setGodMod(true)`, and the Original `healthBuffer()`.
- `stay/Bridge/common/media/lua/client/core/BridgeBodyAI.lua`, `applyLook(z)`: reapplies non-shootable, invulnerable, God Mode, and the Original health buffer to companion bodies.
- The same `BridgeBodyAI.lua` update path applies `setAvoidDamage(true)` when `Bridge.mortal` is false and calls `Bridge.keepHealth(body)` on the Original health cadence when not multiplayer and not mortal.
- The addon lifecycle wrapper deliberately routes the registered secondary around the Original primary-singleton `Bridge.onZombieUpdate` path. Therefore calling only `Bridge.humanize(body)` at spawn is not enough to prove that the secondary continues receiving all protection maintenance.

### v0.6.11 implementation

The secondary actor context now owns a protection tick counter. Each secondary update reapplies the Original per-body flags (`setShootable(false)`, `setInvulnerable(true)`, `setGodMod(true)`; and `setAvoidDamage(true)` under the Original non-mortal policy). On the bounded actor-local health cadence it calls the Original `Bridge.keepHealth(body)` with the exact secondary body. No addon-side `setHealth`, kill, reanimation, or injury mutation was added.

If a required protection setter fails, or the Original health-guard API is unavailable when the non-mortal health guard is due, the secondary update fails closed before advancing autonomous jobs or issuing new movement commands. This is a protection-maintenance safeguard, not proof of live in-game immortality; the copied-save tests below remain mandatory.

## 5. Required tests

Automated/source-level checks:
- Verify addon code does not call death/health mutators or install competing damage/death hooks.
- Verify slot 1's Original lifecycle and immortality path remain untouched.
- Verify slot 2 uses a supported Original actor-aware protection path; do not infer this from shared data tables or target ownership.
- Verify unknown death-state reads fail closed and cannot clear either companion's saved identity.
- Verify removal is explicit, actor-scoped, and distinct from death handling.
- Verify no feature adapter can bypass these invariants.

Copied-save B42.23 runtime checks:
1. With the normal mod stack enabled, expose each companion separately to a controlled hostile/damage scenario and verify both remain protected exactly as the Original intends.
2. Repeat while the other companion is following, waiting, performing a task, or in a social activity; neither actor's protection may depend on the other's state.
3. Repeat after save/load and chunk unload/reload.
4. Repeat with combat, autonomous jobs, inventory/equipment, and optional integrations enabled as each feature becomes available.
5. Verify the original companion remains protected and behaves as before when the addon is disabled.

Runtime evidence must include the exact game build, mod versions, actor persistent IDs, relevant console log, and observed result. Mock tests and source assertions alone do not prove in-game immortality.

## 6. Release gate

Immortality preservation is a critical acceptance criterion, not an optional feature and not a percentage-weighted cosmetic item. Any regression blocks release and merge. Keep the PR Draft until both companions pass the copied-save runtime checks with the user's full B42.23 mod stack.

## 7. Change control

This requirement may only be changed by an explicit user request. Any proposed technical change must document the exact upstream mechanism, affected hooks, actor coverage, save/lifecycle effects, and regression evidence before implementation.
