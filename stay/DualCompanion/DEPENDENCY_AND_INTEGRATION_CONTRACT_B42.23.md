# Dependency and Integration Contract — B42.23

Status: normative project contract for PR #46. This document defines runtime ownership, required/optional dependencies, development references, and compatibility targets. It is not a claim that every integration or gameplay feature is already implemented.

## 1. Dependency classes (do not conflate these)

| Project | Classification | Runtime requirement | Ownership / expected behavior |
|---|---|---:|---|
| Stay With Me Original (mod ID: `Bridge`) | Main Mod / Required Dependency | **Required** | Authoritative original implementation. Owns Companion 1, original UI, original primary AI, original protection behavior, and upstream save fields. |
| Stay With Me – Dual Companion (mod ID: `StayWithMeDualCompanion`) | Add-on / Extension | Install alongside Original | Adds Companion 2, two-body coordination, and Dual Companion / Sim Life extension systems. It must not replace, fork in-place, or overwrite Original files. |
| Viewpoint Stay With Me: Sim Life | Development-time Reference | **Not required at runtime** | Source/design reference only. May be inspected during development; no runtime imports, hard API calls, required mod IDs, or load-order dependency may be introduced. |
| Lifestyle: Hobbies | Optional Integration | Optional | If present and its API is positively detected, an isolated adapter may exchange supported hobby/activity information. If absent, disabled, malformed, or throwing, core addon startup and Sim Life must continue without it. |
| Lean & Lie | Optional Integration | Optional | If present and a verified API is detected, an isolated adapter may request supported lean/lie presentation. If absent or incompatible, core addon startup and unrelated tasks continue. No guessed animation/state names. |
| Project A-Life | Compatibility Target | Not required by this addon | Preserve A-Life population, AI, work, detection, combat, following, and adoption behavior. Do not disable, throttle globally, or replace it to make Dual Companion work. |
| ZombieBuddy | Compatibility Target | Not required by this addon | Preserve ZombieBuddy behavior and compatibility. Do not bypass its actor registration, identity, or update lifecycle. |
| TDDUP | Compatibility Target | Not required by this addon | Preserve TDDUP NPCs, companions, tasks, and lifecycle. Do not disable or commandeer TDDUP handlers to resolve conflicts. |

## 1.1 Verified Workshop identity and API evidence

