package diagnostic.viewpoint;

/**
 * Optional snapshot probes for exact Viewpoint call sites.
 * Callers pass values already available at the hook site; these methods never mutate game state.
 */
public final class DiagnosticProbes {
    private DiagnosticProbes() {}

    public static void bakedPosesWrite(int index, int skinsCapacity, int modelDataSize,
                                       String cacheState, String operation) {
        RuntimeHooks.recordContext("baked_poses_pre_write",
            "index=" + index + "; skinsCapacity=" + skinsCapacity +
            "; modelDataSize=" + modelDataSize + "; cacheState=" + cacheState +
            "; operation=" + operation +
            "; wouldOverflow=" + (index < 0 || index >= skinsCapacity));
    }

    public static void character(String entityId, String characterClass, String role,
                                 String npcId, String companionId, String modelScript, String skin) {
        RuntimeHooks.recordContext("character_identity",
            "entityId=" + entityId + "; characterClass=" + characterClass +
            "; role=" + role + "; npcId=" + npcId + "; companionId=" + companionId +
            "; modelScript=" + modelScript + "; skin=" + skin);
    }

    public static void asset(String modelScript, String skinningDataClass, String fbxPath,
                             String texturePath, String loadStage) {
        RuntimeHooks.recordContext("model_skin_asset",
            "modelScript=" + modelScript + "; skinningDataClass=" + skinningDataClass +
            "; fbxPath=" + fbxPath + "; texturePath=" + texturePath +
            "; loadStage=" + loadStage);
    }

    public static void ownership(String logicalAsset, String resolvedPath, String workshopId,
                                 String modId, String loadOrder, String resolutionMethod) {
        RuntimeHooks.recordContext("mod_ownership_candidate",
            "logicalAsset=" + logicalAsset + "; assetPath=" + resolvedPath +
            "; workshopId=" + workshopId + "; modId=" + modId +
            "; loadOrder=" + loadOrder + "; resolutionMethod=" + resolutionMethod);
    }
}
