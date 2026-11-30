require "ProjectALife/Experimental/ALifeAnimTest"
require "ProjectALife/Anim/ALifeAnimDrivers"
require "ProjectALife/Anim/ALifeCoverAnim"
require "ProjectALife/Anim/ALifeLookAnim"
require "ProjectALife/Anim/ALifeHoldAnim"
require "ProjectALife/Anim/ALifeGaitStyle"

ProjectALife = ProjectALife or {}

local T = ProjectALife.AnimTest
local Server = { installed = false }
T.server = Server

function Server.wrapDrivers(drivers)
    if type(drivers) ~= "table" then return false end
    local marks = T.marks[drivers] or {}
    T.marks[drivers] = marks
    if marks.step ~= nil or type(drivers.step) ~= "function" or type(drivers.sweep) ~= "function" then return false end
    local step, sweep = drivers.step, drivers.sweep
    marks.step, marks.sweep = step, sweep
    drivers.step = function(uid, binding, now, dry)
        local prev = T.enter(type(binding) == "table" and binding.shell or nil)
        if T.scope == nil and T.scopersOnly() then
            T.scope = prev
            return false
        end
        local r1 = step(uid, binding, now, dry)
        T.scope = prev
        return r1
    end
    drivers.sweep = function(now)
        if T.active() or T.anyScoperOn() then T.scope = T.sweep else T.scope = nil end
        local r1 = sweep(now)
        T.scope = nil
        return r1
    end
    return true
end

function Server.install()
    local P = ProjectALife
    T.install()
    Server.wrapDrivers(P.AnimDrivers)
    T.wrapAll(P.CoverAnim, { "step", "onRound", "keeps", "readyPreset", "shotPreset", "scatterFor" })
    T.wrapAll(P.LookAnim, { "step", "cornerCheck" })
    T.wrapAll(P.HoldAnim, { "step", "aimWalk", "holster" })
    T.wrapAll(P.GaitStyle, { "step", "assign" })
    T.wrapKinds(P.GaitStyle)
    Server.installed = true
    return true
end

function Server.admin(player)
    local debug = ProjectALife.DebugService
    if player == nil or debug == nil or type(debug.authorizedPlayer) ~= "function" then return false end
    local ok, yes = pcall(debug.authorizedPlayer, player)
    return ok and yes == true
end

function Server.onCommand(module, command, player, args)
    if module ~= "ProjectALifeAnimTest" or command ~= "relations" then return false end
    if not T.active() or not Server.admin(player) or type(args) ~= "table" then
        T.metrics.refused = T.metrics.refused + 1
        return false
    end
    T.setHostile(args.versus == true, args.player == true)
    return true
end

Server.install()

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Server.install) end
    if Events.OnServerStarted ~= nil then Events.OnServerStarted.Add(Server.install) end
    if Events.OnClientCommand ~= nil then Events.OnClientCommand.Add(Server.onCommand) end
end

return Server
