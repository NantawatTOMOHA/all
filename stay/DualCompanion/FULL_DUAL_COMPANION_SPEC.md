# Dual Companion — Full Two-NPC Architecture and Acceptance Contract

## Normative dependency and integration roles

Follow [`DEPENDENCY_AND_INTEGRATION_CONTRACT_B42.23.md`](DEPENDENCY_AND_INTEGRATION_CONTRACT_B42.23.md) as the single source of truth: Stay With Me Original (`Bridge`) is the Main Mod and Required Dependency; Dual Companion is an Add-on / Extension; Viewpoint Stay With Me: Sim Life is a development-time reference only; Lifestyle: Hobbies and Lean & Lie are optional integrations; Project A-Life, ZombieBuddy, and TDDUP are compatibility targets, not dependencies. The addon must operate without optional integrations and must preserve all compatibility-target systems. Do not add reference/optional/compatibility projects to `require=`.

Status: design contract for the full release. The current v0.5.6 branch is still an experimental second follower with partial actor-owned foundations and does not satisfy this contract.

## User-visible outcome

The game must start with exactly two independently configured Stay With Me companions in a single-player world. Both retain the original Stay With Me feature set, but neither borrows the other's runtime state. They can be assigned different activities, perform them concurrently when safe, speak to one another, and participate in a three-person relationship/dialogue system with the player.

This addon must not replace or patch the original mod's files in place. It must not disable zombies, NPC AI, collision, or existing world systems.

## 1. Independent startup and identity

- Extend the pre-game companion creation flow so the player can configure Companion 1 and Companion 2 separately before loading the save.
- Each slot owns name, gender/presentation, appearance preset, spawn scenario/location, starting equipment, and relationship starting profile.
- The player can enable either one or both slots; the requested default for this project is two companions.
- Spawn both through validated, independent creation transactions. A failed second spawn must roll back only the second creation and leave the first body and player state intact.
- Persist each companion by stable persistent identity, never by list order, Java wrapper identity, outfit appearance, or a generic NPC marker.
- Migrate the existing v0.5.x single-secondary save fields without resetting the original Stay With Me companion or the user's world.

## 2. Per-companion runtime boundary

Each companion requires its own controller instance keyed by persistent body ID. The context owns, at minimum:

- lifecycle/spawn and recovery
- mode, follow target, movement/path and formation
- threat scan, target selection, combat state, weapon/ammunition and cooldowns
- job queue, active job, job-specific progress and cancellation
- inventory snapshot, equipment, transfer reservations and loot policy
- appearance profile and persistence
- traversal/action state
- health, stamina, needs and autonomous routines
- speech queue, speaker identity, cooldown and social state

The primary companion's existing controller must remain the primary's controller. The secondary must not invoke stock methods that implicitly read or mutate the primary singleton. No swapping `Bridge.body`, `Bridge.target`, `Bridge.mode`, `BridgeTask`, `BridgeFight`, or other singleton globals around an update.

A compatibility facade may expose a current context only if all reads/writes are scoped, exception-safe, non-reentrant, and proven not to leak between nested callbacks. Prefer explicit context parameters and per-instance controller objects over a mutable global "current companion".

## 3. Shared world coordinator — no duplicate work or contention

Per-companion autonomy is independent; world resources are coordinated:

- Use a reservation/lease registry keyed by stable world target identity (square coordinates + floor + object/container identity where available).
- Before a job starts, atomically claim its target. The other companion must select a different job/target or wait.
- Leases have owner ID, task ID, acquisition tick, expiry, and cancellation/recovery behavior. Expired leases are released after chunk unload, death, save/load, or failed action.
- Containers/items use item identity and transfer reservations to prevent both companions taking the same item or writing overlapping inventory state.
- Avoid double-cleaning, double-harvesting, duplicate chopping, repeated door/window toggles, and both companions occupying the same work tile.
- Arbitration must not serialize all activity: two companions may work simultaneously on different safe targets.
- If a task intrinsically requires exclusive access, only one may own it; if a task is independent, both can execute concurrently.
- Each companion has independent priorities and user commands. The coordinator arbitrates conflicts without silently replacing either companion's selected task.

## 4. Preserve Stay With Me feature parity

