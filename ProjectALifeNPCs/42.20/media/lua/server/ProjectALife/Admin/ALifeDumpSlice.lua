require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeText"
ProjectALife = ProjectALife or {}

local Slice = ProjectALife.DumpSlice or {}
ProjectALife.DumpSlice = Slice

Slice.rowName = "perf22_dump_slice"
Slice.settings = Slice.settings or { budgetMs = 3, finishAfterMs = 8000, staleMs = 30000, liveMs = 1000, waitingMax = 2,
    fallbackMs = 250 }
Slice.toastKey = "system:alife_dump"
Slice.adapters = Slice.adapters or {}
Slice.queue = Slice.queue or {}
Slice.costs = Slice.costs or {}
Slice.pumps = Slice.pumps or 0
Slice.metrics = Slice.metrics or { started = 0, done = 0, failed = 0, cancelled = 0, queued = 0, refused = 0,
    frames = 0, forced = 0, worstFrameMs = 0 }

function Slice.nowMs()
    if type(Slice.adapters.nowMs) == "function" then return Slice.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Slice.say(text)
    if type(Slice.adapters.say) == "function" then return Slice.adapters.say(text) end
    print("[ALIFE-DUMP] " .. text)
end

function Slice.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(Slice.rowName) == true
end

function Slice.single()
    local client = type(isClient) == "function" and isClient() == true
    local server = type(isServer) == "function" and isServer() == true
    return not client and not server
end

function Slice.realPlayer(player)
    if player == nil or type(instanceof) ~= "function" or instanceof(player, "IsoPlayer") ~= true then return false end
    return not (player.isDead ~= nil and player:isDead() == true)
end

function Slice.busy()
    return Slice.job ~= nil or #Slice.queue > 0
end

function Slice.live(now)
    local at = Slice.beatAtMs
    return at ~= nil and now >= at and now - at <= Slice.settings.liveMs
end

function Slice.hook(flag)
    flag = flag == true
    if flag == (Slice.hooked == true) or type(Events) ~= "table" or Events.OnTick == nil then return false end
    local method = Events.OnTick.Remove
    if flag then method = Events.OnTick.Add end
    if type(method) ~= "function" then return false end
    method(Slice.onTick)
    Slice.hooked = flag
    return true
end

function Slice.onTick()
    pcall(Slice.pump)
end

function Slice.beat()
    local now = Slice.nowMs()
    Slice.beatAtMs = now
    if Slice.busy() and (Slice.pumpAtMs == nil or now < Slice.pumpAtMs or now - Slice.pumpAtMs > Slice.settings.fallbackMs) then
        Slice.pump()
    end
end

function Slice.wants(player, now)
    if Slice.busy() then return true end
    if not Slice.on() or not Slice.single() or not Slice.realPlayer(player) then return false end
    return Slice.live(now or Slice.nowMs())
end

function Slice.mark()
    local live = ProjectALife.PerfLive
    if live ~= nil and type(live.markDump) == "function" then live.markDump() end
end

function Slice.toast(on)
    if type(Slice.adapters.toast) == "function" then return Slice.adapters.toast(on) end
    local notice = ProjectALife.Notice
    if notice == nil then return false end
    if on ~= true then
        if type(notice.drop) == "function" then pcall(notice.drop, Slice.toastKey) end
        return true
    end
    if type(notice.line) ~= "function" then return false end
    local text = "Building the A-Life dump"
    local words = ProjectALife.Text
    if words ~= nil and type(words.ui) == "function" then text = words.ui(text) end
    return pcall(notice.line, "system", text, "info", Slice.toastKey)
end

function Slice.answer(request, ok, failure)
    if type(request.finish) == "function" then pcall(request.finish, ok, failure, request.job) end
end

function Slice.refuse(request, reason)
    Slice.metrics.refused = Slice.metrics.refused + 1
    Slice.say("refused kind=" .. request.kind .. " reason=" .. reason)
    Slice.answer(request, false, reason)
    return false
end

