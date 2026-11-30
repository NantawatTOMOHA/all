ProjectALife = ProjectALife or {}

local Mark = {
    settings = {
        holdMs = 20000,
        crewTiles = 25,
        walkTiles = 25,
        leaveTiles = 45,
        tickMs = 200,
        seeMs = 500,
        noteGapMs = 250,
        maxMarks = 64,
        awayDot = -0.3,
        walkClasses = { rifle = true, handgun = true },
    },
    marks = {},
    count = 0,
    lastNote = {},
    nextTickAtMs = 0,
    metrics = { noted = 0, members = 0, refreshed = 0, skipped = 0, cleared = 0, walks = 0, aimKept = 0,
        faced = 0, seen = 0, idleHolds = 0, ends = {} },
}
ProjectALife.ThreatMark = Mark

Mark.row = "react_threat_mark"

function Mark.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(Mark.row) == true
end

function Mark.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Mark.xy(body)
    if body == nil or type(body.getX) ~= "function" or type(body.getY) ~= "function" then return nil end
    local z = 0
    if type(body.getZ) == "function" then z = body:getZ() end
    return body:getX(), body:getY(), z
end

function Mark.alive(body)
    if body == nil then return false end
    if type(body.isDead) ~= "function" then return true end
    return body:isDead() ~= true
end

function Mark.dataOf(body)
    if body == nil or type(body.getModData) ~= "function" then return nil end
    local data = body:getModData()
    if type(data) ~= "table" then return nil end
    return data
end

function Mark.uidOf(body)
    local data = Mark.dataOf(body)
    local uid = data ~= nil and data.ProjectALifeUID or nil
    if type(uid) == "string" and uid ~= "" then return uid end
    return nil
end

function Mark.recordOf(uid)
    local registry = ProjectALife.ActorRegistry
    if uid == nil or registry == nil then return nil end
    if type(registry.read) == "function" then return registry.read(uid) end
    if type(registry.peek) == "function" then return registry.peek(uid) end
    return nil
end

function Mark.isPlayer(body)
    return body ~= nil and type(instanceof) == "function" and instanceof(body, "IsoPlayer") == true
end

function Mark.crewKey(record)
    local act = ProjectALife.HostileAct
    local key = act ~= nil and type(act.groupKeyOf) == "function" and act.groupKeyOf(record) or nil
    if key ~= nil then return key end
    return "u:" .. tostring(type(record) == "table" and record.uid or "?")
end

function Mark.shooterOk(shooter, victim)
    if shooter == nil or not Mark.alive(shooter) or Mark.xy(shooter) == nil then return false end
    if Mark.isPlayer(shooter) then return true end
    local uid = Mark.uidOf(shooter)
    if uid == nil or uid == victim.uid then return false end
    local record = Mark.recordOf(uid)
    if type(record) ~= "table" then return true end
    return Mark.crewKey(record) ~= Mark.crewKey(victim)
end

function Mark.skipMember(record, shell)
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.companion ~= nil or type(memory.guest) == "table" or type(memory.visit) == "table" then return true end
    local data = Mark.dataOf(shell)
    return data ~= nil and data.ProjectALifeCompanion == true
end

function Mark.note(shooter, victim, victimShell, now, kind)
    if not Mark.on() or type(victim) ~= "table" or victim.uid == nil then return 0 end
    if not Mark.shooterOk(shooter, victim) then return 0 end
    local act = ProjectALife.HostileAct
    if act == nil or type(act.crewOf) ~= "function" then return 0 end
    now = tonumber(now) or Mark.now()
    local s = Mark.settings
    local crew = Mark.crewKey(victim)
    local last = Mark.lastNote[crew]
    if last ~= nil and last.shooter == shooter and now >= last.atMs and now - last.atMs < s.noteGapMs then
        Mark.metrics.skipped = Mark.metrics.skipped + 1
        return 0
    end
    Mark.lastNote[crew] = { shooter = shooter, atMs = now }
    local px, py, pz = Mark.xy(shooter)
    local vx, vy = Mark.xy(victimShell)
    if vx == nil then vx, vy = px, py end
    local reach = s.crewTiles * s.crewTiles
    local members = act.crewOf(victim, victimShell or shooter)
    local count = 0
    for index = 1, #members do
        local member = members[index]
        local shell = member.shell
        local record = member.record
        local mx, my = Mark.xy(shell)
        local isVictim = type(record) == "table" and record.uid == victim.uid
        if mx ~= nil and type(record) == "table" and shell ~= shooter and Mark.alive(shell)
                and not (isVictim and kind == "kill")
                and ((mx - vx) ^ 2 + (my - vy) ^ 2 <= reach or (mx - px) ^ 2 + (my - py) ^ 2 <= reach)
                and not Mark.skipMember(record, shell) then
            if Mark.set(shell, record.uid, shooter, px, py, pz, now) then count = count + 1 end
        end
    end
    if count > 0 then
        Mark.metrics.noted = Mark.metrics.noted + 1
        Mark.metrics.members = Mark.metrics.members + count
    end
    return count
