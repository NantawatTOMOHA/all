require "ProjectALife/Talk/ALifeTalk3"
require "ProjectALife/Talk/ALifeSpeechBubbles"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Subtitles"

ProjectALife = ProjectALife or {}

local L = { roles = {}, roleCount = 0, metrics = { plates = 0 } }
ProjectALife.UI2Talk3Lines = L

local T3 = ProjectALife.Talk3
local Bubbles = ProjectALife.SpeechBubbles
local Kit = ProjectALife.UI2Kit

if type(Bubbles) ~= "table" or type(Bubbles.build) ~= "function" then return L end

function L.roleFor(uid, player)
    local key = tostring(uid or "")
    if key == "" then return nil end
    local now = Kit.now()
    local hit = L.roles[key]
    if hit ~= nil and now - hit.at < T3.numbers.roleCacheMs then return hit.text end
    local menu = ProjectALife.TalkMenu
    local record = Bubbles.recordOf(key)
    local text = nil
    if record ~= nil and menu ~= nil and type(menu.describe) == "function" then
        local speech = ProjectALife.Speech
        local playerKey = speech ~= nil and type(speech.playerKey) == "function" and speech.playerKey(player) or nil
        local ok, _, _, faction, role = pcall(menu.describe, record, playerKey, 1)
        if ok then text = T3.roleText(role, faction) end
    end
    if hit == nil then
        if L.roleCount >= T3.numbers.roleCacheMax then L.roles, L.roleCount = {}, 0 end
        hit = {}
        L.roles[key] = hit
        L.roleCount = L.roleCount + 1
    end
    hit.at, hit.text = now, text
    return text
end

L.previousBuild = Bubbles.build

function Bubbles.build(shell, text, color, kind, uid, player, now)
    local e = L.previousBuild(shell, text, color, kind, uid, player, now)
    if e == nil then return e end
    if T3.on("talk3_lines") then T3.scaleHold(e, e.speechSize == 1) end
    if T3.on("talk3_plate") and e.ambient ~= true and e.shout == nil and e.pageCount == 1 and Bubbles.manager ~= nil then
        local role = L.roleFor(uid, player)
        if role ~= nil then
            local width = Bubbles.manager:MeasureStringX(e.nameFont, role)
            local need = e.inner + e.nameW + e.gap * 2 + width + e.padX
            local same = e.w == e.wHead
            if need > e.wHead then e.wHead = need end
            if same then e.w = e.wHead end
            e.roleText = role
            L.metrics.plates = L.metrics.plates + 1
        end
    end
    return e
end

L.previousAttach = Bubbles.attach

function Bubbles.attach(layer, e, now)
    if T3.on("talk3_lines") then T3.supersede(layer.entries, layer.count, e, now) end
    return L.previousAttach(layer, e, now)
end

L.previousPaintBox = Bubbles.paintBox

function Bubbles.paintBox(layer, e)
    L.previousPaintBox(layer, e)
    if e.roleText == nil and e.tone == nil then return end
    local alpha = e.alpha
    if alpha <= 0.01 or e.viewpointHud == true or e.shout ~= nil or not T3.on("talk3_plate") then return end
    local c = ProjectALife.UI2Theme.skin("talk")
    local tint = c[T3.tintKey(e.tone) or "optCream"] or c.optCream
    local left, top = e.x + e.inner, e.y + e.padY
    layer:drawRect(left, top + e.nameH, e.nameW, 1, alpha * 0.7 * (layer.shade or 1), tint.r, tint.g, tint.b)
    if e.roleText ~= nil and e.rightText == nil then
        Bubbles.shadowRight(layer, e.roleText, e.x + e.w - e.padX, top, tint.r, tint.g, tint.b, alpha * 0.8, e.nameFont)
    end
end

return L
