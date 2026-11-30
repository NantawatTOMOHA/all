require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/UI2/ALifeUI2TalkPool"
require "ProjectALife/Companions/ALifeCompanionTalk"

ProjectALife = ProjectALife or {}

local H = { metrics = { merged = 0, shown = 0 } }
ProjectALife.UI2TalkHook = H

local Hook = ProjectALife.TalkRowHook
local Pool = ProjectALife.UI2TalkPool
local Talk2 = ProjectALife.UI2Talk
if Talk2 == nil or Talk2.Window == nil or Pool == nil or Pool.on == nil then return H end

function H.rowsFor(win, tab)
    local state = win.ftState
    local open = type(state) == "table" and type(state.hook) == "table" and state.hook.open or nil
    if open == nil then return {}, 0 end
    local asked = Pool.askedSet(win)
    local Intents = ProjectALife.TalkIntents
    local rows = {}
    for _, id in ipairs(open) do
        local def = Hook.rows[id]
        if def ~= nil and def.tab == tab and asked[id] ~= true and Hook.enabled(def) then
            local choice = Intents.choiceById(id)
            if choice ~= nil then rows[#rows + 1] = choice end
        end
    end
    return rows, tonumber(state.hook.slots) or 2, state.hook.focus == true
end

H.lockText = { rep = "not enough trust", hostile = "not while they're hostile", full = "party full" }

function H.lockedRows(win, tab)
    local state = win.ftState
    local locked = type(state) == "table" and type(state.hook) == "table" and state.hook.locked or nil
    local come = type(locked) == "table" and locked.CMP_COME or nil
    if tab ~= "Personal" or type(come) ~= "table" or H.lockText[come.reason] == nil then return {} end
    local why = ProjectALife.Text.ui(H.lockText[come.reason])
    if come.reason == "full" and tonumber(come.have) ~= nil and tonumber(come.max) ~= nil then
        why = why .. " " .. tostring(come.have) .. "/" .. tostring(come.max)
    end
    return { { id = "LOCK_CMP_COME", text = ProjectALife.Text.ui("Come with me") .. " [" .. why .. "]", topic = tab,
        info = true, locked = true, lockReason = come.reason } }
end

function H.withLocked(win, list, tab)
    local extra = H.lockedRows(win, tab)
    if #extra == 0 then return list end
    local out = {}
    for _, row in ipairs(list) do out[#out + 1] = row end
    for _, row in ipairs(extra) do out[#out + 1] = row end
    return out
end

function H.merge(win, list, tab)
    if not Hook.on() or win.surrendered == true then return list end
    return H.withLocked(win, H.mergeOpen(win, list, tab), tab)
end

function H.mergeOpen(win, list, tab)
    local rows, slots, focus = H.rowsFor(win, tab)
    if #rows == 0 then return list end
    if focus then
        H.metrics.shown = H.metrics.shown + #rows
        return Hook.merge({}, rows, #rows, ProjectALife.FactionTalkData.limits.visible)
    end
    if tab == "Orders" and slots > Hook.limits.ordersMax then slots = Hook.limits.ordersMax end
    local crew = ProjectALife.CompanionTalk
    if tab == "Orders" and crew ~= nil then slots = crew.slots(rows, slots) end
    H.metrics.shown = H.metrics.shown + #rows
    local limit = ProjectALife.FactionTalkData.limits.visible
    if tab == "Orders" and Pool.fullOrders ~= nil and Pool.fullOrders() then limit = math.max(limit, #list + slots) end
    return Hook.merge(list, rows, slots, limit)
end

local previousTalk = Pool.talk
function Pool.talk(win, previous)
    return H.merge(win, previousTalk(win, previous), "Personal")
end

local previousOrders = Pool.orders
function Pool.orders(win, previous)
    return H.merge(win, previousOrders(win, previous), "Orders")
end

return H
