require "ProjectALife/Driving/ALifeCarFire"
require "ProjectALife/Driving/ALifeCarFirePresentation"
require "ProjectALife/Behaviours/ALifeVehicleRules"

ProjectALife = ProjectALife or {}

local Fire = ProjectALife.CarFire

local S = {
    adapters = {}, defaults = {}, cars = {}, nextPruneMs = 0,
    cadence = setmetatable({}, { __mode = "k" }), aiming = setmetatable({}, { __mode = "k" }),
    alerting = setmetatable({}, { __mode = "k" }),
    reloads = setmetatable({}, { __mode = "kv" }),
    settings = { pruneMs = 30000, staleMs = 60000 },
    metrics = { beats = 0, rounds = 0, hits = 0, misses = 0, refused = 0, refusedBy = {}, reloads = 0, dry = 0, windows = 0, held = 0, heldBy = {} },
}
ProjectALife.CarFireServer = S

function S.keys(map)
    local out = {}
    for key in pairs(map) do out[#out + 1] = key end
    return out
end

function S.reset()
    for _, shell in ipairs(S.keys(S.alerting)) do S.clearAlert(shell, S.alerting[shell], S.now(), true) end
    S.cars, S.nextPruneMs = {}, 0
    S.cadence, S.aiming = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
    S.reloads = setmetatable({}, { __mode = "kv" })
    S.metrics = { beats = 0, rounds = 0, hits = 0, misses = 0, refused = 0, refusedBy = {}, reloads = 0, dry = 0, windows = 0, held = 0, heldBy = {} }
end

function S.use(name, ...)
    local adapter = S.adapters[name]
    if type(adapter) == "function" then return adapter(...) end
    local default = S.defaults[name]
    if type(default) == "function" then return default(...) end
    return nil
end

function S.count(bucket, reason)
    local by = S.metrics[bucket]
    by[reason] = (by[reason] or 0) + 1
end

function S.defaults.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function S.defaults.mode()
    return Fire.mode()
end

function S.defaults.roll()
    if type(ZombRand) == "function" then return ZombRand(10000) / 10000 end
    return 0.5
end

function S.defaults.pose(car)
    local server = ProjectALife.CarActionServer
    if car == nil or server == nil then return nil end
    local x, y = server.xy(car)
    local heading = server.heading(car)
    if x == nil or heading == nil then return nil end
    return { x = x, y = y, heading = heading, kmh = math.abs(tonumber(server.speedKmh(car)) or 0) }
end

function S.defaults.seatSide(car, seat)
    local server = ProjectALife.CarActionServer
    if server == nil then return nil end
    return server.seatSideName(car, seat)
end

function S.defaults.windowOpen(car, seat)
    local rules = ProjectALife.VehicleRules
    return rules ~= nil and rules.openingAt(car, seat) == true
end

function S.defaults.openWindow(car, seat)
    if type(car.getPassengerDoor) ~= "function" then return false end
    local door = car:getPassengerDoor(seat)
    local part = door ~= nil and door:getChildWindow() or nil
    local window = part ~= nil and part:getWindow() or nil
    if window == nil or window:isDestroyed() then return false end
    if not window:isOpen() then window:setOpen(true) end
    if type(car.transmitPartWindow) == "function" then car:transmitPartWindow(part) end
    return true
end

function S.defaults.bodyXY(shell)
    return shell:getX(), shell:getY()
end

function S.defaults.weapon(shell)
    local weapons = ProjectALife.Weapons
    if weapons == nil then return nil end
    return weapons.current(shell)
end

function S.defaults.info(weapon)
    if type(weapon.isRanged) ~= "function" then return { ranged = false } end
    return { ranged = weapon:isRanged() == true, twoHand = weapon:isTwoHandWeapon() == true, maxRange = tonumber(weapon:getMaxRange()) }
end

function S.defaults.reachOf(shell, weapon)
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.maximumRange) ~= "function" then return nil end
    return tonumber(combat.maximumRange(weapon, shell))
end

function S.defaults.ammo(shell, weapon)
    local magazines = ProjectALife.MagazineState
    if magazines == nil then return 1 end
    if magazines.isInfinite(shell) then return 99 end
    return magazines.current(weapon)
