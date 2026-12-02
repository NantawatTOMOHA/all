-- path: 42/media/lua/client/Tempo_ChunkBudget.lua
-- Tempo - PZ Performance Toolkit | ChunkBudget: companion to the IsoChunkMap engine class-shadow
--
-- This is the OPTIONAL Lua companion to the manual-install engine patch
-- (manual_installation/<Tempo.PATCH_BUILD>/zombie/iso/IsoChunkMap.class). It is 100% SAFE WITHOUT
-- the .class: if the class is not installed, every call no-ops and the rest of Tempo runs normally.
--
-- The engine patch adds a per-frame wall-clock budget to IsoChunkMap.updateInternal()'s chunk-
-- finalize drain -- the cause of the MEASURED 65-71ms multi-chunk traversal freezes (harness:
-- streamBurst + moving+chunk spikes during fast travel). It is self-activating in Java with a
-- 2.5ms default; this module only DETECTS it (sentinel tempoGetVersion()), REPORTS status, applies
-- the user's configured budget/toggle, and WARNS if the game build SHA no longer matches the build
-- the .class was compiled for (the silent-stale-override guard).
--
-- Detection uses the verified Lua-reachable global IsoChunkMap (vanilla calls IsoChunkMap.* e.g.
-- ISWalkToCursor.lua:45). Reload-safe, client-only. The budget itself is client-only in Java
-- (gated on !GameServer.server), so a dedicated server keeps vanilla chunk pacing and needs no .class.

Tempo = Tempo or {}
Tempo.ChunkBudget = Tempo.ChunkBudget or {}

-- Build the shipped IsoChunkMap.class was compiled against (single source: Tempo.BUILD_SHA). Mismatch => stale shadow.
local PINNED_SHA = Tempo.BUILD_SHA

function Tempo.ChunkBudget.apply()
    local cfg = Tempo.cfg.chunkBudget
    if not cfg then return end

    -- Detect the shadow via the sentinel static (only present on the patched .class).
    local ver
    pcall(function()
        if IsoChunkMap and IsoChunkMap.tempoGetVersion then ver = IsoChunkMap.tempoGetVersion() end
    end)

    if not ver then
        Tempo.ChunkBudget.active = false
        Tempo.log("ChunkBudget", "engine shadow NOT installed -> chunk-streaming budget inactive (Lua no-op; everything else runs normally). To enable: copy manual_installation/" .. tostring(Tempo.PATCH_BUILD) .. "/zombie into the PZ install root.")
        return
    end

    -- FAIL-CLOSED stale-shadow guard (v1.1.0; was warn-only): if the running build is not the build
    -- this .class was compiled for -- or the SHA cannot be read at all -- actively DISABLE the Java
    -- budget (it self-activates with a 2.5ms default) and apply nothing. Honest limitation: Lua
    -- cannot unload a class, so a shadow that is BINARY-incompatible with a new build crashes during
    -- world load before any Lua runs; this guard covers the soft-stale case (loads fine, but was
    -- verified against a different build), which must mean vanilla behavior, not "hope".
    local sha = Tempo.getGameSha and Tempo.getGameSha() or nil
    if (not sha) or sha ~= PINNED_SHA then
        Tempo.ChunkBudget.active = false          -- boolean so `if active` reads correctly
        Tempo.ChunkBudget.stale = true
        pcall(function() if IsoChunkMap.tempoSetEnabled then IsoChunkMap.tempoSetEnabled(false) end end)
        Tempo.log("ChunkBudget", "WARNING: game build (" .. tostring(sha or "unreadable") .. ") != the build this IsoChunkMap.class was compiled for (" .. PINNED_SHA .. ") -> chunk-streaming budget DISABLED (stale shadow). Remove the .class (delete it + Steam Verify Integrity) or update Tempo.")
        return
    end
    Tempo.ChunkBudget.active = true

    -- Apply the user's config to the patched class (transient runtime statics; not saved/networked).
    pcall(function()
        if IsoChunkMap.tempoSetEnabled then IsoChunkMap.tempoSetEnabled(cfg.enabled == true) end
        if cfg.budgetMs and IsoChunkMap.tempoSetBudgetMs then IsoChunkMap.tempoSetBudgetMs(cfg.budgetMs) end
    end)
    Tempo.log("ChunkBudget", string.format(
        "engine shadow ACTIVE v%s -> chunk-streaming budget %s, %.2fms/frame (client-only; collapses fast-travel chunk freezes).",
        tostring(ver), (cfg.enabled and "ON" or "OFF"), tonumber(cfg.budgetMs) or 2.5))
end

if not Tempo._chunkBudgetDispatch then
    Tempo._chunkBudgetDispatch = function() if Tempo.ChunkBudget and Tempo.ChunkBudget.apply then Tempo.ChunkBudget.apply() end end
    Events.OnGameStart.Add(Tempo._chunkBudgetDispatch)
end
-- Reference: IsoChunkMap is a Lua-reachable global (ISWalkToCursor.lua:45 uses IsoChunkMap.*);
-- tempoGetVersion/tempoSetEnabled/tempoSetBudgetMs are added by the manual-install IsoChunkMap.class;
-- getCore():getGitSha() verified. Events.OnGameStart verified.
