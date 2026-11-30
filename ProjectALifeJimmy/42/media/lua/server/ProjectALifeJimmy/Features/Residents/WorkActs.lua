-- Work you can see (sandbox Residents_WorkActs, on by default; docs/jobs-plan.md J2). With the day plan off, everyone the
-- layout sets to work (R.layout's work entries: a job and no training in tiredness mode, a Work shift on the schedule)
-- gets a work block, memory.jimmyDay = { act = "work", job, spot, face, tool, task, ... }, on the layout's own spot so the retag keeps
-- it; the day module (DayActs.lua) plays the job's act there on the NPC's machine, facing the work. A block lasts
-- WA.blockHours and is written again before it ends, so the act goes on; it ends when they stop working (the shift is
-- over, an alert, an order, an errand, clean-up duty, a mission, off screen). Under the base alarm nothing is written: the
-- day module stops the act, and it plays again after. Other blocks (a sleep block) are left to their writers. With the day
-- plan on, DayPlan.lua writes the work blocks (DP.taskWant), so nothing here runs. Switched off, the blocks this wrote end
-- once and workers stand by the store as before.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local WA = R.workActs or {}
R.workActs = WA
WA.blockHours = 0.5    -- a work block's length
WA.renewHours = 0.1    -- written again this long before it ends
WA.dayFrom, WA.dayTo = 7, 21   -- tiredness mode (a job all day and night): work blocks only between these hours
WA.ran = WA.ran or {}  -- baseId -> true: blocks were written there since the last sweep
WA.metrics = WA.metrics or { written = 0, renewed = 0, ended = 0, lost = 0, swept = 0 }

local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function tile(p) return { x = math.floor(p.x), y = math.floor(p.y), z = math.floor(tonumber(p.z) or 0) } end
local function same(a, b)
    return type(a) == "table" and type(b) == "table" and math.floor(a.x) == math.floor(b.x) and math.floor(a.y) == math.floor(b.y)
        and math.floor(tonumber(a.z) or 0) == math.floor(tonumber(b.z) or 0)
end
-- The same thing faced: the same tile, or none on both (a station moved to another target from the same stand turns them).
local function sameFace(a, b)
    if a == nil or b == nil then return a == nil and b == nil end
    return same(a, b)
end

-- Does this resident work now, here (their layout entry p)? "work", "hold" (the base alarm: nothing written), or nil.
function WA.eligible(base, r, p, nowH)
    local m = type(r) == "table" and type(r.memory) == "table" and r.memory or nil
    if m == nil or type(p) ~= "table" or p.work == nil or p.spot == nil or r.lifecycle ~= "active" then return nil end
    if m.jimmyMission ~= nil or m.jimmyAlert ~= nil or type(m.jimmyOrder) == "table" then return nil end
    if R.onErrand(r, base.id) or R.onDuty(r) then return nil end
    if not R.scheduleOn(base) then
        local tod = J.mod(tonumber(nowH) or 0, 24)
        if tod < WA.dayFrom or tod >= WA.dayTo then return nil end
    end
    if R.alarmed(r, nowH) then return "hold" end
    return "work"
end

-- The block to write for them now, or nil to leave theirs as it is. Pure.
-- The type of the tool they hold for this job (Tools.lua), shown as the act's prop, or nil (the act's own prop). A tool that
-- never wears (the farmer's can) has no condition to ask.
function WA.toolFor(r, job)
    local T = R.tools
    local held = T and T.held(r) or nil
    if held == nil or held.job ~= job then return nil end
    local lasts = type(T.noWear) == "table" and T.noWear[T.tagOf(job) or ""] == true
    return (lasts or (tonumber(held.condition) or 0) > 0) and held.type or nil
end

function WA.blockFor(r, p, live, nowH)
    local spot = tile(p.spot)
    local tool = WA.toolFor(r, p.work)
    -- (task: a felling's phase, Felling.lua, which picks the act; a new one is a new block even on the same tile)
    if live ~= nil and live.act == "work" and live.job == p.work and same(live.spot, spot) and live.tool == tool and live.task == p.task
        and sameFace(live.face, p.face) and (tonumber(live.untilH) or nowH) - nowH > WA.renewHours then
        return nil   -- (carrying on)
    end
    local carry = live ~= nil and live.act == "work" and live.job == p.work and same(live.spot, spot) and live.task == p.task
        and sameFace(live.face, p.face)
    local old = type(r.memory.jimmyDay) == "table" and r.memory.jimmyDay or nil
    local n = (tonumber(old and old.n) or 0) + 1
    return { act = "work", job = p.work, spot = spot, face = p.face and tile(p.face) or nil, tool = tool, task = p.task, since = carry and live.since or nowH,
        untilH = nowH + WA.blockHours, n = n, pick = math.floor(J.hash01(tostring(r.uid) .. tostring(n)) * 100), at = "task", pose = "stand" },
        carry
end

local function write(reg, uid, day)
    local record = reg.read(uid)
    return record ~= nil and reg.update(uid, record.revision, function(x) x.memory.jimmyDay = day or nil end) ~= nil
end

-- One base, one game minute (R.tick). Returns how many records were written.
function WA.tick(base, nowH)
    if type(base) ~= "table" or R.dayPlanOn() then return 0 end
    if not R.workActsOn() then return WA.sweep(base) end
    local reg = actors()
    if reg == nil or type(reg.update) ~= "function" or type(reg.read) ~= "function" then return 0 end
    nowH = nowH or J.worldHours()
    local home = R.atHome(base.id)
    local lay = R.layout(base, home)
    local n = 0
    for _, r in ipairs(home) do
        local m = r.memory
        local old = type(m.jimmyDay) == "table" and m.jimmyDay or nil
        local live = R.liveDay(r, nowH)
        local elig = WA.eligible(base, r, lay[r.uid], nowH)
        -- (nothing to work with - no tool in hand, no log to saw, no tree - no act: they stand by, Manage.lua M.workReady)
        if elig == "work" and R.manage ~= nil and not R.manage.workReady(base, r, lay[r.uid].work, lay[r.uid], nowH) then elig = nil end
        if elig == "hold" then
            -- (the base alarm: the block stays as it is; the day module plays nothing while it lasts)
        elseif elig == "work" and (live == nil or live.act == "work") then
            local day, carry = WA.blockFor(r, lay[r.uid], live, nowH)
            if day ~= nil then
                if write(reg, r.uid, day) then
                    n = n + 1
                    WA.ran[base.id] = true
                    WA.metrics.written = WA.metrics.written + 1
                    if carry then WA.metrics.renewed = WA.metrics.renewed + 1 end
                else
                    WA.metrics.lost = WA.metrics.lost + 1
                end
            end
        elseif elig == nil and old ~= nil and old.act == "work" then
            if write(reg, r.uid, false) then
                n = n + 1
                WA.metrics.ended = WA.metrics.ended + 1
            else
                WA.metrics.lost = WA.metrics.lost + 1
            end
        end
    end
    if n > 0 and R.shifts ~= nil then R.shifts.retagChanged(base) end
    return n
end

-- Switched off: once, at a base where blocks were written, every work block there ends.
function WA.sweep(base)
    if not WA.ran[base.id] then return 0 end
    local reg = actors()
    if reg == nil or type(reg.update) ~= "function" or type(reg.read) ~= "function" then return 0 end
    local n, left = 0, 0
    for _, r in ipairs(R.residents(base.id)) do
        local day = r.memory.jimmyDay
        if type(day) == "table" and day.act == "work" then
            if write(reg, r.uid, false) then n = n + 1 else left = left + 1 end
        end
    end
    if left == 0 then WA.ran[base.id] = nil end
    WA.metrics.swept = WA.metrics.swept + n
    if n > 0 and R.shifts ~= nil then R.shifts.retagChanged(base) end
    return n
end

return WA
