require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeDiag2"
require "ProjectALife/Interface/ALifeMenuPrefs"
require "ProjectALife/UI2/ALifeUI2Hud"

ProjectALife = ProjectALife or {}

local PerfHud = { x = 12, y = 120, pad = 6, shown = false, paints = 0 }
ProjectALife.UI2PerfHud = PerfHud

function PerfHud.visible()
    local lab = ProjectALife.Experiments
    if lab == nil or lab.enabled("diag2_hud") ~= true then return false end
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or prefs.values.perfHud ~= true then return false end
    if type(prefs.devOk) == "function" and not prefs.devOk() then return false end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if type(prefs.adminAccess) == "function" and prefs.adminAccess(player) == true then return true end
    return type(prefs.diagnostics) == "function" and prefs.diagnostics() == true
end

function PerfHud.tone(verdict)
    if verdict == "OK" then return 0.55, 0.9, 0.55 end
    if verdict == "warming up" then return 0.8, 0.8, 0.8 end
    return 1, 0.55, 0.45
end

function PerfHud.paint(layer, width, height)
    if not PerfHud.visible() then
        PerfHud.shown = false
        return
    end
    PerfHud.shown = true
    local diag = ProjectALife.Diag2
    if diag == nil then return end
    local lines = diag.hudLines()
    if #lines == 0 then return end
    local manager = getTextManager()
    local font = UIFont.Small
    local rowH = manager:getFontHeight(font) + 1
    local widest = 0
    for index = 1, #lines do
        local w = manager:MeasureStringX(font, lines[index])
        if w > widest then widest = w end
    end
    local pad = PerfHud.pad
    layer:drawRect(PerfHud.x, PerfHud.y, widest + pad * 2, rowH * #lines + pad * 2, 0.62, 0, 0, 0)
    local r, g, b = PerfHud.tone(diag.verdict())
    for index = 1, #lines do
        if index == 1 then
            layer:drawText(lines[index], PerfHud.x + pad, PerfHud.y + pad, r, g, b, 1, font)
        else
            layer:drawText(lines[index], PerfHud.x + pad, PerfHud.y + pad + (index - 1) * rowH, 0.9, 0.9, 0.9, 1, font)
        end
    end
    PerfHud.paints = PerfHud.paints + 1
end

ProjectALife.UI2Hud.register("perfHud", 90, PerfHud.paint)

return PerfHud