| Project | Workshop ID | Mod ID / metadata | Evidence and implementation limit |
|---|---:|---|---|
| Viewpoint Stay With Me: Sim Life | `3821721171` | `StayWithMeViewpointPatch` | Workshop listing currently surfaced as removed/incompatible. Retain only as a source/design reference; never require it or assume its runtime files are installed. [Workshop page](https://steamcommunity.com/workshop/filedetails/?id=3821721171) |
| Lifestyle: Hobbies | `3403870858` | `LifestyleHobbies` | Listing advertises B42.23+ and version 0.4.2.0. The author requests permission before modders extend or alter its files; do not vendor or patch its files. A separate optional adapter still requires exact API/source verification. [Workshop page](https://steamcommunity.com/sharedfiles/filedetails/?id=3403870858) |
| Lean & Lie | `3652012357` | `LeanAndLie` | Listing describes lean/lie contextual behavior and names `TchernoLib` as its own mandatory dependency. The evidence reviewed here does not establish a verified B42.23 callable API for the addon; do not invoke guessed animation/state methods. [Workshop page](https://steamcommunity.com/sharedfiles/filedetails/?id=3652012357) |

The optional integration status is therefore **classified but not implemented/verified**. `TchernoLib` is not a Dual Companion dependency; it is relevant only when a user separately installs Lean & Lie. These Workshop identifiers do not change the addon's sole required dependency, `Bridge`.

## 2. Runtime dependency rules

1. The addon `42/mod.info` must declare `require=Bridge`. This is the only Stay With Me mod dependency required by the current addon contract.
2. Do not add Viewpoint, Lifestyle: Hobbies, Lean & Lie, Project A-Life, ZombieBuddy, or TDDUP to `require=`, hard load-order assumptions, or startup-fatal checks.
3. Do not copy or vendor Viewpoint runtime files into the addon as a substitute for a real actor-owned implementation. Reference code must be reimplemented through the documented addon contracts and verified B42.23 APIs.
4. Do not modify Stay With Me Original files in place. Keep all extension code under the Dual Companion addon tree.
5. Preserve the Original's Companion 1 update path and save fields. Companion 2 must use its own stable persistent identity and actor-owned controllers.
6. Missing optional mods must never prevent the addon from loading, registering its core hooks, controlling Companion 2, or using built-in fallback behavior.
7. An optional adapter must use capability detection, protected calls, schema/type checks, and bounded failure handling. A missing/throwing/malformed API disables only that adapter operation, not the whole addon.
8. Do not guess global table names, method names, animation variables, or mod IDs for optional integrations. Add an adapter only after source/API evidence identifies the exact contract and its B42.23 compatibility.
9. Compatibility targets are not dependencies. Their presence must not be assumed, and their absence must not be treated as an error.
10. No compatibility workaround may disable zombies, NPC AI, collision, population, adoption, combat, or other systems owned by a compatibility target.

## 3. Ownership and integration boundaries

### Stay With Me Original

- Original remains the Main Mod and authoritative primary implementation.
- Companion 1 remains controlled by Original's existing controller and handlers.
- The addon may call documented, verified, body-explicit Original leaf APIs where their behavior is safe for the secondary actor.
- Never temporarily swap `Bridge.body`, `Bridge.store`, `BridgeFight`, `BridgeTask`, or other singleton state to impersonate Companion 2.
- Never route Companion 2 through a primary-only handler merely because it is available.

### Dual Companion Add-on

- Owns Companion 2's identity binding, lifecycle, actor context, movement, task state, and addon-specific Sim Life profile.
- Coordinates shared world resources through the addon's WorldCoordinator without merging the companions' private decisions or state.
- Must preserve Companion 1 behavior and unknown Original save fields.
- Optional integrations must sit behind isolated adapters; core controllers must not directly depend on optional mod globals.

### Viewpoint reference

- Permitted use: source inspection, behavioral study, identifying intended feature parity, and documenting reference behavior.
- Prohibited use: declaring it in `require=`, invoking its runtime modules as a hidden dependency, copying unsafe singleton/teleport/collision routines, or assuming its APIs exist in a user's runtime.

### Optional Lifestyle / Lean & Lie adapters

- Adapter discovery is lazy or performed through a safe startup capability probe.
- Adapter absence, exception, invalid return type, or version mismatch produces a diagnostic and a safe no-op/fallback.
- Adapter state is not the source of truth for companion identity, task ownership, needs, or persistence.
- Optional animation adapters may not change actor coordinates, disable collision, or take over another actor's timed action.
- Tests must run in both configurations: optional mod absent and optional mod present with a verified compatible API.

### Compatibility targets

- Test with Project A-Life, ZombieBuddy, and TDDUP enabled in the user's B42.23 stack.
- Verify their actors and systems continue updating; do not count "no error log" as proof that compatibility is preserved.
- Conflicts must be resolved at the addon boundary through actor identity, task/resource ownership, and adapter isolation.

## 4. Required validation matrix

| Test configuration | Expected result |
|---|---|
| Original + Dual Companion only | Core addon loads; Companion 1 remains Original-owned; Companion 2 uses addon-owned identity/controller. |
| Original absent | Addon is not expected to load because `Bridge` is a required dependency. |
| Viewpoint absent | No missing dependency, startup error, or loss of addon core behavior. |
| Viewpoint installed | No runtime dependency or singleton state borrowing; source reference alone must not alter behavior. |
| Lifestyle: Hobbies absent | Core Sim Life profile/decision system remains available; hobby adapter is skipped. |
| Lifestyle: Hobbies present but API unavailable | Adapter fails closed; core addon remains operational. |
| Lean & Lie absent | Core movement/tasks remain available; optional presentation action is skipped. |
| Lean & Lie present but API unavailable | Adapter fails closed; no guessed state or animation call. |
| Project A-Life + ZombieBuddy + TDDUP enabled | Their systems remain enabled and continue functioning alongside both companions. |
| All optional integrations absent + all compatibility targets enabled | Addon core remains operational and compatibility targets remain active. |

Automated adapter tests must include missing global/table/method, throwing getter/call, nil and malformed return values, unsupported version, repeated initialization, and recovery after the dependency becomes available. In-game validation must use a copied B42.23 save and the actual mod stack.

## 5. Release gate

Do not call an integration complete because its adapter file or capability probe exists. Mark an optional integration complete only after both absent/present tests pass and the supported feature is observed in-game. Mark compatibility complete only after the target system is observed to remain active during the relevant Dual Companion scenarios.

The addon remains experimental / Draft until the complete parity, save/load, and live mod-stack matrix passes.
