-- Unified RPG random-box zombie drop chance (SP and MP).
-- Exactly one box item type is generated; old boxes remain openable for saves.
local Chance = {}
local DEFAULT = 2.0 -- default chance of one unified box per zombie kill
-- v0.10.101: the base box chance is fixed (no world setting): boxes drop only for the Mystery Box
-- specialization (PRPGE_BoxSalvage), which raises it to 3 / 3.5 / 4%.
local function percent()
    local value = DEFAULT
    if not value or value ~= value or value == math.huge or value == -math.huge then
        return DEFAULT
    end
    -- Convert the old unreleased 1.10.00 sandbox default to the nerfed default.
    if math.abs(value - 2.11) < 0.00001 then value = DEFAULT end
    return math.max(0, math.min(100, value))
end
function Chance.getRate() return percent() end
-- Legacy access kept for any code reading the previous shared module API.
function Chance.getRates() return percent(), 0, 0 end
local function random01()
    if ZombRandFloat then return ZombRandFloat(0.0, 1.0) end
    if ZombRand then return ZombRand(100000000) / 100000000.0 end
    return math.random()
end
-- Returns 'Normal' only as a compatibility label for the single physical box.
function Chance.roll(value)
    local r = tonumber(value)
    if r == nil then r = random01() end
    if r < percent()/100 then return 'Normal' end
    return nil
end
return Chance
