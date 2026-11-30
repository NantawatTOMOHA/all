ProjectALife = ProjectALife or {}

local Ui = {
    minOpacity = 40,
    maxOpacity = 100,
}
ProjectALife.TalkUi = Ui

function Ui.opacity()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = type(vars) == "table" and tonumber(vars.Talk_UIOpacity) or nil
    if value == nil or value ~= value then return 1 end
    value = math.floor(value)
    if value < Ui.minOpacity then value = Ui.minOpacity end
    if value > Ui.maxOpacity then value = Ui.maxOpacity end
    return value / 100
end

function Ui.shade(alpha)
    return alpha * Ui.opacity()
end

function Ui.startButton()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) == "table" and vars.Talk_StartButton == false then return false end
    return true
end

function Ui.chatMode()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = type(vars) == "table" and tonumber(vars.Text_NpcChatLog) or nil
    if value == nil or value ~= value then return 0 end
    value = math.floor(value)
    if value >= 3 then return 2 end
    if value == 2 then return 1 end
    return 0
end

function Ui.visitStamp(record)
    if type(record) ~= "table" then return nil end
    local memory = record.memory
    local stamp = type(memory) == "table" and memory.visit or nil
    if type(stamp) == "table" and stamp.generation == record.generation then return stamp end
    return nil
end

function Ui.no()
    return false
end

function Ui.passThrough(element)
    if element == nil then return element end
    if type(element.setWantMouseEvents) == "function" then element:setWantMouseEvents(false) end
    element.wantMouseEvents = false
    element.onMouseDown, element.onMouseUp = Ui.no, Ui.no
    element.onRightMouseDown, element.onRightMouseUp = Ui.no, Ui.no
    element.onMouseWheel = Ui.no
    return element
end

Ui.dragLayers = {}
Ui.dragMetrics = { hidden = 0, shown = 0 }

function Ui.dragFixOn()
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled("dragdrop_fix") == true
end

function Ui.dragging()
    return type(ISMouseDrag) == "table" and ISMouseDrag.dragging ~= nil
end

function Ui.dragPass(key, element)
    Ui.dragLayers[key] = element
    if element ~= nil then element.dragHidden = nil end
    if element ~= nil and Ui.layersOn() then Ui.fitLayer(element, Ui.cursorActive()) end
    return element
end

Ui.layerMetrics = { fits = 0, cursorFrames = 0, full = 0 }

function Ui.layersOn()
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled("ui_layers_never_block") == true
end

function Ui.cursorActive()
    if Ui.dragging() then return true end
    if type(getCell) ~= "function" then return false end
    local cell = getCell()
    if cell == nil or type(cell.getDrag) ~= "function" then return false end
    for num = 0, 3 do
        if cell:getDrag(num) ~= nil then return true end
    end
    return false
end

function Ui.screenSize()
    local core = type(getCore) == "function" and getCore() or nil
    if core == nil then return 0, 0 end
    return core:getScreenWidth(), core:getScreenHeight()
end

function Ui.fitLayer(element, cursor)
    if element == nil or element.removed == true or type(element.setWidth) ~= "function" then return end
    local w, h = 0, 0
    if cursor ~= true and type(element.wantsFull) == "function" then
        local ok, full = pcall(element.wantsFull, element)
        if ok and full == true then
            w, h = Ui.screenSize()
            Ui.layerMetrics.full = Ui.layerMetrics.full + 1
        end
    end
    if element.width ~= w then element:setWidth(w); Ui.layerMetrics.fits = Ui.layerMetrics.fits + 1 end
    if element.height ~= h then element:setHeight(h) end
end

function Ui.fitSweep()
    if not Ui.layersOn() then return end
    local cursor = Ui.cursorActive()
    if cursor then Ui.layerMetrics.cursorFrames = Ui.layerMetrics.cursorFrames + 1 end
    for _, element in pairs(Ui.dragLayers) do Ui.fitLayer(element, cursor) end
end

function Ui.showLayer(element)
    if element == nil then return end
    if Ui.dragFixOn() and Ui.dragging() then
        element.dragHidden = true
        return
    end
    element:setVisible(true)
end

function Ui.hideLayer(element)
    if element == nil then return end
    element.dragHidden = nil
    element:setVisible(false)
end

Ui.staleAge = 0
Ui.staleMetrics = { driving = 0, splash = 0 }

function Ui.noCaptureOn()
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled("ui_nocapture") == true
end

function Ui.staleSweep()
    if not Ui.noCaptureOn() then return end
    Ui.staleAge = Ui.staleAge + 1
    if Ui.staleAge < 60 then return end
    Ui.staleAge = 0
    local driving = ProjectALife.DrivingPanel
    if type(driving) == "table" and driving.modal ~= nil and type(driving.closeCrew) == "function" then
        local window = driving.window
        if window == nil or type(window.isVisible) ~= "function" or not window:isVisible() then
            driving.closeCrew()
            Ui.staleMetrics.driving = Ui.staleMetrics.driving + 1
        end
    end
    local splash = ProjectALife.SplashScreen
    if type(splash) == "table" and splash.panel ~= nil and type(splash.close) == "function"
            and type(getSpecificPlayer) == "function" and getSpecificPlayer(0) ~= nil then
        splash.close()
        Ui.staleMetrics.splash = Ui.staleMetrics.splash + 1
    end
