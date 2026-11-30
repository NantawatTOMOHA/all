require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Beh = {
    settings = {
        lowMoveSupp = 7,
        lowMoveStalkTiles = 20,
        zombieKiteRifle = 5,
        zombieKitePistol = 4,
        zombieCrowd = 3,
        zombieCrowdTiles = 6,
        crowdMemoMs = 500,
        coverReachSlack = 1,
        coverAdvanceTiles = 3,
        coverPinnedSupp = 25,
        peekArriveTiles = 1.5,
        peekMaxMs = 14000,
        peekPickMs = 500,
        peekStickMs = 800,
    },
    tacticalGroups = { military = true, police = true },
    exemptCover = { "withdraw", "reload", "hurt", "retreat", "break", "flee", "heal", "disengage", "pin", "suppress" },
    crowd = setmetatable({}, { __mode = "k" }),
    peeks = setmetatable({}, { __mode = "k" }),
    metrics = { lowMoveKept = 0, lowMoveCut = 0, zombieKiteCut = 0, zombieCrowdKept = 0, coverKiteHeld = 0,
        coverFar = 0, coverFarExempt = 0, peekHolds = 0, peekStarts = 0, peekNoSide = 0, peekTimeouts = 0, faults = 0 },
}
ProjectALife.CombatBeh = Beh

function Beh.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Beh.nowMs()
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Beh.dataOf(body)
    if body == nil or type(body.getModData) ~= "function" then return nil end
    local ok, data = pcall(body.getModData, body)
    if ok and type(data) == "table" then return data end
    return nil
end

function Beh.isPlayer(body)
    return body ~= nil and type(instanceof) == "function" and instanceof(body, "IsoPlayer") == true
end

function Beh.unaware(target, now)
    if target == nil then return false end
    if Beh.isPlayer(target) then
        if type(target.isAiming) == "function" and target:isAiming() == true then return false end
        return true
    end
    local data = Beh.dataOf(target)
    local uid = data ~= nil and data.ProjectALifeUID or nil
    local alert = ProjectALife.Alertness
    if uid == nil or alert == nil or type(alert.rankOf) ~= "function" then return false end
    local rank = tonumber(alert.rankOf(uid, now)) or 3
    return rank < 2
end

function Beh.tactical(ctx)
    if Beh.tacticalGroups[ctx.lowGroup or ctx.group] ~= true then return false end
    if ctx.klass ~= "rifle" and ctx.klass ~= "handgun" then return false end
    return ctx.phase == "approach" or ctx.phase == "reposition"
end

function Beh.lowMoveOk(ctx)
    if not Beh.on("combatbeh_low_move") or type(ctx) ~= "table" then return true end
    if ctx.boundRole == "mover" then return true end
    local s = Beh.settings
    if (tonumber(ctx.supp) or 0) >= s.lowMoveSupp or ctx.hitRecent == true
            or ctx.phase == "cover" or ctx.cover ~= nil then
        Beh.metrics.lowMoveKept = Beh.metrics.lowMoveKept + 1
        return true
    end
    local distance = tonumber(ctx.distance)
    if ctx.human == true and distance ~= nil and distance <= s.lowMoveStalkTiles and ctx.pace ~= "run"
            and (Beh.unaware(ctx.target, Beh.nowMs()) or Beh.tactical(ctx)) then
        Beh.metrics.lowMoveKept = Beh.metrics.lowMoveKept + 1
        return true
    end
    Beh.metrics.lowMoveCut = Beh.metrics.lowMoveCut + 1
    return false
end

function Beh.zombiesNear(shell, now)
    local memo = Beh.crowd[shell]
    if memo ~= nil and now - memo.atMs < Beh.settings.crowdMemoMs then return memo.count end
    local combat = ProjectALife.Combat
    local count = 0
    if combat ~= nil and type(combat.footZombies) == "function" then
        local list = combat.footZombies(shell, Beh.settings.zombieCrowdTiles)
        if type(list) == "table" then count = #list end
    end
    if memo == nil then
        memo = {}
        Beh.crowd[shell] = memo
    end
    memo.atMs, memo.count = now, count
    return count
end

function Beh.atCover(shell, aim)
    local point = type(aim) == "table" and aim.coverPoint or nil
    if type(point) ~= "table" or tonumber(point.x) == nil or tonumber(point.y) == nil then return nil end
    local combat = ProjectALife.Combat
    local x, y = combat.xyOf(shell)
    if x == nil then return nil end
    local dx, dy = x - point.x, y - point.y
    local reach = Beh.settings.peekArriveTiles
    if dx * dx + dy * dy > reach * reach then return nil end
    return point
end

function Beh.kiteAt(shell, target, weapon, aim, now, kiteAt)
    local combat = ProjectALife.Combat
    if combat == nil or weapon == nil or not combat.isRanged(weapon) then return kiteAt end
    local kind = combat.kindOf(target)
    if kind == "zombie" then
        if not Beh.on("combatbeh_zombie_kite") then return kiteAt end
        local s = Beh.settings
        if Beh.zombiesNear(shell, now) >= s.zombieCrowd then
            Beh.metrics.zombieCrowdKept = Beh.metrics.zombieCrowdKept + 1
            return kiteAt
        end
        local data = Beh.dataOf(shell)
        local cap = s.zombieKiteRifle
        if data ~= nil and data.ProjectALifeWeaponClass == "handgun" then cap = s.zombieKitePistol end
        if kiteAt > cap then
            Beh.metrics.zombieKiteCut = Beh.metrics.zombieKiteCut + 1
            return cap
        end
        return kiteAt
    end
    if (kind == "player" or kind == "actor") and Beh.on("combatbeh_cover_peek") and type(aim) == "table"
            and now < (tonumber(aim.coverUntilMs) or 0) and Beh.atCover(shell, aim) ~= nil then
        Beh.metrics.coverKiteHeld = Beh.metrics.coverKiteHeld + 1
        return 0
    end
    return kiteAt
