# Inventory / Equipment Extraction Map — Stay With Me Dual Companion (B42.23)

**Status:** exact B42.23 source audit, bounded read-only Companion 2 inventory snapshot foundation, and transaction design. Item transfer and Equipment parity are not implemented or claimed.
**Audited branch:** `feature/stay-with-me-dual-companion-b42-23`
**Target runtime:** Project Zomboid B42.23, Stay With Me Original `Bridge` package `0.7.8.1`.
**Rule:** Companion 2 must never call a primary-bound helper merely because it accepts a body argument.

## 1. Exact upstream source references fetched from this repository branch

| Source | Blob SHA | Relevant symbols / lines | Finding |
|---|---|---|---|
| `stay/Bridge/common/media/lua/client/inventory/BridgeInventory.lua` | `72835b1c7205639cd44c9a2609d1523484b4bcb9` | `body()`; `wornBags(b)` ~1558; `isHers(container)` ~1786; `roomVerdict(container,...)` ~2371; `overflowDest(b,...)` ~2468 | Several helpers accept a body but internally resolve the primary through `Bridge.body`; `isHers` and `roomVerdict` are not Companion-2-safe. `wornBags(b)` is body-explicit but caches a single body/list and must be checked for invalidation before reuse. |
| `stay/Bridge/common/media/lua/client/inventory/BridgeEquip.lua` | `6631333cfcf18049a5bf02deb8760ef0ad0c1686` | `her()`; equipment panel and model callbacks | UI/controller is primary-bound; do not instantiate or call as a second actor controller. It is not an item transaction API. |
| `stay/Bridge/common/media/lua/client/inventory/BridgeGear.lua` | `975eb61a73d31a8c44bf491e6028e2a93bf8d4ce` | `BridgeGear.animBody/animBump/animUntil`; `attachSlot(b,item,slot)` ~286; `attachTo` ~334; `detach` ~371; `attachOnHerTo` ~463 | Despite body parameters, the animation owner is a global singleton; attachment tracking and look persistence are global. `attachSlot` can move an item between containers and clear hand slots. Not safe to reuse without extracting per-actor state and transactional rollback. |
| `stay/Bridge/common/media/lua/client/inventory/BridgeFetch.lua` | `bcc06f63a69432cc907937231708697530625ae3` | `BridgeFetch.findItem` ~665; `findAmmo` ~745 | Fetch is anchored to `Bridge.body`, home caches, and global caches. It cannot be treated as an actor-local inventory search. |
| `stay/Bridge/common/media/lua/client/work/tasks/BridgeTaskLootArea.lua` | `fecd8fcf62f125963a6b05ba8647527e58290781` | `lootDests(body)`; `lootDestsCached(body)`; `lootDestFor`; `transferTime`; `lootItems(body,target)` | Destination discovery accepts a body, but filtering, capacity and transfer paths delegate to primary-bound `BridgeInventory` helpers and singleton `BridgeTask` state. |
| `stay/Bridge/common/media/lua/client/work/tasks/BridgeTaskEat.lua` | `6bfa91fd1e22ac7be3c71a24e8b216ee518203ed` | `eatPick(body)`; `eatFetchTarget(body,item)`; `BridgeTask.kinds.eat.update(body)` | Eating uses shared task phase and loot-pending state, calls `BridgeData.owner()` for overflow destination, and depends on the primary task/route pipeline. Do not reuse directly. |

## 2. Confirmed blockers

1. **Primary ownership fallback:** `BridgeInventory.body()` returns `Bridge.body`. `isHers`, `roomVerdict`, and `overflowDest` therefore cannot prove Companion 2 ownership.
2. **Global equipment animation:** `BridgeGear.animBody`, `animBump`, and `animUntil` allow one actor's tick to overwrite or clear another actor's gear animation.
3. **Global attachment / appearance writes:** `BridgeGear.attached`, `saveLook()`, and the upstream `BridgeData` appearance/store path are not a per-actor transaction boundary.
4. **Asynchronous transfer state:** Original loot/eat paths depend on singleton `BridgeTask` fields such as pending item/action/source and route state. A body argument does not isolate those fields.
5. **Capacity and bag caching:** capacity, worn-bag discovery and inventory UI helpers include global caches/settings or primary assumptions. Reusing them without an actor-explicit audit can select the wrong container.
6. **Irreversible side effects:** moving an item, equipping it, attaching it to the model, changing hand slots, and persisting a look are distinct effects. A single boolean return cannot prove all of them committed.

