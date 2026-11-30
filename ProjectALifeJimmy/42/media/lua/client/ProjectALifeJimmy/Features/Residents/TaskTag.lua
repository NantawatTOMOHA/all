-- Hover line for your own residents: what they're meant to be doing (memory.jimmyTask,
-- Tasks.lua) and whether they're there yet: "On guard: Guard post 1 (Gate) - 12 tiles away",
-- "(stuck)" when the mover can't get them there, "(can't get there)" when there's no way at all (no stairs to its
-- floor, no way by a door: they wait, indoors when they can, and try again in a few minutes). The spot they're
-- headed for is highlighted while you hover. Only for people of bases you manage.
-- Sandbox NpcTags_Tasks. Given to the hover tag through J.tagLines (a list of
-- function(record, player, shell) -> { text, color, spot }).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local TT = { away = 2.5, stuckMs = 4000,
    colors = { there = { 0.55, 0.95, 0.55 }, going = { 1, 0.85, 0.35 }, stuck = { 1, 0.5, 0.25 } } }
R.taskTag = TT

-- Our fields straight, or from the old relay copy (J.relayCopy) on a record not cleaned yet.
local function field(memory, key)
    if memory[key] ~= nil then return memory[key] end
    local relay = J.relayCopy(memory) or nil
    return relay and relay[key] or nil
end

function TT.line(record, player, shell)
    if type(record) ~= "table" or J.opt("NpcTags_Tasks", true) ~= true then return nil end   -- (no record: someone just died)
    local memory = type(record.memory) == "table" and record.memory or {}
    local resident, task = field(memory, "jimmyResident"), field(memory, "jimmyTask")
    if type(resident) ~= "table" or type(task) ~= "table" or type(task.text) ~= "string" then return nil end
    if not R.isMember(resident.baseId, player) then return nil end
    local text = type(task.key) == "string" and J.t(task.key, unpack(J.noticeArgs(type(task.args) == "table" and task.args or {}))) or task.text
    local color = TT.colors.there
    local spot = tonumber(task.x) and { x = task.x, y = task.y, z = task.z or 0 } or nil
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if spot and tonumber(x) then
        local d = math.sqrt((x - (spot.x + 0.5)) ^ 2 + (y - (spot.y + 0.5)) ^ 2)
        if J.floorOf(z) ~= spot.z then text, color = text .. J.t("IGUI_ALJ_TaskTag_OtherFloor"), TT.colors.going
        elseif d > TT.away then text, color = text .. J.t("IGUI_ALJ_TaskTag_TilesAway", math.floor(d + 0.5)), TT.colors.going end
    end
    local mover = R.mover
    local stuck = mover and mover.stuckFor and tonumber(mover.stuckFor[record.uid]) or 0
    -- no way there (no stairs to its floor, no way by a door: Mover.lua M.noWay, kept alive while they wait)
    local noWay = mover and type(mover.noWay) == "table" and tonumber(mover.noWay[record.uid]) or nil
    if noWay ~= nil and J.nowMs() < noWay then text, color = text .. J.t("IGUI_ALJ_TaskTag_NoWay"), TT.colors.stuck
    elseif stuck >= TT.stuckMs then text, color = text .. J.t("IGUI_ALJ_TaskTag_Stuck"), TT.colors.stuck end
    return { text = text, color = color, spot = spot }
end

J.tagLines = J.tagLines or {}
table.insert(J.tagLines, TT.line)

return TT
