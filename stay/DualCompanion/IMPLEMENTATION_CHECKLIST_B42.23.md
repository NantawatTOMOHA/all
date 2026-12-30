# Dual Companion B42.23 — Implementation Checklist

## Dependency / optional integration / compatibility contract — 2026-12-26

- [x] Added the normative `DEPENDENCY_AND_INTEGRATION_CONTRACT_B42.23.md` defining required, optional, reference-only, and compatibility-target classifications.
- [x] Confirmed addon metadata retains exactly `require=Bridge`: Stay With Me Original remains Main Mod / Required Dependency.
- [x] Documented Dual Companion as Add-on / Extension; Original files remain unmodified and Companion 1 remains Original-owned.
- [x] Classified Viewpoint Stay With Me: Sim Life as development-time reference only, never a runtime dependency.
- [x] Classified Lifestyle: Hobbies and Lean & Lie as optional integrations whose absence must not block core addon startup.
- [x] Classified Project A-Life, ZombieBuddy, and TDDUP as compatibility targets, not required dependencies; systems must remain enabled.
- [x] Recorded Workshop IDs / Mod IDs for Viewpoint Sim Life, Lifestyle: Hobbies, and Lean & Lie; captured Lifestyle's permission restriction and Lean & Lie's TchernoLib dependency.
- [~] Confirmed Lifestyle's current listing advertises B42.23+, but concrete callable adapter APIs and permission are not established; Lean & Lie's B42.23 adapter API is also unverified.
- [x] CI dependency-classification guard passed in PR run 51938575107 and Push run 51938644238; addon metadata retains only `require=Bridge`.
- [ ] Implement and test concrete Lifestyle: Hobbies / Lean & Lie adapters only after exact source/API and B42.23 compatibility are verified; absent-mod fallback must remain covered.
- [ ] Run copied-save in-game matrix with optional mods absent/present and Project A-Life, ZombieBuddy, and TDDUP enabled; verify their systems remain active.


Last reconciled 2026-12-29 after scheduler recovery regression repair, duplicate inventory identity rejection, and root/context race hardening for Companion 2 inventory snapshots. Current ledger is calculated from the checkbox entries below; see the latest reconciliation section at the end. Counts are literal checkbox totals; Partial is not counted as Done.
This is an implementation-status ledger, not a release approval. "Done" means implemented in the addon and covered by the named automated tests; it does not imply in-game validation.

Legend: [x] implemented and automated-test covered; [~] partial foundation or incomplete coverage; [ ] not implemented / not verified.

## 1. Scope and safety invariants

- [x] B42.23 target pinned to build `bda9fe80f6`, classpath 2723; exact runtime JAR fixture checked in CI.
- [x] Single-player-only guard; multiplayer requests fail closed.
- [x] Slot 1 remains owned by upstream Stay With Me; addon rejects slot-1 control.
- [x] No temporary swap of `Bridge.body`, `Bridge.store`, `BridgeFight`, `BridgeTask`, or primary singleton controllers.
- [x] No no-clip, collision disabling, emergency teleport, zombie-count reduction, or NPC/AI disable workaround.
- [x] PR remains Draft; no claim of full parity or merge readiness.

## 2. Identity, lifecycle, spawn and removal

- [x] Stable persistent-ID registry for slot 1 and slot 2; Java wrapper identity is transient.
- [x] Generation tokens invalidate stale actor callbacks after wrapper replacement, chunk unload, ambiguity, and recovery.
- [x] Exact loaded-square, liveness, identity, and uniqueness checks before actor control.
- [x] Duplicate persistent IDs resolve as `ambiguous`; unreadable IDs resolve as `unreadable`; both fail closed.
- [x] Public secondary mode, formation, movement-task, and removal commands require exact unique actor resolution.
- [x] Status reports duplicate identity explicitly instead of selecting an arbitrary matching wrapper.
- [x] Status distinguishes an unreadable actor registry from a genuinely unloaded secondary.
- [x] Spawn rejects an already-saved secondary and enforces a maximum of two live companions.
- [x] Spawn validates primary, player, vehicle, spawn square, and upstream humanize APIs.
- [x] Spawn creation is protected; prior `Bridge.creating` value is restored after API failure.
- [x] Unexpected multi-body spawn results are rejected and exact returned bodies are rolled back where verifiable.
- [x] Registration is slot-local and requires lifecycle/adoption/cleanup guards.
- [x] Registration rejects a candidate whose persistent ID collides with the primary and verifies exactly one matching body in the loaded world before saving the slot.
- [x] Removal requires exact identity, unique world presence, safe vehicle/action state, and verified world absence before clearing saved identity.
- [x] Removal failure retains saved identity and attempts safe humanize recovery.
- [x] Chunk unload/reload simulation restores exact ID with a new generation; no duplicate spawn.
- [x] Stale Java wrapper is not mistaken for the current body.
- [~] Death/re-adoption and all upstream cleanup hooks need further real-game validation.
- [ ] Transactional pre-game two-slot configuration UI and separate appearance/equipment/spawn presets.

## 3. Actor context and controller isolation

- [x] Per-actor context shells for movement, combat, task, inventory, appearance, traversal, formation and social diagnostics.
- [x] Defensive snapshots are returned; callers do not receive the mutable internal controller tables.
- [x] Static dead-code/redundancy sweep removed unused `validCombatMode`/`validPlayerPair` and the no-op `resolveSecondaryBody` alias; traversal and combat APIs now share one canonical secondary actor/context resolver instead of repeating the same identity-generation guard block; combat target reset and secondary mode restoration are centralized so invalidation/release and refresh/create/update paths cannot drift apart; Follow and queued-task path requests/updates share the same guarded path helpers. ModData mode reads and marker writes are protected against throwing metatables. Duplicate declarations, unused local helpers, and single-use local bindings are absent across all four addon Lua modules. The only remaining repeated 8-line shape is the protected world-zombie-list iteration used separately for saved-ID recovery and live-companion counting; these are retained as distinct operations because their candidate filters and side effects differ.
- [x] Finite-number validation is guarded in both the main controller and the standalone social module. The small helper is intentionally duplicated so Social does not depend on client-controller load order; their clock policies differ (`nowMs` has a deterministic controller fallback, while Social fails closed when no clock exists). Both engine clock reads are protected with `pcall`.
- [x] Pose/Seat redundancy sweep: SeatResolver delegates identity/generation lookup to PoseController.resolveActor, chair/bed discovery shares one bounded scanner/sorter, and both approach task kinds share one generic TaskRuntime handler. The Sit/Stand state machine is separate only where animation and retryable rollback differ; it reuses the same actor lookup, exact-object identity, WorldCoordinator lease, TaskRuntime, PathFindBehavior2 and pose context rather than adding parallel managers. Small finite/integer/call guards remain module-local to avoid load-order coupling; no duplicate function declarations were found across the reviewed controller, resolver, coordinator, task-runtime and lifecycle-test modules.
- [x] Regression tests verify primary and secondary snapshots do not alias.
- [x] Primary update still routes to upstream handler exactly once; secondary update bypasses the singleton primary AI.
- [x] Ordinary unregistered zombies retain original update routing without an unnecessary persistent-ID lookup.
- [~] Context schemas and target reservation exist, but not every subsystem has a live per-actor controller.
- [ ] Full independent AI/needs/health/stamina/autonomy runtime for both actors.

## 4. Movement, Follow, Wait, formation and traversal

- [x] Secondary-owned path-follow update and per-tick duplicate-update guard.
- [x] Follow yields to climb, combat, recovery, vehicle, sleep, and unknown action states.
- [x] Wait/Stay does not interrupt an engine-owned climb; action/lease ownership is preserved until completion.
- [x] Bounded same-floor waypoint queue; validates finite coordinates, integer floor, range bounds, and queue capacity.
- [x] Queue progress, arrival, cancellation, and primary/secondary task-snapshot separation are tested.
- [x] Task enqueue fails closed on unreadable actor-floor reads; task cancellation validates single-player/store/context and advances a revision counter.
- [x] Task tests cover unreadable floor state, repeated cancellation, and multiplayer rejection.
- [x] Formation settings Left/Right/Rear are actor-local and persisted for slot 2.
- [x] Ordinary door traversal has target revalidation, action delay, lease, and verified completion.
- [x] Open intact window traversal is gated by hand state and window validity.
- [x] Only positively identified low fences are handled; crossing is verified by body movement.
- [x] Locked/custom-lock doors, garage doors, high fences and unsupported obstacle cases fail closed.
- [x] Primary and secondary cannot take the same obstacle lease; foreign actions are not cancelled.
- [~] Formation offsets are experimental; narrow-passage collision arbitration is not complete.
- [~] Stairs, ladders, vehicles, complex doors/windows and full traversal parity remain unsupported.
- [ ] Full upstream route/movement parity and in-game crowd/narrow-door tests with two companions.

## 5. Combat and weapons

- [x] Independent combat/footwork/weapon context tables (diagnostic/state isolation only).
- [x] Stable target identity and actor-generation-bound target ownership.
- [x] Target validation covers hostility, companion exclusion, primary-target conflict, health/death, floor, range, visibility, and identity readability.
- [x] Companion exclusion fails closed if the authoritative companion registry or identity adapter is missing, throws, or returns a non-boolean result.
- [x] Target death and kill-animation state require explicit boolean API results; missing/invalid APIs cannot be interpreted as a living attackable target. Zombie targets also require all friendly/dragged filters and owner-reanimation state to return explicit booleans.
- [x] Shared target lease prevents two companions claiming the same hostile; lease renewal/loss and safe owner-only release are covered.
- [x] Target scan is throttled; every source (spatial index, world-list fallback, animals and Knox NPCs) has a bounded read cap, plus a combined candidate cap; oversized sources fail closed before candidate access.
- [x] Wait/Stay, passive mode, identity invalidation and target loss release secondary target ownership.
- [x] Only `defend` and `passive` policy flags are accepted.
- [~] Actor-owned melee action reservation uses the shared Registry action-token arbiter; begin/validate/renew/finish/cancel, wrong-token isolation, TTL expiry/recovery, target-identity loss, passive-mode cancellation, target-release cleanup and actor-generation invalidation are regression-tested. A guard requires the action TTL to be shorter than the target lease TTL. It reserves a future action only; it does not play an attack animation or apply damage.
- [ ] Autonomous melee attack execution, swing timing, hit confirmation, damage/reaction, shove, recovery, fatigue and escape/footwork.
- [ ] Independent weapon selection, hand/equipment synchronization and melee fallback.
- [ ] Independent firearm target/aim/line-of-fire/friendly-fire/standoff/reposition.
- [ ] Actor-owned shot/reload/magazine/ejection state.
- [ ] Server shot/reload/load/unload requests with actor persistent ID + action token and response echo/validation.
- [ ] Late, duplicate, stale, wrong-actor and out-of-order server response tests.
- [ ] Concurrent C1/C2 attack runtime and real damage verification.

Important: upstream B42.23 melee and firearms are singleton-based. The source audit confirms direct calls or temporary singleton swapping are unsafe. Target ownership is not attack parity.

## 6. Jobs, chores and world-resource coordination

- [x] B42.23 task-kind source inventory: 35 explicit registrations across the task modules and `BridgeTask.lua`; see `TASK_RUNTIME_EXTRACTION_MAP_B42.23.md` for the exact kind-to-file map and verified singleton/callback dependencies. `BridgeTaskFeedPlants.lua` is helper code in this snapshot, not a confirmed standalone registered kind.

- [x] Shared world coordinator with owner/task lease, expiry, renewal, explicit release, owner cleanup and stale pruning.
- [x] Canonical world-target keys reject invalid/fractional/NaN coordinates.
- [x] Tests cover exclusive same-target ownership, concurrent distinct targets, expiry, wrong-owner release and corrupt leases.
- [x] Release requires the exact finite lease token; stale tokens cannot release a later lease with the same owner/task.
- [x] Owner cleanup scans the authoritative lease table, so a corrupt secondary index cannot strand reservations.
- [x] Actor invalidation during an engine-owned climb preserves only the exact traversal lease token and releases unrelated combat/job leases.
- [x] Stale or malformed keep-tokens preserve no lease; cleanup fails closed to full owner release.
- [x] Corrupt token counters recover above active tokens without reuse; corrupt root tables fail closed.
- [x] Lease acquisition fails closed when the monotonic clock is missing, throws, or returns NaN; expiry pruning never invents a timestamp.
- [x] Lease owner/task/object identities accept only stable string or finite numeric IDs; table/userdata/boolean addresses cannot become resource keys.
- [x] Expiry pruning also removes corrupt leases with missing/non-finite/non-integer tokens or malformed owner/task identities, preventing permanently stranded reservations.
- [~] Secondary bounded waypoint executor plus generic actor-owned job lifecycle runtime; eight upstream leaf kinds (`lightsOn`/`lightsOff`/`openCurtains`/`closeCurtains`/`openDoors`/`closeDoors`/`openWindows`/`closeWindows`) are registered as adjacent-only actions. The other 27 upstream task kinds remain unregistered.
- [~] Full upstream job catalogue inventory is now mapped at the registration/file level; full per-kind dependency/side-effect audits and actor-safe task-family migration remain incomplete.
- [~] Generic job start/update/cancel/timeout/resource-contention retry and actor-invalidation cleanup are implemented and regression-tested; per-family retry/interruption semantics and live death/chunk-unload job behavior still need in-game validation.
- [ ] Loot, cleaning, farming, crafting, chopping, first aid, home chores and autonomous activities.
- [ ] Item/container/work-square reservations and verified side-effect rollback.
- [ ] Concurrent non-conflicting jobs in game.

## 7. Inventory, equipment and appearance

- [x] B42.23 source audit completed for `BridgeInventory.lua`, `BridgeAppearance.lua`, and `BridgeOutfit.lua`; primary-body defaults, global gesture/transfer state, shared timed-action queue, and store-bound appearance pipeline are mapped in `UPSTREAM_SOURCE_INVENTORY_B42.23.md`.
- [~] Separate diagnostic context snapshots exist.
- [ ] Per-actor inventory read/write adapter using exact source/destination body/container and stable item identity. Source audit confirms the upstream body-parameterized helpers are not safe end-to-end for slot 2.
- [ ] Transactional remove/add with rollback and partial-failure handling.
- [ ] Item-level and container-level reservations; duplicate item transfer prevention.
- [ ] Independent equipment/attachments/weapon gestures.
- [ ] Per-companion appearance profile, editor session, preview/cancel/apply/rollback and save/load. Source audit confirms the upstream editor candidate and store are global/primary-bound.
- [ ] Character-creation-style appearance UI for Companion 2.
- [ ] Tests proving one companion's appearance/equipment changes cannot mutate the other.

## 8. Social relationships and dialogue

- [x] Versioned social graph v2 and additive v1 migration preserving legacy relationship edges.
- [x] Separate directed Player↔C1 and Player↔C2 relationship records, including independently stored companion-to-player response edges.
- [x] C1↔C2 directed friendship/trust relationship records.
- [x] Bounded relationship dimensions, event history, duplicate-event window and daily event cap.
- [x] Generic events cannot write Romance; explicit proposal/response path is consent-gated.
- [x] Accepted romance requires persisted explicit consent; duplicate/pending proposal spam is blocked.
- [x] Shared Life gate requires mutual close friendship and trust; friendship does not automatically imply romance.
- [x] Bounded speaker-addressed dialogue queue; corrupt queue entries and invalid cooldown timestamps are rejected before delivery.
- [x] Social IDs accept only stable primitives; missing, explicitly corrupt, or colliding saved identities disable relationship writes and dialogue.
- [x] Social timestamps reject NaN/infinity, use a guarded engine-tick fallback, and fail closed if neither clock is usable.
- [x] Social state mutation and dialogue APIs enforce the single-player boundary.
- [x] Event validation occurs before relationship-edge mutation; invalid events do not create or alter relationship records.
- [~] Queue/data logic is automated-tested; not wired to live relationship event sources or in-world speech rendering.
- [ ] NPC reaction/dialogue AI, actual speaker-body rendering, autonomous conversation and cooldown integration.
- [ ] Three-person dialogue scenes and relationship milestone scenes in game.

## 9. Save, compatibility and failure handling

- [x] Existing primary save fields are preserved; secondary fields are additive.
- [x] Secondary relationship history is retained when its body is removed.
- [x] Transient actor generation invalidates stale callbacks across unload/reload.
- [x] Missing, ambiguous and unreadable identities fail closed rather than auto-respawning.
- [~] Full versioned root schema, migration matrix and corrupted-secondary recovery need more work.
- [ ] Copied-save tests for all migration versions, interrupted save/load, partial/corrupt data and rollback.
- [ ] Integration verification with ZombieBuddy, Viewpoint, Project A-Life and the user's complete mod stack.

## 10. Automated tests and runtime evidence

- [x] Lifecycle regression suite covers spawn/rollback, primary isolation, registry identity, wrapper reload, generation invalidation, movement, traversal, target ownership and failure cases.
- [x] Social regression suite covers migration, directed independent edges, consent, caps, duplicate suppression, stable identity validation, clock failure, queue corruption/cooldown and multiplayer rejection.
- [x] World coordinator regression suite covers exclusive/concurrent leases, expiry, invalid IDs/keys, exact-token release, stale-token rejection, exact traversal-lease preservation during owner cleanup, clock failures, corrupt roots/indexes/counters and malformed records.
- [x] Combat target scanning guards target wrappers that become invalid between validation and candidate ranking; the candidate is skipped without aborting the scan.
- [x] Spatial-index, fallback, animal and Knox NPC source sizes are bounded before iteration; the combined candidate count is bounded across providers. Regression verifies an oversized spatial provider is rejected before any JNI-backed `get(index)` call.
- [x] Combat candidate enumeration fails closed on unreadable JNI `size()`/`get(index)` calls and malformed/sparse Knox arrays; regression cases for primary-list entry failure, animal-list entry failure, NaN size and sparse Knox arrays passed the latest runtime/lifecycle job in run `51758928439`.
- [x] Static source assertions prohibit calls to `BridgeMelee`, `BridgeGunfight`, `BridgeFight.hitTarget`, and `BridgeFight.shoveResolve` from the addon runtime; latest runtime/lifecycle job passed in run `51758928439`.
- [x] Combat APIs fail closed when the mutable actor combat context is missing or corrupted.
- [~] Melee action-token lifecycle tests cover duplicate reservation, wrong token, renew, finish, cancel, invalid TTL configuration, TTL expiry/recovery, target identity loss, passive mode, target-release cleanup and actor invalidation; no hit executor is enabled.
- [x] Combat target regressions cover missing, throwing and non-boolean isDead/isOnKillDone results; optional isBody helper failure falls back to canonical enumeration; authoritative server companion-check failure rejects acquisition.
- [x] Secondary mode restoration shares one guarded helper across registry refresh, zombie creation and update; regressions verify ModData mode-read and marker-write failures do not escape the update hook.
- [x] Zombie target selection fails closed if the owner-reanimation state API throws; it cannot assume the target is safe to attack.
- [x] Runtime implementation commit `d3e2596a` passed the Dual Companion B42.23 runtime/lifecycle job in workflow run `51742492251`, including Lua 5.1 lifecycle/social/world-coordinator tests and exact B42.23 runtime/API fixture checks. Other jobs in that workflow were still running at checklist reconciliation.
- [x] Spatial target-list sizes reject NaN, infinity, negative and fractional values before iteration.
- [x] Controller timestamp fallback is protected with `pcall`; a valid `Bridge.tick` fallback is covered by a lifecycle regression test.
- [x] Commits `d26d8927`, `d752faa3`, `7f35042d`, `9f6f6dbc`, `f2ac7695`, and `eeab5c0a` have successful Dual Companion runtime/lifecycle checks.
- [x] Implementation commit `f31911b3` passed all three CI jobs (run `51733626638`): Lua 5.1 syntax, Dual Companion B42.23 runtime/lifecycle plus exact runtime/API fixtures, and Java 25 compile.
- [x] Implementation commit `8be0c3bb` passed all three CI jobs (run `51734261812`): Lua 5.1 syntax, Dual Companion B42.23 runtime/lifecycle plus exact runtime/API fixtures, and Java 25 compile. Coverage includes the shared combat actor resolver, corrupted-context rejection, and centralized target-state cleanup.
- [x] Implementation commit `c257d05d` passed all three CI jobs (run `51735266199`): Lua 5.1 changed-file syntax/regressions, Dual Companion B42.23 runtime/lifecycle plus exact runtime/API fixtures, and SmartZOptimizer Java 25 compile.
- [x] Implementation commit `98bc6e99ba8a` passed all three CI jobs (run `51749742832`): changed-file Lua 5.1 syntax/regressions, Dual Companion B42.23 runtime/lifecycle and exact API fixture checks, and SmartZOptimizer Java 25 compile. This commit adds bounded per-source and aggregate combat candidate scanning.
- [~] Commits `39240c71`, `e9afdc0b`, and `3f5a3ce6` add fail-closed JNI list-size/entry handling, dense Knox array validation, and static guards against invoking upstream singleton combat execution; the B42.23 runtime/lifecycle job passed in run `51752952054`.
- [x] Historical note: commits `ffbf0204`, `27522778`, `eef5c67f`, `af4f9867`, `78b478af`, `22e8c64b`, `f630cb5d`, `2067795d`, and `9a527bd5` add actor-owned melee action reservation and renewal; subsequent full runtime CI is recorded at run `51758928439`.
- [x] Implementation commit `74eb37e4` passed the Dual Companion B42.23 runtime/lifecycle job in run `51753648358`, covering the melee action reservation, renewal, finish/cancel, expiry, target-release cleanup and actor invalidation tests. The initial run `51753478568` failed on a test-fixture ordering assertion; the fixture was corrected to reacquire its target after cleanup, then the B42.23 job passed.
- [x] Commits `bc63ee9a` and `ec4bd1db` add automatic stale-action recovery in `beginMeleeAction`; all three jobs passed on the tested head in run `51753746947`.
- [x] Commits `81e8bc6d`, `f2b8afca`, and `4338bf84` add target-identity-loss, passive-mode cancellation, and passive-mode rejection of new melee reservations; all three workflow jobs passed in run `51754097883`.
- [x] Implementation commit `58036148` passed the Dual Companion B42.23 runtime/lifecycle job and changed-PR-files Lua syntax/regression job in run `51754198660`, including TTL misconfiguration regression.
- [x] Historical run `51754198660` Java 25 status was superseded by the all-green Java job in run `51758928439`; Java compilation is unrelated to Dual Companion B42.23 gameplay validation.
- [x] Commits `d6538efc`, `25f02884`, and `58036148` add runtime validation of the action-vs-target TTL invariant; their later full runtime CI is included in run `51758928439`.
- [~] Melee source audit now traces `beginSwing` → `swingTick` → `BridgeFight.hitTarget` and records the shared fatigue/crowd/reaction/kill-credit dependencies. No unsafe singleton melee call was added; actor-owned hit execution remains unimplemented.
- [x] Runtime regressions on `c257d05d` cover guarded mode restoration, ModData read/write failures, shared path request/update helpers, and injected path request/update failures.
- [x] The runtime/lifecycle job on `f31911b3` explicitly passed actor invalidation during climbing, exact traversal lease retention, transient target-wrapper failure, owner-reanimation API failure, and malformed spatial-list-size guards.
- [x] Existing A-Life, Residents, outpost, BodyLoot, IdleLife, dense-horde and TDDUP Follow regression tests passed in preceding CI runs.
- [ ] Full in-game runtime test on a copied B42.23 save.
- [ ] In-game verification with ZombieBuddy + Viewpoint + Project A-Life and full active mod list.
- [ ] Performance profiling with two companions under ordinary and high-zombie populations.
- [ ] Release packaging/install/uninstall/upgrade test and final user-facing controls documentation.


