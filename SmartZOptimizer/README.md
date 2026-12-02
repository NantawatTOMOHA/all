# Smart Z Optimizer

Performance-optimization mod for **Project Zomboid Build 42** (42 Stable 42.20.3), built on top of the [ZombieBuddy](https://github.com/zed-0xff/ZombieBuddy) runtime bytecode-patching framework.

This distribution is **installable and runnable out of the box**, and also contains the full Java / Lua / OpenCL source for reading or reuse under the MIT license. It does **not** include a build launcher or rebuild dependencies — rebuilding is out of scope for this package; see _Rebuilding_ below if you need it.

## Features

| Feature | What it does |
|---|---|
| **Zombie LOD** | Skips most per-frame updates on inactive zombies with 60-frame hysteresis. Active zombies normally tick at full rate. An opt-in experimental Active Chase LOD can stagger at most 1 in 3 updates for targeted, non-alerted, non-running zombies only while in PathFindState or WalkTowardState; alerted, sprinting, sound-attracted, lunging, and other states remain full-rate. |
| **Weather Particle LOD** | Scales down the number of rain / snow / fog / cloud particles rendered per frame via a user-configurable percentage (50–100%). |
| **OpenCL Weather Noise (optional)** | Pre-computes `WeatherPeriod` Simplex noise on the GPU to offload the CPU on long weather transitions. Auto-selects the best available platform (NVIDIA GPU preferred, CPU fallback). |
| **Performance Metrics (optional)** | Prints zombie LOD and particle LOD statistics to the console every 300 frames. |

## Requirements

- Project Zomboid **B42.20.3 Stable (42 Stable)** is the original packaged-JAR baseline (requires Java 25). The experimental source changes in this repository have NOT been runtime-validated on B42.22.2; do not install the existing JAR or loose engine classes as if they were B42.22.2-compatible.
- [ZombieBuddy](https://github.com/zed-0xff/ZombieBuddy) **1.7.2 or later** — subscribe on Steam Workshop and complete its one-time setup first
- For the OpenCL feature: any OpenCL 1.2-capable GPU or CPU runtime (`OpenCLOn12` is intentionally skipped for stability)

## Installation

1. Install and enable **ZombieBuddy** (follow its own setup instructions — copy the JAR/DLL, set Steam launch options).
2. Place this folder at:
   ```
   <Zomboid user folder>\mods\SmartZOptimizer\
   ```
   or, if you want to surface it through Steam Workshop uploads:
   ```
   <Zomboid user folder>\Workshop\SmartZOptimizer\Contents\mods\SmartZOptimizer\
   ```
3. Enable **Smart Z Optimizer** in the in-game mod list.
4. On first launch, ZombieBuddy will show a native approval dialog for `SmartZOptimizer.jar` (mod id, path, last-modified date, SHA-256 fingerprint). Click **Yes** and optionally persist the decision.
5. Open **Main Menu → Options → Mods → Smart Z Optimizer** to configure.

## In-Game Options

| Option | Default | Notes |
|---|---|---|
| Enable Smart Z Optimizer | On | Master switch for Zombie LOD + particle LOD |
| Weather Particle Render % | 100 | 50 halves particle count; 100 disables the reduction |
| Enable OpenCL Weather Acceleration | Off | GPU weather-noise precomputation. Status is reported in chat ~3 s after game start |
| Enable Performance Metrics | Off | Console output only. Prints `LOD frame=... lod0=... lod1=...` and, when particle LOD was applied this interval, `ParticleLOD frame=... pct=... rain=before->after snow=... fog=... cloud=...` |
| Enable Active Chase LOD (experimental) | Off | Staggers only non-alerted, non-running targeted zombies in pathfinding/walk-toward states. Disable immediately if chase response, pathing, or combat behavior changes. Requires a JAR rebuilt from the matching source. |

## Multiplayer Notes

The mod is client-only (`media/java/client/`) and does not ship server code. The Zombie LOD path writes `z.inactive` on client-side zombies; in MP this can in principle desync with the server's authoritative state, so use at your own risk on MP clients. If you see ghost / teleporting zombies, disable "Enable Smart Z Optimizer" in Mod Options — weather features continue to work independently.

## What's in this distribution

```
SmartZOptimizer/
├── 42/media/java/client/libs/
│   └── SmartZOptimizer.jar              # runtime, loaded by ZombieBuddy via javaJarFile
├── common/
│   ├── mod.info                         # PZ mod manifest
│   ├── icon.png
│   ├── poster.png
│   └── media/lua/client/SmartZOptimizer.lua
├── java/                                # source reference (not read at runtime)
│   ├── build.gradle                     # dependency / toolchain reference (not runnable as-is)
│   ├── resources/clsources/pz_weather_noise.cl   # OpenCL kernel source
│   └── src/*.java                       # 10 source files, see list below
├── LICENSE
└── README.md
```

The `java/` tree is pure reference material for readers. Nothing under `java/` is loaded at runtime; Project Zomboid and ZombieBuddy only touch `common/` and `42.16/`.

### Source files

All classes live in package `smartzoptimizer.szo` (matching `javaPkgName` in `mod.info`).

| File | Role |
|---|---|
| `SmartZOptimizer.java` | Top-level entry, `@Exposer.LuaClass` exposed to Lua. Holds option flags, setters, accessors. |
| `ZombieLODManager.java` | Per-frame zombie activity tracking; toggles `IsoZombie.inactive` with hysteresis. |
| `Patch_ZombieGroupManager.java` | `@Patch` on `zombie.iso.IsoWorld.update` — drives Zombie LOD each frame + dispatches OpenCL weather precompute. |
| `Patch_WeatherFX.java` | `@Patch` on `zombie.iso.weather.fx.IsoWeatherFX.render` — scales rain/snow/fog/cloud `particlesToRender`. |
| `WeatherPeriodAccessor.java` | Reflection cache for `zombie.iso.weather.WeatherPeriod.startTime` / `getDuration`. |
| `OpenCLService.java` | OpenCL lifecycle (init, availability, shutdown). |
| `OpenCLDevice.java` | OpenCL platform/device selection, context + queue, program/kernel/buffer helpers. `CommandQueueScope` is a thin RAII wrapper that issues `clFinish` on close. |
| `CLKernelCache.java` | Compiles `pz_weather_noise.cl` via `OpenCLDevice.buildProgram` and holds kernel handles. |
| `WeatherNoiseCache.java` | Uploads Simplex perm tables, runs kernels, caches per-period noise time series. |
| `Utils.java` | Single-thread `saveExecutor`, ZombieBuddy `Accessor`-based field helpers, `isGameStarted` / `isDebug`. |

### External dependencies (read from `build.gradle`)

| Dependency | Scope | Where to get |
|---|---|---|
| **LWJGL 3.3.4** (`org.lwjgl:lwjgl`) | compile + runtime (shaded into the jar) | Maven Central — [`org.lwjgl:lwjgl:3.3.4`](https://central.sonatype.com/artifact/org.lwjgl/lwjgl/3.3.4) |
| **LWJGL OpenCL bindings 3.3.4** (`org.lwjgl:lwjgl-opencl`) | compile + runtime (shaded) | Maven Central — [`org.lwjgl:lwjgl-opencl:3.3.4`](https://central.sonatype.com/artifact/org.lwjgl/lwjgl-opencl/3.3.4) |
| **ZombieBuddy** (`me.zed_0xff.zombie_buddy.*`) | compile-only | [github.com/zed-0xff/ZombieBuddy](https://github.com/zed-0xff/ZombieBuddy) — this mod depends on it at runtime (see `require=\ZombieBuddy` in `mod.info`) |
| **Project Zomboid classes** (`zombie.*`) | compile-only | Ships with the game; not redistributable. |

Target bytecode: **Java 25** (PZ B42.13+ bundles a JDK 25 runtime).

## Rebuilding

This package does not include a build launcher. If you want to regenerate `SmartZOptimizer.jar` from the included sources:

1. Install **JDK 25** and **Gradle 9.x**.
2. Put `projectzomboid.jar` and `ZombieBuddy.jar` alongside `build.gradle` (or edit `build.gradle`'s `compileOnly files(...)` paths to point elsewhere).
3. From inside the `java/` folder:
   ```
   gradle -PZVersion=42.20 clean build
   ```
   The resulting JAR ends up in `java/build/libs/SmartZOptimizer.jar`. You will need to add a `deploy` task (not included in this read-only `build.gradle`) or copy it manually into `42/media/java/client/libs/`.

For the full build tree with launchers and pre-wired local `lwjgl-*.jar` files, use the separate source distribution.

## Credits

- **ZombieBuddy** by [zed-0xff](https://github.com/zed-0xff) — the framework this mod patches through
- **LWJGL** — OpenCL bindings

## License

MIT — see [LICENSE](LICENSE). Code snippets from `java/src/` and `java/resources/clsources/` may be freely read, adapted, and reused under those terms.