## 3. Required Companion 2 architecture

Do not edit Original files and do not swap `Bridge.body`, `Bridge.store`, `BridgeInventory`, `BridgeGear`, or `BridgeTask` globals.

Build the adapter on existing infrastructure:

- `D.Registry`: resolve slot 2 and snapshot persistent ID + generation before every operation.
- `D.TaskRuntime`: queue, cancellation, timeout, rollback retry and exact task token.
- `D.WorldCoordinator`: exclusive item/container/gear-slot reservations. Different items and non-conflicting slots remain concurrent.
- `D.SimLife`: profile-level decisions only; never use it as an inventory ownership authority.
- A new actor-owned inventory adapter may keep bounded transient Java wrapper references in a token-scoped weak/TTL binding map, like the existing sink binding pattern. Persist only primitive stable IDs and transaction phase in task state; never serialize Java userdata.

### Transaction phases

1. **Resolve:** verify actor identity/generation and exact Companion 2 root inventory.
2. **Discover:** bounded depth-first scan of own root and nested containers; cap total items, containers and depth; reject cycles, unreadable wrappers, duplicate object IDs and foreign outermost containers.
3. **Reserve:** acquire exact item + destination-container + equipment-slot leases before side effects. Never reserve only a display name or item type.
4. **Snapshot:** record primitive preconditions: item ID/full type, source container identity, destination identity, hand/worn slot state and actor generation. Keep wrapper references only in a bounded token-scoped transient map.
5. **Apply:** perform one actor-explicit operation at a time. Verify the item left the exact source and entered the exact destination, or verify the exact equipment/hand postcondition.
6. **Commit:** mark completion only after all postconditions pass. Persist actor-local profile/appearance data only through a separately audited actor-keyed API.
7. **Rollback:** on exception, generation change, cancellation or failed postcondition, restore only if the current item still matches the transaction's exact identity and has not been legitimately moved by another owner. Never overwrite a foreign later action.
8. **Release:** release only matching owner/task/token leases after rollback or commit has settled. Ambiguous enqueue or post-commit exceptions retain binding until exact settlement or bounded expiry.

### Initial safe scope

Start with **same-actor inventory inspection and one-item transfer between Companion 2-owned containers**. Do not include world looting, player transfer, equipment, attachments, clothing, appearance, ammo or weapon operations in the first slice. Those have separate authority and rollback surfaces.

## 4. Required regression matrix before registration

- Foreign root inventory and foreign nested outermost container are rejected.
- Same item ID with a replacement Java wrapper is re-resolved and identity-checked; stale wrapper is never trusted.
- Cyclic/over-limit nested containers fail closed without partial mutation.
- Duplicate enqueue cannot overwrite a live item binding or reservation.
- Source item disappears, destination fills, transfer API throws, or postcondition is unreadable: rollback or retain cleanup-pending ownership; never report success.
- Cancellation during each phase is idempotent and does not remove a replacement item.
- Actor generation changes during a callback: no stale callback may commit or touch a later actor instance.
- Two companions may reserve different items/containers concurrently; the same item or exclusive slot cannot be double-owned.
- Save/load and chunk reload reconstruct primitive transaction state and safely invalidate transient Java references.
- Equipment/attachment tests separately verify actor-local animation, exact hand restoration, worn slot, model attachment, and save isolation.

## 5. Explicit non-goals for this slice

No calls to Original `BridgeInventory.isHers`, `roomVerdict`, `overflowDest`, `BridgeGear.attachSlot/attachTo/detach`, `BridgeFetch.findItem`, or `BridgeTask.kinds.eat/loot` from Companion 2. No mutation of Companion 1's inventory, hands, worn items, appearance, or equipment. No item duplication, deletion, or fallback transfer to the player.


## 6. Implemented read-only inventory foundation (2026-12-29)

The existing bounded traversal inside `ZZZ_DualCompanionZZBrushAdapter.lua` is now the single inventory-tree scanner reused by the Brush Teeth task and the read-only `BA.snapshotInventory(2)` API. No parallel scanner or queue was introduced.