end

function Beh.exempt(offer)
    if offer.disengage == true then return true end
    local reason = string.lower(tostring(offer.reason or ""))
    for index = 1, #Beh.exemptCover do
        if string.find(reason, Beh.exemptCover[index], 1, true) ~= nil then return true end
    end
    return false
end

function Beh.coverTooFar(actor, shell, target, weapon, offer, distance)
    if not Beh.on("combatbeh_cover_reach") or type(offer) ~= "table" then return false end
    local ox, oy = tonumber(offer.x), tonumber(offer.y)
    local combat = ProjectALife.Combat
    if ox == nil or oy == nil or combat == nil or weapon == nil or not combat.isRanged(weapon) then return false end
    if Beh.exempt(offer) then
        Beh.metrics.coverFarExempt = Beh.metrics.coverFarExempt + 1
        return false
    end
    local s = Beh.settings
    local supp = ProjectALife.Suppression
    if supp ~= nil and type(supp.value) == "function" and type(actor) == "table" and actor.uid ~= nil
            and (tonumber(supp.value(actor.uid, Beh.nowMs())) or 0) >= s.coverPinnedSupp then
        Beh.metrics.coverFarExempt = Beh.metrics.coverFarExempt + 1
        return false
    end
    local tx, ty = combat.xyOf(target)
    if tx == nil then return false end
    local reach = tonumber(combat.engagementReach(weapon, shell, target)) or 0
    if reach <= 0 then return false end
    local dx, dy = ox - tx, oy - ty
    local far = math.sqrt(dx * dx + dy * dy)
    if far <= reach + s.coverReachSlack then return false end
    if distance ~= nil and far < distance - s.coverAdvanceTiles then return false end
    Beh.metrics.coverFar = Beh.metrics.coverFar + 1
    return true
end

function Beh.mark(shell, now)
    Beh.peeks[shell] = now + Beh.settings.peekStickMs
end

function Beh.peeking(shell, phase, now)
    if shell == nil or not Beh.on("combatbeh_cover_peek") then return false end
    if phase ~= "approach" then return false end
    return (Beh.peeks[shell] or 0) > (tonumber(now) or Beh.nowMs())
end

function Beh.peekHold(actor, shell, target, weapon, aim, phase, now)
    if type(aim) ~= "table" or not Beh.on("combatbeh_cover_peek") then return false end
    if phase ~= "aim" and phase ~= "approach" and phase ~= "recovery" then return false end
    local combat, lean = ProjectALife.Combat, ProjectALife.CombatLean
    if combat == nil or lean == nil or type(lean.pick) ~= "function" or weapon == nil or not combat.isRanged(weapon) then
        return false
    end
    if type(lean.on) ~= "function" or not lean.on() then return false end
    local kind = combat.kindOf(target)
    if kind ~= "player" and kind ~= "actor" then return false end
    local point = Beh.atCover(shell, aim)
    if point == nil or point.disengage == true or aim.cbPeekDone == point then return false end
    local s, metrics = Beh.settings, Beh.metrics
    if aim.cbPeekPoint ~= point then
        aim.cbPeekPoint, aim.cbPeekSinceMs, aim.cbPeekAskMs, aim.cbPeekOk = point, now, 0, false
        metrics.peekStarts = metrics.peekStarts + 1
    end
    if now - aim.cbPeekSinceMs > s.peekMaxMs then
        aim.cbPeekDone = point
        Beh.peeks[shell] = nil
        metrics.peekTimeouts = metrics.peekTimeouts + 1
        return false
    end
    if type(lean.active) == "function" and lean.active(shell) then
        Beh.mark(shell, now)
        metrics.peekHolds = metrics.peekHolds + 1
        return true
    end
    if now >= aim.cbPeekAskMs then
        aim.cbPeekAskMs = now + s.peekPickMs
        local ok, spot = pcall(lean.pick, shell, target, type(actor) == "table" and actor.uid or nil)
        if not ok then metrics.faults = metrics.faults + 1 end
        aim.cbPeekOk = ok and type(spot) == "table"
    end
    if not aim.cbPeekOk then
        aim.cbPeekDone = point
        Beh.peeks[shell] = nil
        metrics.peekNoSide = metrics.peekNoSide + 1
        return false
    end
    Beh.mark(shell, now)
    metrics.peekHolds = metrics.peekHolds + 1
    return true
end

function Beh.qaLine()
    local m = Beh.metrics
    return string.format("[ALIFE-QA] CombatBeh: lowMove=%s/%s kept/cut zombieKiteCut=%d crowdKept=%d coverKiteHeld=%d coverFar=%d coverFarExempt=%d peek starts=%d holds=%d noSide=%d timeouts=%d faults=%d rows=%s,%s,%s,%s",
        tostring(m.lowMoveKept), tostring(m.lowMoveCut), m.zombieKiteCut, m.zombieCrowdKept, m.coverKiteHeld, m.coverFar,
        m.coverFarExempt, m.peekStarts, m.peekHolds, m.peekNoSide, m.peekTimeouts, m.faults,
        tostring(Beh.on("combatbeh_low_move")), tostring(Beh.on("combatbeh_zombie_kite")),
        tostring(Beh.on("combatbeh_cover_reach")), tostring(Beh.on("combatbeh_cover_peek")))
end

return Beh
