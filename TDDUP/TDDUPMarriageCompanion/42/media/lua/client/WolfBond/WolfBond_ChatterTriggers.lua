require "WolfBond/WolfBond_DialogueExtension"
-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.ChatterTriggers = WolfBond.ChatterTriggers or {
    loaded = true,
    version = "v1.0k-radio-distance-bypass-v28cj",
    tick = 0,
    contextRegistered = false
}

WolfBond.ChatterTriggers.loaded = true
WolfBond.ChatterTriggers.version = "v1.0m-hf77-group-sighting-episode"

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.chatterTriggersEnabled = WolfBond.Config.chatterTriggersEnabled ~= false
WolfBond.Config.chatterTriggersContext = WolfBond.Config.chatterTriggersContext == true
WolfBond.Config.chatterTriggersDebug = WolfBond.Config.chatterTriggersDebug == true
WolfBond.Config.chatterTriggersVerboseSkips = WolfBond.Config.chatterTriggersVerboseSkips == true
WolfBond.Config.chatterTriggersIntervalTicks = 600
WolfBond.Config.chatterTriggersGlobalCooldownMinutes = 15
WolfBond.Config.chatterTriggersPairMaxDistance = tonumber(WolfBond.Config.chatterTriggersPairMaxDistance) or 8.0
WolfBond.Config.chatterTriggersSafeIdleDistance = tonumber(WolfBond.Config.chatterTriggersSafeIdleDistance) or 4.5
WolfBond.Config.chatterTriggersZombieRadius = tonumber(WolfBond.Config.chatterTriggersZombieRadius) or 18
WolfBond.Config.chatterTriggersChancePercent = 55
WolfBond.Config.chatterTriggersOutdoorsTooLongHours = tonumber(WolfBond.Config.chatterTriggersOutdoorsTooLongHours) or 6
WolfBond.Config.chatterTriggersHotTempC = tonumber(WolfBond.Config.chatterTriggersHotTempC) or 27
WolfBond.Config.chatterTriggersBodyHotTempC = tonumber(WolfBond.Config.chatterTriggersBodyHotTempC) or 38.2
WolfBond.Config.chatterTriggersColdTempC = tonumber(WolfBond.Config.chatterTriggersColdTempC) or 5
WolfBond.Config.chatterTriggersDarkLightThreshold = tonumber(WolfBond.Config.chatterTriggersDarkLightThreshold) or 0.35
WolfBond.Config.chatterTriggersSurvivalEnabled = WolfBond.Config.chatterTriggersSurvivalEnabled ~= false
WolfBond.Config.chatterTriggersSicknessMoodEnabled = WolfBond.Config.chatterTriggersSicknessMoodEnabled ~= false
WolfBond.Config.chatterTriggersMilestonesEnabled = WolfBond.Config.chatterTriggersMilestonesEnabled ~= false
WolfBond.Config.chatterTriggersCombatEnabled = WolfBond.Config.chatterTriggersCombatEnabled ~= false
WolfBond.Config.chatterTriggersCombatFollowOnly = WolfBond.Config.chatterTriggersCombatFollowOnly ~= false
WolfBond.Config.chatterTriggersCombatMaxDistance = tonumber(WolfBond.Config.chatterTriggersCombatMaxDistance) or 20.0
WolfBond.Config.chatterTriggersInjuryEnabled = WolfBond.Config.chatterTriggersInjuryEnabled ~= false
WolfBond.Config.chatterTriggersHygieneAutoEnabled = WolfBond.Config.chatterTriggersHygieneAutoEnabled ~= false
WolfBond.Config.chatterTriggersVehicleEnabled = WolfBond.Config.chatterTriggersVehicleEnabled ~= false
WolfBond.Config.chatterTriggersWIFSignalsEnabled = false
WolfBond.Config.chatterTriggersCombatThreatRadius = tonumber(WolfBond.Config.chatterTriggersCombatThreatRadius) or 16
WolfBond.Config.chatterTriggersVisualBloodThreshold = tonumber(WolfBond.Config.chatterTriggersVisualBloodThreshold) or 45
WolfBond.Config.chatterTriggersVisualDirtThreshold = tonumber(WolfBond.Config.chatterTriggersVisualDirtThreshold) or 45
WolfBond.Config.chatterTriggersCleanlinessLowThreshold = tonumber(WolfBond.Config.chatterTriggersCleanlinessLowThreshold) or 0.45
WolfBond.Config.chatterTriggersVehicleLowFuelRatio = tonumber(WolfBond.Config.chatterTriggersVehicleLowFuelRatio) or 0.18
WolfBond.Config.chatterTriggersHungerThreshold = tonumber(WolfBond.Config.chatterTriggersHungerThreshold) or 0.22
WolfBond.Config.chatterTriggersThirstThreshold = tonumber(WolfBond.Config.chatterTriggersThirstThreshold) or 0.22
WolfBond.Config.chatterTriggersFatigueThreshold = tonumber(WolfBond.Config.chatterTriggersFatigueThreshold) or 0.30
WolfBond.Config.chatterTriggersBoredomThreshold = tonumber(WolfBond.Config.chatterTriggersBoredomThreshold) or 60
WolfBond.Config.chatterTriggersUnhappinessThreshold = tonumber(WolfBond.Config.chatterTriggersUnhappinessThreshold) or 65
WolfBond.Config.chatterTriggersSicknessThreshold = tonumber(WolfBond.Config.chatterTriggersSicknessThreshold) or 0.22
WolfBond.Config.chatterTriggersFoodSicknessThreshold = tonumber(WolfBond.Config.chatterTriggersFoodSicknessThreshold) or 20


local function TDDUP_relaxationHygieneSupportActive()
    -- Household washing is explicit-only in v1.1; there is no autonomous Relax hygiene owner.
    return false
end

require "WolfBond/WolfBond_ChatterFramework"

local Triggers = WolfBond.ChatterTriggers
local STORE_KEY = "WolfBond_ChatterTriggerMemory"

local function log(msg)
    if WolfBond.Config.chatterTriggersDebug == true then
        print("WolfBond_ChatterTriggers: " .. tostring(msg))
    end
end

local function verbose(msg)
    if WolfBond.Config.chatterTriggersVerboseSkips == true then
        log(msg)
    end
end

local function safe(label, fn, fallback)
    local ok, a, b, c, d = pcall(fn)
    if ok then return a, b, c, d end
    verbose("safe failed label=" .. tostring(label) .. " err=" .. tostring(a))
    return fallback
end

local function nowHours()
    if WolfBond.nowHours then return WolfBond.nowHours() end
    return safe("nowHours", function()
        local gt = getGameTime and getGameTime() or nil
        if gt and gt.getWorldAgeHours then return tonumber(gt:getWorldAgeHours()) or 0 end
        return 0
    end, 0)
end

local function getMemory()
    local data = nil
    if ModData and ModData.getOrCreate then
        data = safe("ModData.getOrCreate", function() return ModData.getOrCreate(STORE_KEY) end, nil)
    end
    if type(data) ~= "table" then
        Triggers.memory = Triggers.memory or {}
        data = Triggers.memory
    end

    data.version = Triggers.version
    data.lastGlobalAt = tonumber(data.lastGlobalAt) or -99999
    data.lastByKey = data.lastByKey or {}
    data.lastStatus = data.lastStatus or {}
    return data
end

local function transmitMemory()
    if ModData and ModData.transmit then
        safe("ModData.transmit", function() ModData.transmit(STORE_KEY) end, nil)
    end
end

local function randomInt(maxExclusive)
    maxExclusive = tonumber(maxExclusive) or 0
    if maxExclusive <= 0 then return 0 end
    if ZombRand then
        local v = safe("ZombRand", function() return ZombRand(maxExclusive) end, nil)
        if tonumber(v) then return tonumber(v) end
    end
    return math.random(0, maxExclusive - 1)
end

local function percentRoll(percent)
    percent = tonumber(percent) or 0
    if percent >= 100 then return true end
    if percent <= 0 then return false end
    return randomInt(100) < percent
end

local function getPairActors()
    if not WolfBond.BondIdentity or not WolfBond.BondIdentity.getActivePairRecord then
        return nil, nil, nil, "missing_bond_identity"
    end

    local pairRecord = safe("getActivePairRecord", function()
        return WolfBond.BondIdentity.getActivePairRecord()
    end, nil)

    if not pairRecord then return nil, nil, nil, "no_active_pair" end
    if not WolfBond.BondIdentity.findCharacterByKey then return pairRecord, nil, nil, "missing_find_character" end

    local spouseA = safe("findSpouseA", function()
        return WolfBond.BondIdentity.findCharacterByKey(pairRecord.spouseAKey)
    end, nil)

    local spouseB = safe("findSpouseB", function()
        return WolfBond.BondIdentity.findCharacterByKey(pairRecord.spouseBKey)
    end, nil)

    if not spouseA or not spouseB then return pairRecord, spouseA, spouseB, "missing_spouse_actor" end
    return pairRecord, spouseA, spouseB, "ok"
end

local function isDead(character)
    if not character then return true end
    local dead = safe("isDead", function()
        if character.isDead then return character:isDead() end
        if character.isAlive then return not character:isAlive() end
        return false
    end, false)
    return dead == true
