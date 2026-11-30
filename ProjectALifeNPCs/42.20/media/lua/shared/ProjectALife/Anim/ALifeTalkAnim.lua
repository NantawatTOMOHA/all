require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Anim/ALifeAnimManifest"
require "ProjectALife/Talk/ALifeTalkGestureRows"

ProjectALife = ProjectALife or {}

local Talk = {
    beats = {
        { id = "a4t_hands_a", src = "a4_talk_gesture_upper", suffix = "HandsA", moods = { neutral = 2, emphatic = 1, angry = 1 } },
        { id = "a4t_hands_b", src = "a4_talk_gesture_upper", suffix = "HandsB", moods = { neutral = 2, question = 2, friendly = 1 } },
        { id = "a4t_hands_c", src = "a4_talk_gesture_upper", suffix = "HandsC", moods = { emphatic = 2, angry = 1 } },
        { id = "a4t_hands_d", src = "a4_talk_gesture_upper", suffix = "HandsD", moods = { emphatic = 2, nervous = 1 } },
        { id = "a4t_point_left", src = "a4_talk_point_full", suffix = "LeftFb", moods = { question = 1, emphatic = 1 } },
        { id = "a4t_point_right", src = "a4_talk_point_full", suffix = "RightFb", moods = { question = 1, emphatic = 1 } },
        { id = "a4t_point_far", src = "a4_talk_point_full", suffix = "FarFb", moods = { emphatic = 2, angry = 1 } },
        { id = "a4t_nod", src = "a4_talk_head_head", suffix = "Nod", moods = { friendly = 3, neutral = 2, question = 1 } },
        { id = "a4t_shake", src = "a4_talk_head_head", suffix = "Shake", moods = { angry = 2, nervous = 1, neutral = 1 } },
        { id = "a4t_wave2", src = "a4_talk_arm", suffix = "Wave2", moods = { friendly = 2 } },
        { id = "a4t_beckon2", src = "a4_talk_arm", suffix = "Beckon2", moods = { friendly = 1, emphatic = 1 } },
        { id = "a4_talk_stop_sign_rifle_full", src = "a4_talk_stop_sign_rifle_full", class = "rifle", armed = true,
            moods = { emphatic = 3, angry = 3 } },
        { id = "a4_talk_calm_enter_upper", src = "a4_talk_calm_enter_upper", calm = true, moods = { nervous = 2, emphatic = 1 } },
    },
    calm = { enter = "a4_talk_calm_enter_upper", hold = "a4t_calm_hold", exit = "a4_talk_calm_exit_upper",
        holdSrc = "a4_talk_calm_hold_upper" },
    signals = {
        kinds = { "advance", "cease", "clear", "enemy", "halt", "hold", "regroup" },
        names = { advance = "Advance", cease = "CeaseFire", clear = "Clear", enemy = "Enemy", halt = "Halt", hold = "Hold",
            regroup = "Regroup" },
        classes = { rifle = "Rifle", handgun = "Handgun" },
        pointEnemy = {
            rifle = { arm = "a4_point_enemy_rifle_arm", full = "a4_point_enemy_rifle_full" },
            handgun = { arm = "a4_point_enemy_handgun_arm", full = "a4_point_enemy_handgun_full" },
        },
    },
    poses = {
        crossed = { enter = "a4_talk_crossed_enter", idle = "a4_talk_crossed_idle", exit = "a4_talk_crossed_exit", class = "none",
            only = { crim = true, civ = true, survivor = true, neutral = true, mil = true }, base = 3, moods = { angry = 2 } },
        behind = { enter = "a4_talk_hands_behind_enter", idle = "a4_talk_hands_behind_idle", exit = "a4_talk_hands_behind_exit",
            class = "none", only = { law = true, mil = true }, base = 4, moods = { neutral = 2 } },
        thinking = { enter = "a4_talk_thinking_enter_full", idle = "a4_talk_thinking_tap_full",
            exit = "a4_talk_thinking_release_full", class = "none", base = 1, moods = { question = 4, neutral = 2, friendly = 1 } },
        listen_unarmed = { idle = "a4_talk_listening_unarmed_upper", class = "none", base = 1,
            moods = { friendly = 2, question = 2, neutral = 2 } },
        listen_rifle = { idle = "a4_talk_listening_rifle_head", class = "rifle", base = 1, moods = {} },
        listen_handgun = { idle = "a4_talk_listening_handgun_head", class = "handgun", base = 1, moods = {} },
        nervous = { var = "nervous", rows = { "a4_idle_talknervous_ypealifetalkner_5ccc" }, class = "none", base = 0,
            moods = { nervous = 6 }, bonusGroups = { civ = 3 } },
        holster = { var = "holster", rows = { "a4_idle_talkholster_ypealifetalkhan_7dbc" }, class = "holstered", only = { law = true }, base = 14, moods = {} },
    },
    order = { "crossed", "behind", "thinking", "listen_unarmed", "listen_rifle", "listen_handgun", "nervous", "holster" },
    settings = { poseChance = 70 },
    meta = {},
    byBeat = {},
    missing = {},
    cache = nil,
    installed = false,
    metrics = { presets = 0, missing = 0, refused = 0, pools = 0, rebuilt = 0 },
}
ProjectALife.TalkAnim = Talk

