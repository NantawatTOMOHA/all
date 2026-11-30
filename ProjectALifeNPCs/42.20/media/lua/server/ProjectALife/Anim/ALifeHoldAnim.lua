require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Anim/ALifeAnimManifest"
require "ProjectALife/Anim/ALifeHoldStyle"
require "ProjectALife/Anim/ALifeAnimDrivers"
require "ProjectALife/Anim/ALifeAnimAimGate"

ProjectALife = ProjectALife or {}

local Anim = {
    hold = ProjectALife.HoldStyle,
    settings = ProjectALife.HoldStyleData.settings,
    adapters = {},
    metrics = { steps = 0, assigned = 0, shown = 0, cleared = 0, fidgets = 0, transitions = 0, limited = 0,
        blocked = 0, holsters = 0, applies = 0, applyFailed = 0, dry = 0 },
}
ProjectALife.HoldAnim = Anim

function Anim.on()
    return Anim.hold.on("anim4_hold")
end

function Anim.roll(span)
    if type(Anim.adapters.roll) == "function" then return Anim.adapters.roll(span) end
    if span <= 0 or type(ZombRand) ~= "function" then return 0 end
    return ZombRand(span + 1)
end

function Anim.apply(shell, id)
    local ok, applied = pcall(ProjectALife.Animations.apply, shell, id)
    if ok and applied == true then
        Anim.metrics.applies = Anim.metrics.applies + 1
        return true
    end
    Anim.metrics.applyFailed = Anim.metrics.applyFailed + 1
    return false
end

function Anim.show(shell, st, want, now)
    local vars = ProjectALife.AnimVars
    st.shown = want
    st.shownAt = now
    st.force = nil
    if want == nil then
        vars.clear(shell, { "ALifeHoldStyle" })
        Anim.metrics.cleared = Anim.metrics.cleared + 1
    else
        vars.set(shell, "ALifeHoldStyle", want)
        Anim.metrics.shown = Anim.metrics.shown + 1
    end
end

function Anim.assign(shell, data, st, class, now, dry)
    local key = class .. ":" .. tostring(data.ProjectALifeActiveWeaponType or "")
    if st.key == key then return false end
    local uid = data.ProjectALifeUID
    local static
    if data.ProjectALifeHoldKey == key and type(data.ProjectALifeHoldStyle) == "string" then
        static = Anim.hold.data.styles[data.ProjectALifeHoldStyle] == true and data.ProjectALifeHoldStyle or nil
    else
        local group = Anim.hold.groupOf(uid, now)
        static = Anim.hold.pick(uid, class, group)
        Anim.hold.metrics.picked = Anim.hold.metrics.picked + 1
    end
    st.key, st.static, st.dryShown, st.force = key, static, nil, true
    st.fidgetAt = nil
    if not dry then
        data.ProjectALifeHoldKey = key
        data.ProjectALifeHoldStyle = static
    end
    Anim.metrics.assigned = Anim.metrics.assigned + 1
    return true
end

function Anim.highStep(shell, data, st, now)
    local cqb = tonumber(data.ProjectALifeCqbPoseUntilMs) or 0
    if cqb > 0 and cqb + Anim.settings.releaseMs > (st.highUntil or 0) then
        st.highUntil = cqb + Anim.settings.releaseMs
    end
    if st.highUntil ~= nil and now >= st.highUntil then st.highUntil = nil end
    return st.highUntil ~= nil
end

function Anim.fidgetReady(shell, data, st)
    if st.static ~= "lowready" or st.class ~= "rifle" then return false end
    if Anim.aimBlocks(shell, data) then return false end
    if Anim.hold.moving(shell) then return false end
    if ProjectALife.Animations.current[shell] ~= nil then return false end
    if data.ProjectALifeAimWalk == true then return false end
    local look = ProjectALife.LookAnim
    if look ~= nil and type(look.relaxed) == "function" then return look.relaxed(data) == true end
    local phase = data.ProjectALifeCombatPhase
    return phase == nil or phase == "" or phase == "idle" or phase == "aborted"
end

