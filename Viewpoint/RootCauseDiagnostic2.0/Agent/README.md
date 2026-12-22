# Viewpoint Root Cause Diagnostic 2.0 (B42.23)

This is a separate opt-in Java instrumentation agent. It does not patch Viewpoint.jar, modify saves, disable baked poses, change NPC/AI behavior, or alter zombie population.

## Runtime array-store capture

The agent transforms a loaded class whose internal name is BakedPoses or ends in /BakedPoses, then instruments every JVM array-store opcode inside methods named skinned:
- IASTORE, BASTORE, CASTORE, SASTORE
- LASTORE, FASTORE, DASTORE, AASTORE

A failing store records opcode, array capacity, attempted index, value/type, exception, thread, timestamp, and Java stack trace. ArrayStoreException is also captured for reference-array type mismatch. The helper rethrows the original exception; it never suppresses the game failure. The agent emits class_instrumented only when it actually transformed at least one store opcode.

The default JSONL path is %USERPROFILE%\Zomboid\ViewpointRootCauseRuntime.jsonl.

## Build and automated tests

Requires JDK 17+ and Gradle 8+. From this directory:

    gradle clean test jar

Synthetic bytecode tests exercise all eight array-store opcodes, verify bounds-failure logging, verify reference-array type failure logging, and verify exceptions are rethrown.

Output: build/libs/ViewpointRootCauseAgent-2.0.0.jar

The build bundles ASM 9.8 into the agent JAR.

## Launch on Windows

1. Build or download ViewpointRootCauseAgent-2.0.0.jar from the CI artifact.
2. Exit Project Zomboid completely.
3. Launch through PowerShell:

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Run-ViewpointDiagnostic.ps1 -GameExe "D:\steam\steamapps\common\ProjectZomboid\ProjectZomboid64.exe" -AgentJar "C:\path\ViewpointRootCauseAgent-2.0.0.jar"

Replace paths with the actual game executable and agent JAR. The script scopes JAVA_TOOL_OPTIONS to the launched process tree, clears the previous report, waits for the launcher, then restores the PowerShell environment.

A run is instrumented only if the JSONL contains class_instrumented. If it contains instrumentation_error or target_seen_no_array_store instead, do not treat the run as instrumented. Use the agent for one short diagnostic reproduction only; helper calls add overhead to BakedPoses.skinned(). Do not replace or edit Viewpoint.jar.

## Character, model, and Workshop context

The optional Lua bridge is at src/main/lua/RootCauseContextBridge.lua. It exposes recordCharacter(...) and recordModSource(...), which call the Java agent's public RuntimeHooks.recordContext API. It does not monkey-patch game callbacks or automatically hook a Viewpoint method. It must be called from a verified capture point with the actual character, model script, skin, and resolved asset path to produce useful context.

The bridge's records are caller-supplied context, not proof that the character caused the array failure. The agent does not read private Viewpoint objects or infer the asset resolver's selected override.

## TXT and CSV reports

Run:

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\Build-ViewpointRootCauseReport.ps1 -RuntimeLog "$env:USERPROFILE\Zomboid\ViewpointRootCauseRuntime.jsonl" -WorkshopRoot "D:\steam\steamapps\workshop\content\108600"

The tool writes ViewpointRootCauseReport.txt and ViewpointRootCauseReport.csv. Optional ActiveModsFile accepts one mod ID per line and prints the supplied order as context; it does not claim that this file represents the game's effective asset load order.

Evidence levels:
- CONFIRMED: exact instrumented array-store failure, successful bytecode instrumentation, or a recorded asset path that resolves to an existing file under a Workshop ID. File location does not prove the game selected that file.
- CORRELATED: caller-supplied character/model/skin context that has not been linked to the exact failing entity.
- TRACE: generic runtime/agent events and unresolved clues.

Duplicate relative asset paths are candidates only. Proving the winning override requires recording the actual asset resolver result and load-order decision at the asset-loading call site.

## Validation limits

CI synthetic tests can validate bytecode transformation mechanics, helper behavior, packaging, and report generation. They cannot prove the target method descriptor/class name matches the user's private Viewpoint.jar, or prove a live B42.23 game launch. A live run is not required by the requested workflow, but the report must contain class_instrumented before any runtime capture is considered valid. No claim of live-game validation is made.
