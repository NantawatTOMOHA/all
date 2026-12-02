-- path: 42/media/lua/client/Tempo_Options.lua
-- Tempo - PZ Performance Toolkit | Options: the in-game settings page (Options > Mods > Tempo)
--
-- WHAT: registers a page with the vanilla B42 PZAPI.ModOptions system so every common Tempo knob
-- can be set from the game's own Options screen instead of editing Tempo_Config.lua. The page is
-- OPTIONAL: Tempo works identically without ever opening it, and Tempo.cfg.ui.enabled = false
-- removes it entirely (the file then rules alone).
--
-- WHO OWNS THE VALUE (precedence, verified against MainOptions.lua / PZAPI/ModOptions.lua):
--   * Tempo_Config.lua provides the DEFAULTS. Every option below is registered with the cfg value.
--   * Vanilla persists the user's Accepted choices in <Zomboid>/Lua/ModOptions.ini and overlays
--     them onto the registered options via PZAPI.ModOptions:load(), which vanilla runs while
--     building the Options screen: on EVERY OnMainMenuEnter (main-menu build) and EVERY
--     OnGameStart (in-game build). Before the user's first Accept there is nothing to overlay and
--     the options simply hold the file defaults.
--   * Tempo pulls option values INTO Tempo.cfg right after each vanilla load(). Mod client-file
--     event handlers register after vanilla's, so our OnMainMenuEnter handler always runs after
--     the vanilla build+load and sees the persisted values; that pull happens before any game
--     starts, so the modules' own OnGameStart apply handlers read the correct cfg.
--   * On Accept, the page's apply() commits widget values into Tempo.cfg and LIVE-applies what is
--     safe to change mid-session (see the table in TEMPO_V12_DESIGN.md). Vanilla then writes
--     ModOptions.ini itself. We NEVER call PZAPI.ModOptions:load()/save() ourselves -- both are
--     vanilla-owned, and save() has a real data-corruption bug around other mods' lines.
--   Net effect: once a user has pressed Accept, their in-game choices win over the file's
--   defaults on every launch; power users who prefer the file just set ui.enabled = false.
--
-- SAFETY / CHARTER: pure Lua, client-only (the API lives in media/lua/client, so dedicated
-- servers never load it and nothing is ever synced), no vanilla function replaced, every value
-- clamped both here and again by the Java sentinels. Widgets used: tickbox, slider, title,
-- description only (no textentry -- empty values round-trip to nil in vanilla; no keybinds --
-- no change hooks fire for them; no combobox -- persisted by index, append-only forever).
-- Reload-safe via the stable-dispatcher guards + getOptions() reuse. Never uses "|" in ids or
-- values (the ini delimiter). No literal percent signs in translated strings.

Tempo = Tempo or {}
Tempo.Options = Tempo.Options or {}
local TO = Tempo.Options

TO.PAGE_ID   = "Tempo_PerfKit"          -- convention: the mod id; collisions would duplicate the section
TO.PAGE_NAME = "UI_TempoOpt_PageName"   -- translation key; MainOptions resolves it with getText() at build

