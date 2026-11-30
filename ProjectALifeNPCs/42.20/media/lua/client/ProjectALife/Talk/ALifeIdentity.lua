require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Identity = { row = "ui_hidefaction" }
ProjectALife.Identity = Identity

function Identity.hide()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled(Identity.row) == true
end

function Identity.isCompanion(record)
    local memory = type(record) == "table" and record.memory or nil
    return type(memory) == "table" and type(memory.companion) == "table"
end

function Identity.stateTag(record)
    if Identity.isCompanion(record) then return string.upper(ProjectALife.Text.ui("Companion")) end
    return nil
end

function Identity.filter(record, label, name, factionName, role, known, plain)
    if not Identity.hide() then return label, name, factionName, role, known, plain end
    local shown = plain
    if type(shown) ~= "string" or shown == "" then shown = ProjectALife.Text.ui("Stranger") end
    if Identity.isCompanion(record) then shown = shown .. "  (" .. ProjectALife.Text.ui("Companion") .. ")" end
    return shown, name, "", nil, known, plain
end

function Identity.factionText(text)
    if Identity.hide() then return "" end
    return text
end

return Identity
