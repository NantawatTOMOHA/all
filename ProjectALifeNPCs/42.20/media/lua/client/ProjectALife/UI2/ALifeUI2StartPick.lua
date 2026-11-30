require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2StartPickData"
require "ProjectALife/UI2/ALifeUI2StartPickPaint"
require "ProjectALife/Interface/ALifeSandboxPresetUI"
require "ProjectALife/Records/ALifeStartApply"

ProjectALife = ProjectALife or {}

local Pick = { state = nil, panel = nil, passing = false, hooked = false, metrics = { shown = 0, applied = 0, skipped = 0, back = 0, failed = 0 } }
ProjectALife.UI2StartPick = Pick

function Pick.isMultiplayer()
    if type(isClient) == "function" and isClient() then return true end
    if type(isServer) == "function" and isServer() then return true end
    if type(isCoopHost) == "function" then
        local ok, host = pcall(isCoopHost)
        if ok and host == true then return true end
    end
    return false
end

function Pick.lab(name)
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled(name) == true
end

function Pick.cardsOn()
    if ProjectALife.UiSwitch ~= nil and not ProjectALife.UiSwitch.on("startCard") then return false end
    return Pick.lab("startmenu_selector") or Pick.lab("startpick_cards")
end

Pick.modeNames = { sandbox = "Sandbox", multiplayer = "Multiplayer", laststand = "LastStand", tutorial = "Tutorial" }

function Pick.modeName(value)
    if not Pick.lab("compat4222_gamemode") then return value end
    local text = tostring(value)
    local tail = string.match(text, "([^:]+)$") or text
    return Pick.modeNames[string.lower(tail)] or tail
end

function Pick.mode()
    if type(getWorld) ~= "function" then return "?" end
    local world = getWorld()
    if world == nil then return "?" end
    return tostring(world:getGameMode())
end

function Pick.spawnName()
    local spawnSelect = type(MapSpawnSelect) == "table" and MapSpawnSelect.instance or nil
    local region = spawnSelect ~= nil and spawnSelect.selectedRegion or nil
    if type(region) ~= "table" then return nil end
    return region.name
end

function Pick.record(picks, tiersOnly)
    local apply = ProjectALife.StartApply
    if apply == nil or type(apply.run) ~= "function" then return nil end
    local pick = { difficulty = picks.difficulty, population = picks.population, keep = picks.keep, tiersOnly = tiersOnly == true }
    local ok, record = pcall(apply.run, Pick.mode(), pick, Pick.spawnName(), { phase = "stage" })
    if not ok then
        Pick.metrics.failed = Pick.metrics.failed + 1
        return nil
    end
    return record
end

function Pick.control(screen, key)
    local controls = ProjectALife.SandboxPresetUI.controls(screen)
    return controls["ALife." .. key]
end

function Pick.menuJoypad()
    if type(JoypadState) ~= "table" or type(JoypadState.getMainMenuJoypad) ~= "function" then return false end
    return JoypadState.getMainMenuJoypad() ~= nil
end

function Pick.padOn()
    return Pick.lab("bugsui_startpick_gamepad")
end

function Pick.padFocus(panel)
    if not Pick.padOn() or type(JoypadState) ~= "table" or type(JoypadState.getMainMenuJoypad) ~= "function" then return false end
    local pad = JoypadState.getMainMenuJoypad()
    if pad == nil or type(updateJoypadFocus) ~= "function" then return false end
    Pick.padData = pad
    pad.focus = panel
    pcall(updateJoypadFocus, pad)
    return true
end

function Pick.padRelease(panel, state)
    local pad = Pick.padData
    Pick.padData = nil
    if pad == nil or panel == nil or pad.focus ~= panel then return false end
    local screen = state ~= nil and state.exit == nil and state.screen or nil
    if screen == nil or type(updateJoypadFocus) ~= "function" then return false end
    pad.focus = screen
    pcall(updateJoypadFocus, pad)
    return true
end

function Pick.onJoypadDown(self, button)
    if Pick.state == nil or type(Joypad) ~= "table" then return end
    if button == Joypad.AButton then Pick.confirm()
    elseif button == Joypad.BButton then Pick.back()
    elseif button == Joypad.YButton then Pick.skip() end
end

function Pick.onJoypadDirLeft() Pick.move(-1) end

function Pick.onJoypadDirRight() Pick.move(1) end

function Pick.onJoypadDirNone() end

function Pick.fixedModeArming(mode)
    local every = ProjectALife.UI2StartPickEvery
    if every == nil or every.arming ~= true then return false end
    if Pick.lab("startflow_fix") then return mode ~= "Sandbox" end
    return true