end

function S.defaults.interval(weapon)
    local weapons = ProjectALife.Weapons
    local ms = weapons ~= nil and type(weapons.fireIntervalMs) == "function" and tonumber(weapons.fireIntervalMs(weapon)) or nil
    return math.max(Fire.settings.shotMinMs, ms or 0)
end

function S.defaults.beginReload(shell, weapon)
    local weapons = ProjectALife.Weapons
    if weapons == nil then return nil end
    return (weapons.beginReload(shell, weapon))
end

function S.defaults.commitReload(transaction)
    local magazines = ProjectALife.MagazineState
    if magazines == nil then return false end
    return magazines.commitReload(transaction) == true
end

function S.defaults.aim(shell, weapon, kind, target)
    local hands = ProjectALife.DrivingHands
    if hands == nil then return false end
    local aimed = hands.aim(shell, weapon, kind)
    if aimed then
        local window = ProjectALife.CarWindowPose
        if window and target then window.target(shell, target) end
        ProjectALife.CarFirePresentation.aim(shell, weapon, kind, target)
    end
    return aimed
end

function S.defaults.relax(shell)
    local hands = ProjectALife.DrivingHands
    if hands == nil then return false end
    ProjectALife.CarFirePresentation.relax(shell)
    return hands.relax(shell)
end

function S.defaults.resolve(actor, shell, ref, now)
    local combat = ProjectALife.Combat
    if combat == nil or ref == nil then return false end
    if type(combat.setPosture) == "function" then pcall(combat.setPosture, actor, shell, true, now) end
    local ok, fired = pcall(combat.resolveAttack, actor, shell, ref, false)
    return ok and fired == true
end

function S.defaults.miss(row, weapon, target)
    local combat = ProjectALife.Combat
    if combat == nil or not combat.consumeRound(row.shell, weapon) then return false end
    local spread = Fire.settings.missSpread
    local aim = { x = target.x + (S.use("roll") * 2 - 1) * spread, y = target.y + (S.use("roll") * 2 - 1) * spread, z = target.z or 0 }
    function aim.getX() return aim.x end
    function aim.getY() return aim.y end
    function aim.getZ() return aim.z end
    combat.presentShot(row.shell, weapon, aim, true)
    combat.reportSound(row.shell, weapon)
    if target.kind == "player" and target.ref ~= nil then
        local gunner, relations = ProjectALife.ModuleGunner, ProjectALife.Relations
        if gunner ~= nil and type(gunner.whizz) == "function" then pcall(gunner.whizz, target.ref, row.shell, aim) end
        if relations ~= nil and type(relations.noteAggression) == "function" and row.actor ~= nil then
            pcall(relations.noteAggression, row.actor, target.ref, S.now())
        end
    end
    return true
end

function S.defaults.sight(shell, target)
    local server = ProjectALife.CarActionServer
    return server ~= nil and server.sightClear(shell:getX(), shell:getY(), shell:getZ(), target.x, target.y, target.z or 0)
end

