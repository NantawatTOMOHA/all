require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2Missions"
require "ProjectALife/UI2/ALifeUI2TextBox"
require "ProjectALife/UI2/ALifeUI2TaskArrow"

ProjectALife = ProjectALife or {}

local S = { cache = nil, cacheCount = -1 }
ProjectALife.JournalSettings = S

S.groups = {
    { id = "style", label = "Interface", keys = { "uiStyle", "uiColours" } },
    { id = "talk", label = "Talk", keys = { "talkWindow", "talkSide", "talkWidth", "talkAnim", "talkBar", "promptReach", "closeOnHit", "confirm" } },
    { id = "text", label = "Text and motion", keys = { "textMode", "motion" } },
    { id = "subs", label = "Subtitles", keys = { "background", "talkSubs", "barkSubs" } },
    { id = "tasks", label = "Tasks and popups", keys = { "tracker", "trackerMode", "taskArrow", "notify", "notifyMax", "trackerPlace" } },
    { id = "intro", label = "Intro", keys = { "intro" } },
    { id = "layout", label = "Screen layout", keys = { "moveUi", "resetUi" } },
}

function S.shown(row)
    if type(row.visible) == "function" then return row.visible() == true end
    return true
end

function S.grouped()
    local Prefs = ProjectALife.UI2Prefs
    local switch = ProjectALife.UiSwitch
    local styleOn = switch ~= nil and type(switch.classicRowOn) == "function" and switch.classicRowOn()
    if Prefs.talkWindowRow() then styleOn = false end
    local sig = styleOn and 1 or 0
    for index, row in ipairs(Prefs.rows) do
        if type(row.visible) == "function" and row.visible() == true then sig = sig + index * 2 end
    end
    if S.cache ~= nil and S.cacheCount == #Prefs.rows and S.cacheStyle == sig then return S.cache end
    local out, placed = {}, {}
    placed.uiStyle = true
    for _, group in ipairs(S.groups) do
        local entry = { id = group.id, label = group.label, rows = {} }
        for _, key in ipairs(group.keys) do
            local row = Prefs.row(key)
            if row ~= nil and (key ~= "uiStyle" or styleOn) and S.shown(row) then
                entry.rows[#entry.rows + 1] = row
                placed[key] = true
            end
        end
        if #entry.rows > 0 then out[#out + 1] = entry end
    end
    local more = { id = "more", label = "More", rows = {} }
    for _, row in ipairs(Prefs.rows) do
        if not placed[row.key] and S.shown(row) then more.rows[#more.rows + 1] = row end
    end
    if #more.rows > 0 then out[#out + 1] = more end
    S.cache, S.cacheCount, S.cacheStyle = out, #Prefs.rows, sig
    return out
end

function S.isOpen(win, id)
    if win.groupOpen == nil then win.groupOpen = { style = true, talk = true } end
    return win.groupOpen[id] == true
end

function S.items(win, out)
    for index = #out, 1, -1 do out[index] = nil end
    for _, group in ipairs(S.grouped()) do
        local open = S.isOpen(win, group.id)
        out[#out + 1] = { kind = "group", group = group, open = open }
        if open then
            for _, row in ipairs(group.rows) do out[#out + 1] = { kind = "row", row = row } end
        end
    end
    return out
end

function S.sample(win, x, y, w, a)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local K = T.skin("journal")
    local Prefs = ProjectALife.UI2Prefs
    local u, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    local pad = Ch.px(14)
    local boxH = med * 2 + pad * 2
    Kit.rect(win, x, y, w, boxH, K.ink, 0.7 * a)
    Kit.frame(win, x, y, w, boxH, K.line, 0.7 * a)
    local name = "Marla"
    local nameW = Kit.measure(UIFont.Small, name)
    local line = Kit.fit(UIFont.Medium, ProjectALife.Text.ui("Over here, keep your head down"), w - pad * 2 - nameW - 12)
    local now = Kit.now()
    local shown = line
    if Kit.animated() and Prefs.calm() ~= true then shown = Kit.cut(line, math.floor((now % 4600) * 38 / 1000) + 1) end
    local total = nameW + 12 + Kit.measure(UIFont.Medium, line)
    local sx = x + math.max(pad, math.floor((w - total) / 2))
    local sy = y + math.floor((boxH - med) / 2)
    local alpha = Prefs.backgroundAlpha(0.5)
    local box = ProjectALife.TextBox
    if alpha > 0 then
        if box ~= nil and box.on() then box.box(win, sx - 4, sy - 6, math.min(total + 8, w - pad), med + 10, K.gold.r, K.gold.g, K.gold.b, alpha, a)
        else Kit.rect(win, sx - 8, sy - 4, total + 16, med + 8, K.black, alpha * a) end
    end
    Kit.shadow(win, name, sx, sy + 2, K.gold, a, UIFont.Small)
    Kit.shadow(win, shown, sx + nameW + 12, sy, K.text, a, UIFont.Medium)
    return boxH
end

function S.sampleArrow(win, x, y, w, a)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local K = T.skin("journal")
    local Prefs, tracker = ProjectALife.UI2Prefs, ProjectALife.UI2Tracker
    local u = Kit.fontH(UIFont.Small)
    local size = Ch.px(36)
    local plate = size + Ch.px(10)
    local on = Prefs.get("taskArrow") ~= "off"
    local alpha = on and a or a * 0.3
    local cx, cy = x + Ch.px(14) + math.floor(plate / 2), y + math.floor(plate / 2)
    Kit.cutFill(win, cx - math.floor(plate / 2), cy - math.floor(plate / 2), plate, plate, Ch.px(6), K.optPlate, 0.78 * alpha)
    Kit.cutFrame(win, cx - math.floor(plate / 2), cy - math.floor(plate / 2), plate, plate, Ch.px(6), K.optSelect, 0.6 * alpha)
    local angle = 0.6
    if Prefs.calm() ~= true then angle = 0.6 + 0.35 * math.sin(Kit.now() / 1400) end
    if tracker ~= nil then tracker.arrow(win, cx, cy, size, angle, K.optImportant, alpha, Kit.now()) end
    local label = on and "650 m" or ProjectALife.Text.ui("Off")
    Kit.shadow(win, label, cx + math.floor(plate / 2) + Ch.px(12), cy - math.floor(u / 2), K.optCream, alpha, UIFont.Small)
    return plate
end

function S.preview(win, x, y, w, h, a)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local K = T.skin("journal")
    local M = ProjectALife.UI2Missions
    local u = Kit.fontH(UIFont.Small)
    Kit.rect(win, x, y, w, h, K.black, 0.22 * a)
    Kit.rect(win, x, y, 2, h, K.optKeyEdge, 0.7 * a)
    local pad = Ch.px(14)
    local ix, iw = x + pad + 2, w - pad * 2 - 2
    local cy = y + pad
    cy = cy + Ch.section(win, ix, cy, iw, ProjectALife.Text.ui("Preview"), a, UIFont.Small, K.optKeyEdge) + Ch.px(6)
    cy = cy + S.sample(win, ix, cy, iw, a) + Ch.px(14)
    cy = cy + S.sampleArrow(win, ix, cy, iw, a) + Ch.px(16)
    local tip = win.lastTip
    if tip ~= nil then
        for _, line in ipairs(Kit.wrap(UIFont.Small, M.text(tip), iw)) do
            if cy + u > y + h - pad then break end
            Kit.text(win, line, ix, cy, K.dim, a)
            cy = cy + u + 2
        end
    end
end

function S.draw(win, x, y, w, h, a)
    local Kit, T, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Theme, ProjectALife.UI2Chrome
    local K = T.skin("journal")
    local M, Prefs = ProjectALife.UI2Missions, ProjectALife.UI2Prefs
    local u, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    local rowH, gap = med + Ch.px(18), Ch.px(4)
    local previewW = w >= Ch.px(620) and math.floor(w * 0.34) or 0
    local listW = w - (previewW > 0 and (previewW + Ch.px(16)) or 0)
    local mx, my = win:getMouseX(), win:getMouseY()
    win.hit.settings, win.hit.groups = {}, {}
    local jl = win.sl
    if jl == nil then jl = { items = {} }; win.sl = jl end
    local items = S.items(win, jl.items)
    local fits = math.max(1, math.floor((h + gap) / (rowH + gap)))
    win.settingsFits = fits
    win.settingsFirst = math.max(1, math.min(win.settingsFirst or 1, math.max(1, #items - fits + 1)))
    local ry = y
    local rw = listW - Ch.px(14)
    for index = win.settingsFirst, math.min(#items, win.settingsFirst + fits - 1) do
        local item = items[index]
        local hover = mx >= x and mx <= x + rw and my >= ry and my <= ry + rowH
        if item.kind == "group" then
            local group = item.group
            local label = M.text(group.label)
            local sign = item.open and "-" or "+"
            local c = hover and K.optLight or K.optSelect
            Kit.rect(win, x, ry, rw, rowH, K.optSelect, hover and 0.1 * a or 0.04 * a)
            Kit.rect(win, x, ry, 3, rowH, K.optSelect, a)
            Ch.boldText(win, string.upper(label), x + Ch.px(16), ry + math.floor((rowH - u) / 2), c, a, UIFont.Small)
            local count = tostring(#group.rows)
            Ch.boldText(win, count, x + rw - Ch.px(40), ry + math.floor((rowH - u) / 2), K.dim, a, UIFont.Small)
            Ch.boldText(win, sign, x + rw - Ch.px(16), ry + math.floor((rowH - u) / 2), c, a, UIFont.Small)
            win.hit.groups[#win.hit.groups + 1] = { x = x, y = ry, w = rw, h = rowH, id = group.id }
        else
            local row = item.row
            local title = Ch.row(win, x + Ch.px(10), ry, rw - Ch.px(10), rowH, hover and 2 or 0, a, "normal")
            if hover then win.lastTip = row.tip end
            local value = M.text(row.names[Prefs.get(row.key)] or tostring(Prefs.get(row.key)))
            local pillH = rowH - Ch.px(12)
            local vw = Ch.capsWidth(UIFont.Small, value, 0) + Ch.px(26)
            local px0 = x + rw - vw - Ch.px(10)
            local py0 = ry + math.floor((rowH - pillH) / 2)
            if hover then
                Kit.rect(win, px0, py0, vw, pillH, K.black, 0.3 * a)
                Kit.frame(win, px0, py0, vw, pillH, K.optOnSelect, 0.7 * a)
                Ch.boldText(win, string.upper(value), px0 + math.floor((vw - Ch.capsWidth(UIFont.Small, value, 0)) / 2), py0 + math.floor((pillH - u) / 2), K.optLight, a, UIFont.Small)
            else
                Ch.button(win, px0, py0, vw, pillH, value, "ghost", false, a, UIFont.Small)
            end
            local label = Kit.fit(UIFont.Medium, M.text(row.label), px0 - x - Ch.px(44))
            local lx, ly = x + Ch.px(26), ry + math.floor((rowH - med) / 2)
            if hover then Kit.text(win, label, lx, ly, title, a, UIFont.Medium) else Ch.softText(win, label, lx, ly, title, a, UIFont.Medium) end
            win.hit.settings[#win.hit.settings + 1] = { x = x, y = ry, w = rw, h = rowH, key = row.key }
        end
        ry = ry + rowH + gap
    end
    Ch.scroll(win, x + listW - 3, y, math.max(1, ry - y - gap), #items, win.settingsFirst, fits, a)
    if previewW > 0 then S.preview(win, x + listW + Ch.px(16), y, previewW, h, a) end
end

function S.click(win, x, y)
    local J = ProjectALife.JournalUi
    local hit = win.hit or {}
    for _, row in ipairs(hit.groups or {}) do
        if J.inside(row, x, y) then
            if win.groupOpen == nil then win.groupOpen = { style = true, talk = true } end
            win.groupOpen[row.id] = not (win.groupOpen[row.id] == true)
            return true
        end
    end
    for _, row in ipairs(hit.settings or {}) do
        if J.inside(row, x, y) then ProjectALife.UI2Prefs.cycle(row.key); return true end
    end
    return false
end

function S.wheel(win, step)
    win.settingsFirst = math.max(1, (win.settingsFirst or 1) + step)
    return true
end

return S
