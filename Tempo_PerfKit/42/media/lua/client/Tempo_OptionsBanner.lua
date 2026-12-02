-- path: 42/media/lua/client/Tempo_OptionsBanner.lua
-- Tempo - PZ Performance Toolkit | OptionsBanner: the breathing phosphor-green Tempo icon
--
-- WHAT: a tiny custom UI element injected next to Tempo's section header on the vanilla
-- Options > Mods page (the PZAPI.ModOptions page built by MainOptions.lua). It draws the Tempo
-- icon tinted with a colour that "breathes" between a dark phosphor green and a bright cyber
-- green -- early-90s terminal vibes -- driven by ABSOLUTE time (getTimestampMs), so the pulse is
-- identical at any framerate and never stutters with the game.
--
-- HOW (verified against B42.20.4 vanilla, MainOptions.lua):
--   * addModOptionsPanel() builds one shared "Mods" tab; every registered page becomes a section
--     whose header is `addHorizontalLine(y, getText(page.name))` -> an ISLabel (UIFont.Medium,
--     x=50) added to that tab's mainPanel (ISPanelJoypad, scrollChildren=true). The label keeps
--     its text in `.name`, so we can find OUR header by text after the build.
--   * The Mods tab is reachable post-build as MainOptions.instance.tabs:getView(<mods tab title>).
--     MainOptions.instance is (re)assigned on every construction, both the main-menu build
--     (vanilla OnMainMenuEnter) and the in-game build (vanilla OnGameStart), so injecting from
--     Tempo's own handlers for those two events -- which run AFTER vanilla's -- always sees the
--     fresh panel. Injection is idempotent per panel (marker field).
--   * The vanilla "centre children" pass never runs on the Mods tab (only display/ui/audio/
--     accessibility/multiplayer), so our element is never shifted after placement. It is a
--     child of the scrolling panel, so it scrolls with its header.
--   * Rendering: ISUIElement:drawTextureScaled(tex, x, y, w, h, a, r, g, b) tints the texture
--     multiplicatively -- the shipped icon is WHITE on transparent, so the tint IS the colour.
--     render() only runs while the Mods tab is visible: zero cost the rest of the time.
--
-- SAFETY / CHARTER: pure UI, additive, no vanilla function replaced, no other mod's elements
-- touched (we only ever add a child next to our own header). Missing texture, missing API, or
-- any layout surprise => silently skip (pcall-guarded); the options page works without it.
-- Toggle: Tempo.cfg.ui.banner. Client-only file.

Tempo = Tempo or {}
Tempo.Banner = Tempo.Banner or {}
local TB = Tempo.Banner

