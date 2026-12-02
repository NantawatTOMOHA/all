-- path: 42/media/lua/client/Tempo_RightClick.lua
-- Tempo - PZ Performance Toolkit | RightClick: stop rapid right-clicks being "eaten"
--
-- issue: spamming right-click, or left-clicking then quickly right-clicking,
-- sometimes fails to open the world context menu.
--
-- ROOT CAUSE (verified in media/lua/server/ISObjectClickHandler.lua):
--   * onObjectRightMouseButtonDown (:391) sets self.isDoubleClick = true when a right-press lands
--     within UIManager.isDoubleClick() of the previous right-press at ~the same spot.
--   * onObjectRightMouseButtonUp (:413) routes double-clicks to ISObjectClickHandler.doRDoubleClick
--     (:3-14), which for RIGHT-click does NOTHING. So the 2nd of any quick right-click pair is
--     swallowed and no menu opens.
--   * Single clicks open via doRClick only if held <500ms -- the hold-to-aim gate at :422-423.
--
-- FIX (AIM-SAFE): wrap ISObjectClickHandler.doRDoubleClick so a quick right double-tap
--   ALSO opens the menu (via the same doRClick the single-click path uses) -- but ONLY when the
--   press was held <500ms, replicating vanilla's EXACT hold-to-aim gate. A press held >=500ms
--   still does nothing here, so HOLD-RIGHT-CLICK-TO-AIM is completely preserved.
--
-- WHY THIS RESPECTS THE AIM RED LINE:
--   * We do NOT touch the 500ms gate logic itself, the down/up handlers, the Events bindings,
--     isAiming()/isIgnoreContextKey(), or toggle-to-aim. We only change what a right DOUBLE-click
--     does (vanilla: nothing) and gate it by the same <500ms rule, so a held press is never
--     converted into a menu-open.
--   * wrap-and-delegate (vanilla doRDoubleClick still runs first); reload-safe (re-installs if a
--     reload re-runs the vanilla file and resets the function); toggle-gated; client-only.
--   * REQUIRED TEST: after enabling, run the hold-to-aim AND toggle-to-aim checks -- aiming must
--     behave exactly as vanilla (no menu during a hold; quick clicks open the menu).

Tempo = Tempo or {}
Tempo.RightClick = Tempo.RightClick or {}

function Tempo.RightClick.install()
    if not (Tempo.cfg.rightclick and Tempo.cfg.rightclick.fixDoubleClickEat) then
        Tempo.logv("RightClick", "fixDoubleClickEat disabled - not installing.")
        return
    end
    -- Build fail-safe: this module replicates vanilla's <500ms hold-to-aim gate. On an unknown build
    -- that gate could have changed, so stand down to vanilla right-click (AIM-SAFE) rather than risk
    -- a stale gate breaking hold-to-aim. Re-verify and bump Tempo.BUILD_SHA after each game patch.
    if Tempo.buildMatches and not Tempo.buildMatches() then
        Tempo.log("RightClick", "running build != verified build (" .. tostring(Tempo.BUILD_SHA) .. ") -> standing down to vanilla right-click until re-verified.")
        return
    end
    if not (ISObjectClickHandler and type(ISObjectClickHandler.doRDoubleClick) == "function"
            and type(ISObjectClickHandler.doRClick) == "function") then
        Tempo.log("RightClick", "ISObjectClickHandler.doRDoubleClick/doRClick not found - skipping (no-op).")
        return
    end

    local cur = ISObjectClickHandler.doRDoubleClick
    if cur == Tempo.RightClick._wrapper then return end   -- our live wrapper is already on top

    -- OWNERSHIP STAMP (v1.1.0): ISObjectClickHandler lives in media/lua/server, which loads AFTER
    -- client mod files and RECREATES its table on every world load (line 1: `ISObjectClickHandler
    -- = {}`), so no file-load capture of "vanilla" is possible from a client file. Instead we stamp
    -- the LIVE table when we install. A MISSING stamp proves this is a fresh vanilla table for this
    -- world (capture whatever is current -- vanilla, or a foreign wrapper that chained over fresh
    -- vanilla; both are safe because our wrapper CHAINS). A PRESENT stamp with a different function
    -- on top means another mod wrapped OUR live install: re-capturing it would grab a function that
    -- can reach our own wrapper (mutual recursion -> stack overflow), so leave its chain alone --
    -- our wrapper is still active beneath it.
    if ISObjectClickHandler._tempoRCInstalled then
        Tempo.logv("RightClick", "another mod has wrapped doRDoubleClick on top of Tempo - leaving its chain alone (our fix stays active beneath it).")
        return
    end

    Tempo.RightClick._origDoRDouble = cur   -- kept visible for debugging
    -- Fresh closure per install with `orig` as an UPVALUE: even if some mod holds a stale capture
    -- of a previous Tempo wrapper (from an earlier world this session), that old closure keeps its
    -- own original and can never be aliased into a call cycle with this one.
    local orig = cur
    Tempo.RightClick._wrapper = function(object, x, y)
        if orig then orig(object, x, y) end       -- preserve vanilla (harmless seen-check) / chained mods
        if not (Tempo.cfg.rightclick and Tempo.cfg.rightclick.fixDoubleClickEat) then return end
        -- Replicate vanilla's EXACT single-click hold gate: only open on a QUICK press (<500ms),
        -- so a held press (hold-to-aim) is NEVER turned into a menu. lastRClickTime was stamped at
        -- this press's mouse-down by onObjectRightMouseButtonDown (ISObjectClickHandler.lua:398).
        local held = getTimestampMs() - (ISObjectClickHandler.lastRClickTime or 0)
        if held < 500 then
            ISObjectClickHandler.doRClick(object, x, y)
        end
    end

    ISObjectClickHandler.doRDoubleClick = Tempo.RightClick._wrapper
    ISObjectClickHandler._tempoRCInstalled = true   -- dies with the table on the next world load
    Tempo.log("RightClick", "Quick right double-tap now opens the menu (aim-safe, <500ms gated).")
end

-- Install at OnGameStart (after all mods loaded, and re-checked each start for reload safety).
if not Tempo._rightClickDispatch then
    Tempo._rightClickDispatch = function() if Tempo.RightClick and Tempo.RightClick.install then Tempo.RightClick.install() end end
    Events.OnGameStart.Add(Tempo._rightClickDispatch)
end
-- Reference: ISObjectClickHandler doRClick(:23)/doRDoubleClick(:3)/onObjectRightMouseButtonDown(:391)/
-- onObjectRightMouseButtonUp(:413)/500ms gate(:422-423)/lastRClickTime(:398) verified in
-- media/lua/server/ISObjectClickHandler.lua this build. getTimestampMs() verified.
