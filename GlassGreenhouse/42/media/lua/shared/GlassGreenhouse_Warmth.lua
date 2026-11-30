-- Warm air under the glass, for the player and the thermometer: a sunny day +17 degrees over the air outside,
-- an overcast one +5, the night +2, blended by daylight and cloud. Crops don't read air temperature (only
-- the season's), so this is about people only.
--
-- Done with the game's own heat sources, the kind a lit stove adds: one per tile under a glass roof near a
-- player, radius 1 so it warms just its tile. On its tile a source gives its temperature plus an offset
-- (IsoCell.getHeatSourceHighestTemperature): (air - 30) held within -15..5 outside a room, -7..7 in one; the
-- source's temperature is picked so that comes out at the air outside plus the bonus. Heat sources are not
-- saved and live in each machine's cell, so this runs on the server and on every client alike.

require "GlassGreenhouse"

local RADIUS = 15       -- tiles around a player searched for glass roofs
local SUNNY = 17        -- degrees over the air outside on a clear day
local OVERCAST = 5      -- ... on a fully clouded one
local NIGHT = 2         -- ... at night
local CEILING = 32      -- no warmer than this under the glass (unless it is outside): summer sun stays bearable

local sources = {}      -- "x,y,z" -> IsoHeatSource

local function players()
    local list = {}
    if isServer() then
        local online = getOnlinePlayers()
        for i = 0, online:size() - 1 do table.insert(list, online:get(i)) end
    else
        for i = 0, getNumActivePlayers() - 1 do
            local player = getSpecificPlayer(i)
            if player then table.insert(list, player) end
        end
    end
    return list
end

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

-- Degrees the glass adds over the air outside right now.
local function bonus()
    local climate = getClimateManager()
    local daylight = clamp(climate:getDayLightStrength(), 0, 1)
    local clouds = clamp(climate:getCloudIntensity(), 0, 1)
    local day = OVERCAST + (SUNNY - OVERCAST) * (1 - clouds)
    return NIGHT + (day - NIGHT) * daylight
end

-- The heat source temperature that makes a tile come out at the air outside plus the bonus.
local function sourceTemperature(square, outside, add)
    local wanted = math.max(outside, math.min(outside + add, CEILING))
    local offset = outside - 30
    if square:isInARoom() then
        offset = clamp(offset, -7, 7)
    else
        offset = clamp(offset, -15, 5)
    end
    return math.floor(wanted - offset + 0.5)
end

local function update()
    local cell = getCell()
    if not cell then return end
    local outside = getClimateManager():getTemperature()
    local add = bonus()
    local seen = {}
    for _, player in ipairs(players()) do
        local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
        for x = px - RADIUS, px + RADIUS do
            for y = py - RADIUS, py + RADIUS do
                local key = x .. "," .. y .. "," .. pz
                if not seen[key] then
                    local square = cell:getGridSquare(x, y, pz)
                    local above = square and cell:getGridSquare(x, y, pz + 1)
                    if above and GlassGreenhouse.hasRoof(above) then
                        seen[key] = true
                        local temperature = sourceTemperature(square, outside, add)
                        local source = sources[key]
                        if source then
                            source:setTemperature(temperature)
                        else
                            source = IsoHeatSource.new(x, y, pz, 1, temperature)
                            cell:addHeatSource(source)
                            sources[key] = source
                        end
                    end
                end
            end
        end
    end
    -- roofs taken down or left behind
    for key, source in pairs(sources) do
        if not seen[key] then
            cell:removeHeatSource(source)
            sources[key] = nil
        end
    end
end

local function safeUpdate()
    local ok, err = pcall(update)
    if not ok then print("[GlassGreenhouse] warmth update failed: " .. tostring(err)) end
end

Events.EveryOneMinute.Add(safeUpdate)
