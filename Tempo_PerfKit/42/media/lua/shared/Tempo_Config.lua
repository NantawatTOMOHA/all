-- path: 42/media/lua/shared/Tempo_Config.lua
-- Tempo - PZ Performance Toolkit | Shared configuration + global namespace
--
-- Loaded from media/lua/shared so it is evaluated BEFORE any client/server module
-- (PZ loads shared -> client/server). This guarantees the Tempo table, config, and
-- verified mod IDs exist before Tempo_Core.lua / Tempo_Perf.lua run.
--
-- Phase 0 scope: this file ONLY defines the namespace, the per-module config table,
-- the verified target-mod IDs used for soft compatibility detection, and a logging
-- helper. It performs no work and registers no events, so it is harmless on a
-- dedicated server (where shared files also load).

Tempo = Tempo or {}                 -- single global namespace; reuse if already present (reload-safe)

Tempo.MOD_ID  = "Tempo_PerfKit"
Tempo.VERSION = "1.2.1"   -- v1.2.1 = B42.21.0 compatibility refresh (SHA re-pin + all three .class rebuilt). v1.2.0 "Control": Options > Mods page +
                          -- Full 3D zombie limit engine patch (v1.1.0 = short-SHA re-pin, fail-closed guards,
                          -- tooltip-framework compatibility, .class rebuilt for 42.20.4)

-- Game build the engine-coupled code was verified/compiled against.
-- NOTE: since B42.20 the game reports a SHORT git hash (zombie.GitVersion.REVISION, 10 chars);
-- 42.19 and earlier reported the full 40-char SHA. Never assume a length -- compare exact strings.
-- The authoritative runtime value is getCore():getGitSha(); Tempo_Core logs it on every game start
-- as "Game build SHA = ..." -- read it from console.txt when re-pinning after a game patch.
Tempo.BUILD_SHA = "4a0e9546ec"   -- B42.21.0 stable (was b0bbce05d5 for 42.20.4, 1aa820d7bb66... for 42.19, 9d7e334cab... for 42.18)

-- The manual_installation/<build> folder the shipped .class patches were built for. User-facing
-- messages compose from this, so a per-patch refresh only edits this file (plus the SHA above).
Tempo.PATCH_BUILD = "42.21.0"