function Slice.start(request, now)
    local ok, job = pcall(request.build)
    if not ok or type(job) ~= "table" or type(job.steps) ~= "table" then
        Slice.metrics.failed = Slice.metrics.failed + 1
        request.job = nil
        Slice.say("failed kind=" .. request.kind .. " reason=dump_build_failed")
        Slice.answer(request, false, ok and "dump_build_failed" or tostring(job))
        return false
    end
    job.sliced = true
    request.job, request.at, request.startedAtMs = job, 1, now
    request.frames, request.calls, request.worstMs, request.worstStepMs, request.worstStep = 0, 0, 0, 0, "-"
    request.forced = false
    Slice.job = request
    Slice.metrics.started = Slice.metrics.started + 1
    Slice.say("building kind=" .. request.kind .. " steps=" .. tostring(#job.steps) .. " budget_ms="
        .. tostring(Slice.settings.budgetMs) .. " waiting=" .. tostring(#Slice.queue))
    Slice.toast(true)
    Slice.mark()
    Slice.hook(true)
    return true
end

function Slice.close(request, ok, failure, now)
    if Slice.job == request then Slice.job = nil end
    local wall = Slice.nowMs() - (request.startedAtMs or now)
    if ok then Slice.metrics.done = Slice.metrics.done + 1 else Slice.metrics.failed = Slice.metrics.failed + 1 end
    Slice.metrics.frames = Slice.metrics.frames + request.frames
    if request.worstMs > Slice.metrics.worstFrameMs then Slice.metrics.worstFrameMs = request.worstMs end
    Slice.say((ok and "built" or "failed") .. " kind=" .. request.kind .. " frames=" .. tostring(request.frames)
        .. " calls=" .. tostring(request.calls) .. " worst_frame_ms=" .. tostring(request.worstMs)
        .. " worst_step=" .. tostring(request.worstStep) .. ":" .. tostring(request.worstStepMs)
        .. " wall_ms=" .. tostring(wall) .. " forced=" .. (request.forced and "1" or "0")
        .. (ok and "" or (" reason=" .. tostring(failure))))
    if not Slice.busy() then Slice.toast(false) end
    Slice.answer(request, ok, failure)
end

function Slice.cancel(why, now)
    local reason = "dump_cancelled_" .. tostring(why)
    local waiting = Slice.queue
    Slice.queue = {}
    local request = Slice.job
    Slice.job = nil
    local count = #waiting
    if request ~= nil then count = count + 1 end
    Slice.metrics.cancelled = Slice.metrics.cancelled + count
    Slice.say("cancelled reason=" .. tostring(why) .. " jobs=" .. tostring(count))
    Slice.toast(false)
    Slice.hook(false)
    if request ~= nil then Slice.answer(request, false, reason) end
    for index = 1, #waiting do Slice.answer(waiting[index], false, reason) end
    return count
end

function Slice.world()
    if type(Slice.adapters.world) == "function" then return Slice.adapters.world() end
    if type(getCell) == "function" then return getCell() end
    return nil
end

function Slice.gone(request)
    local player = request.player
    if player == nil then return "player_gone" end
    if player.isDead ~= nil and player:isDead() == true then return "player_dead" end
    if type(getPlayer) == "function" and getPlayer() == nil then return "player_gone" end
    if request.cell ~= nil and Slice.world() ~= request.cell then return "world_changed" end
    return nil
end

function Slice.submit(kind, build, finish, player)
    local now = Slice.nowMs()
    local last = Slice.pumpAtMs
    if Slice.job ~= nil and (last == nil or (Slice.job.startedAtMs or 0) > last) then last = Slice.job.startedAtMs end
    if Slice.busy() and last ~= nil and now - last > Slice.settings.staleMs then
        Slice.cancel("stale", now)
    end
    local request = { kind = tostring(kind), build = build, finish = finish, player = player, askedAtMs = now,
        cell = Slice.world() }
    if not Slice.busy() then return Slice.start(request, now) end
    for index = 1, #Slice.queue do
        if Slice.queue[index].kind == request.kind then return Slice.refuse(request, "dump_already_queued") end
    end
    if #Slice.queue >= Slice.settings.waitingMax then return Slice.refuse(request, "dump_busy") end
    Slice.queue[#Slice.queue + 1] = request
    Slice.metrics.queued = Slice.metrics.queued + 1
    Slice.say("queued kind=" .. request.kind .. " waiting=" .. tostring(#Slice.queue))
    return true
end

function Slice.fits(request, began, ran, name)
    if ran == 0 or request.forced then return true end
    local guess = Slice.costs[name]
    if guess == nil then return false end
    return Slice.nowMs() - began + guess < Slice.settings.budgetMs
end

function Slice.run(request, now)
    local job = request.job
    local steps = job.steps
    if not request.forced and now - (request.askedAtMs or now) >= Slice.settings.finishAfterMs then
        request.forced = true
        Slice.metrics.forced = Slice.metrics.forced + 1
    end
    local began = Slice.nowMs()
    local ran = 0
    while request.at <= #steps do
        local step = steps[request.at]
        local name = tostring(step.name or request.at)
        if not Slice.fits(request, began, ran, name) then break end
        local at = Slice.nowMs()
        local ok, again = pcall(step.fn, job, step.arg)
        local spent = Slice.nowMs() - at
        ran = ran + 1
        local before = Slice.costs[name]
        if before == nil or spent >= before then Slice.costs[name] = spent else Slice.costs[name] = (before + spent) / 2 end
        if spent > request.worstStepMs then request.worstStepMs, request.worstStep = spent, name end
        if not ok then
            request.frames, request.calls = request.frames + 1, request.calls + ran
            Slice.close(request, false, tostring(again), now)
            return ran
        end
        if again ~= true then request.at = request.at + 1 end
    end
    local frame = Slice.nowMs() - began
    request.frames, request.calls = request.frames + 1, request.calls + ran
    if frame > request.worstMs then request.worstMs = frame end
    if request.at > #steps then Slice.close(request, true, nil, now) end
    return ran
end

function Slice.pump()
    local now = Slice.nowMs()
    Slice.pumps = Slice.pumps + 1
    Slice.pumpAtMs = now
    local request = Slice.job
    local ran = 0
    if request == nil then
        if #Slice.queue > 0 then
            request = table.remove(Slice.queue, 1)
            local why = Slice.gone(request)
            if why ~= nil then
                Slice.queue[#Slice.queue + 1] = request
                Slice.cancel(why, now)
            else
                Slice.start(request, now)
            end
        end
    else
        local why = Slice.gone(request)
        if why ~= nil then
            Slice.cancel(why, now)
        else
            Slice.mark()
            ran = Slice.run(request, now)
        end
    end
    if not Slice.busy() then Slice.hook(false) end
    return ran
end

function Slice.reset(why)
    if Slice.busy() then Slice.cancel(why or "reset", Slice.nowMs()) end
    Slice.costs = {}
end

return Slice
