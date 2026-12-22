package viewpoint.diagnostic;

/** Call these methods from exact Viewpoint hook sites. Inputs are snapshots, never mutated. */
public final class DiagnosticProbes {
    private DiagnosticProbes() {}
    public static void bakedPosesWrite(String owner, int index, int capacity, int modelDataSize,
                                       String cacheState, String operation) {
        String level = index < 0 || index >= capacity ? "CONFIRMED" : "TRACE";
        EvidenceLog.event("BAKED_POSES_WRITE", level, "owner", owner, "index", String.valueOf(index),
                "capacity", String.valueOf(capacity), "modelDataSize", String.valueOf(modelDataSize),
                "cacheState", cacheState, "operation", operation,
                "boundsViolation", String.valueOf(index < 0 || index >= capacity));
    }
    public static void character(String entityId, String characterClass, String npcId,
                                 String companionId, String modelId) {
        EvidenceLog.event("CHARACTER_CONTEXT", "CORRELATED", "entityId", entityId,
                "characterClass", characterClass, "npcId", npcId, "companionId", companionId, "modelId", modelId);
    }
    public static void asset(String modelScript, String skinningData, String fbxPath,
                             String texturePath, String loadStage) {
        EvidenceLog.event("ASSET_PROVENANCE", "TRACE", "modelScript", modelScript,
                "skinningData", skinningData, "fbxPath", fbxPath, "texturePath", texturePath, "loadStage", loadStage);
    }
    public static void ownership(String logicalAsset, String resolvedPath, String workshopId,
                                 String modId, String loadOrder, String resolutionMethod) {
        EvidenceLog.event("MOD_OWNERSHIP", "CORRELATED", "logicalAsset", logicalAsset,
                "resolvedPath", resolvedPath, "workshopId", workshopId, "modId", modId,
                "loadOrder", loadOrder, "resolutionMethod", resolutionMethod);
    }
}
