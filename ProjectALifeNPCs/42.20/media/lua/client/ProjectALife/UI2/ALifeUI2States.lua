require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"

ProjectALife = ProjectALife or {}

local States = { row = "ui_pass", waitSlowMs = 6000, waitRetryMs = 9000, waitMaxTries = 3, sweepMs = 1400, sweepShare = 0.3, waitLines = 2 }
ProjectALife.UIStates = States

States.kinds = {
    secondary = { fill = "accentSoft", fillA = 0.9, over = "accentDim", mix = 0.45, edge = "accent", edgeA = 0.55, text = "accent" },
    primary = { fill = "accent", fillA = 1, over = "focus", mix = 0.5, edge = "accent", edgeA = 1, text = "onAccent" },
    important = { fill = "importantSoft", fillA = 0.95, over = "important", mix = 0.25, edge = "important", edgeA = 0.9, text = "important" },
    danger = { fill = "dangerSoft", fillA = 0.95, over = "danger", mix = 0.25, edge = "danger", edgeA = 0.9, text = "dangerText" },
    quiet = { fill = "raised", fillA = 0.9, over = "hover", mix = 1, edge = "border", edgeA = 1, text = "textDim" },
    disabled = { fill = "ink", fillA = 0.6, over = "ink", mix = 0, edge = "divider", edgeA = 1, text = "textDisabled" },
}

function States.active()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled(States.row) == true
end

function States.copy(role, alpha)
    local c = ProjectALife.UI2Theme.role(role)
    return { r = c.r, g = c.g, b = c.b, a = alpha or 1 }
end

function States.over(spec)
    local c = ProjectALife.UI2Theme.mixc(spec.fill, spec.over, spec.mix)
    return { r = c.r, g = c.g, b = c.b, a = 1 }
end

function States.paint(button, spec)
    button.backgroundColor = States.copy(spec.fill, spec.fillA)
    button.backgroundColorMouseOver = States.over(spec)
    button.borderColor = States.copy(spec.edge, spec.edgeA)
    button.textColor = States.copy(spec.text, 1)
    if button.borderColorEnabled ~= nil then
        button.borderColorEnabled = States.copy(spec.edge, spec.edgeA)
        button.backgroundColorEnabled = States.copy(spec.fill, spec.fillA)
    end
    return button
end

function States.button(button, kind)
    if type(button) ~= "table" then return button end
    local spec = States.kinds[kind]
    if spec == nil or kind == "disabled" then kind, spec = "secondary", States.kinds.secondary end
    button.uiKind = kind
    return States.paint(button, spec)
end

function States.enable(button, on)
    if type(button) ~= "table" then return button end
    if type(button.setEnable) == "function" then button:setEnable(on == true) end
    if on == true then return States.button(button, button.uiKind) end
    return States.paint(button, States.kinds.disabled)
end

function States.clamp(value)
    value = tonumber(value)
    if value == nil or value ~= value or value <= 0 then return 0 end
    if value >= 1 then return 1 end
    return value
end

function States.fraction(done, total)
    done, total = tonumber(done), tonumber(total)
    if done == nil or total == nil or done ~= done or total ~= total or total <= 0 then return 0 end
    return States.clamp(done / total)
end

function States.barRole(kind, fraction)
    if kind == "deadline" then
        if States.clamp(fraction) <= 0.25 then return "danger" end
        return "important"
    end
    if kind == "good" then return "success" end
    return "progress"
end

function States.calm()
    local prefs = ProjectALife.UI2Prefs
    return prefs ~= nil and type(prefs.calm) == "function" and prefs.calm() == true
end

function States.bar(el, x, y, w, h, fraction, kind)
    if w <= 0 or h <= 0 then return end
    local Kit = ProjectALife.UI2Kit
    local s = ProjectALife.UI2Theme.s
    Kit.rect(el, x, y, w, h, s.track, 0.6)
    if fraction == nil then
        local band = math.min(w, math.max(2, math.floor(w * States.sweepShare)))
        local swing = 0.5
        if not States.calm() then swing = 1 - math.abs(((Kit.now() % States.sweepMs) / States.sweepMs) * 2 - 1) end
        Kit.rect(el, x + math.floor((w - band) * swing), y, band, h, s.progress, 0.85)
    else
        local value = States.clamp(fraction)
        Kit.rect(el, x, y, math.floor(w * value), h, s[States.barRole(kind, value)], 0.92)
    end
    Kit.frame(el, x, y, w, h, s.border, 0.7)
end

function States.wait(store, now)
    if type(store) ~= "table" then return "idle" end
    if store.gaveUp == true then return "failed" end
    if store.pending ~= true or store.sentAt == nil then return "idle" end
    local waited = (tonumber(now) or 0) - store.sentAt
    if waited < States.waitSlowMs then return "loading" end
    if waited < States.waitRetryMs then return "slow" end
    return "retry"
end

function States.waitKey(state, tries)
    return tostring(state) .. ":" .. tostring(tries or 0)
end

function States.waitTone(state, tries)
    if state == "failed" then return "red" end
    if state == "retry" or ((state == "slow" or state == "loading") and (tries or 1) > 1) then return "amber" end
    return "faint"
end

function States.factionLine(console, playerNum, width)
    local store = console.factions
    local now = ProjectALife.UI2Kit.now()
    local state = States.wait(store, now)
    local tries = tonumber(store.tries) or 1
    if state == "retry" then
        if tries < States.waitMaxTries then
            console.requestFactions(playerNum, true)
            tries = tonumber(store.tries) or tries + 1
            state = "loading"
        else
            store.pending, store.gaveUp = false, true
            state = "failed"
        end
    end
    local key = States.waitKey(state, tries)
    if store.waitKey ~= key then
        local Text = ProjectALife.Text
        if state == "failed" then
            store.waitText = Text.ui("No answer from the server after {n} tries - reopen to retry", { n = tries })
        elseif tries > 1 then
            store.waitText = Text.ui("No answer from the server - asking again (try {n})", { n = tries })
        else
            store.waitText = Text.ui("Loading factions from the server")
        end
        store.waitKey, store.waitWidth = key, nil
    end
    width = tonumber(width) or 100000
    if store.waitWidth ~= width then
        local Kit = ProjectALife.UI2Kit
        local wrapped = Kit.wrap(UIFont.Small, store.waitText, width)
        local lines = {}
        for index = 1, math.min(#wrapped, States.waitLines) do lines[index] = wrapped[index] end
        if #wrapped > States.waitLines then lines[#lines] = Kit.fit(UIFont.Small, table.concat(wrapped, " ", States.waitLines), width) end
        store.waitLines, store.waitWidth = lines, width
    end
    return store.waitLines, States.waitTone(state, tries), state == "loading" or state == "slow" or state == "retry"
end

return States
