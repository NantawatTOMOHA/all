-- path: 42/media/lua/client/Tempo_Perf.lua
-- Tempo - PZ Performance Toolkit | Measurement harness (frame-time DISTRIBUTION)
--
-- WHY v2 distribution: an avg/min/max + a single ">50ms" counter cannot see the felt
-- "characteristic PZ sluggishness", which lives as frame-time JITTER and bad 1%-lows in the
-- 25-40ms band BELOW the old 50ms threshold. This harness computes a true distribution from the
-- per-frame getTimestampMs deltas we ALREADY collect on Events.OnRenderTick -- no new event, no
-- per-frame allocation, ~6 extra integer ops per frame (runtime cost ~0). Its entire value is
-- letting every later decision be made on real numbers instead of guesses.
--
-- It samples TWO timelines:
--   * RENDER: dt between OnRenderTick calls (what you see / feel).
--   * LOGIC:  dt between OnTick calls (the sim cadence), via a Core tick subscriber.
-- Comparing render-p99 vs tick-p99 tells us render-bound vs sim-bound -- which decides which
-- engine subsystem (if any) is worth targeting later.
--
-- Client-only file. Reference: getTimestampMs / Events.OnRenderTick / EveryOneMinute verified.

Tempo = Tempo or {}
Tempo.Perf = Tempo.Perf or {}

-- Fixed frame-time bin ladder (ms). 8 edges -> 9 bins. The 25-33 and 33-50 bins are the
-- "felt-but-previously-invisible" micro-stutter band.
local BIN_EDGES = { 8, 12, 16, 20, 25, 33, 50, 83 }
local NBINS = #BIN_EDGES + 1

local function newDist()
    return { n = 0, sum = 0, sumSq = 0, min = nil, max = 0, prev = nil,
             sumPace = 0, paceSpikes = 0, bins = { 0, 0, 0, 0, 0, 0, 0, 0, 0 } }
end

-- Reload-safe distribution state.
Tempo.Perf.renderDist = Tempo.Perf.renderDist or newDist()
Tempo.Perf.tickDist   = Tempo.Perf.tickDist or newDist()
Tempo.Perf._lastTickMs = Tempo.Perf._lastTickMs or nil

local function binIndex(dt)
    for i = 1, #BIN_EDGES do
        if dt < BIN_EDGES[i] then return i end
    end
    return NBINS
end

-- Add one frame delta. Ignores absurd gaps (pause/alt-tab/loading) so they don't pollute stats.
local function distAdd(d, dt)
    if dt < 0 or dt >= 1000 then d.prev = nil; return end
    d.n = d.n + 1
    d.sum = d.sum + dt
    d.sumSq = d.sumSq + dt * dt
    if (d.min == nil) or (dt < d.min) then d.min = dt end
    if dt > d.max then d.max = dt end
    d.bins[binIndex(dt)] = d.bins[binIndex(dt)] + 1
    if d.prev then
        local pc = dt - d.prev; if pc < 0 then pc = -pc end
        d.sumPace = d.sumPace + pc
        if pc > 8 then d.paceSpikes = d.paceSpikes + 1 end
    end
    d.prev = dt
end

-- Approximate percentile (ms) by walking the cumulative histogram and interpolating in-bin.
local function percentile(d, p)
    if d.n == 0 then return 0 end
    local target = p / 100 * d.n
    local cum, lower = 0, 0
    for i = 1, NBINS do
        local upper = BIN_EDGES[i] or d.max
        if upper < lower then upper = lower end
        local c = d.bins[i]
        if c > 0 and (cum + c) >= target then
            return lower + (upper - lower) * ((target - cum) / c)
        end
        cum = cum + c
        lower = upper
    end
    return d.max
end

local function distReset(d)
    d.n = 0; d.sum = 0; d.sumSq = 0; d.min = nil; d.max = 0; d.prev = nil
    d.sumPace = 0; d.paceSpikes = 0
    for i = 1, NBINS do d.bins[i] = 0 end
end

-- RENDER sampler (Events.OnRenderTick). Cheap: two timestamp reads + the distAdd ops.
function Tempo.Perf.onRenderTick()
    if not Tempo.cfg.perf.enabled then return end
    local now = getTimestampMs()
    local last = Tempo.Perf._lastRenderMs
    if last then
        local dt = now - last
        distAdd(Tempo.Perf.renderDist, dt)
        -- Hand the real frame delta to the spike classifier (attribution) if loaded.
        if Tempo.Attribute and Tempo.Attribute.onFrame then Tempo.Attribute.onFrame(dt, now) end
    end
    Tempo.Perf._lastRenderMs = now
end

