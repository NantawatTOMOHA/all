-- path: 42/media/lua/client/Tempo_RenderTune.lua
-- Tempo - PZ Performance Toolkit | RenderTune: render-tier engine tunables via getPerformance()
--
-- Three LOWER-RISK, client-side, MP-safe knobs for the dense-horde frame -- a safer route than the
-- shelved IsoZombie AI stagger. 100% safe WITHOUT any .class (each knob no-ops if its class is absent;
-- the two class-backed knobs are INDEPENDENTLY optional -- each shadow is self-contained).
--
--   1. lightingFps (PURE LUA, no .class): getPerformance():setLightingFPS(n). The lighting thread
--      runs OFF the main loop, so this barely moves main-frame time -- it's a free knob + an A/B
--      confirmation lever (proves lighting is NOT the dense-frame culprit). Default 0 = don't touch.
--   2. numberZombiesBlended (requires the PerformanceSettings class-shadow): how many of the NEAREST
--      zombies take the expensive per-zombie animation-BLEND path (vanilla 20); the rest fall to the
--      cheaper shared-skeleton fast path. Lowering it (e.g. 8-10) can cut anim-blend CPU in dense
--      hordes, trading distant-zombie blend smoothness. Default 20 = vanilla no-op. Render-tier +
--      client-only (IsoWorld.sceneCullZombies; dedicated server never renders) -> no server .class.
--   3. numberZombies3D (v1.2; requires the IsoWorld class-shadow): the "Full 3D zombie limit" --
--      how many on-screen zombies get full skinned 3D models per frame (vanilla 510). sceneCullZombies
--      relevance-sorts (visible/near/threatening first) and demotes only the LEAST relevant past the
--      cap to their billboard sprite: still visible, still simulated, still attack. Default 510 =
--      vanilla no-op. Bandits2 floor 300 (see step 3). The biggest CPU+GPU lever in dense hordes.
--
-- Per the engine analysis, MOST of the 24-40ms dense frame is STRUCTURAL (native zombie
-- population + IsoZombie AI + Bandits (if installed) Lua + skinned-mesh GPU draw on BOTH anim paths).
-- numberZombiesBlended only helps the SUBSET of distant zombies eligible for the fast path, so its
-- gain is bounded and MUST be A/B-measured via the harness. This module is the measurement lever.
-- Client-only, reload-safe.

Tempo = Tempo or {}
Tempo.RenderTune = Tempo.RenderTune or {}

local PINNED_SHA = Tempo.BUILD_SHA

