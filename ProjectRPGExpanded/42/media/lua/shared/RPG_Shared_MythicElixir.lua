-- Project RPG 1.10.00 / Mythic Elixir: Build 42.21 vanilla full recovery.
-- The server validates and consumes the item; the MP client only applies a
-- server-confirmed recovery to its locally maintained character state.
local Cure={}
local function call(obj,name,value)
    if not obj then return false end
    local ok,result=pcall(function()
        local f=obj[name]
        if not f then return false end
        if value==nil then f(obj) else f(obj,value) end
        return true
    end)
    return ok and result==true
end
function Cure.isSupported(player)
    if not player or not player.getBodyDamage or not player.getStats then return false end
    local ok,body,stats=pcall(function() return player:getBodyDamage(),player:getStats() end)
    if not ok or not body or not stats then return false end
    return body.RestoreToFullHealth~=nil or body.getBodyParts~=nil
end
local function resetStat(stats,name,mode)
    local which=CharacterStat and CharacterStat[name]
    if not which then return end
    if mode=='reset' then
        call(stats,'reset',which)
        return
    end
    local target=mode=='max' and which:getMaximumValue() or which:getMinimumValue()
    pcall(function() stats:set(which,target) end)
end
function Cure.apply(player)
    if not Cure.isSupported(player) then return false end
    local body=player:getBodyDamage()
    local stats=player:getStats()
    -- Restores burns, deep wounds, scratches, lacerations, fractures, bites,
    -- bleeding and body-part health using the base game's recovery routine.
    local restored=call(body,'RestoreToFullHealth')
    if not restored then
        local ok,parts=pcall(function() return body:getBodyParts() end)
        if ok and parts and parts.size and parts.get then
            for i=0,parts:size()-1 do
                if call(parts:get(i),'RestoreToFullHealth') then restored=true end
            end
        end
    end
    if not restored then return false end
    local ok,parts=pcall(function() return body:getBodyParts() end)
    if ok and parts and parts.size and parts.get then
        for i=0,parts:size()-1 do
            local part=parts:get(i)
            call(part,'SetInfected',false)
            call(part,'SetFakeInfected',false)
            call(part,'setInfectedWound',false)
            call(part,'setWoundInfectionLevel',-1)
            call(part,'setWetness',0)
            call(part,'setStiffness',0)
            -- Any residual stiffness stored in the fitness subsystem.
            pcall(function()
                local fit=player:getFitness()
                if fit and BodyPartType and BodyPartType.ToString and fit.removeStiffnessValue then
                    fit:removeStiffnessValue(BodyPartType.ToString(part:getType()))
                end
            end)
        end
    end
    -- Zombie infection / sickness / food poisoning / cold / fake infection.
    call(body,'setInfected',false)
    call(body,'setIsFakeInfected',false)
    call(body,'setReduceFakeInfection',false)
    call(body,'setInfectionLevel',0)
    call(body,'setInfectionTime',-1)
    call(body,'setInfectionMortalityDuration',-1)
    call(body,'setFoodSicknessLevel',0)
    call(body,'setPoisonLevel',0)
    call(body,'setHasACold',false)
    call(body,'setCatchACold',0)
    call(body,'setColdStrength',0)
    call(body,'setSneezeCoughActive',0)
    call(body,'setSneezeCoughTime',0)
    call(body,'setOverallBodyHealth',100)
    call(player,'setWetness',0)
    -- Soaked worn garments can otherwise immediately restore the Wet moodle.
    pcall(function()
        local clothes=player:getWornItems()
        if not clothes then return end
        for i=0,clothes:size()-1 do
            local item=clothes:getItemByIndex(i)
            call(item,'setWetness',0)
        end
    end)
    call(player,'setCorpseSicknessRate',0)
    -- B42.21's CharacterStat model is not the deprecated getStress()
    -- interface. Reset all negative moodles and restore endurance to max.
    for _,name in ipairs({
        'PAIN','PANIC','STRESS','UNHAPPINESS','BOREDOM','WETNESS',
        'FOOD_SICKNESS','SICKNESS','POISON','DISCOMFORT','INTOXICATION',
        'HUNGER','THIRST','FATIGUE','NICOTINE_WITHDRAWAL',
        'ZOMBIE_INFECTION','ZOMBIE_FEVER','ANGER','IDLENESS'
    }) do resetStat(stats,name,'min') end
    for _,name in ipairs({'ENDURANCE','MORALE','SANITY'}) do resetStat(stats,name,'max') end
    resetStat(stats,'TEMPERATURE','reset')
    return true
end
return Cure
