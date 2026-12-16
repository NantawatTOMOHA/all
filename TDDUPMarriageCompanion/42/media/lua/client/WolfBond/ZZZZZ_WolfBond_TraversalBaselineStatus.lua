-- HF67G3L.9 diagnostic only.
local function safe(fn,fallback)
    local ok,a=pcall(fn)
    if ok and a~=nil then return a end
    return fallback
end

function TDDUP_TraversalBaseline_Status()
    local TA=rawget(_G,"TDDUPTraversalAssistNative")
    local cfg=TA and TA.Config or {}
    local st=TA and TA.state or {}
    local core=TDDUPCompanionCore or {}
    local npc=core.state and core.state.npc or nil
    local md=npc and npc.getModData
        and safe(function() return npc:getModData() end,nil) or nil

    print("[TDDUP TraversalBaseline] STATUS"
        .." version=HF67G3L9"
        .." publishedModule="..tostring(TA and TA.VERSION or "missing")
        .." restoredFromWorkshop=3723942896"
        .." enabled="..tostring(cfg.enabled==true)
        .." followOnly="..tostring(cfg.followOnly==true)
        .." nativeDoor="..tostring(cfg.nativeDoorOpenEnabled==true)
        .." nativeWindow="..tostring(cfg.nativeWindowEnabled==true)
        .." nativeWindowOpen="..tostring(cfg.nativeWindowOpenEnabled==true)
        .." eventWindowAssist="..tostring(cfg.eventApproachWindowEnabled==true)
        .." localWindowAssist="..tostring(cfg.localWindowAssistEnabled==true)
        .." nativeTallFence="..tostring(cfg.nativeTallFenceEnabled==true)
        .." nativeLowFence="..tostring(cfg.nativeLowFenceEnabled==true)
        .." tallFenceTimedAction="..tostring(cfg.tallFenceTimedActionFirst==true)
        .." doorOwner="..tostring(md and md.TDDUPTraversalDoorOwner==true)
        .." nativeBusy="..tostring(md and md.TDDUPTraversalAssistNativeBusy==true)
        .." lastPlayerEvent="..tostring(st.lastPlayerEvent)
        .." pendingTallFence="..tostring(st.pendingTallFence~=nil)
        .." pendingWindowOpen="..tostring(st.pendingWindowOpen~=nil)
        .." publishedFollowFileModified=false")
    return TA
end

print("[TDDUP TraversalBaseline] loaded HF67G3L9"
    .." diagnosticOnly=true publishedTraversalRestored=true workshop=3723942896")