-- Per-module enables / toggles. Every module reads Tempo.cfg.<module>.* and must
-- no-op when disabled. Defaults are the safest setting.
local defaults = {
    debug = false,                  -- master verbose-logging toggle (gated per-message by Tempo.logv)

    perf = {                        -- Phase 0 measurement harness ("the control")
        enabled        = true,      -- sample frame pacing + time tick subscribers
        consoleSummary = true,      -- print a summary to console.txt (throttled to real-time minutes)
    },

    attribute = {                    -- Phase 1 stutter ATTRIBUTION: classify frame-time spikes by context
        enabled          = true,     -- cheap: only does real work on frames slower than the threshold
        spikeThresholdMs = 50,       -- a frame slower than this is counted + classified as a "spike"
        contextWindowMs  = 750,      -- "recent" window for correlating chunk-load / menu activity with a spike
    },

    menusnappy = {                   -- snappier right-click menus; GENERAL (helps every mod, scales with option count)
        calcWidthCache = true,       -- O(n^2)->O(n) menu width calc via a (font,name) measurement memo.
                                     -- Byte-identical to vanilla output; self-validates for the first
                                     -- calibBuilds calcWidth calls and AUTO-DISABLES if results ever differ
                                     -- (e.g. a future patch changes the formula). Safe to leave on.
        calibBuilds    = 50,         -- how many calcWidth results to verify against vanilla before trusting the fast path
    },

    rightclick = {                   -- AIM-SAFE: stop rapid right-clicks being swallowed as empty double-clicks
        fixDoubleClickEat = true,    -- a quick (<500ms) right double-tap opens the menu; held presses (aim) untouched
    },

    -- NOTE: Tempo intentionally does NOT touch UI render FPS / UI Offscreen Rendering (UIFBO).
    -- Those are global display settings; a perf mod overriding them could hurt users on weaker
    -- hardware. With UIFBO off the UI renders natively at the game's framerate.

    uidraw = {                       -- inventory tooltip relayout cache (cuts redundant per-frame tooltip layout)
        tooltipCache = false,        -- OPT-IN (default off since v1.1.0). The cached fast path renders a
                                     -- faithful copy of VANILLA tooltips, so it can only ever be enabled
                                     -- safely when no other mod hooks tooltip rendering. Tempo stands down
                                     -- automatically when it detects TooltipLib or any foreign render hook,
                                     -- but a hook installed before Tempo's files load is not always
                                     -- detectable -- hence opt-in. Leave OFF if you run tooltip mods.
    },

    ui = {                           -- in-game Options > Mods page (v1.2, PZAPI.ModOptions) cosmetics
        enabled = true,              -- register the Tempo page under Options > Mods. false = no page at all (file rules).
        banner = true,               -- the breathing phosphor-green Tempo icon beside the section header.
                                     -- Pure UI, renders only while the Mods tab is open. Off = plain header.
    },

    chunkBudget = {                  -- ENGINE class-shadow (optional manual install): IsoChunkMap chunk-streaming budget.
        enabled  = true,             -- apply the per-frame chunk-finalize time budget (only takes effect if the
                                     -- manual-install IsoChunkMap.class is present; pure no-op otherwise).
        budgetMs = 2.5,              -- ms/frame spent finalizing chunks; the rest stream in over later frames.
                                     -- Lower = smoother traversal but more visible chunk pop-in. Floor 0.25ms.
    },

    renderTune = {                   -- render-tier engine tunables via getPerformance() (lower-risk than IsoZombie AI work)
        lightingFps          = 0,    -- pure-Lua lighting-thread rate (0 = don't touch). Off-thread -> minor main-frame effect; mainly an A/B lever.
        numberZombiesBlended = 10,   -- Lower Value = choppier (vanilla 20). Needs the PerformanceSettings class-shadow (manual install). Lowered to A/B-test
                                     -- cutting distant-zombie animation-blend CPU in dense hordes (trades distant blend smoothness).
                                     -- Set back to 20 for vanilla, or 8 to push harder.
        numberZombies3D      = 510,  -- v1.2: on-screen zombies drawn as full 3D models (vanilla 510 = exact no-op). Below the cap,
                                     -- the LEAST relevant zombies become flat billboard sprites (still visible, still attack).
                                     -- Needs the manual IsoWorld.class. Hard floor 50 (Java clamp), and the Options slider goes to 50.
        banditsCapFloor      = 300,  -- when Bandits2 is loaded the cap is never applied below this: bandits ARE
                                     -- IsoZombies, and a bandit demoted past the cap draws as a generic zombie sprite
                                     -- and (in big scenes) thinks at a throttled rate. The Options slider shows this
                                     -- floor as its minimum when Bandits2 is active. Lower it here only if you accept that.
    },
}

-- Pristine defaults, exposed for the in-game "Reset To Tempo Defaults" button (never mutated:
-- mergeDefaults copies leaves OUT of this table, and everything else writes to Tempo.cfg).
Tempo.DEFAULTS = defaults

-- Merge defaults into any existing cfg (reload-safe): a reload re-evaluating this file must
-- BACKFILL keys added by a newer Tempo version into the persisted table instead of stranding
-- the old table (which would nil-crash modules reading a new key). User-set values are kept.
local function mergeDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            mergeDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end
Tempo.cfg = mergeDefaults(Tempo.cfg or {}, defaults)

-- Verified mod IDs. These are read from each mod's mod.info `id=` field,
-- which differs from the folder name:
--   BetterFPS_B42 is INCOMPATIBLE.
--   We detect these mods for compatibility.
Tempo.TARGET_MOD_IDS = {
    bandits    = "Bandits2",
    theArk     = "TheArk",
    waterpipes = "Waterpipes",
    betterFPS  = "BetterFPS_B42",
}

-- Lightweight prefixed logger. Tempo.log always prints (important lines); Tempo.logv
-- gates on Tempo.cfg.debug so we never spam console.txt during normal play.
function Tempo.log(module, msg)
    print("[" .. Tempo.MOD_ID .. "][" .. tostring(module) .. "] " .. tostring(msg))
end

function Tempo.logv(module, msg)
    if Tempo.cfg.debug then
        Tempo.log(module, msg)
    end
end

-- The running game's git SHA, or nil if unreadable. pcall-guarded: getGitSha() is a verified
-- Core method on current builds, but a future build could remove it.
function Tempo.getGameSha()
    local sha
    pcall(function() sha = getCore():getGitSha() end)
    if sha then return tostring(sha) end
    return nil
end

-- True ONLY when the running build is the exact build Tempo's engine-coupled code was verified
-- against. FAIL-CLOSED (v1.1.0): an unreadable SHA counts as a mismatch -- the modules gated by
-- this COPY vanilla code, and "can't verify" must mean "stand down to vanilla", not "hope".
-- (Before v1.1.0 this failed open, which disabled the safety net on exactly the unknown builds
-- it existed for.)
function Tempo.buildMatches()
    local sha = Tempo.getGameSha()
    if not sha then return false end
    return sha == Tempo.BUILD_SHA
end

-- Real-time report throttle. Events.EveryOneMinute is GAME time: at default day lengths one
-- in-game minute is ~2.5-3.75 REAL seconds (less under fast-forward), so anything reporting on
-- that event raw spams console.txt ~16-24x too often and its stats windows are too small for
-- stable percentiles. Reporters call this with a unique key and only report when it returns
-- true (>= periodMs real ms since the last true), accumulating their window in between.
Tempo._lastRealReport = Tempo._lastRealReport or {}
function Tempo.everyRealMinute(key, periodMs)
    periodMs = periodMs or 60000
    local now = getTimestampMs()
    local last = Tempo._lastRealReport[key]
    if last == nil then
        Tempo._lastRealReport[key] = now   -- seed on first call; first report lands a full period later
        return false
    end
    if (now - last) >= periodMs then
        Tempo._lastRealReport[key] = now
        return true
    end
    return false
end

Tempo.log("Config", "Loaded shared config v" .. Tempo.VERSION .. " (verified build " .. Tempo.BUILD_SHA .. " / " .. Tempo.PATCH_BUILD .. ")")
-- Reference: getActivatedMods()/getModInfoByID verified in ServerSettingsScreen.lua:2303-2306;
-- getCore():getGitSha() verified present in the 42.20.4 jar (returns the short GitVersion.REVISION).
