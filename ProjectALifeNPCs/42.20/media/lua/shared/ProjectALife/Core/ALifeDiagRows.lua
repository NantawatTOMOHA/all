require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

if ProjectALife.DiagRows ~= nil then return ProjectALife.DiagRows end

local Rows = {
    names = {
        "combat4_recorder", "combat9_trace", "stance2_trace", "radio3_diag",
        "blackbox2_combat", "blackbox2_journal", "blackbox2_traceslots", "blackbox2_tags",
        "helifix3_diag",
    },
    metrics = { flips = 0 },
}
ProjectALife.DiagRows = Rows

function Rows.row(name)
    local features = ProjectALife.Experiments.features
    local row = features[name]
    if type(row) == "table" then return row end
    return nil
end

function Rows.total()
    local total = 0
    for index = 1, #Rows.names do
        if Rows.row(Rows.names[index]) ~= nil then total = total + 1 end
    end
    return total
end

function Rows.count()
    local on = 0
    for index = 1, #Rows.names do
        local row = Rows.row(Rows.names[index])
        if row ~= nil and row.enabled == true then on = on + 1 end
    end
    return on
end

function Rows.line()
    local on, off = {}, {}
    for index = 1, #Rows.names do
        local name = Rows.names[index]
        local row = Rows.row(name)
        if row ~= nil then
            if row.enabled == true then on[#on + 1] = name else off[#off + 1] = name end
        end
    end
    return "[ALIFE-QA] diagnostic rows on=" .. #on .. " of " .. (#on + #off) .. " (" .. table.concat(on, ",") .. ")"
end

function Rows.apply(mode)
    local want
    if mode == "on" then want = true
    elseif mode == "off" then want = false
    else want = Rows.count() == 0 end
    for index = 1, #Rows.names do
        local row = Rows.row(Rows.names[index])
        if row ~= nil then row.enabled = want end
    end
    Rows.metrics.flips = Rows.metrics.flips + 1
    print(Rows.line())
    return { ok = true, mode = want and "on" or "off", on = Rows.count(), total = Rows.total() }
end

return Rows
