-- Bonus for Project RPG eligible zombie-kill items only; no vanilla loot boost.
-- Purple nodes: +5% of base chance each, max +15%.
-- Equipped Lucky Choker: separate x1.03 / x1.10 / x1.30 multiplier (best one only).
-- Multiply node bonus and equipped choker bonus separately against the base chance.
local C={NODE1='ItemFind1',NODE2='ItemFind2',NODE3='ItemFind3',STEP=0.05}
local CHOKERS={
    ['RPGSkillTree.LuckyChoker_Normal']=0.03,
    ['RPGSkillTree.LuckyChoker_Rare']=0.10,
    ['RPGSkillTree.LuckyChoker_Legendary']=0.30,
}
function C.bonus(nodes)
    if type(nodes)~='table' or nodes.ItemFind1~=true or nodes.GeneEditing~=true then return 0 end
    local value=C.STEP
    if nodes.ItemFind2==true then
        value=value+C.STEP
        if nodes.ItemFind3==true then value=value+C.STEP end
    end
    return value
end
function C.chokerBonus(player)
    if not player or not player.getWornItems then return 0 end
    local ok,worn=pcall(function() return player:getWornItems() end)
    if not ok or not worn or not worn.size or not worn.getItemByIndex then return 0 end
    local best=0
    local n=worn:size()
    for i=0,n-1 do
        local item=worn:getItemByIndex(i)
        local fullType=item and item.getFullType and item:getFullType()
        local bonus=CHOKERS[fullType]
        if bonus and bonus>best then best=bonus end
    end
    return best
end
function C.multiplier(player)
    local md=player and player.getModData and player:getModData()
    local state=md and md.RPGSkillTree
    return (1+C.bonus(state and state.nodes))*(1+C.chokerBonus(player))
end
function C.boost(chance,player)
    chance=tonumber(chance) or 0
    if chance~=chance or chance<=0 then return 0 end
    return math.min(1,chance*C.multiplier(player))
end
return C