- The traversal rejects duplicate world item IDs even when represented by different Java wrappers. A duplicated identity invalidates the entire scan.
- `snapshotInventory(2)` resolves the exact slot-2 actor, verifies the raw context identity (slot, persistent ID, generation), traverses the bounded root/nested inventory tree, then resolves actor and context again.
- A body replacement, generation change, context replacement, unreadable item/container, foreign outermost owner, cycle, or configured cap breach rejects the whole snapshot.
- The returned value contains only primitive actor identity and item records (`itemId`, `itemFullType`); no Java item/container userdata is returned or persisted.
- Regression coverage includes duplicate IDs across separate wrappers, primitive-only output, and actor generation mutation during traversal.
- This is read-only inventory inspection only. It does not reserve items, move items, change hands/equipment, loot the world, or provide rollback semantics. The transaction design in Sections 3–4 remains the required next phase.


## 7. Additional B42.23 transfer-queue source audit — 2026-12-29

**Authoritative source refs (same B42.23 package tree):**
- `stay/Bridge/common/media/lua/client/core/BridgeQueue.lua` — blob `d7a39c5be5aa5dd286807acc90d6f62869b0cad7`
- `stay/Bridge/common/media/lua/client/work/tasks/BridgeTaskLootArea.lua` — blob `fecd8fcf62f125963a6b05ba8647527e58290781`
- `stay/Bridge/common/media/lua/client/inventory/BridgeInventory.lua` — blob `72835b1c7205639cd44c9a2609d1523484b4bcb9`

The source audit confirms why the Original transfer path must not be called for Companion 2:

- `BridgeTask.lootTake(body,target,item,dest)` constructs `ISInventoryTransferAction` with `BridgeData.owner()` as its character, not the supplied companion body.
- It stores the action and source in singleton `BridgeTask.lootAct/lootSrc`, then routes through singleton `BridgeQueue.push` (or the player timed-action queue).
- `BridgeQueue.wants` accepts only actions whose character equals `BridgeData.owner()`; it also requires `Bridge.body` and the Original zombie lifecycle.
- `BridgeQueue.tick` and `clear` are global. The tick path aborts/clears the queue when the Original primary body is unavailable/hidden.
- `BridgeInventory.roomVerdict`, `isHers`, and `overflowDest` resolve ownership through the primary `body()`, so they cannot decide Companion 2 capacity or ownership.

**Conclusion:** Reusing Original `BridgeQueue`, `BridgeTask.lootTake`, or the primary-bound inventory verdict for Companion 2 would couple its item movement to Companion 1 and the player action queue. The add-on must own an actor-scoped transfer transaction/queue and use Companion-2-explicit capacity, source/destination identity, animation and rollback logic. This remains unimplemented; no temporary global swap is acceptable.


## 8. Snapshot consistency hardening — 2026-12-29

The read-only snapshot now binds the traversal to the exact root `ItemContainer` observed before enumeration and checks that the same root is still attached after enumeration. The bounded walker also accepts an expected-root guard so a replacement between initial capture and traversal cannot silently redirect the scan.

The final validation rechecks:
1. Registry slot 2 remains uniquely loaded with the same body, persistent ID and generation.
2. The root inventory container is still the exact same wrapper captured before traversal.
3. The actor context object and Registry tuple remain unchanged.
4. The raw context identity inside that same context table still reports slot 2 and the exact persistent ID/generation.

Regression cases cover a root replacement before traversal, root replacement after traversal, actor-generation change, and in-place mutation of the existing context identity table. These checks make the snapshot fail closed on the identified races; they do not make an inventory snapshot atomic against every possible engine-side mutation and do not replace transaction-time item revalidation.
## 9. Exact Companion 2 item reservation foundation (2026-12-29)

Implementation commit `43c1915a96b68032feeff9088b601a14d54968d2` adds `BA.reserveItem` and `BA.releaseItemReservation` to the existing `ZZZ_DualCompanionZZBrushAdapter.lua` module.

- Reuses the existing bounded `walkInventory` traversal; no second scanner was introduced.
- Resolves only Registry slot 2 and validates persistent ID, generation, context identity and the exact root `ItemContainer`.
- Finds one exact item by stable `getID()` + `getFullType()` and verifies its current owning container before and after lease acquisition.
- Uses the existing `D.WorldCoordinator.acquire/release` API for an item-instance key. It does not create another queue or lease manager.
- Stores Java item/container wrappers only in a bounded module-local transient binding table (maximum 32); only a primitive handle and item identity are returned.
- Release requires the same actor identity/generation, owner, task and exact lease token. Stale generations and repeated release are rejected.
- Regression tests in `tests/lua/test_dual_companion_brush_adapter.lua` cover successful reservation, competing reservation rejection, no item mutation, stale-generation release rejection, exact release, and repeated-release rejection. Test commit: `740959a618a686056751d01023a22a732a8214ed`.