end

local function getX(character)
    return safe("getX", function() return tonumber(character:getX()) end, nil)
end

local function getY(character)
    return safe("getY", function() return tonumber(character:getY()) end, nil)
end

local function getZ(character)
    return safe("getZ", function() return tonumber(character:getZ()) or 0 end, 0)
end

local function distance(a, b)
    if not a or not b then return 99999 end
    local ax, ay, az = getX(a), getY(a), getZ(a)
    local bx, by, bz = getX(b), getY(b), getZ(b)
    if not ax or not ay or not bx or not by then return 99999 end
    local dx, dy, dz = ax - bx, ay - by, (az or 0) - (bz or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function normalizeFrameworkOrder(value)
    local s = tostring(value or ""):lower():gsub("%s+", ""):gsub("_", ""):gsub("%-", "")
    if s == "follow" or s == "following" then return "follow" end
    if s == "relax" or s == "relaxing" or s == "relaxselfcare" or s == "selfcare" then return "relax" end
    if s == "guard" or s == "guardposition" or s == "holdguard" or s == "holdguardposition" then return "guard" end
    if s == "stay" or s == "stayhere" or s == "hold" then return "stay" end
    return s
end

local function characterOrder(character)
    local order = nil
    if TDDUPCompanionCore and TDDUPCompanionCore.state then
        local st = TDDUPCompanionCore.state
        if st.npc == character or st.npc == nil then
            local brain = st.brain
            if brain then order = brain.order or brain.state or brain.requestedOrder end
            order = order or st.order or st.mode or st.currentOrder
        end
    end
    if character and character.getModData then
        local md = safe("character.getModData.order", function() return character:getModData() end, nil)
        if md then
            order = order or md.wolfCompanionFrameworkRequestedOrder or md.TDDUP_Order or md.wolfCompanionCommand
            if md.wolfCompanionRelaxMode == true then order = "relax" end
            if md.wolfCompanionGuardMode == true then order = "guard" end
            if md.wolfCompanionStayMode == true then order = "stay" end
        end
    end
    return normalizeFrameworkOrder(order or "")
end

local function pairAllowsCombatChatter(a, b, dist)
    if WolfBond.Config.chatterTriggersCombatFollowOnly ~= true then return true, "follow_gate_disabled" end
    if dist > (tonumber(WolfBond.Config.chatterTriggersCombatMaxDistance) or 20.0) then
        return false, "combat_chatter_too_far"
    end

    -- If either partner is the framework spouse and is not in Follow, suppress public
    -- combat scenes. Relax/Hold/Guard should not shout "running from pressure" lines.
    local oa = characterOrder(a)
    local ob = characterOrder(b)
    if oa ~= "" and oa ~= "follow" then return false, "spouse_order_" .. tostring(oa) end
    if ob ~= "" and ob ~= "follow" then return false, "spouse_order_" .. tostring(ob) end
    return true, "ok"
end

local function getSquare(character)
    if not character then return nil end
    return safe("getCurrentSquare", function()
        if character.getCurrentSquare then return character:getCurrentSquare() end
        return nil
    end, nil)
end

local function isOutside(character)
    local sq = getSquare(character)
    if not sq then return false end
    return safe("square.isOutside", function()
        if sq.isOutside then return sq:isOutside() == true end
        return false
    end, false) == true
end

local function isInside(character)
    local sq = getSquare(character)
    if not sq then return false end
    if isOutside(character) then return false end
    local building = safe("square.getBuilding", function()
        if sq.getBuilding then return sq:getBuilding() end
        return nil
    end, nil)
    return building ~= nil
end

local function inVehicle(character)
    if not character then return false end
    return safe("getVehicle", function()
        if character.getVehicle then return character:getVehicle() ~= nil end
        return false
    end, false) == true
end

local function isAsleep(character)
    if not character then return false end
    return safe("isAsleep", function()
        if character.isAsleep then return character:isAsleep() == true end
        return false
    end, false) == true
end

local function queueBusy()
    if TDDUPHousehold and TDDUPHousehold.state and TDDUPHousehold.state.active == true then
        return true, "household_command_active"
    end
    if WolfBond.PairedDialogue and type(WolfBond.PairedDialogue.queue) == "table" and #WolfBond.PairedDialogue.queue > 0 then
        return true, "paired_dialogue_queue_busy"
    end
    return false, "ok"
end

local function zombieCountNear(character, radius)
    radius = tonumber(radius) or 18
    local cx, cy, cz = getX(character), getY(character), getZ(character)
    if not cx or not cy then return nil, "missing_character_position" end
    local cell = getCell and getCell() or nil
    if not cell or not cell.getZombieList then return nil, "missing_zombie_list" end

    return safe("zombieCountNear", function()
        local zombies = cell:getZombieList()
        if not zombies then return nil, "nil_zombie_list" end
        local count = 0
        local size = zombies.size and zombies:size() or 0
        for i = 0, size - 1 do
            local z = zombies:get(i)
            if z and (not z.isDead or not z:isDead()) and not WolfBond.DialogueExtension.protectedActor(z) then
                local zx = z.getX and z:getX() or nil
                local zy = z.getY and z:getY() or nil
                local zz = z.getZ and z:getZ() or 0
                if zx and zy and math.abs((zz or 0) - (cz or 0)) <= 1 then
                    local dx = zx - cx
                    local dy = zy - cy
                    if (dx * dx + dy * dy) <= (radius * radius) then
                        count = count + 1
                    end
                end
            end
        end
        return count, "ok"
    end, nil)
end

local function noZombiesNearby(a, radius)
    local count, reason = zombieCountNear(a, radius)
    if count == nil then return false, reason or "unknown_zombies" end
    if count > 0 then return false, "zombies_nearby:" .. tostring(count) end
    return true, "ok"
end

local function getAirTemperature()
    return safe("airTemperature", function()
        local cm = getClimateManager and getClimateManager() or nil
        if cm then
            if cm.getAirTemperature then return tonumber(cm:getAirTemperature()) end
            if cm.getTemperature then return tonumber(cm:getTemperature()) end
            if cm.getAirFrontStrength then return tonumber(cm:getAirFrontStrength()) end
        end
        return nil
    end, nil)
end

local function isRaining()
    local rm = RainManager
    if rm and rm.isRaining then
        local ok, value = pcall(function() return rm:isRaining() end)
        if ok then return value == true end
        ok, value = pcall(function() return rm.isRaining() end)
        if ok then return value == true end
    end
    return safe("isRaining", function()
        local cm = getClimateManager and getClimateManager() or nil
        if cm and cm.isRaining then return cm:isRaining() == true end
        return false
    end, false) == true
end

local function isStorming()
    return safe("isStorming", function()
        local cm = getClimateManager and getClimateManager() or nil
        if cm then
            if cm.isThunderStorming then return cm:isThunderStorming() == true end
            if cm.getThunderStorm then
                local storm = cm:getThunderStorm()
                if storm then
                    if storm.isRunning then return storm:isRunning() == true end
                    if storm.isThunderStorming then return storm:isThunderStorming() == true end
                end
            end
            if cm.getWeatherPeriod then
                local period = cm:getWeatherPeriod()
                if period then
                    local s = tostring(period)
                    if string.find(string.lower(s), "storm") then return true end
                end
            end
        end
        return false
    end, false) == true
end

local function getLightLevel(character)
    local sq = getSquare(character)
    if not sq then return nil end
    return safe("lightLevel", function()
        if sq.getLightLevel then
            local ok, value = pcall(function() return sq:getLightLevel(0) end)
            if ok and tonumber(value) then return tonumber(value) end
            ok, value = pcall(function() return sq:getLightLevel() end)
            if ok and tonumber(value) then return tonumber(value) end
        end
        return nil
    end, nil)
end

local function isWoods(character)
    local sq = getSquare(character)
    if not sq then return false end
    return safe("isWoods", function()
        local zone = sq.getZone and sq:getZone() or nil
        if zone and zone.getType then
            local t = tostring(zone:getType() or ""):lower()
            return t == "forest" or t == "deepforest" or t == "vegetation" or t == "woods"
        end
        return false
    end, false) == true
end

local function hasCorpseNearby(character, radius)
    radius = tonumber(radius) or 6
    local sq = getSquare(character)
    if not sq then return false end
    return safe("hasCorpseNearby", function()
        local cell = getCell and getCell() or nil
        if not cell or not cell.getGridSquare then return false end
        local x, y, z = math.floor(getX(character) or 0), math.floor(getY(character) or 0), math.floor(getZ(character) or 0)
        for dx = -radius, radius do
            for dy = -radius, radius do
                local s = cell:getGridSquare(x + dx, y + dy, z)
                if s then
                    if s.getDeadBody and s:getDeadBody() then return true end
                    if s.getStaticMovingObjects then
                        local smo = s:getStaticMovingObjects()
                        if smo and smo.size then
                            for i = 0, smo:size() - 1 do
                                local obj = smo:get(i)
                                local cn = obj and obj.getClass and tostring(obj:getClass()) or tostring(obj)
                                if string.find(string.lower(cn), "deadbody") or string.find(string.lower(cn), "corpse") then
                                    return true
                                end
                            end
                        end
                    end
                end
            end
        end
        return false
    end, false) == true
end

local function nearHeatSource(character, radius)
    radius = tonumber(radius) or 4
    local cell = getCell and getCell() or nil
    if not cell or not cell.getGridSquare then return false end
    local x, y, z = math.floor(getX(character) or 0), math.floor(getY(character) or 0), math.floor(getZ(character) or 0)

    return safe("nearHeatSource", function()
        for dx = -radius, radius do
            for dy = -radius, radius do
                local sq = cell:getGridSquare(x + dx, y + dy, z)
                if sq and sq.getObjects then
                    local objects = sq:getObjects()
                    if objects and objects.size then
                        for i = 0, objects:size() - 1 do
                            local obj = objects:get(i)
                            local text = ""
                            if obj then
                                text = text .. " " .. tostring(obj)
                                if obj.getName then text = text .. " " .. tostring(obj:getName()) end
                                if obj.getObjectName then text = text .. " " .. tostring(obj:getObjectName()) end
                                if obj.getSprite then
                                    local sprite = obj:getSprite()
                                    if sprite and sprite.getName then
                                        text = text .. " " .. tostring(sprite:getName())
                                    end
                                end
                            end
                            text = string.lower(text)
                            if string.find(text, "campfire")
                                or string.find(text, "fireplace")
                                or string.find(text, "woodstove")
                                or string.find(text, "wood stove")
                                or string.find(text, "barbecue")
                                or string.find(text, "bbq") then
                                return true
                            end
                        end
                    end
                end
            end
        end
        return false
    end, false) == true
end

local function getStats(character)
    if not character then return nil end
    return safe("getStats", function()
        if character.getStats then return character:getStats() end
        return nil
    end, nil)
end

local function getBodyDamage(character)
    if not character then return nil end
    return safe("getBodyDamage", function()
        if character.getBodyDamage then return character:getBodyDamage() end
        return nil
    end, nil)
end

local function statValue(character, key)
    local stats = getStats(character)
    if not stats then return nil end

    return safe("statValue." .. tostring(key), function()
        -- v28hx / Build 42.20: Stats values are unified behind CharacterStat.
        if CharacterStat and stats.get then
            local enum = nil
            if key == "hunger" then enum = CharacterStat.HUNGER
            elseif key == "thirst" then enum = CharacterStat.THIRST
            elseif key == "fatigue" then enum = CharacterStat.FATIGUE
            elseif key == "stress" then enum = CharacterStat.STRESS
            elseif key == "panic" then enum = CharacterStat.PANIC
            elseif key == "boredom" then enum = CharacterStat.BOREDOM
            elseif key == "sickness" then enum = CharacterStat.SICKNESS
            end
            if enum then
                local value = tonumber(stats:get(enum))
                if value ~= nil then return value end
            end
        end

        -- Compatibility fallback for older/bridged Stats surfaces.
        if key == "hunger" and stats.getHunger then return tonumber(stats:getHunger()) end
        if key == "thirst" and stats.getThirst then return tonumber(stats:getThirst()) end
        if key == "fatigue" and stats.getFatigue then return tonumber(stats:getFatigue()) end
        if key == "stress" and stats.getStress then return tonumber(stats:getStress()) end
        if key == "panic" and stats.getPanic then return tonumber(stats:getPanic()) end
        if key == "boredom" and stats.getBoredom then return tonumber(stats:getBoredom()) end
        if key == "sickness" and stats.getSickness then return tonumber(stats:getSickness()) end
        return nil
    end, nil)
end

local function bodyValue(character, key)
    local bd = getBodyDamage(character)
    if not bd then return nil end

    return safe("bodyValue." .. tostring(key), function()
        if key == "boredom" and bd.getBoredomLevel then return tonumber(bd:getBoredomLevel()) end
        if key == "unhappiness" and bd.getUnhappynessLevel then return tonumber(bd:getUnhappynessLevel()) end
        if key == "unhappiness" and bd.getUnhappinessLevel then return tonumber(bd:getUnhappinessLevel()) end
        if key == "foodSickness" and bd.getFoodSicknessLevel then return tonumber(bd:getFoodSicknessLevel()) end
        if key == "temperature" and bd.getTemperature then return tonumber(bd:getTemperature()) end
        if key == "infection" and bd.getInfectionLevel then return tonumber(bd:getInfectionLevel()) end
        if key == "pain" and bd.getPainLevel then return tonumber(bd:getPainLevel()) end
        return nil
    end, nil)
end

local function maxNumber(a, b)
    a, b = tonumber(a), tonumber(b)
    if a and b then return math.max(a, b) end
    return a or b
end

local function maxStat(a, b, key)
    return maxNumber(statValue(a, key), statValue(b, key))
end

local function maxBody(a, b, key)
    return maxNumber(bodyValue(a, key), bodyValue(b, key))
end

local function anyRunningOrSprinting(a, b)
    local function running(c)
        if not c then return false end
        return safe("runningOrSprinting", function()
            if c.isSprinting and c:isSprinting() == true then return true end
            if c.isRunning and c:isRunning() == true then return true end
            if c.isPlayerMoving and c:isPlayerMoving() == true and c.getVariableBoolean then
                if c:getVariableBoolean("IsRunning") == true or c:getVariableBoolean("isRunning") == true then return true end
            end
            return false
        end, false) == true
    end
    return running(a) or running(b)
end

local function partMethodBool(part, names)
    if not part then return false end
    for i = 1, #names do
        local name = names[i]
        local fn = part[name]
        if type(fn) == "function" then
            local ok, value = pcall(fn, part)
            if ok and value == true then return true end
        end
    end
    return false
end

local function partMethodNumber(part, names)
    if not part then return 0 end
    for i = 1, #names do
        local name = names[i]
        local fn = part[name]
        if type(fn) == "function" then
            local ok, value = pcall(fn, part)
            value = ok and tonumber(value) or nil
            if value and value > 0 then return value end
        end
    end
    return 0
end

local function partBandageType(part)
    if not part then return "" end
    local names = { "getBandageType", "getBandageItem", "getBandageName" }
    for i = 1, #names do
        local fn = part[names[i]]
        if type(fn) == "function" then
            local ok, value = pcall(fn, part)
            if ok and value ~= nil and tostring(value) ~= "" and tostring(value) ~= "nil" then
                return tostring(value)
            end
        end
    end
    return ""
end

local function bodyPartManaged(part)
    if not part then return false, false end
    local bandaged = partMethodBool(part, {
        "bandaged", "Bandaged", "isBandaged", "IsBandaged", "HasBandage", "hasBandage"
    })
    if partMethodNumber(part, { "getBandageLife", "getBandagePower", "getBandageHealth" }) > 0 then bandaged = true end
    if partBandageType(part) ~= "" then bandaged = true end

    local stitched = partMethodBool(part, {
        "stitched", "Stitched", "isStitched", "IsStitched", "HasStitches", "hasStitches"
    })
    if partMethodNumber(part, { "getStitchTime", "getStitchLife" }) > 0 then stitched = true end

    local splinted = partMethodBool(part, {
        "splint", "Splint", "isSplint", "IsSplint", "isSplinted", "IsSplinted", "HasSplint", "hasSplint"
    })
    if partMethodNumber(part, { "getSplintFactor", "getSplintTime", "getSplintLife" }) > 0 then splinted = true end

    local dirty = partMethodBool(part, {
        "isBandageDirty", "IsBandageDirty", "bandageIsDirty", "BandageIsDirty", "isDirtyBandage", "IsDirtyBandage"
    })
    if partMethodNumber(part, { "getBandageDirtyness", "getBandageDirtiness" }) > 0 then dirty = true end

    return (bandaged or stitched or splinted), dirty
end

local function scanBodyParts(character)
    local out = {
        bleeding = false,
        wound = false,
        deep = false,
        scratch = false,
        bite = false,
        burn = false,
        managedWound = false,
        managedFollowup = false
    }
    local bd = getBodyDamage(character)
    if not bd then return out end

    safe("scanBodyParts", function()
        local parts = nil
        if bd.getBodyParts then parts = bd:getBodyParts() end
        if not parts then return end
        local size = 0
        if parts.size then size = parts:size() end

        for i = 0, math.max(0, size - 1) do
            local part = parts:get(i)
            if part then
                local managed, dirtyManaged = bodyPartManaged(part)
                if managed then out.managedWound = true end
                if dirtyManaged then out.managedFollowup = true end

                local bleed = false
                if part.IsBleeding and part:IsBleeding() == true then bleed = true end
                if part.isBleeding and part:isBleeding() == true then bleed = true end
                if part.getBleedingTime and tonumber(part:getBleedingTime()) and tonumber(part:getBleedingTime()) > 0 then bleed = true end
                if bleed then
                    out.wound = true
                    if managed then
                        out.managedWound = true
                    else
                        out.bleeding = true
                    end
                end

                local bitten = false
                if part.IsBitten and part:IsBitten() == true then bitten = true end
                if part.isBitten and part:isBitten() == true then bitten = true end
                if bitten then out.bite = true; out.wound = true end

                local scratched = false
                if part.IsScratched and part:IsScratched() == true then scratched = true end
                if part.isScratched and part:isScratched() == true then scratched = true end
                if part.getScratchTime and tonumber(part:getScratchTime()) and tonumber(part:getScratchTime()) > 0 then scratched = true end
                if scratched then
                    out.wound = true
                    if managed then
                        out.managedWound = true
                    else
                        out.scratch = true
                    end
                end

                local cut = false
                if part.IsDeepWounded and part:IsDeepWounded() == true then cut = true end
                if part.isDeepWounded and part:isDeepWounded() == true then cut = true end
                if part.getDeepWoundTime and tonumber(part:getDeepWoundTime()) and tonumber(part:getDeepWoundTime()) > 0 then cut = true end
                if cut then
                    out.wound = true
                    if managed then
                        out.managedWound = true
                    else
                        out.deep = true
                    end
                end

                local burn = false
                if part.IsBurnt and part:IsBurnt() == true then burn = true end
                if part.isBurnt and part:isBurnt() == true then burn = true end
                if part.getBurnTime and tonumber(part:getBurnTime()) and tonumber(part:getBurnTime()) > 0 then burn = true end
                if burn then
                    out.wound = true
                    if managed then
                        out.managedWound = true
                    else
                        out.burn = true
                    end
                end
            end
        end
    end, nil)

    return out
end

local function actorOverallHealth(character)
    if not character then return 100 end

    local bd = getBodyDamage(character)
    if bd then
        local h = safe("actorOverallHealth", function()
            if bd.getOverallBodyHealth then return bd:getOverallBodyHealth() end
            if bd.getHealth then return bd:getHealth() end
            return 100
        end, 100)
        h = tonumber(h) or 100
        if h <= 1 then h = h * 100 end
        return math.max(0, math.min(100, h))
    end
    return 100
end

local function injuryScore(character)
    if not character then return -1 end
    local scan = scanBodyParts(character)
    local score = 100 - actorOverallHealth(character)

    if scan.bleeding then score = score + 70 end
    if scan.deep then score = score + 55 end
    if scan.bite then score = score + 65 end
    if scan.wound then score = score + 30 end

    local pain = tonumber(bodyValue(character, "pain")) or 0
    score = score + math.min(80, math.max(0, pain))

    return score
end

local function injuryOwnerRole(a, b)
    local scoreA = injuryScore(a)
    local scoreB = injuryScore(b)
    if scoreB > scoreA then
        return "spouseB", scoreB, scoreA
    end
    return "spouseA", scoreA, scoreB
end

local function hasBleedingOrWound(a, b)
    local sa = scanBodyParts(a)
    local sb = scanBodyParts(b)
    return (sa.bleeding or sb.bleeding), (sa.wound or sb.wound), (sa.deep or sb.deep or sa.bite or sb.bite)
end


local function postpartumRecoveryActive(actor)
    if not actor or not actor.getModData then return false end
    local md = safe("postpartum.getModData", function() return actor:getModData() end, nil)
    if not md then return false end
    local recovery = md.TDDUPPostpartumRecovery
    if type(recovery) == "table" and recovery.active == true then return true end
    local core = md.WolfBondPregnancyState
    if type(core) == "table" and core.postpartum == true then return true end
    local feature = md.WolfBondPregnancyFeatureBridge
    if type(feature) == "table" and feature.postpartum == true then return true end
    local private = md.WolfBondPrivatePregnancy
    if type(private) == "table" and private.postpartum == true then return true end
    return false
end

local function postpartumRole(a, b)
    if postpartumRecoveryActive(a) then return "spouseA", a end
    if postpartumRecoveryActive(b) then return "spouseB", b end
    return nil, nil
end

local function bodyTemperatureMax(a, b)
    return maxBody(a, b, "temperature")
end

local function clothingLocationName(item)
    if not item then return "" end
    return string.lower(tostring(safe("clothingLocationName", function()
        if item.getBodyLocation then return item:getBodyLocation() end
        if item.getBodyLocationGroup then return item:getBodyLocationGroup() end
        return ""
    end, "") or ""))
end

local function wornInventoryList(character)
    if not character then return nil end
    return safe("wornInventoryList", function()
        if character.getWornItems then return character:getWornItems() end
        if character.getInventory then return character:getInventory() end
        return nil
    end, nil)
end

local function hasUnderwearOrLowerCover(character)
    if not character then return true end
    return safe("hasUnderwearOrLowerCover", function()
        local worn = character.getWornItems and character:getWornItems() or nil
        if worn and worn.size then
            local size = tonumber(worn:size()) or 0
            if size > 0 then
                for i = 0, size - 1 do
                    local wi = worn:get(i)
                    local item = wi
                    if wi and wi.getItem then item = wi:getItem() end
                    local loc = clothingLocationName(item)
                    if string.find(loc, "underwear") or string.find(loc, "pants") or string.find(loc, "skirt") or string.find(loc, "legs") or string.find(loc, "groin") then
                        return true
                    end
                end
            end
        end

        local inv = character.getInventory and character:getInventory() or nil
        if inv and inv.getItems then
            local items = inv:getItems()
            local size = tonumber(items and items.size and items:size() or 0) or 0
            if size > 0 then
                for i = 0, size - 1 do
                    local item = items:get(i)
                    if item and item.isEquipped and item:isEquipped() == true then
                        local loc = clothingLocationName(item)
                        if string.find(loc, "underwear") or string.find(loc, "pants") or string.find(loc, "skirt") or string.find(loc, "legs") or string.find(loc, "groin") then
                            return true
                        end
                    end
                end
            end
        end

        return false
    end, true)
end

local function noUnderwearSituation(a, b)
    return hasUnderwearOrLowerCover(a) == false or hasUnderwearOrLowerCover(b) == false
end

local function getWorldDaysSurvived()
    return safe("worldDaysSurvived", function()
        local gt = getGameTime and getGameTime() or nil
        if gt and gt.getNightsSurvived then
            local nights = tonumber(gt:getNightsSurvived())
            if nights then return nights end
        end
        local hours = nowHours()
        if hours and hours > 0 then return math.floor(hours / 24) end
        return nil
    end, nil)
end

local function getVehicleObj(character)
    if not character then return nil end
    return safe("getVehicleObj", function()
        if character.getVehicle then return character:getVehicle() end
        return nil
    end, nil)
end

local function sameVehicle(a, b)
    local va = getVehicleObj(a)
    local vb = getVehicleObj(b)
    if va and vb and va == vb then return va end
    return nil
end

local function vehicleFuelRatio(vehicle)
    if not vehicle then return nil end
    return safe("vehicleFuelRatio", function()
        local fuel = nil
        local maxFuel = nil
        if vehicle.getFuel then fuel = tonumber(vehicle:getFuel()) end
        if vehicle.getMaxFuel then maxFuel = tonumber(vehicle:getMaxFuel()) end
        if fuel and maxFuel and maxFuel > 0 then return fuel / maxFuel end
        if fuel and fuel >= 0 and fuel <= 1 then return fuel end
        return nil
    end, nil)
end

local function vehicleEngineRunning(vehicle)
    if not vehicle then return nil end
    return safe("vehicleEngineRunning", function()
        if vehicle.isEngineRunning then return vehicle:isEngineRunning() == true end
        if vehicle.getEngineRunning then return vehicle:getEngineRunning() == true end
        return nil
    end, nil)
end


local function vehicleEngineStateName(vehicle)
    if not vehicle or not vehicle.getEngineState then return nil end
    return safe("vehicleEngineStateName", function()
        local state = vehicle:getEngineState()
        if state == nil then return nil end
        return tostring(state)
    end, nil)
end

local function vehicleStartActuallyFailed(vehicle)
    local state = vehicleEngineStateName(vehicle)
    if not state then return false, "engine_state_unknown" end
    local normalized = string.lower(tostring(state)):gsub("[^a-z]", "")
    return normalized:find("startingfailed", 1, true) ~= nil, tostring(state)
end

local function getHumanVisualTotals(character)
    if not character then return nil, nil end
    return safe("getHumanVisualTotals", function()
        local visual = nil
        if character.getHumanVisual then visual = character:getHumanVisual() end
        if not visual then return nil, nil end
        local blood = nil
        local dirt = nil
        if visual.getTotalBlood then blood = tonumber(visual:getTotalBlood()) end
        if visual.getTotalDirt then dirt = tonumber(visual:getTotalDirt()) end
        return blood, dirt
    end, nil)
end

local function getInventoryWearDirtBlood(character)
    if not character then return nil, nil end
    return safe("getInventoryWearDirtBlood", function()
        local inv = character.getInventory and character:getInventory() or nil
        if not inv or not inv.getItems then return nil, nil end
        local items = inv:getItems()
        if not items or not items.size then return nil, nil end
        local blood = 0
        local dirt = 0
        local known = false
        for i = 0, items:size() - 1 do
            local item = items:get(i)
            if item then
                local worn = false
                if item.isEquipped then worn = item:isEquipped() == true end
                if item.isWorn then worn = worn or item:isWorn() == true end
                if item.getBodyLocation then
                    local loc = item:getBodyLocation()
                    if loc and tostring(loc) ~= "" then worn = true end
                end
                if worn then
                    if item.getBloodLevel then
                        local v = tonumber(item:getBloodLevel())
                        if v then blood = math.max(blood, v); known = true end
                    end
                    if item.getDirtyness then
                        local v = tonumber(item:getDirtyness())
                        if v then dirt = math.max(dirt, v); known = true end
                    elseif item.getDirtynessLevel then
                        local v = tonumber(item:getDirtynessLevel())
                        if v then dirt = math.max(dirt, v); known = true end
                    end
                end
            end
        end
        if known then return blood, dirt end
        return nil, nil
    end, nil)
end

local function maxVisualBloodDirt(a, b)
    local ab, ad = getHumanVisualTotals(a)
    local bb, bd = getHumanVisualTotals(b)
    local awb, awd = getInventoryWearDirtBlood(a)
    local bwb, bwd = getInventoryWearDirtBlood(b)
    local blood = maxNumber(maxNumber(ab, bb), maxNumber(awb, bwb))
    local dirt = maxNumber(maxNumber(ad, bd), maxNumber(awd, bwd))
    return blood, dirt
end

local function getWIFInput(character)
    if WolfBond.getWIFInputs then
        return safe("getWIFInputs", function() return WolfBond.getWIFInputs(character) end, nil)
    end
    return nil
end

local function getWIFConditions(character)
    local inputs = getWIFInput(character)
    if type(inputs) ~= "table" then return nil, inputs end
    if WolfBond.Conditions and WolfBond.Conditions.fromWIFInputs then
        return safe("fromWIFInputs", function() return WolfBond.Conditions.fromWIFInputs(inputs) end, nil), inputs
    end
    return nil, inputs
end

local function maxConditionNumber(ca, cb, key)
    local a = ca and tonumber(ca[key]) or nil
    local b = cb and tonumber(cb[key]) or nil
    return maxNumber(a, b)
end

local function anyConditionBool(ca, cb, key)
    return (ca and ca[key] == true) or (cb and cb[key] == true)
end

-- HF67G3M34: choose the affected spouse from the same per-actor WIF condition
-- that caused the dialogue candidate. This keeps cycle-specific lines attached
-- to the spouse actually experiencing the cycle state.
local function preferredRoleFromCondition(ca, cb, numericKey, boolKey)
    if boolKey then
        local aBool = ca and ca[boolKey] == true
        local bBool = cb and cb[boolKey] == true
        if aBool ~= bBool then return aBool and "spouseA" or "spouseB" end
    end

    if numericKey then
        local a = ca and tonumber(ca[numericKey]) or 0
        local b = cb and tonumber(cb[numericKey]) or 0
        if math.abs(a - b) >= 0.01 then
            return a > b and "spouseA" or "spouseB"
        end
    end
    return nil
end

local function minCleanlinessFromInputs(ia, ib)
    local a = ia and ia.cleanliness and tonumber(ia.cleanliness.score) or nil
    local b = ib and ib.cleanliness and tonumber(ib.cleanliness.score) or nil
    if a and b then return math.min(a, b) end
    return a or b
end

local function maxInputNumber(ia, ib, section, key)
    local a = ia and ia[section] and tonumber(ia[section][key]) or nil
    local b = ib and ib[section] and tonumber(ib[section][key]) or nil
    return maxNumber(a, b)
end


local function keyFor(category, subcategory)
    return tostring(category or "unknown") .. "::" .. tostring(subcategory or "general")
end

local function optionalChatterPercent()
    -- Relax autonomy was removed in the streamlined build. Keep the prior
    -- default casual-chatter rhythm without retaining a dead Relax sandbox knob.
    return 60
end

local function optionalChatterDelayScale()
    local value = optionalChatterPercent()
    if value <= 50 then
        return 1.0 + ((50 - value) / 50.0)
    end
    return 1.0 - (0.5 * ((value - 50) / 50.0))
end

local function cooldownOk(memory, key, minutes)
    minutes = tonumber(minutes) or 60
    if minutes <= 0 then return true, "disabled" end
    local now = nowHours()
    local last = tonumber(memory.lastByKey[key])
    if last and (now - last) < (minutes / 60.0) then
        return false, "cooldown:" .. tostring(math.floor((minutes / 60.0 - (now - last)) * 60 + 0.5)) .. "m"
    end
    return true, "ok"
end

local function globalCooldownOk(memory)
    local minutes = (tonumber(WolfBond.Config.chatterTriggersGlobalCooldownMinutes) or 20)
        * optionalChatterDelayScale()
    local now = nowHours()
    local last = tonumber(memory.lastGlobalAt) or -99999
    if (now - last) < (minutes / 60.0) then
        return false, "global_cooldown"
    end
    return true, "ok"
end

local function markFired(memory, candidate)
    local now = nowHours()
    memory.lastGlobalAt = now
    memory.lastByKey[keyFor(candidate.category, candidate.subcategory)] = now
    if candidate.category == "combat" and candidate.subcategory == "small_group_spotted" then
        memory.smallGroupAlertArmed = false
    end
    memory.lastStatus.lastFired = tostring(candidate.category) .. "/" .. tostring(candidate.subcategory)
    memory.lastStatus.lastFiredAt = now
    transmitMemory()
end

local function addCandidate(list, category, subcategory, severity, reason, cooldownMinutes, weight)
    list[#list + 1] = {
        category = category,
        subcategory = subcategory,
        severity = severity,
        reason = reason or "condition",
        cooldownMinutes = cooldownMinutes or 120,
        weight = weight or 1
    }
end

local function evaluateCandidates(pairRecord, a, b, force)
    local candidates = {}
    local dist = distance(a, b)
    local zCount, zReason = zombieCountNear(a, WolfBond.Config.chatterTriggersZombieRadius)
    local noZombie = zCount ~= nil and zCount <= 0
    -- HF77: one small-group warning per continuous encounter, not once every
    -- 15 game minutes while the same zombies remain in range. A clear scan
    -- rearms the warning for a subsequent encounter; a new save starts armed.
    local groupMemory = getMemory()
    if noZombie then groupMemory.smallGroupAlertArmed = true end

    if isDead(a) or isDead(b) then return candidates, "spouse_dead" end
    if isAsleep(a) or isAsleep(b) then return candidates, "spouse_asleep" end
    local radioBypass = false
    if WolfBond and WolfBond.RadioComms and type(WolfBond.RadioComms.chatterLinkActive) == "function" then
        local okRadio, activeRadio = pcall(function() return WolfBond.RadioComms.chatterLinkActive(a, b) end)
        radioBypass = okRadio == true and activeRadio == true
    end
    if dist > (tonumber(WolfBond.Config.chatterTriggersPairMaxDistance) or 8.0) and radioBypass ~= true then
        return candidates, "too_far:" .. tostring(WolfBond.round3 and WolfBond.round3(dist) or dist)
    end

    local vehicle = sameVehicle(a, b)
    if inVehicle(a) or inVehicle(b) then
        if WolfBond.Config.chatterTriggersVehicleEnabled == true and vehicle then
            addCandidate(candidates, "vehicle_travel", "both_in_vehicle_quiet_drive", 1, "same_vehicle", 240)
            local ratio = vehicleFuelRatio(vehicle)
            if ratio and ratio <= (tonumber(WolfBond.Config.chatterTriggersVehicleLowFuelRatio) or 0.18) then
                addCandidate(candidates, "vehicle_travel", "low_fuel", 2, "fuelRatio=" .. tostring(WolfBond.round3 and WolfBond.round3(ratio) or ratio), 240)
            end
            -- HF67G3M27: an idle/parked engine is not a failed ignition attempt.
            -- Only surface this scene while Build 42 reports StartingFailed.
            local startFailed, engineState = vehicleStartActuallyFailed(vehicle)
            if startFailed == true then
                addCandidate(candidates, "vehicle_travel", "car_fails_to_start", 3, "engine_state=" .. tostring(engineState), 120)
            end
            return candidates, "vehicle_mode"
        end
        return candidates, "in_vehicle"
    end

    if noZombie ~= true then
        if WolfBond.Config.chatterTriggersCombatEnabled == true and zCount and zCount > 0 then
            local combatAllowed, combatReason = pairAllowsCombatChatter(a, b, dist)
            if combatAllowed ~= true then
                return candidates, combatReason
            end
            local panic = maxStat(a, b, "panic") or 0
            local running = anyRunningOrSprinting(a, b)
            if zCount >= 6 or (zCount >= 2 and (running == true or panic >= 30)) then
                addCandidate(candidates, "combat", "running_from_pressure", 4, "zombies_nearby=" .. tostring(zCount) .. " running=" .. tostring(running) .. " panic=" .. tostring(panic), 10)
            elseif zCount >= 3 then
                if force == true or groupMemory.smallGroupAlertArmed ~= false then
                    addCandidate(candidates, "combat", "small_group_spotted", 3, "zombies_nearby=" .. tostring(zCount), 120)
                end
            else
                addCandidate(candidates, "combat", "threat_spotted", 2, "zombies_nearby=" .. tostring(zCount), 12)
            end
            return candidates, "combat_mode"
        end
        return candidates, zReason or "zombies_unknown"
    end

    local temp = getAirTemperature()
    local raining = isRaining()
    local storming = isStorming()
    local aOutside = isOutside(a)
    local bOutside = isOutside(b)
    local aInside = isInside(a)
    local bInside = isInside(b)
    local light = getLightLevel(a)

    local bodyTemp = bodyTemperatureMax(a, b)
    if (temp and temp >= (tonumber(WolfBond.Config.chatterTriggersHotTempC) or 27) and (aOutside or bOutside))
        or (bodyTemp and bodyTemp >= (tonumber(WolfBond.Config.chatterTriggersBodyHotTempC) or 38.2)) then
        addCandidate(candidates, "weather_body", "hot_weather_overheating", 2, "temp=" .. tostring(temp) .. " bodyTemp=" .. tostring(bodyTemp), 45)
    end

    if temp and temp <= (tonumber(WolfBond.Config.chatterTriggersColdTempC) or 5) and (aOutside or bOutside) then
        addCandidate(candidates, "weather_body", "cold_weather_freezing", 2, "temp=" .. tostring(temp), 90)
    end

    if raining and (aOutside or bOutside) then
        addCandidate(candidates, "weather_body", "rain_soaked_miserable", 2, "raining_outside", 90)
    end

    if storming and (aOutside or bOutside) then
        addCandidate(candidates, "weather_body", "storm_thunder", 2, "storming_outside", 120)
    end

    if nearHeatSource(a, 4) or nearHeatSource(b, 4) then
        addCandidate(candidates, "weather_body", "heat_source_campfire_comfort", 1, "near_heat_source", 240)
    end

    if aOutside and bOutside then
        -- v30c WolfForge: do not complain about being outside immediately.
        -- Track continuous outdoors time and only add the "outdoors too long" line after hours, not minutes.
        local memory = getMemory()
        memory.outdoorsTogetherStartAt = memory.outdoorsTogetherStartAt or {}
        local pid = tostring(pairRecord and pairRecord.pairId or "no_pair")
        local startAt = tonumber(memory.outdoorsTogetherStartAt[pid]) or nowHours()
        memory.outdoorsTogetherStartAt[pid] = startAt
        local hoursOutside = math.max(0, nowHours() - startAt)
        if hoursOutside >= (tonumber(WolfBond.Config.chatterTriggersOutdoorsTooLongHours) or 6) then
            addCandidate(candidates, "environment_location", "outdoors_too_long", 1, "both_outside_hours=" .. tostring(hoursOutside), 720)
        end
    else
        local memory = getMemory()
        if memory and memory.outdoorsTogetherStartAt then
            local pid = tostring(pairRecord and pairRecord.pairId or "no_pair")
            memory.outdoorsTogetherStartAt[pid] = nil
        end
    end

    if aInside and bInside then
        addCandidate(candidates, "environment_location", "indoors_safe_shelter", 1, "both_inside_no_zombies", 120)
    end

    if aInside and bInside and light and light <= (tonumber(WolfBond.Config.chatterTriggersDarkLightThreshold) or 0.35) then
        addCandidate(candidates, "environment_location", "dark_room_poor_visibility", 2, "light=" .. tostring(light), 180)
    end

    if hasCorpseNearby(a, 6) or hasCorpseNearby(b, 6) then
        addCandidate(candidates, "environment_location", "corpse_house_bad_interior", 2, "corpse_nearby", 240)
    end

    if (aOutside or bOutside) and (isWoods(a) or isWoods(b)) then
        addCandidate(candidates, "environment_location", "woods_deep_trees", 1, "woods_zone", 360)
    end

    if dist <= (tonumber(WolfBond.Config.chatterTriggersSafeIdleDistance) or 4.5) then
        -- Keep these names aligned with WolfBond_ChatterPack_WeatherEnvironmentSafeIdle.lua.
        -- v25f accidentally referenced old draft aliases ("thinking_quietly", "still_sucks"),
        -- which produced harmless no_scene skips. v25f1 uses only registered subcategories.
        local safeIdleOptions = {
            { subcategory = "quiet_idle_no_zombies", severity = 1 },
            { subcategory = "relationship_reassurance", severity = 1 },
            { subcategory = "future_loss_reflection", severity = 1 },
            { subcategory = "intimate_memory_callback", severity = 1 },
            { subcategory = "friends_family_missing", severity = 2 },
            { subcategory = "outbreak_origin_questions", severity = 1 },
            { subcategory = "apology_regret", severity = 2 },
            { subcategory = "old_world_luxuries", severity = 1 },
            { subcategory = "unchanged_absurdities", severity = 1 }
        }
        local chronology = WolfBond.DialogueExtension
        local cf = WolfBond.ChatterFramework
        local gate = WolfBond.IntroScene
        local introReady = not gate or not gate.canBeginFamilyCommentary or gate.canBeginFamilyCommentary()
        local phaseScenes = introReady and chronology.candidates(pairRecord, cf) or {}
        if #phaseScenes > 0 then
            for i=1,#phaseScenes do
                local item=phaseScenes[i]
                addCandidate(candidates, item.category, item.id, item.severity or 1, item.reason or "dialogue_extension", item.cooldown or 120)
            end
        end
        safeIdleOptions = chronology.idleOptions(safeIdleOptions)
        local idx = randomInt(#safeIdleOptions) + 1
        local opt = safeIdleOptions[idx] or safeIdleOptions[1]
        addCandidate(candidates, "safe_idle", opt.subcategory, opt.severity, "near_safe_idle_no_zombies", 120)
    end

    if raining and aInside and bInside and dist <= (tonumber(WolfBond.Config.chatterTriggersSafeIdleDistance) or 4.5) then
        addCandidate(candidates, "safe_idle", "rain_at_window_indoors", 1, "raining_both_inside", 720)
    end

    -- "Safehouse night" is intentionally broad for this first pass. It requires indoors,
    -- no nearby zombies, and a normal global/category cooldown.
    local hour = safe("getTimeOfDay", function()
        local gt = getGameTime and getGameTime() or nil
        if gt and gt.getTimeOfDay then return tonumber(gt:getTimeOfDay()) end
        return nil
    end, nil)

    if aInside and bInside and hour and (hour >= 20 or hour <= 5) then
        addCandidate(candidates, "safe_idle", "safehouse_night", 1, "indoors_night_hour=" .. tostring(hour), 180)
    end

    -- v25f2: conservative automatic survival-needs and sickness/mood triggers.
    -- These only queue dialogue; they do not change stats, moodles, movement, or AI.
    if WolfBond.Config.chatterTriggersSurvivalEnabled == true then
        local hunger = maxStat(a, b, "hunger")
        if hunger and hunger >= (tonumber(WolfBond.Config.chatterTriggersHungerThreshold) or 0.28) then
            addCandidate(candidates, "survival_need", "hunger_food_low", 2, "hunger=" .. tostring(hunger), 45)
        end

        local thirst = maxStat(a, b, "thirst")
        if thirst and thirst >= (tonumber(WolfBond.Config.chatterTriggersThirstThreshold) or 0.28) then
            addCandidate(candidates, "survival_need", "thirst_water_low", 2, "thirst=" .. tostring(thirst), 35)
        end

        local fatigue = maxStat(a, b, "fatigue")
        if fatigue and fatigue >= (tonumber(WolfBond.Config.chatterTriggersFatigueThreshold) or 0.45) then
            addCandidate(candidates, "survival_need", "fatigue_sleep_need", 2, "fatigue=" .. tostring(fatigue), 35)
        end
    end

    if WolfBond.Config.chatterTriggersSicknessMoodEnabled == true then
        local sickness = maxStat(a, b, "sickness")
        local foodSickness = maxBody(a, b, "foodSickness")
        local boredom = maxNumber(maxStat(a, b, "boredom"), maxBody(a, b, "boredom"))
        local unhappiness = maxBody(a, b, "unhappiness")

        if foodSickness and foodSickness >= 45 then
            addCandidate(candidates, "sickness_mood", "nausea_queasy", 2, "foodSickness=" .. tostring(foodSickness), 240)
        elseif sickness and sickness >= 0.55 then
            addCandidate(candidates, "sickness_mood", "fever_getting_worse", 3, "sickness=" .. tostring(sickness), 240)
        elseif (sickness and sickness >= (tonumber(WolfBond.Config.chatterTriggersSicknessThreshold) or 0.22))
            or (foodSickness and foodSickness >= (tonumber(WolfBond.Config.chatterTriggersFoodSicknessThreshold) or 20)) then
            addCandidate(candidates, "sickness_mood", "mild_sick_cold", 2, "sick_or_food_sick", 240)
        end

        if boredom and boredom >= (tonumber(WolfBond.Config.chatterTriggersBoredomThreshold) or 35) then
            addCandidate(candidates, "sickness_mood", "bored_stir_crazy", 1, "boredom=" .. tostring(boredom), 240)
        end

        if unhappiness and unhappiness >= (tonumber(WolfBond.Config.chatterTriggersUnhappinessThreshold) or 35) then
            addCandidate(candidates, "sickness_mood", "sadness_low_mood", 2, "unhappiness=" .. tostring(unhappiness), 360)
        end

        if hasCorpseNearby(a, 7) or hasCorpseNearby(b, 7) then
            addCandidate(candidates, "sickness_mood", "corpse_smell_queasy", 2, "corpse_nearby", 240)
        end
    end

    -- v25g: conservative automatic injury, hygiene, vehicle, and WIF-backed family/comfort triggers.
    if WolfBond.Config.chatterTriggersInjuryEnabled == true then
        local pain = maxBody(a, b, "pain")
        local bleeding, wounded, seriousWound = hasBleedingOrWound(a, b)
        local health = safe("maxBodyHealth", function()
            local bda = getBodyDamage(a)
            local bdb = getBodyDamage(b)
            local ha = bda and ((bda.getOverallBodyHealth and bda:getOverallBodyHealth()) or (bda.getHealth and bda:getHealth())) or nil
            local hb = bdb and ((bdb.getOverallBodyHealth and bdb:getOverallBodyHealth()) or (bdb.getHealth and bdb:getHealth())) or nil
            ha = tonumber(ha); hb = tonumber(hb)
            if ha and ha <= 1 then ha = ha * 100 end
            if hb and hb <= 1 then hb = hb * 100 end
            if ha and hb then return math.min(ha, hb) end
            return ha or hb
        end, nil)

        local injuryRole, injuryScoreHigh, injuryScoreLow = injuryOwnerRole(a, b)
        local ppRole, ppActor = postpartumRole(a, b)
        local ppPain = ppActor and tonumber(bodyValue(ppActor, "pain")) or nil
        local ppHealth = ppActor and actorOverallHealth(ppActor) or nil
        local postpartumPressure = ppRole ~= nil and (
            (ppPain and ppPain >= 18)
            or (ppHealth and ppHealth <= 92)
            or (pain and pain >= 18)
            or (health and health <= 92)
        )

        -- HF67G3I: postpartum recovery has its own context. The managed delivery
        -- injury must not masquerade as a generic combat/trauma scream. Real active
        -- bleeding/deep wounds still retain normal injury priority.
        if postpartumPressure == true and bleeding ~= true and seriousWound ~= true then
            addCandidate(candidates, "pregnancy_support", "postpartum_recovery_context", 3,
                "postpartum=true owner=" .. tostring(ppRole)
                    .. " pain=" .. tostring(ppPain)
                    .. " health=" .. tostring(ppHealth), 240)
            candidates[#candidates].preferredSpeakerRole = ppRole
        elseif bleeding == true then
            addCandidate(candidates, "injury", "bleeding_needs_bandage", 3,
                "bleeding=true owner=" .. tostring(injuryRole), 45)
            candidates[#candidates].preferredSpeakerRole = injuryRole
        elseif health and health <= 35 then
            addCandidate(candidates, "injury", "serious_injury", 4,
                "health=" .. tostring(health)
                    .. " owner=" .. tostring(injuryRole)
                    .. " injuryScore=" .. tostring(injuryScoreHigh), 180)
            candidates[#candidates].preferredSpeakerRole = injuryRole
        elseif seriousWound == true or (pain and pain >= 65) then
            addCandidate(candidates, "injury", "limping_mobility_trouble", 3,
                "pain=" .. tostring(pain)
                    .. " seriousWound=" .. tostring(seriousWound)
                    .. " owner=" .. tostring(injuryRole), 120)
            candidates[#candidates].preferredSpeakerRole = injuryRole
        elseif wounded == true or (health and health <= 92) or (pain and pain >= 18) then
            addCandidate(candidates, "injury", "minor_hurt", 1,
                "health=" .. tostring(health)
                    .. " pain=" .. tostring(pain)
                    .. " wounded=" .. tostring(wounded)
                    .. " owner=" .. tostring(injuryRole), 90)
            candidates[#candidates].preferredSpeakerRole = injuryRole
        end
    end

    local inputA, inputB = nil, nil
    local condA, condB = nil, nil
    if WolfBond.Config.chatterTriggersWIFSignalsEnabled == true then
        condA, inputA = getWIFConditions(a)
        condB, inputB = getWIFConditions(b)
    end

    if WolfBond.Config.chatterTriggersHygieneAutoEnabled == true and TDDUP_relaxationHygieneSupportActive() == true then
        local blood, dirt = maxVisualBloodDirt(a, b)
        local cleanScore = minCleanlinessFromInputs(inputA, inputB)
        if blood and blood >= (tonumber(WolfBond.Config.chatterTriggersVisualBloodThreshold) or 45) then
            addCandidate(candidates, "hygiene", "covered_in_blood", 2, "visualBlood=" .. tostring(blood), 240)
        elseif cleanScore and cleanScore <= (tonumber(WolfBond.Config.chatterTriggersCleanlinessLowThreshold) or 0.45) then
            addCandidate(candidates, "hygiene", "needs_bath_clean_up", 2, "cleanliness=" .. tostring(cleanScore), 360)
        elseif dirt and dirt >= (tonumber(WolfBond.Config.chatterTriggersVisualDirtThreshold) or 45) then
            addCandidate(candidates, "hygiene", "dirty_grimy", 1, "visualDirt=" .. tostring(dirt), 300)
        end
    end

    if WolfBond.Config.chatterTriggersWIFSignalsEnabled == true and (condA or condB) then
        local familyCare = anyConditionBool(condA, condB, "familyCareActive")
        local familyNeed = maxConditionNumber(condA, condB, "familyCareNeed") or 0
        local familyProtection = maxConditionNumber(condA, condB, "familyProtectionNeed") or 0
        local pregnancyActive = anyConditionBool(condA, condB, "pregnancyActive")
        local pregnancyNeed = maxConditionNumber(condA, condB, "pregnancySupportNeed") or 0
        local lactationActive = anyConditionBool(condA, condB, "lactationActive")
        local lactationNeed = maxConditionNumber(condA, condB, "lactationComfortNeed") or 0
        local cycleDiscomfort = maxConditionNumber(condA, condB, "cycleDiscomfort") or 0
        local hygieneNeed = anyConditionBool(condA, condB, "hygieneNeed")
        local hygieneSupport = maxConditionNumber(condA, condB, "hygieneSupportNeed") or 0
        local readinessBlocked = anyConditionBool(condA, condB, "readinessBlocked")
        local readinessAllowed = anyConditionBool(condA, condB, "readinessAllowed")
        local finalComfort = maxConditionNumber(condA, condB, "finalComfort") or 0
        local progress = maxInputNumber(inputA, inputB, "pregnancy", "progress") or 0
        local labor = (inputA and inputA.pregnancy and inputA.pregnancy.isInLabor == true) or (inputB and inputB.pregnancy and inputB.pregnancy.isInLabor == true)

        if cycleDiscomfort >= 0.15 then
            addCandidate(candidates, "cycle_support", "discomfort", 2, "cycleDiscomfort=" .. tostring(cycleDiscomfort), 480)
            candidates[#candidates].preferredSpeakerRole =
                preferredRoleFromCondition(condA, condB, "cycleDiscomfort", nil)
        end

        if hygieneNeed == true or hygieneSupport >= 0.15 then
            addCandidate(candidates, "cycle_support", "hygiene_item_needed", 3, "cycleHygieneNeed", 480)
            candidates[#candidates].preferredSpeakerRole =
                preferredRoleFromCondition(condA, condB, "hygieneSupportNeed", "hygieneNeed")
        end

        if pregnancyActive == true then
            if labor == true or progress >= 0.90 then
                addCandidate(candidates, "pregnancy_support", "late_pregnancy_labor_warning", 5, "pregnancyLaborOrLate progress=" .. tostring(progress), 1440)
            elseif pregnancyNeed >= 0.10 then
                addCandidate(candidates, "pregnancy_support", "pregnancy_discomfort", 2, "pregnancyNeed=" .. tostring(pregnancyNeed), 480)
            end
        end

        if lactationActive == true and lactationNeed >= 0.10 then
            addCandidate(candidates, "pregnancy_support", "postpartum_recovery_support", 3, "lactationNeed=" .. tostring(lactationNeed), 720)
        end

        if familyCare == true then
            if familyProtection >= 0.25 then
                addCandidate(candidates, "baby_family_care", "baby_unsafe_need_shelter", 4, "familyProtection=" .. tostring(familyProtection), 360)
            elseif familyNeed >= 0.25 then
                local hungry = (inputA and inputA.familyCare and inputA.familyCare.babyHungry == true) or (inputB and inputB.familyCare and inputB.familyCare.babyHungry == true)
                if hungry then
                    addCandidate(candidates, "baby_family_care", "baby_hungry_supplies_needed", 3, "babyHungry", 240)
                else
                    addCandidate(candidates, "baby_family_care", "baby_crying_needs_attention", 2, "familyNeed=" .. tostring(familyNeed), 240)
                end
            end
        end

        -- Adult-partner comfort remains non-explicit and never runs in family-care lane.
        if familyCare ~= true then
            if readinessBlocked == true then
                local blockReason = tostring((inputA and inputA.partnerComfort and inputA.partnerComfort.blockReason)
                    or (inputB and inputB.partnerComfort and inputB.partnerComfort.blockReason)
                    or "readiness_blocked")
                local lower = string.lower(blockReason)
                if string.find(lower, "injur") or string.find(lower, "fatigue") or string.find(lower, "rest") or string.find(lower, "panic") or string.find(lower, "stress") then
                    addCandidate(candidates, "wif_comfort", "exhausted_injured_block", 3, "readinessBlocked=" .. blockReason, 720)
                else
                    addCandidate(candidates, "wif_comfort", "unsafe_no_privacy", 2, "readinessBlocked=" .. blockReason, 720)
                end
            elseif readinessAllowed == true and finalComfort >= 0.60 and dist <= (tonumber(WolfBond.Config.chatterTriggersSafeIdleDistance) or 4.5) then
                addCandidate(candidates, "wif_comfort", "quiet_affection", 1, "readinessAllowedComfort=" .. tostring(finalComfort), 720)
            end
        end
    end

    if WolfBond.Config.chatterTriggersMilestonesEnabled == true then
        local days = getWorldDaysSurvived()
        if days and days >= 1 and dist <= (tonumber(WolfBond.Config.chatterTriggersSafeIdleDistance) or 4.5) then
            addCandidate(candidates, "milestones_memory", "days_survived", 1, "days=" .. tostring(days), 1440)
        end
    end

    return candidates, "ok"
end

local function pickCandidate(candidates, memory, force)
    if type(candidates) ~= "table" or #candidates == 0 then return nil, "no_candidates" end

    local eligible = {}
    for i = 1, #candidates do
        local c = candidates[i]
        local ok, reason = cooldownOk(memory, keyFor(c.category, c.subcategory), c.cooldownMinutes)
        if force == true or ok == true then
            eligible[#eligible + 1] = c
        else
            verbose("candidate skipped category=" .. tostring(c.category) .. " subcategory=" .. tostring(c.subcategory) .. " reason=" .. tostring(reason))
        end
    end

    if #eligible == 0 then return nil, "candidate_cooldowns" end
    return eligible[randomInt(#eligible) + 1], "ok"
end

function Triggers.evaluateAndMaybePlay(force)
    force = force == true

    if WolfBond.Config.chatterTriggersEnabled ~= true and force ~= true then
        return false, "disabled"
    end

    local busy, busyReason = queueBusy()
    if busy == true and force ~= true then return false, busyReason end

    local pairRecord, spouseA, spouseB, pairReason = getPairActors()
    if pairReason ~= "ok" then return false, pairReason end

    local memory = getMemory()
    local candidates, evalReason = evaluateCandidates(pairRecord, spouseA, spouseB, force)
    local candidate, pickReason = pickCandidate(candidates, memory, force)

    memory.lastStatus = memory.lastStatus or {}
    memory.lastStatus.lastEvalAt = nowHours()
    memory.lastStatus.lastEvalReason = tostring(evalReason)
    memory.lastStatus.candidateCount = #(candidates or {})
    memory.lastStatus.pickReason = tostring(pickReason)

    if not candidate then
        transmitMemory()
        return false, pickReason or evalReason
    end

    local priority = false
    if candidate.category == "combat"
        or candidate.category == "injury"
        or candidate.category == "survival_need"
        or (candidate.category == "weather_body" and candidate.subcategory == "hot_weather_overheating")
    then
        priority = true
    end

    if force ~= true and priority ~= true and optionalChatterPercent() <= 0 then
        return false, "optional_chatter_disabled_by_sandbox"
    end

    local gOk, gReason = globalCooldownOk(memory)
    if gOk ~= true and force ~= true and priority ~= true then
        return false, gReason
    end

    local frequency = optionalChatterPercent()
    local chance = math.max(25, math.min(85, 25 + (frequency * 0.60)))
    if candidate.category == "combat" then
        chance = 92
    elseif candidate.category == "injury" or candidate.category == "survival_need" then
        chance = 100
    elseif candidate.category == "weather_body" and candidate.subcategory == "hot_weather_overheating" then
        chance = 85
    end

    if force ~= true and not percentRoll(chance) then
        return false, "chance_skip:" .. tostring(chance)
    end

    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.playByCategory then
        return false, "missing_chatter_framework"
    end

    local ok, reason = WolfBond.ChatterFramework.playByCategory(candidate.category, candidate.subcategory, candidate.severity, {
        pairRecord = pairRecord,
        clearExisting = false,
        ignoreIdeaCooldown = force == true,
        startDelayTicks = 45,
        preferredSpeakerRole = candidate.preferredSpeakerRole
    })

    if ok == true then
        markFired(memory, candidate)
        log("fired category=" .. tostring(candidate.category)
            .. " subcategory=" .. tostring(candidate.subcategory)
            .. " severity=" .. tostring(candidate.severity)
            .. " reason=" .. tostring(candidate.reason)
            .. " force=" .. tostring(force))
        return true, "fired"
    end

    memory.lastStatus.lastFailed = tostring(candidate.category) .. "/" .. tostring(candidate.subcategory) .. ":" .. tostring(reason)
    transmitMemory()
    return false, reason
end

function Triggers.onTenMinutes()
    if WolfBond.Config.chatterTriggersEnabled ~= true then return end
    local ok, reason = Triggers.evaluateAndMaybePlay(false)
    if ok ~= true then verbose("auto skipped reason=" .. tostring(reason)) end
end

function Triggers.printStatus()
    local memory = getMemory()
    local pairRecord, spouseA, spouseB, pairReason = getPairActors()
    local dist = spouseA and spouseB and distance(spouseA, spouseB) or -1
    local zombieCount, zombieReason = nil, "no_spouse"
    if spouseA then
        zombieCount, zombieReason = zombieCountNear(spouseA, WolfBond.Config.chatterTriggersZombieRadius)
    end
    print("===== WolfBond_ChatterTriggers Status =====")
    print("version=" .. tostring(Triggers.version))
    print("enabled=" .. tostring(WolfBond.Config.chatterTriggersEnabled))
    print("pairReason=" .. tostring(pairReason))
    print("distance=" .. tostring(WolfBond.round3 and WolfBond.round3(dist) or dist))
    print("queueBusy=" .. tostring(queueBusy()))
    print("zombiesNear=" .. tostring(zombieCount) .. " reason=" .. tostring(zombieReason))
    print("temperature=" .. tostring(getAirTemperature()) .. " raining=" .. tostring(isRaining()) .. " storming=" .. tostring(isStorming()))
    print("autoFlags combat=" .. tostring(WolfBond.Config.chatterTriggersCombatEnabled)
        .. " injury=" .. tostring(WolfBond.Config.chatterTriggersInjuryEnabled)
        .. " hygiene=" .. tostring(WolfBond.Config.chatterTriggersHygieneAutoEnabled) .. "/support=" .. tostring(TDDUP_relaxationHygieneSupportActive())
        .. " vehicle=" .. tostring(WolfBond.Config.chatterTriggersVehicleEnabled)
        .. " wif=" .. tostring(WolfBond.Config.chatterTriggersWIFSignalsEnabled))
    print("lastEvalReason=" .. tostring(memory.lastStatus and memory.lastStatus.lastEvalReason))
    print("candidateCount=" .. tostring(memory.lastStatus and memory.lastStatus.candidateCount))
    print("lastFired=" .. tostring(memory.lastStatus and memory.lastStatus.lastFired))
    print("lastFailed=" .. tostring(memory.lastStatus and memory.lastStatus.lastFailed))
    print("===== End WolfBond_ChatterTriggers Status =====")
end

function Triggers.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.chatterTriggersContext ~= true then return end
    if not context or not context.addOption then return end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.getActivePair or not WolfBond.ChatterFramework.getActivePair() then return end

    local root = context:addOption("Dialogue Triggers", nil, nil)
    if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(root, sub)
        sub:addOption("Force Evaluate Now", nil, function() Triggers.evaluateAndMaybePlay(true) end)
        sub:addOption("Print Trigger Status", nil, function() Triggers.printStatus() end)
        sub:addOption(WolfBond.Config.chatterTriggersEnabled and "Disable Auto Triggers" or "Enable Auto Triggers", nil, function()
            WolfBond.Config.chatterTriggersEnabled = not WolfBond.Config.chatterTriggersEnabled
            print("WolfBond_ChatterTriggers: enabled=" .. tostring(WolfBond.Config.chatterTriggersEnabled))
        end)
    else
        context:addOption("Dialogue Triggers: Force Evaluate", nil, function() Triggers.evaluateAndMaybePlay(true) end)
    end
end

if Events and Events.EveryTenMinutes and not Triggers.tickRegistered then
    Events.EveryTenMinutes.Add(Triggers.onTenMinutes)
    Triggers.tickRegistered = true
end

if Events and Events.OnFillWorldObjectContextMenu and not Triggers.contextRegistered then
    -- polished: debug/test context menu registration removed
    Triggers.contextRegistered = true
end

log("registered intervalTicks=" .. tostring(WolfBond.Config.chatterTriggersIntervalTicks)
    .. " globalCooldownMinutes=" .. tostring(WolfBond.Config.chatterTriggersGlobalCooldownMinutes)
    .. " autoEnabled=" .. tostring(WolfBond.Config.chatterTriggersEnabled))

print("[WolfBondChatterTriggers] loaded " .. tostring(WolfBond.ChatterTriggers.version) .. " bandaged/managed wounds do not request fresh bandages")
