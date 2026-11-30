require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Experiments = ProjectALife.Experiments

local Anim4 = {
    settings = { farTiles = 4.6, holdTiles = 0.35 },
    metrics = { lying = 0 },
}
ProjectALife.Anim4 = Anim4

Anim4.proneLike = { prone = true, crawl = true }

function Anim4.reset()
    Anim4.metrics = { lying = 0 }
end

function Anim4.lying(target)
    if target == nil or not Experiments.enabled("anim4_down_detect") then return false end
    local lab = ProjectALife.AnimationLab
    if lab ~= nil and type(lab.poseOf) == "function" and Anim4.proneLike[lab.poseOf(target) or ""] == true then
        Anim4.metrics.lying = Anim4.metrics.lying + 1
        return true
    end
    if type(target.getModData) ~= "function" then return false end
    local data = target:getModData()
    if type(data) ~= "table" or data.ProjectALifeDownedUntilMs == nil then return false end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.downedNow) ~= "function" then return false end
    if combat.downedNow(data.ProjectALifeDownedUntilMs) == true then
        Anim4.metrics.lying = Anim4.metrics.lying + 1
        return true
    end
    return false
end

function Anim4.midLimit(base, previous)
    local limit = base
    if Experiments.enabled("anim4_aim_far") then
        limit = math.max(limit, Anim4.settings.farTiles)
    end
    if previous ~= nil and Experiments.enabled("anim4_aim_hold") then
        limit = limit + Anim4.settings.holdTiles
    end
    return limit
end

return Anim4