**Scope boundary:** this is item-instance reservation and transient binding only. It does not reserve a destination container or equipment slot, move an item, perform rollback, or implement inventory/equipment parity. Do not mark the transaction phase complete until those separate operations and postconditions are implemented and tested.

Follow-up hardening: after lease acquisition, the adapter re-reads the actor root inventory and rejects/releases the lease if the root wrapper changed during acquisition. Regression coverage injects this exact race. The first CI attempt exposed an overly specific expected diagnostic string in the stale-generation test; the assertion was corrected to validate the stable identity-failure category rather than one wording variant. The corrected current head is awaiting CI.

Transient-wrapper expiry hardening: before enforcing the 32-binding cap, the adapter asks the existing WorldCoordinator to prune and confirms each item's exact resource reservation with `isReserved`. It drops a transient Java wrapper binding only when the coordinator positively reports that the resource is no longer reserved. Regression coverage verifies that an expired binding is pruned and a later reservation can reuse the item without allowing the expired handle to release the new lease.

## 10. Exact destination-container reservation foundation — 2026-12-30

Code references from the active PR branch:
- `stay/DualCompanion/42/media/lua/client/ZZZ_DualCompanionZZBrushAdapter.lua` — blob `02e30a9f1df6ed54909d9df5de50177e13b7f5ad` (reservation implementation).
- `stay/DualCompanion/42/media/lua/client/DualCompanionWorldCoordinator.lua` — blob `7e1b878bb9d8a93bc5352b65d72a4a9660f1308a` (`acquire`, `release`, `prune`, `isReserved`).
- `tests/lua/test_dual_companion_brush_adapter.lua` — blob `1b1a7724bf72e79892985f0bfa8bccbfe600fd87` (reservation regressions).
- Existing Original source audit remains: `BridgeQueue.lua` blob `d7a39c5be5aa5dd286807acc90d6f62869b0cad7`; `BridgeTaskLootArea.lua` blob `fecd8fcf62f125963a6b05ba8647527e58290781`; `BridgeInventory.lua` blob `72835b1c7205639cd44c9a2609d1523484b4bcb9`.

Added `BA.reserveContainer(slot, containerItemId, taskId, durationMs)` for Companion 2 root inventory (`containerItemId=nil`) and an exact nested `InventoryContainer` item. It uses the existing bounded tree walk, Registry identity and WorldCoordinator; it does not move items.

Nested-container and owning-bag reservations intentionally share the same `inventory-item:<persistentId>:<itemId>` resource key. This prevents one task from reserving a bag's contents while another task reserves the bag item to move it. Root inventory uses a separate actor-scoped `inventory-container:<persistentId>:root` key.

Expired item/container wrapper bindings share one cleanup helper and one bounded binding counter. `BA.releaseInventoryReservation` is the canonical release API; `BA.releaseItemReservation` remains a compatibility alias for the original item reservation call sites.

Regression coverage now includes root destination reservation, nested bag destination reservation, same-task duplicate-handle rejection, cross-task destination contention, bag-item-versus-inner-container mutual exclusion, root replacement during nested reservation, and exact release.

**Transfer is still deliberately not implemented.** B42.23 ItemContainer API documentation lists `AddItem(InventoryItem)` and `Remove(InventoryItem)` and notes changed 42.23 implementations, while B42.23 `ISBaseTimedAction` documentation confirms the timed-action lifecycle. These references do not establish the exact B42.23 `ISInventoryTransferAction` constructor, animation, transaction, cancellation and postcondition semantics. Do not substitute direct `Remove/AddItem` calls or the older 42.20.3 transfer implementation. Verify the exact B42.23 transfer action/source and runtime semantics before implementing the mutation/rollback phase.

## 11. Live reservation revalidation before mutation — 2026-12-30

