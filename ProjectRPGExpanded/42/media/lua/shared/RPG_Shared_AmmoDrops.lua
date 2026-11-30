-- RPG Skill Tree v17 - B42.21 vanilla-ammunition collector definitions.
-- Nine firearm ammunition item types; toy cap-gun caps and mod ammunition excluded.
-- Roll chances are individual per unlocked skill, per zombie kill; each success yields one round.
local ItemFind=require 'RPG_Shared_ItemFindChance'
local A = {}
A.entries = {
    { node="Ammo9mm", ammo="Base.Bullets9mm", percent=5.00 },
    { node="Ammo38", ammo="Base.Bullets38", percent=5.00 },
    { node="Ammo45", ammo="Base.Bullets45", percent=4.00 },
    { node="Ammo357", ammo="Base.Bullets357", percent=3.00 },
    { node="Ammo44", ammo="Base.Bullets44", percent=2.00 },
    { node="Ammo12g", ammo="Base.ShotgunShells", percent=3.00 },
    { node="Ammo3030", ammo="Base.3030Bullets", percent=3.00 },
    { node="Ammo308", ammo="Base.308Bullets", percent=2.00 },
    { node="Ammo556", ammo="Base.556Bullets", percent=2.00 },
}
function A.roll(player, award, randomInt)
    if not player or not award then return 0 end
    local md = player.getModData and player:getModData()
    local st = md and md.RPGSkillTree
    local nodes = st and st.nodes
    if type(nodes) ~= 'table' or not nodes.AmmoCollector then return 0 end
    local rnd = randomInt or ZombRand
    if not rnd then return 0 end
    local granted = 0
    local multiplier = ItemFind.multiplier(player) -- compute once per zombie kill
    for _, e in ipairs(A.entries) do
        if nodes[e.node] == true and rnd(1000000) < math.min(1000000,e.percent * 10000 * multiplier) then
            if award(player, e.ammo) then granted = granted + 1 end
        end
    end
    return granted
end
return A