-- Knob map: one row per widget. path = {table, key} into Tempo.cfg; kind drives widget + clamp.
-- live = how a change is applied at Accept:
--   "chunk"   -> re-run Tempo.ChunkBudget.apply()   (sentinel statics; safe live)
--   "render"  -> re-run Tempo.RenderTune.apply()    (clamped statics; safe live)
--   "install" -> module.install() when flipped ON in a RUNNING game (wrappers are idempotent +
--                flag-gated per call; flipping OFF is live because every wrapper re-checks cfg on
--                each call). At the main menu the install is deferred to the modules' own
--                OnGameStart handlers: media/lua/server files (ISObjectClickHandler) are not even
--                loaded yet, and installing tooltip hooks before other mods' OnGameStart hooks
--                would defeat UIDraw's foreign-hook stand-down for that session.
--   "decorate" -> re-plant the banner if it was never planted on this build
--   "none"    -> pure flag, read live by the module
-- NOTE: vanilla MainOptions never shows tooltips on SLIDERS (only tickboxes), so slider guidance
-- is a description row right under the slider (desc key) instead of a tooltip.
TO.KNOBS = {
    { id = "chunkEnabled",  kind = "tick",   path = { "chunkBudget", "enabled" },             name = "UI_TempoOpt_ChunkEnabled",  live = "chunk" },
    { id = "chunkBudgetMs", kind = "slider", path = { "chunkBudget", "budgetMs" },            name = "UI_TempoOpt_ChunkBudgetMs", live = "chunk",   min = 0.5, max = 6.0, step = 0.25, desc = "UI_TempoOpt_ChunkBudgetMs_desc" },
    { id = "blended",       kind = "slider", path = { "renderTune", "numberZombiesBlended" }, name = "UI_TempoOpt_Blended",       live = "render",  min = 4,   max = 20,  step = 1,    desc = "UI_TempoOpt_Blended_desc" },
    { id = "zombies3D",     kind = "slider", path = { "renderTune", "numberZombies3D" },      name = "UI_TempoOpt_Zombies3D",     live = "render",  min = 50,  max = 510, step = 10,   desc = "UI_TempoOpt_Zombies3D_desc" },
    { id = "menuCache",     kind = "tick",   path = { "menusnappy", "calcWidthCache" },       name = "UI_TempoOpt_MenuCache",     live = "install", module = "MenuSnappy" },
    { id = "rightClick",    kind = "tick",   path = { "rightclick", "fixDoubleClickEat" },    name = "UI_TempoOpt_RightClick",    live = "install", module = "RightClick", note = "UI_TempoOpt_Note_NextStart" },
    { id = "tooltipCache",  kind = "tick",   path = { "uidraw", "tooltipCache" },             name = "UI_TempoOpt_TooltipCache",  live = "install", module = "UIDraw",     note = "UI_TempoOpt_Note_NextStart" },
    { id = "perf",          kind = "tick",   path = { "perf", "enabled" },                    name = "UI_TempoOpt_Perf",          live = "none" },
    { id = "attrib",        kind = "tick",   path = { "attribute", "enabled" },               name = "UI_TempoOpt_Attrib",        live = "none" },
    { id = "banner",        kind = "tick",   path = { "ui", "banner" },                       name = "UI_TempoOpt_Banner",        live = "decorate" },
}

-- Layout: section titles / description rows / buttons interleaved with knob ids, in display order.
-- Table entries may carry: `title` (heading key), `suffix` (small dim text planted on the SAME line
-- as the heading -- vanilla titles are one Medium-font label, so the suffix is injected by
-- decorate()), `desc` (paragraph key, or "@status" for the live engine-patch status block),
-- `button` (button id handled by register()).
TO.LAYOUT = {
    { desc = "UI_TempoOpt_About_Desc" },
    { desc = "@status" },
    { title = "UI_TempoOpt_Title_Traversal", suffix = "UI_TempoOpt_Suffix_Engine" }, "chunkEnabled", "chunkBudgetMs",
    { title = "UI_TempoOpt_Title_Hordes",    suffix = "UI_TempoOpt_Suffix_Engine" }, "blended", "zombies3D",
    { title = "UI_TempoOpt_Title_UI" },        "menuCache", "rightClick", "tooltipCache",
    { title = "UI_TempoOpt_Title_Diag" },      "perf", "attrib", "banner",
    { button = "resetDefaults" },
}

-- The optional engine classes we ship, with how each is detected from Lua. `check` returns
-- (installed:boolean, version:any). An entry with `undetectable = true` (none shipped in v1.2)
-- is a patch with no Lua-visible sentinel and is listed as "cannot be verified" instead.
TO.PATCHES = {
    { file = "zombie/iso/IsoChunkMap.class",          what = "UI_TempoOpt_Patch_Chunk",
      check = function() if IsoChunkMap and IsoChunkMap.tempoGetVersion then return true, IsoChunkMap.tempoGetVersion() end return false end },
    { file = "zombie/core/PerformanceSettings.class", what = "UI_TempoOpt_Patch_Perf",
      check = function() local p = getPerformance and getPerformance(); if p and p.tempoGetVersion then return true, p:tempoGetVersion() end return false end },
    { file = "zombie/iso/IsoWorld.class",             what = "UI_TempoOpt_Patch_World",
      check = function() if IsoWorld and IsoWorld.tempoGetCapVersion then return true, IsoWorld.tempoGetCapVersion() end return false end },
}

