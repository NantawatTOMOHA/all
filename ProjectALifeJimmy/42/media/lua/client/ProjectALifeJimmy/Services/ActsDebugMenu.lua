-- The animation spike (docs/daily-life.md 7, guide docs/acts-spike.md): admin right-click > [A-Life Jimmy] > Debug >
-- Animations (spike). Plays our acts (Services/Acts.lua) on the NPC you right-clicked (within clickRadius tiles of the
-- click; the menu remembers the last one), puts them on the bed or seat you right-clicked, stops, reports, and switches
-- the fence wrap off and on for test 1. It looks only around the click: every single-player player has the Debug menu.
-- Every entry goes through J.Menu.run -> "actTest": single player runs it here; on a server it goes to the player running
-- that NPC's AI, whose machine plays it (Acts.lua A.onActTest). While a test runs, the debug module jimmy_act_test
-- (priority 1, registered the first time a test starts, no Creator card) holds the NPC idle ("idle_jat") so A-Life's own
-- routines don't walk them off, and walks them to the furniture first. A-Life still answers a threat before any module:
-- it clears the act (its passive interrupt clears idle_ intents), our reconcile ends it, and the test is over.
-- Reports go to Zomboid/Lua/alj_acts.txt (every report this session) and console lines "[ALIFE-JIMMY] acts report:".
-- Where to walk and what to play for a bed or a seat is shared code now (Services/ActsPlace.lua, J.ActsPlace, daily-life S2).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/Acts"
require "ProjectALifeJimmy/Services/ActsPlace"
local J = ProjectALifeJimmy
local A = J.Acts
local P = J.ActsPlace

local T = J.ActsTest or {}
J.ActsTest = T

