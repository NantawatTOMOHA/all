require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Kit"

ProjectALife = ProjectALife or {}

local LoadBar = { row = "loadbar_v2", fading = nil, pending = nil, clear = { r = 0, g = 0, b = 0, a = 0 }, minWidth = 380 }
ProjectALife.LoadBar = LoadBar

function LoadBar.active()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled(LoadBar.row) == true
end

function LoadBar.clamp(value, low, high)
    if value ~= value then return low end
    if value < low then return low end
    if value > high then return high end
    return value
end

function LoadBar.fraction(done, total)
    done, total = tonumber(done), tonumber(total)
    if done == nil or total == nil or total ~= total or done ~= done or total <= 0 or done <= 0 then return 0 end
    if done >= total then return 1 end
    return done / total
end

function LoadBar.percent(fraction)
    fraction = LoadBar.clamp(tonumber(fraction) or 0, 0, 1)
    return math.floor(fraction * 100)
end

function LoadBar.countText(done, total)
    total = math.floor(tonumber(total) or 0)
    if total <= 0 then return "" end
    done = math.floor(LoadBar.clamp(tonumber(done) or 0, 0, total))
    return ProjectALife.Text.ui("{n} of {m}", { n = done, m = total })
end

function LoadBar.percentText(fraction)
    return LoadBar.percent(fraction) .. "%"
end

function LoadBar.stepText(phase)
    if phase == "convert" then return ProjectALife.Text.ui("Building profiles") end
    return ProjectALife.Text.ui("Reading profiles")
end

function LoadBar.ease(shown, target, dtMs)
    if shown == nil then return target end
    local keep = 0.82 ^ (LoadBar.clamp(tonumber(dtMs) or 16, 0, 100) / 16)
    local value = target + (shown - target) * keep
    if math.abs(value - target) < 0.0005 then return target end
    return value
end

function LoadBar.smooth(t)
    t = LoadBar.clamp(t, 0, 1)
    return t * t * (3 - 2 * t)
end

function LoadBar.fadeAlpha(store, now, inMs, outMs)
    if store.fadeStart ~= nil then
        return 1 - LoadBar.smooth((now - store.fadeStart) / outMs)
    end
    if store.bornMs == nil then store.bornMs = now end
    return LoadBar.smooth((now - store.bornMs) / inMs)
end

function LoadBar.layout(fhTitle, fhSmall, titleW, pctW, stepW, countW)
    local pad = math.max(12, math.floor(fhTitle * 0.8 + 0.5))
    local gap = math.max(10, math.floor(fhSmall * 1.2 + 0.5))
    local rowGap = math.max(6, math.floor(fhSmall * 0.55 + 0.5))
    local barH = math.max(8, math.floor(fhSmall * 0.8 + 0.5))
    if barH % 2 == 1 then barH = barH + 1 end
    local margin = math.max(8, math.floor(fhSmall * 0.8 + 0.5))
    local cardW = math.max(LoadBar.minWidth, math.floor(fhTitle * 20), pad * 2 + titleW + gap + pctW, pad * 2 + stepW + gap + countW + fhSmall)
    local titleY = pad
    local barY = titleY + fhTitle + rowGap + 2
    local infoY = barY + barH + rowGap + 2
    local cardH = infoY + fhSmall + pad
    return {
        margin = margin, cardW = cardW, cardH = cardH, pad = pad, radius = math.max(5, math.floor(pad / 2)),
        titleY = titleY, barX = pad, barY = barY, barW = cardW - pad * 2, barH = barH, infoY = infoY,
        width = cardW + margin * 2, height = cardH + margin * 2, tab = math.max(24, fhTitle * 2),
    }
end