end

function Pick.eligible(screen)
    if not Pick.cardsOn() then return false, "rows_off" end
    if Pick.passing or Pick.panel ~= nil or screen == nil then return false, "busy" end
    if Pick.isMultiplayer() then return false, "multiplayer" end
    if type(getWorld) ~= "function" or type(getCore) ~= "function" then return false, "no_world" end
    local world = getWorld()
    if world == nil then return false, "no_world" end
    local mode = Pick.modeName(world:getGameMode())
    if mode ~= "Sandbox" then return false, "mode_" .. tostring(mode) end
    if getCore():isChallenge() then return false, "challenge" end
    local main = type(MainScreen) == "table" and MainScreen.instance or nil
    if main == nil or main.inGame or main.createWorld ~= true then return false, "not_new_world" end
    if Pick.menuJoypad() and not Pick.padOn() then return false, "gamepad" end
    if Pick.lab("spstart3_preset_guard") and Pick.fixedModeArming(mode) then return false, "fixed_mode_arming" end
    if Pick.control(screen, "Preset_Difficulty") == nil or Pick.control(screen, "Preset_Population") == nil then return false, "no_combos" end
    return true
end

function Pick.afterOn()
    return Pick.lab("startcard_after_sandbox")
end

function Pick.nowMs()
    local kit = ProjectALife.UI2Kit
    if kit ~= nil and type(kit.now) == "function" then return kit.now() end
    return 0
end

function Pick.noteSkipped(reason)
    if reason == nil or reason == "after_sandbox" or not Pick.lab("startflow_fix") then return end
    local always = Pick.lab("startcards_custom_always")
    if not always and (reason == "busy" or reason == "not_new_world") then return end
    local main = type(MainScreen) == "table" and MainScreen.instance or nil
    if main == nil or main.inGame or main.createWorld ~= true then return end
    local apply = ProjectALife.StartApply
    if apply == nil or type(apply.log) ~= "function" then return end
    if not always then
        apply.log("cards_skipped reason=" .. tostring(reason))
        return
    end
    local now, last = Pick.nowMs(), Pick.skipLogged
    if last ~= nil and last.reason == reason and now - last.at < 5000 then return end
    Pick.skipLogged = { reason = reason, at = now }
    apply.log("cards skipped: " .. tostring(reason))
end

-- a new game button reached the sandbox screen while an older cards run still holds the busy state: drop the stale state
function Pick.heal()
    if not Pick.lab("startcards_custom_always") then return end
    local every = ProjectALife.UI2StartPickEvery
    if every == nil or every.arming ~= true then return end
    local apply = ProjectALife.StartApply
    if Pick.passing or Pick.panel ~= nil then
        if apply ~= nil and type(apply.log) == "function" then
            apply.log("cards stale state cleared passing=" .. tostring(Pick.passing) .. " panel=" .. tostring(Pick.panel ~= nil))
        end
        Pick.passing = false
        if Pick.panel ~= nil then Pick.close() end
    end
end

function Pick.labels(stepIndex)
    local Text = ProjectALife.Text
    local mode = Pick.state ~= nil and Pick.state.exit ~= nil
    local after = Pick.state ~= nil and Pick.state.after == true
    local reveal = not mode and not after and Pick.original ~= nil and Pick.lab("spstart3_show_sandbox")
    local clean = ProjectALife.UI2StartPickData.clean()
    local labels = {
        back = Text.ui("Back"), skip = mode and Text.ui("Keep the game mode settings") or Text.ui("Keep my sandbox settings"),
        next = (stepIndex == 1 or reveal) and Text.ui("Next") or Text.ui("Start"),
        hint = clean and "" or mode and Text.ui("Left and Right choose    Enter confirms    Backspace goes back    Esc keeps the game mode settings")
            or Text.ui("Left and Right choose    Enter confirms    Backspace goes back    Esc keeps your sandbox settings"),
    }
    if Pick.padOn() and Pick.menuJoypad() then
        if mode then labels.hint = Text.ui("Left and Right choose    A confirms    B goes back    Y keeps the game mode settings")
        else labels.hint = Text.ui("Left and Right choose    A confirms    B goes back    Y keeps your sandbox settings") end
    end
    return labels
end

