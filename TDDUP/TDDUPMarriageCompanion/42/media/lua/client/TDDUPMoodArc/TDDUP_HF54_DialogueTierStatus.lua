-- TDDUP HF54 dialogue tiering diagnostic. No scheduler / no gameplay ownership.
local function stageFromActivePair()
    local F = WolfBond and WolfBond.ChatterFramework or nil
    local pair = F and type(F.getActivePair) == "function" and F.getActivePair() or nil
    if F and type(F.getRelationshipStage) == "function" then
        return F.getRelationshipStage(pair), pair
    end
    return tostring(pair and (pair.relationshipStage or pair.stage or pair.relationship) or "unknown"), pair
end

function TDDUP_HF54_DialogueTierStatus()
    local F = WolfBond and WolfBond.ChatterFramework or nil
    local WBA = WolfBondAffectionBridge
    local stage, pair = stageFromActivePair()
    print("===== TDDUP HF54 Dialogue Tier Status =====")
    print("stage=" .. tostring(stage) .. " pair=" .. tostring(pair and pair.pairId or "none"))
    print("framework=" .. tostring(F and F.version or "missing")
        .. " stageFilter=" .. tostring(F and type(F.sceneRelationshipEligibility) == "function")
        .. " stageVariants=" .. tostring(F and type(F.getRelationshipStage) == "function"))
    print("affectionStageAware=" .. tostring(WBA and type(WBA.CanDoAffection) == "function")
        .. " reassureMin=" .. tostring(WBA and WBA.MinimumStageForAffection and WBA.MinimumStageForAffection.reassure)
        .. " hugMin=" .. tostring(WBA and WBA.MinimumStageForAffection and WBA.MinimumStageForAffection.comfort_hug)
        .. " handsMin=" .. tostring(WBA and WBA.MinimumStageForAffection and WBA.MinimumStageForAffection.hold_hands)
        .. " kissMin=" .. tostring(WBA and WBA.MinimumStageForAffection and WBA.MinimumStageForAffection.cheek_kiss))
    local counts = {}
    local total = 0
    if WolfBond and WolfBond.PairedDialogue and type(WolfBond.PairedDialogue.scenes) == "table" then
        for _, scene in pairs(WolfBond.PairedDialogue.scenes) do
            if type(scene) == "table" and scene.relationshipStagePolicySource then
                total = total + 1
                local min = tostring(scene.resolvedMinRelationshipStage or scene.minRelationshipStage or "stranger")
                counts[min] = (counts[min] or 0) + 1
            end
        end
    end
    print("classifiedScenes=" .. tostring(total)
        .. " stranger=" .. tostring(counts.stranger or 0)
        .. " close_friend=" .. tostring(counts.close_friend or 0)
        .. " romantic_interest=" .. tostring(counts.romantic_interest or 0)
        .. " lover=" .. tostring(counts.lover or 0)
        .. " spouse=" .. tostring(counts.spouse or 0))
    print("maritalMementos=spouse_only")
    print("newOnTick=false")
    return true
end

print("[TDDUP HF54] dialogue tier diagnostic loaded; run TDDUP_HF54_DialogueTierStatus()")
