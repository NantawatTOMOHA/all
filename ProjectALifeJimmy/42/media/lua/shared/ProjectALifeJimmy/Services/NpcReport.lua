-- NPC report (admin): [A-Life Jimmy] > Debug > "Why isn't <name> moving?" on an NPC. Everything
-- that can keep an NPC in place, as this machine sees it, written to the log and to
-- Zomboid/Lua/alj_npc_report.txt: A-Life's state and any order (and who gave it), a pose that blocks
-- walking, downed / busy timers, our own flags (surrender, follow order, resident task, spot, post),
-- how they feel about you, and whether this machine runs their AI at all (in MP one client does).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local N = { fileName = "alj_npc_report.txt" }
J.NpcReport = N

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

local function spot(p)
    if type(p) ~= "table" or tonumber(p.x) == nil then return "none" end
    return string.format("%d,%d,%d", math.floor(p.x), math.floor(tonumber(p.y) or 0), math.floor(tonumber(p.z) or 0))
end

local function msLeft(untilMs, now)
    untilMs = tonumber(untilMs)
    if untilMs == nil then return "no end" end
    return untilMs > now and string.format("%ds left", math.floor((untilMs - now) / 1000)) or "expired"
end

-- The report's lines for one NPC.
function N.lines(uid, player, now)
    now = now or J.nowMs()
    local out = {}
    local function add(label, value) out[#out + 1] = label .. ": " .. tostring(value) end
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local record = actors and actors.read(uid)
    if record == nil then return { "no A-Life record for " .. tostring(uid) } end
    local m = type(record.memory) == "table" and record.memory or {}
    local shell = shellOf(uid)
    add("NPC", J.nameOf(record, "?") .. " (" .. uid .. "), faction " .. tostring(record.factionId) .. ", " .. tostring(record.lifecycle)
        .. ", generation " .. tostring(record.generation))
    local runsHere = false
    for _, u in ipairs(J.aiUids()) do if u == uid then runsHere = true end end
    add("AI runs on this machine", runsHere and "yes" or (J.isMultiplayerClient() and "NO - another client or nobody runs them (they won't move for you)" or "no"))
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    add("where", shell and string.format("%.1f,%.1f,%d (record says %s)", tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0, spot(record.worldPosition))
        or ("not loaded here (record says " .. spot(record.worldPosition) .. ")"))

    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
    if type(state) == "table" then
        local action = type(state.action) == "table" and state.action or {}
        add("A-Life doing", tostring(state.kind) .. "/" .. tostring(state.intent) .. (action.status and (", action " .. tostring(action.status)) or "")
            .. (state.cooldownUntilMs and (", until " .. msLeft(state.cooldownUntilMs, now)) or ""))
    else
        add("A-Life doing", "nothing recorded")
    end
    local order = decisions and type(decisions.orders) == "table" and decisions.orders[uid] or nil
    add("order", type(order) == "table" and string.format("%s from %s%s, %s", tostring(order.kind), tostring(order.source),
        order.generation ~= record.generation and " (old generation, ignored)" or "", msLeft(order.untilMs, now)) or "none")

    local animations = ProjectALife and ProjectALife.Animations
    local pose = animations and type(animations.current) == "table" and shell and animations.current[shell] or nil
    local blocked = false
    if animations and type(animations.blocksLocomotion) == "function" and shell then
        local ok, b = pcall(animations.blocksLocomotion, shell)
        blocked = ok and b == true
    end
    add("pose", tostring(pose or "none") .. (blocked and " - BLOCKS WALKING (down, getting up or recovering)" or ""))
    local _, data = J.call(shell, "getModData")
    if type(data) == "table" then
        local flags = {}
        for _, k in ipairs({ "ProjectALifeHealDoneAtMs", "ProjectALifeHandsBusyUntilMs", "ProjectALifeDownedUntilMs", "ProjectALifeGroundRecoveryUntilMs",
            "ProjectALifeCombatAbortUntilMs", "ProjectALifeCombatLullUntilMs", "jimmyTendingUntilMs" }) do
            if tonumber(data[k]) and tonumber(data[k]) > now then flags[#flags + 1] = k:gsub("ProjectALife", "") .. " " .. msLeft(data[k], now) end
        end
        if data.ProjectALifeWoundLeg then flags[#flags + 1] = "wounded leg (limping)" end
        add("busy / hurt", #flags > 0 and table.concat(flags, ", ") or "none")
    end

    local task = type(m.jimmyTask) == "table" and m.jimmyTask or nil
    add("stance / conduct / group", tostring(m.stance) .. " / " .. tostring(m.conduct) .. " / " .. tostring(m.groupId))
    add("spot (garrisonPost)", spot(m.garrisonPost) .. (m.holdPost and ", holdPost" or "") .. (type(m.garrisonBounds) == "table" and ", inside bounds" or "")
        .. (m.outpostId and (", outpost " .. tostring(m.outpostId)) or ""))
    add("resident", type(m.jimmyResident) == "table" and ("yes, base " .. tostring(m.jimmyResident.baseId) .. (task and (", task " .. tostring(task.kind)
        .. " (" .. tostring(task.text) .. ")") or "") .. ", target " .. spot(m.jimmyTarget) .. (m.jimmyTargetHold and " (guard post)" or "")) or "no")
    local s = type(m.jimmySurrender) == "table" and m.jimmySurrender or nil
    add("surrendered", s and ("to " .. tostring(s.by) .. ", " .. string.format("%.1f game h left", (tonumber(s.untilHours) or 0) - J.worldHours())) or "no")
    add("our follow/wait order", type(m.jimmyOrder) == "table" and (tostring(m.jimmyOrder.kind) .. " from " .. tostring(m.jimmyOrder.source)) or "none")

    local relations = ProjectALife and ProjectALife.Relations
    if relations and player then
        local okS, stance = pcall(relations.playerStance, record, player)
        local okH, hostile = pcall(relations.hostileToPlayer, record, player)
        add("towards you", tostring(okS and stance or "?") .. (okH and hostile == true and ", HOSTILE" or ""))
    end
    local watch = J.MoveWatch
    local mv = watch and type(watch.moves) == "table" and watch.moves[uid] or nil
    if mv then add("move watch", mv.flaggedAtMs and ("stuck for " .. math.floor((now - mv.flaggedAtMs) / 1000) .. " s") or "moving") end
    return out
end

function N.write(lines)
    if type(getFileWriter) ~= "function" then return false end
    local ok, writer = pcall(getFileWriter, N.fileName, true, false)
    if not ok or writer == nil then return false end
    for _, line in ipairs(lines) do pcall(function() writer:write(line .. "\n") end) end
    pcall(function() writer:close() end)
    return true
end

function N.run(player, uid)
    local ok, lines = pcall(N.lines, uid, player)
    if not ok then lines = { "report failed: " .. tostring(lines) } end
    for _, line in ipairs(lines) do J.log("npc report: " .. line) end
    N.write(lines)
    J.call(player, "setHaloNote", J.t("IGUI_ALJ_NpcReport_Written"), 200, 220, 120, 300)
    return lines
end

return N