function Pick.startIndex(screen, name)
    local data = ProjectALife.UI2StartPickData
    local control = Pick.control(screen, data.keys[name])
    local value = control ~= nil and tonumber(control.selected) or nil
    if value == nil or value ~= value then return data.defaults[name] end
    value = math.max(1, math.min(data.tiers, math.floor(value)))
    if name == "difficulty" and value == 2 and Pick.lab("startart_sp_easy_card") then return data.defaults[name] end
    return value
end

function Pick.enterStep(stepIndex)
    local st, data = Pick.state, ProjectALife.UI2StartPickData
    st.stepIndex = stepIndex
    st.step = data.step(data.order[stepIndex])
    st.labels = Pick.labels(stepIndex)
    st.index = st.picks[st.step.name] or Pick.startIndex(st.screen, st.step.name)
    st.layout, st.hot = nil, nil
    st.openedAt = ProjectALife.UI2Kit.now()
    st.anim = {}
end

function Pick.insets(panel, sw, sh)
    local safe = { l = 0, t = 0, r = 0, b = 0 }
    if panel == nil or not Pick.lab("spstart3_safe_layout") then return safe end
    safe.on = true
    if type(panel.getAbsoluteX) ~= "function" or type(panel.getAbsoluteY) ~= "function" then return safe end
    local ax, ay = tonumber(panel:getAbsoluteX()), tonumber(panel:getAbsoluteY())
    if ax == nil or ay == nil or ax ~= ax or ay ~= ay then return safe end
    local pw, ph = tonumber(panel.width) or sw, tonumber(panel.height) or sh
    local capX, capY = math.floor(sw * 0.25), math.floor(sh * 0.25)
    safe.l = math.max(0, math.min(capX, math.floor(-ax)))
    safe.t = math.max(0, math.min(capY, math.floor(-ay)))
    safe.r = math.max(0, math.min(capX, math.floor(ax + pw - sw)))
    safe.b = math.max(0, math.min(capY, math.floor(ay + ph - sh)))
    return safe
end

function Pick.ensureLayout(sw, sh, panel)
    local st = Pick.state
    if st == nil then return nil end
    local safe = Pick.insets(panel, sw, sh)
    local L = st.layout
    local old = L ~= nil and L.safe or nil
    if L == nil or L.sw ~= sw or L.sh ~= sh or old == nil or old.l ~= safe.l or old.t ~= safe.t or old.r ~= safe.r or old.b ~= safe.b then
        st.layout = ProjectALife.UI2StartPickPaint.layout(sw, sh, st.step, st.labels, safe)
    end
    return st.layout
end

function Pick.close()
    local panel, state = Pick.panel, Pick.state
    Pick.panel, Pick.state = nil, nil
    if panel ~= nil then panel:removeFromUIManager() end
    if Pick.padData ~= nil then Pick.padRelease(panel, state) end
end

function Pick.class()
    if Pick.Panel ~= nil then return Pick.Panel end
    if ISPanel == nil or type(ISPanel.derive) ~= "function" then return nil end
    local class = ISPanel:derive("ALifeUI2StartPickPanel")
    class.prerender, class.render = Pick.prerender, Pick.render
    class.onMouseDown, class.onMouseUp, class.onMouseMove = Pick.onMouseDown, Pick.onMouseUp, Pick.onMouseMove
    class.onMouseMoveOutside, class.onMouseDoubleClick = Pick.onMouseMoveOutside, Pick.onMouseDoubleClick
    class.onRightMouseDown, class.onRightMouseUp, class.onMouseWheel = Pick.onRightMouse, Pick.onRightMouse, Pick.onMouseWheel
    class.onKeyPress = Pick.onKeyPress
    class.onJoypadDown, class.onJoypadDirLeft, class.onJoypadDirRight = Pick.onJoypadDown, Pick.onJoypadDirLeft, Pick.onJoypadDirRight
    class.onJoypadDirUp, class.onJoypadDirDown = Pick.onJoypadDirNone, Pick.onJoypadDirNone
    Pick.Panel = class
    return class
end

function Pick.open(screen, exit, after)
    local class = Pick.class()
    if class == nil then return false end
    local core = getCore()
    Pick.state = { screen = screen, picks = {}, hot = nil, exit = exit, after = after == true }
    Pick.enterStep(1)
    local panel = class:new(0, 0, core:getScreenWidth(), core:getScreenHeight())
    panel:initialise()
    panel.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    panel.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    panel:addToUIManager()
    panel:setVisible(true)
    panel:setWantKeyEvents(true)
    panel:bringToTop()
    Pick.panel = panel
    Pick.padFocus(panel)
    Pick.metrics.shown = Pick.metrics.shown + 1
    local bubble = ProjectALife.UI2StreamerBubble
    if bubble ~= nil and type(bubble.attach) == "function" then pcall(bubble.attach, panel) end
    return true
