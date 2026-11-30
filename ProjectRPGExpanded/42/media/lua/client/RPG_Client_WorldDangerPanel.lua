-- Project RPG 1.00.68: in-skill-tree World Danger overview.
-- Uses the same shared stage/stat calculations as the gameplay systems;
-- no separate or client-only progression state is created.
require "ISUI/ISPanel"
local Danger = require "RPG_Shared_WorldDanger"

local WorldDangerPanel = ISPanel:derive("RPG_WorldDangerPanel")

local function tr(key, fallback)
    local value = getText and getText("UI_RPG_WD_" .. key) or nil
    if type(value) ~= "string" or value == "UI_RPG_WD_" .. key then
        return fallback
    end
    return value
end

local function fmtNumber(n)
    n = tonumber(n) or 0
    if math.abs(n - math.floor(n + 0.5)) < 0.01 then
        return tostring(math.floor(n + 0.5))
    end
    return string.format("%.1f", n)
end

local function getDisplayState()
    local enabled = Danger.enabled()
    local stage = Danger.stage()
    local worldHours = math.max(0, Danger.worldHours())
    local perStage = math.max(1, Danger.daysPerStage())
    local stats = stage > 0 and Danger.stats(stage) or nil
    local progress = 0
    local remainingDays = 0
    local remainingHours = 0
    if enabled then
        if stage >= 5 then
            progress = 1
        else
            local period = perStage * 24
            local elapsed = math.max(0, worldHours - (stage - 1) * period)
            progress = math.max(0, math.min(1, elapsed / period))
            local hoursLeft = math.max(0, math.ceil(stage * period - worldHours))
            remainingDays = math.floor(hoursLeft / 24)
            remainingHours = hoursLeft % 24
        end
    end
    return {
        enabled = enabled,
        stage = stage,
        worldDays = math.floor(worldHours / 24),
        perStage = perStage,
        stats = stats,
        progress = progress,
        daysLeft = remainingDays,
        hoursLeft = remainingHours,
    }
end

function WorldDangerPanel:new(x, y, width)
    local o = ISPanel:new(x, y, width or 388, 286)
    setmetatable(o, self)
    self.__index = self
    o:initialise()
    o.background = false
    o.border = false
    -- Players can move this overlay if it covers a skill-tree node.
    o.moveWithMouse = true
    return o
end

function WorldDangerPanel:render()
    -- Fill the entire window every frame to prevent text trails while values change.
    local w, h = self.width, self.height
    self:drawRect(0, 0, w, h, 0.97, 0.065, 0.075, 0.095)
    self:drawRectBorder(0, 0, w, h, 0.95, 0.45, 0.45, 0.48)
    local d = getDisplayState()
    local stage = d.stage
    local colors = {
        {0.32, 0.71, 0.48},
        {0.75, 0.75, 0.34},
        {0.89, 0.60, 0.27},
        {0.91, 0.38, 0.27},
        {0.88, 0.20, 0.30},
    }
    local c = colors[math.max(1, stage)]
    local left, right = 17, w - 17
    local labelColor = {0.65, 0.70, 0.76}

    self:drawRect(1, 1, w - 2, 40, 1, 0.12, 0.14, 0.18)
    self:drawRect(1, 40, w - 2, 2, 1, c[1], c[2], c[3])
    self:drawText(tr("Title", "WORLD DANGER"), left, 12, 0.96, 0.96, 0.96, 1, UIFont.Medium)
    local stageLabel = d.enabled and string.format("%02d / 05", stage) or "OFF"
    local labelWidth = getTextManager():MeasureStringX(UIFont.Medium, stageLabel)
    self:drawText(stageLabel, right - labelWidth, 13, c[1], c[2], c[3], 1, UIFont.Medium)

    if not d.enabled then
        self:drawText(tr("Disabled", "Disabled in sandbox settings"), left, 65, 1, 0.75, 0.5, 1, UIFont.Small)
        self:drawText(tr("DisabledHint", "Enable World Danger to show live stats."), left, 97, 0.80, 0.85, 0.88, 1, UIFont.Small)
        self:drawText(tr("Age", "World age") .. ": " .. tostring(d.worldDays) .. " " .. tr("Days", "days"), left, 255, 0.65, 0.70, 0.76, 1, UIFont.Small)
        return
    end

    local stageName = tr("Stage" .. tostring(stage), "Stage " .. tostring(stage))
    self:drawText(stageName, left, 53, c[1], c[2], c[3], 1, UIFont.Medium)
    local countdown
    if stage >= 5 then
        countdown = tr("Maximum", "Maximum danger level reached")
    else
        countdown = tr("Next", "Next level in") .. ": " .. tostring(d.daysLeft) .. tr("DaysShort", "d ") .. " " .. tostring(d.hoursLeft) .. tr("HoursShort", "h")
    end
    self:drawText(countdown, left, 83, 0.91, 0.93, 0.95, 1, UIFont.Small)
    local barX, barY, barW, barH = left, 108, w - 34, 10
    self:drawRect(barX, barY, barW, barH, 1, 0.18, 0.20, 0.23)
    self:drawRect(barX, barY, barW * d.progress, barH, 1, c[1], c[2], c[3])
    self:drawRectBorder(barX, barY, barW, barH, 0.75, 0.45, 0.49, 0.53)

    self:drawText(tr("Movement", "ZOMBIE MOVEMENT"), left, 128, labelColor[1], labelColor[2], labelColor[3], 1, UIFont.Small)
    local gap = 7
    local tileWidth = (w - 34 - gap * 2) / 3
    local keys = {"Slow", "Fast", "Sprint"}
    local values = {d.stats.slow, d.stats.fast, d.stats.sprint}
    for i=1,3 do
        local x = left + (i - 1) * (tileWidth + gap)
        self:drawRect(x, 152, tileWidth, 50, 1, 0.12, 0.14, 0.17)
        self:drawRectBorder(x, 152, tileWidth, 50, 0.7, 0.29, 0.32, 0.36)
        self:drawText(tr(keys[i], keys[i]), x + 9, 157, labelColor[1], labelColor[2], labelColor[3], 1, UIFont.Small)
        self:drawText(fmtNumber(values[i]) .. "%", x + 9, 174, 0.97, 0.97, 0.96, 1, UIFont.Medium)
    end

    local statGap = 8
    local statW = (w - 34 - statGap) / 2
    for i=1,2 do
        local x = left + (i - 1) * (statW + statGap)
        self:drawRect(x, 211, statW, 47, 1, 0.12, 0.14, 0.17)
        self:drawRectBorder(x, 211, statW, 47, 0.7, 0.29, 0.32, 0.36)
        self:drawText(i==1 and tr("Health", "Zombie health") or tr("Raid", "Raid size"), x + 9, 216, labelColor[1], labelColor[2], labelColor[3], 1, UIFont.Small)
        local statValue = i==1 and (fmtNumber(d.stats.health * 100) .. "%") or ("x" .. fmtNumber(d.stats.raid))
        self:drawText(statValue, x + 9, 233, 0.97, 0.97, 0.96, 1, UIFont.Medium)
    end
    local ageInfo = tr("Age", "World age") .. ": " .. tostring(d.worldDays) .. tr("DaysShort", "d") .. "  |  " .. tostring(d.perStage) .. tr("DaysShort", "d") .. " / " .. tr("StageUnit", "stage")
    self:drawText(ageInfo, left, 263, labelColor[1], labelColor[2], labelColor[3], 1, UIFont.Small)
end

-- Consume mouse wheel input over the overlay rather than zooming the tree.
function WorldDangerPanel:onMouseWheel(del)
    return true
end

return WorldDangerPanel
