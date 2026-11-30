-- Fight service: an off-screen fight between two groups, the way A-Life's OfflineCombat
-- settles squad fights: power = sum(health x weapon score) x (0.65 + 0.7 x morale) x a
-- 0.82-1.18 wobble; the loser loses 1 (2 if outmatched 2:1), the winner 1 if it was
-- close (ratio under 1.3). A member's own weapon (member.weapon, a full type) scores
-- instead of their profile's. Groups: { members = { { profileId, health, weapon? } }, morale }.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local F = {}
J.FightService = F

function F.score(member)
    local combat, catalog = ProjectALife and ProjectALife.OfflineCombat, ProjectALife and ProjectALife.Catalog
    local primary = member.weapon
    if primary == nil and catalog and type(catalog.npc) == "function" then
        local ok, profile = pcall(catalog.npc, member.profileId)
        primary = ok and type(profile) == "table" and type(profile.weapons) == "table" and profile.weapons.primary or nil
    end
    if combat and type(combat.weaponScore) == "function" then
        local ok, score = pcall(combat.weaponScore, primary)
        if ok and tonumber(score) then return score end
    end
    return 3
end

function F.power(group, wobble)
    local total = 0
    for _, member in ipairs(group.members or {}) do
        total = total + math.max(0.1, (tonumber(member.health) or 100) / 100) * F.score(member)
    end
    return total * (0.65 + (tonumber(group.morale) or 0.65) * 0.7) * (tonumber(wobble) or 1)
end

local function roll()
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return math.random()
end

-- One round. Returns { attackersWin, ratio, attackerCasualties, defenderCasualties }.
function F.round(attack, defend, defendFactor, rolls)
    rolls = rolls or { roll(), roll() }
    local a = F.power(attack, 0.82 + 0.36 * rolls[1])
    local d = F.power(defend, 0.82 + 0.36 * rolls[2]) * (tonumber(defendFactor) or 1)
    local win = a > d
    local ratio = win and a / math.max(0.01, d) or d / math.max(0.01, a)
    local loser = win and #(defend.members or {}) or #(attack.members or {})
    local winner = win and #(attack.members or {}) or #(defend.members or {})
    local lost = math.min(loser, ratio > 2 and 2 or 1)
    local won = (ratio < 1.3 and winner > 1) and 1 or 0
    return { attackersWin = win, ratio = ratio,
        attackerCasualties = win and won or lost, defenderCasualties = win and lost or won }
end

return F
