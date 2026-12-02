-- path: 42/media/lua/client/Tempo_MenuSnappy.lua
-- Tempo - PZ Performance Toolkit | MenuSnappy: general right-click-menu speedup
--
-- WHAT / WHY: vanilla ISContextMenu sizes the menu by calling self:calcWidth() after
-- EVERY option mutation (verified callers: ISContextMenu.lua addOption:885,
-- addOptionOnTop:927, insertOptionAfter:961, insertOptionBefore:1000, removeLastOption:1013).
-- calcWidth (ISContextMenu.lua:616-628) re-measures EVERY option's name via
-- getTextManager():MeasureStringX (a Lua->Java text-measure crossing). Building a menu of
-- N options one-at-a-time therefore costs N+(N-1)+...+1 = O(n^2) Java measure calls. This
-- gets quadratically worse the more mods add options to a single right-click menu, so it is
-- a GENERAL win (helps every mod, no opt-in) that scales with your mod list.
--
-- THE FIX: replace calcWidth with a byte-identical reimplementation that memoizes each
-- (font, name) -> width measurement in a module-level cache shared across all menus. The
-- expensive Java MeasureStringX calls drop from O(n^2) to O(unique option names); the
-- remaining per-call iteration is cheap pure-Lua. Output is IDENTICAL to vanilla because it
-- uses the same formula and the same (deterministic) measurements.
--
-- SAFETY (this overrides a shared vanilla method, the highest-risk surface, so it is hardened):
--   * SELF-VALIDATING: for the first cfg.calibBuilds calls it computes BOTH our result and the
--     original, and if they EVER differ (e.g. a future B42 patch changes the calcWidth formula)
--     it permanently disables itself and falls back to vanilla. So it cannot ship wrong widths.
--   * wrap-and-delegate: captures the original once on the Tempo namespace; reload-safe via an
--     idempotency guard; if another mod already replaced calcWidth we wrap whatever exists and
--     the calibration simply disables us on mismatch (safe coexistence).
--   * installed at OnGameStart (after all mods' files have loaded) so we wrap the final calcWidth.
--   * toggle: Tempo.cfg.menusnappy.calcWidthCache. Client-only file.
--
-- Reference: ISContextMenu:calcWidth + setWidth(calcWidth()) callers verified in local
-- media/lua/client/ISUI/ISContextMenu.lua (this build). getTextManager():MeasureStringX,
-- ISContextMenu global, OnGameStart, EveryOneMinute all verified in local files.

Tempo = Tempo or {}
Tempo.MenuSnappy = Tempo.MenuSnappy or {}

local MS = Tempo.MenuSnappy

-- Runtime state (reload-safe: reuse if present).
MS.active      = (MS.active ~= false)      -- becomes false permanently if calibration ever mismatches
MS.calibrating = (MS.calibrating ~= false) -- true until calibBuilds matches accumulate
MS.calibCount  = MS.calibCount or 0
-- Module-level (font, name) measurement memo, shared across ALL menus and right-clicks so
-- recurring option names ("Grab", "Equip", ...) are measured once total, not once per build.
MS.measure = MS.measure or { font = nil, w = {}, size = 0, gt = nil }
-- Lightweight stats for the EveryOneMinute report.
MS.stats = MS.stats or { calls = 0, misses = 0, hits = 0 }

-- Vanilla calcWidth as it stood when THIS file loaded (refreshes on a full reload). Used by
-- install() to tell a genuine vanilla reset from another mod's wrapper sitting on top of ours
-- (re-capturing the latter would recurse through our own forwarder during calibration).
if not (MS._forwarder and ISContextMenu and ISContextMenu.calcWidth == MS._forwarder) then
    MS._vanillaAtLoad = (ISContextMenu and type(ISContextMenu.calcWidth) == "function") and ISContextMenu.calcWidth or nil
end

-- Byte-identical reimplementation of ISContextMenu:calcWidth with a measurement memo.
-- Mirrors ISContextMenu.lua:616-628 exactly except for the (font,name) cache.
function MS.fastCalcWidth(self)
    local font = self.font
    local m = MS.measure
    if m.font ~= font then              -- font changed -> measurements differ -> reset cache
        m.font = font; m.w = {}; m.size = 0; m.gt = nil
    end
    if m.size > 4000 then               -- cap growth from dynamic option names (counts, item names)
        m.w = {}; m.size = 0
    end
    local wc = m.w
    local tm = getTextManager()
    local stats = MS.stats
    local maxWidth = 0
    for _, k in ipairs(self.options) do
        local name = k.name
        local w = wc[name]
        if w == nil then
            w = tm:MeasureStringX(font, name)
            wc[name] = w; m.size = m.size + 1
            stats.misses = stats.misses + 1
        else
            stats.hits = stats.hits + 1
        end
        if w > maxWidth then maxWidth = w end
    end
    if m.gt == nil then m.gt = tm:MeasureStringX(font, ">") end
    local iconSize = self.itemHgt - 12
    local iconShiftX = 2
    local textForIconShift = iconSize + iconShiftX * 2 + 2
    return math.max(textForIconShift + maxWidth + 24 + m.gt + 4, 100)
end

-- The installed override. Delegates to vanilla when disabled; self-validates during calibration.
function MS.installedCalcWidth(self)
    local orig = MS._origCalcWidth
    -- Defensive: anything unexpected -> exact vanilla behavior.
    if (not MS.active) or (not orig) or (not self.options) or (not self.font)
        or (not (Tempo.cfg.menusnappy and Tempo.cfg.menusnappy.calcWidthCache)) then
        return orig and orig(self) or 100
    end
    MS.stats.calls = MS.stats.calls + 1
    local fast = MS.fastCalcWidth(self)

    if MS.calibrating then
        local vanilla = orig(self)
        if fast ~= vanilla then
            -- Our reimplementation disagrees with vanilla (formula changed this build). Disable forever.
            MS.active = false
            Tempo.log("MenuSnappy", "calcWidth optimization DISABLED (self-check mismatch: fast="
                .. tostring(fast) .. " vanilla=" .. tostring(vanilla) .. "). Falling back to vanilla.")
            return vanilla
        end
        MS.calibCount = MS.calibCount + 1
        local target = (Tempo.cfg.menusnappy and Tempo.cfg.menusnappy.calibBuilds) or 50
        if MS.calibCount >= target then
            MS.calibrating = false
            Tempo.log("MenuSnappy", "calcWidth optimization validated over " .. MS.calibCount
                .. " checks; fast path active.")
        end
        return vanilla   -- during calibration return vanilla (identical) to be maximally safe
    end

    return fast
end

-- Per-window report: proves the reduced work (Java measure calls avoided = cache hits).
function MS.report()
    if not (Tempo.cfg.menusnappy and Tempo.cfg.menusnappy.calcWidthCache) then return end
    if not Tempo.everyRealMinute("menusnappy") then return end   -- EveryOneMinute is game time; report on real minutes
    local s = MS.stats
    if s.calls > 0 then
        Tempo.log("MenuSnappy", string.format(
            "calcWidth: %d calls | MeasureStringX done=%d, avoided(cache hits)=%d | active=%s calibrating=%s",
            s.calls, s.misses, s.hits, tostring(MS.active), tostring(MS.calibrating)))
    end
    s.calls = 0; s.misses = 0; s.hits = 0
end

-- Install at OnGameStart (after all mods' Lua has loaded, so we wrap the FINAL calcWidth).
-- Idempotency is keyed on function IDENTITY (not a one-shot flag, which pre-v1.1.0 left the
-- patch permanently lost after a partial Lua reload reset calcWidth to vanilla): if calcWidth
-- is our forwarder we are live; if it was reset to the file-load vanilla we re-wrap and
-- RE-CALIBRATE against the fresh original; if it is anything else, another mod owns the top of
-- the chain (we may be beneath it) -- leave it alone rather than capture a wrapper-of-our-wrapper.
function MS.install()
    if not (ISContextMenu and type(ISContextMenu.calcWidth) == "function") then
        Tempo.log("MenuSnappy", "ISContextMenu.calcWidth not found - skipping (no-op).")
        return
    end
    if not (Tempo.cfg.menusnappy and Tempo.cfg.menusnappy.calcWidthCache) then
        Tempo.logv("MenuSnappy", "calcWidthCache disabled in config - not installing.")
        return
    end
    local cur = ISContextMenu.calcWidth
    if MS._forwarder and cur == MS._forwarder then return end   -- installed and alive
    if MS._origCalcWidth ~= nil and MS._vanillaAtLoad ~= nil and cur ~= MS._vanillaAtLoad then
        Tempo.logv("MenuSnappy", "calcWidth is owned by another mod's wrapper (we may be chained beneath it) - not re-wrapping.")
        return
    end
    MS._origCalcWidth = cur
    -- Stable forwarder: ISContextMenu.calcWidth always points at this one function object, so
    -- reloads only re-point the impl and the identity check above stays meaningful.
    if not MS._forwarder then
        MS._forwarder = function(self) return MS.installedCalcWidth(self) end
    end
    ISContextMenu.calcWidth = MS._forwarder
    -- (Re-)validate our fast path against the just-captured original before trusting it.
    MS.calibrating = true
    MS.calibCount = 0
    Tempo.log("MenuSnappy", "calcWidth optimization installed (calibrating against vanilla).")
end

if not Tempo._menuSnappyInstallDispatch then
    Tempo._menuSnappyInstallDispatch = function() if Tempo.MenuSnappy and Tempo.MenuSnappy.install then Tempo.MenuSnappy.install() end end
    Events.OnGameStart.Add(Tempo._menuSnappyInstallDispatch)
end

if not Tempo._menuSnappyReportDispatch then
    Tempo._menuSnappyReportDispatch = function() if Tempo.MenuSnappy and Tempo.MenuSnappy.report then Tempo.MenuSnappy.report() end end
    Events.EveryOneMinute.Add(Tempo._menuSnappyReportDispatch)
end
-- Reference: ISContextMenu.calcWidth (ISContextMenu.lua:616-628) + setWidth(calcWidth()) callers
-- (885/927/961/1000/1013); getTextManager():MeasureStringX; Events.OnGameStart/EveryOneMinute - all
-- verified in local game files this build.
