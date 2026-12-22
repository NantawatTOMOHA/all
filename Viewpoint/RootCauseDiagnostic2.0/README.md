# Viewpoint Root Cause Diagnostic 2.0 — Build 42.23

A separate, opt-in diagnostic package for the Viewpoint BakedPoses skin-array failure path. It does not patch the installed Viewpoint.jar, alter saves, disable baked poses, modify NPC/AI behavior, change ZombieBuddy or A-Life, or reduce zombie population.

## Known failure target

The previously inspected Viewpoint bytecode identifies the target as viewpoint.models.BakedPoses.skinned(), with the failing write in the Shown.skins array path. The historical failure signature was index 8 against an array length of 8. The likely cache/modelData size mismatch is a hypothesis to measure, not a confirmed mod attribution.

The Java agent targets the exact internal class name viewpoint/models/BakedPoses and method name skinned. It also instruments entry to CharacterRate.skins, ModelCapture.live/capture, and Characters.snapshot. These entry snapshots record runtime argument types, public getOnlineID() values, model-data collection/size() where exposed, and the exact Java code-source JAR for each target class. At runtime it records the actual BakedPoses method descriptor in class_instrumented so the transformed overload is auditable.

## Package layout

- Agent/: Java 17+ instrumentation agent, synthetic bytecode tests, Windows launcher, Lua context bridge, TXT/CSV report builder.
- Agent/src/main/java/diagnostic/viewpoint/DiagnosticProbes.java: optional snapshot methods for exact call sites.
- config/diagnostic.ini: documented target and capture policy.
- Agent/src/main/lua/RootCauseContextBridge.lua: optional Lua-to-Java capture-context bridge.
- CrashWatch/ViewpointRootCauseDiagnostic.ps1: console.txt analyzer; Agent/tools/ builds runtime JSONL TXT/CSV reports.

## What the Java agent proves

The transformer instruments all eight JVM array-store opcodes inside BakedPoses.skinned(): IASTORE, BASTORE, CASTORE, SASTORE, LASTORE, FASTORE, DASTORE, and AASTORE. On an actual failing store it records the opcode, array capacity, attempted index, value/type, exception, thread, timestamp, and Java stack trace. It also captures ArrayStoreException. The original exception is rethrown unchanged.

A valid capture requires both:
1. class_instrumented for viewpoint/models/BakedPoses and method skinned; and
2. array_store_failure for the failure being analyzed.

If the target class is not loaded or the method has no array-store opcode, the report must not be treated as a valid instrumented capture.

## Character, model, skin, and ownership context

DiagnosticProbes provides exact-call-site APIs:
- bakedPosesWrite(index, skinsCapacity, modelDataSize, cacheState, operation)
- character(entityId, characterClass, role, npcId, companionId, modelScript, skin)
- asset(modelScript, skinningDataClass, fbxPath, texturePath, loadStage)
- ownership(logicalAsset, resolvedPath, workshopId, modId, loadOrder, resolutionMethod)

The optional Lua bridge accepts caller-supplied character/model/asset values and writes them to the same JSONL log. Automatic method-entry snapshots provide same-thread capture-chain context; DiagnosticProbes adds exact NPC/companion IDs, cache state, FBX/texture paths, and resolved Workshop ownership when called from a verified site. It does not install global hooks or guess the failing entity. These APIs become authoritative context only when wired at a verified Viewpoint capture/asset-resolution call site and linked to the same entity/model as the failing array store.

Workshop ID is CONFIRMED only as the physical source location when an explicit resolved asset path exists under that Workshop folder. Duplicate files are candidates. The game-selected winning override requires the actual asset resolver result and effective load-order decision; neither is inferred from a Lua stack frame.

## Build and CI

From this directory:

    cd Agent
    gradle --no-daemon clean test jar

CI validates:
- Java compilation and packaging with JDK 17 / Gradle 8.14;
- synthetic transformation of all eight array-store opcodes;
- bounds and reference-array type-failure logging plus exception rethrow;
- Lua 5.1 bridge syntax;
- TXT/CSV report generation and evidence classification.

Artifact: Agent/build/libs/ViewpointRootCauseAgent-2.0.0.jar

## One-run Windows launcher

Exit Project Zomboid completely, then run from PowerShell:

    .\Agent\Run-ViewpointDiagnostic.ps1 -GameExe "D:\steam\steamapps\common\ProjectZomboid\ProjectZomboid64.exe" -AgentJar "C:\path\ViewpointRootCauseAgent-2.0.0.jar"

The launcher scopes JAVA_TOOL_OPTIONS to the new process tree and writes:

    %USERPROFILE%\Zomboid\ViewpointRootCauseRuntime.jsonl

Use only for one short diagnostic reproduction; instrumentation adds overhead to BakedPoses.skinned(). Do not replace Viewpoint.jar.

Generate TXT + CSV:

    .\Agent\tools\Build-ViewpointRootCauseReport.ps1 -RuntimeLog "$env:USERPROFILE\Zomboid\ViewpointRootCauseRuntime.jsonl" -WorkshopRoot "D:\steam\steamapps\workshop\content\108600"

## Evidence levels

- CONFIRMED: transformed target, actual failing JVM array store, or an explicit asset path resolving to an existing Workshop file. File location does not prove game selection.
- CORRELATED: character/model/cache context not yet linked to the exact failing store.
- TRACE: startup, instrumentation diagnostics, and unresolved context.

No in-game B42.23 test is claimed or required for this repository work. CI proves synthetic instrumentation mechanics and packaging, not compatibility with an unknown private JAR revision. The runtime class_instrumented marker is mandatory before interpreting a capture.
