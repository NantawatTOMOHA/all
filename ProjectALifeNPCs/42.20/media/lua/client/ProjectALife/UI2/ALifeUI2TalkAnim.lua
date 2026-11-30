ProjectALife = ProjectALife or {}

local Anim = {
    tokens = { openMs = 320, rowMs = 280, rowStaggerMs = 40, anticipateMs = 80, wipeMs = 480, glowMs = 200, slideMs = 160, collapseMs = 140 },
    speeds = { slow = 1.5, normal = 1, fast = 0.55 },
}
ProjectALife.UI2TalkAnim = Anim

function Anim.speed()
    local prefs = ProjectALife.UI2Prefs
    local name = "normal"
    if prefs ~= nil and type(prefs.get) == "function" then name = prefs.get("talkAnim") or "normal" end
    return Anim.speeds[name] or 1
end

function Anim.ms(name)
    return (Anim.tokens[name] or 0) * Anim.speed()
end

function Anim.easeOut(p)
    if p <= 0 then return 0 end
    if p >= 1 then return 1 end
    local q = 1 - p
    return 1 - q * q * q
end

function Anim.select(st, hot, now, snap)
    local antic, wipe, glowMs, collapse = Anim.ms("anticipateMs"), Anim.ms("wipeMs"), Anim.ms("glowMs"), Anim.ms("collapseMs")
    if hot then
        if st.at == nil then st.at, st.doneAt, st.fade = now, nil, nil end
        local elapsed = now - st.at
        if elapsed < antic then
            st.last = 0
            return 0, elapsed / math.max(1, antic), 0
        end
        local p = (elapsed - antic) / math.max(1, wipe)
        local glow = 0
        if p >= 1 then
            st.doneAt = st.doneAt or (st.at + antic + wipe)
            glow = math.max(0, 1 - (now - st.doneAt) / math.max(1, glowMs))
        end
        local fill = Anim.easeOut(p)
        st.last = fill
        return fill, 0, glow
    end
    if st.at ~= nil then st.at, st.fade = nil, now end
    if snap == true then
        st.last, st.fade = 0, nil
        return 0, 0, 0
    end
    if st.fade == nil or st.last == nil or st.last <= 0 then return 0, 0, 0 end
    local left = 1 - (now - st.fade) / math.max(1, collapse)
    if left <= 0 then
        st.last, st.fade = 0, nil
        return 0, 0, 0
    end
    return st.last * left, 0, 0
end

function Anim.slide(ghost, now)
    local p = (now - ghost.at) / math.max(1, Anim.ms("slideMs"))
    if p >= 1 then return nil end
    return Anim.easeOut(math.max(0, p)), math.max(0, p)
end

return Anim