function Talk.on(row)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(row) == true
end

function Talk.row(id)
    local manifest = ProjectALife.AnimManifest
    return manifest ~= nil and manifest.row(id) or nil
end

function Talk.delivered(id)
    local row = Talk.row(id)
    return row ~= nil and row.twin ~= true
end

function Talk.variantNamed(row, suffix)
    if row == nil then return nil end
    for index = 1, #row.variants do
        local name = row.variants[index]
        if #name >= #suffix and string.sub(name, -#suffix) == suffix then return name end
    end
    return nil
end

function Talk.exactNamed(row, name)
    if row == nil then return nil end
    for index = 1, #row.variants do
        if row.variants[index] == name then return name end
    end
    return nil
end

function Talk.fail(id)
    Talk.metrics.missing = Talk.metrics.missing + 1
    Talk.missing[#Talk.missing + 1] = id
    return false
end

function Talk.register(preset, src)
    local ok = ProjectALife.Animations.registerPreset(preset)
    if not ok then
        Talk.metrics.refused = Talk.metrics.refused + 1
        return false
    end
    Talk.metrics.presets = Talk.metrics.presets + 1
    Talk.meta[preset.id] = src
    return true
end

function Talk.signalId(kind, class, mode)
    return "a4t_s_" .. kind .. "_" .. class .. "_" .. mode
end

function Talk.install()
    if Talk.installed == true then return false end
    Talk.installed = true
    local manifest = ProjectALife.AnimManifest
    local gate = manifest.gate
    for index = 1, #Talk.beats do
        local def = Talk.beats[index]
        Talk.byBeat[def.id] = def
        if string.sub(def.id, 1, 4) == "a4t_" then
            local row = Talk.row(def.src)
            local name = row ~= nil and row.twin ~= true and Talk.variantNamed(row, def.suffix) or nil
            if name == nil then
                Talk.fail(def.id)
            else
                Talk.register({ id = def.id, bumpType = name, hidden = true, gate = gate, timeoutMs = row.timeoutMs }, def.src)
            end
        elseif not Talk.delivered(def.src) then
            Talk.fail(def.id)
        end
    end
    local holdRow = Talk.row(Talk.calm.holdSrc)
    if holdRow ~= nil and holdRow.twin ~= true then
        local variants = {}
        for index = 1, #holdRow.variants do variants[index] = { bumpType = holdRow.variants[index] } end
        Talk.register({ id = Talk.calm.hold, bumpType = holdRow.variants[1], hidden = true, gate = gate, styled = true,
            timeoutMs = holdRow.timeoutMs, variants = variants }, Talk.calm.holdSrc)
        local animations = ProjectALife.Animations
        if Talk.delivered(Talk.calm.enter) and Talk.delivered(Talk.calm.exit) then
            animations.chains[Talk.calm.enter] = Talk.calm.hold
            animations.chains[Talk.calm.hold] = Talk.calm.exit
            animations.chains[Talk.calm.exit] = false
        end
    else
        Talk.fail(Talk.calm.hold)
    end
    local signals = Talk.signals
    for cls, classWord in pairs(signals.classes) do
        local arm = Talk.row("a4_signal_" .. cls .. "_arm")
        local full = Talk.row("a4_signal_" .. cls .. "_full")
        for index = 1, #signals.kinds do
            local kind = signals.kinds[index]
            local base = "ALifeSignal" .. classWord .. signals.names[kind]
            local combat = true
            local a = arm ~= nil and arm.twin ~= true and Talk.exactNamed(arm, base) or nil
            local f = full ~= nil and full.twin ~= true and Talk.exactNamed(full, base .. "Fb") or nil
            if a ~= nil then
                Talk.register({ id = Talk.signalId(kind, cls, "a"), bumpType = a, hidden = true, combat = combat, gate = gate,
                    timeoutMs = arm.timeoutMs }, "a4_signal_" .. cls .. "_arm")
            else
                Talk.fail(Talk.signalId(kind, cls, "a"))
            end
            if f ~= nil then
                Talk.register({ id = Talk.signalId(kind, cls, "f"), bumpType = f, hidden = true, combat = combat, gate = gate,
                    timeoutMs = full.timeoutMs }, "a4_signal_" .. cls .. "_full")
            else
                Talk.fail(Talk.signalId(kind, cls, "f"))
            end
        end
    end
    return true
end

function Talk.maskOk(src)
    local row = Talk.row(src)
    if row == nil or row.twin == true then return false end
    if row.mask == true or row.root == true then
        return Talk.on("anim4_mask") and Talk.on("anim4_core")
    end
    return true
end

function Talk.rowFor(id)
    if string.sub(id, 1, 6) == "a4t_s_" or string.sub(id, 1, 14) == "a4_point_enemy" then return "anim4_signal" end
    return "anim4_gesture"
end

function Talk.usable(id)
    local src = Talk.meta[id]
    if src == nil then
        local def = Talk.byBeat[id]
        src = def ~= nil and def.src or id
    end
    local row = Talk.row(src)
    if row == nil or row.twin == true then return false end
    if not Talk.on(Talk.rowFor(id)) then return false end
    return Talk.maskOk(src)
end

function Talk.delivers(id, dry)
    local src = Talk.meta[id] or id
    local row = Talk.row(src)
    if row == nil or row.twin == true then return false end
    if dry == true then return true end
    return Talk.usable(id)
end

function Talk.signature()
    return (Talk.on("anim4_gesture") and "1" or "0") .. (Talk.on("anim4_mask") and "1" or "0")
        .. (Talk.on("anim4_core") and "1" or "0")
end

function Talk.rebuild(signature)
    local rows = ProjectALife.TalkGestureRows
    local pools = {}
    for index = 1, #rows.moods do
        local mood = rows.moods[index]
        local merged = {}
        local base = rows.pools[mood]
        for entry = 1, #(base or {}) do merged[entry] = base[entry] end
        for beat = 1, #Talk.beats do
            local def = Talk.beats[beat]
            local weight = def.moods[mood]
            if weight ~= nil and Talk.usable(def.id) then
                merged[#merged + 1] = { id = def.id, weight = weight, armed = def.armed == true }
            end
        end
        pools[mood] = merged
    end
    Talk.cache = { signature = signature, pools = pools }
    Talk.metrics.rebuilt = Talk.metrics.rebuilt + 1
end

function Talk.pool(mood)
    if not Talk.on("anim4_gesture") then return nil end
    local signature = Talk.signature()
    if Talk.cache == nil or Talk.cache.signature ~= signature then Talk.rebuild(signature) end
    Talk.metrics.pools = Talk.metrics.pools + 1
    return Talk.cache.pools[mood]
end

function Talk.classOf(data)
    if type(data) ~= "table" then return "none" end
    if data.ProjectALifeWeaponHeld == true then
        local class = ProjectALife.Animations.weaponClassOf(data)
        if class == "rifle" or class == "handgun" then return class end
        return "melee"
    end
    if ProjectALife.Animations.weaponClassOf(data) == "handgun" then return "holstered" end
    return "none"
end

function Talk.dataOf(shell)
    local data
    pcall(function() data = shell:getModData() end)
    return type(data) == "table" and data or nil
end

function Talk.beatFits(shell, id)
    local def = Talk.byBeat[id]
    if def == nil then return true end
    local data = Talk.dataOf(shell)
    local class = Talk.classOf(data)
    if def.calm == true then
        local pose = ProjectALife.TalkPose
        if pose ~= nil and pose.holds(shell) then return false end
        return class == "none" or class == "holstered"
    end
    if def.class ~= nil then return class == def.class end
    return class == "none" or class == "holstered"
end

function Talk.started(shell, id)
    if id ~= Talk.calm.enter then return false end
    if ProjectALife.AnimManifest == nil or ProjectALife.Animations.presetOf(Talk.calm.hold) == nil then return false end
    ProjectALife.Animations.fallback[shell] = Talk.calm.hold
    return true
end

function Talk.qaLine()
    local m = Talk.metrics
    return "[ALIFE-QA] TalkAnim: presets=" .. m.presets .. " missing=" .. m.missing .. " refused=" .. m.refused
        .. " pools=" .. m.pools .. " rebuilt=" .. m.rebuilt
end

Talk.install()

return Talk