Updated branch code references:
- `ZZZ_DualCompanionZZBrushAdapter.lua` — blob `94216f1824547a9486663fa3d94ef9ae85c75406`.
- `test_dual_companion_brush_adapter.lua` — blob `8c4a4fd99c1806b466b77fca5c647e6519c7183d`.
- `DualCompanionWorldCoordinator.lua` — blob `7e1b878bb9d8a93bc5352b65d72a4a9660f1308a`.

Added `BA.validateInventoryReservation(slot, handle)`. It returns primitive metadata only and checks the current slot-2 actor generation/context, exact root wrapper, exact item or nested-container identity, source/destination wrapper ownership, and the live WorldCoordinator owner/task/expiry/token tuple. It re-resolves the item through the single bounded walker rather than trusting a retained stale Java wrapper. The item binding's transient wrapper may be refreshed only after the exact ID/full-type/source-container match succeeds.

Regression tests cover successful item/root/nested validation, wrong lease token, stale actor generation, expired monotonic lease, moved item/source-container mismatch, and replaced nested child-container wrapper. No mutation is performed by validation.

Still not implemented: transaction begin/commit, transfer action, postcondition-driven rollback, equipment-slot reservations, save/load recovery, or live-game validation. A successful reservation validation is only permission to proceed to a separately implemented transaction; it is not proof that a transfer occurred.

## 12. Container lease-token correction and CI verification — 2026-12-30

CI first exposed that the nested/root container transient binding stored the target key and owner/task but omitted the acquired `leaseToken`. That made `validateInventoryReservation` correctly reject the binding even though the WorldCoordinator still held the lease. The container binding now stores the exact returned token, matching the item binding. The expired-lease test was also aligned with the coordinator contract: `isReserved` prunes an expired lease and reports it as absent, so validation accepts either absent or explicit expired diagnostics as a fail-closed result.

Final branch references for this slice:
- Adapter blob: `94216f1824547a9486663fa3d94ef9ae85c75406`.
- Regression test blob: `8c4a4fd99c1806b466b77fca5c647e6519c7183d`.
- Shared WorldCoordinator blob: `7e1b878bb9d8a93bc5352b65d72a4a9660f1308a`.
- PR code/test head: `c2f58157d938ed497393a4698008795fc3502c79`.

**CI:** Push run `52579067931` and PR run `52579077491` both passed all 3/3 jobs: Lua 5.1 syntax/regression, Dual Companion B42.23 runtime/lifecycle, and SmartZOptimizer Java 25 compile. The runtime log includes `Dual Companion Brush Teeth adapter tests passed`, covering item, root-container and nested-container reservation validation.

Live in-game B42.23 Java-wrapper/chunk behavior, save/load, and full-mod-stack interaction remain unverified. The inventory transfer/rollback mutation phase is still intentionally open.

## 13. Equipment / attachment source audit — 2026-12-30

Exact active B42.23 package references:
- `stay/Bridge/common/media/lua/client/inventory/BridgeGear.lua` — blob `975eb61a73d31a8c44bf491e6028e2a93bf8d4ce`.
- `stay/Bridge/common/media/lua/client/inventory/BridgeEquip.lua` — blob `6631333cfcf18049a5bf02deb8760ef0ad0c1686`.
- `stay/Bridge/common/media/lua/client/inventory/BridgeFetch.lua` — blob `bcc06f63a69432cc907937231708697530625ae3`.
- `stay/Bridge/common/media/lua/client/work/BridgeTask.lua` — blob `d077967e9f5367ab34860bb4db394caca26c8c38`.

Findings relevant to Companion 2:
- `BridgeGear.her()` resolves `Bridge.body`; `BridgeGear.inHer()` falls back to `BridgeInventory.isHers`, which is primary-bound.
- `BridgeGear.animBody`, `animBump`, and `animUntil` are singleton animation ownership. A Companion 2 attach/detach animation can overwrite or clear another actor's gear animation.
- `BridgeGear.attached` is one global weak-key map (entries carry a body field); `sync(body)` filters by body, but attach/detach still route through global save/animation paths.
- `BridgeGear.attachSlot()` removes the item from its current container, adds it to `b:getInventory()`, changes hand state, mutates model attachments, then calls `saveLook()`.
- `saveLook()` calls `Bridge.saveOutfit()` with no actor/profile argument. `BridgeEquip` also resolves its default body through `Bridge.body` and reads scale through `Bridge.store`.
- `BridgeGear.attachOnHerTo()` creates `ISInventoryTransferAction` using the `player` argument and sends it to `ISTimedActionQueue`; it is not an actor-scoped Companion 2 transfer path.
- `BridgeGear.slotsFor(b,item)` is body-parameterized and appears read-only in this source; it may be evaluated as a slot-discovery reference only after B42.23 runtime validation. Do not call `attachSlot`, `attach`, `detach`, `sync`, `saveLook`, or `attachOnHerTo` for Companion 2.

