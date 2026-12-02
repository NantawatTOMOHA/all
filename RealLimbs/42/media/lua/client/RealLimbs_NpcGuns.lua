local function isALife(zombie)
    if zombie:getVariableString("ALifeActor") == "true" then return true end
    if not zombie:hasModData() then return false end
    local md = zombie:getModData()
    return md.ProjectALifeOwned == true or md.ProjectALifeActor == true
end

RealLimbsWrap.keep({
    name = "Bandits' IsRagdoll (A-Life NPCs keep their guns; no fighting while down)",
    get = function() return BanditCompatibility end,
    key = "IsRagdoll",
    ready = function() return ProjectALife ~= nil or RealLimbs_npcStunned ~= nil end,
    after = function(zombie, _, _, ragdoll)
        if ragdoll or not zombie then return ragdoll end
        if ProjectALife ~= nil and isALife(zombie) then return true end
        if RealLimbs_npcStunned ~= nil and RealLimbs_npcStunned(zombie) then return true end
        return ragdoll
    end,
})

RealLimbsWrap.keep({
    name = "Roaming Survivors' npcFight (no fighting while down)",
    get = function() return RNPC end,
    key = "npcFight",
    ready = function() return RealLimbs_npcStunned ~= nil and RNPC ~= nil and RNPC._anim ~= nil end,
    before = function(zed, rec)
        if not zed or not rec or not RealLimbs_npcStunned(zed) then return end
        local A = RNPC._anim
        if not A.pathSt then return end
        local st = A.pathSt(zed, rec)
        if not st then return end
        if st.task or st.aiming or st.shooting or st.swinging or st.aimed or st.holdingAim or st.planted then
            if A.finishBump then A.finishBump(zed) end
            if A.clearGun then A.clearGun(st) end
        end
        local now = (A.msNow and A.msNow()) or getTimestampMs()
        st.carHoldUntil = math.max(st.carHoldUntil or 0, now + 250)
    end,
})

