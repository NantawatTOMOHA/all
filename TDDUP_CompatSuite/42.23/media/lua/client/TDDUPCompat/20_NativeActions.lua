-- Native-action adapters: call original source-mod timed actions on the spouse.
-- We only reconstruct their privately scoped configuration selectors (not their
-- animations, effects, XP, sounds, physiology, or action lifecycle).
require "TDDUPCompat/00_Core"
local C = TDDUPCompat
C.__P7LoadedModules = C.__P7LoadedModules or {}
if C.__P7LoadedModules["20_NativeActions"] then return end
C.__P7LoadedModules["20_NativeActions"] = true

function C.nativeRelief(kind, p, b)
    if not C.hasMod("NC_NaturesCall") then return false,"Nature's Call is not active" end
    if not NaturesCall or not NaturesCall.State or not NaturesCallEmptyAction then
        return false,"Nature's Call timed action has not loaded"
    end
    local core = NaturesCall.ActionCore
    if not core or not core.TargetType or not core.ActionType then
        return false,"Nature's Call action API unavailable"
    end
    local ncKind = kind == "urine" and core.ActionType.Urinate or core.ActionType.Defecate
    local square = b and b:getCurrentSquare() or nil
    if not square then return false,"Spouse is not standing on loaded ground" end
    return C.startNative(kind == "urine" and "Nature's Call: bladder" or "Nature's Call: bowels", p, b, function()
        NaturesCall.State.ensurePlayerData(b)
        return NaturesCallEmptyAction:new(b, ncKind, core.TargetType.Ground, square,
            false, true, nil, false, nil)
    end)
end

-- Lifestyle v1.x keeps the option-building functions LOCAL inside
-- ZenWellnessContextMenu.lua. We select only their documented action args and
-- still use LSMeditateAction and LSYogaAction to perform all original behavior.
local medLevels = {
    [0]={{"Bob_meditatingBeginnerC","Bob_meditatingBeginner","Bob_meditatingBeginnerB"},9,2000,0,0.1,20,"defaultsound"},
    [1]={{"Bob_meditatingBeginnerC","Bob_meditatingBeginner","Bob_meditatingBeginnerB"},9,2000,0,0.1,20,"defaultsound"},
    [2]={{"Bob_meditatingInterC","Bob_meditatingInterA","Bob_meditatingInterB"},14,2800,3,0.3,12,"defaultsound"},
    [3]={{"Bob_meditatingInterC","Bob_meditatingInterA","Bob_meditatingInterB"},14,2800,3,0.3,12,"defaultsound"},
    [4]={{"Bob_meditatingC","Bob_meditating","Bob_meditatingB"},36,8000,6,0.5,6,"defaultsound"},
    [5]={{"Bob_meditatingC","Bob_meditating","Bob_meditatingB"},36,8000,6,0.5,6,"defaultsound"},
    [6]={{"Bob_meditatingC","Bob_meditating","Bob_meditatingB"},54,12000,8,1,0,"defaultsound",{"Bob_meditatingAdvanced","Advanced"}},
    [7]={{"Bob_meditatingC","Bob_meditating","Bob_meditatingB"},54,12000,8,1,0,"defaultsound",{"Bob_meditatingAdvanced","Advanced"}},
    [8]={{"Bob_meditatingAdvanced"},99,20000,12,1.5,0,"Advanced",{"Bob_meditatingMaster","master"}},
    [9]={{"Bob_meditatingAdvanced"},99,20000,12,1.5,0,"Advanced",{"Bob_meditatingMaster","master"}},
    [10]={{"Bob_meditatingMaster"},0,30000,15,2,0,"master"},
}
local yogaLevels = {
    [0]={"Beginner",50,1,2},[1]={"Beginner",50,1,2},[2]={"Beginner",40,1,3},
    [3]={"Intermediate",40,2,3},[4]={"Intermediate",30,2,4},[5]={"Intermediate",30,2,4},
    [6]={"Advanced",30,3,6},[7]={"Advanced",20,3,6},[8]={"Advanced",20,3,8},
    [9]={"Master",10,4,10},[10]={"Master",0,4,10},
}
local function randIndex(n)
    if ZombRand then return ZombRand(n) + 1 end
    return math.random(1,n)