### CI scope clarification (latest tested implementation commit `98bc6e99ba8a`, run `51749742832`)

- [x] The Dual Companion B42.23 runtime/lifecycle job passed on head `98bc6e99ba8a`, including Lua 5.1 parsing, the full lifecycle regression suite (including the new spatial-source and combined-candidate scan caps), the exact `bda9fe80f6` runtime fixture, and movement/world-list API checks.
- [x] The changed-PR-files Lua syntax/regression job also passed on the same implementation head.
- [x] SmartZOptimizer Java 25 compile subsequently passed; all three jobs in run `51749742832` are now green. The Java job still validates the B42.22.2 fixture only, as noted below.
- [!] The SmartZOptimizer Java job restores and verifies the **B42.22.2** runtime fixture. Its success is not evidence of B42.23 Java/API compatibility for Dual Companion, nor does it validate melee/firearm behavior.
- [x] The B42.23-specific checks are fixture/mock-based and do not substitute for in-game validation with the user's full mod stack.

## 11. Release gate

- [ ] Every parity row above is implemented or explicitly excluded by user-approved scope.
- [ ] All automated tests and B42.23 API checks pass on the final head.
- [ ] Copied-save integration matrix passes with the real mod stack.
- [ ] No primary companion regressions, no stale callback side effects, no duplicate work/items, and no collision/AI workarounds.
- [ ] PR reviewed, no unresolved failures, and user approves release.
- [ ] Only then remove Draft status and consider merge.



### Latest lease-cleanup hardening (2026-12-25)

- [x] `WorldCoordinator.releaseOwnerExcept` now preserves a traversal lease only when its target key, owner, exact token, normalized task identity, and expiry metadata are readable and valid.
- [x] When the monotonic clock is readable, an already-expired traversal lease is released during actor invalidation rather than being retained by the traversal exception.
- [x] When the clock is unavailable, the coordinator conservatively preserves only the exact structurally valid reservation; it does not invent a timestamp or release an in-progress engine climb based on an unverifiable expiry.
- [x] Regression cases cover expired traversal leases, malformed task identities/acquisition timestamps, and clock loss during an engine-owned climb. The clock-loss case confirms that only the exact valid traversal lease is retained and can be released after clock recovery.
- [x] Commit `d6cb644d` passed the Dual Companion B42.23 runtime/lifecycle job in workflow run `51755318962`, including Lua lifecycle regression execution and exact B42.23.0 fixture/API checks. The changed-file Lua syntax and unrelated SmartZOptimizer Java 25 jobs were still running at reconciliation.
- [x] Earlier commit `f71fc454` passed all three workflow jobs in run `51755236560`; this includes the expired-lease, malformed-task and clock-loss regression cases, before the later acquisition-timestamp validation was added.
- [x] Historical pending syntax/Java status for run `51755318962` is superseded by the all-green syntax and Java jobs in run `51758928439`.


### Latest coordinator corruption hardening (2026-12-25)

- [x] Lease pruning now validates the authoritative target key, normalized owner/task IDs, finite numeric acquisition and expiry timestamps, timestamp ordering, expiry against the monotonic clock, and integer token before retaining a record.
- [x] Numeric-string expiry metadata is rejected rather than silently coerced.
- [x] Corrupt per-owner secondary-index entries are discarded during lease removal; the authoritative lease table remains the source of truth and cleanup does not throw because an index value is malformed.
- [x] Regression cases cover NaN acquisition time, string expiry metadata, a zero-duration traversal lease during clock loss, and a non-table per-owner index entry.
- [x] Commit `1cb41e46` passed all three workflow jobs in run `51756444677`: changed-file Lua 5.1 syntax/regressions, Dual Companion B42.23 runtime/lifecycle/API fixtures, and SmartZOptimizer Java 25 compile.
- [x] The zero-duration traversal regression on commit `fd41ffd6` passed the Dual Companion B42.23 runtime/lifecycle job in run `51756519415`; Lua syntax and Java 25 jobs were still in progress at reconciliation.
- [x] The canonical shared-validator refactor is included in subsequent all-green runtime/lifecycle CI run `51758928439`.

- [x] Zero-duration traversal reservations are rejected even when the clock is unavailable; preservation requires `expiresAt > acquiredAt`.

- [x] Extracted a single canonical `validLeaseRecord` validator shared by pruning and traversal-preservation logic so the two cleanup paths cannot drift into accepting different lease metadata. This is an intentional deduplication of validation logic.

- [x] Explicit `WorldCoordinator.prune(at)` timestamps now require finite numeric values; numeric strings are rejected rather than coerced. Regression coverage confirms invalid explicit timestamps cannot expire a valid lease.
- [x] Strict timestamp validation is included in subsequent all-green runtime/lifecycle CI run `51758928439`.


### Actor-owned job lifecycle foundation (2026-12-25)

- [x] Added `DualCompanionTaskRuntime.lua` as a separate actor-owned job lifecycle boundary. It does not call or swap upstream `BridgeTask`, `BridgeChores`, `Bridge.body`, or their singleton state.
- [x] Task handlers must be explicitly registered with start/update functions; unknown kinds and duplicate registrations are rejected.
- [x] Queue entries bind to slot 2 persistent identity + generation, have bounded queue size and timeout, and reject duplicate target work for the same actor.
- [x] A world-resource lease is acquired before a target-bound job starts, renewed while it runs, and released only with the exact owner/task/token tuple.
- [x] Handler validation, start, update and cancellation are protected against exceptions and invalid return values. Failures stop the job and attempt exact lease cleanup. Cancel by job ID affects only that job; cancel without an ID clears the active job and the remaining queue, while preserving a lease-release-failure status.
- [x] Actor invalidation drops active/queued task references without calling a cancellation callback on a potentially stale Java wrapper. If an active task held a world lease, it retains that exact lease without renewal and lets the coordinator's 30-second TTL expire it; it never unlocks a resource before possible rollback has settled.
- [x] Regression tests cover slot ownership, unknown/duplicate handlers, target contention/retry, duplicate target rejection, start exceptions, invalid callback results, timeout, clock failure, cancellation, exact lease release, stale-generation invalidation, reentrant update rejection, malformed sparse queues, corrupt task-ID counters, stolen-lease preservation and cancel-all semantics.
- [ ] No upstream job family is registered yet. This runtime is a safe execution boundary, not proof that chopping, looting, cleaning, farming, chores, first aid, inventory transfer or other Stay With Me jobs work for Companion 2.
- [x] Secondary tick loop invokes the actor-owned runtime before follow/path movement; a running handler owns that actor's tick and the upstream `BridgeTask` singleton is never called. Existing waypoint queue remains a separate `task.queue` path; the job runtime uses `task.jobQueue`/`task.activeJob`.
- [x] Task-runtime hardening and corrected regression fixture passed all three jobs in run `51758928439`. Earlier failed runs exposed test-fixture assumptions (target validator, timeout target and actor slot identity); those were corrected and rerun.


### Task runtime integration and defensive audit (2026-12-25)

- [x] Secondary update loop calls `TaskRuntime.update(slot, persistentId, generation)` only after exact registry resolution and per-tick deduplication; an active/started task yields the tick before Follow movement to prevent two controllers from steering the same actor.
- [x] Actor invalidation calls `TaskRuntime.onActorInvalidated` before generic task state cleanup. It releases only the active job's exact lease and drops stale payload references without invoking callbacks on an unloaded Java wrapper.
- [x] Runtime rejects sparse/non-array queue structures, non-finite or non-integer task revision/sequence metadata, stale actor generation, missing handler, malformed callback result, callback exception, task timeout, clock failure and reentrant update.
- [x] Lease acquire/renew/release calls are protected; a failed/mismatched renewal stops the job rather than allowing work after ownership loss.
- [x] No upstream task family has been registered. The runtime remains an isolated lifecycle layer; actual task adapters still require per-family source/dependency/side-effect audit.
- [x] Runtime-code CI passed all three jobs in run `51758928439`; the current documentation-only head is being rechecked in run `51759078271`.


### B42.23 task catalogue source audit (2026-12-25)

- [x] Enumerated the complete `client/work/tasks/` directory and core `BridgeTask.lua` registrations on the B42.23 package source.
- [x] Recorded 35 explicit `BridgeTask.kinds` registrations in `TASK_RUNTIME_EXTRACTION_MAP_B42.23.md`, including the shared multi-kind opening, seat, hutch and shower modules.
- [x] Distinguished `BridgeHeal` (separate healing controller), `BridgeChores` (singleton autonomous planner), and `BridgeWorkSelect` (selection/UI) from registered task-kind handlers.
- [x] Verified that `BridgeTaskFeedPlants.lua` contains helper/update functions but no explicit kind registration in the scanned B42.23 work/task source; it is not counted as a standalone kind.
- [ ] Full per-family call-graph and side-effect audit, followed by one actor-safe adapter at a time.


### Duplicate-code and shared-helper audit (2026-12-25)

- [x] Declaration scan at current audit: `DualCompanion.lua` 115 functions, `DualCompanionSocial.lua` 23, `DualCompanionWorldCoordinator.lua` 14, and `DualCompanionTaskRuntime.lua` 24 (176 total); no duplicate function declarations within any of these files.
- [x] Exact repeated helper body: `finiteNumber` in the main controller and Social module is identical (numeric coercion + finite validation). It remains local in each module to avoid introducing a load-order dependency between the independent Lua files.
- [x] Exact repeated helper body: strict `finite` in WorldCoordinator and TaskRuntime is identical (number-only finite validation). It remains local so either module can load and fail closed independently.
- [x] `nowMs` in the main controller and TaskRuntime is intentionally not deduplicated: the main controller has Bridge.tick/zero fallback for movement bookkeeping, while task leases require a trustworthy monotonic timestamp and return unavailable instead of inventing time.
- [x] `combatListSize` and `combatArraySize` remain separate intentionally: one validates Java/JNI list APIs, the other validates dense Lua arrays. Combining them would blur incompatible container contracts.
- [x] No new duplicate of the existing waypoint queue was added: movement continues to use `task.queue`; the actor-owned job lifecycle uses `task.jobQueue` and `task.activeJob`.


- [x] Final cancellation semantics hardened: an unqualified cancel clears active + queued work; a job-ID cancel remains scoped to that exact job. If exact lease release fails, the failure status is not overwritten by an idle status.

## 12. Follow-up hardening — 2026-12-25

- [x] Task Runtime outer exception boundary now attempts to fail the active job, invoke its guarded cancellation hook, and release only its exact actor/task/token lease before returning control to the movement loop.
- [x] If normal exception cleanup itself throws, a second protected cleanup path clears the active job and attempts exact lease release; status records `runtime-error-cleanup-failed` rather than pretending success.
- [x] Added a regression case for an upstream adapter `update` callback throwing while holding a target lease; expected result is failed task, cleared active job, and released exact lease.
- [ ] The new commit's GitHub Actions runs are queued; do not mark the new test green until both branch and PR runs complete.
- [ ] No upstream task handler is registered. The first task-family adapter remains blocked pending complete leaf-helper, animation, inventory, movement, world-mutation, and cancellation dependency audit.
- [ ] No in-game validation has been performed for this follow-up.

## 13. Stable identity and monotonic deadline bounds (2026-12-25)

- [x] Task Runtime now accepts persistent actor IDs only as bounded primitive string/number values; table/userdata addresses cannot become lease owners or pass actor-context identity validation.
- [x] The queued task's timeout is revalidated at execution time instead of trusting mutable context data.
- [x] The runtime rejects invalid enqueue timestamps, future enqueue timestamps, and finite clock values whose timeout addition overflows to infinity.
- [x] Deadline validation occurs before target reservation, so a task with an invalid deadline cannot acquire and strand a world lease.
- [x] Added regression coverage for unstable table-valued actor identity and monotonic deadline overflow.
- [x] Push workflow `51762167168` for commit `5236056d` completed successfully: Lua syntax, Dual Companion runtime/lifecycle tests, B42.23 API fixture, and SmartZOptimizer Java 25 compile all passed.
- [ ] PR-event workflow `51762172169` was still in progress at the last check; do not treat the push run as the final PR check.
- [ ] Task-family adapters, actor-owned inventory/chore planners, in-game testing, and full mod-stack validation remain incomplete.

## 14. Post-change duplicate declaration audit (2026-12-25)

- [x] Re-scanned the four primary addon Lua modules at head `8cd144d0`: Main Controller 115 declarations, Social 23, World Coordinator 14, Task Runtime 24 (176 total). No duplicate declaration within any module.
- [x] No duplicate function declarations were found within any of the four files.
- [x] Task Runtime's current 24 declarations include the stable-ID, payload, lease, callback and reentrancy helpers; no same-name declaration is repeated.
- [x] The primitive-ID normalization in Task Runtime and World Coordinator remains local by design: each module must load independently, and the validators have different contracts (Task Runtime rejects negative numeric actor IDs; coordinator IDs are general resource keys/owner/task tokens).
- [x] The four current declarations were counted directly from the PR-head source; automated CI status is tracked separately for each code commit.
- [ ] No in-game run has been performed; no upstream task kind is enabled.

## 15. Queue-wait timeout hardening (2026-12-25)

- [x] Task timeout now starts at enqueue time and covers both resource-wait time and active execution; a task cannot wait indefinitely behind another owner's lease while occupying a queue slot.
- [x] The active deadline is derived from the validated enqueue timestamp plus bounded timeout, with finite/monotonic checks before any target lease is acquired.
- [x] Active execution treats a missing/non-finite deadline as a timeout failure and runs normal guarded cleanup.
- [x] Added regression coverage for a task blocked by a foreign target lease, expiring while queued, and leaving the foreign owner's lease untouched.
- [ ] Queue-wait timeout changes (`e2fe0e14`, `fc488a45`) are newer than the completed run above; their push/PR workflows are queued or in progress and must pass separately.
- [ ] No task-family adapter is enabled; no in-game test has been performed.


## 16. Task payload isolation and lease-token validation (2026-12-25)

- [x] Enqueue snapshots caller-owned payload tables; later mutation of the original payload cannot change queued job data.
- [x] Payload validator accepts only bounded plain data: finite numbers, booleans, bounded strings, and nested tables with string/finite-number keys.
- [x] Payloads with cycles, metatables, functions/unsupported values, non-finite numbers, excessive nesting, or excessive node count are rejected before queue mutation.
- [x] Target lease release now requires a finite positive integer token; a missing token is no longer treated as successful cleanup.
- [x] A coordinator that reports acquisition success but returns an invalid token cannot start the handler; cleanup status records failure rather than claiming the resource was released.
- [x] Regression tests cover payload snapshot isolation, cyclic/metatable/function/non-finite/deep/wide payload rejection, and invalid lease-token handling.
- [x] Static declaration scan at head `8cd144d0`: DualCompanion.lua 115, DualCompanionSocial.lua 23, DualCompanionWorldCoordinator.lua 14, DualCompanionTaskRuntime.lua 24; no duplicate function declarations within any scanned module.
- [x] Runtime/lifecycle test job passed on code commit e58be2c38dfe8cd70eda2e68c03d937546c9bf92 in Push run 51762796967 and PR run 51762800498.
- [ ] Lua 5.1 syntax and SmartZOptimizer Java 25 compile jobs for those runs were still in progress at checklist update time; do not mark the full CI set green until both complete.
- [ ] No upstream Stay With Me task-kind handler has been registered; no task/chores parity claim is made.
- [ ] No in-game validation has been performed.

## 17. Unified task cancellation and rollback status (2026-12-25)

- [x] Public D.cancelTasks(2) now resolves the exact loaded slot-2 record and passes its persistent ID and generation to the actor-owned TaskRuntime cancellation API.
- [x] The command clears both the legacy waypoint movement queue and the actor-owned job queue; it does not cancel slot 1 or bypass the identity registry.
- [x] If an actor-owned cancellation hook fails, movement tasks are still cleared, the command returns failure, and the reason is surfaced rather than claiming full success.
- [x] TaskRuntime.finish now distinguishes handler rollback failure from lease-release failure; exact lease release is still attempted even when the cancellation hook fails.
- [x] Cancel-all clears queued jobs but preserves the specific active cleanup failure status instead of overwriting it with a generic lease error.
- [x] Regression coverage added for failed rollback with queued work, exact lease release after rollback failure, and public cancellation across both task systems.
- [x] Lifecycle regression step passed in PR run 51763184635; Task Runtime / Lifecycle / B42.23 API fixture job completed successfully.
- [ ] Lua 5.1 changed-file syntax/regression job and SmartZOptimizer Java 25 compile job for commit d44ffe52e3663907d2f09eba87162cad38a4dad4 were still running at checklist update time.
- [ ] No real Stay With Me task-kind handlers are registered; this change improves the safe lifecycle boundary, not upstream jobs/chores parity.
- [ ] No in-game test or full user mod-stack test has been performed.

## 18. Task cancellation callback reentrancy guard (2026-12-25)

- [x] RT.cancel rejects nested cancellation while an actor cancellation callback is active.
- [x] RT.enqueue rejects new jobs and RT.update rejects nested execution while cancel-all is running, preventing callbacks from repopulating or advancing a queue being cleared.
- [x] Cancellation callback execution and queue mutation are protected by a cancellation guard that is cleared after protected execution.
- [x] Unexpected cancellation-runtime exceptions return an explicit failure status rather than leaving the guard permanently set.
- [x] Regression test covers a cancellation handler attempting recursive cancel, enqueue, and update; all nested operations are rejected without mutating actor task state.
- [x] CI exposed a regression in the pre-existing nested-update reason string; the guard was corrected to preserve the established `task update is reentrant` API result while separately rejecting updates during cancellation.
- [x] Corrected cancellation-guard code commit `3fce2b90868198049483ed579bc0c96d90433418` passed Push run `51764982986` and PR run `51764989027`.
- [ ] This is still partial task parity: only adjacent `lightsOn`/`lightsOff`/`openCurtains`/`closeCurtains` leaf actions are registered; no in-game gameplay parity is claimed.

## 19. Cancellation/update reentrancy contract correction (2026-12-25)

- [x] `RT.update` rejects execution while `jobCancelling` is active.
- [x] Existing nested-update callers retain the exact established reason `task update is reentrant`; cancellation-time update rejection uses a separate reason.
- [x] CI failure from the first guard iteration was traced to a regression assertion on the existing public reason string, not to a Lua parse error or handler lifecycle failure.
- [x] Corrected code committed as 3fce2b90868198049483ed579bc0c96d90433418.
- [x] Corrected commit Push and PR workflow results passed: `51764982986` and `51764989027`.

## 20. Update-callback queue mutation guard and upstream opening-task boundary (2026-12-25)

- [x] `RT.enqueue` now rejects enqueue attempts while the same actor's `RT.update` callback is executing; this prevents an update handler from mutating the queue that the runtime is advancing.
- [x] The rejection is distinct from cancellation-time rejection (`task update is active` vs `task cancellation is active`) and preserves the existing nested-update contract (`task update is reentrant`).
- [x] Regression coverage makes an active update callback attempt both nested update and enqueue; both are rejected and the actor is left with no phantom active or queued job after completion.
- [x] Push CI for `834342d1a1e5b0f208e01b77f6946b927a2ac5a9` passed run `51765955129`; Push and PR CI for `2ecaeb22d654377c253c28164f794b842e474cfd` passed runs `51765960282` and `51765966743`. The documentation-only follow-up also passed Push and PR CI in `51765989779` and `51765995085`.
- [x] Re-audited B42.23 `BridgeTask.lua` and `tasks/BridgeTaskOpenings.lua`: `U.openingUpdate` mutates shared `BridgeTask.queue/current/phase`, `BridgeRoute.state.spot`, and `BridgeMove.forcedWalk`; `BridgeTask.openingLeave` clears shared opening state and may call `BridgeCar.finishTask`. The eight opening task kinds remain blocked from Companion 2 until their route/action/animation/callback state is actor-owned.
- [ ] No upstream task-kind handlers are registered; the generic task runtime is still not jobs/chores parity.
- [ ] No in-game validation or full user mod-stack test has been performed.

## 21. Observable revision on resource-wait requeue (2026-12-25)

- [x] TaskRuntime now increments `jobRevision` when a job is requeued because the world coordinator is unavailable or its target lease is held by another owner.
- [x] This makes the snapshot revision reflect a queue/status transition instead of silently changing `jobStatus` while retaining the previous revision.
- [x] Regression test captures the revision before a foreign-lease wait and asserts it advances while the job remains queued and the foreign lease remains untouched.
- [x] Push CI for `2abc66978446eba1c24c8123f69ff039c4180197` passed run `51766129988`; Push and PR CI for `62e36ec39b23f624170886fbc8f1cab951b5ea81` passed runs `51766135660` and `51766138235`.
- [ ] No task-family adapter or real in-game task execution has been enabled.

## 22. Observable revision on completed-to-idle transition (2026-12-25)

- [x] When the last active job completes and the next update settles the actor task status from `completed` to `idle`, TaskRuntime now increments `jobRevision`.
- [x] Regression coverage asserts the completed-to-idle transition changes the observable revision while leaving no active job.
- [x] Push CI for `73a63640386227e09d67a382c6aca8b8a7c62c33` passed run `51766243981`; Push and PR CI for `19fde7421f79f70081f870c4b2d315b96337d966` passed runs `51766250980` and `51766248415`.
- [ ] No upstream task-kind handler is registered; no in-game task execution has been validated.

## 23. Strict action-lease clock and monotonic token sequence (2026-12-25)

- [x] Added a strict action-lease clock resolver: use the engine monotonic timestamp, then a validated `Bridge.tick` fallback; return unavailable rather than inventing time zero.
- [x] `beginAction` refuses to create a timed action when neither clock is valid and checks deadline overflow before publishing the action.
- [x] `validateAction` does not expire, clear, or validate an existing lock when time is unreadable; the active lock remains intact until the clock recovers or its actor is invalidated.
- [x] `renewAction` uses the same strict clock and deadline overflow guard.
- [x] Action expiration metadata must be a finite numeric timestamp; numeric-string expiry values are not accepted as lock authority. The engine clock and `Bridge.tick` fallback must also be actual finite Lua numbers; numeric strings are rejected.
- [x] Action token counter must be a finite, non-negative, safe integer below the precision boundary; corrupt and exhausted counters fail closed instead of coercing/resetting and risking token reuse.
- [x] Lifecycle regressions cover both clocks unavailable, preservation of an existing action lock, successful close after clock recovery, infinite token counter, and exhausted token sequence.
- [x] Registry resolution detects malformed non-table actor `identity` values and missing/corrupt `control` tables before dereferencing them, invalidates the old generation, releases only that actor's owned resources, drops the corrupt weak context, and rebuilds a fresh context on the next exact-identity resolution. A nil `identity` is intentionally valid during first context bootstrap and is populated by the registry before publication. Lifecycle regressions cover both missing control state and a non-table identity value, then verify a fresh generation and rebuilt context.
- [x] The initial run `51770365118` exposed a test expectation mismatch at the exhausted-counter boundary; code now treats the exact threshold as exhausted (not corrupt) in `8cd144d0`. This was a regression-test contract issue, not a Lua syntax error.
- [x] Corrected action-context implementation and regression suite passed all three CI jobs on integrated head `e7f2a666` in run `51771109228`; later cancel-all and snapshot diagnostics changes are tracked in sections 24–25 and await current run `51771285436`.
- [ ] In-game traversal/action timing still requires B42.23 copied-save validation.
- [x] CI exposed that a fresh context intentionally starts with `identity=nil`; the registry now creates that table after rejecting malformed non-table values (`ed5bde5e`), preserving first-load bootstrap while still invalidating corrupt contexts.
- [x] The next lifecycle run exposed that invalidation cleanup itself dereferenced malformed `identity`/`control` fields; cleanup now type-checks both and falls back to the registry's prior persistent ID before releasing combat ownership (`31215ee1`). The existing malformed-identity regression covers this cleanup path.
- [x] Action-context invalidation and bootstrap commits `27864caf`/`2884f55b`/`85220cee`/`58edab7d`/`ed5bde5e`/`af28bf4a` passed all three CI jobs on integrated head `e7f2a666` in run `51771109228`.