end

function Mark.set(shell, uid, shooter, x, y, z, now)
    local s = Mark.settings
    local mark = Mark.marks[shell]
    if mark == nil then
        if Mark.count >= s.maxMarks then return false end
        mark = {}
        Mark.marks[shell] = mark
        Mark.count = Mark.count + 1
    else
        Mark.metrics.refreshed = Mark.metrics.refreshed + 1
    end
    mark.uid, mark.shooter, mark.x, mark.y, mark.z = uid, shooter, x, y, z
    mark.untilMs, mark.seeAtMs, mark.proxy = now + s.holdMs, now + s.seeMs, nil
    local data = Mark.dataOf(shell)
    if data ~= nil then
        data.ProjectALifeThreatKnownX, data.ProjectALifeThreatKnownY = x, y
        data.ProjectALifeThreatKnownZ, data.ProjectALifeThreatKnownUntilMs = z, mark.untilMs
    end
    if Mark.holds(shell, now) then Mark.apply(shell, mark, now) end
    Mark.relay(shell, uid, shooter, x, y, z)
    local movement = ProjectALife.Movement
    if movement ~= nil and type(movement.refreshPace) == "function" then pcall(movement.refreshPace, shell) end
    return true
end

function Mark.clear(shell, reason)
    local mark = Mark.marks[shell]
    if mark == nil then return false end
    Mark.marks[shell] = nil
    Mark.count = math.max(0, Mark.count - 1)
    Mark.metrics.cleared = Mark.metrics.cleared + 1
    reason = tostring(reason or "cleared")
    Mark.metrics.ends[reason] = (Mark.metrics.ends[reason] or 0) + 1
    local data = Mark.dataOf(shell)
    if data == nil then return true end
    data.ProjectALifeThreatKnownX, data.ProjectALifeThreatKnownY = nil, nil
    data.ProjectALifeThreatKnownZ, data.ProjectALifeThreatKnownUntilMs = nil, nil
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.setAimWalk) ~= "function" or not Mark.combatIdle(data) then return true end
    local held = type(combat.aimHoldUntilMs) == "table" and tonumber(combat.aimHoldUntilMs[shell]) or nil
    if held ~= nil and held > Mark.now() then return true end
    pcall(combat.setAimWalk, shell, false, "threat_clear")
    return true
end

