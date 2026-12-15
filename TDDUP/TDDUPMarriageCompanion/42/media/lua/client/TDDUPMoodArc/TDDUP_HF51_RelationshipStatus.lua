function TDDUP_HF51_RelationshipStatus()
    local M = TDDUP and TDDUP.MoodArc or nil
    local player = (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
    local spouse = M and M.GetActiveSpouse and M.GetActiveSpouse() or nil
    if not M or not player or not spouse then
        print("[TDDUP HF51 Relationship] activePair=false")
        return false
    end

    local pair = M.GetPairRoot(player, spouse)
    local stage = M.DetermineStage(player, spouse, pair)
    local condition = M.UpdateRelationshipCondition and M.UpdateRelationshipCondition(player, spouse, pair)
        or tostring(pair.relationshipCondition or "secure")
    local axes = pair.axes or {}
    local rs = TDDUPRelationshipEvents and TDDUPRelationshipEvents.Status
        and TDDUPRelationshipEvents.Status(player, spouse) or { history = {} }

    print("[TDDUP HF51 Relationship]"
        .. " stage=" .. tostring(stage)
        .. " condition=" .. tostring(condition)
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
        .. " survivalReliance=" .. tostring(axes.survivalReliance)
        .. " distanceState=" .. tostring(rs.distanceState)
        .. " relationshipWheel=true"
        .. " relationshipEventOnTick=false"
        .. " numericHelper=type+tostring")

    local history = rs.history or {}
    local first = math.max(1, #history - 4)
    for i = first, #history do
        local e = history[i]
        print("[TDDUP HF51 Relationship] event[" .. tostring(i) .. "]="
            .. tostring(e.id) .. " hour=" .. tostring(e.hour)
            .. " multiplier=" .. tostring(e.multiplier)
            .. " detail=" .. tostring(e.detail or ""))
    end
    if TDDUP and TDDUP.SocialProgression
        and type(TDDUP.SocialProgression.Status) == "function" then
        pcall(TDDUP.SocialProgression.Status, player, spouse, true)
    end
    return true
end

function TDDUP_HF51_RelationshipWheel()
    local wheel = WolfCompanion and WolfCompanion.CommandWheel or nil
    if wheel and type(wheel.openRelationship) == "function" then
        return wheel.openRelationship({ playerNum = 0 })
    end
    print("[TDDUP HF51 Relationship] wheel unavailable")
    return false
end

print("[TDDUP HF51] relationship status/wheel diagnostic loaded")
