-- path: 42/media/lua/client/Tempo_UIDraw.lua
-- Tempo - PZ Performance Toolkit | UIDraw: inventory tooltip relayout cache
--
-- WHAT: ISToolTipInv:render (media/lua/client/ISUI/ISToolTipInv.lua:43-107) calls item:DoTooltip()
-- TWICE every frame while you hover an inventory item: once measure-only (:63-66) just to learn the
-- tooltip's width/height for positioning, then once for real to draw (:105). The measure pass is a
-- full Java tooltip layout repeated every frame even when the hovered item has not changed. With UI
-- Offscreen Rendering at 144 FPS this can run up to 144x/sec, so it is the heaviest per-frame UI op
-- while browsing inventory.
--
-- FIX: reimplement render faithfully but CACHE the measured (tw, th), keyed on the item's visible
-- state + a 250ms time bucket. On a warm hit we SKIP the measure-only DoTooltip and reuse cached
-- tw/th. The real DRAW pass (:105) still runs every frame, so tooltip CONTENT is always current and
-- correct -- only the advance-sizing is cached. The 250ms bucket in the key bounds any staleness to
-- <=250ms and auto-covers fields not in the key (temperature/freshness/MP container sync).
--
-- SAFETY: delegate to the ORIGINAL render whenever disabled, the key is unavailable, the tooltip
-- object looks unexpected, or there is no cache hit -- in all those cases behavior is exactly vanilla.
-- The only value ever reused is tw/th (advance size); worst case on a missed field is a slightly
-- mis-sized background rectangle for <=250ms (drawn content stays correct), and a post-draw size
-- check drops the cache entry the moment drawn content disagrees with it. Toggle-gated. Client-only.
--
-- TOOLTIP-FRAMEWORK COMPATIBILITY (v1.1.0, the TooltipLib lesson): the fast path renders a faithful
-- copy of VANILLA render, so if another mod has hooked ISToolTipInv.render (TooltipLib's managed
-- hook, or any mod's direct wrapper), installing on top of it would silently drop that mod's tooltip
-- content. This module therefore NEVER displaces a foreign hook: it stands down when TooltipLib is
-- present, and when render is no longer the function we saw at file-load time (i.e. some mod hooked
-- tooltips this session). A hook installed BEFORE this file loads is not always detectable, which is
-- why tooltipCache is OPT-IN (default off) since v1.1.0.
--
-- HONEST SCOPE: a modest, situational win (only while hovering inventory items, only with no other
-- tooltip-touching mods). Its main value is offsetting the extra tooltip cost of high UI render FPS.

Tempo = Tempo or {}
Tempo.UIDraw = Tempo.UIDraw or {}
local UD = Tempo.UIDraw

UD.stats = UD.stats or { hits = 0, misses = 0 }

-- Vanilla ISToolTipInv.render as it stood when THIS file loaded. Vanilla ISUI files load before
-- mod files, and a full Lua reload re-runs both in that order, so this capture refreshes correctly
-- on reload. Guard: if a partial reload re-evaluates us while OUR wrapper is still installed, keep
-- the previous capture instead of capturing ourselves.
if not (UD._wrapper and ISToolTipInv and ISToolTipInv.render == UD._wrapper) then
    UD._vanillaRenderAtLoad = (ISToolTipInv and type(ISToolTipInv.render) == "function") and ISToolTipInv.render or nil
end

-- Key from the hovered item's VISIBLE state + a 250ms bucket. Cheap getters only. Returns nil if
-- anything is unavailable -> caller falls back to the vanilla measure (safe). Guarded so a modded
-- item missing an accessor degrades to nil rather than erroring.
function UD.tooltipKey(self)
    local it = self.item
    if not it then return nil end
    local cond = (it.getCondition and it:getCondition()) or "?"
    local wgt  = (it.getWeight and it:getWeight()) or "?"
    local fav  = (it.isFavorite and it:isFavorite()) or false
    local bucket = math.floor(getTimestampMs() / 250)   -- forces a fresh measure at least ~4x/sec
    return tostring(it) .. "|" .. tostring(cond) .. "|" .. tostring(wgt) .. "|" .. tostring(fav) .. "|" .. tostring(bucket)
end

-- Faithful reimplementation of ISToolTipInv:render with the measure-pass cache.
-- Mirrors ISToolTipInv.lua:43-107 exactly except the measure block (:63-66).
function UD.tooltipRender(self)
    local orig = UD._origTipRender
    -- Bail to exact vanilla on any uncertainty.
    if not (Tempo.cfg.uidraw and Tempo.cfg.uidraw.tooltipCache) then return orig(self) end
    if not (self.tooltip and self.tooltip.setMeasureOnly and self.tooltip.getWidth) then return orig(self) end

    if not ISContextMenu.instance or not ISContextMenu.instance.visibleCheck then
        local mx = getMouseX() + 24
        local my = getMouseY() + 24
        if not self.followMouse then
            mx = self:getX(); my = self:getY()
            if self.anchorBottomLeft then mx = self.anchorBottomLeft.x; my = self.anchorBottomLeft.y end
        end
        local PADX = 0
        self.tooltip:setX(mx + PADX)
        self.tooltip:setY(my)

        -- ---- MEASURE PASS (cached) ----  (vanilla ISToolTipInv.lua:63-66)
        local tw, th
        local key = UD.tooltipKey(self)
        local c = self._tempoTip
        if key and c and c.key == key then
            tw = c.tw; th = c.th
            self.tooltip:setMeasureOnly(false)   -- warm path skipped the measure block; ensure draw renders
            UD.stats.hits = UD.stats.hits + 1
        else
            self.tooltip:setWidth(50)
            self.tooltip:setMeasureOnly(true)
            if self.item then self.item:DoTooltip(self.tooltip) end
            self.tooltip:setMeasureOnly(false)
            tw = self.tooltip:getWidth()
            th = self.tooltip:getHeight()
            if key then self._tempoTip = { key = key, tw = tw, th = th } end
            UD.stats.misses = UD.stats.misses + 1
        end
        -- -------------------------------

        local myCore = getCore()
        local maxX = myCore:getScreenWidth()
        local maxY = myCore:getScreenHeight()

        self.tooltip:setX(math.max(0, math.min(mx + PADX, maxX - tw - 1)))
        if not self.followMouse and self.anchorBottomLeft then
            self.tooltip:setY(math.max(0, math.min(my - th, maxY - th - 1)))
        else
            self.tooltip:setY(math.max(0, math.min(my, maxY - th - 1)))
        end

        if self.contextMenu and self.contextMenu.joyfocus then
            local playerNum = self.contextMenu.player
            self.tooltip:setX(getPlayerScreenLeft(playerNum) + 60)
            self.tooltip:setY(getPlayerScreenTop(playerNum) + 60)
        elseif self.contextMenu and self.contextMenu.currentOptionRect then
            if self.contextMenu.currentOptionRect.height > 32 then
                self:setY(my + self.contextMenu.currentOptionRect.height)
            end
            self:adjustPositionToAvoidOverlap(self.contextMenu.currentOptionRect)
        end

        self:setX(self.tooltip:getX() - PADX)
        self:setY(self.tooltip:getY())
        self:setWidth(tw + PADX)
        self:setHeight(th)

        if self.followMouse and (self.contextMenu == nil) then
            self:adjustPositionToAvoidOverlap({ x = mx - 24 * 2, y = my - 24 * 2, width = 24 * 2, height = 24 * 2 })
        end

        self:drawRect(0, 0, self.width, self.height, self.backgroundColor.a, self.backgroundColor.r, self.backgroundColor.g, self.backgroundColor.b)
        self:drawRectBorder(0, 0, self.width, self.height, self.borderColor.a, self.borderColor.r, self.borderColor.g, self.borderColor.b)
        if self.item then self.item:DoTooltip(self.tooltip) end

        -- Post-draw self-check (v1.1.0): the draw pass just laid out the REAL content. If its size
        -- disagrees with the cached advance size (dynamic content: progress bars, modifier-key
        -- views), drop the cache entry so the NEXT frame re-measures -- bounding staleness to one
        -- frame instead of the 250ms bucket. (ObjectTooltip width only ever GROWS within a pass, so
        -- an equal readback can still hide shrunken content; the 250ms bucket stays as the backstop.)
        local cc = self._tempoTip
        if cc then
            local rw = self.tooltip:getWidth()
            local rh = self.tooltip:getHeight()
            if rw ~= cc.tw or rh ~= cc.th then self._tempoTip = nil end
        end
    end
end

function UD.report()
    if not (Tempo.cfg.uidraw and Tempo.cfg.uidraw.tooltipCache) then return end
    if not Tempo.everyRealMinute("uidraw") then return end   -- EveryOneMinute is game time; report on real minutes
    local s = UD.stats
    local total = s.hits + s.misses
    if total > 0 then
        Tempo.log("UIDraw", string.format("tooltip relayout: skipped(cached)=%d, measured=%d (%.0f%% of measure passes saved)",
            s.hits, s.misses, (s.hits / total) * 100))
    end
    s.hits = 0; s.misses = 0
end

function UD.install()
    if not (Tempo.cfg.uidraw and Tempo.cfg.uidraw.tooltipCache) then
        Tempo.logv("UIDraw", "tooltipCache disabled - not installing.")
        return
    end
    -- Build fail-safe: this module reimplements ISToolTipInv:render (a verbatim copy of vanilla).
    -- On an unknown build that copy could be stale, so stand down to vanilla tooltips rather than
    -- risk mis-rendering. Re-verify the copy and bump Tempo.BUILD_SHA after each game patch.
    if Tempo.buildMatches and not Tempo.buildMatches() then
        Tempo.log("UIDraw", "running build != verified build (" .. tostring(Tempo.BUILD_SHA) .. ") -> standing down to vanilla tooltips until re-verified.")
        return
    end
    if not (ISToolTipInv and type(ISToolTipInv.render) == "function") then
        Tempo.log("UIDraw", "ISToolTipInv.render not found - skipping (no-op).")
        return
    end
    if ISToolTipInv.render == UD._wrapper then return end   -- already installed (reload-safe)

    -- TOOLTIP-FRAMEWORK STAND-DOWN (v1.1.0): never displace another mod's tooltip hook.
    -- (1) Known framework present -> its managed hook owns tooltip rendering; our vanilla-copy fast
    --     path would silently drop every provider mod's content. Stand down entirely.
    if TooltipLib ~= nil then
        Tempo.log("UIDraw", "TooltipLib detected -> tooltip cache standing down (TooltipLib owns tooltip rendering; vanilla behavior preserved).")
        return
    end
    -- (2) render is no longer the function we captured at file load -> some mod hooked tooltips
    --     this session (managed hook or direct wrapper). Leave its chain alone.
    if UD._vanillaRenderAtLoad and ISToolTipInv.render ~= UD._vanillaRenderAtLoad then
        Tempo.log("UIDraw", "another mod has hooked ISToolTipInv.render -> tooltip cache standing down (never displace tooltip mods; vanilla behavior preserved).")
        return
    end

    UD._origTipRender = ISToolTipInv.render   -- pristine vanilla (or the untouched top of chain at file load)
    if not UD._wrapper then
        UD._wrapper = function(self) return UD.tooltipRender(self) end
    end
    ISToolTipInv.render = UD._wrapper
    Tempo.log("UIDraw", "Inventory tooltip relayout cache installed (opt-in; no foreign tooltip hooks detected).")
end

if not Tempo._uiDrawInstallDispatch then
    Tempo._uiDrawInstallDispatch = function() if Tempo.UIDraw and Tempo.UIDraw.install then Tempo.UIDraw.install() end end
    Events.OnGameStart.Add(Tempo._uiDrawInstallDispatch)
end
if not Tempo._uiDrawReportDispatch then
    Tempo._uiDrawReportDispatch = function() if Tempo.UIDraw and Tempo.UIDraw.report then Tempo.UIDraw.report() end end
    Events.EveryOneMinute.Add(Tempo._uiDrawReportDispatch)
end
-- Reference: ISToolTipInv:render (ISToolTipInv.lua:43-107) faithfully mirrored this build;
-- ObjectTooltip setMeasureOnly/getWidth/getHeight; getCore() screen size; Events.OnGameStart/EveryOneMinute verified.