**Architecture consequence:** Companion 2 needs a separate attachment controller with per-actor animation ownership, exact hand/worn-item snapshot and restoration, item + container + gear-slot leases, actor-keyed appearance persistence, and postcondition/rollback checks. Do not reuse the Original attach/detach or save-outfit pipeline. The current reservation APIs are foundations only; no equipment mutation or appearance parity is claimed.

## 14. Actor-scoped gear-slot reservation foundation — 2026-12-30

Current implementation references:
- `ZZZ_DualCompanionZZBrushAdapter.lua` — blob `3c52ef6337ec8f9cacea96bb0f761f7bcdb64205`.
- `test_dual_companion_brush_adapter.lua` — blob `5ee40a6eebbfc55e4b994af2e431835253fcbcc5`.
- Original B42.23 package `BridgeGear.lua` — blob `975eb61a73d31a8c44bf491e6028e2a93bf8d4ce`.

Added `BA.reserveGearSlot(slot, itemHandle, location, slotType, providerId, taskId, durationMs)`. It augments the existing item binding instead of creating a second reservation manager. It uses `BridgeGear.canAttach(item)` and the body-explicit, read-only `BridgeGear.slotsFor(body,item)` discovery path; it never calls `Bridge.body`, `BridgeGear.attachSlot`, `attach`, `detach`, `sync`, or `saveLook`.

Guards: require the same task's live exact item lease; reject an item already attached to a model; require the exact discovered slot/provider tuple; require `body:getAttachedItem(location)` to be empty; acquire `gear-slot:<persistentId>:<location>`; ensure gear lease expiry fits within the existing item lease; revalidate actor, item, slot and exact owner/task/token after acquisition.

`validateInventoryReservation` now checks both the item lease and optional gear-slot lease, exact tokens, expiry, item source container, current slot definition and occupancy. `releaseInventoryReservation` releases gear then item, and retains transient token state when cleanup fails so a retry can finish. Expired gear metadata is pruned while a still-live item binding remains reusable.

Regression tests cover item-already-attached rejection, exact slot reservation, duplicate same-item slot rejection, competing item tasks on the same actor slot, occupied slot after acquisition, injected release failure with successful retry, stale/expired lease checks, and expired gear-slot reacquisition while the item lease remains live.

**Scope boundary:** this reserves an equipment slot but does not equip, unequip, move items, change hands, update model attachments, persist appearance, or animate the companion. Those operations remain open and must be implemented with actor-scoped state and postconditions.

Transfer source caveat: the public upstream `Project-Zomboid-Community-Modding/ProjectZomboid-Vanilla-Lua` `ISInventoryTransferAction.lua` history currently ends at commit `3b21e63fe4905a0a300a4021d05d01a9bb534729` labelled `B42.22` (2026-11-02), not B42.23. Its code uses `ISInventoryPaneContextMenu.getContainers(character)`, `getPlayerLoot(character:getPlayerNum())`, `ISTimedActionQueue`, and `ISTransferAction:transferItem`. This is useful as a compatibility warning, not an authoritative B42.23 implementation. Do not port it or replace it with direct `ItemContainer:Remove/AddItem` mutation without exact B42.23 source/runtime proof.

Final gear-slot hardening update: `getAttachedToModel()` may represent an unattached item as `false` as well as `nil`/empty string; `resolveGearSlot` now follows the Original B42.23 `BridgeGear.locationOf` truthiness semantics and the test fixture exercises `false`. Final code/test head `723d6dcd3e18a1c264e6985f90ae01308d9fe248` passed Push run `52581536362` and PR run `52581552128`, all 3/3 jobs in each (Lua 5.1 syntax/regression, Dual Companion runtime/lifecycle, Java 25 compile).
## 15. Transfer-action source trace and isolation boundary — 2026-12-30

