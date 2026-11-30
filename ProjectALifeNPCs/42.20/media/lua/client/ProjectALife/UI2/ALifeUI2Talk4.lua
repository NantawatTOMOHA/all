require "ProjectALife/Talk/ALifeTalk3"
require "ProjectALife/Talk/ALifeTalk4Ask"
require "ProjectALife/UI2/ALifeUI2Talk3"
require "ProjectALife/UI2/ALifeUI2Talk3Lines"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2TalkPool"
require "ProjectALife/UI2/ALifeUI2TalkHook"
require "ProjectALife/UI2/ALifeUI2TalkFx"
require "ProjectALife/Talk/ALifeSpeechBubbles"

ProjectALife = ProjectALife or {}

local C = { metrics = { replaced = 0, chips = 0 } }
ProjectALife.UI2Talk4 = C

local T3 = ProjectALife.Talk3
local A = ProjectALife.Talk4Ask
local Pool = ProjectALife.UI2TalkPool
local Bubbles = ProjectALife.SpeechBubbles

function C.isImpact(row)
    if row.locked == true then return false end
    if row.gift == true or row.order ~= nil or row.ui2 ~= nil then return true end
    local style = ProjectALife.TalkStyle
    return style ~= nil and type(style.isImpact) == "function" and style.isImpact(row, nil) == true
end

function C.victim(list, asked)
    local pick = nil
    for index = #list, 1, -1 do
        local row = list[index]
        if row.locked ~= true and row.info ~= true and not C.isImpact(row) then
            if asked[row.id] == true then return index end
            if pick == nil then pick = index end
        end
    end
    return pick
end

function C.swapLocked(win, list, tab)
    if not T3.on("talk3_locked") or not A.on("talk4_locked") then return list end
    local state = win.ftState
    local ids = type(state) == "table" and type(state.hook) == "table" and state.hook.locked or nil
    if type(ids) ~= "table" then return list end
    local visible = ProjectALife.FactionTalkData.limits.visible
    if #list < visible then return list end
    local Hook = ProjectALife.TalkRowHook
    local present, locked = {}, 0
    for _, row in ipairs(list) do
        present[row.id] = true
        if row.locked == true then locked = locked + 1 end
    end
    if locked >= T3.numbers.lockedMax or locked >= A.numbers.replaceMax then return list end
    local asked = Pool.askedSet(win)
    for _, id in ipairs(ids) do
        local def = Hook.rows[id]
        if def ~= nil and def.tab == tab and not present["LOCK_" .. id] and not present[id] then
            local at = C.victim(list, asked)
            if at == nil then return list end
            list[at] = Pool.lockedRow(id, def)
            C.metrics.replaced = C.metrics.replaced + 1
            A.metrics.replaced = A.metrics.replaced + 1
            return list
        end
    end
    return list
end

if Pool ~= nil and Pool.on ~= nil then
    C.previousTalk, C.previousOrders = Pool.talk, Pool.orders

    function Pool.talk(win, previous)
        return C.swapLocked(win, C.previousTalk(win, previous), "Personal")
    end

    function Pool.orders(win, previous)
        return C.swapLocked(win, C.previousOrders(win, previous), "Orders")
    end
end

function C.chipWidth(e, text)
    local manager = Bubbles.manager
    if manager == nil or type(manager.MeasureStringX) ~= "function" then return nil end
    return manager:MeasureStringX(e.nameFont, text)
end

function C.nameWidth(e)
    if e.viewpointHud ~= true then return e.nameW end
    local name = e.hudName
    if type(name) ~= "string" then return e.nameW end
    if e.t4Name ~= name then
        e.t4Name = name
        e.t4NameW = C.chipWidth(e, name) or e.nameW
    end
    return e.t4NameW
end

if type(Bubbles) == "table" and type(Bubbles.build) == "function" then
    C.previousBuild = Bubbles.build

    function Bubbles.build(shell, text, color, kind, uid, player, now)
        local e = C.previousBuild(shell, text, color, kind, uid, player, now)
        if e == nil or e.roleText == nil or e.wPin == nil or not A.on("talk4_plate") or Bubbles.manager == nil then return e end
        local role = C.chipWidth(e, e.roleText)
        local right = C.chipWidth(e, Bubbles.tilesText(99))
        if role ~= nil and right ~= nil then
            local need = e.inner + e.nameW + e.gap * 2 + role + right + e.padX
            if need > e.wPin then e.wPin = need end
        end
        return e
    end

    C.previousReflow = Bubbles.reflowHud

    function Bubbles.reflowHud(e, num, viewportWidth)
        local ok = C.previousReflow(e, num, viewportWidth)
        if ok ~= true or e.roleText == nil or not A.on("talk4_plate") then return ok end
        if e.t4Vw == viewportWidth and e.wHead >= (e.t4Need or 0) then return ok end
        local role = C.chipWidth(e, e.roleText)
        if role == nil then return ok end
        local tag = e.tags ~= nil and C.chipWidth(e, e.tags[e.pageCount]) or 0
        local need = e.inner + C.nameWidth(e) + e.gap * 2 + role + (tag > 0 and tag + e.gap or 0) + e.padX
        if need > viewportWidth - e.pad * 2 then need = viewportWidth - e.pad * 2 end
        if need > e.wHead then e.wHead = need end
        e.t4Vw, e.t4Need = viewportWidth, need
        return ok
    end

    C.previousPaintBox = Bubbles.paintBox

    function Bubbles.paintBox(layer, e)
        C.previousPaintBox(layer, e)
        if e.roleText == nil or e.alpha <= 0.01 or e.shout ~= nil or not T3.on("talk3_plate") or not A.on("talk4_plate") then return end
        local hud = e.viewpointHud == true
        local c = ProjectALife.UI2Theme.skin("talk")
        local tint = c[T3.tintKey(e.tone) or "optCream"] or c.optCream
        local alpha = e.alpha
        local left, top = e.x + e.inner, e.y + e.padY
        local width = C.nameWidth(e)
        if hud then
            layer:drawRect(left, top + e.nameH, width, 1, alpha * 0.7 * (layer.shade or 1), tint.r, tint.g, tint.b)
        end
        if e.rightText == nil then
            if hud then
                Bubbles.shadowRight(layer, e.roleText, e.x + e.w - e.padX, top, tint.r, tint.g, tint.b, alpha * 0.8, e.nameFont)
                C.metrics.chips = C.metrics.chips + 1
            end
        else
            Bubbles.shadowText(layer, e.roleText, left + width + e.gap, top, tint.r, tint.g, tint.b, alpha * 0.8, e.nameFont)
            C.metrics.chips = C.metrics.chips + 1
        end
    end
end

return C
