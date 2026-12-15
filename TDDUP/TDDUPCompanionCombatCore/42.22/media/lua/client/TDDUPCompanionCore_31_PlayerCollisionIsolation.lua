-- TDDUP HF63 - spouse/player collision isolation only (HF94 R1).
--
-- Safety rule:
--   A spouse IsoPlayer shell must never cause the active player to enter vanilla
--   bump/stagger/fall states.  Those states can chain into zombie drag-down/death.
--   We therefore clear only bump state whose recorded bumped character is the
--   registered spouse.  Zombie/environmental bumps remain untouched.
--
TDDUPCompanionCore = TDDUPCompanionCore or {}
TDDUPCompanionCore.Private = TDDUPCompanionCore.Private or {}
local P = TDDUPCompanionCore.Private
local S = TDDUPCompanionCore.state or {}

local function safeCall(fn, fallback)
    local ok, v = pcall(fn)
    if ok and v ~= nil then return v end
    return fallback
end

function P.clearSpouseCausedPlayerBump(player)
    if S.spousePlayerCollisionIsolationEnabled ~= true then return false, "disabled" end
    local spouse=S.npc
    if not player or not spouse or player==spouse then return false,"missing_pair" end

    local bumped=safeCall(function() return player:isBumped() end,false)==true
    local source=safeCall(function() return player:getBumpedChr() end,nil)
    if source ~= spouse then return false,"not_spouse_source" end

    -- Clear the complete bump family, but only after source identity proves the
    -- spouse caused it. Do not touch hit reaction/attacker state from zombies.
    pcall(function() if player.setBumpedChr then player:setBumpedChr(nil) end end)
    pcall(function() if player.setBumpType then player:setBumpType("") end end)
    pcall(function() if player.setBumpFall then player:setBumpFall(false) end end)
    pcall(function() if player.setBumpStaggered then player:setBumpStaggered(false) end end)
    pcall(function() if player.setBumpFallType then player:setBumpFallType("") end end)
    pcall(function() if player.setBumpDone then player:setBumpDone(true) end end)
    pcall(function()
        if player.isKnockedDown and player.setKnockedDown and player:isKnockedDown() then
            player:setKnockedDown(false)
        end
    end)

    S.spousePlayerCollisionClearCount=(tonumber(S.spousePlayerCollisionClearCount) or 0)+1
    S.spousePlayerCollisionLastTick=tonumber(S.tick or 0) or 0
    S.spousePlayerCollisionLastReason=bumped and "spouse_bump" or "spouse_bump_source"
    if P.log then P.log("HF63 cleared spouse-caused player bump/stagger count="..tostring(S.spousePlayerCollisionClearCount)) end
    return true,"cleared"
end

function TDDUPCompanionCore.HF63CollisionStatus()
    local st={
        enabled=S.spousePlayerCollisionIsolationEnabled==true,
        playerBumpsCleared=tonumber(S.spousePlayerCollisionClearCount or 0) or 0,
        lastPlayerReason=S.spousePlayerCollisionLastReason,
        zombieImpactEnabled=false,
        zombieImpactCount=0,
        zombieImpactChance=0,
        zombieImpactRadius=0,
        zombieImpactCooldown=0,
    }
    print("[TDDUP HF63 Collision] enabled="..tostring(st.enabled)
        .." playerBumpsCleared="..tostring(st.playerBumpsCleared)
        .." lastReason="..tostring(st.lastPlayerReason)
        .." zombieImpact="..tostring(st.zombieImpactEnabled)
        .." impacts="..tostring(st.zombieImpactCount)
        .." chance="..tostring(st.zombieImpactChance)
        .." radius="..tostring(st.zombieImpactRadius)
        .." cooldownTicks="..tostring(st.zombieImpactCooldown))
    return st
end

print("[TDDUP HF63 CollisionIsolation] loaded playerBumpSource=spouse_only zombieImpact=removed")
