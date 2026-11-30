require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Captives/ALifeCaptivesData"
require "ProjectALife/Captives/ALifeCaptiveTrees"
require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Talk/ALifeFactionTalkLines"

ProjectALife = ProjectALife or {}

if ProjectALife.CaptiveTalk ~= nil then return ProjectALife.CaptiveTalk end

local CTK = { handlers = {}, metrics = { rows = 0, handled = 0, refused = 0 } }
ProjectALife.CaptiveTalk = CTK

local D = ProjectALife.CaptivesData
local Hook = ProjectALife.TalkRowHook
local Lines = ProjectALife.FactionTalkLines

CTK.experiments = {
    CAP_FEED = "hostage_care", CAP_CHAT = "hostage_care", CAP_INTEL = "hostage_intel", CAP_FORCE = "hostage_intel",
    CAP_RELEASE = "hostage_decisions", CAP_HAND = "hostage_decisions", CAP_JOIN = "hostage_decisions", CAP_KILL = "hostage_decisions",
    CAP_Q1 = "dialogue_hostage_hook", CAP_Q2 = "dialogue_hostage_hook", CAP_Q3 = "dialogue_hostage_hook",
    CAP_Q4 = "dialogue_hostage_hook", CAP_Q5 = "dialogue_hostage_hook",
}

function CTK.gateFor(row)
    return function(ctx)
        local C = ProjectALife.Captives
        if C == nil or not C.enabled() then return false, "off" end
        local cap = C.entryOf(ctx.record)
        if cap == nil then return false, "not_captive" end
        if not C.ownedBy(cap, ctx.player) then return false, "not_mine" end
        if (tonumber(cap.fed) or 0) < (row.min or 0) then return false, "locked" end
        if row.id == "CAP_HAND" and not C.officersNear(ctx.player) then return false, "no_officers" end
        if row.id == "CAP_JOIN" and not C.joinReady(cap) then return false, "not_ready" end
        if (row.id == "CAP_INTEL" or row.id == "CAP_FORCE") and cap.intel == true then return false, "done" end
        return true
    end
end

function CTK.handle(def, record, shell, player, ctx, now)
    local handler = CTK.handlers[def.id]
    if type(handler) ~= "function" then return nil end
    CTK.metrics.handled = CTK.metrics.handled + 1
    return handler(def, record, shell, player, ctx, now)
end

function CTK.merge()
    for key, set in pairs(D.lines) do Lines.sets[key] = set end
end

function CTK.register()
    CTK.merge()
    for _, row in ipairs(D.rows) do
        local def = { id = row.id, text = row.text, impact = row.impact, risk = row.risk, tab = row.tab, priority = row.priority,
            experiment = CTK.experiments[row.id], group = row.id, cooldownHours = 0, tone = row.tone,
            captive = true, gate = CTK.gateFor(row),
            handler = function(...) return CTK.handle(...) end }
        if Hook.register(def) then CTK.metrics.rows = CTK.metrics.rows + 1 end
    end
end

CTK.register()

return CTK
