# Viewpoint Root Cause Diagnostic 2.0

Standalone diagnostic framework for Project Zomboid Build 42.23.0. This folder is intentionally isolated from Viewpoint runtime files.

## Scope
- Java agent bootstrap and JSONL evidence sink.
- Explicit probe APIs for BakedPoses writes, character identity, model/skin provenance and mod ownership.
- PowerShell report generator producing TXT and CSV.
- Evidence levels: CONFIRMED (directly observed at a hook), CORRELATED (same execution context), TRACE (context only), UNKNOWN.

## Important integration boundary
This PR provides the instrumentation framework and callable probes. It does **not** claim automatic interception of Viewpoint's private array writes or full asset-load provenance yet. Those require exact bytecode hook sites and compatible bytecode tooling against the actual Viewpoint.jar / B42.23 runtime. Until those hooks are wired, no probe event means "not observed", not "no problem".

Do not install the agent in a live save until tested in a disposable profile. It is observational only: it does not change arrays, cache state, NPC behavior, zombie population, saves, or gameplay decisions.

## Build
Requires JDK 17+ (compile against the JDK used for the game where possible):
```powershell
javac -d build java\*.java
jar --create --file ViewpointRootCauseDiagnostic2.jar --manifest MANIFEST.MF -C build .
```
Create MANIFEST.MF with:
```
Premain-Class: viewpoint.diagnostic.RootCauseAgent
Can-Retransform-Classes: true
```
Launch option (only after controlled testing):
```
-javaagent:ViewpointRootCauseDiagnostic2.jar
```
Set `-Dviewpoint.diag.dir=C:\\Users\\USER\\Zomboid\\Logs\\ViewpointDiagnostic` to choose output directory.

## Hook integration
Call `DiagnosticProbes.bakedPosesWrite(...)` immediately before the actual array write; pass the real index, array capacity, model-data size and cache state. Call identity/provenance methods at the point where those objects are available. A wrapper called far away from the failing write cannot prove the failing index.

## Report
```powershell
.\tools\AnalyzeReport.ps1 -InputPath .\diagnostic.jsonl -OutputDirectory .\report
```
The tool preserves raw event fields and never upgrades correlation into proof.