## 24. Cancel-all idle settlement revision (2026-12-25)

- [x] `RT.cancel(..., nil, ...)` now increments `jobRevision` when it changes a non-idle, empty task state to `idle`; the snapshot can no longer silently change status at the same revision.
- [x] Regression seeds a stale non-idle status with no queued/active job, calls cancel-all, and asserts both `idle` and a strictly newer revision.
- [x] Integrated cancel-all revision code/test commits `7320d00a1340cbf9666abe441d07710572882777` and `b7af215b82b339a459826949ce5d9973547416d5` passed all three Push CI jobs in run `51771436163`.
- [x] PR/merge workflow for the integrated cancel-all change passed all three jobs in run `51771624124`.

## 25. Actor-owned job diagnostics in controller snapshot (2026-12-25)

- [x] `getControllerState(2)` now exposes a nested `task.jobs` diagnostic record with job status, queued count, active ID/kind and job revision.
- [x] Existing waypoint fields (`task.queueCount`, `task.active`, `task.status`, `task.revision`) remain unchanged; job queue diagnostics are separate and read-only.
- [x] Lifecycle regression asserts the initial job snapshot is idle/empty/revision 0 and remains distinct from the movement waypoint queue.
- [x] `getControllerState` now wraps snapshot construction in `pcall` and returns a contained diagnostic error if a corrupted actor subtable makes the defensive copy unreadable; regression corrupts/restores the task subtable and confirms the API never throws.
- [x] Push CI for job snapshot commits `c52b3aed`/`caab6f75` and diagnostic containment commits `2adc66ab`/`fb6f224c` passed all three jobs on integrated head `35cfa6ed` in run `51771504277`.
- [x] PR/merge workflow passed all three jobs, including the lifecycle snapshot corruption regression, in run `51771624124`.

## 26. Cross-module helper overlap audit (2026-12-25)

- [x] Cross-file local-name scan found only three repeated helper names: `finiteNumber` in Controller/Social, `finite` in WorldCoordinator/TaskRuntime, and `nowMs` in Controller/TaskRuntime.
- [x] `finiteNumber` and `finite` have the same small pure validation bodies in their respective module pairs. They remain local copies intentionally so each subsystem can load/fail closed without depending on another Lua file's load order or a mutable shared utility table.
- [x] The two `nowMs` functions are intentionally not equivalent: Controller has a guarded `Bridge.tick` fallback for movement/diagnostic scheduling, while TaskRuntime requires `getTimestampMs` and rejects missing time before enqueue/update. Action locks have their own stricter `actionNowMs` contract and reject non-numeric clock values.
- [x] No duplicate global function declarations and no duplicate declarations within any module were found. Current counts: Controller 115, Social 23, WorldCoordinator 14, TaskRuntime 24 (176 total).
- [ ] Keep local helper duplication under review if a deterministic shared module-load contract is later introduced; do not centralize by adding a load-order dependency now.
- [x] The audit/checklist revision itself was included in the PR/merge workflow that passed all three jobs in run `51771624124`.

## 27. Documentation version/status reconciliation (2026-12-25)

- [x] Updated `TEST_PLAN.md` current implementation summary from v0.5.5 to v0.5.6 and included the job-lifecycle boundary while retaining explicit no-handler/no-parity limits.
- [x] Updated `ARCHITECTURE_CONTRACT_B42.23.md` current baseline from v0.5.1 to v0.5.6 and described the newer lifecycle/traversal/combat/job foundations without claiming feature parity.
- [x] Updated `FULL_DUAL_COMPANION_SPEC.md` current branch status to v0.5.6 while preserving its full-release design contract.
- [x] Updated `PARITY_AUDIT_B42.23.md` audit basis from v0.5.1 to v0.5.6; historical version subsections remain unchanged.
- [x] Updated the full-release specification's final warning so it no longer describes the current branch as v0.5.1; it now correctly names the v0.5.6 movement/job-lifecycle foundations and their no-handler boundary.
- [ ] Documentation-only commits `f95efded`/`277c3688`/`e0fd1fd9`/`439c5f86`/`07ead2cb` and checklist commits `bcfb554d`/`7fc0a0ac` require latest Push/PR workflow completion in runs `51772085579`/`51772092290`.


## 28. Lease rollback observability and monotonic deadline precision (2026-12-25)

- [x] Fixed a Task Runtime validation-rejection path that previously ignored the result of exact world-lease release. A rejected task now reports `lease-release-failed` when rollback cannot release the reservation, instead of masking a stranded lease as an ordinary `validation-failed` result.
- [x] Added a regression test that forces the coordinator release operation to fail after validation rejects, verifies the lease remains visible and the runtime reports the rollback failure, then explicitly cleans up the fixture with the original release function.
- [x] Hardened WorldCoordinator acquisition against finite-but-unrepresentable monotonic deadlines. If `at + durationMs` does not produce a finite timestamp strictly later than `at`, acquisition now fails before publishing a lease.
- [x] Added a regression at a very large finite clock value (`1e308`) where adding a 5-second lease rounds to the same floating-point value; the coordinator must reject without publishing a reservation.
- [x] The new Task Runtime lifecycle/API regression job passed on commits `330b4dd7`, `c6319c6b`, and `16b64ad3` in Push runs `51780171637`, `51780176420`, and `51780179033` respectively.
- [ ] Full Lua changed-file and Java jobs for those runs, plus all jobs for the latest coordinator regression commit `e1e8ca89` (Push run `51780267437`), must finish successfully before treating the full CI gate as green.
- [ ] PR-event validation for the latest head is still pending. Earlier PR run `51772244293` failed only at the unrelated Workshop installer fixture download with CDN HTTP 503; all Lua regression steps, including Dual Companion lifecycle, had passed, and the dedicated B42.23 runtime job passed.
- [x] Repeated the function-declaration duplicate scan after the runtime/coordinator edits: Controller 110, Social 23, World Coordinator 14, Task Runtime 23 (170 named function declarations under the same scan rule); zero duplicate declarations within any module.
- [x] Cross-module repeated local helper names remain exactly `finiteNumber` (Controller/Social), `finite` (World Coordinator/Task Runtime), and `nowMs` (Controller/Task Runtime). These remain intentionally local because their fallback/strict-clock contracts differ or the modules must not acquire load-order dependencies.
- [ ] This is lifecycle/resource safety hardening only. No upstream Stay With Me task handler is registered, and no in-game or full user-mod-stack validation has been performed.


## 29. Strict World Coordinator input contracts (2026-12-25)

- [x] World-resource owner/task/target identity normalization now rejects negative numeric IDs as well as NaN and infinities; this matches Task Runtime's stable actor identity contract and prevents invalid numeric owners from being normalized into strings.
- [x] Lease duration no longer coerces arbitrary values through `tonumber`. The coordinator accepts only finite integer millisecond values within its existing 1,000–300,000 ms bounds (or the documented default when omitted).
- [x] Added regressions for negative numeric owner ID, numeric-string duration, and fractional duration; existing valid integer duration calls remain unchanged.
- [x] Integrated push workflow run `51792836748` passed the Lua 5.1 syntax/regression suite, Dual Companion B42.23 runtime/lifecycle/API fixture, and Java 25 compile on code head `5e5a8df5`; this includes the strict coordinator changes from this section.
- [ ] In-game validation remains outstanding; this hardening does not add any upstream task handlers or change primary Companion behavior.


## 30. Completion must include successful resource release (2026-12-25)

- [x] Found a second lease-result propagation gap in Task Runtime: both immediate `start() -> completed` and deferred `update() -> completed` paths previously returned success even if `finish()` could not release the exact world-object lease.
- [x] Both completion paths now propagate cleanup failure as a failed update result while preserving the explicit `lease-release-failed` task status and clearing the completed active-job reference.
- [x] Added separate regression handlers for immediate and deferred completion. Each test forces exact lease release to fail, verifies the runtime does not report success, checks the stranded lease remains observable, then restores the real release function and cleans up the exact owner/task/token fixture.
- [x] The first CI attempt exposed a regression-fixture mismatch: Task Runtime tests use a deliberately small fake coordinator with `owner`/`task` fields, not the production coordinator's `ownerId`/`taskId` schema. Corrected both new cleanup assertions to match the fixture contract in `ecbf6fb0`; production coordinator tests separately assert its normalized `ownerId`/`taskId` record shape.
- [x] Integrated push workflow run `51792836748` passed the Lua 5.1 suite, including Task Runtime completion cleanup regressions and World Coordinator strict-input regressions, plus B42.23 runtime/API and Java 25 jobs.
- [ ] No upstream task kind beyond adjacent `lightsOn`/`lightsOff`/`openCurtains`/`closeCurtains` is registered by this safety patch; in-game and full-mod-stack tests remain release gates.


## 31. Strict world target coordinate identity (2026-12-25)

- [x] `WorldCoordinator.makeTargetKey` now accepts only finite numeric coordinates supplied by engine square APIs; numeric strings and booleans are rejected instead of being coerced into a different target identity.
- [x] Coordinates outside the IEEE-754 exact-integer range are rejected before key construction, preventing two distinct world locations from collapsing to the same rounded numeric key.
- [x] Regression tests cover numeric-string values in each coordinate position, boolean coordinates, and values beyond the exact integer boundary; valid integer square keys and existing fractional/NaN rejection remain covered.
- [x] PR-event workflow run `51783984051` passed all three jobs on integrated head `e6948277`: changed-file Lua 5.1 syntax/regressions, Dual Companion B42.23 runtime/lifecycle/API fixture checks, and SmartZOptimizer Java 25 compile.
- [x] The earlier Push run `51783979916` had a transient Workshop CDN HTTP 503, but the later integrated Push run `51792836748` passed all three jobs, including the exact Workshop fixture validation; no outstanding CDN retry remains for this change.
- [ ] This change hardens resource identity only; it does not register upstream task handlers or establish in-game task parity.


## 32. Secondary movement path abort and recovery (2026-12-25)

- [x] Found and fixed a path ownership gap: `pathToLocationF` or `PathFindBehavior2:update` can throw after partially changing engine state, while the old code only cleared the Lua `active` flag and could leave an unowned engine path running.
- [x] Forced path cleanup now cancels/resets only while the actor is neutral or in a path-locomotion state. If a foreign timed action owns the body, cleanup is deferred and never replaces that action.
- [x] Failed `cancel/reset/setPath2/locomotion-flag` cleanup retains `abortPending` and retries on a later safe update; it is not reported as cleaned merely because the cleanup call was attempted.
- [x] Deferred cleanup preserves the original retry deadline even when cleanup itself fails, preventing immediate retry loops and avoiding loss of the backoff.
- [x] Wait/Stay mode and actor invalidation now account for pending path aborts; the diagnostic snapshot exposes path-active, abort-pending, retry deadline and goal coordinates without exposing mutable context.
- [x] Regression tests cover a path request API failure, a partially mutating `pathToLocationF` failure, cleanup failure followed by successful retry, path update failure during a foreign action, Wait-mode cleanup, and preservation of the exact retry deadline.
- [x] Push workflow run `51792836748` passed the Dual Companion B42.23 runtime/lifecycle/API job on head `5e5a8df5`.
- [x] Integrated push workflow run `51792836748` passed changed-file Lua 5.1 syntax and all regression suites, the Dual Companion B42.23 runtime/API fixture, and SmartZOptimizer Java 25 compile on code head `5e5a8df5`. The subsequent checklist-only commit does not change Lua or Java sources.
- [ ] In-game validation remains outstanding; this is movement-path failure containment, not full Follow/traversal parity.


## 33. Independent path cleanup step containment (2026-12-25)

- [x] Forced path cleanup now attempts each engine cleanup operation independently: retrieve PathFindBehavior2, cancel, reset, detach with setPath2(nil), clear bPathfind, and clear bMoving. A failure in one operation no longer prevents later cleanup operations from being attempted.
- [x] Cleanup is considered successful only when every required operation completes; any failure retains abortPending and the existing deferred-retry behavior.
- [x] Lifecycle regression fixture now counts engine path detachment and asserts that reset, detach, and both locomotion-flag clears still run when cancel() throws.
- [x] Integrated Push run `51800864529` passed all three jobs on source/test head `8d94e953` (Lua 5.1 syntax/regressions, Dual Companion B42.23 runtime/lifecycle/API, SmartZOptimizer Java 25 compile).
- [x] Matching PR-event run `51800869195` passed all three jobs on the same source/test head `8d94e953`.
- [ ] Copied-save and full mod-stack runtime validation remain outstanding.
- [ ] Live B42.23 copied-save validation and full mod-stack validation remain outstanding.

## 34. Path cleanup failure matrix (2026-12-25)

- [x] Added isolated regression scenarios for `getPathFindBehavior2()` failing during cleanup, `PathFindBehavior2:reset()` failing, `setPath2(nil)` failing, and individual locomotion-flag writes failing.
- [x] Each scenario asserts the abort remains pending after partial cleanup, retries on a later safe update, preserves the original retry deadline, and does not issue a new path request during cleanup retry.
- [x] Added cross-step assertions proving a failure in one cleanup operation does not prevent later independent operations.
- [x] Corrected fixture isolation after CI exposed an inherited Wait mode and unexpired prior retry deadline; each matrix case now starts in Follow after the previous backoff expires.
- [x] Integrated Push run `51800864529` passed the complete cleanup failure matrix and all three CI jobs on `8d94e953`.
- [x] Matching PR-event run `51800869195` passed the cleanup failure matrix and all three CI jobs on `8d94e953`.
- [ ] Live B42.23 copied-save and full mod-stack validation remain outstanding.
- [ ] Live B42.23 copied-save and full mod-stack runtime validation remain outstanding.

## 35. Post-change duplicate declaration audit (2026-12-25)

- [x] Recounted function declarations in the four core Lua modules: `DualCompanion.lua` 130, `DualCompanionSocial.lua` 23, `DualCompanionWorldCoordinator.lua` 14, and `DualCompanionTaskRuntime.lua` 27 (194 total by declaration scan).
- [x] No duplicate function declarations were found within any of the four files.
- [x] Cross-module utility-name overlaps remain limited to `finiteNumber`, `finite`, and `nowMs`; their validation/fallback contracts differ, so they remain module-local rather than being merged into a new dependency.
- [x] Shared interface method names `snapshot`, `update`, and `cancel` are intentional controller contracts, not duplicate helper implementations.
- [x] Historical PR CI on head `324f2a60` passed all three jobs, including checklist history and Lua/Java source checks; this is not the current head.


## 36. Task handler callback data isolation (2026-12-25)

- [x] Found that Task Runtime passed its live internal job record directly to handler callbacks. A future adapter could accidentally overwrite target identity, payload, deadline, or lease-related metadata and make cleanup operate on the wrong resource.
- [x] Added a detached job view for validate, start, update, and cancel. Callback writes to job identity, target key, deadline, and payload cannot mutate the runtime-owned record.
- [x] Added a bounded plain-data state field for intentional per-job adapter progress. Only start and update copy validated state back; validation and cancellation receive detached views without committing state.
- [x] Payload and handler state use the existing depth/node/string/key limits and reject unsupported values, cycles, metatables, and non-finite numbers.
- [x] Regression test deliberately mutates the callback's target key, payload, deadline and fake lease-token field, then verifies the runtime still releases the exact original target lease and preserves state across updates.
- [x] First test attempt exposed fixture contamination: the preceding clock-overflow test left the fake monotonic clock near the maximum finite value. Reset the test clock before the detached-view scenario; this was a test isolation correction, not a runtime workaround.
- [x] Integrated Push run 51802454694 passed all three jobs on code/test head aed2f3c5: changed-file Lua 5.1 syntax/regressions, Dual Companion B42.23 runtime/lifecycle/API checks, and SmartZOptimizer Java 25 compile.
- [x] Matching PR-event run 51802462550 passed all three jobs on the same code/test head aed2f3c5.
- [ ] This is a callback-boundary hardening change only. It does not register any of the 35 upstream task kinds or establish job/chores gameplay parity.
- [ ] Copied-save in-game and full mod-stack validation remain release gates.

- [x] Extended the detached callback boundary to provide a copied actor identity and a task-status/revision summary instead of the live registry identity and Task Runtime table. Non-task controller references remain available for future explicit adapters.
- [x] Regression coverage now attempts to overwrite the callback's actor persistent ID, active job, queue and revision; the live registry-bound identity and active runtime job remain unchanged.
- [x] Integrated Push run 51803018455 passed all three jobs on code/test head 6a3aa8ba: changed-file Lua 5.1 syntax/regressions, Dual Companion B42.23 runtime/lifecycle/API checks, and SmartZOptimizer Java 25 compile.
- [x] Matching PR-event run `51803024205` completed successfully after retry; Lua 5.1 syntax, Dual Companion B42.23 runtime/lifecycle/API checks, and SmartZOptimizer Java 25 compile all passed.



## 37. Actor-owned Movement / Route Controller (2026-12-25)

- [x] Added `D.MovementController` as a focused state machine inside the existing `DualCompanion.lua` load unit. This avoids a new Lua file/load-order dependency while separating route ownership and state transitions from the raw engine calls.
- [x] Bound every secondary route to slot 2, the exact persistent actor ID, and the actor generation token.
- [x] Added fail-closed generation handoff: a route cannot be rebound while active or abort-pending; a new generation may bind only after the old route is confirmed quiescent (`idle`, `arrived`, or successfully cleaned `retry` state).
- [x] Identity invalidation during a foreign action now marks route cleanup pending instead of cancelling an attack, traversal, recovery, vehicle, or unknown action.
- [x] Deferred cleanup is retried after the actor returns to a neutral locomotion state; retry backoff is preserved exactly across successful and failed cleanup attempts.
- [x] Centralized route transitions through `bind`, `owns`, `setGoal`, `shouldRepath`, `requested`, `retry`, `deferAbort`, `cleaned`, and `completed`.
- [x] Follow and queued movement now share one repath decision function; removed the duplicated goal-distance/time decision blocks.
- [x] Both engine path request and path update calls are gated by a valid bound route and the absence of pending abort cleanup.
- [x] Added strict numeric contracts for coordinates, monotonic timestamps, retry delays, actor generation, and route identity; numeric strings are rejected rather than coerced.
- [x] Added route revision tracking and diagnostic snapshot fields for route status, revision, owner slot, and owner generation.
- [x] Added precision guards for retry and arrival deadlines that cannot advance an IEEE-754 timestamp; such routes are blocked from automatic hot-loop retries.
- [x] Regression coverage now includes invalid slot/generation, numeric-string inputs, invalid goals, route retry/completion transitions, deadline precision boundaries, stale-generation rejection, cleanup-before-rebind, and deferred cleanup during a foreign action.
- [x] Updated addon version to `0.5.7` and aligned the lifecycle fixture.
- [x] Push run `51806638113` and matching PR-event run `51806643350` passed all three jobs on head `324f2a60`: Lua 5.1 syntax/regression checks, Dual Companion B42.23 runtime/lifecycle/API checks, and SmartZOptimizer Java 25 compile.
- [ ] Live in-game B42.23 pathing, obstacle traversal, and two-companion collision/formation tests remain outstanding.
- [ ] Full copied-save and complete ZombieBuddy + Viewpoint + Project A-Life mod-stack runtime validation remain release gates.
- [~] Automated lifecycle and API fixtures cover the new route controller, but they do not replace a live Project Zomboid engine session.


## 38. Task Runtime two-phase rollback and lease settlement (2026-12-25)

- [x] Found a lifecycle safety defect: the previous `finish()` cleared `activeJob` and attempted lease release even when a handler's cancellation/rollback callback failed.
- [x] Changed cleanup into two phases: handler rollback must settle first; exact owner/task/token lease release must then succeed before the active job is cleared.
- [x] A failed or throwing cancel callback leaves the job in `cleanup-pending`, retains its exact world lease, and blocks normal handler updates.
- [x] Cleanup retry runs before timeout checks, lease renewal, or handler update, so a pending rollback cannot accidentally resume ordinary work.
- [x] If rollback succeeds but lease release fails, the runtime records that rollback is settled and retries only lease release; it does not repeat a successful cancel callback.
- [x] Unexpected cleanup exceptions no longer force-clear the active job or prematurely release its resource lease; the bounded coordinator lease TTL remains the final recovery boundary.
- [x] Cancel-all still clears queued jobs while retaining an active job whose rollback has not succeeded.
- [x] Added a bounded 1-second retry backoff after failed rollback or lease release so a failing adapter cannot be hammered every actor tick.
- [x] Exact lease ownership mismatch is treated as lease loss only after handler rollback settles; the runtime never releases or modifies a replacement owner's lease.
- [x] Regression fixtures cover explicit false and thrown cancel callbacks, backoff timing, lease-loss replacement ownership, and lease-release recovery without repeating successful rollback.
- [x] Made `cancel` a mandatory registration callback; a handler without an explicit rollback implementation is rejected before it can enter the queue.
- [x] Added a regression assertion for missing-cancel handler registration and aligned all test handlers with the required rollback contract.
- [x] Bumped Task Runtime API version to `3` and addon/mod metadata to `0.5.9`.
- [x] Reconciled the README version/status and documented the new two-phase cleanup, mandatory rollback callback, retry backoff, and no-job-parity limitation.
- [x] Added regression cases for cancel failure then success, release API failure then recovery, completion cleanup failure from both start and update callbacks, and cleanup-only retry ticks.
- [x] Updated the Task Runtime extraction map with the two-phase settlement sequence and explicit adapter requirement that cancel callbacks be idempotent and never release runtime-owned leases.
- [x] Historical intermediate releases `0.5.8` / Task Runtime API v2, `0.5.9` / API v3, and `0.6.0` / API v4 are superseded by `0.6.1` / API v5; the current version is recorded in section 40.
- [x] Latest documented head `62a3566f` passed Push run `51808698343` and PR-event run `51808704209`, each with all three jobs successful (Lua 5.1 syntax/regressions, Dual Companion B42.23 runtime/lifecycle/API, and SmartZOptimizer Java 25 compile).
- [ ] Validate the cleanup behavior in a live B42.23 session and a copied save with ZombieBuddy + Viewpoint + Project A-Life enabled.
- [~] Automated regression fixtures now exercise rollback and lease-release recovery, but a live engine session and full mod-stack validation are still required before calling the runtime production-ready.


## 39. First actor-safe work-task leaf adapters — lightsOn / lightsOff (2026-12-25)

