require "ProjectALife/Anim/ALifeAnimTrig"
require "ProjectALife/Experimental/ALifeAnimTest"
require "ProjectALife/Anim/ALifeAnimDrivers"
require "ProjectALife/Anim/ALifeCoverAnim"
require "ProjectALife/Anim/ALifeLookAnim"
require "ProjectALife/Anim/ALifeHurtAnim"
require "ProjectALife/Anim/ALifeTactPlay"
require "ProjectALife/Anim/ALifeSquadSignal"
require "ProjectALife/Anim/ALifeTalkPose"
require "ProjectALife/Anim/ALifeAnimTestServer"
require "ProjectALife/Core/ALifeDiagGate"

ProjectALife = ProjectALife or {}

local Trig = ProjectALife.AnimTrig
local Fix = {
    tactNames = { "melee", "block", "finisher", "finisherShot", "surrender", "surrenderEnd", "pair", "heal", "stack",
        "stackEnd", "vault", "adopt", "vaultEnd", "landed" },
    signalNames = { "send", "advance" },
    extraForced = { "anim4_gesture", "anim4_signal" },
    metrics = { atCover = 0, noGeometry = 0, forced = 0, scoped = 0 },
}
Trig.fix = Fix

function Fix.wrapOnce(mod, name, make)
    if type(mod) ~= "table" or type(mod[name]) ~= "function" then return false end
    local marks = Trig.marks[mod]
    if marks == nil then
        marks = {}
        Trig.marks[mod] = marks
    end
    if marks[name] ~= nil then return false end
    marks[name] = mod[name]
    mod[name] = make(mod[name])
    return true
end

function Fix.driverReason(drivers)
    local shell = drivers.ctx ~= nil and drivers.ctx.shell or nil
    if shell ~= nil and Trig.isTest(shell) then
        local test = ProjectALife.AnimTest
        if test.scope == nil then return "test_scope_lost" end
        return "test_row_off"
    end
    return "row_off"
end

function Fix.wrapDrivers()
    local drivers = ProjectALife.AnimDrivers
    return Fix.wrapOnce(drivers, "active", function(base)
        return function(row, dry)
            local on = base(row, dry)
            local name = Trig.rowFam[row]
            if name == "core" and row ~= "anim4_core" then name = nil end
            if name ~= nil then
                if on == true then Trig.count(name, "run") else Trig.refuse(name, Fix.driverReason(drivers)) end
            end
            return on
        end
    end)
end

function Fix.coverRange(shell, target)
    local settings = ProjectALife.CoverAnim.settings
    local dx, dy
    pcall(function()
        dx, dy = target:getX() - shell:getX(), target:getY() - shell:getY()
    end)
    if dx == nil or dy == nil then return false end
    local distance = math.sqrt(dx * dx + dy * dy)
    return distance >= settings.minTiles and distance <= settings.maxTiles
end

function Fix.atCover(shell)
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.atCover) == "function" then
        local ok, yes = pcall(combat.atCover, shell)
        if ok and yes == true then return true end
    end
    local data
    pcall(function() data = shell:getModData() end)
    return type(data) == "table" and data.ProjectALifeCombatPhase == "cover"
end

function Fix.coverSide(uid)
    local lean = ProjectALife.CombatLean
    if lean ~= nil and type(lean.sideOrder) == "function" then return lean.sideOrder(uid, false, false) end
    return "left"
end

function Fix.wrapCover()
    local cover = ProjectALife.CoverAnim
    local fallback = Trig.rowOn("animtrig_cover")
    Fix.wrapOnce(cover, "probe", function(base)
        return function(shell, target, uid)
            local kind, side, low = base(shell, target, uid)
            if kind ~= nil then
                Trig.count("cover", "att")
                return kind, side, low
            end
            if fallback and target ~= nil and Fix.coverRange(shell, target) and Fix.atCover(shell) then
                Fix.metrics.atCover = Fix.metrics.atCover + 1
                Trig.refuse("cover", "geometry_atcover_low")
                return "low", Fix.coverSide(uid), true
            end
            Fix.metrics.noGeometry = Fix.metrics.noGeometry + 1
            Trig.refuse("cover", "no_geometry")
            return nil
        end
    end)
    Fix.wrapOnce(cover, "blocked", function(base)
        return function(shell, data, now)
            local reason = base(shell, data, now)
            if reason ~= nil then Trig.refuse("cover", "blocked_" .. tostring(reason)) end
            return reason
        end
    end)
    Fix.wrapOnce(cover, "targetOf", function(base)
        return function(uid)
            local target = base(uid)
            if target == nil then Trig.refuse("cover", "no_target") end
            return target
        end
    end)
    return true
