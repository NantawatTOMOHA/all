-- B42.21: configurable drop odds for Blood / Sacrifice / Soul collectors.
-- Defaults are exactly the original separate per-kill probabilities.
local Chance = {}
local CONFIG = {
    Evil_Blood = {key='EvilBloodDropPercent', default=5.0},
    Evil_Sacrifice = {key='EvilSacrificeDropPercent', default=0.05},
    Evil_Soul = {key='EvilSoulDropPercent', default=0.1},
}
function Chance.getPercent(itemKey)
    local config=CONFIG[itemKey]
    if not config then return 0 end
    local group=SandboxVars and SandboxVars.RPGSkillTree
    local value=tonumber(group and group[config.key])
    if not value or value ~= value or value == math.huge or value == -math.huge then
        return config.default
    end
    return math.max(0, math.min(100, value))
end
function Chance.getProbability(itemKey)
    return Chance.getPercent(itemKey)/100.0
end
return Chance