-- Palette + timing. Colours are 0..1 RGB. Change these to retune the vibe.
TB.COLOR_DARK   = { r = 0.03, g = 0.24, b = 0.10 }   -- phosphor dark green  (#083D1A)
TB.COLOR_BRIGHT = { r = 0.22, g = 1.00, b = 0.08 }   -- cyber green          (#39FF14)
TB.PERIOD_MS    = 3200                               -- one full breath (dark -> bright -> dark)
TB.GLOW         = true                               -- soft halo pass behind the icon
TB.TINT_HEADER  = true                               -- breathe the section title text too
TB.TEXTURE_PATH = "media/ui/Tempo/tempo_icon.png"    -- white-on-transparent, square (see asset spec)
TB.PAD          = 6                                  -- px gap between icon and header text

-- Breath phase 0..1 from absolute time: raised cosine => smooth ease at both ends, no snap.
function TB.phase(nowMs)
    local t = (nowMs % TB.PERIOD_MS) / TB.PERIOD_MS
    return 0.5 - 0.5 * math.cos(2 * math.pi * t)
end

function TB.lerpColor(a, b, s)
    return a.r + (b.r - a.r) * s, a.g + (b.g - a.g) * s, a.b + (b.b - a.b) * s
end

-- The element -------------------------------------------------------------------------------
TempoBannerIcon = ISUIElement:derive("TempoBannerIcon")

function TempoBannerIcon:new(x, y, size, texture, headerLabel)
    local o = ISUIElement.new(self, x, y, size, size)
    o.texture = texture
    o.size = size
    o.headerLabel = headerLabel       -- optional: the ISLabel we sit beside (for TINT_HEADER)
    o.background = false
    return o
end

function TempoBannerIcon:render()
    if not (Tempo.cfg.ui and Tempo.cfg.ui.banner) then
        if self._tinted and self.headerLabel then          -- toggled OFF live: hand the header back untinted
            self.headerLabel.r, self.headerLabel.g, self.headerLabel.b = 1, 1, 1
            self._tinted = false
        end
        return
    end
    local tex = self.texture
    if not tex then return end
    local s = TB.phase(getTimestampMs())
    local r, g, b = TB.lerpColor(TB.COLOR_DARK, TB.COLOR_BRIGHT, s)
    local w = self.size
    if TB.GLOW then
        -- halo: the same icon, slightly larger and faint, brighter as the breath peaks
        local grow = math.floor(w * 0.18)
        self:drawTextureScaled(tex, -grow, -grow, w + grow * 2, w + grow * 2, 0.10 + 0.22 * s, r, g, b)
    end
    self:drawTextureScaled(tex, 0, 0, w, w, 1, r, g, b)
    if TB.TINT_HEADER and self.headerLabel then
        -- ISLabel reads its colour fields every frame; breathing the title keeps icon+text in step.
        self.headerLabel.r, self.headerLabel.g, self.headerLabel.b = r, g, b
        self._tinted = true
    end
end

-- Injection ---------------------------------------------------------------------------------
-- Find Tempo's section header on the Mods tab of the CURRENT MainOptions build and plant the
-- icon beside it. `pageTitle` must be the already-translated header text (what getText() gave
-- MainOptions), because ISLabel stores the display string. Idempotent per panel.
function TB.inject(pageTitle)
    if not (Tempo.cfg.ui and Tempo.cfg.ui.banner) then return false end
    local ok, err = pcall(function()
        local mo = MainOptions and MainOptions.instance
        if not (mo and mo.tabs and mo.tabs.getView) then return end
        local panel = mo.tabs:getView(getText("UI_mainscreen_mods"))
        if not panel then return end
        if panel._tempoBanner then return end                       -- already planted on this build

        local header
        for _, child in pairs(panel:getChildren()) do
            if child.name == pageTitle and child.Type == "ISLabel" then header = child; break end
        end
        if not header then return end

        local tex = getTexture(TB.TEXTURE_PATH)
        if not tex then
            Tempo.logv("Banner", "icon texture missing (" .. TB.TEXTURE_PATH .. ") - banner skipped.")
            return
        end

        local size = math.floor((header.height or 20) * 1.15)          -- a hair taller than the Medium font
        local x = header.x - size - TB.PAD
        if x < 4 then x = 4 end
        local y = header.y + math.floor(((header.height or size) - size) / 2)

        local icon = TempoBannerIcon:new(x, y, size, tex, TB.TINT_HEADER and header or nil)
        icon:initialise()
        panel:addChild(icon)
        panel._tempoBanner = icon
        Tempo.logv("Banner", "planted beside '" .. tostring(pageTitle) .. "' at " .. x .. "," .. y)
    end)
    if not ok then Tempo.logv("Banner", "inject failed (non-fatal): " .. tostring(err)) end
    return ok
end
-- Reference: MainOptions.addHorizontalLine (ISLabel x=50, UIFont.Medium), addModOptionsPanel,
-- addPage (mainPanel scrollChildren), centerTabChildrenX callers (never the Mods tab),
-- ISTabPanel:getView, ISUIElement:drawTextureScaled/getChildren/addChild, ISLabel.name -- all
-- verified in the B42.20.4 vanilla Lua. Wired by Tempo_Options.lua (owns the OnMainMenuEnter /
-- OnGameStart handlers and knows the page title).
