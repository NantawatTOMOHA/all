require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2TalkAnim"
require "ProjectALife/UI2/ALifeUI2TalkLook"
require "ProjectALife/UI2/ALifeUI2TalkPool"

ProjectALife = ProjectALife or {}

local Fx = {
    carryMs = 600,
    minWipeMs = 140,
    lagMs = 33,
    metrics = { frames = 0, totalMs = 0, maxMs = 0, lag = 0, windows = 0,
        refreshes = 0, refreshMs = 0, refreshMax = 0, batched = 0, chooses = 0, chooseMs = 0, chooseMax = 0 },
}
ProjectALife.UI2TalkFx = Fx

function Fx.on()
    local x = ProjectALife.Experiments
    return x ~= nil and x.enabled("talkfx_smooth") == true
end

function Fx.select(st, hot, now, snap, carry)
    local Anim = ProjectALife.UI2TalkAnim
    local tokens, k = Anim.tokens, Anim.speed()
    local cur = st.cur or 0
    if hot then
        if st.at == nil then
            local from = cur
            if carry ~= nil and carry > from then from = carry end
            if from > 1 then from = 1 end
            st.at, st.from, st.doneAt, st.fade = now, from, nil, nil
        end
        local from = st.from
        local elapsed = now - st.at
        if elapsed < 0 then elapsed = 0 end
        local antic = 0
        if from <= 0 then antic = tokens.anticipateMs * k end
        if elapsed < antic then
            st.cur = from
            return from, elapsed / math.max(1, antic), 0
        end
        local dur = tokens.wipeMs * k * (1 - from)
        if dur < Fx.minWipeMs * k then dur = Fx.minWipeMs * k end
        local p = (elapsed - antic) / dur
        local glow = 0
        if p >= 1 then
            p = 1
            if st.doneAt == nil then st.doneAt = st.at + antic + dur end
            glow = 1 - (now - st.doneAt) / math.max(1, tokens.glowMs * k)
            if glow < 0 then glow = 0 end
        end
        local fill = from + (1 - from) * Anim.easeOut(p)
        if fill < cur then fill = cur end
        st.cur = fill
        return fill, 0, glow
    end
    if st.at ~= nil then st.at, st.fade, st.fadeFrom = nil, now, cur end
    if snap == true or st.fade == nil or cur <= 0 then
        st.cur, st.fade = 0, nil
        return 0, 0, 0
    end
    local left = 1 - (now - st.fade) / math.max(1, tokens.collapseMs * k)
    if left <= 0 then
        st.cur, st.fade = 0, nil
        return 0, 0, 0
    end
    local value = (st.fadeFrom or cur) * left
    st.cur = value
    return value, 0, 0
end

function Fx.handover(store, hotId, calm, now)
    if hotId == store.hotId then return end
    local last = store.lastHot
    store.carry = nil
    if hotId ~= nil and last ~= nil and last.sel ~= nil and last.t ~= nil and calm ~= true then
        local Anim = ProjectALife.UI2TalkAnim
        local age = now - last.t
        local left = 1 - age / math.max(1, Anim.tokens.collapseMs * Anim.speed())
        if age < 0 or store.hotId ~= nil then left = 1 end
        local frac = last.sel * left
        if frac > 0.02 and age <= Fx.carryMs then
            local g = store.ghost
            if g == nil then
                g = {}
                store.ghost = g
            end
            g.y, g.h, g.w, g.fill, g.at, g.frac = last.y, last.h, math.floor(last.w * left), last.fill, now, frac
            store.snapId = store.hotId
            store.carry = frac
        end
    end
    store.hotId = hotId
end

function Fx.ghost(win, m, y, alpha, now, geo)
    local store = win.ui
    local g = store.ghost
    local target = geo.rows[win.cursor or 1]
    if g == nil or target == nil then return end
    local Anim = ProjectALife.UI2TalkAnim
    local p = (now - g.at) / math.max(1, Anim.tokens.slideMs * Anim.speed())
    if p >= 1 then
        store.ghost, store.snapId = nil, nil
        return
    end
    if p < 0 then p = 0 end
    local eased = Anim.easeOut(p)
    local button = win.buttons[win.cursor or 1]
    local st = button ~= nil and button.rowKeys ~= nil and store[button.rowKeys.w] or nil
    local endW = g.w
    if st ~= nil and st.cur ~= nil then endW = math.floor(target.fillW * st.cur) end
    local gh = math.floor(g.h + (target.h - g.h) * eased + 0.5)
    local gw = math.floor(g.w + (endW - g.w) * eased + 0.5)
    local gy = math.floor(g.y + (y + target.y - g.y) * eased + 0.5)
    if gw > 0 then ProjectALife.UI2TalkLook.cutBR(win, geo.leadX, gy, gw, gh, m.cut, g.fill, alpha * (1 - p)) end
end

function Fx.stamp()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Fx.record(ms)
    local s = Fx.metrics
    s.frames = s.frames + 1
    s.totalMs = s.totalMs + ms
    if ms > s.maxMs then s.maxMs = ms end
    if ms > Fx.lagMs then s.lag = s.lag + 1 end
end

function Fx.cost(kind, ms)
    local s = Fx.metrics
    if kind == "batched" then
        s.batched = s.batched + 1
    elseif kind == "refresh" then
        s.refreshes = s.refreshes + 1
        s.refreshMs = s.refreshMs + ms
        if ms > s.refreshMax then s.refreshMax = ms end
    elseif kind == "choose" then
        s.chooses = s.chooses + 1
        s.chooseMs = s.chooseMs + ms
        if ms > s.chooseMax then s.chooseMax = ms end
    end
end

function Fx.line()
    local s = Fx.metrics
    local avg = s.frames > 0 and s.totalMs / s.frames or 0
    return "[ALIFE-TALKFX] windows=" .. s.windows .. " frames=" .. s.frames .. " avgMs=" .. string.format("%.2f", avg)
        .. " maxMs=" .. s.maxMs .. " over" .. Fx.lagMs .. "=" .. s.lag
        .. " refreshes=" .. s.refreshes .. " refreshMs=" .. s.refreshMs .. " refreshMax=" .. s.refreshMax
        .. " batched=" .. s.batched .. " chooses=" .. s.chooses .. " chooseMs=" .. s.chooseMs .. " chooseMax=" .. s.chooseMax
end

function Fx.reset()
    local s = Fx.metrics
    s.frames, s.totalMs, s.maxMs, s.lag, s.windows = 0, 0, 0, 0, 0
    s.refreshes, s.refreshMs, s.refreshMax, s.batched = 0, 0, 0, 0
    s.chooses, s.chooseMs, s.chooseMax = 0, 0, 0
end

local Talk2 = ProjectALife.UI2Talk
if Talk2 ~= nil and type(Talk2.draw) == "function" and Fx.wrapped ~= true then
    Fx.wrapped = true
    local previous = Talk2.draw
    function Talk2.draw(win)
        if win.fxSeen == nil then
            win.fxSeen = true
            Fx.metrics.windows = Fx.metrics.windows + 1
        end
        local t0 = Fx.stamp()
        previous(win)
        Fx.record(Fx.stamp() - t0)
    end
end

return Fx