end
local function medParams(level)
    local rec=medLevels[math.max(0,math.min(10,math.floor(tonumber(level) or 0)))]
    local emote=rec[1][randIndex(#rec[1])]
    local sound=rec[7]
    local sv = SandboxVars and SandboxVars.Meditation or {}
    local strength=({[1]=0.2,[2]=1,[3]=3})[sv.StrengthMultiplier or 2] or 1
    local neck=0
    if rec[6] > 0 then
        neck=(ZombRand and ZombRand(rec[6]) or 0)+math.floor(rec[6]/2)
    end
    if SandboxVars and SandboxVars.LSMeditation and SandboxVars.LSMeditation.RemoveLevitation and
       (emote=="Bob_meditatingAdvanced" or emote=="Bob_meditatingMaster") then
        local choices={"Bob_meditatingC","Bob_meditating","Bob_meditatingB"}
        emote=choices[randIndex(#choices)];sound="defaultsound"
    elseif rec[8] and ZombRand and ZombRand(101)>=98 then
        emote=rec[8][1];sound=rec[8][2]
    end
    return emote,rec[2],rec[3],rec[4],rec[5]*strength,neck,sound
end
function C.nativeMeditation(p,b)
    if not C.hasMod("LifestyleHobbies") then return false,"Lifestyle: Hobbies is not active" end
    if not LSMeditateAction or not Perks or not Perks.Meditation then
        return false,"Lifestyle meditation action has not loaded"
    end
    if C.call(b,"isSitOnGround") ~= true then
        return false,"The spouse must already be sitting on the ground to meditate"
    end
    return C.startNative("Lifestyle: meditation",p,b,function()
        local level=b:getPerkLevel(Perks.Meditation)
        local emote,xp,length,boredom,stress,neck,sound=medParams(level)
        return LSMeditateAction:new(b,sound,length,level,xp,boredom,stress,neck,emote)
    end)
end
function C.nativeYoga(p,b)
    if not C.hasMod("LifestyleHobbies") then return false,"Lifestyle: Hobbies is not active" end
    if not LSYogaAction or not HiddenSkills or not HiddenSkills.getSkill then
        return false,"Lifestyle yoga action has not loaded"
    end
    if C.call(b,"isSitOnGround") == true or C.call(b,"isSittingOnFurniture") == true then
        return false,"The spouse must be standing to start yoga"
    end
    return C.startNative("Lifestyle: yoga",p,b,function()
        local skill=HiddenSkills.getSkill(b,"Yoga")
        -- Original Lifestyle sometimes requires a first-time reset to initialize the skill.
        if (not skill or not tonumber(skill[1])) and HiddenSkills.resetSkill then
            HiddenSkills.resetSkill(b,"Yoga")
            skill=HiddenSkills.getSkill(b,"Yoga")
        end
        if not skill or not tonumber(skill[1]) then return nil end
        local level=math.max(0,math.min(10,math.floor(tonumber(skill[1]))))
        local args=yogaLevels[level]
        if not args then return nil end
        return LSYogaAction:new(b,tonumber(skill[1]),args)
    end)
end

-- Nature's Call normally updates only registered local players. TDDUP's inactive
-- companion may be missed. Let the original catch-up system safely advance its
-- own persistent state, never recreate or overwrite that state in this patch.
local natureFaulted=false
local natureCounter=0
local function natureMinute()
    if natureFaulted or not C.Config.NatureNeeds or not C.isSP() then return end
    if not C.hasMod("NC_NaturesCall") then return end
    local nc=NaturesCall
    if not nc or not nc.System or not nc.System.updatePlayer then return end
    local b=C.getPartner(C.getControl())
    if not b or C.call(b,"isDead") or C.call(b,"getVehicle") then return end
    if TDDUPCompanionCore and TDDUPCompanionCore.IsPassiveOrderSuspended then
        local ok,susp=pcall(TDDUPCompanionCore.IsPassiveOrderSuspended,b)
        if ok and susp then return end
    end
    local mods=getActivatedMods and getActivatedMods()
    if mods and mods:contains("WF_SurvivalImmersion") then
        local md=b:getModData();local now=getGameTime():getWorldAgeHours()
        local last=tonumber(md.WFCompatNatureLast)
        if last and now>=last and now-last<1/6-0.0001 then return end
        md.WFCompatNatureLast=now
    end
    local ok,err=pcall(nc.System.updatePlayer,b)
    if not ok then
        natureFaulted=true
        C.warn("Nature's Call inactive-spouse simulation failed, disabled for this session: "..tostring(err))
    else
        natureCounter=natureCounter+1
        if natureCounter==1 then C.log("Nature's Call spouse simulation first minute completed") end
    end
end
if Events.EveryOneMinute then Events.EveryOneMinute.Add(natureMinute) end

-- Deliberately not running TABAS or TrueSleep on an inactive spouse in P1.
-- These need their own session/pose/cleanup ownership layer; merely calling
-- a constructor is insufficient and can leave the companion invisible/stuck.
C.NotYetEnabled={
    TakeABathAndShowerNew="Session/exit controller assumes local player",
    TrueSleepEverywhere="Sleep hook assumes vanilla local player",
    MoodleFramework="Dependency used by Nature's Call; not an activity",
}