- [x] Audited the upstream source for `BridgeTask.kinds.lightsOn` and `lightsOff`; confirmed both route through the shared singleton `U.openingUpdate` and did not reuse that planner.
- [x] Added one shared light-switch adapter factory and registered only the two exact upstream kind names in Task Runtime API v4.
- [x] Added public `DualCompanion.queueLightTask(2, x, y, z, desiredOn)`; strict slot-2, integer-coordinate, and boolean contracts reject invalid inputs.
- [x] Resolved only exact-square `IsoLightSwitch` objects and bounded each Java object-list scan to 128 entries; unreadable APIs, stale objects, malformed lists, or unknown activation/power state fail closed.
- [x] Added live/awake/vehicle-free/idle actor-state, same-floor, and adjacent-distance validation; the adapter yields to foreign actions and does not teleport, request an unverified path, or mutate a distant switch.
- [x] Uses the runtime-owned exact WorldCoordinator lease before any handler side effect; foreign lease ownership prevents mutation and leaves the job queued.
- [x] Already-correct switches complete idempotently without a second toggle.
- [x] Captures the original state in detached per-job handler state before toggling; verifies the live engine state after the call.
- [x] If a switch partially mutates but post-state inspection fails, cancellation restores the original state only if the current state still equals the job's intended state; third-party changes are never overwritten.
- [x] Cleanup remains pending if the switch becomes stale/unreadable or rollback cannot be verified; runtime retains the active job/lease rather than claiming success.
- [x] Regression tests cover on/off, no-op, slot/input validation, foreign lease contention, partial mutation and rollback, no-power rejection, and out-of-range rejection.
- [x] Updated README and task extraction map with exact scope limits; no full opening planner, walking, target scan, doors/windows/curtains, sound/speech, or bulk-task parity is claimed.
- [x] Bumped addon/mod metadata to `0.6.0`, Task Runtime API to `4`, and lifecycle version fixture (historical; superseded by section 40).
- [~] The two light handlers are adjacent-only leaf actions; upstream target discovery, route planning, stand selection, and full multi-target behavior remain unimplemented.
- [~] Only 8 of 35 upstream registered task kinds are enabled; the other 27 require separate dependency audits and actor-safe adapters.
- [x] v0.6.0 source/documentation CI gate was superseded by the stricter v0.6.1/API v5 CI gate recorded in section 40.
- [ ] Validate both light tasks and cleanup behavior in a live B42.23 copied save, then repeat with ZombieBuddy + Viewpoint + Project A-Life enabled.


## 40. Shared actor-safe world-toggle runtime and curtain adapters — v0.6.1 (2026-12-25)

- [x] Refactored the light-specific duplicated handler logic into one `makeWorldToggleHandler` transaction factory shared by lights and curtains; on/off and open/close variants no longer maintain separate rollback implementations.
- [x] Extracted common exact-square object-list enumeration with per-list size caps, protected getters, strict finite coordinate validation, and common live-object inspection.
- [x] Multiple distinct light or curtain candidates on one target square now fail closed as ambiguous instead of selecting the first Java-list entry.
- [x] A throwing/unreadable object-list getter now fails closed instead of being silently skipped.
- [x] Added `curtainResolve` for exact `IsoCurtain` lookup and parent `IsoWindow`/`IsoDoor` `HasCurtains()` lookup; malformed or ambiguous attached curtain references are rejected.
- [x] Registered upstream `openCurtains` and `closeCurtains` through the shared world-toggle factory; the primary `BridgeTask.U.openingUpdate` planner is not called.
- [x] Added `DualCompanion.queueCurtainTask(2, x, y, z, desiredOpen)` with the same strict slot, coordinate, boolean, identity, generation, and target-lease contracts as the light API.
- [x] Curtain toggles call the body-explicit `BridgeMove.toggleCurtain(body, curtain)` leaf function only; the function was source-inspected for absence of `Bridge.body` substitution and shared primary task/route writes.
- [x] Shared actor readiness guard requires exact `idle`, alive, awake, vehicle-free, same-floor, adjacent actor state for light/curtain mutations and rollback.
- [x] Added tests for curtain direct-object lookup, parent-window lookup, open/close postcondition, already-correct no-op, ambiguous curtain candidates, partial-mutation rollback, and lease settlement.
- [x] Added tests for light multiple-candidate ambiguity, unreadable object-list failure, and foreign-action/vehicle/sleep/death rejection.
- [x] Consolidated common world-toggle state, exact original-state snapshot, post-state verification, and rollback in one factory; the two action families cannot drift into separate cancellation semantics.
- [x] Updated README, task extraction map, and mod description; clarified that only four of 35 upstream task kinds are enabled and 31 remain disabled.
- [x] Bumped Task Runtime API to `5`, addon/mod metadata to `0.6.1`, and lifecycle version fixture.
- [~] Four task kinds are adjacent-only leaf actions; full upstream room scan, pathing, stand selection, batching, sound/speech, and opening planner parity remain incomplete.
- [~] Curtain toggle depends on the audited body-explicit upstream leaf function; live engine behavior and multi-mod interaction are not yet validated in-game.
- [x] Push run `51812213283` and PR-event run `51812217926` both passed all 3 jobs on source/test head `fd4872815f0c6cd4e19197b128574dfd8692eb67` (Lua 5.1 syntax/regression, B42.23 runtime/lifecycle/API, SmartZOptimizer Java 25).
- [ ] Validate light and curtain actions in a live B42.23 copied save, then repeat with ZombieBuddy + Viewpoint + Project A-Life enabled.


## 41. Task lease safety during actor invalidation (2026-12-25)

- [x] Found a cleanup race in `RT.onActorInvalidated`: it released the active job lease without invoking rollback, which could expose a target while a partially applied handler side effect remained.
- [x] Kept the stale-wrapper rule: never invoke `handler.cancel` on a Java body that may already be unloaded.
- [x] Changed invalidation to record only plain target/owner/task/token metadata, drop active/queued actor references, and stop renewing the active job lease without releasing it.
- [x] The coordinator's existing 30-second lease TTL is now the recovery boundary; the next `WorldCoordinator.acquire` prunes the expired reservation before granting a new owner.
- [x] Added regression assertions that invalidation retains the exact lease, records the metadata/status, and never invokes the handler cancellation callback on a stale actor.
- [x] Updated README and extraction map to explain the bounded reservation tradeoff.
- [~] The 30-second orphan-lease expiry/reacquisition behavior is covered by the real coordinator's existing TTL/prune contract; the task-runtime fake coordinator test explicitly verifies retention and manually clears its fixture because it does not implement expiry.
- [x] Push run `51812213283` and PR-event run `51812217926` both passed all 3 jobs on source/test head `fd4872815f0c6cd4e19197b128574dfd8692eb67`, including actor-invalidation lease-retention/TTL regression tests.
- [ ] Validate actor unload/reload during a partially applied world task in a live B42.23 copied save and the full ZombieBuddy + Viewpoint + Project A-Life stack.


## 42. Actor-owned simple door/window leaf adapters — v0.6.2 (2026-12-25)

- [x] Audited the B42.23 upstream `BridgeMove.toggleDoor` implementation and rejected it for Companion 2 because its actor/sound path can resolve `BridgeData.owner()`, i.e. the primary player.
- [x] Added exact-square bounded object resolution for simple `IsoDoor` and `IsoWindow` targets, reusing the existing capped list reader, ambiguity rejection, stale-object checks, strict coordinates, and shared transaction factory.
- [x] Registered `openDoors` and `closeDoors` for ordinary single `IsoDoor` only; locked, barricaded, obstructed, destroyed, double, garage, and unreadable targets fail closed.
- [x] Door mutation calls `ToggleDoor(secondaryBody)` directly and verifies the actual open state; no `BridgeMove.toggleDoor`, `BridgeData.owner()`, `BridgeTask`, or primary body substitution is used.
- [x] Registered `openWindows` and `closeWindows` for exact `IsoWindow` targets; smashed, destroyed, barricaded, locked/perma-locked opening, and unreadable targets fail closed.
- [x] Window mutation calls `ToggleWindow(secondaryBody)` directly and verifies the actual open state.
- [x] Reused `makeWorldToggleHandler` for all eight leaf actions; no separate door/window rollback state machine was introduced.
- [x] Passed the exact body through validation, start, postcondition, update, cancellation, and rollback resolution.
- [x] Added regression tests for slot/coordinate/boolean validation, exact secondary-body identity, open/close, locked and special-door rejection, locked/perma-locked/barricaded/smashed window rejection, ambiguous targets, partial mutation rollback, and exact lease settlement.
- [x] Bumped Task Runtime API to `6`, addon source version to `0.6.2`, mod metadata to `0.6.2`, and lifecycle version assertion.
- [x] Updated README and extraction map to distinguish eight narrow leaf kinds from full upstream opening planner parity.
- [~] The door/window actions are adjacent-only; they do not scan rooms, path to targets, choose stand squares, animate the upstream opening chore, handle double/garage doors, or implement door memory/close-after-walk-away.
- [x] Push run `51814410678` and PR-event run `51814417014` both passed all 3 jobs on head `61f6e9aaa6325ca2618d0fbdef55aa644791783f` (Lua 5.1 syntax/regression, B42.23 runtime/lifecycle/API, SmartZOptimizer Java 25).
- [ ] Validate single-door and window interactions, locks, rollback, actor identity, and save/chunk reload in a live B42.23 copied save.
- [ ] Repeat live checks with ZombieBuddy + Viewpoint + Project A-Life enabled; confirm no primary-player action state or route/task state is mutated.


## 43. Fail-closed formation position sampling — v0.6.3 (2026-12-25)

- [x] Added one protected body-position sampler that reads X/Y/Z in a single protected call and rejects nil, NaN, infinity, or Java/JNI exceptions.
- [x] Formation goal calculation now rejects unreadable owner coordinates and unreadable primary-body coordinates rather than producing a partial or invalid route.
- [x] Formation offsets are validated as finite values and bounded before they influence a destination; malformed values fall back to the documented default slot offsets.
- [x] Primary-overlap relief validates both actor positions and the computed separation distance before changing the destination.
- [x] Follow refuses to request or advance a route when the formation goal, separation result, secondary position, or distance is unreadable/non-finite; it records a concise diagnostic reason and relinquishes the route tick.
- [x] Queued movement uses the same body-position sampler and reports `position-unreadable` instead of dereferencing a stale/unreadable actor.
- [x] Traversal front-obstacle detection, climb-progress checks, and traversal update position sampling use the same protected coordinate contract; invalid reads fail closed before obstacle/path operations.
- [x] Formation diagnostic snapshots expose `lastGoalFailure` and distinguish owner position, primary position, secondary position, invalid distance, and invalid goal failures.
- [x] Added lifecycle regressions for throwing secondary and owner coordinate accessors; both must leave the update hook alive and must not advance PathFindBehavior2.
- [x] Bumped source and mod metadata to `0.6.3`; README documents the guard and its scope.
- [~] This is input validation and fail-closed route gating only. It does not provide dynamic avoidance around other zombies, wall-aware formation-slot selection, pairwise companion formation, or physical collision resolution.
- [x] Push run `51818189643` and PR-event run `51818193844` both passed all 3 jobs on final v0.6.3 source/test/docs head `6f579c00ab245309b7669d69f135f0a8d25eaf94`.
- [ ] Validate in live B42.23 when the owner crosses doors, corners, stairs, fences, vehicles, crowds, and narrow corridors; record whether collision/stutter persists.
- [ ] Repeat with ZombieBuddy, Viewpoint, and Project A-Life enabled.


## 44. Bounded collision-aware formation stand selection — v0.6.4 (2026-12-26)

- [x] Added a single bounded (13-candidate maximum) formation endpoint selector using the existing B42.23 Stay With Me Bridge.standSquareOk validator; it does not add a second path planner or modify the primary route.
- [x] Candidate squares are checked on the owner's floor and scored deterministically by distance from the requested formation point.
- [x] Candidate endpoints preserve minimum clearance from the player and primary companion; blocked/unreadable candidates are rejected.
- [x] If no safe endpoint can be verified, Companion 2 cancels/yields its route tick and records no safe formation stand square rather than repeatedly pushing into an occupied tile.
- [x] Missing cell/origin/validator, JNI exceptions, malformed coordinates, and unreadable player/primary positions fail closed.
- [x] Regression tests cover endpoint separation, all-candidates-blocked, throwing stand-square validator, and recovery after the validator becomes readable.
- [x] No collision disabling, no-clip, teleport, Bridge.body swap, or primary path mutation was introduced.
- [~] This is bounded endpoint selection, not dynamic local avoidance, reciprocal velocity avoidance, pairwise path reservation, or a complete collision controller. Moving crowds can still block a selected route after planning.
- [ ] Validate Follow and recovery in a live B42.23 copied save at walls, corners, doors, stairs, vehicles, dense zombie crowds, and narrow corridors.
- [ ] Repeat with ZombieBuddy, Viewpoint, and Project A-Life enabled.


## 45. Exact-floor formation candidate identity — v0.6.5 (2026-12-26)

- [x] Moved the thirteen deterministic formation offsets to one module-local constant, avoiding repeated nested-table allocation on every Companion 2 update.
- [x] Candidate grid lookup now verifies the returned square's actual X/Y/Z against the requested candidate coordinates and owner floor before considering it for a route.
- [x] Formation refuses a goal whose Z floor does not match the owner's current floor.
- [x] Primary-companion horizontal separation is applied only when both actors share the goal floor; a different-floor primary cannot incorrectly reject every valid endpoint.
- [x] Added regression coverage for grid lookups returning a square from the wrong floor or neighboring tile, and for a primary on another floor.
- [x] Existing blocked-candidate, validator-exception, exact actor identity, and recovery tests remain in the lifecycle suite.
- [x] Updated source version, mod metadata, README, and copied-save test plan to v0.6.5.
- [~] This hardens endpoint identity and floor correctness; it does not add moving-crowd avoidance, reciprocal movement arbitration, or shared route reservation.
- [ ] Validate stair transitions and multi-floor Follow in a live B42.23 copied save.
- [ ] Repeat with ZombieBuddy, Viewpoint, and Project A-Life enabled; inspect both companion route/action states.


## 46. Source declaration and helper duplication audit — v0.6.5 (2026-12-26)

- [x] Audited function declarations in the four core Lua modules: `DualCompanion.lua` 132, `DualCompanionSocial.lua` 23, `DualCompanionWorldCoordinator.lua` 14, and `DualCompanionTaskRuntime.lua` 48; 217 declarations total and no duplicate declaration names within any one module.
- [x] Identified three helper names repeated across module boundaries: `finiteNumber`, `nowMs`, and `finite`. They remain local rather than being exported through a new shared dependency: `nowMs` has different clock-fallback contracts, and the independent module load boundaries make an eager shared helper dependency unnecessary. The pure `finiteNumber` duplicate is functionally identical but does not justify widening module coupling in this patch.


## 47. Traversal JNI position and lease failure guards — v0.6.6 (2026-12-26)

- [x] Replaced direct traversal-tick `getX()/getY()/getZ()` dereferences with the shared protected finite-coordinate sampler.
- [x] Unreadable actor coordinates stop the traversal tick with `actor_position_unreadable`; no route, door, window, or climb operation is started from an invalid position.
- [x] Added finite reach validation before target-range comparisons.
- [x] Protected world-resource lease acquisition and action-lease renewal against adapter exceptions.
- [x] Rejects missing, non-finite, or invalid lease tokens instead of advancing traversal without verified ownership.
- [x] Added lifecycle regression injection for a throwing actor coordinate getter; verifies no exception escapes, diagnostic state is set, and the pre-climb lease is released.
- [x] Added a second failure-injection case where the world coordinator's lease-acquisition adapter throws; verifies the traversal hook survives, records `coordinator_error`, and releases the exact previously owned lease.
- [~] Covers controller-side coordinate and lease failures; does not prove the upstream engine climb action cannot fail or stall.
- [ ] Run the B42.23 copied-save traversal matrix at doors, open windows, low/high fences, stairs, chunk unload/reload, and action interruptions.
- [ ] Repeat with ZombieBuddy, Viewpoint, and Project A-Life enabled; collect console logs and both actors action/path state.


## 48. Queued movement primary-coordinate and target-integrity guards — v0.6.7 (2026-12-26)

- [x] Validate queued X/Y/Z values again at execution time; corrupted or stale non-finite/fractional-floor targets are rejected and removed with an explicit status.
- [x] Replace direct primary coordinate getter calls with the protected finite-coordinate sampler.
- [x] Apply primary-companion horizontal separation only when both actors are on the same floor; different-floor primary actors do not distort the queued target.
- [x] On transient primary coordinate/JNI failure, pause only Companion 2's queued task, cancel its own path safely, preserve the queue entry, and expose `primary-position-unreadable`.
- [x] Add a failure-injection lifecycle regression proving no update-hook exception escapes, no route is issued while primary coordinates are unreadable, and the same queued task resumes when coordinates recover.
- [x] Treat unreadable primary death/lifecycle state or current-square state as unknown; pause and preserve the secondary task rather than interpreting an invalid wrapper as an absent primary.
- [x] Add failure injection for a throwing primary lifecycle getter and verify safe pause, queue preservation, and recovery.
- [~] Controller-side queued movement failure handling is covered by Lua regression; live engine collision and concurrent NPC movement remain unverified.
- [ ] Run copied-save tests with both companions moving simultaneously, crossing paths, standing in doorways/stairs, and recovering from chunk unload/reload.
- [ ] Repeat with ZombieBuddy, Viewpoint, and Project A-Life active; inspect both actors' path/action ownership and confirm no primary state mutation.


## 49. Spawn-position JNI and square-identity guards — v0.6.7 (2026-12-26)

- [x] Spawn candidate selection snapshots the owner's finite coordinates once and fails closed if the owner position or origin square is unreadable.
- [x] Primary lifecycle, square, and coordinates must be readable before same-floor spawn separation is evaluated; unknown primary state cannot be treated as absence.
- [x] Candidate grid lookups must return the exact requested X/Y/Z square and pass the shared stand-square validator.
- [x] Primary horizontal separation is applied only when the primary is on the spawn floor.
- [x] Added a spawn failure-injection test for a throwing primary coordinate getter; it verifies no identity is persisted and Bridge.body remains unchanged.
- [~] Spawn candidate guards are covered by mocked lifecycle regression; live chunk-edge spawn behavior remains unverified.
- [ ] Test spawn at chunk borders, occupied tiles, doors, stairs, vehicles, and multi-floor buildings in a copied B42.23 save.


## 50. Traversal start JNI race and active-climb exclusivity — v0.6.8 (2026-12-26)

- [x] Reject a second traversal start while the same actor is already interacting with an obstacle or executing an engine-owned climb; the climb action and its reservation remain actor-owned until observed completion.
- [x] Remove an unbound-local dereference from the transient coordinate-read failure branch in `traversalStartActor`.
- [x] A failed coordinate re-read before lease/action acquisition now records a diagnostic and returns without mutating traversal/action/lease ownership.
- [x] Added a regression fixture where the secondary coordinate getter succeeds during obstacle detection and throws on the immediate second read during traversal start; the update hook must survive, the queued intent must remain, and no phantom traversal phase may be left behind.
- [~] Automated coverage verifies controller-level failure containment; it does not emulate a real B42.23 JNI wrapper, engine animation scheduler, or multiplayer/network synchronization.
- [ ] Run copied-save tests for transient coordinate/JNI failure during door, window, and fence detection while both companions are active.
- [ ] Repeat with ZombieBuddy, Viewpoint, and Project A-Life enabled; verify both actors' path/action state and world-resource leases.


## 51. Formation primary-read collision arbitration — v0.6.9 (2026-12-26)

- [x] Require a readable primary lifecycle state before treating the primary as an occupancy/collision reference; unknown JNI state no longer means "primary absent".
- [x] Require a loaded primary square and finite X/Y/Z before calculating or selecting a secondary formation destination.
- [x] Keep a confirmed-dead primary with a loaded square in the physical clearance calculation; use horizontal separation only on the same floor.
- [x] Add failure-injection regression cases for primary `isDead()`, `getCurrentSquare()`, and `getX()` exceptions, including recovery after the wrapper becomes readable.
- [x] v0.6.9 Push and PR CI both passed 3/3 jobs, including Lua 5.1 syntax/regressions and B42.23 runtime/lifecycle/API checks.
- [x] Sample primary lifecycle/square/finite X/Y/Z once per secondary Follow update and reuse the same snapshot for formation goal, overlap relief, and stand-square selection; regression test asserts exactly one primary X read per update.
- [ ] Run copied-save two-companion overlap and chunk-transition tests with real B42.23 Java wrappers.
- [ ] Repeat formation/collision checks with ZombieBuddy, Viewpoint, and Project A-Life enabled; verify primary path ownership remains unchanged.


## 52. Route destination integrity — v0.6.10 (2026-12-26)

- [x] `Movement.setGoal` rejects fractional floor coordinates and non-finite X/Y/Z before mutating route state.
- [x] `Movement.requested` refuses to publish an active route unless a complete finite destination with an integer floor was committed first.
- [x] Regression tests verify missing destination, fractional floor, NaN floor, and the unchanged valid route request/retry/completion path.
- [~] This hardens the secondary actor-owned route state machine only; it does not inspect the engine's internal route corridor or arbitrate moving-body intersections.
- [ ] Implement and validate corridor-level collision avoidance without touching the primary's PathFindBehavior2 or route state.
- [ ] Verify in a copied B42.23 save with two companions, dynamic zombies/NPCs, doors, stairs, chunk boundaries, ZombieBuddy, Viewpoint, and Project A-Life enabled.


## 53. v0.6.10 CI and progress-metric reconciliation — 2026-12-26

- [x] Verified PR #46 head is `b4c546f7fa5918877851640c48f735d37fd26698`; PR remains Open / Draft / Not merged.
- [x] Verified Push run `51833658179`: all three jobs succeeded (Lua 5.1 syntax/regressions, B42.23 runtime/lifecycle/API, SmartZOptimizer Java 25 compile).
- [x] Verified PR-event run `51833664053`: all three jobs succeeded for the same three gates.
- [x] Recounted the complete checkbox ledger from this file: 444 done, 30 partial, 96 open; 570 total. Checklist completion is `444 / 570 = 77.89%` (77.9% rounded to one decimal).
- [x] Kept checklist completion separate from estimated feature parity (~30%); the latter is a qualitative capability estimate, not a ratio derived from checkbox counts.
- [~] The ledger is automated-test evidence only. No live B42.23 gameplay session, copied-save test, or complete ZombieBuddy + Viewpoint + Project A-Life integration run is evidenced by these CI jobs.
- [ ] Corridor-level dynamic-body arbitration, complete combat, remaining task adapters, inventory/equipment, appearance, full traversal, social UI/event wiring, and full save/integration parity remain release blockers.


## 54. Original immortality / protection preservation — v0.6.11 (2026-12-26)

- [x] Audited the actual bundled B42.23 Stay With Me protection source: `BridgeMain.lua::humanize`, `BridgeBodyAI.lua::applyLook`, `BridgeBodyAI.lua::updateZombieBody`, and `Bridge.keepHealth(body)`.
- [x] Confirmed the addon deliberately routes Companion 2 around the Original primary-singleton update path; spawn-time `humanize(body)` alone does not prove ongoing protection maintenance.
- [~] Added an actor-local secondary protection guard that reapplies the Original non-shootable, invulnerable, God Mode and non-mortal avoid-damage flags, then reuses the Original `Bridge.keepHealth(body)` helper on a bounded per-actor cadence. No addon-side health/death mutation or duplicate injury system was added.
- [x] Verified commit `7780c20da3117f787cc94f56bc152ccb4d4a2cc2` on run `51836936977`: all three jobs passed, including Lua 5.1 syntax/regressions, B42.23 lifecycle/runtime/API checks, and Java 25 compile. This pass covers the actor-local protection guard and initial Sim Life core before the later startup-hook/static-source-test additions.
- [~] Added later startup profile initialization, lazy secondary profile binding, and static assertions forbidding addon health/death mutation. These follow-up commits are awaiting their own complete CI run.
- [ ] Verify both companions remain protected in a copied B42.23 save against hostile damage, environmental damage, combat interruption, save/load and chunk unload/reload with the complete user mod stack.
- [ ] Confirm Original mortal-policy settings and any future upstream protection API changes remain respected.

## 55. Sim Life profile and decision foundation — v0.6.12 (2026-12-26)