function S.defaults.zombies(x, y, reach)
    if type(getCell) ~= "function" then return {} end
    local cell = getCell()
    if cell == nil or type(cell.getZombieList) ~= "function" then return {} end
    local list = cell:getZombieList()
    local found = {}
    if list == nil then return found end
    local top = math.min(list:size(), Fire.settings.zombieScanCap)
    for index = 0, top - 1 do
        local body = list:get(index)
        if body ~= nil and not body:isDead() and not S.marked(body) then
            local bx, by = body:getX(), body:getY()
            if (bx - x) ^ 2 + (by - y) ^ 2 <= reach * reach then
                found[#found + 1] = { kind = "zombie", x = bx, y = by, z = body:getZ(), ref = body }
            end
        end
    end
    return found
end

function S.marked(body)
    if type(body.hasModData) == "function" and body:hasModData() ~= true then return false end
    local data = body:getModData()
    return type(data) == "table" and (data.ProjectALifeOwned == true or data.ProjectALifeActor == true or type(data.ProjectALifeUID) == "string")
end

function S.now()
    return S.use("now") or 0
end

function S.state(vehicleId)
    local st = S.cars[vehicleId]
    if st == nil then
        st = { rows = {}, nextAt = 0, zombieAt = 0, zombies = {}, seen = 0 }
        S.cars[vehicleId] = st
    end
    return st
end

function S.rowState(st, uid)
    local rs = st.rows[uid]
    if rs == nil then
        rs = { nextShot = 0 }
        st.rows[uid] = rs
    end
    return rs
end

function S.relaxOwned(rs)
    local shell = rs.shell
    if shell ~= nil and (S.aiming[shell] == nil or S.aiming[shell] == rs) then
        S.aiming[shell] = nil
        if not S.alertValid(shell, S.alerting[shell]) then S.use("relax", shell) end
    end
end

function S.alertSame(shell, state)
    local window = ProjectALife.CarWindowPose
    return state ~= nil and window ~= nil and window.same(shell, state)
end

function S.alertValid(shell, state)
    return S.alertSame(shell, state) and S.use("weapon", shell) == state.weapon
end

function S.clearAlert(shell, state, now, force)
    if S.alerting[shell] ~= state then return end
    S.alerting[shell] = nil
    if not S.alertSame(shell, state) then return end
    local firing = S.aiming[shell]
    if force or not firing or not firing.aimed or now >= (firing.aimUntil or 0) then
        S.use("relax", shell)
    end
end

function S.hostilePose(actor, players, attack)
    if attack then return true end
    local relations, policy = ProjectALife.Relations, ProjectALife.TargetPolicy
    local stance = relations and relations.playerStance
    if stance and stance(actor, nil) == "hostile" then return true end
    for _, player in ipairs(players or {}) do
        if not player:isDead() and (stance and stance(actor, player) == "hostile"
                or relations and relations.orderedHostile and relations.orderedHostile(actor, player)
                or policy and policy.retaliates and policy.retaliates(actor, player)) then return true end
    end
    return false
end

function S.refreshAlerts(owner, now)
    local defence, window = ProjectALife.CarDefenceServer, ProjectALife.CarWindowPose
    local locator, fleet = ProjectALife.PlayerLocator, ProjectALife.DrivingFleet
    local players = locator and locator.list() or {}
    local held = {}
    if owner and defence and window and fleet then
        for id in pairs(owner.bindings or {}) do
            local car = getVehicleById(id)
            if car then
                local attack = owner.carModes and owner.carModes[id] == "attack"
                for _, row in ipairs(defence.rows(car)) do
                    local shell = row.shell
                    if S.hostilePose(row.actor, players, attack) and window.seat(car, row.seat) then
                        local weapon = S.use("weapon", shell)
                        local kind = weapon and Fire.weaponKind(S.use("info", weapon))
                        if kind and kind ~= "melee" and S.open(car, row.seat) then
                            local poseKind = kind == "pistol" and "sidearm" or "longarm"
                            if S.use("aim", shell, weapon, poseKind) == true then
                                local data = shell:getModData()
                                S.alerting[shell] = { uid = data.ProjectALifeUID, generation = data.ProjectALifeGeneration,
                                    car = car, seat = row.seat, identity = fleet.vehicleIdentity(car), weapon = weapon }
                                held[shell] = true
                            end
                        end
                    end
                end
            end
        end
    end
    for _, shell in ipairs(S.keys(S.alerting)) do
        if not held[shell] then S.clearAlert(shell, S.alerting[shell], now) end
    end
end

function S.reserve(shell, weapon, now)
    if now < (S.cadence[shell] or 0) then return false end
    S.cadence[shell] = now + (S.use("interval", weapon) or Fire.settings.shotMinMs)
    return true
end

function S.settle(row, rs, now, force)
    if rs.aimed and (force == true or now >= (rs.aimUntil or 0)) then
        rs.aimed = false
        rs.shell = rs.shell or row.shell
        S.relaxOwned(rs)
    end
end

function S.hold(reason)
    S.metrics.held = S.metrics.held + 1
    S.count("heldBy", reason)
end

function S.reloadFor(shell, weapon, now)
    local reload = S.reloads[shell]
    if not reload then return end
    local data = type(shell.getModData) == "function" and shell:getModData() or {}
    if type(shell.isDead) == "function" and shell:isDead() or reload.weapon ~= weapon
            or data.ProjectALifeUID ~= reload.uid or data.ProjectALifeGeneration ~= reload.generation
            or now < reload.startedAt or now - reload.at > S.settings.staleMs then
        S.reloads[shell] = nil
        return
    end
    return reload
end

function S.ready(rs, row, weapon, now)
    rs.shell = row.shell
    local reload = S.reloadFor(row.shell, weapon, now)
    rs.reload = reload
    if type(row.shell.isDead) == "function" and row.shell:isDead() then return false, "dead" end
    if reload ~= nil then
        if (S.use("ammo", row.shell, weapon) or 0) > 0 then S.reloads[row.shell], rs.reload = nil, nil return true end
        if now < reload.at then return false, "reloading" end
        S.reloads[row.shell], rs.reload = nil, nil
        S.use("commitReload", reload.transaction)
    end
    if (S.use("ammo", row.shell, weapon) or 0) > 0 then return true end
    local transaction = S.use("beginReload", row.shell, weapon)
    if transaction == nil then
        S.metrics.dry = S.metrics.dry + 1
        rs.nextShot = now + 3000
        return false, "no_ammo"
    end
    local data = type(row.shell.getModData) == "function" and row.shell:getModData() or {}
    rs.reload = { transaction = transaction, at = now + Fire.settings.reloadMs, startedAt = now,
        weapon = weapon, uid = data.ProjectALifeUID, generation = data.ProjectALifeGeneration }
    S.reloads[row.shell] = rs.reload
    S.metrics.reloads = S.metrics.reloads + 1
    return false, "reload"
end

function S.open(car, seat)
    if S.use("windowOpen", car, seat) == true then return true end
    local ok, opened = pcall(S.use, "openWindow", car, seat)
    if ok and opened == true then
        S.metrics.windows = S.metrics.windows + 1
        return true
    end
    S.hold("window")
    return false
end

function S.aimFor(rs, shell, now, target)
    if Fire.driver(shell) then return false end
    local weapon = S.use("weapon", shell)
    if weapon == nil then return false end
    local kind = Fire.weaponKind(S.use("info", weapon))
    if kind == nil or kind == "melee" then return false end
    S.use("aim", shell, weapon, kind == "pistol" and "sidearm" or "longarm", target)
    rs.aimed, rs.aimUntil, rs.shell = true, now + Fire.settings.aimMs, shell
    S.aiming[shell] = rs
    return true
end

function S.settleRows(rows, now, force)
    if type(rows) ~= "table" then return 0 end
    local relaxed = 0
    for _, rs in pairs(rows) do
        if rs.shell and rs.reload then rs.reload = S.reloadFor(rs.shell, S.use("weapon", rs.shell), now) end
        if force then rs.reload = nil end
        if rs.aimed and (force == true or now >= (rs.aimUntil or 0)) then
            rs.aimed = false
            S.relaxOwned(rs)
            relaxed = relaxed + 1
        end
    end
    return relaxed
end

function S.guard(rs, actor, shell, now, target)
    if Fire.driver(shell) then return false end
    local weapon = S.use("weapon", shell)
    if weapon == nil then return true end
    if not S.ready(rs, { shell = shell, uid = actor.uid }, weapon, now) then return false end
    S.aimFor(rs, shell, now, target)
    local window = ProjectALife.CarWindowPose
    if target and window and type(window.inArc) == "function" and not window.inArc(shell, target) then return false end
    if window and not window.ready(shell) then return false end
    return S.reserve(shell, weapon, now)
end

function S.missAt(actor, shell, target)
    if Fire.driver(shell) then return false end
    local weapon = S.use("weapon", shell)
    if weapon == nil then return false end
    local fired = S.use("miss", { shell = shell, actor = actor }, weapon, target) == true
    if fired then
        S.metrics.misses = S.metrics.misses + 1
        S.metrics.rounds = S.metrics.rounds + 1
    end
    return fired
end

function S.fire(st, row, weapon, target, mult, now, skill)
    if tonumber(row.seat)==0 or Fire.driver(row.shell) then return 0, "driver" end
    local window = ProjectALife.CarWindowPose
    if window and type(window.inArc) == "function" and not window.inArc(row.shell, target) then return 0, "aim_arc" end
    if window and not window.ready(row.shell) then return 0, "leaning" end
    local rs = S.rowState(st, row.uid)
    if now < rs.nextShot then return 0, "cadence" end
    local ready, why = S.ready(rs, row, weapon, now)
    if not ready then return 0, why end
    if not S.reserve(row.shell, weapon, now) then return 0, "cadence" end
    rs.nextShot = now + (S.use("interval", weapon) or Fire.settings.shotMinMs)
    local chance = math.min(1, (tonumber(mult) or 0) * (0.5 + Fire.number(skill, 0.5)))
    if S.use("roll") <= chance then
        if not S.use("resolve", row.actor, row.shell, target.ref, now) then
            S.metrics.refused = S.metrics.refused + 1
            return 0, "refused"
        end
        S.metrics.hits = S.metrics.hits + 1
    else
        if not S.use("miss", row, weapon, target) then return 0, "no_round" end
        S.metrics.misses = S.metrics.misses + 1
    end
    S.metrics.rounds = S.metrics.rounds + 1
    if ProjectALife.Anim3 ~= nil then pcall(ProjectALife.Anim3.driveShot, row.shell) end
    return 1, "fired"
end

function S.row(ctx, st, row, pose, cands, mode, now)
    if (tonumber(row.seat) or 0)<1 or Fire.driver(row.shell) then return 0, "driver" end
    local rs = S.rowState(st, row.uid)
    local weapon = S.use("weapon", row.shell)
    local info = weapon ~= nil and S.use("info", weapon) or nil
    local kind = Fire.weaponKind(info)
    local seat = tonumber(row.seat) or 0
    local bx, by = S.use("bodyXY", row.shell)
    local reach = Fire.settings.range
    if weapon ~= nil then reach = math.min(reach, S.use("reachOf", row.shell, weapon) or reach) end
    local visible = {}
    for _, candidate in ipairs(cands) do
        if S.use("sight", row.shell, candidate) == true then visible[#visible + 1] = candidate end
    end
    -- A held target belongs to another fire loop (the attack-mode player target). While this seat
    -- can see it within fire range, the seat keeps its gun for that target and ignores zombies.
    for _, candidate in ipairs(visible) do
        if candidate.hold == true and (candidate.x - bx) ^ 2 + (candidate.y - by) ^ 2 <= Fire.settings.range ^ 2 then
            return 0, "primary"
        end
    end
    -- A secondary loop also stands back while another loop holds this seat's aim, and it stays on
    -- one zombie until that zombie is dead or lost. Both stop the aim pose snapping between targets.
    if ctx.secondary == true then
        local other = S.aiming[row.shell]
        if other ~= nil and other ~= rs and other.aimed and now < (other.aimUntil or 0) then return 0, "primary" end
    end
    local pickCtx = { x = bx, y = by, heading = pose.heading, side = S.use("seatSide", ctx.car, seat),
        speedKmh = pose.kmh, range = reach, zombieMaxKmh = ctx.zombieMaxKmh }
    local target, why
    if ctx.secondary == true and rs.keep ~= nil and now < (rs.keepUntil or 0) then
        for _, candidate in ipairs(visible) do
            if candidate.ref == rs.keep then target, why = Fire.pick({ candidate }, pickCtx) end
        end
    end
    if target == nil then
        target, why = Fire.pick(visible, pickCtx)
        rs.keep, rs.keepUntil = nil, nil
        if target ~= nil and ctx.secondary == true and target.kind == "zombie" then
            rs.keep, rs.keepUntil = target.ref, now + Fire.settings.keepTargetMs
        end
    end
    if target == nil then
        S.settle(row, rs, now)
        return 0, why
    end
    if target.hold == true then return 0, "primary" end
    local windowOpen = S.use("windowOpen", ctx.car, seat) == true
    local facts = { seat = seat, speedKmh = pose.kmh, windowOpen = windowOpen, sideOk = true, weaponKind = kind, hostileScope = true,
        exiting = ctx.exiting == true, friendly = Fire.friendlyLine(bx, by, target.x, target.y, ctx.friends) }
    if not windowOpen then facts.windowOpen = true end
    local ok, mult, reason = Fire.rule(facts, mode)
    if not ok then
        S.hold(reason)
        S.settle(row, rs, now, reason == "exiting")
        return 0, reason
    end
    if not windowOpen then
        if not S.use("openWindow", ctx.car, seat) then
            S.hold("window")
            return 0, "window"
        end
        S.metrics.windows = S.metrics.windows + 1
    end
    local waiting = now < (S.cadence[row.shell] or 0)
    if waiting and S.aiming[row.shell] ~= rs then return 0, "cadence" end
    S.use("aim", row.shell, weapon, kind == "pistol" and "sidearm" or "longarm", target)
    rs.aimed, rs.aimUntil, rs.shell = true, now + Fire.settings.aimMs, row.shell
    S.aiming[row.shell] = rs
    if waiting then return 0, "cadence" end
    return S.fire(st, row, weapon, target, mult, now, ctx.skills ~= nil and ctx.skills[row.uid] or nil)
end

function S.candidates(ctx, st, pose, now, mode)
    local list = {}
    for _, t in ipairs(ctx.targets or {}) do
        list[#list + 1] = { kind = t.kind or "player", x = t.x, y = t.y, z = t.z, ref = t.ref or t.player,
            hostile = ctx.hostileScope ~= false and t.hostile ~= false, hold = t.hold == true or nil }
    end
    if ctx.zombies == true and pose.kmh <= Fire.number(ctx.zombieMaxKmh, Fire.settings.zombieMaxKmh) then
        if now >= st.zombieAt then
            st.zombieAt = now + Fire.settings.zombieScanMs
            st.zombies = S.use("zombies", pose.x, pose.y, Fire.settings.zombieReach + 2) or {}
        end
        -- The scan is cached; positions are not, or the aim would lag and then jump at each rescan.
        for _, z in ipairs(st.zombies) do
            local body = z.ref
            if body == nil or type(body.getX) ~= "function" then list[#list + 1] = z
            elseif not body:isDead() then
                z.x, z.y, z.z = body:getX(), body:getY(), body:getZ()
                list[#list + 1] = z
            end
        end
    end
    return list
end

function S.beat(ctx)
    local mode = S.use("mode")
    local st = S.state(ctx.vehicleId)
    local now = ctx.now or S.now()
    st.seen = now
    if mode == 0 then
        S.cease(ctx.vehicleId)
        return 0
    end
    if now < st.nextAt then return 0 end
    st.nextAt = now + Fire.settings.beatMs
    S.metrics.beats = S.metrics.beats + 1
    local pose = S.use("pose", ctx.car)
    if pose == nil then return 0 end
    -- Only people outside the car can stand in a line of fire. Seated occupants sit closer
    -- together than the friendly radius, so counting them would hold every shot.
    ctx.friends = {}
    for _, friend in ipairs(ctx.protected or {}) do ctx.friends[#ctx.friends + 1] = friend end
    local cands = S.candidates(ctx, st, pose, now, mode)
    local total = 0
    for _, row in ipairs(ctx.rows or {}) do
        total = total + S.row(ctx, st, row, pose, cands, mode, now)
    end
    if now >= S.nextPruneMs then
        S.nextPruneMs = now + S.settings.pruneMs
        S.prune(now)
    end
    return total
end

function S.cease(vehicleId)
    local st = S.cars[vehicleId]
    if st == nil then return false end
    for _, rs in pairs(st.rows) do
        if rs.shell and S.reloads[rs.shell] then S.reloadFor(rs.shell, S.use("weapon", rs.shell), S.now()) end
        rs.reload = nil
        if rs.aimed then S.relaxOwned(rs) end
    end
    S.cars[vehicleId] = nil
    return true
end

function S.prune(now)
    for _, shell in ipairs(S.keys(S.reloads)) do S.reloadFor(shell, S.use("weapon", shell), now) end
    for _, id in ipairs(S.keys(S.cars)) do
        local st = S.cars[id]
        if st and now - st.seen > S.settings.staleMs then S.cease(id) end
    end
end

return S
