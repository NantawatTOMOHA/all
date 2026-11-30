-- Project RPG 1.10.00: Unyielding Endurance, a final node above Blood Collector.
local K={NODE='EnduranceKeystone',PARENT='BloodCollector',CHANCE=0.10,BONUS=0.05,
    BONUS1='EnduranceChance1',BONUS2='EnduranceChance2',THIRST=1.30,
    MODULE='ProjectRPGEndurance',INTERVAL=0.25}
function K.finite(v)
    return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge
end
function K.clamp(v,lo,hi) return math.max(lo,math.min(hi,v)) end
function K.active(nodes)
    return type(nodes)=='table' and nodes[K.NODE]==true
end
-- Additive percentage points: 10% base, 15% at I, 20% at II.
-- Both bonuses require their parents, so orphaned node flags cannot grant a proc.
function K.chance(nodes)
    if not K.active(nodes) then return 0 end
    local chance=K.CHANCE
    if nodes[K.BONUS1] == true then
        chance=chance+K.BONUS
        if nodes[K.BONUS2] == true then chance=chance+K.BONUS end
    end
    return chance
end
function K.roll(nodes)
    local chance=K.chance(nodes)
    if chance<=0 then return false end
    if ZombRand then return ZombRand(100)<math.floor(chance*100+0.5) end
    if ZombRandFloat then return ZombRandFloat(0,1)<chance end
    return math.random()<chance
end
function K.factor(value,fallback,lo,hi)
    value=tonumber(value)
    return K.finite(value) and K.clamp(value,lo,hi) or fallback
end
-- Return the already-reduced cost actually charged to this bar. Only that
-- cost can be refunded, so a proc cannot create extra endurance/recovery.
function K.drain(before,after,factor)
    if not K.finite(before) or not K.finite(after) or after>=before then return after,0 end
    local adjusted=K.clamp(before+(after-before)*K.factor(factor,1,0.05,5),0,1)
    return adjusted,math.max(0,before-adjusted)
end
return K