- [~] Added persistent profiles keyed by exact saved companion persistent ID; A/B profiles are independent and profile reads return detached snapshots.
- [~] Added stable per-identity personality traits and one persistent primary hobby, plus likes/dislikes, mood with expiry, simulated needs, habit strength, activity counts, recent activity and bounded personal memories.
- [~] Added a context-aware activity scorer using personality, preference, need, mood, time of day, indoor/outdoor state, weather, recent repetition, habits and safety.
- [x] Verified the initial Sim Life profile/decision core and its identity, mood, habit, preference, memory-bound and safety-selection tests in run `51836936977` (all three jobs passed for commit `7780c20da3117f787cc94f56bc152ccb4d4a2cc2`).
- [~] Added subsequent saved-profile startup initialization and secondary lifecycle binding; the latest full CI run remains pending.
- [ ] Connect the selector to actor-owned activity/task execution with timeouts, cancellation, resource leases and animation adapters.
- [ ] Integrate real vanilla needs/moodles and weather APIs after exact B42.23 API validation; simulated needs must not be mistaken for engine hunger/thirst/fatigue.
- [ ] Add actual hobby activities, NPC invitations, social reactions, dialogue and routine execution; a data/decision core alone is not live Sim Life gameplay.
- [ ] Add copied-save A/B tests proving different personal routines and hobbies persist across save/load and chunk transitions.

Progress-metric note: the v0.6.10 ledger recount above (444/570, 77.9% checklist completion; approximately 30% feature parity) predates sections 54–55. Recount after the new tests and integration work are verified. Do not report the old percentage as the current v0.6.12 checklist total.

## 56. Upstream task-family safety audit — seat/read/gift/roam/lay (2026-12-26)

- [x] Audited B42.23 `BridgeTask.lua` core lifecycle: `start`, `update` and `cancel` bind to the primary `Bridge.body` and shared task state.
- [x] Confirmed `BridgeTask.update(body)` explicitly rejects a body that is not `Bridge.body` / `BridgeTask.body`; a body parameter is not proof of actor isolation.
- [x] Audited `BridgeTaskSeat.lua` and recorded shared state dependencies for `sit`, `read`, `gift`, `roam` and `lay` in `TASK_RUNTIME_EXTRACTION_MAP_B42.23.md`.
- [x] Kept all five kinds unregistered; no direct upstream singleton task update/leave/start/cancel call was added for Companion 2.
- [~] The family-specific state/animation/route/inventory extraction requirements are now documented, but no actor-safe adapters for these five families exist yet.
- [~] Sim Life remains a profile and activity-decision layer; selected activities are not yet dispatched into real engine tasks.
- [ ] Extract and test actor-owned seat/bed plans, pose state, and animation lifecycle before implementing sit/lay.
- [ ] Audit `BridgeInventory.giftHanded` and build transactional actor-addressed item/recipient reservation before implementing gift.
- [ ] Extract read item ownership, progress, chair/stand pose, and cancellation semantics before implementing read.
- [ ] Implement actor-owned roam movement/animation overrides with exact restoration and no primary state mutation.
- [ ] Add copied-save tests for two companions performing distinct seat/read/rest/roam tasks concurrently, including cancellation and chunk reload.

Progress note: this source audit expands the explicit parity ledger; it does not count as feature implementation or live gameplay completion. The eight existing handlers remain adjacent-only world-toggle leaves, not full upstream chore parity. Current ledger recount after section 56: 457 done, 39 partial, 108 open (604 total); strict checked-box ratio 457/604 = 75.66%. This is checklist bookkeeping only, not feature parity. Feature parity remains qualitatively low because core combat, task-family execution, inventory, appearance, dialogue UI and in-game validation are not complete.
## 57. Current core-module declaration and helper-duplication audit (2026-12-26)

- [x] Recounted function declarations in the five current core Lua modules: `DualCompanion.lua` 134, `DualCompanionSocial.lua` 23, `DualCompanionWorldCoordinator.lua` 14, `DualCompanionTaskRuntime.lua` 48, and `DualCompanionSimLife.lua` 21 (240 declarations total).
- [x] No duplicate function declaration names were found within any of the five individual modules.
- [x] Found exact repeated pure helper implementations across module boundaries: `finite` appears in WorldCoordinator, TaskRuntime and SimLife; `finiteNumber` appears in DualCompanion and Social.
- [~] Found similar-but-not-identical helpers: `cleanId` appears in Social and SimLife; `clamp` has different argument/default semantics; `nowMs` appears in three modules but has different fallback contracts (nil/no clock in TaskRuntime, Bridge tick fallback in SimLife, and last-resort zero in DualCompanion). They must not be mechanically merged.
- [~] These repeated local helpers are not duplicate declarations inside a module and do not overwrite one another. Keeping module-local copies currently avoids load-order and shared-global coupling; the exact duplicated `finite` / `finiteNumber` code is a small maintenance duplication, not a runtime collision.
- [ ] Before any helper consolidation, define a stable utility-module load contract, prove every consumer's clock/error semantics, and add load-order tests. Do not create a shared utility module solely to reduce line count.

Current ledger recount after section 57: 460 done, 41 partial, 109 open (610 total); strict checked-box ratio 460/610 = 75.41%. This ratio is checklist bookkeeping only; it is not the percentage of completed user-visible features.


## 58. Inventory gift API verification — no verified outbound gift helper (2026-12-26)

- [x] Audited `BridgeInventory.lua` and `BridgeTask.kinds.gift.update` against actual source definitions.
- [x] Confirmed `BridgeTaskSeat.lua` conditionally calls `BridgeInventory.giftHanded`, but the current `BridgeInventory.lua` does not define that function; the guarded call can silently no-op.
- [x] Distinguished `BridgeInventory.handed` (primary companion receiving an item) from `BridgeInventory.gifted` (post-wear/social notification); neither is a secondary outbound transfer.
- [~] Documented the actor-aware inventory transfer contract and exact destination verification requirements.
- [ ] Implement a slot-2-to-player transfer adapter using the actual B42.23 transfer action API and actor-specific source/destination containers.
- [ ] Add tests for full inventory, item moved mid-transaction, stacked item quantities, transfer cancellation, recipient identity, duplicate callback, save/chunk transition and exact rollback.

Current ledger recount after section 58: 463 done, 42 partial, 111 open (616 total); strict checked-box ratio 75.16%. Checklist ratio is bookkeeping only and must not be described as feature completion.

## 59. Regression guard for the upstream outbound-gift API gap (2026-12-26)

- [x] Added source-contract assertions to `tests/lua/test_dual_companion_lifecycle.lua` for the Original `giftHanded` call/definition mismatch.
- [x] Added assertions distinguishing primary-bound `BridgeInventory.handed` from the absent outbound gift helper.
- [x] Added assertions that the addon TaskRuntime does not call `BridgeTask.start`, `BridgeTask.kinds`, or the unverified `BridgeInventory.giftHanded` API.
- [~] CI run `51882123770` was triggered for the test change; its jobs were in progress at the last inspection.
- [ ] Implement a real actor-addressed outbound gift transaction only after the B42.23 transfer-action contract is verified.

Current ledger recount after section 59: 466 done, 43 partial, 112 open (621 total); strict checked-box ratio 75.04%. This ratio measures documented checklist items only, not completed gameplay features.


## 60. Sparse-checkout-safe source guard correction (2026-12-26)

- [x] Inspected failing CI job `51882123770` logs and identified the exact cause: the Dual Companion runtime job sparse-checks out `stay/DualCompanion` and selected tests, not `stay/Bridge`; the test's attempt to open `stay/Bridge/...` therefore failed with `cannot read Original seat/task source`.
- [x] Removed test-time reads of Original files that are intentionally absent from this job's sparse checkout.
- [x] Kept the regression assertion on the checked-out addon TaskRuntime: it must not call `BridgeTask.start`, `BridgeTask.kinds`, or `BridgeInventory.giftHanded`.
- [~] Corrected test commit `c19ae4252a92b6ad3717410d16bb9d0d03f314a1` is awaiting a fresh CI result.
- [x] The Original source audit remains documented in `TASK_RUNTIME_EXTRACTION_MAP_B42.23.md`; removing a test-time file read does not remove the audit finding.

Current ledger recount after section 60: 470 done, 44 partial, 112 open (626 total); strict checked-box ratio 75.08%. This is checklist bookkeeping only.



## 61. Sim Life hobby-catalog and need-delta integrity — 2026-12-26

- [x] Restricted the persistent primary-hobby field to the dedicated ten-item hobby catalog; ordinary activities such as conversation, shared meal, resting and cleaning can no longer be accepted as a primary hobby during profile normalization.
- [x] Corrected the reading completion delta from the nonexistent `rest` field to the modeled `energy` need, preserving the fun increase while applying the declared small energy cost.
- [x] Added lifecycle regressions for corrupt/legacy primary-hobby values and for reading's energy/fun deltas.
- [~] Awaiting CI on the exact code/test head; no gameplay execution is claimed by these model-level tests.
- [ ] Connect selected hobbies to actor-owned activity execution only after the relevant B42.23 animation, movement, item and cancellation contracts are verified.


## 62. Sim Life slot identity nil-fallback isolation — 2026-12-26

- [x] Found and fixed a Lua `and/or` fallback in `actorId(1)`: when the primary saved ID was nil, the expression incorrectly selected the secondary saved ID.
- [x] Replaced the expression with explicit slot branches so slot 1 can only resolve `bodyId` and slot 2 can only resolve `dualCompanionBodyId`.
- [x] Added a regression that temporarily removes the primary ID while retaining the secondary ID, verifies slot 1 initialization fails closed, restores the primary ID, and verifies the secondary profile identity remains unchanged.
- [~] Awaiting CI on the updated branch head; this regression is automated source/model coverage, not an in-game save test.
- [ ] Audit all remaining actor-slot selection expressions across the complete addon and add equivalent missing-ID isolation cases where applicable.


## 63. Sim Life persisted collection sanitation and forward-schema guard — 2026-12-26

- [x] Rebuild habit and activity-count maps using only the known activity catalog; clamp counters/strength and reject malformed records.
- [x] Compact recent-activity and memory sequences by sorted numeric keys (not `ipairs`), so sparse/corrupt arrays retain later valid entries; enforce configured caps after sanitation.
- [x] Rebuild memory history from recognized mood/activity records, validate outcomes, clamp timestamps/intensity, bound note/reason text, and enforce the memory cap.
- [x] Reject a per-profile schema newer than the running addon without rewriting or downgrading the stored profile.
- [x] Added regressions for unknown activity keys, malformed history records, bounded memory text, and preservation of future-schema markers.
- [x] Push CI on the code/test head passed all three jobs: Lua 5.1 syntax, Dual Companion B42.23 runtime/lifecycle, and SmartZOptimizer Java 25 compile.
- [~] PR CI has passed runtime/lifecycle and Lua 5.1 syntax; SmartZOptimizer Java 25 compile is still in progress.
- [ ] Exercise migrations and recovery against copied real save data with both companions present; automated fixtures do not prove save compatibility in-game.


## 64. Current core-module declaration and helper-duplication recount — 2026-12-26

- [x] Recounted the five core Lua modules after Sim Life hardening: `DualCompanion.lua` 134, `DualCompanionSocial.lua` 23, `DualCompanionWorldCoordinator.lua` 14, `DualCompanionTaskRuntime.lua` 48, and `DualCompanionSimLife.lua` 22; total 241 declarations.
- [x] Confirmed no duplicate function declaration names within any individual core module.
- [x] Confirmed repeated helper names across module scopes remain `finite` (WorldCoordinator, TaskRuntime, SimLife), `finiteNumber` (DualCompanion, Social), `cleanId` (Social, SimLife), `clamp` (Social, SimLife), and `nowMs` (DualCompanion, TaskRuntime, SimLife); implementations/contracts differ as previously documented.
- [x] Confirmed `orderedValues` is a new Sim Life-local sequence sanitizer; it is not duplicated in the other four core modules.
- [x] The two nested helpers named `add` in DualCompanion and SimLife have different lexical scopes, parameters and responsibilities; they are not shared/global function collisions or copy-paste equivalents.
- [~] Keep repeated low-level helpers module-local until a shared utility load contract and exact fallback semantics are specified; no mechanical consolidation was made.
- [ ] Revisit helper consolidation only with explicit load-order tests and compatibility coverage for every consumer.



## 65. Task handler exception rollback-state preservation — 2026-12-26

- [x] Fixed `invokeHandler` so a valid detached `job.state` snapshot is copied back after a callback throws, not only after a successful callback return.
- [x] This preserves rollback intent when `start()` or `update()` performs a partial side effect and then raises an exception; `cancel()` receives the latest validated state instead of a stale pre-callback snapshot.
- [x] Added regression coverage for start-mutates-then-throws and update-mutates-then-throws; both assert that cancel observes the changed state and the exact target lease is released only after rollback succeeds.
- [~] CI on the final code/test/documentation head must pass all three jobs before this section is treated as verified.
- [ ] Add engine-backed B42.23 tests for a real Java/world-object mutation followed by an injected Lua callback failure; mocked handler state tests do not prove engine rollback semantics.
- [ ] Keep handler state bounded plain data; malformed state snapshots must fail closed and must never be copied into the active job.

## 66. Cancel rollback checkpoint persistence — 2026-12-26

- [x] Updated TaskRuntime cancellation so the detached handler state is validated and persisted after cancel(), including when cancellation throws or reports failure.
- [x] Preserved the two-phase cleanup invariant: the active job and exact world-resource lease remain held until rollback succeeds; lease release does not occur on a failed/throwing cancel callback.
- [x] Added a regression where cancel() records a completed rollback step and then throws; the retry must observe that checkpoint instead of repeating the first step.
- [x] Verified the test asserts that the exact lease remains reserved after partial rollback and is released only after the retry reports success.
- [~] Awaiting fresh Push and PR CI for the final code/test/documentation head.
- [ ] Add engine-backed B42.23 tests for partial cancellation of real seat/object/animation state; mocked state checkpoints do not prove Java-side rollback.
- [ ] Implement actor-owned seat/pose/read/lay adapters only after exact engine animation and object-reservation APIs are validated; do not call upstream BridgeTask singleton handlers or disable collision.


## 67. Sim Life sparse activity-provider availability — 2026-12-26

- [x] Found that `isAvailable()` used `ipairs()` for list-form availability; Lua 5.1 stops iteration at the first missing numeric index, silently dropping valid later activities.
- [x] Changed the list scan to inspect numeric integer keys with `pairs()` while retaining the existing activity-set (`activity=true`) contract.
- [x] Added a regression with `available={[1]="exercise", [3]="resting"}` proving the activity after the hole remains eligible and the personal dislike still affects selection.
- [~] Awaiting fresh Push and PR CI for this exact source/test/documentation head.
- [ ] Verify the live activity provider's shape in B42.23 and exercise sparse/filtered results with real activity adapters; this fix only hardens the selector input contract and does not implement live Sim Life actions.


## 68. Sim Life contradictory preference recovery — 2026-12-26

- [x] Found that persisted `likes` and `dislikes` were sanitized independently but not reconciled; a corrupt save could mark one activity both liked and disliked.
- [x] Added deterministic conflict recovery with dislike precedence, preventing the positive and negative scoring modifiers from partially cancelling each other.
- [x] Added a lifecycle regression that injects a conflicting saved preference, reads the normalized profile, and verifies the like is removed while the dislike is retained.
- [~] Awaiting fresh Push and PR CI for this exact source/test/documentation head.
- [ ] Validate migration behavior against copied real save data and confirm profile persistence through save/load; automated in-memory fixtures are not a real save test.

## 69. Actor-owned pose/resource reservation foundation — 2026-12-26

- [x] Added a dedicated PoseController module with slot-2-only identity and generation validation through the existing Actor Registry.
- [x] Added actor-local pose reservation state; Companion 1's pose/route/task globals remain outside the addon's mutable ownership.
- [x] Added exclusive seat/bed resource keys through the existing WorldCoordinator; exact owner/task/lease-token metadata is retained in the actor context.
- [x] Extended the existing read-only lease inspection result with its exact token (backward-compatible extra return value); pose validation now rejects a replaced token, not merely a matching owner/task.
- [x] Added action-token ownership through the existing Registry action arbiter, including validate, renew and explicit completed/cancelled/failed close paths.
- [x] Added fail-closed validation for unsupported resource kinds, non-integer/non-finite coordinates, missing object identity, stale actor generation, duplicate actor pose and lost world lease.
- [x] Kept the controller engine-neutral: it does not call upstream BridgeTask singleton handlers, does not set animation/bump variables, does not move the actor, and does not mutate collision state.
- [x] Initialized the pose state inside the existing actor context; no second registry or shared global pose singleton was introduced.
- [x] Added lifecycle regressions for reservation, duplicate reservation rejection, exact lease-token validation, stale generation, wrong token, malformed coordinates, lease renewal, completed/cancelled cleanup and slot-1 rejection.
- [x] Added the new module to the B42.23 CI Lua syntax gate.
- [~] Fresh Push/PR CI for the exact final source/test/documentation head must pass before this foundation is considered verified.
- [x] Add engine-backed chair/bed object discovery, exact object revalidation, occupancy checks and actor-owned reservations through SeatResolver; actor-specific approach and pose animation remain separate incomplete work.
- [ ] Add interrupt-safe partial rollback for real Java pose/seat state; retain the reservation until engine state is positively restored.
- [ ] Add independent C1/C2 seat/bed contention, save/load, chunk unload/reload and copied-save tests.
- [ ] Only after the above gates, register sit, lay, read and Sim Life rest/hobby actions. This foundation is a reservation state machine, not a playable Sit/Lay feature.

Progress note: no collision, position, animation, or primary-companion state is changed by this foundation. It does not yet make either Companion sit, lie down, read, or autonomously execute a Sim Life activity.

## 70. Actor-scoped chair and multi-tile bed discovery/reservation — 2026-12-26

- [x] Added a dedicated SeatResolver module after the actor-owned PoseController.
- [x] SeatResolver now reuses PoseController.resolveActor; the slot/generation/context guard is not reimplemented in the sibling adapter, and the public resolver returns no mutable actor context.
- [x] Restricts discovery and validation to the exact loaded slot-2 actor identity and generation; slot 1 is rejected.
- [x] Scans only a bounded same-floor radius and enforces a hard object-inspection budget.
- [x] Identifies chair candidates through the B42.23 SeatingManager tile-position API while excluding real multi-tile beds and bathroom fixtures.
- [x] Uses SeatingManager.getAdjacentPosition for engine-authored seat-side geometry rather than guessing a stand position.
- [x] Validates the adjacent stand square for free floor, stairs, walls, doors, windows and hoppable edges.
- [x] Rejects occupied furniture and conservatively rejects unreadable moving-character occupancy.
- [x] Builds a coordinate/sprite/object-index identity and re-resolves that exact object before accepting a reservation.
- [x] Adds nearest-seat discovery, reservation through the existing PoseController/WorldCoordinator, renewal and exact revalidation/release APIs.
- [x] Adds multi-tile real-bed head/foot resolution using sprite-grid width/height, sprite-grid tile position and Facing/SeatingManager direction; reservation identity is bound to the resolved head object, not the scanned foot tile.
- [x] Requires the resolved bed head object to share the exact same sprite-grid identity as the scanned foot tile, preventing a neighboring bed from being mistaken for one multi-tile bed.
- [x] Checks every tile in the bed sprite-grid footprint for other moving characters, requires the full grid to be loaded, and revalidates occupancy before retaining the reservation.
- [x] Shares one bounded nearby-world-object scan and deterministic candidate sorter between chair and bed discovery; both enforce a 20,000-object scan cap and 128-candidate cap.
- [x] Adds nearest-bed discovery, exact head-tile reservation, validation, renewal and cancellation APIs through the existing PoseController/WorldCoordinator.
- [x] Adds TaskRuntime-backed approachSeat and approachBed handlers; the runtime owns the single world lease and the pose context stores only the active actor/task phase, avoiding a second lease or action arbiter.
- [x] Adds one shared approach lifecycle for both target kinds: validate exact object/lease, reject an already-owned Registry action arbiter, start actor-local pose state, revalidate occupancy every update, approach the exact SeatingManager seat position (or bed-adjacent stand square), and clear state on completion/cancellation.
- [x] Exposes D.approachSecondary/D.stopSecondaryPath as adapters over the existing per-actor PathFindBehavior2 route state; Follow replans after task completion instead of introducing a second path controller or teleporting.
- [x] Task cancellation and target-occupancy loss use TaskRuntime's retryable cleanup path; a failed path abort retains task cleanup instead of releasing the target early.
- [x] Regression tests cover exact chair approach movement, bed approach movement, occupancy interruption during an active route, explicit cancellation during an active route, exact lease ownership, actor pose-state cleanup, and zero calls to setX/setY/setZ/setCollidable from the approach controller.
- [x] Adds lifecycle regressions for discovery, object identity, stand-square selection, occupancy changes, cancellation, primary-slot rejection and invalid radius.
- [x] Adds the SeatResolver file to the B42.23 Lua 5.1 CI syntax gate.
- [x] Adds exact B42.23 runtime-fixture probes for SeatingManager tile-position/adjacent-position methods and the actor-owned chair Sit/Stand animation/rollback API.
- [~] Implement actor-owned chair/bed approach movement and Follow route handoff through the existing PathFindBehavior2 state; harness tests pass, but full in-game path preemption and Follow replan remain unverified.
- [x] Latest completed PR/Push CI for code head `4f36388fd0b2b0c11c8f7a6023172200e5f03da5` passed PR run `51930718400` and Push run `51930713813`; all three jobs passed in each run (B42.23 runtime/lifecycle, changed-file Lua 5.1 syntax, and Java 25 compile). Subsequent checklist/README-only commits do not change the tested Lua implementation.
- [x] Implement actor-owned chair Sit/Stand through TaskRuntime: exact slot-2 body, exact chair lease, verified animation flags, retryable stand animation and PathFindBehavior2 exit; partial setter failures roll back before releasing the chair. Regression coverage includes normal Sit/Stand, injected mid-transaction setter failure, radial Sit/Stand menu state, no collision mutation and no direct coordinate writes.
- [~] Validate bed approach arbitration and full multi-tile occupancy in the live game; harness coverage exists, but B42.23 in-game behavior is unverified.
- [ ] Implement Lay/GetUp animation lifecycle and bed-part cleanup.
- [ ] Integrate Read/Rest only after Sit/Lay lifecycle and item ownership are independently verified.
- [ ] Run live B42.23 tests with two companions, ZombieBuddy, Viewpoint and Project A-Life; CI is not a substitute for in-game proof.

Scope note: SeatResolver now owns chair discovery, approach, and the actor-owned chair Sit/Stand lifecycle, exposed in the Companion 2 radial submenu. Movement remains on Companion 2's PathFindBehavior2 route; chair animation uses only verified B42.23 actor APIs and does not change collision or directly write coordinates. Bed Lay/GetUp, Read/Rest, live animation validation, and full mod-stack tests remain incomplete. No Bridge.body or upstream BridgeTask state is mutated.


## 71. B42.23 bed actor-state API gate — 2026-12-26

- [~] Extended the exact B42.23 runtime-fixture CI probe to require `IsoGameCharacter.setOnBed` and `isOnBed` before any Lay/GetUp adapter is considered; the workflow change is committed as `fd1ed045fdca4563dbdbf39b8bca9e4f650ce3a1`, and its Push CI run `51932334938` is still in progress at this checkpoint.
- [ ] Verify the new API assertions against the committed `bda9fe80f6` runtime fixture, then inspect the actual bed animation state machine and completion/cancellation signals before implementing Lay/GetUp. Method presence alone is not proof of animation semantics.
- [ ] Add actor-owned Lay/GetUp with idempotent partial rollback, exact bed-object ownership, multi-tile bed cleanup, retryable path exit, and tests for interruption, stale actor generation, bed removal/occupancy, and save/chunk transitions. Do not copy Original routines that directly set coordinates or disable collision.

Scope note: this is a runtime-contract gate only. No bed animation handler or gameplay behavior is claimed as implemented by this section.