function LoadBar.size(total)
    local Kit = ProjectALife.UI2Kit
    local Text = ProjectALife.Text
    local fhTitle, fhSmall = Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Small)
    local digits = math.max(4, #tostring(math.floor(tonumber(total) or 0)) + 1)
    local wide = tonumber(string.rep("8", digits))
    local title = Text.ui("Loading profiles")
    local step = math.max(Kit.measure(UIFont.Small, Text.ui("Reading profiles")), Kit.measure(UIFont.Small, Text.ui("Building profiles")))
    local count = Kit.measure(UIFont.Small, Text.ui("{n} of {m}", { n = wide, m = wide }))
    local layout = LoadBar.layout(fhTitle, fhSmall, Kit.measure(UIFont.Medium, title), Kit.measure(UIFont.Medium, "100%"), step, count)
    layout.title = title
    LoadBar.pending = layout
    return layout.width, layout.height
end

function LoadBar.flush()
    local old = LoadBar.fading
    LoadBar.fading = nil
    if old ~= nil and type(old.removeFromUIManager) == "function" then pcall(old.removeFromUIManager, old) end
end

function LoadBar.attach(panel)
    LoadBar.flush()
    local layout = LoadBar.pending
    if layout == nil then return false end
    LoadBar.pending = nil
    panel.barV2 = true
    panel.barStore = { layout = layout }
    panel.backgroundColor = LoadBar.clear
    panel.borderColor = LoadBar.clear
    return true
end

function LoadBar.fadeOut(panel)
    local store = panel.barStore
    if store == nil then return false end
    local Kit = ProjectALife.UI2Kit
    store.fadeStart = Kit.now()
    if (store.total or 0) > 0 then store.done = store.total end
    store.complete = true
    LoadBar.fading = panel
    return true
end

function LoadBar.reap()
    local panel = LoadBar.fading
    if panel == nil then return false end
    local store = panel.barStore
    local Kit = ProjectALife.UI2Kit
    local span = Kit.T.motion.slideMs + 60
    if store == nil or Kit.now() - (store.fadeStart or 0) >= span then LoadBar.flush() end
    return true
end

function LoadBar.pill(el, x, y, w, h, r, c, a)
    local Kit = ProjectALife.UI2Kit
    if w <= 0 or h <= 0 or a <= 0 then return end
    r = math.min(r, math.floor(h / 2), math.floor(w / 2))
    if r <= 1 then
        Kit.rect(el, x, y, w, h, c, a)
        return
    end
    local ins = Kit.insets(r)
    for row = 1, r do
        local i = ins[row]
        Kit.rect(el, x + i, y + row - 1, w - i * 2, 1, c, a)
        Kit.rect(el, x + i, y + h - row, w - i * 2, 1, c, a)
    end
    Kit.rect(el, x, y + r, w, h - r * 2, c, a)
end

function LoadBar.refresh(store, done, total, phase)
    if store.textDone ~= done or store.textTotal ~= total then
        store.textDone, store.textTotal = done, total
        local fraction = LoadBar.fraction(done, total)
        store.countLabel = LoadBar.countText(done, total)
        store.pctLabel = total > 0 and LoadBar.percentText(fraction) or ""
        store.target = fraction
        store.determinate = total > 0
    end
    if store.textPhase ~= phase then
        store.textPhase = phase
        store.stepLabel = LoadBar.stepText(phase)
    end
end

function LoadBar.drawCard(panel, K, g, layout)
    local x, y, w, h, r = layout.margin, layout.margin, layout.cardW, layout.cardH, layout.radius
    for step = 3, 1, -1 do
        local grow = step * 2
        LoadBar.pill(panel, x - grow, y - grow + 2, w + grow * 2, h + grow * 2, r + grow, K.scrim, 0.10 * g)
    end
    LoadBar.pill(panel, x, y, w, h, r, K.border, g)
    LoadBar.pill(panel, x + 1, y + 1, w - 2, h - 2, r - 1, K.panel, 0.97 * g)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(panel, x + r, y + 1, w - r * 2, 1, K.frame, 0.28 * g)
    Kit.rect(panel, x + layout.pad, y + 1, layout.tab, 2, K.accent, 0.95 * g)
end

function LoadBar.drawTrack(panel, K, g, layout, store, now)
    local Kit = ProjectALife.UI2Kit
    local x, y = layout.margin + layout.barX, layout.margin + layout.barY
    local w, h = layout.barW, layout.barH
    local r = math.floor(h / 2)
    LoadBar.pill(panel, x, y, w, h, r, K.border, 0.9 * g)
    LoadBar.pill(panel, x + 1, y + 1, w - 2, h - 2, r - 1, K.ink, 0.98 * g)
    local fx, fy, fh, maxW = x + 2, y + 2, h - 4, w - 4
    local fr = math.floor(fh / 2)
    local calm = ProjectALife.UI2Prefs ~= nil and ProjectALife.UI2Prefs.calm()
    if store.determinate then
        local shown = store.shown or 0
        local fw = 0
        if shown > 0.002 then fw = math.max(fh, math.floor(maxW * shown + 0.5)) end
        for quarter = 1, 3 do
            local tx = fx + math.floor(maxW * quarter / 4)
            if tx >= fx + fw then
                Kit.rect(panel, tx, y + 3, 1, h - 6, K.frame, 0.30 * g)
            else
                Kit.rect(panel, tx, y + 3, 1, h - 6, K.onAccent, 0.22 * g)
            end
        end
        if fw > 0 then
            LoadBar.pill(panel, fx, fy, fw, fh, fr, K.accentDim, g)
            LoadBar.pill(panel, fx, fy, fw, math.max(2, fh - 2), fr, K.accent, 0.96 * g)
            Kit.rect(panel, fx + fr, fy, fw - fr * 2, 1, K.focus, 0.40 * g)
            Kit.rect(panel, fx + fr, fy + fh - 1, fw - fr * 2, 1, K.accentDim, 0.55 * g)
            if not calm and fw > fh * 3 then
                local band = fh * 3
                local span = Kit.T.motion.pulseMs
                local bandX = fx + math.floor((now % span) / span * (fw + band)) - band
                local x0, x1 = math.max(bandX, fx + fr), math.min(bandX + band, fx + fw - fr)
                if x1 > x0 then
                    Kit.rect(panel, x0, fy + 1, x1 - x0, fh - 2, K.focus, 0.16 * g)
                    local core = math.floor((x1 - x0) / 3)
                    Kit.rect(panel, x0 + core, fy + 1, core, fh - 2, K.focus, 0.14 * g)
                end
            end
            local glow = Kit.pulse(Kit.T.motion.pulseMs)
            Kit.rect(panel, fx + fw - 3, y, 6, h, K.accent, 0.10 * glow * g)
            Kit.rect(panel, fx + fw - 2, fy + 1, 2, fh - 2, K.focus, 0.85 * g)
        end
    else
        local seg = math.floor(maxW * 0.28)
        local span = 1100
        local sx = fx + math.floor((now % span) / span * (maxW + seg)) - seg
        local x0, x1 = math.max(sx, fx), math.min(sx + seg, fx + maxW)
        if x1 > x0 then
            Kit.rect(panel, x0, fy, x1 - x0, fh, K.accent, 0.85 * g)
            Kit.rect(panel, x0, fy, x1 - x0, 1, K.focus, 0.4 * g)
        end
    end
end

function LoadBar.draw(panel, done, total, phase)
    local store = panel.barStore
    if store == nil then return false end
    local Kit = ProjectALife.UI2Kit
    local K = Kit.T.skin("ui")
    local dt, now = Kit.tick(store)
    local g = LoadBar.fadeAlpha(store, now, Kit.T.motion.glowMs, Kit.T.motion.slideMs)
    if store.complete ~= true then
        store.done, store.total, store.phase = done, total, phase
    end
    LoadBar.refresh(store, store.done or 0, store.total or 0, store.phase)
    local target = store.complete == true and 1 or store.target
    store.shown = LoadBar.ease(store.shown, target, dt)
    if g <= 0 then return true end
    local layout = store.layout
    LoadBar.drawCard(panel, K, g, layout)
    local left, right = layout.margin + layout.pad, layout.margin + layout.cardW - layout.pad
    local titleY = layout.margin + layout.titleY
    Kit.text(panel, layout.title, left, titleY, K.text, g, UIFont.Medium)
    if store.pctLabel ~= "" then Kit.textRight(panel, store.pctLabel, right, titleY, K.accent, g, UIFont.Medium) end
    LoadBar.drawTrack(panel, K, g, layout, store, now)
    local infoY = layout.margin + layout.infoY
    local fhSmall = Kit.fontH(UIFont.Small)
    local dot = math.max(2, math.floor(fhSmall / 5))
    local pulse = Kit.pulse(Kit.T.motion.pulseMs)
    Kit.diamond(panel, left + dot, infoY + math.floor(fhSmall / 2), dot, K.accent, (0.45 + 0.5 * pulse) * g)
    Kit.text(panel, store.stepLabel, left + dot * 2 + 8, infoY, K.textDim, g, UIFont.Small)
    if store.countLabel ~= "" then Kit.textRight(panel, store.countLabel, right, infoY, K.textDim, g, UIFont.Small) end
    return true
end

return LoadBar