end

function Pick.prerender(self)
    local sw, sh = ProjectALife.UI2StartPickPaint.size(self)
    Pick.ensureLayout(sw, sh, self)
end

function Pick.render(self)
    local ok = pcall(ProjectALife.UI2StartPickPaint.draw, self)
    if not ok then Pick.fail() end
end

function Pick.fail()
    Pick.metrics.failed = Pick.metrics.failed + 1
    Pick.skip()
end

function Pick.move(delta)
    local st = Pick.state
    if st == nil then return end
    st.index = math.max(1, math.min(ProjectALife.UI2StartPickData.tiers, st.index + delta))
end

function Pick.choose(index)
    local st = Pick.state
    if st == nil or index == nil then return end
    st.index = math.max(1, math.min(ProjectALife.UI2StartPickData.tiers, index))
end

function Pick.apply(screen, picks)
    local UI, data = ProjectALife.SandboxPresetUI, ProjectALife.UI2StartPickData
    for _, name in ipairs(data.order) do
        local key = data.keys[name]
        local control = Pick.control(screen, key)
        if control ~= nil and picks[name] ~= nil then
            control.selected = picks[name]
            if screen.alifePresetUI ~= nil then UI.selected(screen, control, "ALife." .. key) end
        end
    end
end

-- cards shown after the sandbox screen: only a tier the player moved is re-applied, so saved presets and hand edits stay
function Pick.applyChanged(screen, picks)
    local data = ProjectALife.UI2StartPickData
    local changed = {}
    for _, name in ipairs(data.order) do
        local control = Pick.control(screen, data.keys[name])
        if control ~= nil and picks[name] ~= nil and tonumber(control.selected) ~= picks[name] then changed[name] = picks[name] end
    end
    Pick.apply(screen, changed)
end

function Pick.pressPlay(screen)
    Pick.passing = true
    local ok, err = pcall(screen.onOptionMouseDown, screen, { internal = "PLAY" })
    Pick.passing = false
    if not ok then error(err, 0) end
end

function Pick.confirm()
    local st = Pick.state
    if st == nil then return end
    st.picks[st.step.name] = st.index
    if st.stepIndex < #ProjectALife.UI2StartPickData.order then
        Pick.enterStep(st.stepIndex + 1)
        return
    end
    local screen, picks, exit = st.screen, st.picks, st.exit
    if st.after then
        Pick.close()
        Pick.applyChanged(screen, picks)
        Pick.metrics.applied = Pick.metrics.applied + 1
        Pick.record(picks, true)
        Pick.pressPlay(screen)
        return
    end
    Pick.close()
    Pick.apply(screen, picks)
    Pick.metrics.applied = Pick.metrics.applied + 1
    if exit ~= nil then
        exit.confirm(screen)
        Pick.record(picks)
        return
    end
    if Pick.original ~= nil and Pick.lab("spstart3_show_sandbox") then
        Pick.record(picks, true)
        Pick.reveal(screen)
        return
    end
    screen:onOptionMouseDown({ internal = "PLAY" })
    Pick.record(picks)
end

function Pick.reveal(screen)
    Pick.passing = true
    local ok, err = pcall(Pick.original, screen, true)
    Pick.passing = false
    if not ok then error(err, 0) end
end

function Pick.back()
    local st = Pick.state
    if st == nil then return end
    if st.stepIndex > 1 then
        st.picks[st.step.name] = st.index
        Pick.enterStep(st.stepIndex - 1)
        return
    end
    local screen, exit = st.screen, st.exit
    Pick.close()
    Pick.metrics.back = Pick.metrics.back + 1
    if st.after then return end
    if exit ~= nil then exit.back() return end
    screen:onOptionMouseDown({ internal = "BACK" })
end

function Pick.skip()
    local st = Pick.state
    if st == nil then return end
    local screen, exit = st.screen, st.exit
    Pick.close()
    Pick.metrics.skipped = Pick.metrics.skipped + 1
    if st.after then
        Pick.record({ keep = true })
        Pick.pressPlay(screen)
        return
    end
    Pick.passing, Pick.skipping = true, true
    local ok, err = pcall(function()
        if exit ~= nil then exit.skip() else screen:setVisible(true) end
    end)
    Pick.passing, Pick.skipping = false, false
    if not ok then error(err, 0) end
    Pick.record({ keep = true })
end

