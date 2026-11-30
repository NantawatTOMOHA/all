require "ProjectALife/Anim/ALifeAnimMilPol"
require "ProjectALife/Anim/ALifeAnimTestServer"
require "ProjectALife/Anim/ALifeGaitStyle"
require "ProjectALife/Anim/ALifeHoldStyle"
require "ProjectALife/Anim/ALifeHoldAnim"

ProjectALife = ProjectALife or {}

local MilPol = ProjectALife.AnimMilPol
local Server = { marks = {}, installed = false, metrics = { quiet = 0, holster = 0, fidget = 0, transition = 0 } }
MilPol.server = Server

function Server.wrapGait()
    local gait = ProjectALife.GaitStyle
    local marks = Server.marks
    if type(gait) ~= "table" or marks.cause ~= nil or type(gait.cause) ~= "function" or type(gait.track) ~= "function" then
        return false
    end
    local cause = gait.cause
    marks.cause = cause
    gait.cause = function(shell, data, st, now)
        if MilPol.inScope() and MilPol.sole("anim4_gait") then
            gait.track(data, st, now)
            Server.metrics.quiet = Server.metrics.quiet + 1
            return nil
        end
        return cause(shell, data, st, now)
    end
    return true
end

function Server.wrapHold()
    local anim = ProjectALife.HoldAnim
    local marks = Server.marks
    if type(anim) ~= "table" or marks.holster ~= nil or type(anim.holster) ~= "function"
            or type(anim.fidgetReady) ~= "function" or type(anim.aimWalk) ~= "function" then
        return false
    end
    local holster, fidgetReady, aimWalk = anim.holster, anim.fidgetReady, anim.aimWalk
    marks.holster, marks.fidgetReady, marks.aimWalk = holster, fidgetReady, aimWalk
    anim.holster = function(shell)
        if MilPol.on() and MilPol.sole("anim4_weapon") and MilPol.match(shell) then
            Server.metrics.holster = Server.metrics.holster + 1
            return false
        end
        return holster(shell)
    end
    anim.fidgetReady = function(shell, data, st)
        if MilPol.inScope() and MilPol.sole("anim4_hold") and MilPol.low(shell) then
            Server.metrics.fidget = Server.metrics.fidget + 1
            return false
        end
        return fidgetReady(shell, data, st)
    end
    anim.aimWalk = function(shell, enabled)
        if MilPol.on() and MilPol.sole("anim4_hold") and MilPol.low(shell) and MilPol.match(shell) then
            local gate = ProjectALife.AnimAimGate
            if enabled == true and gate ~= nil then gate.cancel(shell) end
            Server.metrics.transition = Server.metrics.transition + 1
            return false
        end
        return aimWalk(shell, enabled)
    end
    return true
end

function Server.install()
    MilPol.install()
    Server.wrapGait()
    Server.wrapHold()
    Server.installed = true
    return true
end

function Server.qaLine()
    local m = Server.metrics
    return MilPol.qaLine() .. " quiet=" .. m.quiet .. " holster=" .. m.holster .. " fidget=" .. m.fidget
        .. " transition=" .. m.transition
end

Server.install()

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Server.install) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(Server.install) end
end

return Server
