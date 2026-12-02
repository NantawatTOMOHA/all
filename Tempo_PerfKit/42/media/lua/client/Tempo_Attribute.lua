-- path: 42/media/lua/client/Tempo_Attribute.lua
-- Tempo | Phase 1: stutter ATTRIBUTION
--
-- WHY this exists: the Phase 0 harness tells us a frame was slow (worst-frame ms) but
-- NOT why.
--
-- Contexts captured (all from VERIFIED-safe, cheap reads):
--   * moving        -> player:isPlayerMoving()            (forageSystem.lua:1713 et al.)
--   * recentChunk   -> a LoadGridsquare fired within contextWindowMs (our own counter)
--   * recentMenu    -> our OnFill*ContextMenu stamp within contextWindowMs (our own stamp)
-- A spike can match several at once (e.g. moving AND chunk); counters are co-occurrence,
-- and "uncategorized" counts spikes matching none (the most interesting bucket).
--
-- Client-only file: never loads on a dedicated server.

Tempo = Tempo or {}
Tempo.Attribute = Tempo.Attribute or {}

-- Rolling per-window aggregation (reset each summary). Reload-safe (reuse if present).
Tempo.Attribute.win = Tempo.Attribute.win or {
    spikes = 0,     -- total spikes this window
    moving = 0,     -- spikes that co-occurred with player movement (on foot OR driving)
    driving = 0,    -- spikes while rolling in a vehicle (subset of moving; v1.2)
    chunk  = 0,     -- spikes near a recent chunk load
    menu   = 0,     -- spikes near recent context-menu activity
    uncat  = 0,     -- spikes matching NONE of the above (engine/lighting/GC/mod-tick suspects)
    banditSpk = 0,  -- spikes while loaded bandit count > 0 (Bandits2: BanditZombie.CacheLightBCnt)
    arkEvtSpk = 0,  -- spikes while The Ark scripted-event queue non-empty (#BWOAEventControl.events)
    maxB   = 0,     -- peak loaded bandit count seen at a spike this window
    maxZ   = 0,     -- peak loaded zombie count seen at a spike this window
    streamBurst = 0,-- micro-stutter frames (25ms..threshold) while moving into fresh chunks = Phase C gate
    worstMs  = 0,   -- worst single spike this window
    worstCtx = "",  -- its context string
}

-- Lightweight signals stamped by our own passive listeners.
Tempo.Attribute.lastChunkLoadMs = Tempo.Attribute.lastChunkLoadMs or 0
Tempo.Attribute.lastMenuMs      = Tempo.Attribute.lastMenuMs or 0
Tempo.Attribute.chunkLoadsWin   = Tempo.Attribute.chunkLoadsWin or 0  -- chunk loads this window (streaming pressure)

local function resetWindow()
    local w = Tempo.Attribute.win
    w.spikes = 0; w.moving = 0; w.driving = 0; w.chunk = 0; w.menu = 0; w.uncat = 0
    w.banditSpk = 0; w.arkEvtSpk = 0; w.maxB = 0; w.maxZ = 0; w.streamBurst = 0
    w.worstMs = 0; w.worstCtx = ""
    Tempo.Attribute.chunkLoadsWin = 0
end

-- Called by the Perf frame sampler for every valid frame. Self-gates and is cheap.
function Tempo.Attribute.onFrame(dt, now)
    local cfg = Tempo.cfg.attribute
    if not (cfg and cfg.enabled) then return end

    local w = Tempo.Attribute.win

    -- Micro-stutter streaming-burst gate (25ms .. spike threshold, while moving into fresh chunks).
    -- This is the signal that decides whether the Phase C chunk-streaming budget is justified.
    if dt >= 25 and dt < cfg.spikeThresholdMs then
        if (now - Tempo.Attribute.lastChunkLoadMs) < cfg.contextWindowMs then
            local p = getPlayer()
            if p and (p:isPlayerMoving() == true or Tempo.Attribute.isDriving(p)) then w.streamBurst = w.streamBurst + 1 end
        end
    end

    if dt <= cfg.spikeThresholdMs then return end   -- below this, only the streaming-burst gate above runs

    w.spikes = w.spikes + 1

    local cw = cfg.contextWindowMs

    -- moving: getPlayer() is the cheap local-player global; spikes are rare so this is fine.
    -- v1.2: isPlayerMoving() is FALSE while seated in a vehicle (found in the v1.2 A/B drives, where
    -- every window read moving=0), so vehicle travel is detected separately and counted as both
    -- moving and driving.
    local moving, driving = false, false
    local player = getPlayer()
    if player then
        moving = player:isPlayerMoving() == true
        driving = Tempo.Attribute.isDriving(player)
        if driving then moving = true end
    end

    local recentChunk = (now - Tempo.Attribute.lastChunkLoadMs) < cw
    local recentMenu  = (now - Tempo.Attribute.lastMenuMs) < cw

    if moving      then w.moving = w.moving + 1 end
    if driving     then w.driving = (w.driving or 0) + 1 end   -- `or 0`: a window table persisted from a pre-1.2 reload has no driving key
    if recentChunk then w.chunk  = w.chunk + 1 end
    if recentMenu  then w.menu   = w.menu + 1 end
    if not (moving or recentChunk or recentMenu) then w.uncat = w.uncat + 1 end

    -- Read-only correlation with heavy-mod activity. We sample VERIFIED plain-Lua fields the
    -- mods expose, guarded by presence (a nil global just means that mod is absent). These reads
    -- happen ONLY on a spike (rare), so cost is negligible, and we NEVER write them.
    local bandits, zombies, arkEvents
    if BanditZombie then                                   -- Bandits2: BanditZombie.lua:13/17/146-147
        bandits = BanditZombie.CacheLightBCnt              -- live loaded bandit count
        zombies = BanditZombie.CacheLightZCnt              -- live loaded zombie count
    end
    if BWOAEventControl and BWOAEventControl.events then   -- The Ark: BWOAEventControl.lua:12
        arkEvents = #BWOAEventControl.events               -- pending scripted-event queue depth
    end
    if bandits and bandits > 0 then
        w.banditSpk = w.banditSpk + 1
        if bandits > w.maxB then w.maxB = bandits end
    end
    if zombies and zombies > w.maxZ then w.maxZ = zombies end
    if arkEvents and arkEvents > 0 then w.arkEvtSpk = w.arkEvtSpk + 1 end

    if dt > w.worstMs then
        w.worstMs = dt
        w.worstCtx = string.format("mv=%s chunk=%s menu=%s b=%s z=%s arkEvt=%s",
            moving and "Y" or "N", recentChunk and "Y" or "N", recentMenu and "Y" or "N",
            bandits and tostring(bandits) or "-", zombies and tostring(zombies) or "-",
            arkEvents and tostring(arkEvents) or "-")
    end
end

-- True when the local player is in a vehicle that is actually rolling (> 1 km/h). Vanilla API:
-- IsoPlayer:getVehicle() (nil when on foot) and BaseVehicle:getCurrentSpeedKmHour(), both used
-- throughout vanilla client Lua. pcall-guarded so a modded vehicle missing either method is "not driving".
function Tempo.Attribute.isDriving(player)
    local driving = false
    pcall(function()
        local veh = player and player:getVehicle()
        if veh then
            local kmh = veh:getCurrentSpeedKmHour()
            if kmh and math.abs(kmh) > 1 then driving = true end
        end
    end)
    return driving
end

-- Passive signal stamps (do NO work beyond a timestamp/counter):
function Tempo.Attribute.onLoadGridsquare(square)
    Tempo.Attribute.lastChunkLoadMs = getTimestampMs()
    Tempo.Attribute.chunkLoadsWin = Tempo.Attribute.chunkLoadsWin + 1
end

function Tempo.Attribute.onMenuActivity()
    Tempo.Attribute.lastMenuMs = getTimestampMs()
end

-- Per-window summary to console.txt; throttled to REAL-time minutes (EveryOneMinute is game time),
-- accumulating the window in between. Never runs per frame.
function Tempo.Attribute.report()
    local cfg = Tempo.cfg.attribute
    if not (cfg and cfg.enabled) then return end
    if not Tempo.everyRealMinute("attrib") then return end
    local w = Tempo.Attribute.win
    -- Loaded zombies near the player, to normalize micro-stutter against horde size.
    -- pcall-guarded chain (getCell():getZombieList():size()); falls back to Bandits' cached count.
    local zeds
    pcall(function()
        local p = getPlayer()
        if p and p.getCell then
            local cell = p:getCell()
            if cell and cell.getZombieList then zeds = cell:getZombieList():size() end
        end
    end)
    if (not zeds) and BanditZombie and BanditZombie.CacheLightZCnt then zeds = BanditZombie.CacheLightZCnt end

    Tempo.log("Attrib", string.format(
        "Spikes>%dms: total=%d | moving=%d (driving=%d) chunk=%d menu=%d uncat=%d | banditSpk=%d(maxB=%d maxZ=%d) arkEvtSpk=%d | streamBurst25-50=%d | chunkLoads/win=%d | zedsNow=%s | worst=%dms [%s]",
        cfg.spikeThresholdMs, w.spikes, w.moving, (w.driving or 0), w.chunk, w.menu, w.uncat,
        w.banditSpk, w.maxB, w.maxZ, w.arkEvtSpk, w.streamBurst,
        Tempo.Attribute.chunkLoadsWin, tostring(zeds or "?"), w.worstMs, (w.worstCtx ~= "" and w.worstCtx or "n/a")))
    resetWindow()
end

-- Register passive listeners + the reporter, each behind a stable-dispatcher guard so a
-- save reload never stacks duplicates (mirrors Tempo_Core.lua). LoadGridsquare verified
-- (DebugScenarios.lua:101); OnFill*ContextMenu are listed events, each guarded
-- with `if Events.X` so a missing event name no-ops instead of erroring.
if not Tempo.Attribute._loadGSDispatch then
    Tempo.Attribute._loadGSDispatch = function(square)
        if Tempo.Attribute and Tempo.Attribute.onLoadGridsquare then Tempo.Attribute.onLoadGridsquare(square) end
    end
    Events.LoadGridsquare.Add(Tempo.Attribute._loadGSDispatch)
    Tempo.log("Attrib", "LoadGridsquare signal registered.")
end

if not Tempo.Attribute._worldMenuDispatch then
    Tempo.Attribute._worldMenuDispatch = function()
        if Tempo.Attribute and Tempo.Attribute.onMenuActivity then Tempo.Attribute.onMenuActivity() end
    end
    if Events.OnFillWorldObjectContextMenu then
        Events.OnFillWorldObjectContextMenu.Add(Tempo.Attribute._worldMenuDispatch)
    end
end

if not Tempo.Attribute._invMenuDispatch then
    Tempo.Attribute._invMenuDispatch = function()
        if Tempo.Attribute and Tempo.Attribute.onMenuActivity then Tempo.Attribute.onMenuActivity() end
    end
    if Events.OnFillInventoryObjectContextMenu then
        Events.OnFillInventoryObjectContextMenu.Add(Tempo.Attribute._invMenuDispatch)
    end
end

if not Tempo.Attribute._reportDispatch then
    Tempo.Attribute._reportDispatch = function()
        if Tempo.Attribute and Tempo.Attribute.report then Tempo.Attribute.report() end
    end
    Events.EveryOneMinute.Add(Tempo.Attribute._reportDispatch)
    Tempo.log("Attrib", "Spike attribution registered (threshold " .. tostring(Tempo.cfg.attribute.spikeThresholdMs) .. "ms).")
end
-- Reference: isPlayerMoving() (forageSystem.lua:1713), Events.LoadGridsquare (DebugScenarios.lua:101),
-- Events.EveryOneMinute (SCampfireSystem.lua:183), getTimestampMs()/getPlayer() verified in local files.
-- OnFill*ContextMenu listed preferred events; guarded so absence no-ops.
