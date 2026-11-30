require "ProjectALife/Talk/ALifeTalkRowHookServer"
require "ProjectALife/Radio/ALifeRadioTalk"
require "ProjectALife/Radio/ALifeRadioPlus"

ProjectALife = ProjectALife or {}

local Hook = ProjectALife.TalkRowHook
local HS = ProjectALife.TalkRowHookServer
local FS = ProjectALife.FactionTalkServer
local RT = ProjectALife.RadioTalk
local RS = { metrics = { facts = 0, said = 0 } }
ProjectALife.RadioTalkServer = RS
if Hook == nil or HS == nil or FS == nil or RT == nil then return RS end

function RS.rumor()
    local director, plus = ProjectALife.RadioDirector, ProjectALife.RadioPlus
    if director == nil or plus == nil then return nil end
    local ok, state = pcall(director.load)
    if not ok or type(state) ~= "table" then return nil end
    local rng = director.api().random
    return plus.rumorFor(state, rng)
end

function RS.facts(ctx)
    RS.metrics.facts = RS.metrics.facts + 1
    local text = RS.rumor()
    if text == nil then return nil end
    return { rumor = text }
end

Hook.provider("radio", RS.facts)

RT.handlers.met = function(def, record, shell, player, ctx)
    local facts = Hook.facts(ctx, "radio")
    if facts == nil then return nil end
    local text = HS.say(ctx, "T2_RADIO_MET.ok", { what = facts.rumor })
    if text == nil then return nil end
    RS.metrics.said = RS.metrics.said + 1
    FS.bump(ctx.record, ctx.player, RT.row.standing, "Small talk about the radio")
    return text, "answered"
end

return RS
