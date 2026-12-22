# Viewpoint Root Cause Diagnostic 2.0 (B42.23)

This is a separate opt-in Java instrumentation agent. It does not patch Viewpoint.jar, modify saves, disable baked poses, change NPC/AI behavior, or alter zombie population.

## What it captures

The agent transforms the loaded class whose name ends in `/BakedPoses`, method `skinned`. It replaces integer-array and reference-array store opcodes in that method with equivalent helper calls. On a failing store it records:
- opcode, array capacity, attempted index, and value type/value;
- exception type, thread name/id, timestamp, and stack trace;
- agent startup and successful class transformation events.

The original array store still occurs. The same `ArrayIndexOutOfBoundsException` or `NullPointerException` is rethrown. Diagnostics are written to JSON Lines; the default path is `%USERPROFILE%\\Zomboid\\ViewpointRootCauseRuntime.jsonl`.

## Build

Requires JDK 17+ and Gradle 8+. From this directory:

    gradle clean test jar

The test suite includes a synthetic BakedPoses bytecode transformation test that checks the logged bounds failure and verifies the exception is rethrown.\n\nOutput: `build/libs/ViewpointRootCauseAgent-2.0.0.jar`

The build bundles ASM 9.8 into the agent JAR.

## Launch on Windows

1. Build or download ViewpointRootCauseAgent-2.0.0.jar from the CI artifact.
2. Exit Project Zomboid completely.
3. Launch the game executable through PowerShell so the new JVM inherits the agent option:

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Run-ViewpointDiagnostic.ps1 -GameExe "D:\steam\steamapps\common\ProjectZomboid\ProjectZomboid64.exe" -AgentJar "C:\path\ViewpointRootCauseAgent-2.0.0.jar"

Replace the two paths with the actual game executable and downloaded agent JAR locations. The script sets JAVA_TOOL_OPTIONS only for the launched process tree, clears the previous report, waits for the launcher, then restores the current PowerShell environment. If you normally launch through a different executable, pass that executable as -GameExe.

Default report: %USERPROFILE%\Zomboid\ViewpointRootCauseRuntime.jsonl.

The run is instrumented only if the report contains class_instrumented. If it instead contains instrumentation_error, do not treat the capture as instrumented. Keep the agent enabled for one diagnostic reproduction only. Do not replace or edit Viewpoint.jar.

## Interpretation and limitations

- `class_instrumented` proves the target class and method were transformed.
- `array_store_failure` proves the precise failing array store, capacity, index, value, and Java stack at that event.
- This agent does **not** yet identify the Workshop mod that originally supplied the model/skin. The Java stack and value type are runtime evidence, not ownership proof. Mod attribution still requires matching the captured entity/model identity to asset/script provenance.
- If the game uses a differently named or relocated BakedPoses class, the log will not contain `class_instrumented`; do not assume the agent is active merely because the game launched.
- Instrumentation failures are logged and fail open (the game continues uninstrumented).
- The helper call adds overhead to array stores in `BakedPoses.skinned()`; use only for a short reproduction, not normal play.

## Validation status

Source added for review. This environment has not run Gradle, compiled against the user's exact B42.23 runtime, or launched the game. Therefore this is **not represented as runtime-validated**. Verify that the JSONL contains `class_instrumented` before treating a run as instrumented.
