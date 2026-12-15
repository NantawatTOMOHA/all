-- HF67G3L.6 diagnostic only.
-- Does not own movement, pathing, animation or combat.

local function status()
    local core = TDDUPCompanionCore or {}
    local st = core.state or {}
    local brain = st.brain
    local npc = st.npc
    local player = nil

    if core.Private and type(core.Private.getPlayerSafe) == "function" then
        local ok, value = pcall(core.Private.getPlayerSafe, 0)
        if ok then player = value end
    end

    local distance = nil
    if npc and player and core.Private and type(core.Private.dist2) == "function" then
        local ok, value = pcall(core.Private.dist2, npc, player)
        if ok then distance = value end
    end

    print("[TDDUP PublishedFollow] STATUS"
        .. " version=HF67G3L6"
        .. " restoredFromSteamWorkshop=3723942896"
        .. " publishedLine=v28hx"
        .. " order=" .. tostring(brain and brain.order or "nil")
        .. " distance=" .. tostring(distance)
        .. " javaAuthority=" .. tostring(st.useCompanionAuthority == true)
        .. " owner=published-steam-companion-authority"
        .. " luaFallback=published-hybrid-manual-near-path-far"
        .. " g3l2PathEveryGap=false"
        .. " g3l4TrailAnchor=false"
        .. " g3l4Hysteresis=false"
        .. " lastAction=" .. tostring(brain and brain.lastAction or "nil"))
    return brain, npc, player
end

TDDUP_SpouseFollowBaseline_Status = status

-- Backward-compatible name from the experimental G3L.2/G3L.4 builds.
TDDUP_SpouseFollowPath_Status = status

print("[TDDUP PublishedFollow] loaded HF67G3L6"
    .. " movementOwner=false"
    .. " diagnosticOnly=true"
    .. " sourceWorkshop=3723942896")