## Bed/seat occupancy hardening — 2026-12-26

- [x] Shared furniture occupancy validation now requires an explicit boolean result; JNI exceptions and malformed `nil`/non-boolean results fail closed instead of being interpreted as an unoccupied object.
- [x] Lifecycle regressions cover chair and bed occupancy exceptions/non-boolean values, a partially unloaded multi-tile bed, and an unreasonable sprite-grid footprint.
- [x] CI runtime gate checks the exact B42.23 bed state API and statically rejects upstream `BridgeTask`/primary-singleton references plus direct coordinate or collision mutation in the actor-owned pose resolver.
- [ ] This does not implement Bed Lay/GetUp. No bed animation handler is registered; actual engine animation transitions and safe GetUp semantics still require an engine-backed implementation/test. Do not mark Bed Lay/GetUp complete based on the API-presence probe.


## Bed/seat failure-path and B42.23 engine-state audit — 2026-12-26

- [x] Bed approach cancellation regression verifies the exact slot-2 PathFindBehavior2 route is stopped before its pose reservation is released.
- [x] The same regression suite asserts zero direct `setX/setY/setZ` and zero `setCollidable` writes during chair/bed approach and cancellation.
- [x] Exact B42.23.0 bytecode inspection confirms `setOnBed` and `setBed` are simple field accessors; neither starts animation nor moves the actor.
- [x] The only B42.23 class found containing vanilla `OnBedStarted`/bed animation identifiers is `zombie.ai.states.PlayerOnBedState`; its update path calls `IsoPlayer.pressedMovement`. This is a player-specific state and is not safe to invoke on the humanized IsoZombie companion.
- [ ] Implement and verify an IsoZombie-compatible bed animation/transition path that preserves normal collision and does not teleport. Until such a path is demonstrated, do not register a Lay/GetUp handler or mark bed parity complete.
- [x] No duplicate function declarations were found in the reviewed SeatResolver, PoseController, or TaskRuntime modules; the occupancy hardening extends the existing shared helper rather than introducing a second occupancy manager.
- [~] Bed orientation now fails closed when neither the sprite `Facing` property nor `SeatingManager.getFacingDirection` can resolve head/foot direction; regression added, awaiting the latest PR CI run.


## 72. Sim Life learned-activity affinity — 2026-12-26

- [x] Source audit found that completed activities increased the actor-local `hobbies.affinity` value, but `chooseActivity()` did not read that value; learned experience was persisted but had no effect on future choices.
- [x] Added a bounded affinity contribution to activity scoring, with a neutral midpoint (50) for legacy/uninitialized activity entries. Explicit likes/dislikes remain stronger modifiers.
- [x] Added lifecycle regressions proving a high learned affinity changes the preferred activity, the explanation includes `learned_affinity`, and reversing the affinity reverses the choice.
- [x] PR-event run 51938575107 passed all three jobs: changed-file Lua 5.1 syntax/regressions, Dual Companion B42.23 runtime/lifecycle/API fixture, and SmartZOptimizer Java 25 compile. The new learned-affinity regression is included in the lifecycle suite.
- [x] Push-event run 51938644238 also passed all three jobs: changed-file Lua 5.1 syntax/regressions, Dual Companion B42.23 runtime/lifecycle/API fixture, and SmartZOptimizer Java 25 compile. The latest subsequent commit only updates checklist evidence.
- [ ] Validate preference/affinity persistence through a copied B42.23 save and confirm actual activity adapters consume decisions; the scorer still does not execute chores, hobbies, or animations.


## 73. Original Lay/GetUp source extraction audit — 2026-12-26

- [x] Retrieved the owner-designated primary Original source `rdflwr13/stay-with-me` at `Contents/mods/Bridge/common/media/lua/client/work/tasks/BridgeTaskSeat.lua` and inspected the actual bed phase machine, bed-part planning, pose helpers and cleanup.
- [x] Recorded the exact source blob `69ac6efac70869e70c661d978f65ad25fb83d8b3` and the relevant symbols in `SOURCE_REFERENCE_MAP_B42.23.md` and this developer handoff.
- [x] Confirmed the upstream Lay path is not safe to port: it writes actor coordinates/last coordinates, calls `U.placeAt`, disables collision during Lay, and uses shared `BridgeTask` phase/plan/sleep/up state plus primary `BridgeMove`/pose globals.
- [~] The original animation identifiers and phase sequence are now understood as reference behavior only; B42.23 IsoZombie/humanized-companion animation compatibility remains unproven.
- [ ] Implement a separate actor-owned Lay/GetUp state machine only after proving an IsoZombie-safe animation transition that preserves collision, avoids direct coordinate writes, holds the exact bed lease, and supports retryable cancellation/rollback.
- [ ] Add failure-injection, interruption, stale-generation, bed-removal, chunk-transition and copied-save tests before registering Lay/GetUp.


## 74. Core Lua duplicate-declaration audit — 2026-12-26

- [x] Scanned function declarations in the seven core/pose modules: DualCompanion.lua, DualCompanionSimLife.lua, DualCompanionSocial.lua, DualCompanionTaskRuntime.lua, DualCompanionWorldCoordinator.lua, ZZZ_DualCompanionPoseController.lua and ZZZ_DualCompanionSeatResolver.lua.
- [x] Counted 303 function declarations across those seven files; no duplicate declaration name occurs twice within any individual module.
- [x] Classified repeated names across module boundaries: finiteNumber, nowMs, add, finite, clamp, cleanId and actor are module-local helpers, not duplicate exported APIs. They remain local because the modules have distinct load-order and fallback/ownership contracts; no shared helper module was introduced solely to deduplicate names.
- [x] Repeated the same seven-module declaration scan after the Sim Life changes: still 303 declarations, no within-module duplicate names, and no new function declarations introduced by the routine/mood/needs additions.
- [~] This is a declaration/name and ownership-boundary audit, not a proof of semantic equivalence or a complete unused-code proof. Continue semantic deduplication only when two implementations are demonstrably identical and share the same safety contract.
- [ ] Do not consolidate actor/clock/finite guards across modules merely to reduce line count; first prove identical error behavior, lifecycle ownership, load order and fallback semantics with regression tests.


## 75. Sim Life affinity correctness and context hardening — 2026-12-26

- [x] Re-audited the decision scorer against the user-designated Viewpoint Routine and Chill sources; confirmed Routine only adjusts daily weights while Chill owns the actual activity runtime and assumes the Original `Bridge.body` / `BridgeTask` / `BridgeMove` singleton.
- [x] Fixed `setPreference()` so Like/Dislike/Neutral never creates a zero-affinity entry for an activity with no learning history and never resets an existing learned value.
- [x] Fixed `recordActivity()` so the first completed activity begins from neutral affinity 50 and advances to 52; interrupted activities do not create or increase learned affinity.
- [x] Added fail-closed validation for malformed safety, hour, indoor, weather-type, and availability context. `safe=false` retains priority and empty availability returns no candidate.
- [x] Added regression cases for neutral-first learning, preference/learning separation, interrupted outcomes, malformed contexts, empty availability and emergency safety priority.
- [x] Added regression cases proving explicit Like beats the lowest learned affinity and explicit Dislike beats the highest learned affinity without resetting the learned value.
- [x] Updated Source Reference Map, Developer Handoff, README and TEST_PLAN with exact Viewpoint blob revisions and the new decision-core invariants.
- [x] Push run 51940204049 passed all three jobs (changed-file Lua 5.1 syntax/regressions, B42.23 runtime/lifecycle/API fixture, and Java 25 compile), including neutral-first affinity, malformed context, and explicit preference precedence.
- [ ] Validate affinity and preference persistence across save/quit/reload on a copied B42.23 save; verify no migration or identity aliasing in an existing Original save.


## 76. Viewpoint-inspired daily routine and mood decisions — 2026-12-26

- [x] Re-fetched and inspected the exact Viewpoint `StayWithMeRoutine.lua` and `StayWithMeChill.lua` source blobs before adapting behavior.
- [x] Added nine time-of-day blocks mapped only to the add-on's supported activity catalog; no Viewpoint runtime import or Original singleton calls were introduced.
- [x] Added bounded mood/intensity activity modifiers for happy, sad, stressed, bored, angry, relaxed, excited and tired states.
- [x] Added regression coverage for breakfast/cooking, chores/cleaning, evening/TV, bedtime/rest, and bored/tired/sad mood selection with a neutral profile snapshot restored after the test.
- [x] Documented the distinction between Viewpoint schedule weights, Viewpoint activity execution, add-on Sim Life decision scoring and actor-owned task execution in README, Source Map, Handoff and TEST_PLAN.
- [x] Added a detailed Viewpoint Chill extraction map for `A.*` action handlers, `tryJob/chooseNext`, actor ownership and unsafe direct-coordinate/primary-singleton paths.
- [x] Push run 51940485739 passed the full B42.23 runtime/lifecycle/API job, including the expanded bored/tired/sad mood regressions.
- [x] Code/test-head Push run 51940485739 passed all three jobs: B42.23 runtime/lifecycle/API, changed-file Lua 5.1 syntax/regressions, and SmartZOptimizer Java 25 compile.
- [x] Push run 51940204049 passed all three jobs, including the nine-block routine, mood, hunger/order, and explicit preference precedence regressions.
- [ ] Connect the decision output to safe actor-owned activity/task adapters and verify real-world task completion, interruption and persistence in a copied B42.23 save.


## 77. Sim Life hunger and household-order needs — 2026-12-26

- [x] Added hunger-aware scoring: low hunger favors cooking/shared meals; moderately low hunger gives a smaller preference.
- [x] Added household-order scoring: low order favors cleaning; moderate order gives a smaller preference.
- [x] Added regression assertions for selected activity and explanation reasons (`hunger_need`, `order_need`).
- [x] Audited all current add-on call sites: profile initialization exists, but no scheduler calls `chooseActivity()` or dispatches decisions; documented this as a remaining autonomy integration gate.
- [x] Code/test-head Push run 51940204049 passed all three jobs: full B42.23 runtime/lifecycle/API fixture, changed-file Lua 5.1 syntax/regressions, and SmartZOptimizer Java 25 compile. The later commits are documentation/checklist-only.
- [x] Current documentation/checklist-head Push run 51940702061 passed the full B42.23 runtime/lifecycle/API job.
- [x] Documentation-head Push run 51940702061 passed all three jobs: B42.23 runtime/lifecycle/API, changed-file Lua 5.1 syntax, and SmartZOptimizer Java 25 compile.
- [ ] Verify needs and decisions persist correctly through save/quit/reload in a copied B42.23 save. Hygiene remains tracked but intentionally has no fake cleaning substitute; it requires a real shower/wash adapter.

Test correction note: the first routine-enabled run 51939638312 exposed an interaction in the affinity test because lunchtime correctly favors cooking. The affinity comparison was moved to the free-time block to isolate learned affinity from meal scheduling; the corrected combined suite passed in 51939865509.


## 78. Opt-in actor-owned Sim Life scheduler — 2026-12-26

- [x] Added `DualCompanionSimLifeScheduler.lua` as a separate add-on module; it does not import Viewpoint Chill or call Original `BridgeTask` / `Bridge.body` singleton handlers.
- [x] Bumped addon `modversion` and runtime `D.VERSION` from 0.6.12 to 0.6.13; lifecycle tests assert the new version.
- [x] Added a persistent per-Companion-2 `autonomyEnabled` profile flag, defaulting to false, with `SL.setAutonomy(2, true/false)` and `SL.isAutonomyEnabled(2)`.
- [x] Every scheduler update resolves slot 2 through Actor Registry and checks exact persistent ID, loaded state and generation before accessing actor context.
- [x] Integrated scheduler dispatch after the actor-owned TaskRuntime update and before Follow/Wait/Stay yields; an owned rest task retains the actor tick.
- [x] Added a bounded threat gate: at most 256 loaded-cell zombie-list entries, cached for at most 250 ms; unreadable/oversized lists and JNI getter failures fail closed; living same-floor threats within 8 tiles block/interrupt rest.
- [x] First adapter dispatches only `resting` through existing `SeatResolver.enqueueSitSeat(2, 5)`; Stay mode, opt-in, neutral action, no other task/move/combat/traversal are required to start.
- [x] Completed activity is recorded only after SeatResolver stand-up and exit cleanup succeeds; pending cleanup retains ownership and early exits are recorded as interrupted.
- [x] Rest scheduling requires the B42.23 in-game clock, is limited to bedtime (22:00–06:00) or critically low energy, and persists one completed rest per in-game night; regressions cover daytime, missing clock and actor-context recreation.
- [x] Regression tests cover opt-in, stale generation, Follow-mode rejection, daytime/missing-clock rejection, once-per-night persistence after context recreation, the production threat scanner's nearby-living-zombie detection, 256-entry cap and JNI-failure behavior, competing command, queued/active ownership, deferred TaskRuntime stand settlement, verified completion, threat interruption, radial toggle and disable.
- [x] Code/test head `21a6b3ae07c52d3b9092d2b5d449adaf2a52f0f7` passed all three Push CI jobs in run `51947960874`: changed-file Lua 5.1 syntax/regressions, Dual Companion B42.23 runtime/lifecycle/API fixture, and SmartZOptimizer Java 25 compile.
- [~] Chair rest and safe own-inventory eating are dispatched. Cooking/shared meals, food preparation/transfer, cleaning, shower/wash, bed sleep, hobbies, pet care and dialogue still have no autonomous adapters.
- [x] Added Companion 2 radial submenu Enable/Disable Sim Life autonomy action; menu label reflects the saved per-profile setting. Regression tests invoke both actions and verify persistence.
- [~] The threat gate conservatively treats all nearby living zombie-list actors other than the two companions as threats; integration with any additional Project A-Life/third-party threat index remains unverified.
- [ ] Verify chair Sit/Stand animation, threat interruption, path exit, resource lease release, and save/reload on a copied B42.23 save with the full mod stack enabled.
- [ ] Implement the remaining Sim Life task adapters only after exact source/API, actor ownership, resource lease, rollback, cancellation and postcondition audits.

This section adds 11 completed implementation/test items, 2 partial items and 2 remaining release/parity items to the previous 589/60/141 ledger. The updated strict checkbox ratio is bookkeeping only and is not feature parity or release readiness.


## 79. Nine-module declaration and helper-duplication audit — 2026-12-27

- [x] Re-scanned all nine core/runtime modules, including the new actor-owned eating adapter: 330 function declarations total.
- [x] No duplicate fully-qualified function declaration names occur within any individual module.
- [x] Repeated local helper names across module boundaries remain limited to eight groups: `finiteNumber`, `nowMs`, `add`, `finish`, `finite`, `clamp`, `cleanId`, and `actor`. The Eat adapter uses a unique `isEatInteger` helper; no new cross-module duplicate group was introduced.
- [~] Some helpers are intentionally not consolidated because their contracts differ: notably SimLife's `nowMs` has a tick/zero fallback while the scheduler's `nowMs` returns nil when no reliable clock exists; actor resolvers also enforce different identity/context contracts. The duplicate GameTime reader introduced during passive-needs work was removed so only the scheduler reads `getWorldAgeHours()`. A full semantic-equivalence/unused-code audit is still outstanding.
- [ ] Do not merge helpers solely to reduce repeated names; only consolidate after identical error, ownership, load-order and fallback semantics are proven with regression coverage.

The current 330 count includes 139 DualCompanion, 25 SimLife, 8 SimLifeScheduler, 23 Social, 48 TaskRuntime, 14 WorldCoordinator, 11 PoseController, 48 SeatResolver and 14 EatAdapter declarations. No new shared helper module was added.

## 80. Sim Life rest settlement hardening — 2026-12-27

- [x] Reproduced the latest PR CI failure from run 51949624592: lifecycle regression failed at the deferred stand-settlement assertion (line 3856); Lua syntax parsing itself passed.
- [x] Fixed the deferred scheduler settlement path so it preserves the settled activity/outcome before clearing transient state and returns a settled result instead of falling through into a new decision.
- [x] Reordered successful rest persistence so the activity outcome is recorded before the once-per-night marker is committed; a failed profile write is surfaced instead of silently treating the activity as complete.
- [x] Tightened the once-per-night guard: low energy no longer bypasses a rest already completed during the same in-game night.
- [x] Extended the regression to recreate the scheduler context with Energy still below 25 after a completed rest; a second rest must not be queued that night.
- [x] Bumped runtime/mod metadata and lifecycle version assertion to 0.6.14.
- [ ] Verify both Push and PR-event CI on head `939d8519224238903304b54c11dcfb2b678927d3`; runs `52065477273` and `52065481395` were queued at the time of this update.
- [ ] Verify the scheduler settlement and once-per-night behavior in a copied B42.23 save; CI fixtures do not establish live gameplay behavior.

Scope note: this is a narrow scheduler correctness fix. It does not add a new activity adapter or claim bed Lay/GetUp support.

## 81. Sim Life stand settlement and B42.23 bed-state gate — 2026-12-27

- [x] Re-audited the actual production call chain: `DualCompanionSimLifeScheduler -> SeatResolver.stand -> TaskRuntime.cancel -> finish`.
- [x] Found a concrete contract mismatch: `SeatResolver.stand()` can return `true` when cancellation was accepted but `activeJob.cleanupPending` still owns the actor and world lease. The scheduler previously interpreted that boolean as completed cleanup and could record rest too early.
- [x] Scheduler now re-resolves the exact slot-2 context after the stand request and requires `activeJob == nil`, `jobStatus == "cancelled"`, and `jobRevision > standRevisionBefore` before recording activity or persisting the completed-night marker.
- [x] The first stand reason is immutable while rollback is pending. A threat/mode/autonomy interruption cannot turn into a completed rest merely because the world becomes safe again during a later retry.
- [x] Regression tests now model the production accepted-but-pending return (`true` + `cleanupPending`), retain the active task/lease, and require the later TaskRuntime settlement revision before recording.
- [x] Regression tests cover threat interruption followed by a safe scan during pending cleanup; the final result must remain interrupted.
- [x] Added a source-level guard that prevents registering `layBed` / `getUpBed` until a verified IsoZombie-compatible engine transition exists.
- [x] Bumped runtime/mod metadata and lifecycle assertion to `0.6.15`.
- [ ] Verify Push and PR-event CI for the exact current head; do not reuse the previous 0.6.14 green run.
- [ ] Verify real chair stand animation, threat interruption and resource release in a copied B42.23 save with the full mod stack.
- [ ] Bed Lay/GetUp remains blocked: see the exact B42.23 bytecode evidence in SOURCE_REFERENCE_MAP. Do not substitute `setOnBed` / `setBed` accessors or Player-only state.

Scope: this fixes a real asynchronous TaskRuntime settlement bug in the existing chair-rest activity. It does not claim bed sleeping support or full Sim Life parity.

## 82. Companion 2 passive needs progression — v0.6.16

- [x] Added a GameTime world-age reader using `getWorldAgeHours()`; no Windows clock or Bridge tick fallback is used for needs.
- [x] Added bounded passive progression for energy, hunger, social, fun, and hygiene, with separate awake/resting energy rates.
- [x] Added persistent fractional drift so frequent actor updates do not round away sub-point changes.
- [x] Added 0–100 need bounds and cleared overflow at hard bounds to prevent hidden fractional debt.
- [x] Rebuilt the fractional-drift table from the known need catalog so hostile/obsolete keys cannot persist.
- [x] Added a 24-world-hour maximum catch-up window and baseline advancement after a large jump.
- [x] Added safe world-age rollback handling that resets baseline and fractional accumulators without reversing needs.
- [x] Added legacy-profile baseline initialization without retroactive drain.
- [x] Restricted the API to Companion 2; Companion 1's Original-owned profile remains unchanged.
- [x] Integrated progression into the existing actor scheduler only when opt-in autonomy is enabled; Follow mode advances profile state but does not dispatch autonomous activities.
- [x] Verified the resting energy rate is selected only from the existing `sitSeat` handler's confirmed `phase == "sitting"`.
- [x] Added deterministic regressions for fractional accumulation, awake decay, resting recovery, rollback, large-gap cap, invalid inputs, Companion 1 isolation, and scheduler integration.
- [x] Bumped addon and mod metadata to `0.6.16`.
- [x] Added exact B42.23 `GameTime` signature checks to runtime CI and documented the official API source.
- [ ] Verify Push and PR CI for the exact v0.6.16 head.
- [ ] Validate the selected need rates and persistence across save/reload in a copied B42.23 save with the user's full mod stack.

Scope: this adds profile-level needs progression. It does not implement food consumption, social interactions, hygiene actions, vanilla moodles, or the full Sim Life daily routine.

## 83. Companion 2 autonomous eating — v0.6.17 (2026-12-27)

- [x] Added a dedicated actor-owned `eatFood` handler registered after the existing TaskRuntime; no new queue or scheduler core was created.
- [x] Restricted the adapter to the exact loaded Companion 2 `IsoZombie` identity/generation; Companion 1 is rejected.
- [x] Scans only Companion 2's direct inventory item list with a bounded 512-item scan; no player/primary/ground/other-container access.
- [x] Captures primitive item ID + full type only, then re-resolves the exact item and verifies its container at validation, start and commit.
- [x] Rejects multi-count food stacks (`getCount() != 1`) so a single eating action cannot remove several stacked units.
- [x] Rejects drainable and multi-use foods (`IsDrainable()` or `getCurrentUses() > 1`) so the first slice cannot discard remaining portions.
- [x] Rejects rotten, raw meat, burnt, frozen, missing, moved, ambiguous, malformed and unreadable food; unavailable safety helpers fail closed.
- [x] Uses the actor-owned `Eat` bump animation and `ItemContainer:Remove(item)` only on the exact Companion 2 inventory; rejects `replaceOnUse` and hand-required foods until safe replacement handling exists. It does not call vanilla Eat/Stats or Original's singleton fallback.
- [x] Added one-shot commit protection before the irreversible engine call; cancellation before commit clears only the owned animation and leaves food untouched.
- [x] Restores the `BumpAnimFinished` animation latch on completion/cancellation and retains cleanup ownership if that setter fails.
- [x] Reuses the existing bounded `D.SimLifeSafety.threatSafe` scanner at Eat start and before commit, with its cache persisted in handler state; a new threat interrupts before item removal.
- [x] Added scheduler dispatch only when autonomy is enabled, mode is Stay, nearby threat scan is safe, actor can start, hunger is below 45 and safe own-inventory food exists.
- [x] Records the `eating` activity and +12 Sim Life profile hunger only after TaskRuntime confirms a newer settled `completed` revision.
- [x] Added regressions for unsafe-food filtering, slot-1 isolation, animation start, one-shot consumption, pre-commit cancellation, moved/missing food, and scheduler settlement.
- [x] Added exact B42.23 runtime API gates for IsoZombie inheritance, Eat, bump animation, actor inventory, ItemContainer item list and Food safety methods.
- [x] Updated README, source map, developer handoff, test plan, mod description and metadata to `0.6.17`.
- [~] Actual IsoZombie Eat animation and engine-side inventory/Nutrition/Stats effects still require copied-save gameplay verification.
- [~] Six-second game-age animation duration and +12 profile hunger recovery are initial tuning values; validate pacing against actual food nutrition and time acceleration.
- [~] Save/reload, chunk transitions and full compatibility stack (ZombieBuddy, Project A-Life, Viewpoint, TDDUP) remain unverified in game.
- [ ] Add cooking/preparation and shared-meal tasks only after their exact B42.23 world/inventory APIs and multi-actor ownership contracts are audited.
- [ ] Add nested bag/container food selection only with a stable recursive inventory identity and no duplicate/foreign ownership ambiguity.
- [ ] Add meal sharing/transfer only with explicit consent, actor-specific leases, cancellation, and postcondition verification.

