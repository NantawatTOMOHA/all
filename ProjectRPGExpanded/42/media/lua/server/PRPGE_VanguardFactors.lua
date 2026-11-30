-- Project RPG Expanded v0.9.8: extend original factor calculation, not a second watcher.
local V=require 'PRPGE_VanguardCore'
local Balance=require 'PRPGE_Balance'
local SV=require 'PRPGE_SurvivalistCore'
local MD=require 'PRPGE_MedicCore'
local MK=require 'PRPGE_MarksmanCore'
local SC=require 'PRPGE_ScavengerCore'
local R1=require 'PRPGE_FirstRingCore'
local TC=require 'PRPGE_TacticianCore'
local Calc=require 'RPG_Server_Calculate'
-- Preserve existing RPG bonuses that already exceed our conservative floor.
-- Never raise a base factor (that would make the original player's bonus worse).
local function applySurvivalNeed(base,save)
    local original=tonumber(base) or 1
    if (tonumber(save) or 0)<=0 then return original end
    return math.max(math.min(0.50,original),original-save)
end
if not Calc._PRPGE_VANGUARD_V09 then
    local original=assert(Calc.CalculateAndStoreFactors,'Project RPG factor calculator missing')
    Calc.CalculateAndStoreFactors=function(player,...)
        local result=original(player,...)
        local md=player and player:getModData() or nil
        local state=md and md.RPGSkillTree or nil
        if not state or not state.factors then return result end
        -- v0.10.89: every owned node once, whatever class owns the row.
        local all=require('PRPGE_ReworkRuntime').Totals(state.nodes)
        local bonus,survival,medic,marksman,scavenger=all,all,all,all,all
        local ring=R1.Totals(state.nodes)
        local factors=state.factors
        -- Original Project RPG carrying capacity + Vanguard + Survivalist.
        -- Recalculated from original factors on EVERY purchase/reset/sync,
        -- so no stacking each time this function executes.
        local baseFactor=tonumber(factors.carryWeightMul) or 1.0
        local carry=(all.carry or 0)+(all.carryMaster or 0)
        factors.carryWeightMul=baseFactor+Balance.Limited(carry,state.nodes,'CARRY_CAP',{'carry','carryMaster'})
        -- Let the original game applier round capacity. Never force an extra unit.
        factors.prpgeSurvivalistCarryBonus=nil
        factors.prpgeSurvivalistCarryExpected=nil
        factors.prpgeSurvivalistCarryWithout=nil
        local regen=all.regen or 0
        factors.staminaRegen=(tonumber(factors.staminaRegen) or 1)+Balance.Limited(regen,state.nodes,'REGEN_CAP','regen')
        -- Needs and wetness use the ORIGINAL RPG stat-delta handlers in SP/MP.
        -- Add only once after original() resets factors on each recalculation.
        factors.hungerGain=applySurvivalNeed(factors.hungerGain,Balance.Field(survival.hungerSave or 0,state.nodes,'hungerSave'))
        factors.thirstGain=applySurvivalNeed(factors.thirstGain,Balance.Field(survival.thirstSave or 0,state.nodes,'thirstSave'))
        factors.wetGain=applySurvivalNeed(factors.wetGain,Balance.Field(survival.wetSave or 0,state.nodes,'wetSave'))
        -- Medic's psychological/pain/ordinary-food-sickness resistance uses
        -- the EXISTING RPG real stat-delta application path. It is never
        -- added repeatedly: original() recalculates all factors each call.
        local function medicFactor(base,save)
            local n=tonumber(base) or 1
            if not save or save<=0 then return n end
            return math.min(n,math.max(0.15,n-save))
        end
        factors.painGain=medicFactor(factors.painGain,Balance.Field(medic.painSave or 0,state.nodes,'painSave'))
        factors.stressGain=medicFactor(factors.stressGain,Balance.Field(all.stressSave or 0,state.nodes,'stressSave'))   -- v0.10.82: + Tactician
        factors.panicGain=medicFactor(factors.panicGain,Balance.Field(all.panicSave or 0,state.nodes,'panicSave'))
        factors.foodSicknessGain=medicFactor(factors.foodSicknessGain,Balance.Field(medic.foodSicknessSave or 0,state.nodes,'foodSicknessSave'))
        return result
    end
    Calc._PRPGE_VANGUARD_V09=true
end
print('[PRPGE v0.10.0] Original RPG factor extensions for Vanguard / Survivalist / Medic / Marksman installed')