function Mark.clearAll(reason)
    local list = {}
    for shell in pairs(Mark.marks) do list[#list + 1] = shell end
    for index = 1, #list do Mark.clear(list[index], reason) end
end

function Mark.endReason(mark, shell, now)
    if now >= mark.untilMs then return "expired" end
    if not Mark.alive(shell) then return "self_dead" end
    local shooter = mark.shooter
    if shooter == nil or not Mark.alive(shooter) then return "died" end
    if type(shooter.getCurrentSquare) == "function" and shooter:getCurrentSquare() == nil then return "lost" end
    local sx, sy = Mark.xy(shooter)
    local mx, my = Mark.xy(shell)
    if sx == nil or mx == nil then return "lost" end
    local leave = Mark.settings.leaveTiles
    if (sx - mx) ^ 2 + (sy - my) ^ 2 > leave * leave then return "left" end
    return nil
end

function Mark.markOf(shell, now)
    if Mark.count <= 0 or shell == nil then return nil end
    local mark = Mark.marks[shell]
    if mark == nil then return nil end
    now = tonumber(now) or Mark.now()
    local why = Mark.endReason(mark, shell, now)
    if why ~= nil then
        Mark.clear(shell, why)
        return nil
    end
    return mark
end

function Mark.holds(shell, now)
    local mark = Mark.markOf(shell, now)
    if mark == nil then return false end
    local x, y = Mark.xy(shell)
    if x == nil then return false end
    local reach = Mark.settings.walkTiles
    return (x - mark.x) ^ 2 + (y - mark.y) ^ 2 <= reach * reach
end

function Mark.movingAway(shell, mark)
    if type(shell.getPathFindBehavior2) ~= "function" then return false end
    local behavior = shell:getPathFindBehavior2()
    if behavior == nil or type(behavior.getTargetX) ~= "function" then return false end
    local x, y = Mark.xy(shell)
    local mx, my = behavior:getTargetX() - x, behavior:getTargetY() - y
    local fx, fy = mark.x - x, mark.y - y
    local ml, fl = math.sqrt(mx * mx + my * my), math.sqrt(fx * fx + fy * fy)
    if ml < 1 or fl < 0.5 then return false end
    return (mx * fx + my * fy) / (ml * fl) < Mark.settings.awayDot
end

function Mark.holdsWalk(shell, data, now)
    if Mark.count <= 0 or type(data) ~= "table" then return false end
    if Mark.settings.walkClasses[tostring(data.ProjectALifeWeaponClass or "")] ~= true then return false end
    if data.ProjectALifeCompanion == true or not Mark.holds(shell, now) then return false end
    local ok, away = pcall(Mark.movingAway, shell, Mark.marks[shell])
    if ok and away == true then return false end
    Mark.metrics.walks = Mark.metrics.walks + 1
    return true
end

function Mark.idleDanger(shell, now)
    if not Mark.holds(shell, now) then return nil end
    local mark = Mark.marks[shell]
    Mark.metrics.idleHolds = Mark.metrics.idleHolds + 1
    return mark.x, mark.y
end

function Mark.combatIdle(data)
    local phase = tostring(data.ProjectALifeCombatPhase or "idle")
    return phase == "idle" or phase == "" or phase == "aborted"
end

function Mark.posed(shell)
    local animations = ProjectALife.Animations
    if animations ~= nil then
        if type(animations.bodyDown) == "function" and animations.bodyDown(shell) then return true end
        local current = type(animations.current) == "table" and animations.current[shell] or nil
        if current ~= nil and current ~= "normal" then return true end
    end
    local lean = ProjectALife.CombatLean
    return lean ~= nil and type(lean.active) == "function" and lean.active(shell) == true
end

function Mark.apply(shell, mark, now)
    local data = Mark.dataOf(shell)
    if data == nil or not Mark.combatIdle(data) then return false end
    local combat = ProjectALife.Combat
    if data.ProjectALifeAimWalk ~= true and combat ~= nil and type(combat.setAimWalk) == "function" then
        combat.setAimWalk(shell, true, "threat_mark")
        Mark.metrics.aimKept = Mark.metrics.aimKept + 1
    end
    if tonumber(data.ProjectALifeAimAtX) == nil or tonumber(data.ProjectALifeAimAtY) == nil then
        data.ProjectALifeAimAtX, data.ProjectALifeAimAtY = mark.x, mark.y
    end
    if data.ProjectALifePathActive == true or Mark.posed(shell) then return true end
    local fence = ProjectALife.AIFence
    if fence == nil or type(fence.faceAimPoint) ~= "function" then return true end
    if type(fence.drivesBody) == "function" and fence.drivesBody(shell) ~= true then return true end
    fence.faceAimPoint(shell, tonumber(data.ProjectALifeAimAtX), tonumber(data.ProjectALifeAimAtY), now)
    Mark.metrics.faced = Mark.metrics.faced + 1
    return true
end

function Mark.step(shell, now)
    local mark = Mark.markOf(shell, now)
    if mark == nil then return end
    if now >= (mark.seeAtMs or 0) then
        mark.seeAtMs = now + Mark.settings.seeMs
        local act = ProjectALife.HostileAct
        if mark.proxy ~= true and act ~= nil and type(act.sees) == "function" and act.sees(shell, mark.shooter) then
            local x, y, z = Mark.xy(mark.shooter)
            if x ~= nil then
                mark.x, mark.y, mark.z = x, y, z
                Mark.metrics.seen = Mark.metrics.seen + 1
            end
        end
    end
    if Mark.holds(shell, now) then Mark.apply(shell, mark, now) end
end

function Mark.tick(now)
    if Mark.count <= 0 then return 0 end
    now = tonumber(now) or Mark.now()
    if now < Mark.nextTickAtMs then return 0 end
    Mark.nextTickAtMs = now + Mark.settings.tickMs
    if not Mark.on() then
        Mark.clearAll("row_off")
        return 0
    end
    local list = {}
    for shell in pairs(Mark.marks) do list[#list + 1] = shell end
    for index = 1, #list do pcall(Mark.step, list[index], now) end
    return #list
end

function Mark.onTick()
    Mark.tick(Mark.now())
end

function Mark.noteHit(attacker, target, now)
    if attacker == nil or target == nil or not Mark.on() then return 0 end
    local record = Mark.recordOf(Mark.uidOf(target))
    if type(record) ~= "table" then return 0 end
    return Mark.note(attacker, record, target, now, "hit")
end

function Mark.noteKill(killer, actor, shell, now)
    if shell ~= nil then Mark.clear(shell, "self_dead") end
    if killer == nil or type(actor) ~= "table" or not Mark.on() then return 0 end
    return Mark.note(killer, actor, shell, now, "kill")
end

function Mark.relay(shell, uid, shooter, x, y, z)
    if type(isServer) ~= "function" or isServer() ~= true or type(sendServerCommand) ~= "function" then return false end
    local executor = ProjectALife.Executor
    if executor == nil or type(executor.engineOwner) ~= "function" then return false end
    if type(executor.serverDelegates) == "function" and executor.serverDelegates() ~= true then return false end
    local ok, owner = pcall(executor.engineOwner, shell)
    if not ok or owner == nil then return false end
    local args = { uid = uid, x = x, y = y, z = z }
    if Mark.isPlayer(shooter) and type(shooter.getOnlineID) == "function" then args.shooterId = shooter:getOnlineID() end
    sendServerCommand(owner, "ProjectALife", "threatMark", args)
    Mark.metrics.relayed = (Mark.metrics.relayed or 0) + 1
    return true
end

function Mark.point(x, y, z)
    return { getX = function() return x end, getY = function() return y end, getZ = function() return z end }
end

function Mark.receive(args, now)
    if type(args) ~= "table" or type(args.uid) ~= "string" or not Mark.on() then return false end
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z) or 0
    if x == nil or y == nil then return false end
    local executor = ProjectALife.Executor
    local entry = executor ~= nil and type(executor.executed) == "table" and executor.executed[args.uid] or nil
    local shell = entry ~= nil and entry.shell or nil
    if shell == nil or not Mark.alive(shell) then return false end
    local shooter, proxy = nil, false
    if args.shooterId ~= nil and type(getPlayerByOnlineID) == "function" then
        local ok, found = pcall(getPlayerByOnlineID, args.shooterId)
        if ok then shooter = found end
    end
    if shooter == nil then shooter, proxy = Mark.point(x, y, z), true end
    now = tonumber(now) or Mark.now()
    if not Mark.set(shell, args.uid, shooter, x, y, z, now) then return false end
    if proxy then Mark.marks[shell].proxy = true end
    Mark.metrics.received = (Mark.metrics.received or 0) + 1
    return true
end

function Mark.onServerCommand(module, command, args)
    if module ~= "ProjectALife" or command ~= "threatMark" then return end
    Mark.receive(args, Mark.now())
end

function Mark.reset()
    Mark.marks, Mark.count, Mark.lastNote, Mark.nextTickAtMs = {}, 0, {}, 0
end

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    Events.OnTick.Add(Mark.onTick)
end
if type(Events) == "table" and Events.OnServerCommand ~= nil and type(Events.OnServerCommand.Add) == "function" then
    Events.OnServerCommand.Add(Mark.onServerCommand)
end

return Mark
