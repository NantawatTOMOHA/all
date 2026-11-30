require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Compat/ALifeFeatureGate"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Keys"
require "ProjectALife/UI2/ALifeUI2TalkAnim"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Hud"

ProjectALife = ProjectALife or {}

local Ux = {
    keyName = "ALife_TalkKey",
    settings = {
        easeMs = 400, tickCapMs = 250, settledMs = 2000, tolerance = 0.02,
        writeRetries = 20, fadeInMs = 320, closeMs = 250, othersMs = 200, flashMs = 320, rowMs = 280, rowStaggerMs = 40,
        stripInMs = 250, stripOutMs = 220, debounceMs = 200, fReleaseMs = 300, fStaleMs = 30000, swallowMs = 1500, reachTiles = 6, hintMs = 2500,
    },
    slow = { base = nil, applied = nil, target = nil, level = 0, at = nil, clock = nil, failures = 0, disabled = false },
    metrics = { engaged = 0, restored = 0, abandoned = 0, faults = 0, keys = 0, wheels = 0, cancels = 0, starts = 0, refused = 0 },
    swallowAt = nil, hintAt = nil, failedKey = false,
}
ProjectALife.TalkUx = Ux

function Ux.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Ux.smooth(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    return t * t * (3 - 2 * t)
end

function Ux.singlePlayer()
    if type(isClient) == "function" and isClient() == true then return false end
    if type(isServer) == "function" and isServer() == true then return false end
    return true
end

function Ux.slowOn()
    local lab = ProjectALife.Experiments
    if lab ~= nil and type(lab.enabled) == "function" and lab.enabled("talk_no_slowtime") == true then return false end
    return ProjectALife.FeatureGate.flag("Talk_SlowTimeWhileChoosing", true) and Ux.singlePlayer()
end

function Ux.slowFactor()
    return ProjectALife.FeatureGate.number("Talk_SlowTimeFactor", 0.2, 0.05, 1)
end

function Ux.fadeOn()
    return ProjectALife.FeatureGate.flag("Talk_FadeAnimations", true) and ProjectALife.UI2Kit.animated() == true
end

function Ux.player()
    if type(getSpecificPlayer) ~= "function" then return nil end
    local player = getSpecificPlayer(0)
    if player == nil then return nil end
    if type(player.isDead) == "function" and player:isDead() then return nil end
    return player
end

function Ux.gameTime()
    if type(getGameTime) ~= "function" then return nil end
    local ok, clock = pcall(getGameTime)
    if ok and clock ~= nil then return clock end
    return nil
end

function Ux.readSpeed(clock)
    if clock == nil or type(clock.getTrueMultiplier) ~= "function" then return nil end
    local ok, value = pcall(clock.getTrueMultiplier, clock)
    if ok and type(value) == "number" and value == value then return value end
    return nil
end

function Ux.writeSpeed(clock, value)
    if clock == nil or type(clock.setMultiplier) ~= "function" then return false end
    local ok = pcall(clock.setMultiplier, clock, value)
    return ok
end

function Ux.paused()
    if type(isGamePaused) == "function" and isGamePaused() == true then return true end
    if type(UIManager) == "table" and type(UIManager.getSpeedControls) == "function" then
        local ok, controls = pcall(UIManager.getSpeedControls)
        if ok and controls ~= nil and type(controls.getCurrentGameSpeed) == "function" then
            local good, speed = pcall(controls.getCurrentGameSpeed, controls)
            if good and type(speed) == "number" and speed <= 0 then return true end
        end
    end
    return false
end

function Ux.clearSlow()
    local S = Ux.slow
    S.base, S.applied, S.target, S.level, S.clock, S.failures = nil, nil, nil, 0, nil, 0
end

function Ux.engage()
    local S = Ux.slow
    if S.disabled then return false end
    local clock = Ux.gameTime()
    local speed = Ux.readSpeed(clock)
    if speed == nil or speed <= 0.001 or Ux.paused() then return false end
    S.base, S.applied, S.level, S.clock, S.failures = speed, speed, 0, clock, 0
    S.target = math.min(speed, 1) * Ux.slowFactor()
    Ux.metrics.engaged = Ux.metrics.engaged + 1
    return true
end

function Ux.abandon(clock, speed)
    local S = Ux.slow
    if clock ~= nil and speed ~= nil and S.base ~= nil and S.base >= 0.99 and speed > 0.001 and speed < 0.99 then
        Ux.writeSpeed(clock, S.base)
    end
    Ux.metrics.abandoned = Ux.metrics.abandoned + 1
    S.latched = true
    Ux.clearSlow()
end

function Ux.restoreNow()
    local S = Ux.slow
    if S.base == nil then return false end
    local clock = Ux.gameTime()
    local speed = Ux.readSpeed(clock)
    if speed ~= nil and math.abs(speed - S.applied) <= Ux.settings.tolerance then
        Ux.writeSpeed(clock, S.base)
        Ux.metrics.restored = Ux.metrics.restored + 1
    else
        Ux.metrics.abandoned = Ux.metrics.abandoned + 1
    end
    Ux.clearSlow()
    return true
end

function Ux.slowStep(now, want)
    local S, cfg = Ux.slow, Ux.settings
    local dt = 0
    if S.at ~= nil then dt = now - S.at end
    S.at = now
    if dt < 0 then dt = 0 elseif dt > cfg.tickCapMs then dt = cfg.tickCapMs end
    if S.base == nil then
        if not want then
            S.latched = false
            return
        end
        if S.latched or not Ux.engage() then return end
        dt = 0
    end
    local clock = Ux.gameTime()
    local speed = Ux.readSpeed(clock)
    if speed == nil or math.abs(speed - S.applied) > cfg.tolerance then
        Ux.abandon(clock, speed)
        return
    end
    S.clock = clock
    S.target = math.min(S.base, 1) * Ux.slowFactor()
    local goal = want and 1 or 0
    local step = dt / cfg.easeMs
    if S.level < goal then S.level = math.min(goal, S.level + step)
    elseif S.level > goal then S.level = math.max(goal, S.level - step) end
    local finishing = goal == 0 and S.level <= 0
    local value = S.base
    if not finishing then value = S.base + (S.target - S.base) * Ux.smooth(S.level) end
    if finishing or math.abs(value - S.applied) > 0.0005 then
        if Ux.writeSpeed(clock, value) then
            S.applied = value
            S.failures = 0
        else
            S.failures = S.failures + 1
            if S.failures >= cfg.writeRetries then
                S.disabled = true
                Ux.abandon(nil, nil)
            end
            return
        end
    end
    if finishing then
        Ux.metrics.restored = Ux.metrics.restored + 1
        Ux.clearSlow()
    end
end

function Ux.openWindow()
    local Talk2 = ProjectALife.UI2Talk
    local win = Talk2 ~= nil and Talk2.active or nil
    if win == nil or win.failed ~= nil or type(win.isVisible) ~= "function" or not win:isVisible() then return nil end
    if win.ux ~= nil and win.ux.closing ~= nil then return nil end
    return win
end

function Ux.closingWindow()
    local Talk2 = ProjectALife.UI2Talk
    local win = Talk2 ~= nil and Talk2.active or nil
    if win ~= nil and win.ux ~= nil and win.ux.closing ~= nil and win.failed == nil then return win end
    return nil
end

function Ux.classicWindow()
    local menu = ProjectALife.TalkMenu
    local win = menu ~= nil and menu.instance or nil
    if win == nil or win.isUI2 == true or type(win.isVisible) ~= "function" or not win:isVisible() then return nil end
    return win
end

function Ux.stripOpen()
    local A = ProjectALife.UI2Answer
    return A ~= nil and A.ask ~= nil and A.open == true
end

function Ux.windowChoosing(win)
    if win == nil then return false end
    for _, button in ipairs(win.buttons or {}) do
        if button.choice ~= nil and button.enable == true then return true end
    end
    return false
end

function Ux.classicChoosing(win)
    if win == nil or win.waitingAt ~= nil or win.interrupted == true then return false end
    for _, button in ipairs(win.buttons or {}) do
        if button.choice ~= nil and type(button.isVisible) == "function" and button:isVisible() then return true end
    end
    return false
end

function Ux.choosing()
    if Ux.player() == nil then return false end
    if Ux.windowChoosing(Ux.openWindow()) then return true end
    if Ux.classicChoosing(Ux.classicWindow()) then return true end
    local A = ProjectALife.UI2Answer
    return Ux.stripOpen() and A.flash == nil
end

function Ux.anyOpen()
    return Ux.openWindow() ~= nil or Ux.closingWindow() ~= nil or Ux.classicWindow() ~= nil or Ux.stripOpen()
end

function Ux.tickBody()
    local S = Ux.slow
    local want = false
    if S.base == nil and not Ux.anyOpen() then
        S.at = nil
        return
    end
    if Ux.slowOn() then want = Ux.choosing() end
    if S.base == nil and not want then
        S.at = nil
        S.latched = false
        return
    end
    Ux.slowStep(Ux.now(), want)
end

function Ux.onTick()
    local handlers = ProjectALife.Handlers
    local ok, err
    if handlers ~= nil and type(handlers.latchedCall) == "function" then
        ok, err = handlers.latchedCall("ALifeUI2TalkUx.tick", Ux.tickBody)
    else
        ok, err = pcall(Ux.tickBody)
    end
    if ok then return end
    Ux.metrics.faults = Ux.metrics.faults + 1
    pcall(Ux.restoreNow)
    if Ux.metrics.faults == 1 then print("[ALIFE-UI2] talk slow-down failed: " .. string.sub(tostring(err), 1, 160)) end
end

function Ux.onSave()
    pcall(Ux.restoreNow)
end

function Ux.onStart()
    Ux.fLatch = nil
    Ux.installLightGuard()
    Ux.clearSlow()
    Ux.slow.at = nil
    Ux.slow.latched = false
    Ux.swallowAt = nil
    if not Ux.singlePlayer() then return end
    if type(getDebug) == "function" and getDebug() == true then return end
    local clock = Ux.gameTime()
    local speed = Ux.readSpeed(clock)
    if speed ~= nil and speed > 0.001 and speed < 0.99 then
        Ux.writeSpeed(clock, 1)
        Ux.metrics.restored = Ux.metrics.restored + 1
    end
end

function Ux.attach(win)
    win.ux = { openedAt = Ux.now(), rows = {}, closing = nil, pick = nil, hard = false, mouseX = nil, mouseY = nil }
    return win.ux
end

function Ux.windowAlpha(win, now)
    local ux = win.ux
    if ux == nil or not Ux.fadeOn() then return 1 end
    local alpha = Ux.smooth((now - ux.openedAt) / ProjectALife.UI2TalkAnim.ms("openMs"))
    if ux.closing ~= nil then
        alpha = math.min(alpha, 1 - Ux.smooth((now - ux.closing.at) / Ux.settings.closeMs))
    end
    return alpha
end

function Ux.rowAlpha(win, key, index, now)
    local ux = win.ux
    if ux == nil or not Ux.fadeOn() then return 1 end
    local seen = ux.rows[key]
    if seen == nil then
        seen = now
        ux.rows[key] = now
    elseif now - seen >= Ux.settings.settledMs then
        return 1
    end
    local anim = ProjectALife.UI2TalkAnim
    return Ux.smooth((now - seen - (index - 1) * anim.ms("rowStaggerMs")) / math.max(1, anim.ms("rowMs")))
end

function Ux.onPick(win, button)
    local style = ProjectALife.TalkStyle
    if style ~= nil then style.onPick(win, button) end
    local ux = win.ux
    if ux == nil or button == nil or button.choice == nil or button.choice.localOnly == true then return end
    ux.pick = { id = button.choice.id, at = Ux.now() }
end

function Ux.pickState(win, now)
    local ux = win.ux
    local pick = ux ~= nil and ux.pick or nil
    if pick == nil then return nil end
    if win.waitingAt == nil and now - pick.at > Ux.settings.flashMs then
        ux.pick = nil
        ux.rows = {}
        return nil
    end
    return pick
end

function Ux.othersAlpha(win, choiceId, now)
    if win.ux == nil or win.ux.pick == nil or not Ux.fadeOn() then return 1 end
    local pick = Ux.pickState(win, now)
    if pick == nil or pick.id == choiceId then return 1 end
    return 1 - Ux.smooth((now - pick.at) / Ux.settings.othersMs)
end

function Ux.flashAlpha(win, choiceId, now)
    if win.ux == nil or win.ux.pick == nil or not Ux.fadeOn() then return 0 end
    local pick = Ux.pickState(win, now)
    if pick == nil or pick.id ~= choiceId then return 0 end
    local age = now - pick.at
    if age < 0 or age >= Ux.settings.flashMs then return 0 end
    return 1 - age / Ux.settings.flashMs
end

Ux.hoverStep = 2

function Ux.pointer(win)
    if type(Mouse) == "table" and type(Mouse.getXA) == "function" and type(Mouse.getYA) == "function" then
        return Mouse.getXA(), Mouse.getYA()
    end
    return win:getMouseX(), win:getMouseY()
end

function Ux.hoverMoved(win, x, y)
    local ux = win.ux
    if ux == nil then return true end
    local ax, ay = Ux.pointer(win)
    if ux.mouseX == nil then
        ux.mouseX, ux.mouseY = ax, ay
        return true
    end
    if math.abs(ax - ux.mouseX) >= Ux.hoverStep or math.abs(ay - ux.mouseY) >= Ux.hoverStep then
        ux.mouseX, ux.mouseY = ax, ay
        return true
    end
    return false
end

function Ux.deferClose(win)
    local ux = win.ux
    if ux == nil or ux.closing ~= nil or ux.hard == true or win.failed ~= nil or win.fellBack == true then return false end
    if type(win.isVisible) ~= "function" or not win:isVisible() or not Ux.fadeOn() then return false end
    if Ux.player() == nil then return false end
    win.hold, win.armed = nil, nil
    ux.closing = { at = Ux.now() }
    return true
end

function Ux.finishClose(win, now)
    local ux = win.ux
    if ux == nil or ux.closing == nil then return false end
    if Ux.fadeOn() and now - ux.closing.at < Ux.settings.closeMs then return false end
    ux.hard = true
    win:close()
    return true
end

function Ux.harden(win)
    if win ~= nil and win.ux ~= nil then win.ux.hard = true end
end

function Ux.boundK(key)
    return ProjectALife.UI2Keys.pressed(Ux.keyName, key)
end

function Ux.bound(key)
    return Ux.boundK(key) or (Ux.fOn() and Ux.fPressed(key))
end

function Ux.keyReady(openedAt, now)
    return openedAt == nil or now - openedAt >= Ux.settings.debounceMs
end

function Ux.lightName()
    if Ux.lightId == nil and KeybindId ~= nil and KeybindId.LIGHT_SOURCE ~= nil then
        Ux.lightId = KeybindId.LIGHT_SOURCE:getId()
    end
    return Ux.lightId
end

function Ux.fOn()
    if not ProjectALife.FeatureGate.flag("Talk_KeyF", true) then return false end
    local name = Ux.lightName()
    return name ~= nil and ProjectALife.UI2Keys.code(name) ~= nil
end

function Ux.fPressed(key)
    local name = Ux.lightName()
    return name ~= nil and ProjectALife.UI2Keys.pressed(name, key)
end

function Ux.keyLabel()
    if Ux.fOn() then return ProjectALife.UI2Keys.label(Ux.lightName(), "F") end
    return ProjectALife.UI2Keys.label(Ux.keyName, "K")
end

function Ux.hasKey()
    return Ux.fOn() or ProjectALife.UI2Keys.code(Ux.keyName) ~= nil
end

function Ux.fLive(player)
    if player == nil or not Ux.fOn() then return false end
    if type(isGamePaused) == "function" and isGamePaused() == true then return false end
    if type(player.isAsleep) == "function" and player:isAsleep() then return false end
    if type(player.getVehicle) == "function" and player:getVehicle() ~= nil then return false end
    if type(player.isAiming) == "function" and player:isAiming() == true then return Ux.lookAim(0) end
    local A = ProjectALife.UI2Answer
    if A ~= nil and A.ask ~= nil and A.flash == nil then return true end
    local Prompt = ProjectALife.TalkPrompt
    local slot = Prompt ~= nil and type(Prompt.slots) == "table" and Prompt.slots[0] or nil
    if slot ~= nil and slot.candidate ~= nil and slot.target == 1 and slot.button ~= nil and slot.button:isVisible() then
        return true
    end
    local found = Ux.nearest(0, player)
    if found == nil then return false end
    if Prompt ~= nil and type(Prompt.hostileHint) == "function" and Prompt.hostileHint(found.record, player, found.shell) then return false end
    local speech = ProjectALife.Speech
    if type(speech.sees) ~= "function" then return true end
    return speech.sees(player, found.shell) == true
end

function Ux.onKeyDown(key)
    if key == nil or not Ux.fPressed(key) then return end
    local latch = Ux.fLatch
    local now = Ux.now()
    if latch ~= nil and latch.releasedAt == nil and now - latch.at <= Ux.settings.fStaleMs then return end
    if Ux.fOn() and Ux.anyOpen() then
        Ux.fLatch = { at = now, inTalk = true }
    elseif Ux.fLive(Ux.player()) then
        Ux.fLatch = { at = now }
    else
        Ux.fLatch = nil
    end
end

function Ux.swallowLight(key)
    local latch = Ux.fLatch
    if latch == nil or not Ux.fPressed(key) then return false end
    local now = Ux.now()
    if latch.releasedAt == nil then
        if now - latch.at <= Ux.settings.fStaleMs then return true end
    elseif now - latch.releasedAt <= Ux.settings.fReleaseMs then
        return true
    end
    Ux.fLatch = nil
    return false
end

function Ux.guardedCheck(key)
    local ok, hit = pcall(Ux.swallowLight, key)
    if ok and hit == true then return false end
    return Ux.lightOriginal(key)
end

function Ux.installLightGuard()
    local radial = ISLightSourceRadialMenu
    if Ux.lightOriginal ~= nil or type(radial) ~= "table" or type(radial.checkKey) ~= "function" then return false end
    Ux.lightOriginal = radial.checkKey
    radial.checkKey = Ux.guardedCheck
    return true
end

function Ux.direction(delta)
    delta = tonumber(delta)
    if delta == nil or delta == 0 or delta ~= delta then return 0 end
    if delta > 0 then return 1 end
    return -1
end

function Ux.wheelWindow(win, dir)
    local slots = win.choiceSlots or 4
    local total = tonumber(win.choiceTotal) or #(win.buttons or {})
    if total <= 0 or win.waitingAt ~= nil or win.interrupted then return false end
    local page = win.page or 1
    local here = (page - 1) * slots + (win.cursor or 1)
    local at = (here - 1 + dir + total) % total + 1
    for _ = 1, total do
        local toPage = math.floor((at - 1) / slots) + 1
        local toIndex = (at - 1) % slots + 1
        local usable = true
        if toPage == page then
            local button = win.buttons[toIndex]
            usable = button ~= nil and button.enable == true
        end
        if usable then
            if win.ux ~= nil then win.ux.mouseX, win.ux.mouseY = Ux.pointer(win) end
            win.cursor = toIndex
            if toPage ~= page then
                win.page = toPage
                win:refreshChoices()
            end
            return true
        end
        at = (at - 1 + dir + total) % total + 1
    end
    return false
end

function Ux.wheel(delta)
    local dir = Ux.direction(delta)
    if dir == 0 then return false end
    local win = Ux.openWindow()
    if win ~= nil then
        Ux.metrics.wheels = Ux.metrics.wheels + 1
        Ux.wheelWindow(win, dir)
        return true
    end
    if Ux.closingWindow() ~= nil then return true end
    local A = ProjectALife.UI2Answer
    if Ux.stripOpen() and type(A.moveSel) == "function" then
        Ux.metrics.wheels = Ux.metrics.wheels + 1
        A.moveSel(dir)
        return true
    end
    return false
end

function Ux.cancel()
    local win = Ux.openWindow()
    if win ~= nil then
        Ux.metrics.cancels = Ux.metrics.cancels + 1
        win.closeWhy = "right_click"
        win:close()
        return "talk"
    end
    if Ux.closingWindow() ~= nil then return "closing" end
    local classic = Ux.classicWindow()
    if classic ~= nil then
        Ux.metrics.cancels = Ux.metrics.cancels + 1
        classic:close()
        return "classic"
    end
    if Ux.stripOpen() then
        local A = ProjectALife.UI2Answer
        if A.flash == nil then
            Ux.metrics.cancels = Ux.metrics.cancels + 1
            A.setOpen(false)
        end
        return "strip"
    end
    return nil
end

function Ux.rightPress()
    local kind = Ux.cancel()
    if kind ~= nil then Ux.swallowAt = Ux.now() end
    return kind
end

function Ux.swallowing()
    if Ux.swallowAt == nil then return false end
    if Ux.now() - Ux.swallowAt > Ux.settings.swallowMs then
        Ux.swallowAt = nil
        return false
    end
    return true
end

function Ux.layerWheel(layer, delta)
    local ok, handled = pcall(Ux.wheel, delta)
    return ok and handled == true
end

function Ux.layerRightDown(layer, x, y)
    local ok, kind = pcall(Ux.rightPress)
    return ok and kind ~= nil
end

function Ux.layerRightUp(layer, x, y)
    if Ux.swallowing() then
        Ux.swallowAt = nil
        return true
    end
    return Ux.anyOpen()
end

function Ux.windowRightDown(win)
    Ux.rightPress()
    return true
end

function Ux.windowRightUp(win)
    Ux.swallowAt = nil
    return true
end

function Ux.attachLayer(layer)
    if layer == nil then return layer end
    layer.onMouseWheel = Ux.layerWheel
    layer.onRightMouseDown = Ux.layerRightDown
    layer.onRightMouseUp = Ux.layerRightUp
    return layer
end

function Ux.nearest(num, player)
    local menu = ProjectALife.TalkMenu
    if menu == nil or type(menu.contextShells) ~= "function" or type(menu.recordFor) ~= "function"
            or type(menu.canTalk) ~= "function" or type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    local list, indexed = menu.contextShells(cell, player, false)
    if list == nil then return nil end
    local count = indexed and #list or list:size()
    local reach = Ux.settings.reachTiles * Ux.settings.reachTiles
    local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
    local best, bestSq = nil, nil
    for index = 1, count do
        local shell
        if indexed then shell = list[index] else shell = list:get(index - 1) end
        if shell ~= nil and type(shell.isDead) == "function" and type(shell.getZ) == "function" and not shell:isDead()
                and math.floor(shell:getZ()) == pz then
            local sq = (shell:getX() - px) ^ 2 + (shell:getY() - py) ^ 2
            if sq <= reach and (bestSq == nil or sq < bestSq) then
                local uid = ProjectALife.Speech.variable(shell, "ALifeUID")
                local record = uid ~= nil and uid ~= "" and menu.recordFor(tostring(uid)) or nil
                if record ~= nil and menu.canTalk(shell, record) then
                    best, bestSq = { uid = tostring(uid), shell = shell, record = record }, sq
                end
            end
        end
    end
    return best
end

function Ux.hint(player, text)
    local now = Ux.now()
    if Ux.hintAt ~= nil and now - Ux.hintAt < Ux.settings.hintMs then return end
    Ux.hintAt = now
    if ProjectALife.Notice ~= nil and ProjectALife.Notice.line("talk", text, "info", "talk:hint") then return end
    if type(HaloTextHelper) == "table" and type(HaloTextHelper.addText) == "function" then
        HaloTextHelper.addText(player, text)
    end
end

-- Viewpoint look prompt: the talk key may start the faced NPC's talk while aiming (TalkPrompt.fromLook)
function Ux.lookAim(num)
    local Prompt = ProjectALife.TalkPrompt
    if Prompt == nil or type(Prompt.lookOn) ~= "function" or not Prompt.lookOn(num or 0) then return false end
    local slot = type(Prompt.slots) == "table" and Prompt.slots[num or 0] or nil
    return slot ~= nil and slot.target == 1 and type(slot.candidate) == "table" and slot.candidate.kind == "look"
        and slot.button ~= nil and slot.button:isVisible() == true
end

function Ux.refuseAim(player, quiet)
    local lab = ProjectALife.Experiments
    if lab ~= nil and type(lab.enabled) == "function" and lab.enabled("viewpoint_look_prompt") == true then
        Ux.metrics.refused = Ux.metrics.refused + 1
        if quiet ~= true then Ux.hint(player, ProjectALife.Text.ui("Lower your weapon to talk")) end
    end
    return false, "aiming"
end

function Ux.startTalk(num, quiet)
    num = num or 0
    local player = Ux.player()
    if player == nil then return false, "no_player" end
    if type(player.isAsleep) == "function" and player:isAsleep() then return false, "asleep" end
    if type(player.getVehicle) == "function" and player:getVehicle() ~= nil then return false, "vehicle" end
    if type(player.isAiming) == "function" and player:isAiming() == true and not Ux.lookAim(num) then return Ux.refuseAim(player, quiet) end
    local A = ProjectALife.UI2Answer
    if A ~= nil and A.ask ~= nil and A.flash == nil then
        A.setOpen(true)
        Ux.metrics.starts = Ux.metrics.starts + 1
        return true, "strip"
    end
    local Prompt = ProjectALife.TalkPrompt
    local slot = Prompt ~= nil and type(Prompt.slots) == "table" and Prompt.slots[num] or nil
    if slot ~= nil and slot.candidate ~= nil and slot.target == 1 and slot.button ~= nil and slot.button:isVisible()
            and type(Prompt.click) == "function" then
        Prompt.click(slot, slot.button)
        Ux.metrics.starts = Ux.metrics.starts + 1
        return true, "prompt"
    end
    local found = Ux.nearest(num, player)
    local menu = ProjectALife.TalkMenu
    if found == nil or menu == nil or type(menu.open) ~= "function" then
        Ux.metrics.refused = Ux.metrics.refused + 1
        if quiet ~= true then Ux.hint(player, ProjectALife.Text.ui("Nobody to talk to")) end
        return false, "nobody"
    end
    local key = nil
    if type(ProjectALife.Speech.playerKey) == "function" then key = ProjectALife.Speech.playerKey(player) end
    local _, name, faction, role, known = menu.describe(found.record, key, 1)
    menu.open(num, found.uid, found.shell, name, faction, role, known)
    Ux.metrics.starts = Ux.metrics.starts + 1
    return true, "nearest"
end

function Ux.onKey(key)
    if key == nil then return end
    local latch = Ux.fLatch
    local viaF = latch ~= nil and latch.releasedAt == nil and Ux.fPressed(key)
    if viaF then
        latch.releasedAt = Ux.now()
        if latch.inTalk == true then return end
    elseif not Ux.boundK(key) then
        return
    end
    Ux.metrics.keys = Ux.metrics.keys + 1
    if Ux.openWindow() ~= nil or Ux.closingWindow() ~= nil or Ux.classicWindow() ~= nil or Ux.stripOpen() then return end
    local ok, err = pcall(Ux.startTalk, 0, viaF)
    if not ok and not Ux.failedKey then
        Ux.failedKey = true
        print("[ALIFE-UI2] talk key failed: " .. string.sub(tostring(err), 1, 160))
    end
end

function Ux.registerKey()
    local default = nil
    if type(Keyboard) == "table" then default = Keyboard.KEY_K end
    return ProjectALife.UI2Keys.register(Ux.keyName, default)
end

Ux.registerKey()
Ux.installLightGuard()

local hud = ProjectALife.UI2Hud
if hud ~= nil and hud.layer ~= nil then Ux.attachLayer(hud.layer) end

if type(Events) == "table" then
    if Events.OnKeyStartPressed ~= nil then Events.OnKeyStartPressed.Add(ProjectALife.TalkUi.guarded(Ux.onKeyDown)) end
    if Events.OnKeyPressed ~= nil then Events.OnKeyPressed.Add(ProjectALife.TalkUi.guarded(Ux.onKey)) end
    if Events.OnSave ~= nil then Events.OnSave.Add(Ux.onSave) end
    if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(Ux.onSave)) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(ProjectALife.TalkUi.guarded(Ux.onStart)) end
    if Events.OnTick ~= nil then
        if ProjectALife.Handlers ~= nil then
            ProjectALife.Handlers.add("OnTick", "ALifeUI2TalkUx", Ux.onTick, { safe = true })
        else
            Events.OnTick.Add(Ux.onTick)
        end
    end
end

return Ux