-- LOGIC sampler, driven by Core's single OnTick host (registered as a tick subscriber below).
function Tempo.Perf.onTickSample()
    if not Tempo.cfg.perf.enabled then return end
    local now = getTimestampMs()
    if Tempo.Perf._lastTickMs then
        distAdd(Tempo.Perf.tickDist, now - Tempo.Perf._lastTickMs)
    end
    Tempo.Perf._lastTickMs = now
end

-- Generic timing wrapper (kept for ad-hoc profiling of specific functions; accumulates to Core.stats).
function Tempo.Perf.wrap(name, fn)
    return function(...)
        if not Tempo.cfg.perf.enabled then return fn(...) end
        local t0 = getTimestampMs()
        local a, b, c, d = fn(...)
        local dt = getTimestampMs() - t0
        local s = Tempo.Core.stats[name]
        if not s then s = { calls = 0, totalMs = 0, maxMs = 0 }; Tempo.Core.stats[name] = s end
        s.calls = s.calls + 1; s.totalMs = s.totalMs + dt
        if dt > s.maxMs then s.maxMs = dt end
        return a, b, c, d
    end
end

local function fmtDist(label, d)
    if d.n == 0 then return string.format("%s n=0 (idle/paused)", label) end
    local mean = d.sum / d.n
    local var = d.sumSq / d.n - mean * mean
    local stddev = (var > 0) and math.sqrt(var) or 0
    local jitter = (mean > 0) and (100 * stddev / mean) or 0
    local p99 = percentile(d, 99)
    local oneLow = (p99 > 0) and (1000 / p99) or 0
    local micro = 100 * (d.bins[6] + d.bins[7]) / d.n   -- 25-33 + 33-50 ms band
    local pace = (d.n > 1) and (d.sumPace / (d.n - 1)) or 0
    return string.format(
        "%s n=%d mean=%.1f p50=%.1f p95=%.1f p99=%.1f p99.9=%.1f 1%%low=%.0fFPS jitter=%.0f%% pacing=%.1fms/%d microStut=%.0f%%",
        label, d.n, mean, percentile(d, 50), percentile(d, 95), p99, percentile(d, 99.9),
        oneLow, jitter, pace, d.paceSpikes, micro)
end

-- Per-window report. Registered on EveryOneMinute, which is GAME time (~2.5-3.75 REAL seconds at
-- default day lengths, less under fast-forward) -- so the report throttles itself to real-time
-- minutes (v1.1.0). Between reports the distributions simply keep accumulating, which also gives
-- each window enough samples (~3600+ frames at 60fps) for stable p99/p99.9.
function Tempo.Perf.report()
    if not (Tempo.cfg.perf.enabled and Tempo.cfg.perf.consoleSummary) then return end
    if not Tempo.everyRealMinute("perf") then return end
    Tempo.log("Perf", fmtDist("Render", Tempo.Perf.renderDist))
    Tempo.log("Perf", fmtDist("Logic ", Tempo.Perf.tickDist))
    -- Per-subscriber tick cost (only Tempo's own subscribers; foreign listeners aren't introspectable).
    for name, s in pairs(Tempo.Core.stats) do
        if s.calls > 0 then
            Tempo.log("Perf", string.format("  tickSub '%s': calls=%d totalMs=%.1f maxMs=%.2f",
                name, s.calls, s.totalMs, s.maxMs))
        end
    end
    distReset(Tempo.Perf.renderDist)
    distReset(Tempo.Perf.tickDist)
    if Tempo.Core and Tempo.Core.resetStats then Tempo.Core.resetStats() end
end

-- Register render sampler (single OnRenderTick) + reporter (EveryOneMinute), reload-safe.
if not Tempo._renderDispatch then
    Tempo._renderDispatch = function() if Tempo.Perf and Tempo.Perf.onRenderTick then Tempo.Perf.onRenderTick() end end
    Events.OnRenderTick.Add(Tempo._renderDispatch)
    Tempo.log("Perf", "Frame-distribution sampler registered on OnRenderTick.")
end
if not Tempo._reportDispatch then
    Tempo._reportDispatch = function() if Tempo.Perf and Tempo.Perf.report then Tempo.Perf.report() end end
    Events.EveryOneMinute.Add(Tempo._reportDispatch)
end
-- Logic sampler rides Core's single OnTick host (no extra OnTick registration).
if Tempo.Core and Tempo.Core.addTickSubscriber then
    Tempo.Core.addTickSubscriber("perfTickDist", Tempo.Perf.onTickSample)
end
-- Reference: Events.OnRenderTick (JoyPadSetup.lua:1218), EveryOneMinute (SCampfireSystem.lua:183),
-- getTimestampMs (ISChat.lua) verified. No global engine FPS getter exists; we derive from deltas.
