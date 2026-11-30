require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Anim/ALifeAnimVars"

ProjectALife = ProjectALife or {}

local Style = {
    count = 5,
    cache = setmetatable({}, { __mode = "k" }),
    due = setmetatable({}, { __mode = "k" }),
    override = setmetatable({}, { __mode = "k" }),
    metrics = { stamped = 0, derived = 0 },
}
ProjectALife.AnimStyle = Style

function Style.seedOf(uid)
    if type(uid) ~= "string" then return 0 end
    local seed = 0
    for index = 1, #uid do seed = (seed * 31 + string.byte(uid, index)) % 2147483647 end
    return seed
end

function Style.uidOf(shell)
    local uid = ""
    pcall(function()
        if shell:hasModData() then uid = tostring(shell:getModData().ProjectALifeUID or "") end
    end)
    return uid
end

function Style.stylesOn()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_styles") == true
end

function Style.index(shell, uid)
    local cached = Style.cache[shell]
    if cached ~= nil and (uid == nil or cached.uid == uid) then return cached.index end
    uid = uid or Style.uidOf(shell)
    if uid == "" then return 1 end
    local seed = Style.seedOf(uid)
    local index = seed % Style.count + 1
    Style.cache[shell] = { uid = uid, index = index, seed = seed }
    Style.metrics.derived = Style.metrics.derived + 1
    return index
end

function Style.pick(shell, preset)
    local list = preset ~= nil and preset.variants or nil
    if type(list) ~= "table" or #list == 0 then return preset or {} end
    local forced = Style.override[shell]
    if forced ~= nil then return list[(forced - 1) % #list + 1] end
    if not Style.stylesOn() then return list[1] end
    Style.index(shell)
    local cached = Style.cache[shell]
    return list[(cached ~= nil and cached.seed or 0) % #list + 1]
end

function Style.receiveGait(shell, gait)
    if gait == nil then return false end
    local vars = ProjectALife.AnimVars
    if vars == nil or not vars.on() then return false end
    pcall(function() shell:getModData().ProjectALifeGaitBase = gait end)
    return vars.set(shell, "ALifeGaitBase", gait)
end

function Style.stamp(shell, data)
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    local due = Style.due[shell]
    if due ~= nil and now < due then return false end
    local vars = ProjectALife.AnimVars
    if vars == nil or not vars.on() then
        Style.due[shell] = now + 2000
        return false
    end
    local uid = type(data) == "table" and data.ProjectALifeUID or nil
    local index = Style.stylesOn() and Style.index(shell, type(uid) == "string" and uid or nil) or 1
    Style.due[shell] = now + 2500
    Style.metrics.stamped = Style.metrics.stamped + 1
    local experiments = ProjectALife.Experiments
    vars.set(shell, "ALifeA4Gait", experiments.enabled("anim4_gait"))
    vars.set(shell, "ALifeA4Hold", experiments.enabled("anim4_hold"))
    vars.set(shell, "ALifeA4Tact", experiments.enabled("anim4_tact"))
    vars.set(shell, "ALifeA4Trav", experiments.enabled("anim4_trav"))
    local mask = experiments.enabled("anim4_mask")
    vars.set(shell, "ALifeA4Mask", mask)
    vars.set(shell, "ALifeA4Root", mask)
    return vars.set(shell, "ALifeStyle", tostring(index))
end

return Style
