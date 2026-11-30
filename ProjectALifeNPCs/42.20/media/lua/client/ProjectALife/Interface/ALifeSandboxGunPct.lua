require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Gun = ProjectALife.SandboxGunPct or {}
ProjectALife.SandboxGunPct = Gun
Gun.MODE = "ALife.Loadouts_GunMode"
Gun.PERCENT = "ALife.Loadouts_GunPercent"
Gun.installed = Gun.installed or {}
Gun.metrics = Gun.metrics or { applied = 0, faults = 0 }

function Gun.enabled()
    local exp = ProjectALife.Experiments
    return exp ~= nil and exp.enabled("sandbox_gunpct_dynamic") == true
end

-- true while the percent row has to be shown (fixed percent selected, or the feature is off)
function Gun.wanted(controls)
    if not Gun.enabled() then return true end
    local mode = controls[Gun.MODE]
    if type(mode) ~= "table" then return true end
    return tonumber(mode.selected) == 2
end

function Gun.rowElements(control)
    local out = {}
    local parent = control.parent
    if type(parent) ~= "table" or type(parent.children) ~= "table" then return out, parent end
    local y = control:getY()
    for _, child in pairs(parent.children) do
        if child ~= control and type(child) == "table" and type(child.getY) == "function" and child:getY() == y then
            out[#out + 1] = child
        end
    end
    out[#out + 1] = control
    return out, parent
end

function Gun.shift(parent, rowY, delta, rows)
    local skip = {}
    for i = 1, #rows do skip[rows[i]] = true end
    for _, child in pairs(parent.children) do
        if type(child) == "table" and not skip[child] and type(child.getY) == "function" and type(child.setY) == "function" and child:getY() >= rowY then
            child:setY(child:getY() + delta)
        end
    end
    if type(parent.getScrollHeight) == "function" and type(parent.setScrollHeight) == "function" then
        parent:setScrollHeight(parent:getScrollHeight() + delta)
    end
end

function Gun.apply(controls)
    if type(controls) ~= "table" then return false end
    local control = controls[Gun.PERCENT]
    if type(control) ~= "table" or type(control.getY) ~= "function" then return false end
    local show = Gun.wanted(controls)
    local hidden = control.alifeGunHidden
    if show and hidden then
        local rows, parent = hidden.rows, control.parent
        for i = 1, #rows do
            if type(rows[i].setVisible) == "function" then rows[i]:setVisible(true) end
        end
        if type(parent) == "table" and type(parent.children) == "table" then
            Gun.shift(parent, control:getY(), hidden.delta, rows)
        end
        control.alifeGunHidden = nil
    elseif not show and not hidden then
        local rows, parent = Gun.rowElements(control)
        if type(parent) ~= "table" or type(parent.children) ~= "table" then return false end
        local rowY, nextY = control:getY(), nil
        for _, child in pairs(parent.children) do
            if type(child) == "table" and type(child.getY) == "function" and child:getY() > rowY and (nextY == nil or child:getY() < nextY) then
                nextY = child:getY()
            end
        end
        local delta = nextY ~= nil and (rowY - nextY) or 0
        for i = 1, #rows do
            if type(rows[i].setVisible) == "function" then rows[i]:setVisible(false) end
        end
        if delta ~= 0 then Gun.shift(parent, rowY, delta, rows) end
        control.alifeGunHidden = { delta = -delta, rows = rows }
    else
        return false
    end
    Gun.metrics.applied = Gun.metrics.applied + 1
    return true
end

function Gun.safeApply(screen)
    if type(screen) ~= "table" then return end
    local ok = pcall(Gun.apply, screen.controls)
    if not ok then Gun.metrics.faults = Gun.metrics.faults + 1 end
end

function Gun.wrap(class, name, key, after)
    if type(class) ~= "table" or type(class[name]) ~= "function" or Gun.installed[key] then return false end
    local original = class[name]
    class[name] = function(self, ...)
        local a, b, c = original(self, ...)
        after(self, ...)
        return a, b, c
    end
    Gun.installed[key] = true
    return true
end

function Gun.afterCombo(self, combo, optionName)
    if optionName == Gun.MODE then Gun.safeApply(self) end
end

function Gun.afterBuild(self)
    Gun.safeApply(self)
end

function Gun.install()
    for _, spec in ipairs({ { "SandboxOptionsScreen", "screen" }, { "ISServerSandboxOptionsUI", "admin" } }) do
        local class = _G[spec[1]]
        Gun.wrap(class, "onComboBoxSelected", spec[2] .. "Combo", Gun.afterCombo)
        Gun.wrap(class, "createPanel", spec[2] .. "Panel", Gun.afterBuild)
        Gun.wrap(class, "settingsToUI", spec[2] .. "Load", Gun.afterBuild)
    end
end

Gun.install()

if type(Events) == "table" then
    if Events.OnMainMenuEnter ~= nil then Events.OnMainMenuEnter.Add(Gun.install) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Gun.install) end
end

return Gun
