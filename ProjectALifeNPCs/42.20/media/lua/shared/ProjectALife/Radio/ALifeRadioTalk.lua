require "ProjectALife/Talk/ALifeTalkRowHook"

ProjectALife = ProjectALife or {}

local Hook = ProjectALife.TalkRowHook
local RT = {
    handlers = {},
    row = { id = "T2_RADIO_MET", text = "Heard anything on the radio lately?", impact = "They pass on word about people you met on the band",
        risk = "Small talk, nothing more", priority = 32, cooldownHours = 24, standing = 1 },
}
ProjectALife.RadioTalk = RT

function RT.gate(ctx)
    local facts = Hook.facts(ctx, "radio")
    if facts == nil or facts.rumor == nil then return false, "no_rumor" end
    return true
end

function RT.handle(...)
    local handler = RT.handlers.met
    if type(handler) ~= "function" then return nil end
    return handler(...)
end

function RT.register()
    local row = RT.row
    return Hook.register({ id = row.id, text = row.text, impact = row.impact, risk = row.risk, tab = "Personal", priority = row.priority,
        experiment = "followa_radio_met", group = row.id, cooldownHours = row.cooldownHours,
        stances = { friendly = true, neutral = true, careful = true }, gate = RT.gate,
        handler = function(...) return RT.handle(...) end })
end

if Hook ~= nil then RT.register() end

return RT
