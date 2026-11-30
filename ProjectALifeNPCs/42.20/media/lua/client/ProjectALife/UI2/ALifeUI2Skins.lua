ProjectALife = ProjectALife or {}

local Skins = {
    built = {},
    defs = {},
}
ProjectALife.UI2Skins = Skins

Skins.defs.tracker = {
    new = {
        title = "text", titleLost = "text", stripe = "accent", stripeLost = "important",
        word = "textDim", wordLost = "important", clock = "text", clockLate = "danger",
        head = "important", headOptional = "accent", hint = "textDim", hintLead = "text",
        markOptional = "accent", flash = "important",
        compassFrame = "accent", compassText = "textDim", compassArrow = "accent", compassValue = "text", compassUnit = "textDim", compassHere = "important",
        timerTrack = "track", timerFill = "important", timerLate = "danger",
        segTrack = "track", segDone = "progress", segCurrent = "progress",
        stepTick = "textMuted", stepDone = "textMuted", stepCurrent = "text", stepCurrentBg = "important", stepNext = "textMuted", stepNextText = "textDim",
        extraRule = "divider", extraName = "textDim", extraLost = "important", extraObjective = "textMuted", extraMore = "textMuted",
        compactMore = "textDim", compactLabel = "text", compactArrow = "accent",
        plateFill = "panel", plateInk = "ink", plateEdge = "border", plateArm = "frame",
    },
    old = {
        title = "optName", titleLost = "amber", stripe = "optName", stripeLost = "amber",
        word = "dim", wordLost = "amber", clock = "text", clockLate = "red",
        head = "optCream", headOptional = "optCyan", hint = "dim", hintLead = "optCream",
        markOptional = "optCyan", flash = "optImportant",
        compassFrame = "line", compassText = "dim", compassArrow = "optImportant", compassValue = "optCream", compassUnit = "dim", compassHere = "optImportant",
        timerTrack = "blood", timerFill = "optImportant", timerLate = "red",
        segTrack = "black", segDone = "optImportant", segCurrent = "optImportant",
        stepTick = "optCyan", stepDone = "faint", stepCurrent = "optCream", stepCurrentBg = "optImportant", stepNext = "faint", stepNextText = "dim",
        extraRule = "hair", extraName = "optName", extraLost = "amber", extraObjective = "dim", extraMore = "faint",
        compactMore = "dim", compactLabel = "optCream", compactArrow = "optImportant",
        plateFill = "raised", plateInk = "ink", plateEdge = "frame", plateArm = "hair",
    },
}

Skins.defs.toast = {
    new = {
        info = "accent", pos = "accent", good = "success", warn = "important", bad = "danger",
        ink = "ink", text = "text", detail = "textDim", back = "scrim", timerTrack = "track", timerFill = "danger",
        tabOn = "accent", tabOff = "border", tabText = "textDim", empty = "textMuted", quiet = "border", quietText = "textDim", clock = "textMuted",
    },
    old = {
        info = "accent", pos = "accent", good = "green", warn = "optImportant", bad = "red",
        ink = "ink", text = "text", detail = "dim", back = "black", timerTrack = "blood", timerFill = "red",
        tabOn = "optCyan", tabOff = "line", tabText = "dim", empty = "faint", quiet = "hair", quietText = "dim", clock = "faint",
    },
}

Skins.bridgeNew = {
    ink = "ink", panel = "panel", raised = "raised", line = "border", hair = "frame", frame = "frame",
    text = "text", dim = "textDim", faint = "textMuted", heading = "text",
    accent = "accent", gold = "accent", teal = "accent", green = "success", amber = "important", red = "danger", blood = "dangerSoft", black = "scrim",
    optNormal = "raised", optSelect = "accent", optImportant = "important", optRisky = "danger", optDark = "ink", optLight = "text", optEdge = "focus",
    optPick = "accent", optSubBg = "accentSoft", optSubText = "textDim", optOnSelect = "onAccent", optOnImportant = "onImportant", optOnRisky = "onDanger",
    optCream = "text", optRiskyText = "dangerText", optName = "textDim", optTagFill = "panel", optKeyEdge = "accent", optKeyFill = "accentSoft",
    optBadge = "accent", optCyan = "accent", optPlate = "ink", optTeal = "accent", optPanic = "dangerText", optTimerA = "danger", optTimerB = "dangerSoft",
}

Skins.bridged = { "chrome", "missions", "journal", "talk", "startpick", "tools", "raid", "misc", "ending", "creator", "rep" }

function Skins.bridge(surface)
    local old = {}
    for name in pairs(Skins.bridgeNew) do old[name] = name end
    Skins.defs[surface] = { new = Skins.bridgeNew, old = old }
end

for _, surface in ipairs(Skins.bridged) do Skins.bridge(surface) end

Skins.defs.ui = {
    new = {
        text = "text", textDim = "textDim", textMuted = "textMuted", accent = "accent", accentDim = "accentDim", accentSoft = "accentSoft",
        important = "important", danger = "danger", dangerText = "dangerText", success = "success", panel = "panel", ink = "ink", raised = "raised",
        hover = "hover", border = "border", frame = "frame", track = "track", scrim = "scrim", focus = "focus", onAccent = "onAccent",
        textDisabled = "textDisabled", divider = "divider", pressed = "pressed", dangerSoft = "dangerSoft", onDanger = "onDanger",
        onImportant = "onImportant", importantSoft = "importantSoft", progress = "progress",
    },
    old = {
        text = "text", textDim = "dim", textMuted = "faint", accent = "accent", accentDim = "teal", accentSoft = "optKeyFill",
        important = "optImportant", danger = "red", dangerText = "optRiskyText", success = "green", panel = "panel", ink = "ink", raised = "raised",
        hover = "optNormal", border = "line", frame = "hair", track = "black", scrim = "black", focus = "optEdge", onAccent = "optOnSelect",
        textDisabled = "faint", divider = "hair", pressed = "black", dangerSoft = "blood", onDanger = "optOnRisky",
        onImportant = "optOnImportant", importantSoft = "optNormal", progress = "optCyan",
    },
}

function Skins.build(names, source, fallback)
    local out = {}
    for role, name in pairs(names) do out[role] = source[name] or fallback end
    return out
end

function Skins.resolve(surface, unified)
    local entry = Skins.built[surface]
    local def = Skins.defs[surface]
    if def == nil then return ProjectALife.UI2Theme.fallbackSkin() end
    if entry == nil then
        local Theme = ProjectALife.UI2Theme
        local oldSource = def.source == "admin" and Theme.admin or Theme.c
        entry = { new = Skins.build(def.new, Theme.s, Theme.c.text), old = Skins.build(def.old, oldSource, Theme.c.text) }
        Skins.built[surface] = entry
    end
    if unified then return entry.new end
    return entry.old
end

return Skins