end

function Fix.wrapLook()
    local look = ProjectALife.LookAnim
    Fix.wrapOnce(look, "aimBlocks", function(base)
        return function(shell, data)
            local yes = base(shell, data)
            if yes == true then Trig.refuse("look", "aim_gate") end
            return yes
        end
    end)
    Fix.wrapOnce(look, "relaxed", function(base)
        return function(data)
            local yes = base(data)
            if yes ~= true then Trig.refuse("look", "not_relaxed_" .. tostring(type(data) == "table" and data.ProjectALifeCombatPhase or "-")) end
            return yes
        end
    end)
    return true
end

function Fix.wrapHurt()
    local hurt = ProjectALife.HurtAnim
    Fix.wrapOnce(hurt, "pickId", function(base)
        return function(shell, ctx, now, dry)
            local id, dir, part, side, why, data, cls = base(shell, ctx, now, dry)
            if id == nil then Trig.refuse("hurt", "pick_" .. tostring(why)) end
            return id, dir, part, side, why, data, cls
        end
    end)
    Fix.wrapOnce(hurt, "react", function(base)
        return function(shell, ctx)
            Trig.count("hurt", "run")
            if not Trig.isTest(shell) and not hurt.on() and not hurt.dry() then Trig.refuse("hurt", "row_off") end
            return base(shell, ctx)
        end
    end)
    return true
end

function Fix.wrapMode()
    local play = ProjectALife.TactPlay
    return Fix.wrapOnce(play, "mode", function(base)
        return function(row)
            local mode = base(row)
            local name = Trig.rowFam[row]
            if name ~= nil then
                Trig.count(name, "run")
                if mode == nil then
                    local test = ProjectALife.AnimTest
                    Trig.refuse(name, (test ~= nil and test.scope ~= nil) and "row_off_in_scope" or "row_off_no_scope")
                end
            end
            return mode
        end
    end)
end

function Fix.scope()
    local test = ProjectALife.AnimTest
    if test == nil or type(test.wrapAll) ~= "function" or not Trig.rowOn("animtrig_scope") then return 0 end
    local count = test.wrapAll(ProjectALife.TactPlay, Fix.tactNames)
    count = count + test.wrapAll(ProjectALife.SquadSignal, Fix.signalNames)
    local forced = test.data ~= nil and test.data.forced or nil
    if type(forced) == "table" then
        for index = 1, #Fix.extraForced do
            if forced[Fix.extraForced[index]] ~= true then
                forced[Fix.extraForced[index]] = true
                Fix.metrics.forced = Fix.metrics.forced + 1
            end
        end
    end
    Fix.metrics.scoped = Fix.metrics.scoped + count
    if count > 0 then Trig.installed.scope = true end
    return count
end

function Fix.install()
    Fix.scope()
    local diag = Trig.rowOn("animtrig_diag") and (ProjectALife.DiagGate == nil or ProjectALife.DiagGate.on() == true)
    if Trig.rowOn("animtrig_cover") or diag then
        Fix.wrapCover()
        if Trig.rowOn("animtrig_cover") then Trig.installed.cover = true end
    end
    if diag then
        Trig.install()
        Fix.wrapDrivers()
        Fix.wrapLook()
        Fix.wrapHurt()
        Fix.wrapMode()
        Trig.installed.server = true
    end
    return true
end

function Fix.qaLine()
    local m = Fix.metrics
    return "[ALIFE-QA] AnimTrig: atCover=" .. m.atCover .. " noGeometry=" .. m.noGeometry .. " forced=" .. m.forced
        .. " scoped=" .. m.scoped .. " applies=" .. Trig.metrics.applies .. " installed=" .. Trig.flat(Trig.installed)
end

Trig.modules[#Trig.modules + 1] = { "AnimTrig", "trig" }
Trig.qaLine = Fix.qaLine

Fix.install()

if ProjectALife.DiagGate ~= nil then ProjectALife.DiagGate.listen(Fix.install) end

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Fix.install) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(Fix.install) end
end

return Fix
