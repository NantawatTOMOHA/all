-- Project RPG 1.10.00 WIP: Mythic Scout Artifact shared parameters.
-- The pulse is a flat 5% chance per credited kill while worn.
local Scout = {
    TYPE = 'RPGSkillTree.ScoutArtifact_Mythic',
    MODULE = 'ProjectRPGScout',
    PROC_CHANCE = 0.05,
    RADIUS = 30,
    DURATION_MS = 20000,
}

function Scout.isEquipped(player)
    if not player or not player.getWornItems then return false end
    local worn = player:getWornItems()
    if not worn or not worn.size or not worn.getItemByIndex then return false end
    for i=0,worn:size()-1 do
        local item=worn:getItemByIndex(i)
        if item and item.getFullType and item:getFullType()==Scout.TYPE then
            return true
        end
    end
    return false
end

function Scout.roll(rand)
    if type(rand)=='number' then return rand>=0 and rand<Scout.PROC_CHANCE end
    if ZombRandFloat then return ZombRandFloat(0,1)<Scout.PROC_CHANCE end
    if ZombRand then return ZombRand(1000000)<50000 end
    return math.random()<Scout.PROC_CHANCE
end

return Scout