Scope: this is safe autonomous eating from food already held directly by Companion 2. It is not cooking, shared meals, food preparation, inventory transfer, nested-container search, multiplayer, or release approval.



## 84. Eat animation ownership handoff hardening — 2026-12-28

- [x] Re-audited `ZZZ_DualCompanionEatAdapter.lua` cleanup against the actor-owned animation contract.
- [x] Fixed a foreign-animation takeover bug: when another controller replaces `Eat` with a different bump animation, cleanup no longer forces `BumpAnimFinished=true`. The adapter now leaves both the foreign bump animation and its completion latch untouched.
- [x] Added a regression that starts Eating, simulates another controller taking over with `ClimbFence` and `BumpAnimFinished=false`, cancels the Eat task, and asserts both foreign values remain unchanged and the food item remains in Companion 2 inventory.
- [x] Kept the existing owned-animation cleanup path unchanged: the adapter clears only its own `Eat` bump type and restores the completion latch only while it still owns that animation.
- [x] No new task kind, scheduler, queue, clock reader, inventory scanner, or shared helper was introduced.
- [ ] Verify Push and PR-event CI for the exact new head; do not infer success from the preceding v0.6.17 run.
- [~] The regression uses mocked B42.23 actor APIs. Confirm actual engine animation-variable interactions and concurrent controller takeover in a copied B42.23 save.
- [ ] Continue to keep Bed Lay/GetUp blocked until an IsoZombie-compatible engine transition is proven without coordinate writes or collision changes.


## 85. Foreign-animation test isolation and cooking source audit — 2026-12-28

- [x] Trace failed CI assertion to the exact lifecycle test and determine why the next Eat enqueue was refused.
- [x] Preserve the production idle guard; do not allow Eating to overwrite a foreign bump animation.
- [x] Add a negative regression asserting enqueue is refused while `ClimbFence` remains active and the queue is unchanged.
- [x] Restore the mock actor to idle through `setBumpType` and `setVariable` before the independent threat-interruption test.
- [x] Enumerate Original fallback task files and the primary Original repository tree; confirm no cooking/Shared Meal task source exists in either inspected tree.
- [x] Record exact Source blobs and the reason Cooking/Shared Meal must not be fabricated from Eat semantics.
- [ ] Verify fresh Push and PR CI on the new commit head; include Lua lifecycle and Java 25 build.
- [~] Cooking/Shared Meal adapter remains blocked pending a real B42.23 cooking execution reference and an audited inventory transaction.
- [~] The lifecycle tests remain mocked; copied-save in-game verification is still required for engine animation arbitration.


- [x] Audited primary Original `BridgeTask.applyEat` and `BridgeCare.consume` exact implementations; documented the distinction between inventory consumption and Sim Life profile-only hunger recovery.
- [x] Verified the autonomous Eat regression awards +12 profile hunger only after TaskRuntime reports completion and settlement (20 -> 32), while never invoking vanilla `body.Eat()`.
- [~] Drainable/fluid foods, `replaceOnUse` foods, and hand-required foods remain intentionally excluded pending an actor-owned transactional implementation.


- [x] Persist verified `animationStarted` state in the detached TaskRuntime job state; do not infer ownership from an empty bump type after a verified start.
- [x] Add regression for a foreign animation that has already cleared while its completion latch remains false; preserve the foreign latch during Eat rollback.
- [ ] Verify Push and PR CI on the new adapter/test head after this additional race regression.

## 2026-12-28 — BrushTeeth / WashSink source audit and next gate

- [x] Retrieved the primary Original BrushTeeth, WashSink, BridgeWash and BridgeTask source files and verified the fallback mirror blob SHAs match the primary source.
- [x] Identified the singleton task phase/queue/target dependencies in Original BrushTeeth and WashSink; recorded the exact hand, weapon, prop, redress, save-outfit, and cooldown side effects that must not be called for Companion 2.
- [x] Confirmed Original BrushTeeth checks sink water availability and sets a cooldown; it does not establish a water-consumption transaction. No invented water use was added.
- [x] Kept hygiene separate from cleaning and did not register an unsafe BrushTeeth/WashSink handler.
- [ ] Audit and bound `BridgeWash.waterList` / `spotNear` and B42.23 sink object identity before any adapter uses Original sink discovery.
- [ ] Implement Companion 2-owned BrushTeeth state, exact sink lease, bounded sink scan, path/arrival validation, hand snapshot/restore, bump-animation ownership, threat interruption, and profile-local 12-hour cooldown.
- [ ] Add failure-injection tests for stale sink, moved/removed sink, zero/tainted/unreadable water, missing toothbrush, foreign hand/animation takeover, cleanup retry, actor generation change, and concurrent Companion 1 sink ownership.
- [ ] Audit WashSink water/visual mutation and client/server persistence separately; do not reuse singleton `BridgeTask` or `BridgeWash.clean` until its transaction/rollback contract is actor-safe.

Recalculated against the complete file at branch head `b03eae998fb14d303b5ab1c68fa32928d6e6ca5a`: **696 done, 74 partial, 175 open (945 total; strict checked-box ratio 73.65%)**. This is a checkbox ratio only, not feature parity or release readiness. The sink-discovery code is not an end-to-end BrushTeeth or WashSink feature.


## 2026-12-28 — exact Original sink-discovery audit

- [x] Traced Original `BridgeWash.waterList` to its default radius 15 and recorded the 961-square upper grid footprint before object iteration.
- [x] Identified its single module-global body/key/tick/output cache and confirmed it is not per-actor state.
- [x] Traced `spotNear` and confirmed `BridgeMove.keepFar()` may replace the supplied body with `BridgeData.owner()`, invalidating Companion 2 stand-position ownership.
- [x] Traced Original `BridgeWash.clean` client water command and confirmed it addresses `BridgeData.owner()`; prohibited direct reuse from the secondary adapter.
- [ ] Implement a bounded Companion 2 sink scan with hard square/object/candidate caps and overflow-fail-closed semantics.
- [x] Implement secondary-body adjacent-square resolution using `AdjacentFreeTileFinder.Find(sinkSquare, exactCompanion2Body)`; verify same-floor one-tile adjacency and recheck exact sink identity after the finder call.
- [x] Read the Java class proxy's `Find` member under `pcall` instead of requiring the proxy itself to have Lua type `table`; this preserves compatibility with Kahlua Java proxy types.
- [ ] Verify the complete B42.23 stand-square/path lifecycle and implement actor-owned pathing plus arrival/during-path revalidation.
- [ ] Implement exact sink object identity, WorldCoordinator lease, arrival revalidation, water quality/amount checks, and cancellation-safe lease cleanup.
- [ ] Add regression tests for scan overflow, JNI failures, cache interference, primary-owner substitution, stale/moved sink, tainted/empty water, concurrent reservation, actor generation change, and cleanup retries.
- [ ] Implement and test actor-owned brush/hand/animation/cooldown transaction only after the discovery and path contracts are verified.

The four completed entries above are source-audit findings only; no BrushTeeth runtime feature is claimed.



## 2026-12-28 — CI verification for sink-audit documentation head

- [x] Verified current branch head `9c21bd6ff6be44be7b4f6cd8e53b1b4a3b11f9fe` against both workflow events.
- [x] Push workflow run `52247778702` completed successfully: Lua 5.1 changed-file parsing/regressions, Dual Companion B42.23 runtime/lifecycle/API fixture checks, and SmartZOptimizer Java 25 compile (3/3 jobs).
- [x] PR workflow run `52247787265` completed successfully with the same three gates (3/3 jobs).
- [~] These CI results validate syntax, mocked regressions, committed API fixtures and the separate Java build; they do not validate live game behavior, sink discovery, BrushTeeth, WashSink, or full mod-stack integration.
- [ ] Keep BrushTeeth/WashSink implementation gates open until actor-safe scan/path/lease/transaction code and failure-injection tests are committed and pass.


## 2026-12-28 — Companion 2 bounded sink discovery implementation slice

- [x] Added a dedicated `SinkDiscovery` module; did not add another scheduler, queue, task lifecycle, or cache.
- [x] Anchored the scan to the supplied Companion 2 body's own finite position and loaded current square.
- [x] Added strict radius validation (1–8; default 5) and a hard 289-square scan ceiling.
- [x] Added hard object caps: 128 objects per square, 4096 total enumerated objects, and 32 accepted candidates.
- [x] Made incomplete JNI/object-list reads and every cap overflow fail closed with no partial candidate list.
- [x] Excluded natural-water proxies and non-sink rank classes; only Original water-rank 3 sink/tap/bath/toilet objects with positive fluid and readable untainted-water state can qualify.
- [x] Revalidated exact object-to-square identity and generated a deterministic WorldCoordinator target key from square coordinates plus object index.
- [x] Avoided Original `BridgeWash.waterList` cache, `spotNear` owner substitution, `findBrushWater`, and all Original task/hand/cooldown/cleaning mutations.
- [x] Added standalone mocked regression tests for identity, scan bounds, tainted/empty/well/proxy filtering, enumeration exceptions, overflow and invalid radius.
- [x] Added Lua syntax/test invocation and sparse-checkout entries to the CI workflow.
- [ ] Run and pass both Push and PR CI on the exact new HEAD.
- [ ] Verify the exact B42.23 `AdjacentFreeTileFinder` / stand-square API contract for an IsoZombie actor; never substitute Companion 1.
- [ ] Implement actor-owned adjacent-tile selection, pathing, exact object/square revalidation, lease renewal/release and threat interruption.
- [ ] Implement transactional toothbrush hand snapshot/restore, bump animation ownership, sound cleanup, cancellation retries and profile-local cooldown.
- [ ] Add engine/API fixture checks and failure-injection tests for all path/lease/hand/animation/cleanup transitions.
- [~] This slice is discovery only. It is deliberately not registered as a BrushTeeth task and does not claim a completed hygiene feature.

Scope: the discovery helper is a bounded, fail-closed primitive only. It is not end-to-end BrushTeeth functionality, and no water is consumed by this slice.


## 2026-12-28 — latest sink discovery regression hardening

- [x] Require Companion 2's finite X/Y/Z position to agree with the exact loaded current-square coordinates before scanning.
- [x] Add a regression for body/current-square coordinate mismatch; the scan must fail closed.
- [x] Extend failure-injection coverage to unreadable taint state, candidate overflow, and aggregate object overflow across multiple squares.
- [ ] Verify the latest exact HEAD `134d30c185e2870027b66b279cb22fc3c88d72d4` on both Push and PR CI; earlier queued runs target older commits and do not validate this HEAD.
- [~] The new scanner and tests are committed, but CI has not yet completed. No live-game test or BrushTeeth task registration is claimed.


## 2026-12-28 — actor-owned adjacent sink position

- [x] Added `SinkDiscovery.resolveAdjacent(body, candidate)` using the exact Companion 2 body as the engine finder's actor argument.
- [x] Kept the Original `BridgeWash.spotNear` wrapper out of the call path, avoiding its optional `BridgeData.owner()` substitution.
- [x] Validated the returned stand square is a different tile, within one tile on X/Y, and on the sink's exact Z floor.
- [x] Revalidated sink object index and exact square identity after the engine finder returns.
- [x] Revalidated sink square coordinates against the scan coordinates before key creation and after adjacent resolution.
- [x] Added tests that assert the finder receives Companion 2, and reject different-floor and non-adjacent results.
- [ ] Add/verify exact B42.23 path behavior and implement lease-protected movement, arrival revalidation, and during-path sink/stand-square checks.
- [~] Adjacent resolution is implemented and mocked; live IsoZombie finder behavior still requires copied-save gameplay verification.

- [x] Added regression for a sink whose square coordinates change between discovery and adjacent resolution; stale candidate is rejected.


## 2026-12-28 — Brush Teeth task and Sim Life integration

- [x] Re-audit primary Original B42.23 BridgeTaskBrushTeeth, BridgeTask and BridgeWash source before porting behavior; record exact source blob SHAs and line references in SOURCE_REFERENCE_MAP_B42.23.md.
- [x] Add exact primitive-identity sink re-resolution for one square, object index and WorldCoordinator target key; do not persist Java userdata in TaskRuntime payload/state.
- [x] Reject feeding troughs in addition to tainted, empty, well, generic-fluid and natural-water proxy candidates.
- [x] Preserve bounded discovery caps and fail closed on JNI/list/quality/identity errors.
- [x] Keep adjacent-square lookup actor-owned: AdjacentFreeTileFinder receives the exact Companion 2 body; no BridgeData.owner substitution.
- [x] Pin the selected Java sink object wrapper in a bounded active-lease identity map (16 entries / 180-second TTL), separate from scan caching and never serialized into TaskRuntime payload/state.
- [x] Reject a replacement Java object that reuses the same square coordinates and object index while an active lease is bound.
- [x] Reject a duplicate bind for an already leased sink so a second enqueue cannot overwrite the first task's object reference or release its binding.
- [x] Scope each active sink object binding to a unique per-task token; reject stale-token resolution and make stale release a no-op against any newer binding.
- [~] Release active object bindings on validation/enqueue failure, completion and successful active cancellation; queued cancellation relies on the bounded TTL. Current-head CI is pending.
- [x] Reuse the existing TaskRuntime lease acquisition/renewal/release, WorldCoordinator, D.approachSecondary / D.stopSecondaryPath, and shared Sim Life threat scanner. No duplicate queue, scheduler, path controller or lease manager added.
- [~] Implement and register Companion 2 Brush Teeth handler with bounded recursive toothbrush lookup (512 total items / 64 containers / depth 4), exact sink validation, token-scoped path ownership, BrushTeeth animation ownership, primitive hand snapshot, conditional hand restoration, retry-safe cleanup, randomized 600–960 tick-equivalent duration, Original fast-forward multiplier semantics, and actor-bound sound. Automated regression and B42.23 API gates are passing on recent commits; latest full Push/PR CI and copied-save gameplay confirmation remain pending.
- [x] Add profile-local 12-world-hour cooldown storage (16-key cap) and brushing_teeth activity (+12 profile hygiene); independent completion commits, bounded retry logic, and current-head automated regressions are implemented. Copied-save gameplay remains pending.
- [x] Integrate low-hygiene scheduling when Companion 2 autonomy is explicitly enabled, mode is Stay, and the shared threat gate is safe; scheduler retains job ID/revision and delegates cancellation to TaskRuntime. Current-head scheduler regression CI passes; copied-save gameplay remains pending.
- [x] Do not consume sink water or toothbrush: Original BrushTeeth does neither; preserve its verified side-effect contract.
- [x] Split BrushTeeth completion into explicit brushing, restoring and committing phases; retries after animation cleanup do not require the BrushTeeth bump to remain active.
- [x] Track cooldown and hygiene commits independently, freeze the 12-hour cooldown expiry before first attempt, and bound transient profile-commit retries.
- [x] Make Sim Life activity commits idempotent with a task-token receipt stored in a bounded 32-entry profile map; repeated recordActivity calls for the same task cannot double-apply hygiene.
- [x] Claim secondary path ownership only after the shared controller reports a live moving route; actor-busy and no-route retry states do not trigger foreign path cancellation.
- [x] Pass the unique task token through shared secondary path acquisition and cleanup; reject active-route takeover and make stale-token/no-owner stop requests no-ops.
- [x] Make the exported secondary path stop API a strict no-op without an exact task token; test that unscoped callers cannot cancel a token-owned route.
- [x] Require Companion 2's current square to match the reserved adjacent stand square before BrushTeeth starts and while it runs; add a wrong-square rejection regression.
- [x] Add lifecycle regressions proving a foreign token cannot take over or stop an active route and a stale owner cannot stop a newer route after reacquisition.
- [x] Preserve task-owned path cleanup through path-update failure and deferred engine abort; add failure-injection tests for both retry paths.
- [x] Assert Seat approach, Bed cancellation, chair Sit approach, and chair exit-path calls propagate the exact TaskRuntime job ID as the shared PathFindBehavior2 ownership token; runtime/lifecycle regression passes on commit `238e78e95bad93580bf054a0ad9ab6e325ee0c49`.
- [x] Preserve an existing path owner token when a route re-request is deferred; test cancellation after re-request failure.
- [x] Add failure-injection regressions for cooldown failure, activity failure after cooldown success, retry completion, and path cancellation when the task never owned a route.
- [~] Add tests for exact object replacement, active binding TTL/token ownership, stale release after rebind, duplicate enqueue, queue rejection, validation failure, exact stand-square rejection, adapter start/update/completion, foreign animation preservation, partial hand setter rollback, delayed secondary restore with later foreign primary takeover, path cleanup retry/token isolation/deferred abort/re-request, threat interruption, Original enable flag, profile cooldown bounds, idempotent activity receipt replay/cap, randomized 600/960 tick bounds, 4x fast-forward timing, periodic sound restart, final sound-before-completion ordering, stop retry, and scheduler duplicate/cancel/settlement behavior. Latest full test result is not yet green.
- [x] Add CI syntax/runtime execution and exact B42.23 Java API-name gates for setPrimaryHandItem, setSecondaryHandItem, resetModelNextFrame and faceLocationF. Latest-head Push and PR-event workflows both pass.
- [x] Verify latest-head Push and PR CI both green, including exact B42.23 runtime API inspection (HEAD `fb9cab29709aec5f14c68578a375efae9b9fda22`; Push run `52328909432`; PR run `52328919589`; all 3 jobs passed in each run).
- [ ] Run copied-save in-game tests with the actual Original mod and Companion 2: find sink, walk to adjacent tile, verify brush animation/hand restoration, 12-hour cooldown, hygiene gain, threat interruption, mode change, save/load and chunk unload.
- [ ] Run full integration matrix with ZombieBuddy, Viewpoint, Project A-Life and TDDUP enabled; verify Companion 1 is unchanged and all NPC/A-Life systems remain active.
- [~] Implement bounded depth-first nested toothbrush search for Companion 2 (512 total items, 64 containers, depth 4) using the exact B42.23 `InventoryContainer.getInventory()` and `ItemContainer.getOutermostContainer()` APIs; mocked tests cover nested lookup, foreign-root rejection, overflow, nested equip and cancellation rollback. Actual in-game bag/hand behavior remains unverified.
- [x] Verify Original `BridgeSound.sfx(body, sound)` and `na_brushteeth.xml`; implement `NA_BrushTeeth1`–`4` playback/stopping through Companion 2's own emitter with per-task sound-handle ownership and retryable stop cleanup.
- [x] Match Original `Bridge.time` elapsed-tick calculation and `getGameTime():getTrueMultiplier()` [1,10] clamp from `BridgeTask.ffMult()`; match zero-based 180-tick sound timer; test 600/960 tick bounds, periodic restart, failed stop retry, and 4x fast-forward completion.
- [x] Add bounded recursive inventory traversal with aggregate item/container/depth caps; verify every nested item belongs to its enumerated container and its outermost container is Companion 2's root inventory.
- [x] Add nested inventory failure-injection regressions for nested lookup, foreign outermost owner, throwing `getInventory()`, cycle detection, total-item overflow, nested Brush Teeth validation/equip, and cancellation hand/animation rollback.
- [x] Verify exact B42.23 runtime signatures for `ItemContainer.getItems()`, `ItemContainer.getOutermostContainer()`, `ItemContainer.getFirstTypeRecurse(String)`, and `InventoryContainer.getInventory()` in the Java runtime CI gate (Push run 52327818847; PR run 52327827617).


## Current-head CI reconciliation — 2026-12-28

- [x] Re-fetched PR #46 and confirmed the tested branch head is `fb9cab29709aec5f14c68578a375efae9b9fda22`.
- [x] Push run `52328909432` completed successfully: all three jobs passed (Dual Companion B42.23 runtime/lifecycle/API checks, changed-PR Lua 5.1 syntax/regressions, and SmartZOptimizer Java 25 compile).
- [x] PR-event run `52328919589` completed successfully: the same three jobs passed.
- [x] Rechecked that the exact nested-inventory API guard and Seat/Bed path ownership assertions are included in the tested branch files.
- [~] CI green is automated evidence only. It does not close live B42.23 copied-save tests, full 35-kind task parity, combat execution, inventory/appearance parity, or full mod-stack integration.

## Scheduler reentrancy hardening — 2026-12-29

- [x] Wrapped the complete Sim Life actor decision/settlement pass in a per-actor reentrancy guard; nested callbacks cannot enqueue a second activity or mutate the scheduler's active task pointers concurrently.
- [x] Convert unexpected internal scheduler callback exceptions into a bounded failure result and always release the scheduler lock, allowing a later tick to recover.
- [x] Added regression coverage for nested update rejection, callback exception recovery, lock release, and subsequent tick acceptance.
- [~] This closes scheduler callback reentrancy at the Lua scheduler boundary; it does not replace TaskRuntime's separate callback guard or prove live engine callback ordering under the full mod stack.


## Scheduler actor-context lock hardening — 2026-12-29

- [x] Move Sim Life scheduler reentrancy ownership from the replaceable `context.simLifeScheduler` state table to the stable actor context. A callback that clears/replaces scheduler state can no longer bypass the active-tick lock by creating a new state table.
- [x] Protect error-string conversion with `pcall(tostring, error)`; malformed error objects cannot throw while the scheduler is trying to convert the original callback failure into a bounded result.
- [x] Add a regression where `advanceNeeds` clears the scheduler state and recursively invokes `updateActor`; nested update must still be rejected and the actor-context lock must clear after the outer call.
- [~] Current branch CI is required to validate the new regression on exact HEAD. This is a mocked Lua boundary test; live engine callback ordering and full-mod-stack integration remain unverified.


## Task Runtime hostile-error containment — 2026-12-29

- [x] Added one bounded `safeErrorText` helper to convert arbitrary callback error objects under `pcall(tostring, value)`, cap diagnostic text at 256 characters, and provide a fixed fallback if the object's `__tostring` metamethod throws.
- [x] Reused the helper across TaskRuntime callback, validation, coordinator, cancellation, and update exception reporting paths instead of duplicating ad-hoc unsafe conversions.
- [x] Added a Lua regression with an error object whose `__tostring` throws; the public `RT.update` boundary must return a bounded failure, run rollback, and release the exact lease without throwing to its caller.
- [~] New hostile-error regression awaits current-head Push and PR CI. This does not prove JNI callback or full-mod-stack behavior in the live game.

## Brush Teeth hostile-error containment — 2026-12-29

- [x] Added one bounded safeErrorText helper to the Brush Teeth adapter; arbitrary error objects are converted under pcall(tostring, value), diagnostics are capped at 256 characters, and hostile __tostring metamethods fall back to a fixed message.
- [x] Reused the helper across actor-state reads, inventory visitor exceptions, cooldown reads, task validation, profile cooldown/activity commits, and enqueue exceptions; no parallel per-call formatter was introduced.
- [x] Added a regression injecting an error object whose __tostring throws through Companion 2's actor-state getter; BA.enqueue must return a safe rejection without leaking an exception.
- [~] Current-head Push and PR CI must execute the new regression. This is a mocked Lua adapter boundary test; JNI behavior and full in-game mod-stack integration remain unverified.

## Brush Teeth enqueue ambiguity and sink-binding ownership — 2026-12-29

- [x] Corrected the adapter's enqueue settlement boundary: only an explicit `queued ~= true` result proves rejection and permits immediate release of the sink Java-object binding.
- [x] A `true` acceptance without a stable task ID now retains the binding until SinkDiscovery's bounded expiry; the adapter cannot safely cancel an accepted job without its ID.
- [x] An exception thrown by TaskRuntime after a possible post-commit enqueue is now treated as ambiguous and retains the binding rather than opening a concurrent same-sink race.
- [x] Added regressions for accepted-without-ID, simulated post-commit exception, and explicit queue-full rejection; tests assert exact-token binding retention/release behavior.
- [~] Automated mocked boundary coverage is added; live Java object lifecycle, TTL expiry under a running game, and full B42.23 mod-stack behavior still require in-game validation.

