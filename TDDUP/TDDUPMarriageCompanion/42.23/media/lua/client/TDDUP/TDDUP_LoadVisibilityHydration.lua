-- TDDUP load-time companion visibility hydration
-- Purpose: restore the strong post-load model rehydrate that HF33 accidentally
-- stopped guaranteeing when legacy MarriageModelZ polling was removed.
-- No world scans, no pathing, no movement ownership, no permanent OnTick callback.

TDDUP = TDDUP or {}
TDDUP.LoadVisibility = TDDUP.LoadVisibility or {}

local H = TDDUP.LoadVisibility
H.VERSION = "1.1-hf50-create-adopt-rehydrate"
H.lastStatus = "not_run"

local function player0()
    local p = nil
    pcall(function()
        if getSpecificPlayer then p = getSpecificPlayer(0) end
    end)
    if not p then
        pcall(function()
            if getPlayer then p = getPlayer() end
        end)
    end
    return p
end

local function isOriginalPlayerShell(member)
    if not member or not member.getModData then return false end
    local md = member:getModData()
    if not md then return false end
    return md.wolfCompanionOriginalPlayer == true
        or md.tddupCompanionOriginalPlayer == true
        or tostring(md.wolfCompanionId or "") == "wolfcompanion_original_player"
end

local function knownCompanion()
    local candidate = nil

    pcall(function()
        if TDDUPCompanionCore and TDDUPCompanionCore.state then
            candidate = TDDUPCompanionCore.state.npc
        end
    end)
    if candidate and not isOriginalPlayerShell(candidate) then
        return candidate, "companion_core"
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i = #WolfCompanion.members, 1, -1 do
            local m = WolfCompanion.members[i]
            if m and not isOriginalPlayerShell(m) then
                return m, "wolfcompanion_members"
            end
        end
    end

    return nil, "none"
end

function H.FinalizeMember(member, reason)
    local player = player0()
    if not player then
        H.lastStatus = "missing_player"
        return false, H.lastStatus
    end
    if not member or isOriginalPlayerShell(member) then
        H.lastStatus = "missing_or_original_member"
        return false, H.lastStatus
    end

    if WolfCompanion and type(WolfCompanion.initVisual) == "function" then
        pcall(function() WolfCompanion.initVisual(member) end)
    end

    local repair = WolfCompanion and WolfCompanion.VisibilityRepair or nil
    if not repair or type(repair.force) ~= "function" then
        H.lastStatus = "visibility_repair_unavailable"
        return false, H.lastStatus
    end

    local ok, result, why = pcall(function()
        return repair.force(member, player,
            reason or "hf50-created-or-adopted-spouse", false)
    end)
    if not ok then
        H.lastStatus = "repair_error:" .. tostring(result)
        print("[TDDUP Visibility] finalize error err=" .. tostring(result))
        return false, H.lastStatus
    end

    H.lastStatus = tostring(why or result or "repair_called")
    print("[TDDUP Visibility] post-create/adopt finalize"
        .. " result=" .. tostring(result)
        .. " reason=" .. tostring(why)
        .. " relocate=false")
    return result == true, H.lastStatus
end

function H.Apply(reason)
    local player = player0()
    local member, source = knownCompanion()

    if not player then
        H.lastStatus = "missing_player"
        return false, H.lastStatus
    end
    if not member then
        H.lastStatus = "no_existing_companion"
        return false, H.lastStatus
    end

    local result, why = H.FinalizeMember(member,
        reason or "game-start-existing-companion")
    print("[TDDUP Visibility] strong load rehydrate source=" .. tostring(source)
        .. " result=" .. tostring(result)
        .. " reason=" .. tostring(why)
        .. " relocate=false")
    return result == true, why
end

local function onGameStart()
    H.Apply("game-start-existing-companion")
end

if Events and Events.OnGameStart and H._hooked ~= true then
    Events.OnGameStart.Add(onGameStart)
    H._hooked = true
end

local function onCreatePlayer()
    H.Apply("create-player-existing-world")
end

if Events and Events.OnCreatePlayer and H._createPlayerHooked ~= true then
    Events.OnCreatePlayer.Add(onCreatePlayer)
    H._createPlayerHooked = true
end

function TDDUP_VisibilityStatus()
    local member, source = knownCompanion()
    local invisible, culled, alpha, targetAlpha, activeModel, addedModel, square = nil, nil, nil, nil, nil, nil, nil

    if member then
        pcall(function() if member.isInvisible then invisible = member:isInvisible() end end)
        pcall(function() if member.isSceneCulled then culled = member:isSceneCulled() end end)
        pcall(function() if member.getAlpha then alpha = member:getAlpha() end end)
        pcall(function() if member.getTargetAlpha then targetAlpha = member:getTargetAlpha() end end)
        pcall(function() if member.hasActiveModel then activeModel = member:hasActiveModel() end end)
        pcall(function() if member.isAddedToModelManager then addedModel = member:isAddedToModelManager() end end)
        pcall(function()
            local sq = member.getSquare and member:getSquare() or nil
            if sq then
                square = tostring(sq:getX()) .. "," .. tostring(sq:getY()) .. "," .. tostring(sq:getZ())
            end
        end)
    end

    print("[TDDUP Visibility]"
        .. " member=" .. tostring(member ~= nil)
        .. " source=" .. tostring(source)
        .. " lastStatus=" .. tostring(H.lastStatus)
        .. " invisible=" .. tostring(invisible)
        .. " sceneCulled=" .. tostring(culled)
        .. " alpha=" .. tostring(alpha)
        .. " targetAlpha=" .. tostring(targetAlpha)
        .. " activeModel=" .. tostring(activeModel)
        .. " addedToModelManager=" .. tostring(addedModel)
        .. " square=" .. tostring(square))
end

print("[TDDUP] load visibility hydration installed eventDriven=true"
    .. " onCreatePlayer=true postAdoptFinalize=true worldScan=false newOnTick=false relocate=false")

TDDUP_HF35_VisibilityStatus = TDDUP_VisibilityStatus
TDDUP_HF34_VisibilityStatus = TDDUP_VisibilityStatus
