local function cry(z)
    if Bandit and type(Bandit.Say) == "function" and z:getVariableBoolean("Bandit") then
        Bandit.Say(z, "HIT", false)
        return
    end
    local reactions = ProjectALife and ProjectALife.HumanReactions
    if reactions and type(reactions.pain) == "function" then
        local uid = z:getModData().ProjectALifeUID
        reactions.pain(z, uid or tostring(z:getID()), getTimestampMs())
    end
end

local function tick()
    if not RealLimbs_painDue then return end
    local z = RealLimbs_painDue()
    while z do
        pcall(cry, z)
        z = RealLimbs_painDue()
    end
end

Events.OnTick.Add(tick)

