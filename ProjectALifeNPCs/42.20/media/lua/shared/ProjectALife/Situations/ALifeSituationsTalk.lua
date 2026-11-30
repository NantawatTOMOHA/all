require "ProjectALife/Situations/ALifeSituationsData"
require "ProjectALife/Situations/ALifeSituations"
require "ProjectALife/Talk/ALifeTalkRowHook"

ProjectALife = ProjectALife or {}

local S = ProjectALife.Situations
local Hook = ProjectALife.TalkRowHook

local T = { rows = {}, metrics = { registered = 0, refused = 0 } }
ProjectALife.SituationsTalk = T

T.stances = { friendly = true, neutral = true, careful = true }

function T.gate(ctx, def)
    local block = S.flagsOf(ctx.record)
    if block == nil or block.sit ~= def.sitId or block.role ~= "crew" then return false, "gate" end
    local sit = S.byId[def.sitId]
    local row = sit ~= nil and S.rowFor(sit, def.rowKey) or nil
    if row == nil then return false, "gate" end
    return S.rowOpen(sit, row, block.flags) == true, "gate"
end

function T.handler(hookDef, record, shell, player, ctx, now)
    local server = ProjectALife.SituationsServer
    local sit = S.byId[hookDef.sitId]
    local row = sit ~= nil and S.rowFor(sit, hookDef.rowKey) or nil
    if server == nil or row == nil then return nil end
    return server.talk(sit, row, record, shell, player, ctx, now)
end

function T.register(sit)
    local count = 0
    for _, row in ipairs(sit.rows) do
        local id = S.rowId(sit, row)
        local ok = Hook.register({
            id = id, text = row.text, impact = row.impact, risk = row.risk, tab = "Personal",
            priority = tonumber(row.priority) or 5, tone = row.tone, experiment = "factionscript_talk",
            need = row.need, sitId = sit.id, rowKey = row.key, stances = T.stances,
            cooldownHours = row.effect == "info" and 4 or 2,
            gate = T.gate, handler = T.handler,
        })
        if ok then
            T.rows[id] = true
            T.metrics.registered = T.metrics.registered + 1
            count = count + 1
        else
            T.metrics.refused = T.metrics.refused + 1
        end
    end
    return count
end

function T.registerAll()
    for _, sit in ipairs(S.order) do T.register(sit) end
    return T.metrics.registered
end

T.registerAll()

return T