## Brush Teeth sink-binding release exception safety — 2026-12-29

- [x] Centralized exact-token sink-binding release in one adapter-local helper; the release API lookup and callback invocation are both protected, and arbitrary thrown values use the bounded safe error formatter.
- [x] Completion, rollback/cancel, state-less cancel, and explicit enqueue rejection now share the same guarded release boundary; malformed rollback payloads fail closed instead of dereferencing missing fields.
- [x] Added regressions for a throwing release callback and malformed cancel payload; failed release retains the exact binding until retry/expiry instead of leaking an exception or clearing ownership evidence.
- [~] Automated mocked callback tests are added; actual JNI-backed object binding, release retry timing, and full in-game mod-stack lifecycle remain unverified.

## Wash Sink task-family source audit — 2026-12-29

- [~] Audited `BridgeTaskWashSink.lua` and `BridgeWash.lua` against the bundled B42.23 source; mapped the shared task/route/animation state, water selection, cleaning side effects, and primary-player server command ownership.
- [x] Confirmed the existing Brush Teeth SinkDiscovery can be reused only for bounded sink identity/discovery concepts; it is not a wash executor and must not be mistaken for complete `washSink` support.
- [x] Blocked direct reuse of `BridgeWash.clean` for Companion 2: client water consumption is routed through `BridgeData.owner()`, inventory replacement and worn-item refresh have additional global side effects, and the Original function has no transaction token or rollback contract.
- [ ] Extract and test actor-owned wash planning, per-item reservation/transaction rollback, secondary-addressed water consumption, and profile completion before registering `washSink`.


## Sim Life scheduler actor-context identity hardening — 2026-12-29

- [x] Verify the scheduler's resolved actor record, the persistent ID returned by Registry.getContext, and context.identity all match the requested Companion 2 persistent ID.
- [x] Require the returned context identity to remain bound to slot 2 and the exact actor generation before needs progression, scheduler settlement, or new task dispatch can run.
- [x] Protect identity string conversion with pcall(tostring, ...); malformed values fail closed instead of escaping the scheduler boundary.
- [x] Add a regression that injects a context whose identity belongs to a different persistent ID and asserts that no task is enqueued and task revision remains unchanged.
- [~] Current-head CI and full runtime validation are pending. This test uses a mocked ActorRegistry; it does not prove JNI wrapper recreation or chunk reload behavior in the live game.


## Sim Life scheduler hostile-wrapper boundary hardening — 2026-12-29

- [x] Snapshot actor record fields (body, generation, persistent ID) under pcall before using them as scheduler authority.
- [x] Snapshot context.task and context.identity under pcall; reject unreadable/malformed context before scheduler state mutation.
- [x] Snapshot identity slot, generation, and persistent ID under pcall; hostile indexers fail closed with a bounded reason.
- [x] Add regression coverage for a context identity table with a throwing __index metamethod; assert no enqueue and no task revision mutation.
- [~] CI for this new commit and full live-game validation remain pending; mocked Lua regression is not a substitute for testing engine userdata wrappers in B42.23.


## Inventory / Equipment isolation audit — 2026-12-29

- [x] Fetch and inspect the exact B42.23 Original inventory, equipment, gear, fetch, loot and eat source files from the active PR branch; record blob SHAs and source line references in `INVENTORY_EXTRACTION_MAP_B42.23.md`.
- [x] Confirm that Original `BridgeInventory.isHers/roomVerdict/overflowDest`, `BridgeFetch.findItem`, `BridgeGear` attachment animation/persistence and `BridgeTask` loot/eat state are not safe Companion 2 APIs.
- [ ] Implement a bounded Companion-2-owned inventory scanner with exact root/outermost-container identity and generation checks.
- [ ] Implement token-scoped transient item wrapper binding and exact item/container leases using the existing TaskRuntime and WorldCoordinator; do not add a second lease manager.
- [ ] Implement one-item transfer between Companion 2-owned containers with precondition/postcondition verification and idempotent rollback.
- [ ] Add failure-injection regressions for stale/replaced wrappers, foreign ownership, duplicate item reservation, capacity change, callback exception, cancellation and generation invalidation.
- [ ] Audit and implement actor-local equipment/hand/attachment state separately; do not call Original BridgeGear singleton.
- [ ] Add copied-save B42.23 tests for inventory transfer, equipment, save/load, chunk reload and full mod-stack integration.
- [~] Inventory source audit is complete; no Inventory/Equipment gameplay parity is claimed until the above implementation and validation gates pass.


## Task Runtime actor-context hostile-wrapper hardening — 2026-12-29

- [x] Snapshot actor record body, persistent ID and generation inside a protected read boundary; a throwing record `__index` now fails closed.
- [x] Validate record identity and generation inside a protected operation so hostile value conversion cannot escape the TaskRuntime boundary.
- [x] Read the task and identity slots from the validated context using `rawget`; task/identity authority cannot be supplied or redirected by a context `__index` metamethod.
- [x] Read identity slot, generation and persistent ID from raw identity fields and reject missing/mismatched values before queue mutation.
- [x] Add regressions for throwing record indexers, generation mismatch, hostile identity indexer and context task supplied only through `__index`.
- [~] Current-head Push and PR CI must run the new regression. This is Lua-mocked boundary evidence only; actual Java wrapper invalidation and live full-stack runtime behavior remain unverified.


## Current-head regression repair — 2026-12-29

- [x] Reproduced the latest Dual Companion runtime CI failure from workflow run 52487008246: all lifecycle, social, coordinator, TaskRuntime, SinkDiscovery, Brush Teeth, cooldown and Lua syntax checks passed, but the scheduler Brush Teeth test failed at line 135 because the autonomy-disabled return reason did not match the documented/tested public result contract.
- [x] Corrected the scheduler's disabled-autonomy result to the stable contract string `autonomous Sim Life activity is disabled`; no scheduler behavior, queue mutation, profile mutation, or task ownership semantics were changed.
- [~] The fix is committed on the PR branch; a new current-HEAD workflow run must pass before this regression can be marked CI-verified.
- [ ] Continue inventory/equipment implementation beyond the completed source audit; no inventory transfer or equipment parity is claimed by this repair.


## Sim Life scheduler task recovery after state reset — 2026-12-29

- [x] Identified a second current-head CI regression after the first result-contract repair: when scheduler-local state is recreated while TaskRuntime still contains an actor-owned Brush Teeth task, the scheduler could fail to recognize the existing task and attempt a duplicate enqueue.
- [x] Added one shared bounded task-kind recovery helper over the existing actor-owned TaskRuntime active job and queue; no second queue, registry or task manager was introduced.
- [x] Recover a unique existing Brush Teeth task before making another hygiene decision; retain its exact task ID so normal mode/threat cancellation continues through TaskRuntime.
- [x] Apply the same duplicate-prevention recovery to Eat tasks.
- [x] Reject malformed task IDs and multiple same-kind tasks fail-closed instead of guessing which task to adopt.
- [x] Add regression coverage for ambiguous duplicate Brush Teeth tasks and assert no additional enqueue occurs.
- [~] New code and tests require current-HEAD Lua/runtime CI. Live scheduler-state recreation, save/load, and full-mod-stack callback ordering remain to be verified in B42.23.


## Current-head CI repair and inventory identity hardening — 2026-12-29

- [x] Inspected the failed current-head Dual Companion runtime job on HEAD `e0e2df29dceb8c264fb3ba2aa4a52eddbc448f9e`; the failing line 194 was a stale local test reference to the pre-reset scheduler table, not a runtime arithmetic defect.
- [x] Updated the scheduler integration regression to refresh its state handle after scheduler-state recreation and assert that the newly created state adopted the exact queued task ID and current revision baseline.
- [x] Reused the existing bounded Companion 2 inventory-tree traversal in the Brush Teeth adapter; no second recursive scanner, queue, registry, or lease manager was added.
- [x] Hardened that shared traversal to reject duplicate world item IDs even when the same item is represented by distinct Java wrappers. Ambiguous inventory graphs now fail closed before any caller can act on a possibly duplicated item.
- [x] Added a regression for duplicate item IDs across separate wrappers and adjusted the total-item-cap fixture to use distinct stable item IDs, preserving the intended 512-item aggregate-cap assertion.
- [x] Scheduler recovery and duplicate-item guard code/test head `2f4a289a5608d740f278f6c88fb834eecfe95557` passed all three Push and PR jobs (runs 3502 and 3503).
- [x] Implemented `BA.snapshotInventory(2)` with primitive-only output and actor identity/generation revalidation; later root-container and in-place context identity revalidation are tracked in the 2026-12-29 snapshot hardening section below.
- [ ] Implement token-scoped item/container transaction bindings and exact WorldCoordinator reservations before any inventory mutation.
- [ ] Implement and test one-item transfer between Companion 2-owned containers, including exact postcondition verification and idempotent rollback.
- [ ] Keep equipment/appearance/world loot separate until their independent actor ownership and rollback APIs are audited.
- [~] The current inventory improvement is scanner hardening only; it is not inventory transfer, loot, equipment, or full Original parity.


## Companion 2 read-only inventory snapshot foundation — 2026-12-29

- [x] Reused the existing bounded Brush Teeth inventory-tree walker as the sole scanner; no duplicate traversal implementation was added.
- [x] Added duplicate world-item-ID rejection across distinct wrappers, preventing ambiguous or duplicated inventory graphs from being exposed to callers.
- [x] Added `BA.snapshotInventory(2)` as a read-only primitive snapshot API. It verifies slot-2 persistent identity and generation before and after traversal and validates the raw actor-context identity.
- [x] Snapshot output contains only primitive actor identity and item ID/full-type records; no Java userdata is returned to callers or written into persistent state.
- [x] Added regression coverage for primitive-only snapshots and actor-generation changes during traversal, in addition to duplicate-wrapper identity rejection.
- [x] Inventory snapshot code/test head `74a6ea530a91e9af6fcf96bd5e1d7f193d94bbc7` passed all three Push and PR jobs (runs 3508 and 3509): changed-file Lua syntax, Dual Companion B42.23 runtime/lifecycle, and SmartZOptimizer Java 25 compile. The earlier scheduler test failure on HEAD `e0e2df29...` was a stale test-local state handle and is corrected.
- [ ] Add actor-local transient wrapper binding tokens and exact item/container leases through the existing TaskRuntime and WorldCoordinator.
- [ ] Implement one-item transfer between Companion 2-owned containers with source/destination postconditions, cancellation safety, and idempotent rollback.
- [ ] Add copied-save tests for inventory transfer, container replacement, chunk reload, save/load, and full mod-stack behavior.
- [~] Read-only inspection is a foundation only; it does not constitute item transfer, looting, equipment, appearance, or Original inventory parity.


## Inventory snapshot root/context race hardening — 2026-12-29

- [x] Captured the Companion 2 root ItemContainer before the bounded tree walk and required the traversal to begin against that exact container reference.
- [x] Re-read the root ItemContainer after traversal and reject the snapshot if the actor still has the same generation but its inventory root was replaced or became unreadable.
- [x] Revalidate the raw slot/persistent-ID/generation identity fields inside the same actor-context table after traversal; checking only the Registry tuple and context table pointer was insufficient.
- [x] Added regressions for root ItemContainer replacement with unchanged actor generation and in-place context identity mutation.
- [x] CI exposed an implementation mistake in the first root revalidation attempt: `inventoryOf` returns the root record as its first value and an error as its second value. Corrected the caller to inspect the first return value and reran the complete code head successfully on both CI events (3524/3525).
- [~] An additional regression for root replacement specifically between initial capture and traversal was added on code/test head `30cf6e900c29bd533b7252cc407dec10df3036d3`; its Push/PR CI is still running.
- [x] Code head `0cd85d37459ddb666d438b598edd79ca819d3750` passed all three Push jobs in run 3524 and all three PR-event jobs in run 3525: Dual Companion B42.23 runtime/lifecycle, changed-file Lua syntax, and SmartZOptimizer Java 25 compile.
- [~] This remains a bounded read-only snapshot. It does not reserve item/container identities, move items, or implement rollback.


## Latest checklist reconciliation — 2026-12-29

- Done: 794
- Partial: 95
- Open: 191
- Total: 1080
- Strict Done ratio: 73.52%
- Weighted ratio (Partial = 0.5): 77.92%

These are checklist ratios only, not feature parity or live-game validation percentages.
## Exact Companion 2 item reservation foundation — 2026-12-29

- [x] Add exact item-instance reservation through the existing WorldCoordinator; resource identity is `inventory-item:<persistentId>:<itemId>`.
- [x] Reuse the single bounded inventory-tree scanner and verify actor slot, persistent ID, generation, context identity, root container, item ID, full type and current container before/after lease acquisition.
- [x] Keep item/container Java wrappers only in a bounded module-local transient binding table (32 entries); return only primitive reservation identity and handle.
- [x] Require exact owner/task/lease token and current actor generation for release; reject stale-generation and duplicate release attempts.
- [x] Add regression coverage for successful reservation, same-item contention, no source-item mutation, stale actor release, exact release and repeated release.
- [~] Current-head CI must pass before this reservation slice is marked automated-test verified; live Java wrapper/chunk behavior remains unverified.
- [ ] Add exact destination-container and gear-slot reservations using stable actor-scoped identities.
- [ ] Implement one-item transfer with exact source/destination postconditions, idempotent rollback and failure-injection tests.

**Do not overstate this slice:** item reservation is not item transfer, equipment, loot, attachment or appearance parity. The earlier 794/95/191 ledger is the last complete recount before these additions; recalculate after current-head CI.
- [x] Revalidate the exact root `ItemContainer` again after lease acquisition; if it changes during the acquisition callback, reject the reservation and release the exact newly acquired lease.
- [x] Add a failure-injection regression for root replacement during lease acquisition and verify that no lease remains reserved.
- [x] Correct the stale-generation regression to assert the stable identity-failure category rather than overfitting one diagnostic phrase.

Recount after this slice: 802 done, 96 partial, 193 open (1,091 total); strict checkbox ratio 73.51%, weighted ratio (partial = 0.5) 77.91%. This is checklist bookkeeping only, not feature parity. Current-head CI is still pending.
- [x] Prune expired transient Java wrapper bindings only after the existing WorldCoordinator confirms the exact item resource is no longer reserved; retain bindings when coordinator state is unreadable.
- [x] Add expiry/reuse regression: after a lease expires, a new task can reserve the item, and the old handle cannot release the new task's lease.

Recount after expiry hardening: 804 done, 96 partial, 193 open (1,093 total); strict checkbox ratio 73.56%, weighted ratio (partial = 0.5) 77.95%. Checklist ratios are not feature parity or release readiness; current-head CI remains pending.

## Destination-container reservation and conflict hardening — 2026-12-30

- [x] Add `BA.reserveContainer` for Companion 2 root inventory and exact nested `InventoryContainer` destinations; no transfer or mutation occurs.
- [x] Reuse the one existing bounded inventory walker, Registry identity resolver, WorldCoordinator and shared transient-binding cleanup/count helpers.
- [x] Make nested-container reservation share the owning bag's item resource key, preventing a concurrent task from moving a bag while another task reserves its contents.
- [x] Add regressions for root/nested destination reservation, duplicate same-task binding, competing tasks, bag-vs-container conflict, root replacement during lease acquisition, no item mutation and exact-token release.
- [~] Current-head Push/PR CI and live B42.23 wrapper/chunk behavior remain to be verified.
- [ ] Implement the exact B42.23 actor-scoped transfer action only after verifying its constructor, timed-action queue, Java transaction and cancellation/rollback semantics from current source/runtime.
- [ ] Add source/destination container postconditions, one-item transfer, failure injection, idempotent rollback and save/chunk reload tests.

**B42.23 source guard:** PZ Codex 42.23.0 `ItemContainer` API lists `AddItem(InventoryItem)` and `Remove(InventoryItem)` (https://pzcodex.com/game-api/zombie.inventory.ItemContainer); B42.23 `ISBaseTimedAction` lifecycle is documented at https://pzcodex.com/game-api/lua-class/ISBaseTimedAction. These API references alone are not proof of safe transfer semantics. The 42.20.3 `ISInventoryTransferAction` reference is not treated as authoritative for B42.23; direct `Remove/AddItem` mutation is not implemented.

Reconciled checkbox counts after this section: 809 done, 98 partial, 195 open (1,102 total); strict Done ratio 73.41%; weighted ratio (Partial=0.5) 77.86%. These ratios measure checklist entries, not feature parity or live-game release readiness.

## Live reservation revalidation — 2026-12-30

- [x] Add `BA.validateInventoryReservation` with exact actor generation/context, root container, item/container identity, and WorldCoordinator owner/task/expiry/token checks; return primitive metadata only.
- [x] Re-resolve current item wrappers through the one bounded scanner and reject changed source containers, stale generations, expired leases, mismatched tokens and replaced nested child containers.
- [x] Final reservation/validation code-test head `c2f58157d938ed497393a4698008795fc3502c79` passed all 3 Push jobs in run `52579067931` and all 3 PR-event jobs in run `52579077491`: Lua 5.1 syntax/regressions, Dual Companion B42.23 runtime/lifecycle, and SmartZOptimizer Java 25 compile.

Updated checklist reconciliation: 811 done, 99 partial, 195 open (1,105 total); strict Done ratio 73.39%; weighted ratio (Partial=0.5) 77.87%. This is checklist bookkeeping, not overall feature completion or release readiness.

- [x] Fix CI-discovered omission of `leaseToken` in root/nested destination transient bindings; live reservation validation now verifies the exact WorldCoordinator token for both item and container handles.
- [x] Audit active B42.23 `BridgeGear`, `BridgeEquip`, `BridgeFetch`, and `BridgeTask` source refs; confirmed primary-body, singleton gear-animation, global attachment, player transfer-queue and primary save-outfit blockers for Companion 2.
- [x] Add actor-scoped `BA.reserveGearSlot` on an existing exact item handle, using `BridgeGear.canAttach` and body-explicit `BridgeGear.slotsFor` as read-only discovery; no Original attach/detach/save/animation mutation is reused.
- [x] Require exact gear location/type/provider match, empty actor attachment slot, item not already model-attached, and a gear lease whose expiry fits within the item lease.
- [x] Extend reservation validation/release/expiry cleanup to cover both item and gear leases with exact owner/task/token checks and retryable cleanup after release failure.
- [x] Add gear-slot regressions for contention, occupied slot, already-attached item, post-acquire cleanup failure/retry, expiry and reacquisition; final head `723d6dcd3e18a1c264e6985f90ae01308d9fe248` passed Push run `52581536362` and PR run `52581552128`, 3/3 jobs each.
- [~] Actual B42.23 attach/detach, hand-state, model-attachment, animation, outfit persistence and save/load behavior remain unimplemented/unverified; this is reservation-only.
- [~] Real in-game B42.23 Java-wrapper invalidation, chunk replacement, save/load, and full ZombieBuddy + Viewpoint + Project A-Life + TDDUP stack behavior remain unverified; mocked CI is not a live-game substitute.

## Final inventory reservation slice reconciliation — 2026-12-30

- Done: 818
- Partial: 100
- Open: 195
- Total: 1,113
- Strict Done ratio: 73.50%
- Weighted ratio (Partial = 0.5): 77.99%

These are checklist checkbox ratios only. The overall dual-companion feature parity remains substantially lower; inventory mutation/rollback, equipment, combat execution, appearance parity and full task-family parity remain open.

## Stale inventory reservation binding hardening — 2026-12-30

- [x] Changed transient-binding pruning to compare the exact coordinator owner, task ID, lease token, finite expiry and current monotonic time; a replacement lease held by another task no longer keeps an obsolete Java wrapper alive.
- [x] When an item lease is lost but the same binding still owns a gear-slot lease, cleanup releases only that exact gear token; unreadable coordinator state retains the binding for safe retry.
- [x] Added a capacity regression that fills all 32 transient item bindings, replaces all 32 leases with newer foreign owner/task/token leases, then verifies the next valid reservation succeeds without releasing any foreign lease.
- [x] Prior stale-binding hardening passed current-head PR and Push CI run `52704444206` / `52704437747` (3/3 jobs each).
- [ ] Implement actual actor-scoped item transfer, source/destination postconditions, cancellation-safe rollback, and save/chunk-reload recovery. Reservation APIs remain non-mutating foundations.
- [ ] Verify in a copied B42.23 save with the complete mod stack; mocked CI cannot prove Java wrapper and engine timed-action behavior.



Checklist recount after this section (all literal checkbox entries in this file):
- Done: 821
- Partial: 101
- Open: 197
- Total: 1,119
- Strict Done ratio: 73.37%
- Weighted ratio (Partial = 0.5): 77.88%

These percentages describe checklist bookkeeping only. They do not represent feature parity, transfer completion, or live-game readiness.

## Coordinator-read failure regression and transfer source trace — 2026-12-30

- [x] Added a failure-injection regression where `WorldCoordinator.isReserved` throws while all 32 transient item bindings are occupied; the adapter must fail closed, retain unresolved bindings, and reject the 33rd reservation rather than discard state it cannot prove expired.
- [x] CI for the coordinator-read failure / transient-binding saturation regression passed on current head `80ab002f9c0f0eb4176a09f198d621d627199d95`: Push run `52715084369` and PR run `52715095063`, both with all 3/3 jobs successful. The Brush Teeth adapter regression is in `tests/lua/test_dual_companion_brush_adapter.lua` (blob `5132e2a418fbe3932561a31abe1fc4a2f4b0c431`); adapter implementation is `ZZZ_DualCompanionZZBrushAdapter.lua` (blob `07523a6288795d652e6c95eae33117ce36d917ff`).
- [x] Traced the exact Original B42.23 `BridgeTransferAction` lifecycle in `BridgeInventory.lua` blob `72835b1c7205639cd44c9a2609d1523484b4bcb9` (lines 5060–5354); documented why its `Bridge.body`, global transfer state, Bridge command handshake and primary save-outfit path cannot be reused by Companion 2.
- [ ] Obtain and verify exact B42.23 vanilla `ISInventoryTransferAction` runtime/source semantics before implementing item mutation. B42.22 public mirror is not an acceptable substitute.
- [ ] Implement actor-scoped transfer begin/commit, source/destination postconditions and idempotent rollback only after that runtime contract is established.

## Persistent lease cleanup failure regression — 2026-12-30

- [x] Inject persistent coordinator release exceptions on nested destination reservation after a root inventory replacement.
- [x] Assert both bounded release attempts fail without discarding the exact lease ownership.
- [x] Restore coordinator release, advance beyond the lease TTL, and verify the existing coordinator prune path clears the lease and permits a fresh destination reservation.
- [x] Added a combined repeated coordinator-read-failure / 32-binding saturation regression: four consecutive reservation attempts fail closed while all 32 unresolved foreign lease bindings remain intact. Test blob: `eebb7e72f4cb5ec29fba10e77cbde4d94cca2af6`.
- [ ] Live B42.23 Java-wrapper and save/chunk replacement validation remains open.

## Latest verification update — 2026-12-30

- [x] CI for the checklist reconciliation commit `71f991639a1c7fc4b0712ee30476aca769c87813` passed: run `52730054893`, all 3/3 jobs successful.
- [x] Repeated coordinator-read-failure regression and all changed Lua files passed on commit `17f5be56aa0ea462f17aebcd8b4b414db5e85945`: run `52753264068`, all 3/3 jobs successful (B42.23 Dual Companion lifecycle/runtime, Lua 5.1 changed-file syntax/regressions, Java 25 compile).

## Current literal checkbox recount

- Done: 831
- Partial: 100
- Open: 200
- Total: 1131
- Strict Done ratio: 73.47%
- Weighted ratio (Partial = 0.5): 77.90%

These are literal checklist checkbox counts only, not feature parity or live-game readiness.
