require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local P = {
    row = "anim4_prone",
    var = "ALifeProneT",
    actions = { drop = "down", rise = "up" },
    written = setmetatable({}, { __mode = "k" }),
    metrics = { down = 0, up = 0, cleared = 0, failed = 0 },
}
ProjectALife.ProneAnim = P

function P.rowOn()
    local experiments = ProjectALife.Experiments
    if experiments == nil or type(experiments.enabled) ~= "function" then return false end
    return experiments.enabled(P.row) == true
end

function P.write(shell, value)
    local held = P.written[shell] or ""
    if held == value then return false end
    local setter = shell.SetVariable or shell.setVariable
    if type(setter) ~= "function" then return false end
    local ok = pcall(setter, shell, P.var, value)
    if not ok then
        P.metrics.failed = P.metrics.failed + 1
        return false
    end
    if value == "" then
        P.written[shell] = nil
        P.metrics.cleared = P.metrics.cleared + 1
    else
        P.written[shell] = value
        P.metrics[value] = P.metrics[value] + 1
    end
    return true
end

function P.note(shell, state, pose)
    if shell == nil or type(state) ~= "table" then return false end
    local want = ""
    if pose == "prone" and state.safe == true and P.rowOn() then want = P.actions[state.action or ""] or "" end
    return P.write(shell, want)
end

function P.forget(shell)
    if shell == nil or P.written[shell] == nil then return false end
    return P.write(shell, "")
end

function P.qaLine()
    local m = P.metrics
    return "[ALIFE-QA] ProneAnim: row=" .. tostring(P.rowOn()) .. " down=" .. m.down .. " up=" .. m.up
        .. " cleared=" .. m.cleared .. " failed=" .. m.failed
end

return P
