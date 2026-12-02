if isClient() then return end

RealLimbsWrap.keep({
    name = "A-Life's strikeZombie (NPC blows on zombies)",
    get = function() return ProjectALife and ProjectALife.Combat end,
    key = "strikeZombie",
    ready = function() return RealLimbs_npcStrike ~= nil and RealLimbs_npcStrikeBefore ~= nil end,
    before = function(shell, zombie)
        if zombie then RealLimbs_npcStrikeBefore(zombie) end
    end,
    after = function(shell, zombie, weapon, struck)
        if struck == true and zombie and shell then RealLimbs_npcStrike(zombie, shell, weapon) end
        return struck
    end,
})

RealLimbsWrap.keep({
    name = "A-Life's attackIncapacitated (no fighting while down)",
    get = function() return ProjectALife and ProjectALife.Combat end,
    key = "attackIncapacitated",
    ready = function() return RealLimbs_npcStunned ~= nil end,
    after = function(shell, _, _, unable)
        if unable or not shell then return unable end
        if RealLimbs_npcStunned(shell) then return true end
        return unable
    end,
})

