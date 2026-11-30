ProjectALife = ProjectALife or {}

local Palette = {
    roles = {
        ink = "#0A0B0D",
        panel = "#141517",
        raised = "#1E1F23",
        hover = "#272A30",
        pressed = "#101114",
        border = "#3A3D44",
        divider = "#2A2C32",
        frame = "#767B83",
        text = "#F0F1F2",
        textDim = "#B0B5BB",
        textMuted = "#868A91",
        textDisabled = "#5E6168",
        textInverse = "#07121A",
        accent = "#5BE0EE",
        accentDim = "#1F5C65",
        accentSoft = "#0E2B31",
        onAccent = "#05141C",
        focus = "#A5EBF0",
        important = "#FFD955",
        importantSoft = "#3A3010",
        onImportant = "#2B1700",
        danger = "#FF5A52",
        dangerSoft = "#3A1412",
        dangerText = "#FF9990",
        onDanger = "#2A0505",
        success = "#4DE68C",
        successSoft = "#0F3320",
        track = "#1A1C20",
        progress = "#5BE0EE",
        scrim = "#000000",
        shadow = "#000000",
    },
    variants = {
        amber = {
            accent = "#FAC738",
            accentDim = "#665014",
            accentSoft = "#2E2408",
            onAccent = "#2B1700",
            focus = "#FFE08A",
            progress = "#FAC738",
        },
    },
}
ProjectALife.UI2Palette = Palette

return Palette