function Anim.fidget(shell, data, st, now, dry)
    if not dry and Anim.aimBlocks(shell, data) then ProjectALife.AnimAimGate.cancel(shell) end
    if not Anim.fidgetReady(shell, data, st) then
        st.fidgetAt = nil
        return
    end
    local settings = Anim.settings
    if st.fidgetAt == nil then
        st.fidgetAt = now + settings.fidgetMinMs + Anim.roll(settings.fidgetSpanMs)
        return
    end
    if now < st.fidgetAt then return end
    local letters = { "a", "b", "c" }
    local pool = {}
    for index = 1, 3 do
        if letters[index] ~= st.lastFidget then pool[#pool + 1] = letters[index] end
    end
    local letter = pool[Anim.roll(#pool - 1) + 1] or pool[1]
    st.lastFidget = letter
    st.fidgetAt = now + settings.fidgetMinMs + Anim.roll(settings.fidgetSpanMs)
    if dry then
        Anim.hold.note("fidget:" .. letter)
        return
    end
    local id = Anim.hold.data.fidget[letter]
    if not Anim.hold.ok(id, false) then return end
    if Anim.apply(shell, id) then
        Anim.metrics.fidgets = Anim.metrics.fidgets + 1
        ProjectALife.AnimVars.set(shell, "ALifeHoldVar", letter)
    end
end

function Anim.step(shell, data, st0, ctx, now)
    local dry = ctx.dry == true
    if not dry and not Anim.on() then return end
    Anim.metrics.steps = Anim.metrics.steps + 1
    local st = Anim.hold.state(shell)
    local class = Anim.hold.classOf(data)
    st.class = class
    if class == nil then
        if st.shown ~= nil and not dry then Anim.show(shell, st, nil, now) end
        st.key, st.static, st.highUntil, st.dryShown = nil, nil, nil, nil
        return
    end
    Anim.assign(shell, data, st, class, now, dry)
    local high = Anim.highStep(shell, data, st, now)
    local want = high and "highready" or st.static
    if dry then
        if want ~= st.dryShown then
            st.dryShown = want
            Anim.hold.note("style:" .. tostring(want))
        end
        Anim.fidget(shell, data, st, now, true)
        return
    end
    if want ~= st.shown then
        local toggled = st.force == true or want == "highready" or st.shown == "highready" or st.shown == nil
        if toggled or st.shownAt == nil or now - st.shownAt >= Anim.settings.changeGapMs then
            Anim.show(shell, st, want, now)
        end
    end
    Anim.fidget(shell, data, st, now, false)
end

function Anim.busy(shell)
    local lean = ProjectALife.CombatLean
    if lean ~= nil and type(lean.active) == "function" and lean.active(shell) == true then return true end
    local knee = ProjectALife.CombatKnee
    if knee ~= nil and type(knee.active) == "function" and knee.active(shell) == true then return true end
    local cover = ProjectALife.CoverAnim
    local cst = cover ~= nil and cover.states ~= nil and cover.states[shell] or nil
    if cst ~= nil and cst.phase ~= nil then return true end
    local animations = ProjectALife.Animations
    return animations.reactions[animations.current[shell]] == true
end

function Anim.aimWalk(shell, enabled)
    if enabled == true and ProjectALife.AnimAimGate ~= nil then ProjectALife.AnimAimGate.cancel(shell) end
    local hold = Anim.hold
    local live = Anim.on()
    local dry = not live and hold.dryOn()
    if not live and not dry then return false end
    local data = hold.dataOf(shell)
    local class = data ~= nil and hold.classOf(data) or nil
    if class == nil then return false end
    local st = hold.state(shell)
    local style = hold.styleOf(shell, data)
    if style == "highready" then return false end
    local now = hold.nowMs()
    local id = hold.transitionId(shell, class, style, enabled == true)
    if id == nil then return false end
    if now - st.transAt < Anim.settings.transitionGapMs then
        Anim.metrics.limited = Anim.metrics.limited + 1
        return false
    end
    if Anim.busy(shell) then
        Anim.metrics.blocked = Anim.metrics.blocked + 1
        return false
    end
    if dry then
        st.transAt = now
        hold.note("trans:" .. (enabled and "raise" or "lower"))
        return false
    end
    if not hold.ok(id, false) then return false end
    st.transAt = now
    if Anim.apply(shell, id) then
        Anim.metrics.transitions = Anim.metrics.transitions + 1
        return true
    end
    return false
end

function Anim.holster(shell)
    local hold = Anim.hold
    local live = hold.on("anim4_weapon")
    local dry = not live and hold.dryOn()
    if not live and not dry then return false end
    local data = hold.dataOf(shell)
    if data == nil or ProjectALife.Animations.weaponClassOf(data) ~= "handgun" then return false end
    if not hold.moving(shell) then return false end
    local id = string.format(hold.data.holster, "walk" .. hold.parity(shell))
    if dry then
        hold.note("holster")
        return false
    end
    if not hold.ok(id, false) then return false end
    if Anim.apply(shell, id) then
        Anim.metrics.holsters = Anim.metrics.holsters + 1
        return true
    end
    return false
end

function Anim.aimBlocks(shell, data)
    local gate = ProjectALife.AnimAimGate
    return gate ~= nil and gate.blocks(shell, data) == true
end

function Anim.qaLine()
    local m = Anim.metrics
    local h = Anim.hold.metrics
    return "[ALIFE-QA] HoldAnim: steps=" .. m.steps .. " assigned=" .. m.assigned .. " shown=" .. m.shown
        .. " fidgets=" .. m.fidgets .. " trans=" .. m.transitions .. " limited=" .. m.limited
        .. " blocked=" .. m.blocked .. " holsters=" .. m.holsters .. " remapped=" .. h.remapped
        .. " fallback=" .. h.fallback .. " applyFailed=" .. m.applyFailed
end

return Anim