end

function Ui.dragSweep()
    Ui.staleSweep()
    Ui.fitSweep()
    if not Ui.dragFixOn() then return end
    local dragging = Ui.dragging()
    for _, element in pairs(Ui.dragLayers) do
        if dragging then
            if element.dragHidden ~= true and element:isVisible() then
                element.dragHidden = true
                element:setVisible(false)
                Ui.dragMetrics.hidden = Ui.dragMetrics.hidden + 1
            end
        elseif element.dragHidden == true then
            element.dragHidden = nil
            if element.removed ~= true then
                element:setVisible(true)
                Ui.dragMetrics.shown = Ui.dragMetrics.shown + 1
            end
        end
    end
end

Ui.scale = 1
Ui.scaleCheckedAt = nil
Ui.scaleCheckMs = 500
Ui.scaleListeners = {}
Ui.fontCache = {}
Ui.hooked = false
Ui.scaleMetrics = { changes = 0, listenerFaults = 0 }

function Ui.readScale()
    local prefs = ProjectALife.MenuPrefs
    local scale = 1
    if prefs ~= nil and type(prefs.textScale) == "function" then
        local ok, value = pcall(prefs.textScale)
        if ok then scale = tonumber(value) or 1 end
    end
    if scale ~= 1.25 and scale ~= 1.5 and scale ~= 2 then scale = 1 end
    return scale
end

function Ui.hookScale()
    if Ui.hooked then return end
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.onTextScale) ~= "function" then return end
    Ui.hooked = true
    pcall(prefs.onTextScale, Ui.scaleChanged)
end

function Ui.textScale()
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    if Ui.scaleCheckedAt == nil or now - Ui.scaleCheckedAt >= Ui.scaleCheckMs or now < Ui.scaleCheckedAt then
        Ui.scaleCheckedAt = now
        Ui.hookScale()
        local scale = Ui.readScale()
        if scale ~= Ui.scale then Ui.scaleChanged(scale) end
    end
    return Ui.scale
end

function Ui.scaleChanged(value)
    local scale = tonumber(value) or 1
    if scale ~= 1.25 and scale ~= 1.5 and scale ~= 2 then scale = 1 end
    if scale == Ui.scale then return end
    Ui.scale = scale
    Ui.fontCache = {}
    Ui.scaleMetrics.changes = Ui.scaleMetrics.changes + 1
    for _, listener in ipairs(Ui.scaleListeners) do
        local ok = pcall(listener, scale)
        if not ok then Ui.scaleMetrics.listenerFaults = Ui.scaleMetrics.listenerFaults + 1 end
    end
end

function Ui.onTextScale(listener)
    if type(listener) ~= "function" then return false end
    for _, known in ipairs(Ui.scaleListeners) do
        if known == listener then return true end
    end
    Ui.scaleListeners[#Ui.scaleListeners + 1] = listener
    Ui.hookScale()
    return true
end

function Ui.families()
    if UIFont == nil then return {} end
    local lab = ProjectALife.Experiments
    if lab == nil or lab.enabled("ghsync2_font_cap") ~= true then
        return {
            { UIFont.Small, UIFont.Medium, UIFont.Large, UIFont.Massive },
            { UIFont.NewSmall, UIFont.NewMedium, UIFont.NewLarge, UIFont.Massive },
        }
    end
    return {
        { UIFont.Small, UIFont.Medium, UIFont.Large },
        { UIFont.NewSmall, UIFont.NewMedium, UIFont.NewLarge },
    }
end

function Ui.fontHeight(font)
    local manager = type(getTextManager) == "function" and getTextManager() or nil
    if manager == nil or font == nil then return 0 end
    return tonumber(manager:getFontHeight(font)) or 0
end

Ui.fontCalls = 0

function Ui.font(base)
    local scale = Ui.scale
    Ui.fontCalls = Ui.fontCalls + 1
    if Ui.fontCalls >= 64 or Ui.scaleCheckedAt == nil then
        Ui.fontCalls = 0
        scale = Ui.textScale()
    end
    if scale == 1 or base == nil then return base end
    local key = tostring(base)
    local cached = Ui.fontCache[key]
    if cached ~= nil then return cached end
    local chosen = base
    for _, family in ipairs(Ui.families()) do
        local at = nil
        for index, font in ipairs(family) do
            if font ~= nil and font == base and at == nil then at = index end
        end
        if at ~= nil then
            local target = Ui.fontHeight(base) * scale * 0.92
            chosen = family[#family] or base
            for index = at, #family do
                local font = family[index]
                if font ~= nil and Ui.fontHeight(font) >= target then
                    chosen = font
                    break
                end
            end
            break
        end
    end
    Ui.fontCache[key] = chosen
    return chosen
end

function Ui.px(value)
    local scale = Ui.textScale()
    if scale == 1 then return value end
    return math.floor(value * scale + 0.5)
end

Ui.faults = 0

function Ui.guarded(fn)
    return function(...)
        local ok, result = pcall(fn, ...)
        if ok then return result end
        Ui.faults = Ui.faults + 1
        Ui.lastFault = string.sub(tostring(result), 1, 160)
        return nil
    end
end

return Ui