-- Rich-text status block (ISRichTextPanel supports <RGB:r,g,b> and <LINE>). Computed once at
-- registration = boot; loose classes cannot change within a session anyway.
function TO.patchStatusText()
    local GOOD, BAD, WARN, DIM = "<RGB:0.45,1,0.45>", "<RGB:1,0.45,0.35>", "<RGB:1,0.8,0.35>", "<RGB:0.7,0.7,0.7>"
    local lines = { "<RGB:1,1,1>" .. getText("UI_TempoOpt_Status_Header") .. " (" .. getText("UI_TempoOpt_Status_Build") .. " " .. tostring(Tempo.PATCH_BUILD) .. ")" }
    local buildOk = Tempo.buildMatches and Tempo.buildMatches()
    for _, p in ipairs(TO.PATCHES) do
        local label = getText(p.what) .. "  (" .. p.file .. "):  "
        if p.undetectable then
            lines[#lines + 1] = DIM .. label .. getText("UI_TempoOpt_Status_Undetectable")
        else
            local ok, installed, ver = pcall(p.check)
            if ok and installed then
                if buildOk then
                    lines[#lines + 1] = GOOD .. label .. getText("UI_TempoOpt_Status_Installed") .. " v" .. tostring(ver)
                else
                    lines[#lines + 1] = BAD .. label .. getText("UI_TempoOpt_Status_Stale")
                end
            else
                lines[#lines + 1] = WARN .. label .. getText("UI_TempoOpt_Status_NotInstalled")
            end
        end
    end
    return table.concat(lines, " <LINE> ")
end

local function cfgGet(path)
    local t = Tempo.cfg[path[1]]
    return t and t[path[2]]
end

local function cfgSet(path, v)
    Tempo.cfg[path[1]] = Tempo.cfg[path[1]] or {}
    Tempo.cfg[path[1]][path[2]] = v
end

-- Clamp/normalise a widget value to what the knob accepts (the Java sentinels clamp again downstream).
-- TOTAL for sliders: never returns a non-number. A nil reaching addSlider() would throw inside
-- MainOptions:create() and take the whole main menu down, so we fall back cfg -> knob.min.
local function normalise(knob, v)
    if knob.kind == "tick" then return v == true end
    local n = tonumber(v)
    if n == nil then n = tonumber(cfgGet(knob.path)) end
    if n == nil then n = knob.min end
    if n < knob.min then n = knob.min elseif n > knob.max then n = knob.max end
    if knob.step and knob.step >= 1 then n = math.floor(n + 0.5) end
    return n
end

-- Registration (file scope: must precede the first MainScreen build so the section appears).
function TO.register()
    if not (Tempo.cfg.ui and Tempo.cfg.ui.enabled) then
        Tempo.logv("Options", "ui.enabled=false - page not registered (Tempo_Config.lua rules).")
        return nil
    end
    if not (PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.create) then
        Tempo.log("Options", "PZAPI.ModOptions not available on this build - no options page (the config file still works).")
        return nil
    end
    local opts = PZAPI.ModOptions:getOptions(TO.PAGE_ID)
    if opts then TO.page = opts; return opts end               -- partial reload: reuse, never duplicate

    opts = PZAPI.ModOptions:create(TO.PAGE_ID, TO.PAGE_NAME)
    TO.page = opts
    local byId = {}
    for _, k in ipairs(TO.KNOBS) do byId[k.id] = k end
    TO.suffixes = {}   -- title text -> suffix text, consumed by decorate()
    for _, item in ipairs(TO.LAYOUT) do
        if type(item) == "table" then
            if item.title then
                opts:addTitle(item.title)
                if item.suffix then TO.suffixes[getText(item.title)] = getText(item.suffix) end
            end
            if item.desc == "@status" then
                -- Placeholder at registration; the real probe runs in decorate() (see TO.refreshStatus):
                -- probing IsoWorld here would trigger its class initialisation at Lua-load time, before
                -- the engine does it itself. Deferring to the options-screen build avoids that and makes
                -- the block reflect the live state on every build (menu and in-game).
                -- LAYOUT RULE: vanilla positions everything below this row from the placeholder's height
                -- at build time, so the placeholder MUST have the same line count as the final block
                -- (header + one line per patch). refreshStatus() also re-flows on any residual delta.
                opts:addDescription(TO.statusPlaceholder())
                TO.statusEntry = opts.data[#opts.data]           -- PZAPI stores {type="description", text=...}
            elseif item.desc then
                opts:addDescription(item.desc)
            end
            if item.button == "resetDefaults" then
                opts:addButton("resetDefaults", "UI_TempoOpt_Reset", "UI_TempoOpt_Reset_tooltip", TO.onResetClick, TO)
            end
        else
            local k = byId[item]
            if k.kind == "tick" then
                opts:addTickBox(k.id, k.name, cfgGet(k.path) == true, k.name .. "_tooltip")
            else
                -- sliders: no tooltip (vanilla never shows one); guidance is the desc row below
                opts:addSlider(k.id, k.name, k.min, k.max, k.step, normalise(k, cfgGet(k.path)), nil)
                if k.desc then opts:addDescription(k.desc) end
            end
        end
    end

    -- Accept/Apply: vanilla has already committed widget values into each option.value and will
    -- write ModOptions.ini after this returns. We diff against cfg, commit, and live-apply.
    function opts:apply()
        local changed, needChunk, needRender, needDecorate, installs = {}, false, false, false, {}
        for _, k in ipairs(TO.KNOBS) do
            local opt = self:getOption(k.id)
            if opt then
                local v = normalise(k, opt:getValue())
                if v ~= cfgGet(k.path) then
                    cfgSet(k.path, v)
                    changed[#changed + 1] = k.id .. "=" .. tostring(v)
                    if k.live == "chunk" then needChunk = true
                    elseif k.live == "render" then needRender = true
                    elseif k.live == "decorate" and v == true then needDecorate = true
                    elseif k.live == "install" and v == true then installs[#installs + 1] = k.module end
                end
            end
        end
        if #changed == 0 then return end
        Tempo.log("Options", "Accepted: " .. table.concat(changed, ", "))
        -- Live-apply (all idempotent; each re-checks its own sentinel/SHA gates and logs its state).
        pcall(function() if needChunk  and Tempo.ChunkBudget and Tempo.ChunkBudget.apply then Tempo.ChunkBudget.apply() end end)
        pcall(function() if needRender and Tempo.RenderTune  and Tempo.RenderTune.apply  then Tempo.RenderTune.apply()  end end)
        if needDecorate and TO.decorate then pcall(TO.decorate) end
        -- Module installs only inside a running world (getPlayer() is nil at the main menu); at the
        -- menu the modules' own OnGameStart handlers install in the correct order anyway.
        if #installs > 0 and getPlayer() ~= nil then
            for _, m in ipairs(installs) do
                pcall(function() if Tempo[m] and Tempo[m].install then Tempo[m].install() end end)
            end
        end
    end
    return opts
end

-- Pull persisted widget values into Tempo.cfg (after vanilla's load() has overlaid ModOptions.ini).
function TO.pullIntoCfg()
    local page = TO.page
    if not page then return end
    local n = 0
    for _, k in ipairs(TO.KNOBS) do
        local opt = page:getOption(k.id)
        if opt then
            local v = normalise(k, opt:getValue())
            if v ~= cfgGet(k.path) then cfgSet(k.path, v); n = n + 1 end
        end
    end
    if n > 0 then Tempo.logv("Options", "applied " .. n .. " persisted option(s) from ModOptions.ini into cfg.") end
end

-- "Reset To Tempo Defaults" button: push the pristine file defaults into every widget. Nothing is
-- committed until the user presses Accept (vanilla reads widget state at Accept), so Back still
-- cancels -- exactly how every other option on the screen behaves.
function TO.onResetClick(target, button)
    local page = TO.page
    if not (page and Tempo.DEFAULTS) then return end
    for _, k in ipairs(TO.KNOBS) do
        local opt = page:getOption(k.id)
        local d = Tempo.DEFAULTS[k.path[1]] and Tempo.DEFAULTS[k.path[1]][k.path[2]]
        if opt and d ~= nil then
            local v = normalise(k, d)
            opt:setValue(v)
            -- Sliders: setValue -> element:setCurrentValue(v, true) where `true` = ignoreOnChange, so the
            -- numeric label beside the slider is NOT refreshed by vanilla; do what its toUI() does.
            if k.kind == "slider" and opt.element and opt.element.label and opt.element.label.setName then
                opt.element.label:setName(tostring(v))
            end
        end
    end
    Tempo.log("Options", "widgets reset to Tempo defaults (press Accept to keep).")
end

-- Small helpers over the CURRENT Mods-tab panel (mirrors the banner's verified lookup path).
local function modsPanel()
    local mo = MainOptions and MainOptions.instance
    if not (mo and mo.tabs and mo.tabs.getView) then return nil end
    return mo.tabs:getView(getText("UI_mainscreen_mods"))
end

local function findLabel(panel, text)
    for _, child in pairs(panel:getChildren()) do
        if child.Type == "ISLabel" and child.name == text then return child end
    end
    return nil
end

-- Plant a small dim label to the right of `anchor` (any element with x/y/width/height).
local function plantSmallLabel(panel, anchor, text, r, g, b)
    local h = getTextManager():getFontHeight(UIFont.Small)
    local lbl = ISLabel:new(anchor.x + anchor.width + 8, anchor.y + math.floor((anchor.height - h) / 2), h, text, r, g, b, 1, UIFont.Small, true)
    lbl:initialise()
    panel:addChild(lbl)
    return lbl
end

-- Layout-identical placeholder for the status block: same header line + one line per patch, so the
-- build-time height equals the final height (see the LAYOUT RULE in register()).
function TO.statusPlaceholder()
    local DIM = "<RGB:0.7,0.7,0.7>"
    local lines = { "<RGB:1,1,1>" .. getText("UI_TempoOpt_Status_Header") .. " (" .. getText("UI_TempoOpt_Status_Build") .. " " .. tostring(Tempo.PATCH_BUILD) .. ")" }
    for _, p in ipairs(TO.PATCHES) do
        lines[#lines + 1] = DIM .. getText(p.what) .. "  (" .. p.file .. "):  ..."
    end
    return table.concat(lines, " <LINE> ")
end

-- Recompute the engine-patch status block and push it into (a) the registered description entry,
-- so every LATER MainOptions build renders it, and (b) the rich-text panel of the CURRENT build.
-- Runs from decorate() = after each vanilla screen build, when the engine has long since
-- initialised IsoWorld itself (the menu background is a live world). If the re-paginated block
-- ends up taller/shorter than the placeholder (e.g. a line wrapped at a narrow width), every
-- element below it is shifted by the delta so nothing overlaps.
function TO.refreshStatus(panel)
    local entry = TO.statusEntry
    if not entry then return end
    local oldText = entry.text
    local newText = TO.patchStatusText()
    entry.text = newText
    if not panel then return end
    local block
    for _, child in pairs(panel:getChildren()) do
        if child.Type == "ISRichTextPanel" and child.text == oldText then block = child; break end
    end
    if not block then return end
    local oldH = block:getHeight()
    block:setText(newText)
    block:paginate()
    local delta = block:getHeight() - oldH
    if delta ~= 0 then
        local top = block:getY()
        for _, child in pairs(panel:getChildren()) do
            if child ~= block and child ~= panel.vscroll and child:getY() > top then
                child:setY(child:getY() + delta)
            end
        end
        if panel.getScrollHeight and panel.setScrollHeight then
            panel:setScrollHeight(panel:getScrollHeight() + delta)
        end
    end
end

-- Bandits2 gate for the "Full 3D zombie limit" slider. Bandits ARE IsoZombies to the engine: a
-- bandit demoted past the cap draws as a generic zombie sprite AND, in big scenes (where Bandits
-- itself force-enables tiered zombie updates), thinks at a throttled rate -- a gameplay bug, not
-- cosmetics. RenderTune already floors the APPLIED value; this makes the constraint VISIBLE: the
-- slider's minimum becomes the floor and a note beside it says why. Floor = cfg.renderTune
-- .banditsCapFloor (file-editable escape hatch). Without Bandits2 the slider goes all the way to 50.
local function banditsActive()
    if Tempo.detected and Tempo.detected.bandits ~= nil then return Tempo.detected.bandits end
    local found = false     -- before any game start (main menu) Core has not run detectMods yet
    pcall(function()
        local active = getActivatedMods()
        if active then
            for i = 1, active:size() do
                if active:get(i - 1) == Tempo.TARGET_MOD_IDS.bandits then found = true end
            end
        end
    end)
    return found
end

function TO.applyBanditsGate(panel)
    if not banditsActive() then return end
    local floor = tonumber(Tempo.cfg.renderTune and Tempo.cfg.renderTune.banditsCapFloor) or 300
    local opt = TO.page and TO.page:getOption("zombies3D")
    if not opt then return end
    opt.min = floor                                    -- later builds construct the slider with this minimum
    local el = opt.element
    if not el then return end
    el.minValue = floor                                -- this build: raise the track's minimum live
    if (tonumber(el:getCurrentValue()) or 0) < floor then
        el:setCurrentValue(floor, true)
        if el.label and el.label.setName then el.label:setName(tostring(floor)) end
    end
    -- MainOptions nests the slider (and its value label) inside a container ISPanel positioned on
    -- the page (verified: addSlider -> ISPanel:new(x+20, y+addY, width, BUTTON_HGT) -> addChild
    -- slider at (70,0)); the slider's own x/y are container-relative. Find that container by
    -- scanning the page's children for the one that holds the slider, and anchor the note on it.
    local anchor = el
    for _, child in pairs(panel:getChildren()) do
        if child ~= el and child.getChildren then
            for _, grandchild in pairs(child:getChildren()) do
                if grandchild == el then anchor = child; break end
            end
            if anchor == child then break end
        end
    end
    plantSmallLabel(panel, anchor, getText("UI_TempoOpt_Note_Bandits") .. " " .. tostring(floor) .. " (" .. getText("UI_TempoOpt_Note_Bandits2") .. ")", 1, 0.55, 0.35)
end

-- Decorate the CURRENT MainOptions build: breathing banner beside the section header, small
-- "(optional engine patch)" suffixes on the same line as their headings, the soft-red
-- "applies at next game start" notes beside the two install-type tickboxes, the live
-- engine-patch status block, and the Bandits2 slider gate. Idempotent per build.
function TO.decorate()
    if not TO.page then return end
    if Tempo.Banner and Tempo.Banner.inject then Tempo.Banner.inject(getText(TO.PAGE_NAME)) end
    local ok, err = pcall(function()
        local panel = modsPanel()
        if not panel or panel._tempoDecorated then return end
        panel._tempoDecorated = true
        TO.refreshStatus(panel)
        TO.applyBanditsGate(panel)
        for titleText, suffixText in pairs(TO.suffixes or {}) do
            local lbl = findLabel(panel, titleText)
            if lbl then plantSmallLabel(panel, lbl, suffixText, 0.62, 0.62, 0.62) end
        end
        for _, k in ipairs(TO.KNOBS) do
            if k.note then
                local opt = TO.page:getOption(k.id)
                if opt and opt.element then plantSmallLabel(panel, opt.element, getText(k.note), 1, 0.55, 0.35) end
            end
        end
    end)
    if not ok then Tempo.logv("Options", "decorate failed (non-fatal): " .. tostring(err)) end
end

-- File-scope registration + stable-dispatcher event guards (reload-safe, never stacked).
TO.register()

if not Tempo._optionsMenuDispatch then
    -- Runs after vanilla's LoadMainScreenPanel (menu build + load()): pull persisted values, decorate.
    Tempo._optionsMenuDispatch = function()
        if Tempo.Options and Tempo.Options.pullIntoCfg then Tempo.Options.pullIntoCfg() end
        if Tempo.Options and Tempo.Options.decorate then Tempo.Options.decorate() end
    end
    Events.OnMainMenuEnter.Add(Tempo._optionsMenuDispatch)
end
if not Tempo._optionsIngameDispatch then
    -- Runs after vanilla's LoadMainScreenPanelIngame (in-game build + load()): decorate the new build.
    -- (No pull here: the values are the same ones already pulled at the menu; pulling again would
    -- race the modules' own OnGameStart apply handlers for no benefit.)
    Tempo._optionsIngameDispatch = function()
        if Tempo.Options and Tempo.Options.decorate then Tempo.Options.decorate() end
    end
    Events.OnGameStart.Add(Tempo._optionsIngameDispatch)
end
-- Reference: PZAPI/ModOptions.lua (create/getOptions/addTickBox/addSlider/addTitle/addDescription,
-- Options:apply default no-op, option getValue/setValue), MainOptions.lua addModOptionsPanel
-- (load() at build; getText(options.name) header; apply order gameOptions:apply -> page apply ->
-- save), MainScreen.lua (OnMainMenuEnter -> LoadMainScreenPanel, OnGameStart ->
-- LoadMainScreenPanelIngame) -- all verified in B42.20.4 vanilla Lua.