function Tempo.RenderTune.apply()
    local cfg = Tempo.cfg.renderTune
    if not cfg then return end
    local perf = getPerformance and getPerformance() or nil
    if not perf then return end

    -- 1. lightingFps (pure Lua; works with or without any shadow). Off-thread -> minor main-frame effect.
    if cfg.lightingFps and cfg.lightingFps > 0 then
        pcall(function() perf:setLightingFPS(cfg.lightingFps) end)
        Tempo.log("RenderTune", "lightingFps -> " .. tostring(cfg.lightingFps) .. " (off-thread; mainly useful for A/B testing).")
    end

    -- FAIL-CLOSED stale-shadow guard (v1.1.0; was warn-only): both engine knobs below are only
    -- applied when the running build is the exact build the shipped classes were built for. On a
    -- mismatch -- or an unreadable SHA -- everything stays at vanilla. Computed once, used by both.
    local sha = Tempo.getGameSha and Tempo.getGameSha() or nil
    local buildOk = (sha ~= nil) and (sha == PINNED_SHA)
    Tempo.RenderTune.stale = false

    -- 2. numberZombiesBlended (needs the PerformanceSettings class-shadow; sentinel-gated).
    -- Each shadow is SELF-CONTAINED and independently optional: this block never returns early, so a
    -- user with only the IsoWorld class still gets the model cap below.
    local ver
    pcall(function() if perf.tempoGetVersion then ver = perf:tempoGetVersion() end end)
    if not ver then
        Tempo.RenderTune.animLodActive = false
        if cfg.numberZombiesBlended and cfg.numberZombiesBlended ~= 20 then
            Tempo.log("RenderTune", "numberZombiesBlended override requested but the PerformanceSettings shadow is NOT installed -> no-op. Copy manual_installation/" .. tostring(Tempo.PATCH_BUILD) .. "/zombie into the PZ install root to enable.")
        end
    elseif not buildOk then
        Tempo.RenderTune.animLodActive = false    -- boolean so `if animLodActive` reads correctly
        Tempo.RenderTune.stale = true
        Tempo.log("RenderTune", "WARNING: game build (" .. tostring(sha or "unreadable") .. ") != compiled build (" .. PINNED_SHA .. ") -> the PerformanceSettings.class shadow may be STALE; leaving numberZombiesBlended at vanilla. Remove the .class (delete + Verify Integrity) or update Tempo.")
    else
        Tempo.RenderTune.animLodActive = true
        local n = cfg.numberZombiesBlended or 20
        pcall(function() perf:tempoSetNumberZombiesBlended(n) end)
        local applied
        pcall(function() applied = perf:tempoGetNumberZombiesBlended() end)
        Tempo.log("RenderTune", string.format(
            "anim-blend LOD shadow ACTIVE v%s -> numberZombiesBlended=%s (vanilla 20; lower = fewer distant-zombie blends, more CPU saved in dense hordes). %s",
            tostring(ver), tostring(applied),
            (tonumber(applied) == 20) and "[no-op at 20 -- set lower in cfg.renderTune to A/B test]" or "[ACTIVE override]"))
    end

    -- 3. numberZombies3D (v1.2; needs the IsoWorld class-shadow; sentinel-gated). The cap on how many
    -- on-screen zombies get full skinned 3D models per frame (vanilla 510). IsoWorld.sceneCullZombies
    -- relevance-sorts zombies (visible / near / threatening first), so the cap only ever demotes the
    -- LEAST relevant ones to their billboard sprite -- still visible, still simulated, still attack.
    -- Statics on the exposed IsoWorld class global, exactly the proven IsoChunkMap sentinel pattern.
    local capVer
    pcall(function() if IsoWorld and IsoWorld.tempoGetCapVersion then capVer = IsoWorld.tempoGetCapVersion() end end)
    local wantCap = tonumber(cfg.numberZombies3D) or 510
    if not capVer then
        Tempo.RenderTune.capActive = false
        if wantCap ~= 510 then
            Tempo.log("RenderTune", "numberZombies3D override requested but the IsoWorld shadow is NOT installed -> no-op (vanilla 510). Copy manual_installation/" .. tostring(Tempo.PATCH_BUILD) .. "/zombie into the PZ install root to enable.")
        end
    elseif not buildOk then
        Tempo.RenderTune.capActive = false
        Tempo.RenderTune.stale = true
        Tempo.log("RenderTune", "WARNING: game build (" .. tostring(sha or "unreadable") .. ") != compiled build (" .. PINNED_SHA .. ") -> the IsoWorld.class shadow may be STALE; leaving the 3D model cap at vanilla. Remove the .class (delete + Verify Integrity) or update Tempo.")
    else
        local cap = wantCap
        -- Bandits2 guard: in big scenes Bandits force-enables tiered zombie updates, and culled
        -- (billboarded) bandits then wander-throttle; keep enough 3D slots that engaged bandits never
        -- get demoted. Verified in Bandits' own BanditZombie.lua (setOptionTieredZombieUpdates toggle).
        local floor = tonumber(cfg.banditsCapFloor) or 300
        if Tempo.detected and Tempo.detected.bandits and cap < floor then
            Tempo.log("RenderTune", "Bandits2 detected -> 3D model cap floored at " .. tostring(floor) .. " (requested " .. tostring(cap) .. ") so engaged bandits keep their 3D models and full update rate. (cfg.renderTune.banditsCapFloor)")
            cap = floor
        end
        -- Effective blended = min(cap, blended); never let the cap starve the blend budget.
        local blended = tonumber(cfg.numberZombiesBlended) or 20
        if cap < blended then cap = blended end
        pcall(function() IsoWorld.tempoSetNumberZombies3D(cap) end)   -- Java clamps again to [50, 510]
        local appliedCap
        pcall(function() appliedCap = IsoWorld.tempoGetNumberZombies3D() end)
        Tempo.RenderTune.capActive = true
        Tempo.log("RenderTune", string.format(
            "3D model cap shadow ACTIVE v%s -> numberZombies3D=%s (vanilla 510; zombies past the cap draw as sprites, stay visible and active). %s",
            tostring(capVer), tostring(appliedCap),
            (tonumber(appliedCap) == 510) and "[no-op at 510 -- lower it in Options > Mods > Tempo to use]" or "[ACTIVE override]"))
    end
end

if not Tempo._renderTuneDispatch then
    Tempo._renderTuneDispatch = function() if Tempo.RenderTune and Tempo.RenderTune.apply then Tempo.RenderTune.apply() end end
    Events.OnGameStart.Add(Tempo._renderTuneDispatch)
end
-- Reference: getPerformance() returns PerformanceSettings (vanilla getPerformance():setLightingFPS/getFogQuality/isFramerateUncapped);
-- tempoGetVersion/tempoSetNumberZombiesBlended added by the manual-install PerformanceSettings.class;
-- numberZombiesBlended consumed by IsoWorld.sceneCullZombies (client render path). getCore():getGitSha() verified.