Exact Original B42.23 source:
- `stay/Bridge/common/media/lua/client/inventory/BridgeInventory.lua` — blob `72835b1c7205639cd44c9a2609d1523484b4bcb9`.
- `BridgeTransferAction` begins at line 5060; lifecycle methods in this checked source: `findRelay` 5065, `isValid` 5080, `waitToStart` 5145, `start` 5185, `update` 5288, `stop` 5347, `perform` 5354.

Observed behavior that must not be copied wholesale:
- `start()` creates a Bridge-global token, writes `BridgeInventory.pending/taking/takes`, and for give/take sends Bridge client commands. `update()` waits for Bridge-global answers and may force-stop/force-complete the action.
- `isValid()` uses `body()` and `BridgeInventory` singleton state for ownership and destination checks.
- `perform()` for `inner` reads `body()`, changes hand/worn state, calls container `Remove/AddItem`, then calls global `redress`, `refreshPanels`, and `Bridge.saveOutfit()`.
- The Original wrapper derives from `ISInventoryTransferAction` and can merge queued actions through the character's `ISTimedActionQueue`; that merge and global handshake are not Dual Companion transaction isolation.

Reuse as behavioral reference only: exact-item revalidation, timed-action lifecycle, action stop cleanup, and waiting for authoritative completion. Do not call the Original `BridgeTransferAction`, mutate its globals, replace `Bridge.body`, or use its queue for Companion 2. Do not implement direct `Remove/AddItem` mutation until the exact B42.23 vanilla action contract and the Companion-2-safe ownership/postcondition strategy are verified.

This source trace narrows the next implementation gate: obtain and verify the exact B42.23 runtime/source semantics for the base `ISInventoryTransferAction` (constructor, start/update/perform/stop, action queue ownership, item identity behavior, and cancellation). The public vanilla mirror currently stops at B42.22 and is not sufficient evidence for B42.23.

## 16. Post-acquire lease cleanup hardening — 2026-12-30

Audit of the adapter's reservation acquisition paths found that a failed post-acquire validation in `reserveItem` or `reserveContainer` called `WorldCoordinator.release` once under `pcall` and ignored its result. If that release threw or rejected while the lease was still owned, the function returned failure without retaining a transient binding; this could strand a coordinator lease until TTL expiry and make cleanup unobservable.

The adapter now uses one shared `releaseAcquiredLease` helper for both item and destination-container rejection/collision paths:
- Retry a transient release failure once.
- Re-read the lease and regard it as settled only if absent or replaced; never release a foreign replacement.
- If the coordinator still confirms the exact owner/task/token but cleanup remains unavailable, retain a private cleanup-only binding. It exposes no Java userdata and is handled by the existing bounded transient-binding pruning path after expiry/replacement.
- Return a failure diagnostic that distinguishes normal rejection from cleanup retained for retry.

**Exact code references:**
- `ZZZ_DualCompanionZZBrushAdapter.lua`: `itemBindings` and `MAX_ITEM_BINDINGS` near lines 1140–1142; `releaseAcquiredLease` immediately after `validTaskId`; item and container post-acquire failure paths in `reserveContainer` / `reserveItem`.
- `DualCompanionWorldCoordinator.lua`: `W.prune` line 86; `W.acquire` line 106; `W.release` line 166; `W.isReserved` line 257. The adapter uses exact owner/task/token state and the existing coordinator; no new lease manager is introduced.
- `test_dual_companion_brush_adapter.lua`: root-inventory replacement regression around the item reservation setup now injects one throwing item-release call and verifies the bounded retry settles the exact acquired lease.

This is cleanup hardening only. It does not implement item transfer, inventory mutation, rollback of a transfer, equipment, or save/load recovery. Full current-head CI and live B42.23 validation remain release gates.


## 17. Persistent release failure regression — 2026-12-30

The adapter's shared `releaseAcquiredLease` path is now covered for both transient and persistent release errors. The test injects a coordinator exception on both bounded release attempts after a nested destination's root inventory is replaced. It verifies the exact acquired lease is not silently forgotten, restores coordinator release, advances the deterministic test clock beyond the 1-second lease TTL, then verifies normal coordinator pruning removes the expired lease and a fresh nested-container reservation succeeds.

This test does not claim recovery from a permanently unavailable coordinator before TTL, nor prove Java wrapper invalidation in a live B42.23 process. Those remain explicit validation gates.
