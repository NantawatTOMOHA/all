require "ProjectALife/Talk/ALifeTalkRowHookServer"
require "ProjectALife/Companions/ALifeCompanions"
require "ProjectALife/Companions/ALifeCompanionTalk"

ProjectALife = ProjectALife or {}

local CT = ProjectALife.CompanionTalk
local HS = ProjectALife.TalkRowHookServer

local CS = { metrics = { recruited = 0, refused = 0, ordered = 0, noDoor = 0 } }
ProjectALife.CompanionTalkServer = CS

function CS.come(def, record, shell, player, ctx)
    CT.metrics.comeAsked = CT.metrics.comeAsked + 1
    local ok, why = ProjectALife.Companions.recruit(player, record.uid)
    if ok == true then
        CS.metrics.recruited = CS.metrics.recruited + 1
        return HS.say(ctx, "CMP_COME.ok"), "answered"
    end
    CS.metrics.refused = CS.metrics.refused + 1
    if why == "low_rep" then return HS.say(ctx, "CMP_COME.rep"), "refused" end
    return HS.say(ctx, "CMP_COME.no"), "refused"
end

function CS.order(def, record, shell, player, ctx)
    CT.metrics.orderAsked = CT.metrics.orderAsked + 1
    local args = { order = def.order, uid = record.uid }
    if def.order == "stack_door" then
        local door = CT.doorBeside(player)
        if door == nil then
            CS.metrics.noDoor = CS.metrics.noDoor + 1
            return HS.say(ctx, "CMP_STACK.no"), "refused"
        end
        args.x, args.y, args.z = door.ox, door.oy, door.oz
    end
    if ProjectALife.Companions.order(player, args) == true then
        CS.metrics.ordered = CS.metrics.ordered + 1
        return HS.say(ctx, def.id .. ".ok"), "answered"
    end
    CS.metrics.refused = CS.metrics.refused + 1
    return HS.say(ctx, "CMP_ORDER.no"), "refused"
end

CT.handlers.CMP_COME = CS.come
CT.handlers.CMP_FOLLOW = CS.order
CT.handlers.CMP_HOLD = CS.order
CT.handlers.CMP_STACK = CS.order

return CS