T.module = "jimmy_act_test"
T.fileName = "alj_acts.txt"
T.clickRadius = 3       -- the NPC: the nearest one standing within this many tiles of the right-click
T.walkMs = 30000        -- walking to the furniture: placed anyway after this
T.walkTimeoutMs = 15000 -- the walk there (A-Life's movement) gives up after this; the hold module starts it again
T.walkTolerance = 0.3   -- the walk there counts as arrived within this
T.arrive = 0.6          -- close enough to the tile beside it
T.preposeMs = 4000      -- test 6: A-Life's sit_ground held this long before our doze
T.switchNear = 0.9      -- "switch near the end": the chain moves on at this fraction of a one-shot's clip
T.cooldownMs = 1000     -- the hold module is asked again after this
T.tickMs = 250          -- running tests are looked at this often
T.linesKept = 3000
T.tests = T.tests or {}         -- uid -> the test holding that NPC (on the machine running them)
T.reportLines = T.reportLines or {}
T.nextTickMs = 0
-- Why an act was refused, shown as IGUI_ALJ_Acts_Why_<code>: play's codes and the menu's own; anything else is "other".
T.whyCodes = { no_alife = true }
for code in pairs(A.refusals) do T.whyCodes[code] = true end

-- The menu (keys, translated when the menu is built).
T.playActs = {
    { key = "ContextMenu_ALJ_Acts_Read", act = "read" },
    { key = "ContextMenu_ALJ_Acts_DozeNear", act = "sit_down", near = true },
    { key = "ContextMenu_ALJ_Acts_DozeEnd", act = "sit_down" },
    { key = "ContextMenu_ALJ_Acts_PushUp", act = "pushup" },
    { key = "ContextMenu_ALJ_Acts_Squat", act = "squat" },
    { key = "ContextMenu_ALJ_Acts_SitGroundDoze", op = "sitground", act = "doze" },
    -- the jobs' acts (docs/jobs-plan.md T2, T3: the clip with the tool in the right hand, seen by a second player too)
    { key = "ContextMenu_ALJ_Acts_Chop", act = "chop" },
    { key = "ContextMenu_ALJ_Acts_Saw", act = "saw" },
    { key = "ContextMenu_ALJ_Acts_Hammer", act = "hammer" },
    { key = "ContextMenu_ALJ_Acts_Forage", act = "forage" },
    { key = "ContextMenu_ALJ_Acts_Sort", act = "sort" },
    { key = "ContextMenu_ALJ_Acts_Water", act = "water" },
    { key = "ContextMenu_ALJ_Acts_HarvestLow", act = "harvest_low" },
    { key = "ContextMenu_ALJ_Acts_HarvestHigh", act = "harvest_high" },
}
T.holds = {
    { key = "ContextMenu_ALJ_Acts_Hold30s", ms = 30000 },
    { key = "ContextMenu_ALJ_Acts_Hold5m", ms = 300000 },
    { key = "ContextMenu_ALJ_Acts_HoldForever" },
}

local function note(player, key, ...)
    if player ~= nil then J.call(player, "setHaloNote", J.t(key, ...), 200, 220, 120, 300) end
end

local function localPlayer()
    if type(getSpecificPlayer) ~= "function" then return nil end
    local ok, p = pcall(getSpecificPlayer, 0)
    return ok and p or nil
end

local function nameOf(uid)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local ok, record = false, nil
    if actors ~= nil and type(actors.read) == "function" then ok, record = pcall(actors.read, uid) end
    return J.nameOf(ok and record or nil, tostring(uid))
end

function T.whyText(code)
    code = tostring(code or "")
    return J.t("IGUI_ALJ_Acts_Why_" .. (T.whyCodes[code] and code or "other"))
end

local function refused(player, act, why)
    J.log("acts test: couldn't play " .. tostring(act) .. ": " .. tostring(why))
    return note(player, "IGUI_ALJ_Acts_Refused", tostring(act), T.whyText(why))
end

-- ---------------------------------------------------------------- the hold module
function T.moduleActive()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    return type(registry) == "table" and type(registry.modules) == "table" and registry.modules[T.module] ~= nil
end

function T.ensureModule()
    if T.moduleActive() then return true end
    return J.registerModule({ id = T.module, kind = "upkeep", priority = 1, defaultEnabled = true,
        label = J.t("IGUI_ALJ_Module_ActTest"), summary = J.t("IGUI_ALJ_Module_ActTestHelp"),
        evaluate = function(actor, shell, context) return T.evaluate(actor, shell, context) end })
end

-- Hold this NPC for the self-test until untilMs (it plays and stops the act itself). What A-Life has them doing ends
-- first (A.cancelAction: a walk under way would keep the hold from starting and pull the body out of the bumped state).
function T.hold(uid, untilMs, shell)
    if uid == nil then return false end
    T.ensureModule()
    A.cancelAction(uid, shell or J.shellOf(uid), "jimmy_act_test")
    T.tests[uid] = { uid = uid, phase = "external", holdUntil = untilMs, startedMs = J.nowMs() }
    return true
end

function T.release(uid)
    local test = uid and T.tests[uid]
    if test ~= nil and test.phase == "external" then T.tests[uid] = nil end
end

function T.evaluate(actor, shell, context)
    local uid = type(actor) == "table" and actor.uid or nil
    local test = uid ~= nil and T.tests[uid] or nil
    if test == nil then return nil end
    local now = (context and context.now) or J.nowMs()
    if test.phase == "walk" and test.walkTo ~= nil and context ~= nil and type(context.startMovement) == "function" then
        local okM, state = pcall(context.startMovement, actor, shell, test.walkTo, "act_test_walk", { timeoutMs = T.walkTimeoutMs, tolerance = T.walkTolerance })
        if okM and state ~= nil then return state end
    end
    if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", "idle_jat") end
    return { kind = "idle", intent = "idle_jat", cooldownUntilMs = now + T.cooldownMs }
end

-- ---------------------------------------------------------------- running a test (on the machine running the NPC)
function T.finish(test, why, shell)
    if T.tests[test.uid] == test then T.tests[test.uid] = nil end
    J.log(string.format("acts test: %s (%s) over: %s", nameOf(test.uid), tostring(test.uid), tostring(why)))
    if shell ~= nil and test.phase ~= "external" then pcall(T.report, test.uid, shell, nil, "test over: " .. tostring(why)) end
end

local function holdUntil(test, now) return test.holdMs ~= nil and now + test.holdMs or nil end

-- One test, a few times a second: the hold running out, the act ending, the walk to the furniture.
function T.step(test, now)
    local shell = J.shellOf(test.uid)
    if shell == nil then return T.finish(test, "not loaded here any more") end
    if test.phase == "external" then
        if now >= (test.holdUntil or 0) then T.tests[test.uid] = nil end
        return
    end
    if J.isMultiplayerClient() and not A.runsHere(test.uid, shell) then
        -- handed to another machine: its act carries on there (Acts' handoff); stopping it here would end it on this copy
        -- only, and the hold is no use where the AI doesn't run
        return T.finish(test, "another machine runs them now", shell)
    end
    if test.phase == "prepose" then
        if now < test.playAt then return end
        local ok, why = A.play(shell, test.act, { uid = test.uid, switchAt = test.switchAt, test = "sit_ground then doze" })
        if not ok then return T.finish(test, "couldn't play " .. tostring(test.act) .. ": " .. tostring(why), shell) end
        test.phase, test.holdUntil = "playing", holdUntil(test, now)
        return
    end
    if test.phase == "alife" then
        local anim = ProjectALife and ProjectALife.Animations
        if now >= (test.holdUntil or 0) then
            if anim ~= nil and type(anim.clear) == "function" then pcall(anim.clear, shell) end
            return T.finish(test, "stopped: hold over (A-Life's " .. tostring(test.preset) .. ")", shell)
        end
        if now >= (test.renewAt or 0) and anim ~= nil and type(anim.apply) == "function" then
            pcall(anim.apply, shell, test.preset)
            test.renewAt = now + T.alifeRenewMs
        end
        return
    end
    if test.phase == "walk" then
        local _, x = J.call(shell, "getX")
        local _, y = J.call(shell, "getY")
        local w = test.walkTo
        local there = tonumber(x) ~= nil and (x - w.x) ^ 2 + (y - w.y) ^ 2 <= T.arrive * T.arrive
        if not there and now < test.walkUntil then return end
        A.cancelAction(test.uid, shell, "jimmy_act_test")   -- (their walk there ends here: it would pull them off)
        local ok, why = A.play(shell, test.act, { uid = test.uid, place = test.place, switchAt = test.switchAt, test = "menu" })
        if not ok then return T.finish(test, "couldn't play " .. tostring(test.act) .. ": " .. tostring(why), shell) end
        J.log(string.format("acts test: %s placed on the %s at %.2f,%.2f facing %s%s", tostring(test.uid), tostring(test.kind),
            test.place.x, test.place.y, tostring(test.place.dir), there and "" or " (the walk there timed out: moved there)"))
        test.phase, test.holdUntil = "playing", holdUntil(test, now)
        return
    end
    if A.current(shell) == nil then
        local e = A.ended[test.uid]
        return T.finish(test, e and e.reason or "the act ended", shell)
    end
    if test.phase == "playing" and test.holdUntil ~= nil and now >= test.holdUntil then
        A.stop(shell, "hold over")
        test.phase = "stopping"
    end
end

function T.tick(now)
    for _, test in pairs(T.tests) do
        local ok, err = pcall(T.step, test, now)
        if not ok then
            J.log("acts test failed: " .. tostring(err))
            if T.tests[test.uid] == test then T.tests[test.uid] = nil end
        end
    end
end

T.starts = { play = true, sitground = true, bed = true, seat = true, bedseat = true, alife = true }
T.alifePresets = { eat = true, drink = true, smoke = true }   -- A-Life's own acts the spike plays as they are (their props show)
T.alifeRenewMs = 6000   -- applied again this often (A-Life ends a looped act at its own timeout: eat 12 s, drink 9 s, smoke 20 s)

-- An "actTest" command, here on the machine running the NPC (or in single player).
function T.run(args, player)
    args = type(args) == "table" and args or {}
    player = player or localPlayer()
    local op = args.op
    if op == "wrap" then
        A.fenceWrap = args.on == true
        J.log("acts: fence wrap " .. (A.fenceWrap and "on" or "off") .. (args.from and (" (" .. tostring(args.from) .. ")") or ""))
        return note(player, A.fenceWrap and "IGUI_ALJ_Acts_WrapOn" or "IGUI_ALJ_Acts_WrapOff")
    end
    if op == "props" then
        A.removePropOnDeath = args.on == true
        J.log("acts: props on death " .. (A.removePropOnDeath and "removed" or "left on the body"))
        return note(player, A.removePropOnDeath and "IGUI_ALJ_Acts_PropsRemoved" or "IGUI_ALJ_Acts_PropsKept")
    end
    local uid = args.uid
    local shell = J.shellOf(uid)
    if shell == nil then
        J.log("acts test: " .. tostring(uid) .. " isn't loaded here")
        return note(player, "IGUI_ALJ_Acts_NoNpc")
    end
    if op == "report" then return T.report(uid, shell, player, "asked for" .. (args.from and (" by " .. tostring(args.from)) or "")) end
    local now = J.nowMs()
    local old = T.tests[uid]
    if op == "stop" then
        if old ~= nil and (old.phase == "walk" or old.phase == "prepose") then T.finish(old, "stopped from the menu") end
        if A.current(shell) ~= nil then
            A.stop(shell, "menu")
            if T.tests[uid] ~= nil then T.tests[uid].phase = "stopping" end
        end
        return note(player, "IGUI_ALJ_Acts_Stopped")
    end
    if not T.starts[op] then return end
    local test = { uid = uid, act = args.act, holdMs = tonumber(args.holdMs), switchAt = tonumber(args.switchAt), startedMs = now,
        from = args.from }
    -- The hold module, and whatever A-Life has them doing ended: while a walk runs A-Life asks no module (the hold would
    -- never start), and its pathfinding takes the body straight out of the bumped state.
    local function take()
        T.ensureModule()
        A.cancelAction(uid, shell, "jimmy_act_test")
    end
    if op == "play" then
        if A.def(args.act) == nil then return refused(player, args.act, "unknown_act") end
        take()
        local ok, why = A.play(shell, args.act, { uid = uid, switchAt = test.switchAt, test = "menu" })
        if not ok then return refused(player, args.act, why) end
        test.phase, test.holdUntil = "playing", holdUntil(test, now)
    elseif op == "sitground" then
        local anim = ProjectALife and ProjectALife.Animations
        if anim == nil or type(anim.apply) ~= "function" then return refused(player, "sit_ground", "no_alife") end
        take()
        pcall(anim.apply, shell, "sit_ground")
        test.phase, test.act, test.playAt = "prepose", "doze", now + T.preposeMs
    elseif op == "alife" then   -- A-Life's own eat / drink / smoke, as it plays them (its props), kept on for the hold
        local anim = ProjectALife and ProjectALife.Animations
        local preset = args.preset
        if not T.alifePresets[preset] then return end
        if anim == nil or type(anim.apply) ~= "function" then return refused(player, preset, "no_alife") end
        take()
        pcall(anim.apply, shell, preset)
        test.phase, test.preset, test.renewAt = "alife", preset, now + T.alifeRenewMs
        test.holdUntil = now + (test.holdMs or 20000)
        J.log(string.format("acts test: %s plays A-Life's own %s", tostring(uid), preset))
    else   -- a bed (lain in), a seat, or a bed's edge (bedseat): where to walk and what to play is J.ActsPlace's
        local kind = op == "seat" and "seat" or "bed"   -- (bedseat: a bed, sat on)
        local f = kind == "bed" and args.bed or args.seat
        local wanted = args.side == "right" and "right" or "left"
        -- (a seat's sit-down: plain, or chaining into a seated activity, args.act: chair_in_read, ...)
        local plan, why, facing = P.plan(op, f, nil, wanted, args.act)
        if plan == nil then
            if why == "no_bed" then return note(player, "IGUI_ALJ_Acts_NoBed") end
            if why == "no_seat" then return note(player, "IGUI_ALJ_Acts_NoSeat") end
            if why == "no_room" then
                J.log(string.format("acts test: the %s at %d,%d (facing %s) has no free tile beside it to get in from (furniture or a wall on every side)",
                    op, math.floor(f.x), math.floor(f.y), tostring(facing)))
                return note(player, "IGUI_ALJ_Acts_NoRoom")
            end
            return
        end
        take()
        local spot, approach, at, side, piece = plan.place, plan.walkTo, plan.at, plan.side, plan.piece
        test.kind, test.place, test.walkTo, test.walkUntil, test.phase = op, spot, approach, now + T.walkMs, "walk"
        test.act = plan.act
        J.log(string.format("acts test: the %s at %d,%d faces %s on this machine%s; %s %s at %.2f,%.2f%s, walking to %.2f,%.2f first%s",
            op, at.x, at.y, plan.facing, J.isMultiplayerClient() and " (the server logs its own beside it)" or
            " (single player: one machine, nothing to compare)", tostring(uid), op == "bed" and "lies" or "sits", spot.x, spot.y,
            op == "bed" and "" or (spot.height and string.format(" (the game's seat, %.2f high)", spot.height) or " (no seating data for it: its tile's middle, not lifted)"),
            approach.x, approach.y,
            kind ~= "bed" and "" or string.format(" (%s beside the %s on the %s%s)", op == "bed" and "its head tile; getting in" or "sitting on its edge",
                piece, side, side ~= wanted and (", the " .. wanted .. " side isn't free") or "")))
    end
    if old ~= nil and old ~= test then T.tests[uid] = nil end
    T.tests[uid] = test
    note(player, "IGUI_ALJ_Acts_Started", nameOf(uid))
end

-- ---------------------------------------------------------------- reports
function T.writeFile()
    if type(getFileWriter) ~= "function" then return false end
    local ok, writer = pcall(getFileWriter, T.fileName, true, false)
    if not ok or writer == nil then return false end
    for _, line in ipairs(T.reportLines) do pcall(function() writer:write(line .. "\n") end) end
    pcall(function() writer:close() end)
    return true
end

function T.report(uid, shell, player, why)
    local now = J.nowMs()
    local lines = { string.format("==== %s (%s), %s, %s, t=%.1f s%s", nameOf(uid), tostring(uid),
        J.isMultiplayerClient() and (A.runsHere(uid, shell) and "MP, this client runs them" or "MP, another client runs them")
            or "single player", tostring(J.username(localPlayer()) or "?"), now / 1000, why and (" - " .. tostring(why)) or "") }
    for _, l in ipairs(A.describe(shell, uid, now)) do lines[#lines + 1] = l end
    local test = T.tests[uid]
    if test ~= nil then
        lines[#lines + 1] = string.format("  test: %s, act %s, %s", tostring(test.phase), tostring(test.act),
            test.holdUntil and string.format("hold %.0f s more", (test.holdUntil - now) / 1000) or "held until stopped")
    end
    lines[#lines + 1] = "  totals: " .. A.metricsLine()
    lines[#lines + 1] = "  recent (every NPC):"
    for i = math.max(1, #A.events - 14), #A.events do lines[#lines + 1] = "    " .. A.events[i] end
    for _, l in ipairs(lines) do
        J.log("acts report: " .. l)
        T.reportLines[#T.reportLines + 1] = l
    end
    while #T.reportLines > T.linesKept do table.remove(T.reportLines, 1) end
    T.writeFile()
    note(player, "IGUI_ALJ_Acts_Reported")
    return lines
end

-- ---------------------------------------------------------------- the menu (the admin's machine)
-- The nearest A-Life NPC standing within radius tiles of the right-clicked square (the squares' moving objects, the way
-- NpcReportMenu looks: no walk over the cell's zombies). { uid, shell, name } or nil.
function T.npcNear(square, radius)
    local okX, x = J.call(square, "getX")
    local okY, y = J.call(square, "getY")
    local _, z = J.call(square, "getZ")
    if not okX or not okY or tonumber(x) == nil or tonumber(y) == nil then return nil end
    local okCell, cell = false, nil
    if type(getCell) == "function" then okCell, cell = pcall(getCell) end
    if not okCell or cell == nil then return nil end
    local best, bestD
    for dx = -radius, radius do
        for dy = -radius, radius do
            local _, sq = J.call(cell, "getGridSquare", x + dx, y + dy, tonumber(z) or 0)
            local _, moving = J.call(sq, "getMovingObjects")
            local _, size = J.call(moving, "size")
            for i = 0, (tonumber(size) or 0) - 1 do
                local _, o = J.call(moving, "get", i)
                local uid = J.shellUid(o)
                local _, dead = J.call(o, "isDead")
                local d = dx * dx + dy * dy
                if uid ~= nil and dead ~= true and (bestD == nil or d < bestD) then best, bestD = { uid = uid, shell = o }, d end
            end
        end
    end
    if best ~= nil then best.name = nameOf(best.uid) end
    return best
end

-- A bed and a seat among what was right-clicked (the clicked objects, else the clicked square's): { bed = {x, y, z},
-- seat = {x, y, z} }, either missing.
function T.clickedFurniture(ctx)
    local found = {}
    local function take(o)
        local kind = o ~= nil and A.furnitureKind(o) or nil
        if kind == nil or found[kind] ~= nil then return end
        local _, sq = J.call(o, "getSquare")
        local _, x = J.call(sq, "getX")
        local _, y = J.call(sq, "getY")
        local _, z = J.call(sq, "getZ")
        if tonumber(x) ~= nil and tonumber(y) ~= nil then found[kind] = { x = x, y = y, z = J.floorOf(z) } end
    end
    for _, o in ipairs(type(ctx.worldObjects) == "table" and ctx.worldObjects or {}) do take(o) end
    for _, kind in ipairs({ "bed", "seat" }) do
        if found[kind] == nil and ctx.square ~= nil then take(A.furnitureOn(ctx.square, kind)) end
    end
    return found
end

function T.send(player, args)
    J.Menu.run(player, "actTest", args)
end

local function holdMenu(parent, option, player, base)
    local sub = ISContextMenu:getNew(parent)
    parent:addSubMenu(option, sub)
    for _, h in ipairs(T.holds) do
        sub:addOption(J.t(h.key), player, function(p)
            local args = {}
            for k, v in pairs(base) do args[k] = v end
            args.holdMs = h.ms
            T.send(p, args)
        end)
    end
end

function T.fill(ctx)
    local debug = ctx.debug()
    if debug == nil then return end
    local root = debug:addOption(J.t("ContextMenu_ALJ_Acts_Menu"))
    local menu = ISContextMenu:getNew(debug)
    debug:addSubMenu(root, menu)
    local player = ctx.player
    local npc = T.npcNear(ctx.square, T.clickRadius)
    if npc ~= nil then T.lastNpc = { uid = npc.uid, name = npc.name } else npc = T.lastNpc end   -- (a bed away from them)
    if npc == nil then
        local none = menu:addOption(J.t("ContextMenu_ALJ_Acts_NoNpcNear", T.clickRadius))
        none.notAvailable = true
    else
        local playOption = menu:addOption(J.t("ContextMenu_ALJ_Acts_PlayOn", npc.name))
        local plays = ISContextMenu:getNew(menu)
        menu:addSubMenu(playOption, plays)
        for _, e in ipairs(T.playActs) do
            local option = plays:addOption(J.t(e.key))
            holdMenu(plays, option, player, { op = e.op or "play", act = e.act, uid = npc.uid, switchAt = e.near and T.switchNear or nil })
        end
        local furniture = T.clickedFurniture(ctx)
        local bed, seat = furniture.bed, furniture.seat
        if bed ~= nil then
            local bedOption = menu:addOption(J.t("ContextMenu_ALJ_Acts_Bed", npc.name))
            local beds = ISContextMenu:getNew(menu)
            menu:addSubMenu(bedOption, beds)
            for _, side in ipairs({ { "left", "ContextMenu_ALJ_Acts_BedLeft" }, { "right", "ContextMenu_ALJ_Acts_BedRight" } }) do
                local option = beds:addOption(J.t(side[2]))
                holdMenu(beds, option, player, { op = "bed", uid = npc.uid, side = side[1], bed = { x = bed.x, y = bed.y, z = bed.z } })
            end
        end
        if seat ~= nil then
            local seatOption = menu:addOption(J.t("ContextMenu_ALJ_Acts_Seat", npc.name))
            local seats = ISContextMenu:getNew(menu)
            menu:addSubMenu(seatOption, seats)
            local option = seats:addOption(J.t("ContextMenu_ALJ_Acts_Chair"))
            holdMenu(seats, option, player, { op = "seat", uid = npc.uid, seat = { x = seat.x, y = seat.y, z = seat.z } })
        end
        if T.tour == nil then
            menu:addOption(J.t("ContextMenu_ALJ_Acts_Tour", npc.name, T.tourMinutes()), player, function(p) T.startTour(p, npc) end)
        else
            menu:addOption(J.t("ContextMenu_ALJ_Acts_TourStop"), player, function() T.endTour("stopped") end)
        end
        menu:addOption(J.t("ContextMenu_ALJ_Acts_Stop", npc.name), player, function(p) T.send(p, { op = "stop", uid = npc.uid }) end)
        menu:addOption(J.t("ContextMenu_ALJ_Acts_Report", npc.name), player, function(p)
            -- (MP: this client's view too, when another client runs them)
            local shell = J.isMultiplayerClient() and (npc.shell or J.shellOf(npc.uid)) or nil
            if shell ~= nil and not A.runsHere(npc.uid, shell) then pcall(T.report, npc.uid, shell, p, "this client's view") end
            T.send(p, { op = "report", uid = npc.uid })
        end)
    end
    local uid = npc and npc.uid or nil
    menu:addOption(J.t(A.fenceWrap and "ContextMenu_ALJ_Acts_WrapOn" or "ContextMenu_ALJ_Acts_WrapOff"), player, function(p)
        local on = not A.fenceWrap
        A.fenceWrap = on   -- (here too: the label; the machine running the NPC is the one that counts)
        if J.isMultiplayerClient() and uid ~= nil then T.send(p, { op = "wrap", on = on, uid = uid }) else T.run({ op = "wrap", on = on }, p) end
    end)
    menu:addOption(J.t(A.removePropOnDeath and "ContextMenu_ALJ_Acts_PropsRemoved" or "ContextMenu_ALJ_Acts_PropsKept"), player, function(p)
        local on = not A.removePropOnDeath
        A.removePropOnDeath = on
        if J.isMultiplayerClient() and uid ~= nil then T.send(p, { op = "props", on = on, uid = uid }) else T.run({ op = "props", on = on }, p) end
    end)
end

-- ---------------------------------------------------------------- the run-through
-- The user (2026-09-29): "make an NPC run through a full run-through of each test, show what anim its supposed to do above
-- my head, and ill watch ... and find beds, couches, chairs". Then (2026-09-30), the standing tests passed: "shorten the
-- anim tests to just bed, sitting while doing other anims? Sitting on bed too". The beds, a bed's edge, the seated
-- activities in a chair and eating on the floor, on the NPC picked, a note over your head saying what should be happening,
-- the log's "acts tour" lines, and a report at the end. Started from the spike menu; it only sends the menu's own commands.
T.tourRadius = 20      -- beds and seats within this many tiles of the NPC, on their floor
T.tourBeds = 2         -- beds lain in (each from both sides): a single and a double when there are two
T.tourNoteMs = 4000    -- the note over your head is written again this often
T.tourGapMs = 3000     -- between tests
T.tourWalkMs = 25000   -- a bed or seat test waits this much longer (the walk there)
T.tourAgainMs = 6000   -- ... or this, at the seat the test before used (they stand up beside it: the sit-down and stand-up)
T.tourSeatedMs = 20000 -- each seated activity is held this long
-- What the run-through tries. The tenth run did only the beds (the user, 2026-09-30, after the seats looked right: "Just
-- laying in bed left. Make sure thats all thats left in next test"); daily-life S2 moved the placement to J.ActsPlace, so
-- every part is on again for its one run-through: the bed's edge, the seated activities and the floor go through the moved
-- code too (daily-life §8, S2). Switch a part off here once it's watched.
T.tourParts = { beds = true, bedEdge = true, seats = true, floor = true }
T.tourSeated = {       -- the seated activities, in this order: { key (IGUI_ALJ_Acts_Tour_Seat<key>), the act that sits down into it }
    { "Read", "chair_in_read" }, { "Smoke", "chair_in_smoke" }, { "EatChips", "chair_in_eat_chips" },
    { "EatCan", "chair_in_eat_can" }, { "Drink", "chair_in_drink" },
}

local function seatKind(object)
    local _, props = J.call(object, "getProperties")
    local _, name = J.call(props, "get", "CustomName")
    local _, group = J.call(props, "get", "GroupName")
    local l = string.lower(tostring(name or "") .. " " .. tostring(group or ""))
    if string.find(l, "sofa", 1, true) or string.find(l, "couch", 1, true) then return "couch" end
    return "chair"
end

-- Beds and seats around the NPC (their floor, within T.tourRadius), nearest first: up to T.tourBeds beds (a bed is
-- several tiles: a tile within 2 of one already picked is the same bed) and one seat of each kind (chair, couch).
-- { beds = { {x, y, z} }, seats = { {x, y, z, kind} } }.
function T.findFurniture(npc)
    local shell = npc.shell or J.shellOf(npc.uid)
    local _, px = J.call(shell, "getX")
    local _, py = J.call(shell, "getY")
    local _, pz = J.call(shell, "getZ")
    local okCell, cell = pcall(getCell)
    if not tonumber(px) or not okCell or cell == nil then return { beds = {}, seats = {} } end
    local x0, y0, z = math.floor(px), math.floor(py), J.floorOf(pz)
    local beds, seats = {}, {}
    for dx = -T.tourRadius, T.tourRadius do
        for dy = -T.tourRadius, T.tourRadius do
            local _, sq = J.call(cell, "getGridSquare", x0 + dx, y0 + dy, z)
            if sq ~= nil then
                local d = dx * dx + dy * dy
                if A.furnitureOn(sq, "bed") ~= nil then beds[#beds + 1] = { x = x0 + dx, y = y0 + dy, z = z, d = d } end
                local seat = A.furnitureOn(sq, "seat")
                if seat ~= nil then seats[#seats + 1] = { x = x0 + dx, y = y0 + dy, z = z, d = d, kind = seatKind(seat) } end
            end
        end
    end
    local function nearest(a, b)   -- (a full order: Kahlua's sort isn't stable)
        if a.d ~= b.d then return a.d < b.d end
        if a.x ~= b.x then return a.x < b.x end
        return a.y < b.y
    end
    table.sort(beds, nearest)
    table.sort(seats, nearest)
    local out = { beds = {}, seats = {}, blocked = 0 }
    for _, b in ipairs(beds) do
        local same = false
        for _, p in ipairs(out.beds) do if math.abs(p.x - b.x) <= 2 and math.abs(p.y - b.y) <= 2 then same = true end end
        -- (only a bed with a free tile beside it: the second run's bed had furniture or a wall on all four and was refused)
        local facing = A.facingAt and A.facingAt(b.x, b.y, b.z, "bed") or nil
        local free = P.bedApproach(b.x, b.y, b.z, facing or "S", "left") ~= nil
        if not same and not free then out.blocked = out.blocked + 1 end
        if not same and free and #out.beds < T.tourBeds then out.beds[#out.beds + 1] = { x = b.x, y = b.y, z = b.z } end
    end
    local kinds = {}
    for _, s in ipairs(seats) do
        if not kinds[s.kind] then kinds[s.kind] = true out.seats[#out.seats + 1] = { x = s.x, y = s.y, z = s.z, kind = s.kind } end
    end
    return out
end

-- The tests for the furniture found: each bed lain in, the first bed's edge sat on, the seated activities in one seat
-- (a chair when there is one: the couch is still to be retested), eating on the floor. key: IGUI_ALJ_Acts_Tour_<key>;
-- args: the menu's command.
function T.tourSteps(furniture)
    local steps = {}
    local function add(step) steps[#steps + 1] = step end
    local beds, seats = furniture.beds or {}, furniture.seats or {}
    local parts = T.tourParts
    if parts.beds then
        for i, b in ipairs(beds) do
            for _, side in ipairs({ "left", "right" }) do
                add({ id = "bed" .. i .. "_" .. side, key = side == "left" and "BedLeft" or "BedRight", n = i, holdMs = 30000, extraMs = T.tourWalkMs,
                    args = { op = "bed", side = side, bed = { x = b.x, y = b.y, z = b.z } } })
            end
        end
        if #beds == 0 then add({ id = "no_bed", key = "NoBed", skip = true }) end
    end
    if parts.bedEdge and #beds > 0 then
        local b = beds[1]
        add({ id = "bed_edge", key = "BedEdge", holdMs = 20000, extraMs = T.tourWalkMs,
            args = { op = "bedseat", side = "left", bed = { x = b.x, y = b.y, z = b.z } } })
    end
    if parts.seats then
        local seat = seats[1]
        for _, s in ipairs(seats) do if s.kind == "chair" then seat = s break end end
        if seat == nil then add({ id = "no_seat", key = "NoSeat", skip = true })
        else
            for i, e in ipairs(T.tourSeated) do
                add({ id = "seat_" .. string.lower(e[1]), key = "Seat" .. e[1], holdMs = T.tourSeatedMs,
                    extraMs = i == 1 and T.tourWalkMs or T.tourAgainMs, args = { op = "seat", act = e[2], seat = { x = seat.x, y = seat.y, z = seat.z } } })
            end
        end
    end
    if parts.floor then add({ id = "floor_eat", key = "FloorEat", args = { op = "play", act = "sit_down_eat" }, holdMs = 20000 }) end
    return steps
end

function T.tourMinutes()
    local ms = 0
    local b, c = { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 0, kind = "chair" }
    for _, step in ipairs(T.tourSteps({ beds = { b, b }, seats = { c } })) do   -- (as long as it can get: two beds and a seat)
        ms = ms + (step.holdMs or 0) + (step.extraMs or 0) + T.tourGapMs
    end
    return math.ceil(ms / 60000)
end

local function setWrap(player, on, uid)
    if J.isMultiplayerClient() and uid ~= nil then T.send(player, { op = "wrap", on = on, uid = uid }) else T.run({ op = "wrap", on = on }, player) end
end

function T.startTour(player, npc)
    if T.tour ~= nil then return note(player, "IGUI_ALJ_Acts_Tour_Busy") end
    local furniture = T.findFurniture(npc)
    T.tour = { player = player, npc = npc, steps = T.tourSteps(furniture), i = 0, nextMs = 0, noteMs = 0 }
    local seats = {}
    for _, s in ipairs(furniture.seats) do seats[#seats + 1] = s.kind .. " " .. s.x .. "," .. s.y end
    J.log(string.format("acts tour: %s (%s), %d tests; beds %d (%d more with nowhere beside them to get in from), seats: %s", tostring(npc.name),
        tostring(npc.uid), #T.tour.steps, #furniture.beds, furniture.blocked or 0, #seats > 0 and table.concat(seats, ", ") or "none"))
    return true
end

function T.endTour(why)
    local t = T.tour
    if t == nil then return false end
    T.tour = nil
    if why ~= "done" then T.send(t.player, { op = "stop", uid = t.npc.uid }) end
    if A.fenceWrap ~= true then setWrap(t.player, true, t.npc.uid) end
    T.send(t.player, { op = "report", uid = t.npc.uid })
    note(t.player, why == "done" and "IGUI_ALJ_Acts_Tour_Done" or "IGUI_ALJ_Acts_Tour_Stopped")
    J.log("acts tour: " .. tostring(why) .. " after test " .. t.i .. " of " .. #t.steps)
    return true
end

function T.tourTick(now)
    local t = T.tour
    if t == nil then return end
    if now >= t.nextMs then
        t.i = t.i + 1
        local step = t.steps[t.i]
        if step == nil then return T.endTour("done") end
        t.stepMs, t.noteMs = now, 0
        if step.wrap ~= nil then setWrap(t.player, step.wrap, t.npc.uid) end
        if not step.skip then
            local args = { uid = t.npc.uid, holdMs = step.holdMs }
            for k, v in pairs(step.args) do args[k] = v end
            T.send(t.player, args)
        end
        t.nextMs = now + (step.skip and 5000 or ((step.holdMs or 0) + (step.extraMs or 0) + T.tourGapMs))
        J.log(string.format("acts tour: test %d of %d: %s", t.i, #t.steps, step.id))
    end
    local step = t.steps[t.i]
    if step == nil then return end
    if now >= t.noteMs then
        t.noteMs = now + T.tourNoteMs
        J.call(t.player, "setHaloNote", J.t("IGUI_ALJ_Acts_Tour_Step", t.i, #t.steps,
            J.t("IGUI_ALJ_Acts_Tour_" .. step.key, tostring(t.npc.name), tostring(step.n or ""))), 200, 220, 120, 300)
    end
end

J.Menu.provide(97, function(ctx) T.fill(ctx) end)

if Events ~= nil then
    if Events.OnTick then
        Events.OnTick.Add(function()
            if J.isEmpty(T.tests) and T.tour == nil then return end
            local now = J.nowMs()
            if now < T.nextTickMs then return end
            T.nextTickMs = now + T.tickMs
            if not J.isEmpty(T.tests) then T.tick(now) end
            if T.tour ~= nil then
                local ok, err = pcall(T.tourTick, now)
                if not ok then J.log("acts tour failed: " .. tostring(err)) T.tour = nil end
            end
        end)
    end
    if Events.OnServerCommand then
        Events.OnServerCommand.Add(function(module, command, args)
            if module ~= J.MODULE or command ~= "actTest" then return end
            local ok, err = pcall(T.run, args, localPlayer())
            if not ok then J.log("acts test failed: " .. tostring(err)) end
        end)
    end
end

return T
