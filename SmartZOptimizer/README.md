# Smart Z Optimizer

Performance-optimization mod for **Project Zomboid Build 42** (42 Stable 42.20.3), built on top of the [ZombieBuddy](https://github.com/zed-0xff/ZombieBuddy) runtime bytecode-patching framework.

This distribution is **installable and runnable out of the box**, and also contains the full Java / Lua / OpenCL source for reading or reuse under the MIT license. It does **not** include a build launcher or rebuild dependencies — rebuilding is out of scope for this package; see _Rebuilding_ below if you need it.

## Features

| Feature | What it does |
|---|---|
| **Zombie LOD** | Skips most per-frame updates on inactive zombies with 60-frame hysteresis. Active zombies normally tick at full rate. An opt-in experimental Active Chase LOD skips 1 in 4 updates only while a targeted, non-running zombie is in `PathFindState`. `WalkTowardState`, sprinting, sound-attracted, and lunge/combat updates remain full-rate. |
| **Weather Particle LOD** | Scales down the number of rain / snow / fog / cloud particles rendered per frame via a user-configurable percentage (50–100%). |
| **OpenCL Weather Noise (optional)** | Pre-computes `WeatherPeriod` Simplex noise on the GPU to offload the CPU on long weather transitions. Auto-selects the best available platform (NVIDIA GPU preferred, CPU fallback). |
| **Performance Metrics (optional)** | Prints zombie LOD and particle LOD statistics to the console every 300 frames. |

## Requirements

- Project Zomboid **B42.20.3 Stable (42 Stable)** is the original packaged-JAR baseline (requires Java 25). The source can be compiled against B42.22.2 in CI, but the in-game save-load, AI regression, and horde benchmark have NOT been completed. Do not install the JAR into the live game until those runtime tests pass.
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
| Enable Active Chase LOD (experimental) | Off | Skips 1 in 4 updates only for non-running targeted zombies in `PathFindState`; `WalkTowardState` and combat remain full-rate. Disable immediately if chase response, pathing, or combat behavior changes. Requires a JAR rebuilt from the matching source. |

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
│   └── src/*.java                       # 11 source files, see list below
├── LICENSE
└── README.md
```

The `java/` tree is pure reference material for readers. Nothing under `java/` is loaded at runtime; Project Zomboid and ZombieBuddy only touch `common/` and `42.16/`.

### Source files

All classes live in package `smartzoptimizer.szo` (matching `javaPkgName` in `mod.info`).

| File | Role |
|---|---|
| `SmartZOptimizer.java` | Top-level entry, `@Exposer.LuaClass` exposed to Lua. Holds option flags, setters, accessors. |
| `ZombieLODManager.java` | Conservative per-zombie skip policy; protects targeted, alerted, sound-attracted, running, pathfinding, and combat zombies. |
| `Patch_IsoZombieUpdate.java` | `@Patch` on `zombie.characters.IsoZombie.update` — actually invokes the LOD policy and skips only when the policy says safe. |
| `Patch_ZombieGroupManager.java` | `@Patch` on `zombie.iso.IsoWorld.update` — advances LOD frame counters + dispatches OpenCL weather precompute. |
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

The source distribution includes `java/build.gradle` and a `deploy` task. Rebuilding requires:

1. JDK 25.
2. Gradle 9.x.
3. The exact target build's `projectzomboid.jar` and the matching `ZombieBuddy.jar` in the Project Zomboid install directory.

From the `SmartZOptimizer/java` directory, build and deploy into this mod's `42/media/java/client/libs/SmartZOptimizer.jar`:

```powershell
gradle -PZVersion=42 -PGameDir="D:/steam/steamapps/common/ProjectZomboid" clean build
```

Replace the `GameDir` value if Project Zomboid is installed elsewhere. The build checks for both required JARs and stops with a clear error if either is missing. `ZVersion=42` selects this distribution's B42 mod folder; it does not select the game revision.

**B42.22.2 requirement:** build only against the installed B42.22.2 `projectzomboid.jar` and the ZombieBuddy JAR initialized for that same installation. Verify the game revision is `3d39148846` before building. The packaged JAR currently in this repository has not been rebuilt or runtime-tested against that revision. Do not copy a JAR compiled against another B42 revision into the live mod or game.

The Gradle deploy task writes to the mod source tree under `42/media/java/client/libs`; it does not install files into the Steam game directory. Keep the generated JAR on a test branch until the save-load, chase behavior, and horde regression tests pass.

## Credits

- **ZombieBuddy** by [zed-0xff](https://github.com/zed-0xff) — the framework this mod patches through
- **LWJGL** — OpenCL bindings

## License

MIT — see [LICENSE](LICENSE). Code snippets from `java/src/` and `java/resources/clsources/` may be freely read, adapted, and reused under those terms.
