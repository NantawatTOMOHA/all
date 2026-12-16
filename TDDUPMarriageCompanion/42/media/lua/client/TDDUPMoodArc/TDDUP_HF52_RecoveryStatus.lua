-- HF52 recovery diagnostic. Safe read-only status; no gameplay mutation.
function TDDUP_HF52_RecoveryStatus()
    local M = TDDUP and TDDUP.MoodArc or nil
    local E = TDDUP and TDDUP.RelationshipEvents or nil
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    local Wheel = WolfCompanion and WolfCompanion.CommandWheel or nil
    local player = (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
    local spouse = M and M.GetActiveSpouse and M.GetActiveSpouse() or nil

    local leaseOwner = PD and PD.getDialogueLeaseOwner and PD.getDialogueLeaseOwner() or nil
    local tick = PD and tonumber(PD.tick) or 0
    local leaseUntil = PD and tonumber(PD.dialogueLeaseUntilTick) or 0
    local remaining = math.max(0, leaseUntil - tick)

    print("[TDDUP HF52 Recovery]"
        .. " parent=HF51_RelationshipGameplay_WheelHotfix"
        .. " recoveredTVOwnership=" .. tostring(TDDUPRelaxation ~= nil)
        .. " visibilityOnCreatePlayer=true"
        .. " pairedDialogueSerialized=" .. tostring(PD and PD.queueDirect ~= nil)
        .. " unifiedStatusHandler=" .. tostring(Wheel and type(Wheel.issueFlatStatus) == "function")
        .. " legacyIssueStatusReport=" .. tostring(Wheel and type(Wheel.issueStatusReport) == "function" or false)
        .. " leaseOwner=" .. tostring(leaseOwner or "none")
        .. " leaseRemainingTicks=" .. tostring(remaining)
        .. " replyDelayTicks=90"
        .. " relationshipEventOnTick=false"
        .. " safeNumeric=true")

    if not M or not player or not spouse then
        print("[TDDUP HF52 Recovery] activePair=false")
        return false
    end

    local pair = M.GetPairRoot and M.GetPairRoot(player, spouse) or nil
    local stage = pair and M.DetermineStage and M.DetermineStage(player, spouse, pair) or "none"
    local conditionFn = M.DetermineRelationshipCondition or M.UpdateRelationshipCondition
    local condition = pair and conditionFn and conditionFn(player, spouse, pair)
        or (pair and pair.relationshipCondition) or "none"
    local axes = pair and pair.axes or {}
    print("[TDDUP HF52 Recovery]"
        .. " stage=" .. tostring(stage)
        .. " condition=" .. tostring(condition)
        .. " stageOverride=" .. tostring(pair and pair.stageOverride == true)
        .. " trust=" .. tostring(axes.trust)
        .. " friendship=" .. tostring(axes.friendship)
        .. " affection=" .. tostring(axes.affection)
        .. " romance=" .. tostring(axes.romance)
        .. " attraction=" .. tostring(axes.attraction)
        .. " comfort=" .. tostring(axes.comfort)
        .. " security=" .. tostring(axes.security)
        .. " longing=" .. tostring(axes.longing)
        .. " resentment=" .. tostring(axes.resentment)
        .. " gratitude=" .. tostring(axes.gratitude)
        .. " caregiverBond=" .. tostring(axes.caregiverBond)
        .. " recoveryComfort=" .. tostring(axes.recoveryComfort)
        .. " survivalReliance=" .. tostring(axes.survivalReliance)
        .. " intimacyComfort=" .. tostring(axes.intimacyComfort))

    local history = E and E.Recent and E.Recent(player, spouse, 6) or {}
    for i, rec in ipairs(history or {}) do
        print("[TDDUP HF52 Recovery] event[" .. tostring(i) .. "]="
            .. tostring(rec.event or rec.id)
            .. " requested=" .. tostring(rec.requestedEvent or "")
            .. " scale=" .. tostring(rec.scale or rec.multiplier or "")
            .. " detail=" .. tostring(rec.detail or ""))
    end
    return true
end

print("[TDDUP HF52] recovery diagnostic loaded")