function Pick.press(kind, index)
    if kind == "card" then Pick.choose(index)
    elseif kind == "next" then Pick.confirm()
    elseif kind == "back" then Pick.back()
    elseif kind == "skip" then Pick.skip() end
end

function Pick.onMouseDown(self, x, y)
    local st = Pick.state
    if st ~= nil and st.layout ~= nil then
        local kind, index = ProjectALife.UI2StartPickPaint.hit(st.layout, x, y)
        Pick.press(kind, index)
    end
    return true
end

function Pick.onMouseDoubleClick(self, x, y)
    local st = Pick.state
    if st ~= nil and st.layout ~= nil then
        local kind, index = ProjectALife.UI2StartPickPaint.hit(st.layout, x, y)
        if kind == "card" and st.index == index then Pick.confirm() end
    end
    return true
end

function Pick.onMouseUp() return true end

function Pick.onMouseMove(self, dx, dy)
    local st = Pick.state
    if st == nil or st.layout == nil then return true end
    st.hot = ProjectALife.UI2StartPickPaint.hit(st.layout, self:getMouseX(), self:getMouseY())
    return true
end

function Pick.onMouseMoveOutside()
    local st = Pick.state
    if st ~= nil then st.hot = nil end
    return true
end

function Pick.onRightMouse() return true end

function Pick.onMouseWheel(self, delta)
    if type(delta) == "number" and delta ~= 0 then Pick.move(delta > 0 and 1 or -1) end
    return true
end

function Pick.onKeyPress(self, key)
    local k = Keyboard
    if Pick.state == nil then return end
    if key == k.KEY_LEFT or key == k.KEY_A then Pick.move(-1)
    elseif key == k.KEY_RIGHT or key == k.KEY_D then Pick.move(1)
    elseif key >= k.KEY_1 and key <= k.KEY_4 then Pick.choose(key - k.KEY_1 + 1)
    elseif key == k.KEY_RETURN or key == k.KEY_NUMPADENTER or key == k.KEY_SPACE then Pick.confirm()
    elseif key == k.KEY_BACK then Pick.back()
    elseif key == k.KEY_ESCAPE then Pick.skip() end
end

function Pick.install()
    if Pick.hooked or type(SandboxOptionsScreen) ~= "table" or type(SandboxOptionsScreen.setVisible) ~= "function" then return end
    if SandboxOptionsScreen.ProjectALifeStartPickHook then Pick.hooked = true; return end
    SandboxOptionsScreen.ProjectALifeStartPickHook = true
    Pick.hooked = true
    local original = SandboxOptionsScreen.setVisible
    Pick.original = original
    function SandboxOptionsScreen:setVisible(visible, joypadData)
        if visible then Pick.heal() end
        if visible and Pick.panel ~= nil and not Pick.passing then
            Pick.noteSkipped("busy")
            return
        end
        if visible and Pick.passing and not Pick.skipping then Pick.noteSkipped("busy") end
        if visible and not Pick.passing then
            local eligible, reason = Pick.eligible(self)
            if eligible and Pick.afterOn() then
                eligible, reason = false, "after_sandbox"
            end
            if eligible then
                local ok, opened = pcall(Pick.open, self)
                if ok and opened then return end
                Pick.metrics.failed = Pick.metrics.failed + 1
                Pick.close()
            else
                Pick.noteSkipped(reason)
            end
        end
        return original(self, visible, joypadData)
    end
    Pick.installPlay()
end

-- row startcard_after_sandbox: Play on the sandbox screen opens the cards first; the picks land on top of the loaded preset
function Pick.openAfter(screen)
    local eligible, reason = Pick.eligible(screen)
    if not eligible then
        Pick.noteSkipped(reason)
        return false
    end
    local ok, opened = pcall(Pick.open, screen, nil, true)
    if ok and opened then return true end
    Pick.metrics.failed = Pick.metrics.failed + 1
    Pick.close()
    return false
end

function Pick.installPlay()
    if type(SandboxOptionsScreen.onOptionMouseDown) ~= "function" then return end
    local press = SandboxOptionsScreen.onOptionMouseDown
    function SandboxOptionsScreen:onOptionMouseDown(button, x, y)
        if type(button) == "table" and button.internal == "PLAY" and not Pick.passing and Pick.panel == nil and Pick.afterOn() then
            if Pick.openAfter(self) then return end
        end
        return press(self, button, x, y)
    end
end

Pick.install()
if not Pick.hooked and Events ~= nil and Events.OnMainMenuEnter ~= nil then Events.OnMainMenuEnter.Add(Pick.install) end

return Pick
