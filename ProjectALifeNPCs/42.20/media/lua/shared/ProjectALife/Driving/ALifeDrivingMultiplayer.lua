ProjectALife=ProjectALife or {}
require "ProjectALife/Driving/ALifeDrivingCarMode"
local M={protocol=7,remote={},peers=setmetatable({},{__mode="k"})}
ProjectALife.DrivingMultiplayer=M

function M.enabled()
    local options=SandboxVars and SandboxVars.ALifeDriving
    if options then return options.Enabled~=false end
    local legacy=SandboxVars and SandboxVars.ALifeDrivingLab
    if legacy then return legacy.EnableMultiplayer==true end
    return true
end

function M.transportEnabled()
    local D=ProjectALife.DrivingDemo
    return M.enabled() or D and D.enabled() and D.sessionAllowed()
end

function M.foreign(id)
    return id and M.remote[id]~=nil and M.remote[id].carMode~="player"
end

function M.notice(id)
    local state=M.remote[id]
    if state and state.recoverable then return "A crew member died. Use Remove dead crew to unlock recovery; the route is kept." end
    if state and state.phase=="unloaded" then
        return "Route kept. "..(type(state.status)=="string" and state.status or "Waiting for crew synchronization and driving authority.")
    end
    if state and state.phase=="attached" then
        return type(state.status)=="string" and state.status or "Crew attached; no active drive."
    end
    return state and ("Simulated by "..state.controllerName..". Driving continues automatically; control transfers when needed.")
end

function M.canRecover(id,player)
    local state=M.remote[id]
    local D=ProjectALife.DrivingDemo
    local car=id and getVehicleById(id)
    return state and state.recoverable==true and car and player and ProjectALife.DrivingProbe.admin(player)
        and D.distance(player,car)<=40 and D.speed(car)<=0.15 or false
end

function M.same(npc,spec)
    if not npc or npc:isDead() then return false end
    local data=npc:getModData()
    return data.ProjectALifeOwned==true and data.ProjectALifeUID==spec.uid and data.ProjectALifeGeneration==spec.generation
end

return M