Build a parity inventory from the current upstream mod before implementation. It must include, at minimum:

- follow/wait/home/rest and call/recovery
- melee combat, target selection, threat response, weapon handling and stamina
- first aid and health communication
- all supported jobs and home chores
- inventory, looting, transfers, equipment and attachments
- appearance editor, saved looks, outfit application
- doors, windows, fences, ladders and other supported traversal
- needs, downtime, hygiene, exercise, sitting and sleep behavior
- settings, radial/context menus, key/controller support
- relationship progression, talk actions, animations and speech settings

Each parity row must identify its source subsystem, context-owned state, world-shared dependencies, independent test, and regression test. No feature may be marked complete merely because a context table or menu item exists.

## 5. Two-NPC conversation and triadic relationship model

There are three pairwise relationship edges, not one shared scalar:

- Player ↔ Companion 1
- Player ↔ Companion 2
- Companion 1 ↔ Companion 2

Each edge stores independent, bounded dimensions such as trust, friendship, affection/romance, respect, conflict/tension, and jealousy. Values are directional where appropriate; a companion's feelings about another need not be identical to the other's.

Relationship changes must come from observable events (conversation, gifts, cooperation, rescue, betrayal, neglect, conflict, shared danger, boundaries/consent). Repeated identical actions are rate-limited and daily caps prevent exploit loops. Values and event history are saved per stable identity pair.

Dialogue features:
- Companion 1 and Companion 2 can initiate and answer conversations without player input.
- A turn queue prevents their speech lines from overwriting one another; speakers are rendered on the actual speaking body, not always on `Bridge.body`.
- Dialogue selection considers all three pairwise edges, current mood/needs, recent events, proximity, danger/combat, cooldown, and prior lines.
- Three-person scenes can address the player, Companion 1, and Companion 2 together. The dialogue must reflect both player relationships and the companion-to-companion relationship.
- Friendship, romance, tension, jealousy, reconciliation, boundaries and consent have separate gates. No romantic/physical scene is inferred solely from friendship.
- The system supports neutral, friendly, supportive, disagreement, jealousy, reconciliation and relationship milestone scenes, with cooldowns and repetition avoidance.
- Dialogue can be disabled or quieted per companion without disabling AI or relationship simulation.

## 6. Save format and compatibility

- Store a versioned root record with two companion records and a relationship graph keyed by stable identity pair.
- Migrate the v0.5.x secondary identity, mode, and formation fields once, preserving the current companion and existing save.
- Save/load is transactional: corrupt or partial Companion 2 data must not invalidate Companion 1 or the world save.
- Chunk unload/reload and Java wrapper recreation must restore the same controller, queue, reservations, equipment and relationship state.
- Multiplayer must remain explicitly unsupported until a separate ownership/authority model exists; fail closed rather than partially enabling it.

## 7. Required automated and in-game validation

Automated:
- two independent spawn/configuration records and rollback
- primary/secondary state isolation under nested updates and thrown errors
- independent combat target, cooldown, weapon, and damage decisions
- independent task queues plus exclusive-resource arbitration and concurrent non-conflicting jobs
- inventory/equipment transaction isolation and duplicate item prevention
- appearance save/apply isolation
- traversal action ownership and interruption/recovery
- three pairwise relationship edges, directional changes, caps, consent gates and save migration
- speaker-correct NPC-to-NPC and three-person dialogue queue, cooldown and duplicate suppression
- reload, chunk transition, death/removal, missing-body recovery and corrupt-secondary save handling

In-game:
- test on a copied save with the user's real B42.23 mod stack
- both companions follow, wait, separate, regroup, fight, loot, equip, heal, do chores and traverse independently
- assign different simultaneous jobs and verify no duplicated target/object/item
- save/reload and chunk transitions
- verify ZombieBuddy, Viewpoint, Project A-Life and existing NPC behavior remain active
- profile CPU cost with two companions and high zombie populations

## Release gate

Do not merge or call the project complete until the parity inventory is implemented, all automated checks pass, and the full in-game matrix passes on a backed-up B42.23 save. The current v0.5.6 movement and actor-owned job-lifecycle foundations are still prototypes; no upstream task handler is registered, and they are not evidence of full Stay With Me parity.
