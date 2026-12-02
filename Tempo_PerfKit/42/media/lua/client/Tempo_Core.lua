-- path: 42/media/lua/client/Tempo_Core.lua
-- Tempo - PZ Performance Toolkit | Core: single dispatch host + soft mod detection
--
-- WHY a single host: many mods each call Events.OnTick.Add with their own handler.
-- Tempo instead registers EXACTLY ONE OnTick handler and lets internal subscribers
-- (the Phase 0 perf sampler today; SchedLib later) ride on it. That keeps Tempo's own
-- per-frame cost to one event dispatch and gives us one place to measure work.
--
-- WHY the stable-dispatcher guard: when a save is reloaded without restarting the
-- game, Lua globals can persist while files re-evaluate. A naive Events.OnTick.Add
-- would then stack a second handler on every reload (the journal documents this exact
-- bug class for The Ark). We register a STABLE closure stored on the global table once;
-- reloads only swap the implementation it forwards to, so there is always exactly one
-- registration that always runs the current code.
--
-- Client-only: this file lives in media/lua/client, so it does not load/run on a
-- dedicated server. The measurement harness is inherently client-side.

Tempo = Tempo or {}
Tempo.Core = Tempo.Core or {}

-- Ordered subscriber registry. Each entry: { name=string, fn=function }.
Tempo.Core.tickSubs = Tempo.Core.tickSubs or {}

-- Per-subscriber timing accumulators, keyed by name: { calls, totalMs, maxMs }.
-- Populated only while Tempo.cfg.perf.enabled. getTimestampMs() is a verified global
-- (used throughout vanilla, e.g. ISChat.lua slow-mode timer, DebugUIs timers).
Tempo.Core.stats = Tempo.Core.stats or {}

-- Register an internal per-tick subscriber. Replacing an existing same-named entry
-- keeps this reload-safe: re-evaluating a file just swaps the stored function.
function Tempo.Core.addTickSubscriber(name, fn)
    for i = 1, #Tempo.Core.tickSubs do
        if Tempo.Core.tickSubs[i].name == name then
            Tempo.Core.tickSubs[i].fn = fn
            return
        end
    end
    Tempo.Core.tickSubs[#Tempo.Core.tickSubs + 1] = { name = name, fn = fn }
    Tempo.logv("Core", "Tick subscriber added: " .. tostring(name))
end

-- The actual per-tick implementation: iterate subscribers, optionally timing each.
-- `numTicks` is whatever OnTick passes; we do not depend on its exact semantics.
-- Each subscriber runs under pcall (v1.1.0) so one faulty subscriber cannot starve the ones after
-- it or error-spam every tick; a distinct error is logged ONCE per subscriber, then suppressed.
function Tempo.Core.onTick(numTicks)
    local subs = Tempo.Core.tickSubs
    local profile = Tempo.cfg.perf and Tempo.cfg.perf.enabled
    local stats = Tempo.Core.stats
    for i = 1, #subs do
        local sub = subs[i]
        local t0
        if profile then t0 = getTimestampMs() end
        local ok, err = pcall(sub.fn, numTicks)
        if not ok then
            err = tostring(err)
            if sub._lastErr ~= err then
                sub._lastErr = err
                Tempo.log("Core", "tick subscriber '" .. tostring(sub.name) .. "' errored (logged once per distinct error): " .. err)
            end
        end
        if profile then
            local dt = getTimestampMs() - t0
            local s = stats[sub.name]
            if not s then s = { calls = 0, totalMs = 0, maxMs = 0 }; stats[sub.name] = s end
            s.calls = s.calls + 1
            s.totalMs = s.totalMs + dt
            if dt > s.maxMs then s.maxMs = dt end
        end
    end
end

-- Reset timing accumulators (called by the Perf reporter after each summary window).
function Tempo.Core.resetStats()
    Tempo.Core.stats = {}
end

-- Soft, READ-ONLY detection of coexisting heavy mods so other modules can DEFER.
-- Uses verified getActivatedMods() -> Java list (iterate :size()/:get(i-1)).
-- Phase 0 changes nothing about other mods; this only observes and logs.
function Tempo.Core.detectMods()
    local detected = { bandits = false, theArk = false, waterpipes = false, betterFPS = false }
    local active = getActivatedMods()
    if active then
        local idset = {}
        for i = 1, active:size() do
            idset[active:get(i - 1)] = true
        end
        detected.bandits    = idset[Tempo.TARGET_MOD_IDS.bandits]    == true
        detected.theArk     = idset[Tempo.TARGET_MOD_IDS.theArk]     == true
        detected.waterpipes = idset[Tempo.TARGET_MOD_IDS.waterpipes] == true
        detected.betterFPS  = idset[Tempo.TARGET_MOD_IDS.betterFPS]  == true
    end
    Tempo.detected = detected

    Tempo.log("Core", string.format(
        "Mod detection -> Bandits2=%s TheArk=%s Waterpipes=%s BetterFPS_B42=%s",
        tostring(detected.bandits), tostring(detected.theArk),
        tostring(detected.waterpipes), tostring(detected.betterFPS)))

    -- Compatibility intent (future modules act on these; Phase 0 only logs it):
    if detected.bandits then
        Tempo.log("Core", "Bandits2 present -> TierArbiter will stay observe-only (never force tiered zombie updates).")
    end
    if detected.betterFPS then
        Tempo.log("Core", "BetterFPS_B42 present -> it is declared incompatible with Bandits2; Tempo will defer overlapping toggles to avoid the same collision.")
    end

    -- Build-SHA baseline: log the game's git SHA. This is the foundation for the future
    -- class-shadow stale-override guard (pin this SHA; warn/disable a shadowed .class if the
    -- installed build changes). Cheap, read-only, useful as a build marker even with no .class yet.
    local sha
    pcall(function() sha = getCore():getGitSha() end)
    if sha then
        Tempo.gameSha = tostring(sha)
        Tempo.log("Core", "Game build SHA = " .. Tempo.gameSha .. " (baseline for future class-shadow guard).")
    end
end

-- Install the single, reload-safe OnTick dispatch host exactly once.
if not Tempo._tickDispatch then
    Tempo._tickDispatch = function(numTicks)
        if Tempo.Core and Tempo.Core.onTick then
            Tempo.Core.onTick(numTicks)
        end
    end
    Events.OnTick.Add(Tempo._tickDispatch)
    Tempo.log("Core", "Single OnTick dispatch host registered.")
end

-- Run mod detection once the game has started (getActivatedMods is valid by then),
-- via the same stable-dispatcher guard so reloads never duplicate the registration.
if not Tempo._detectDispatch then
    Tempo._detectDispatch = function(...)
        if Tempo.Core and Tempo.Core.detectMods then
            Tempo.Core.detectMods(...)
        end
    end
    Events.OnGameStart.Add(Tempo._detectDispatch)
end
-- Reference: Events.OnTick / OnGameStart verified in local game files (e.g. ISFastTeleportMove.lua:20,
-- getActivatedMods() iteration verified in ServerSettingsScreen.lua:2303-2306.
