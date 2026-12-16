-- TDDUP HF67 unified lifecycle debugger.
-- Debug-only world-context + console controller for validating the progression arc:
-- relationship -> insemination -> conception -> pregnancy months -> labor/birth ->
-- newborn BabyCare item -> child creator/profile -> age 3..18 morph -> adult-ready summary.
--
-- This module intentionally calls existing authoritative APIs instead of duplicating
-- gameplay ownership. Age 18 remains profile-only because the current AdultHandoff
-- implementation does not create/enter an adult gameplay actor.

pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")
pcall(require, "WolfBondPrivatePlatform/WBP_Config")
pcall(require, "WolfBondPregnancyCore/WBPregnancyCore")
pcall(require, "WolfBondChildhood/WBC_Core")
pcall(require, "WolfBondChildhood/WBC_BabyToChildHandoff")
pcall(require, "WolfBondChildhood/WBC_AgeStages")
pcall(require, "WolfBondChildhood/WBC_AdultHandoff")
pcall(require, "WolfBondChildhood/WBC_ChildMorph")

TDDUP = TDDUP or {}
TDDUP.HF67LifecycleDebug = TDDUP.HF67LifecycleDebug or TDDUP.HF66LifecycleDebug or TDDUP.HF65LifecycleDebug or TDDUP.HF64LifecycleDebug or TDDUP.HF63LifecycleDebug or {}
TDDUP.HF66LifecycleDebug = TDDUP.HF67LifecycleDebug
TDDUP.HF65LifecycleDebug = TDDUP.HF67LifecycleDebug -- compatibility alias
TDDUP.HF64LifecycleDebug = TDDUP.HF67LifecycleDebug -- compatibility alias
TDDUP.HF63LifecycleDebug = TDDUP.HF67LifecycleDebug -- compatibility alias
local D = TDDUP.HF67LifecycleDebug
D.VERSION = "0.7-hf67g3m35-production-no-context"
D.relationshipStages = {"stranger","acquaintance","friend","close_friend","romantic_interest","lover","spouse"}

local function log(s) print("[TDDUP HF67 Lifecycle] "..tostring(s)) end
local function safe(fn, fallback)
    local ok,a,b,c,d=pcall(fn)
    if ok then
        if a==nil then return fallback,b,c,d end
        return a,b,c,d
    end
    log("safe failed: "..tostring(a))
    return fallback
end

local function debugNotice(text)
    text = tostring(text or "")
    local p = getPlayer and getPlayer() or nil
    if HaloTextHelper and HaloTextHelper.addText and p then
        pcall(function() HaloTextHelper.addText(p, text) end)
    elseif p and p.Say then
        pcall(function() p:Say(text) end)
    end
    log(text)
end
local function nowHours()
    if getGameTime then return safe(function() return getGameTime():getWorldAgeHours() end,0) or 0 end
    return 0
end
local function player0()
    local p=nil
    pcall(function() if getSpecificPlayer then p=getSpecificPlayer(0) end end)
    if not p then pcall(function() if getPlayer then p=getPlayer() end end) end
    return p
end
local function spouse()
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GetActiveSpouse then
        local s=safe(function() return TDDUP.MoodArc.GetActiveSpouse() end,nil)
        if s then return s end
    end
    local core=TDDUPCompanionCore and TDDUPCompanionCore.state and TDDUPCompanionCore.state.npc or nil
    if core then return core end
    local p=player0()
    if WolfCompanion and type(WolfCompanion.members)=="table" then
        for i=1,#WolfCompanion.members do
            local m=WolfCompanion.members[i]
            if m and m~=p then return m end
        end
    end
    return nil
end
local function nameOf(a)
    if not a then return "nil" end
    return safe(function()
        if a.getFullName then return a:getFullName() end
        local d=a:getDescriptor(); return tostring(d:getForename()).." "..tostring(d:getSurname())
    end,tostring(a))
end
local function tools() return WolfBond and WolfBond.FamilyPregnancyLoopTools or nil end
local function registry() return WolfBond and WolfBond.FamilyLifecycleRegistry or nil end
local function newbornActuator() return WolfBond and WolfBond.FamilyNewbornChildActuator or nil end
local function birthActuator() return WolfBond and WolfBond.FamilyBirthActuator or nil end
local childActor -- forward declaration for visual-provider diagnostics

function D.Pair()
    return player0(), spouse()
end

function D.RelationshipStage()
    local p,s=D.Pair()
    if not p or not s then return "none" end
    if TDDUP and TDDUP.MoodArc then
        local M=TDDUP.MoodArc
        local pair=M.GetPairRoot and M.GetPairRoot(p,s) or nil
        if M.DetermineStage then return tostring(M.DetermineStage(p,s,pair) or "none") end
    end
    return "none"
end

function D.SetRelationship(stage)
    stage=tostring(stage or "")
    local valid=false
    for _,v in ipairs(D.relationshipStages) do if v==stage then valid=true break end end
    if not valid then return false,"invalid_stage" end
    local p,s=D.Pair()
    local M=TDDUP and TDDUP.MoodArc or nil
    if not p or not s or not M then return false,"missing_pair_or_moodarc" end
    if M.ApplyRelationshipStageBothWays then M.ApplyRelationshipStageBothWays(p,s,stage,"hf64_lifecycle_debug") end
    -- ApplyStagePreset intentionally leaves stageOverride false for normal gameplay.
    -- The lifecycle debugger must be able to inspect lower tiers even when the test
    -- save is legally married, so pin only the two directional MoodArc roots while
    -- debug stepping is active.  This does not dissolve/rebind the legal spouse pair.
    local function pinDirectional(a,b)
        local root=M.GetPairRoot and M.GetPairRoot(a,b) or nil
        if root then
            root.stage=stage
            root.stageOverride=true
            root.stageReason="hf64_lifecycle_debug_override"
            root.flags=root.flags or {}
            root.flags.debugLifecycleStage=true
            root.flags.debugLifecycleStageValue=stage
        end
        return root
    end
    pinDirectional(p,s); pinDirectional(s,p)
    local pair=M.GetActivePairRecordFlexible and M.GetActivePairRecordFlexible() or nil
    if pair then
        pair.relationshipStage=stage; pair.stage=stage; pair.relationship=stage
        pair.debugLifecycleStage=true
    end
    log("relationship stage="..stage.." player="..nameOf(p).." partner="..nameOf(s))
    return true,stage
end

function D.NextRelationship()
    local cur=D.RelationshipStage()
    local idx=0
    for i,v in ipairs(D.relationshipStages) do if v==cur then idx=i break end end
    local nextStage=D.relationshipStages[math.min(#D.relationshipStages,math.max(1,idx+1))]
    return D.SetRelationship(nextStage)
end

function D.ClearRelationshipOverride()
    local p,s=D.Pair()
    local M=TDDUP and TDDUP.MoodArc or nil
    if not p or not s or not M then return false,"missing_pair_or_moodarc" end
    for _,ab in ipairs({{p,s},{s,p}}) do
        local root=M.GetPairRoot and M.GetPairRoot(ab[1],ab[2]) or nil
        if root then
            root.stageOverride=false
            root.stageReason="hf64_lifecycle_debug_released"
            root.flags=root.flags or {}
            root.flags.debugLifecycleStage=nil
            root.flags.debugLifecycleStageValue=nil
        end
    end
    local pair=M.GetActivePairRecordFlexible and M.GetActivePairRecordFlexible() or nil
    if pair then pair.debugLifecycleStage=nil end
    log("relationship debug override released; normal stage determination restored")
    return true,D.RelationshipStage()
end

function D.ResolveCarrier(query)
    local T=tools()
    local function female(a)
        if not a then return false end
        local direct=safe(function() return a:isFemale() end,nil)
        if direct~=nil then return direct==true end
        local desc=safe(function() return a:getDescriptor() end,nil)
        if desc and desc.isFemale then
            local viaDesc=safe(function() return desc:isFemale() end,nil)
            if viaDesc~=nil then return viaDesc==true end
        end
        return false
    end

    local q=tostring(query or "auto"):lower()
    local auto=(query==nil or q=="" or q=="auto" or q=="carrier" or q=="wife" or q=="mother" or q=="mom" or q=="spouse" or q=="pregnant" or q=="family")

    if T and T.ResolveActor and not auto then
        local resolved=T.ResolveActor(query)
        if resolved and female(resolved) then return resolved end
        if resolved then
            log("ResolveCarrier blocked non-female explicit target="..nameOf(resolved))
            return nil
        end
    end

    local p,s=D.Pair()
    if female(s) then return s end
    if female(p) then return p end

    if T and T.ResolveActor and auto then
        local resolved=T.ResolveActor(query)
        if resolved and female(resolved) then return resolved end
    end

    return nil
end

function D.ResolvePartner(carrier)
    local T=tools()
    if T and T.ResolvePartner then return T.ResolvePartner(carrier) end
    local p,s=D.Pair()
    return carrier==p and s or p
end

local function relationshipAllowsConception(a,b)
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GameplayBridge and TDDUP.MoodArc.GameplayBridge.CanConceivePair then
        return TDDUP.MoodArc.GameplayBridge.CanConceivePair(a,b)
    end
    local st=D.RelationshipStage()
    return st=="lover" or st=="spouse",st
end

function D.Inseminate(query)
    local carrier=D.ResolveCarrier(query)
    if not carrier then return false,"carrier_not_found" end
    local partner=D.ResolvePartner(carrier)
    if not partner then return false,"partner_not_found" end
    local allowed,stage=relationshipAllowsConception(carrier,partner)
    if allowed~=true then return false,"relationship_requires_lover_or_spouse:"..tostring(stage) end
    local md=carrier:getModData()
    md.WolfBondPrivatePregnancy=md.WolfBondPrivatePregnancy or {}
    local p=md.WolfBondPrivatePregnancy
    if p.pregnant==true then return false,"already_pregnant" end
    local now=nowHours()
    local cfg=WolfBondPrivatePlatform and WolfBondPrivatePlatform.Config or {}
    local ev={
        hour=now,
        expiresHour=now+(tonumber(cfg.InseminationViabilityHours) or 72),
        route="vaginal",
        bucket="hf64_lifecycle_debug",
        animationPolicy="HF63 viable insemination debug",
        fatherName=nameOf(partner), motherName=nameOf(carrier),
        condomUsed=false, viable=true, chanceAtScene=100,
        redDaysLoaded=false, cyclePhase="debug", ovulationWindow=true,
        redPhase=false, source="TDDUP.HF63LifecycleDebug",
    }
    p.inseminationEvents=p.inseminationEvents or {}
    table.insert(p.inseminationEvents,ev)
    p.lastInsemination=ev
    p.inseminated=true
    p.inseminationExpiresHour=ev.expiresHour
    p.inseminationRoute=ev.route
    p.inseminationCondomUsed=false
    p.sceneRoute="vaginal"
    p.scenePolicy="HF63 viable insemination debug"
    log("insemination recorded carrier="..nameOf(carrier).." partner="..nameOf(partner).." viableHours="..tostring(ev.expiresHour-now))
    return true,ev
end

function D.Conceive(query)
    local carrier=D.ResolveCarrier(query)
    if not carrier then return false,"carrier_not_found" end
    local T=tools()
    if not T or not T.ForceMonth then return false,"pregnancy_tools_missing" end
    local md=carrier:getModData(); local pp=md.WolfBondPrivatePregnancy
    if not (pp and pp.lastInsemination and pp.lastInsemination.viable==true) then
        local ok,why=D.Inseminate(carrier); if not ok then return false,why end
    end
    local ok,result,report=T.ForceMonth(carrier,1,D.ResolvePartner(carrier))
    if ok and carrier:getModData().WolfBondPrivatePregnancy then
        local p=carrier:getModData().WolfBondPrivatePregnancy
        p.conceivedFromDebugInsemination=true
        p.source="hf64_lifecycle_debug_conception"
    end
    log("conception force result="..tostring(ok).." carrier="..nameOf(carrier)
        .." morph="..tostring(report and report.morphOk)
        .." morphWhy="..tostring(report and report.morphWhy))
    return ok,result,report
end

function D.SetPregnancyMonth(month,query)
    local T=tools(); local carrier=D.ResolveCarrier(query)
    if not T or not T.ForceMonth then return false,"pregnancy_tools_missing" end
    if not carrier then return false,"carrier_not_found" end
    month=math.max(1,math.min(9,math.floor(tonumber(month) or 1)))
    local ok,actor,report=T.ForceMonth(carrier,month,D.ResolvePartner(carrier))
    log("pregnancy month request="..tostring(month)
        .." stateChanged="..tostring(report and report.stateChanged)
        .." morph="..tostring(report and report.morphOk)
        .." morphWhy="..tostring(report and report.morphWhy)
        .." direct="..tostring(report and report.directMorph))
    return ok,actor,report
end

function D.PregnancyMorphStatus(query)
    local carrier=D.ResolveCarrier(query)
    if not carrier then return false,"carrier_not_found" end
    local B=WolfBondPregnancyMorphBridge
    if not B or not B.getDebugStatus then return false,"pregnancy_morph_bridge_missing" end
    local st=safe(function() return B.getDebugStatus(carrier) end,nil)
    if not st then return false,"pregnancy_morph_status_failed" end
    log("pregnancy morph status target="..tostring(st.target)
        .." hooks="..tostring(st.hooks).." hookWhy="..tostring(st.hookReason)
        .." month="..tostring(st.month).." lastApplied="..tostring(st.lastAppliedMonth)
        .." changedBones="..tostring(st.lastChangedBones).." applied="..tostring(st.lastApplySucceeded)
        .." local="..tostring(st.localPlayer).." onlineID="..tostring(st.onlineID))
    return true,st
end

function D.VisualMorphProviderStatus(query)
    local carrier=D.ResolveCarrier(query)
    local actor=childActor()
    local render=TDDUPRenderMorphBridge
    if not render then pcall(require,"WolfBond/TDDUP_RenderMorphBridge_HF67"); render=TDDUPRenderMorphBridge end
    local ok,why=false,"hf67_render_bridge_missing"
    local carrierStatus=nil; local childStatus=nil
    if render then
        ok,why=render.Available()
        local _,cs=render.Status(carrier); carrierStatus=cs
        if actor then local _,as=render.Status(actor); childStatus=as end
    end
    log("visual provider=TDDUP-HF67-Java available="..tostring(ok).." why="..tostring(why)
        .." carrierStatus="..tostring(carrierStatus).." childStatus="..tostring(childStatus))
    return ok,{provider="TDDUP-HF67-Java",available=ok,reason=why,carrier=carrierStatus,child=childStatus}
end

function D.ReapplyPregnancyMorph(query)
    local carrier=D.ResolveCarrier(query)
    if not carrier then return false,"carrier_not_found" end
    local B=WolfBondPregnancyMorphBridge
    if not B or not B.applyCurrent then return false,"pregnancy_morph_bridge_missing" end
    local applied=safe(function() return B.applyCurrent(carrier,"hf64_debug_reapply",{silent=false}) end,false) == true
    local _,st=D.PregnancyMorphStatus(carrier)
    log("pregnancy morph reapply result="..tostring(applied)
        .." month="..tostring(st and st.month).." changedBones="..tostring(st and st.lastChangedBones))
    return applied,st
end

function D.Labor(query)
    local T=tools(); local carrier=D.ResolveCarrier(query)
    if not T or not T.ForceLabor then return false,"pregnancy_tools_missing" end
    if not carrier then return false,"carrier_not_found" end
    return T.ForceLabor(carrier,D.ResolvePartner(carrier))
end

function D.Birth(query)
    local T=tools(); local carrier=D.ResolveCarrier(query)
    if not T or not T.Birth then return false,"pregnancy_tools_missing" end
    if not carrier then return false,"carrier_not_found" end
    return T.Birth(carrier,D.ResolvePartner(carrier))
end

local function newborns(carrier)
    local H=WolfBondChildhood and WolfBondChildhood.BabyToChildHandoff or nil
    if H and H.FindNewborns then return H.FindNewborns(carrier) or {} end
    return {}
end

function D.NewbornStatus(query)
    local carrier=D.ResolveCarrier(query)
    if not carrier then return false,"carrier_not_found" end
    local list=newborns(carrier)
    log("newborn care items carrier="..nameOf(carrier).." count="..tostring(#list))
    for i,item in ipairs(list) do log(" newborn["..i.."]="..tostring(safe(function() return item:getName() end,"BabyWrapped"))) end
    return true,list
end

function D.RestoreBirthdayNewborn()
    local t=D._birthdayTransfer
    if not t or not t.item or not t.carrier then return true,"no_transfer" end
    local item=t.item; local carrier=t.carrier
    local current=safe(function() return item:getContainer() end,nil)
    local target=safe(function() return carrier:getInventory() end,nil)
    if not target then return false,"carrier_inventory_missing" end
    if current==target then D._birthdayTransfer=nil; return true,"already_restored" end
    local removed=true
    if current and current.Remove then removed=safe(function() current:Remove(item); return true end,false)==true end
    if not removed then return false,"remove_from_player_failed" end
    local added=safe(function() target:AddItem(item); return true end,false)==true
    if not added then
        if current and current.AddItem then safe(function() current:AddItem(item); return true end,false) end
        return false,"restore_to_carrier_failed"
    end
    D._birthdayTransfer=nil
    log("birthday newborn restored to original carrier="..nameOf(carrier))
    return true,"restored"
end

function D.OpenChildBirthday(name,hair,query)
    -- HF67G1: creator UI retired. Kept as a compatibility alias.
    return D.ConvertNewbornToChild(query)
end

childActor = function()
    local function isChild(a)
        if not a or not a.getModData then return false end
        local md=safe(function() return a:getModData() end,{}) or {}
        return md.WolfBondP35JPartyStyleChild==true
            or md.WolfBondFamilyRole=="child"
            or md.familyRole=="child"
            or md.WolfBondChildActor==true
            or md.WolfBondDescendant==true
    end
    local function accept(a)
        if a and isChild(a) then return a end
        return nil
    end

    local P35=WolfBondChildhood and WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe or nil
    local a=accept(P35 and P35.lastActor or nil)
    if a then return a end
    local P35D2=WolfBondChildhood and WolfBondChildhood.P35D2ForceAdoptWrappedBaby or nil
    a=accept(P35D2 and P35D2.lastActor or nil)
    if a then return a end

    if getSpecificPlayer then
        for i=0,3 do
            a=accept(safe(function() return getSpecificPlayer(i) end,nil))
            if a then return a end
        end
    end
    if WolfCompanion and type(WolfCompanion.members)=="table" then
        for i=1,#WolfCompanion.members do
            a=accept(WolfCompanion.members[i])
            if a then return a end
        end
    end
    return nil
end

local function childProfile(carrier)
    if not carrier or not WolfBondChildhood then return nil,nil end
    local reg=registry(); local childId=nil
    if reg and reg.Ensure then
        local life=reg.Ensure(carrier); childId=life and life.childId or nil
    end
    if childId and WolfBondChildhood.FindChildProfileById then
        local item,rec=WolfBondChildhood.FindChildProfileById(carrier,childId)
        if item then return item,rec end
    end
    -- Fallback: inspect top-level inventory for active child profile marker.
    local inv=safe(function() return carrier:getInventory() end,nil)
    local items=inv and safe(function() return inv:getItems() end,nil) or nil
    if items and items.size then
        local rawSize=safe(function() return items:size() end,0)
        local size=0
        local okSize,n=pcall(function() return rawSize + 0 end)
        if okSize and n then size=n else
            local okText,v=pcall(function() return tonumber(tostring(rawSize)) end)
            if okText and v then size=v end
        end
        for i=0,size-1 do
            local item=safe(function() return items:get(i) end,nil)
            local rec=item and WolfBondChildhood.GetRecord and WolfBondChildhood.GetRecord(item) or nil
            if rec and rec.convertedToProfile==true then return item,rec end
        end
    end
    return nil,nil
end

function D.ConvertNewbornToChild(query)
    local carrier=D.ResolveCarrier(query)
    if not carrier then
        debugNotice("Child birthday: pregnancy carrier not found.")
        return false,"carrier_not_found"
    end

    local B=WolfBond and WolfBond.HF67BPostpartumChild or nil
    if not B or not B.StartBirthday then
        debugNotice("Child birthday: safe family birthday bridge is unavailable.")
        return false,"hf67b_safe_birthday_bridge_missing"
    end

    local H=WolfBondChildhood and WolfBondChildhood.BabyToChildHandoff or nil
    local list=newborns(carrier)

    -- Preferred route: the carrier still owns the newborn.
    if #list>0 then
        local baby=list[1]
        if H and H.MarkAgeReady then
            local ok,why=H.MarkAgeReady(carrier,baby,3,{source="hf67e_lifecycle_debug"})
            if not ok then
                debugNotice("Child birthday could not mark the newborn ready: "..tostring(why))
                return false,why
            end
        end
        local started,result=B.StartBirthday(carrier,baby,"hf67e_lifecycle_debug_age3",
            safe(function() return baby:getName() end,"Child"),"Messy")
        if started then
            debugNotice("Age-up started. The child will enter the world automatically.")
        else
            debugNotice("Child birthday did not open: "..tostring(result))
        end
        return started,result
    end

    -- HF67E recovery route: the baby may have been handed to the other spouse,
    -- placed in the player's inventory, or retained as a previous age-3 recovery anchor.
    if B.StartFirstFamilyBirthday then
        local started,result=B.StartFirstFamilyBirthday("hf67e_lifecycle_debug_family_scan","Child","Messy")
        if started then
            debugNotice("Age-up started from the family inventory. The child will enter the world automatically.")
        else
            debugNotice("No bonded-family newborn could be aged: "..tostring(result))
        end
        return started,result
    end

    debugNotice("No active newborn was found in either spouse inventory.")
    return false,"no_active_newborn"
end

function D.SetChildAge(age,query)
    age=math.max(3,math.min(18,math.floor(tonumber(age) or 3)))
    local carrier=D.ResolveCarrier(query)
    if not carrier then return false,"carrier_not_found" end
    local profile,record=childProfile(carrier)
    if not record then
        local ok,why=D.ConvertNewbornToChild(carrier)
        if not ok then return false,"child_creation_missing:"..tostring(why) end
        if tostring(why)=="creator_opened" then
            log("child age request deferred until birthday creator is accepted targetAge="..tostring(age))
            return true,{ pendingCreator=true, targetAge=age, reason="accept_birthday_creator_then_run_age_again" }
        end
        profile,record=childProfile(carrier)
    end
    if not record then return false,"child_record_missing_after_creator" end

    -- This is intentionally a debug override. Normal aging remains untouched.
    record.debugAgeYears=age
    record.ageYears=age
    record.debugAgeSource="hf64_lifecycle_debug"
    if WolfBondChildhood.UpdateRecordAging then safe(function() return WolfBondChildhood.UpdateRecordAging(record) end,nil) end
    if WolfBondChildhood.AgeStages and WolfBondChildhood.AgeStages.ApplyToRecord then
        safe(function() return WolfBondChildhood.AgeStages.ApplyToRecord(record) end,nil)
    end
    if profile and profile.setName then
        safe(function() profile:setName((record.name or "Child").." - "..tostring(record.stage or ("age"..age))) end,nil)
    end

    local actor=childActor()
    local morphOk,morphWhy=false,"child_actor_missing"
    if actor and WolfBondChildhood.ApplyGrowthPresetToActor then
        morphOk,morphWhy=WolfBondChildhood.ApplyGrowthPresetToActor(actor,age)
        local amd=actor:getModData()
        amd.WolfBondChildhood=record
        amd.WolfBondChildID=record.childId
        amd.WolfBondChildId=record.childId
        amd.WolfBondFamilyRole="child"
        amd.WolfBondDescendant=true
        amd.WolfBondNoAdultContent=true
    end

    local adultSummary=nil
    if age>=18 and WolfBondChildhood.AdultHandoff and WolfBondChildhood.AdultHandoff.BuildSummary then
        adultSummary=WolfBondChildhood.AdultHandoff.BuildSummary(record)
    end
    log("child age="..tostring(age).." stage="..tostring(record.stage).." actor="..tostring(actor~=nil)
        .." morph="..tostring(morphOk).." morphWhy="..tostring(morphWhy)
        ..(age>=18 and " adultHandoff=profile_only" or ""))
    return true,{age=age,stage=record.stage,actor=actor,morphOk=morphOk,morphWhy=morphWhy,adultSummary=adultSummary,record=record}
end

function D.Status(query)
    local p,s=D.Pair(); local carrier=D.ResolveCarrier(query); local T=tools()
    local stage=D.RelationshipStage()
    local preg=nil; local feature=nil; local private=nil
    if carrier and carrier.getModData then
        local md=carrier:getModData(); feature=md.WolfBondPregnancyFeatureBridge; private=md.WolfBondPrivatePregnancy
        preg=md.WolfBondPregnancyState
    end
    local babies=carrier and newborns(carrier) or {}
    local profile,record=nil,nil
    if carrier then profile,record=childProfile(carrier) end
    local actor=childActor()
    local age=record and tonumber(record.ageYears or record.debugAgeYears) or nil
    local morphStatus=nil
    if carrier and WolfBondPregnancyMorphBridge and WolfBondPregnancyMorphBridge.getDebugStatus then
        morphStatus=safe(function() return WolfBondPregnancyMorphBridge.getDebugStatus(carrier) end,nil)
    end
    local status={
        version=D.VERSION, player=nameOf(p), spouse=nameOf(s), relationship=stage,
        carrier=nameOf(carrier), inseminated=private and private.inseminated==true or false,
        pregnant=(private and private.pregnant==true) or (preg and preg.active==true) or false,
        month=feature and feature.month or nil, pregnancyStage=feature and feature.stage or (private and private.stage),
        labor=feature and feature.laborPending==true or false, newbornCount=#babies,
        childProfile=record~=nil, childAge=age, childStage=record and record.stage or nil,
        childActor=actor~=nil, adultReady=record and record.adultReady==true or false,
        adultSystemsEntered=record and record.adultSystemsEntered==true or false,
        morphHooks=morphStatus and morphStatus.hooks or false,
        morphHookReason=morphStatus and morphStatus.hookReason or nil,
        morphMonth=morphStatus and morphStatus.month or nil,
        morphLastAppliedMonth=morphStatus and morphStatus.lastAppliedMonth or nil,
        morphChangedBones=morphStatus and morphStatus.lastChangedBones or nil,
        morphApplied=morphStatus and morphStatus.lastApplySucceeded==true or false,
    }
    log("status relationship="..tostring(status.relationship).." carrier="..tostring(status.carrier)
        .." inseminated="..tostring(status.inseminated).." pregnant="..tostring(status.pregnant)
        .." month="..tostring(status.month).." pstage="..tostring(status.pregnancyStage).." labor="..tostring(status.labor)
        .." newborns="..tostring(status.newbornCount).." childProfile="..tostring(status.childProfile)
        .." childAge="..tostring(status.childAge).." childStage="..tostring(status.childStage)
        .." childActor="..tostring(status.childActor).." adultReady="..tostring(status.adultReady)
        .." adultEntered="..tostring(status.adultSystemsEntered)
        .." morphHooks="..tostring(status.morphHooks)
        .." morphMonth="..tostring(status.morphMonth)
        .." morphApplied="..tostring(status.morphApplied)
        .." morphBones="..tostring(status.morphChangedBones)
        .." morphWhy="..tostring(status.morphHookReason))
    if T and T.Status and carrier then
        local ok=pcall(function() return T.Status(carrier) end)
        if not ok then pcall(function() T.Status(nameOf(carrier)) end) end
    end
    return status
end

function D.Next(query)
    local stage=D.RelationshipStage()
    local idx=0; for i,v in ipairs(D.relationshipStages) do if v==stage then idx=i break end end
    if idx==0 or idx<#D.relationshipStages then return D.NextRelationship() end

    local carrier=D.ResolveCarrier(query)
    if not carrier then return false,"carrier_not_found" end
    local md=carrier:getModData(); local pp=md.WolfBondPrivatePregnancy or {}; local f=md.WolfBondPregnancyFeatureBridge or {}
    local actor=childActor()
    if actor and D._birthdayTransfer then
        local ok,why=D.RestoreBirthdayNewborn()
        if not ok then return false,"birthday_newborn_restore_failed:"..tostring(why) end
    end
    local list=newborns(carrier)
    local profile,record=childProfile(carrier)

    if pp.pregnant==true or f.pregnant==true then
        if f.laborPending==true or tostring(f.stage)=="labor" or tostring(pp.stage)=="labor" then return D.Birth(carrier) end
        local month=math.max(1,math.min(9,tonumber(f.month) or 1))
        if month<9 then return D.SetPregnancyMonth(month+1,carrier) end
        return D.Labor(carrier)
    end
    if #list>0 then
        if not actor then
            local ok,res=D.OpenChildBirthday((safe(function() return list[1]:getName() end,"Child") or "Child"),"Messy",carrier)
            if ok then log("child creator opened; ACCEPT the child creator UI, then run Next again") end
            return ok,res
        end
        if not record then return D.ConvertNewbornToChild(carrier) end
    end
    if record or actor then
        local age=record and tonumber(record.ageYears or record.debugAgeYears) or 3
        if age<18 then return D.SetChildAge(math.max(3,age+1),carrier) end
        if WolfBondChildhood and WolfBondChildhood.AdultHandoff and record then
            local summary,why=WolfBondChildhood.AdultHandoff.BuildSummary(record)
            log("adult boundary reached: "..tostring(why).."; adult actor/system entry remains intentionally disabled")
            return true,summary
        end
        return false,"adult_profile_only_no_record"
    end
    if pp.inseminated==true and pp.lastInsemination and pp.lastInsemination.viable==true then return D.Conceive(carrier) end
    return D.Inseminate(carrier)
end

function D.Help()
    log("===== HF67 lifecycle debug =====")
    log("TDDUP_HF67_Lifecycle_Status()")
    log("TDDUP_HF67_Lifecycle_Next() -- advances one logical stage")
    log("TDDUP_HF67_Relationship_Set('stranger|acquaintance|friend|close_friend|romantic_interest|lover|spouse')")
    log("TDDUP_HF67_Relationship_Release() -- return to normal relationship stage calculation")
    log("TDDUP_HF67_DebugInseminate(); TDDUP_HF67_DebugConceive()")
    log("TDDUP_HF67_VisualMorph_Status(); TDDUP_HF67_PregnancyMonth(1..9); TDDUP_HF67_PregnancyMorph_Status(); TDDUP_HF67_PregnancyMorph_Reapply()")
    log("TDDUP_HF67_Labor(); TDDUP_HF67_Birth()")
    log("TDDUP_HF67_NewbornStatus(); TDDUP_HF67_ChildBirthday(name,hair); TDDUP_HF67_ChildAge(3..18)")
    log("Age 18 applies the normal morph and builds AdultHandoff summary; adult system entry is still profile-only/disabled.")
    return true
end

-- Console aliases.
function TDDUP_HF66_Lifecycle_Help() return D.Help() end
function TDDUP_HF66_Lifecycle_Status(query) return D.Status(query) end
function TDDUP_HF66_Lifecycle_Next(query) return D.Next(query) end
function TDDUP_HF66_Relationship_Set(stage) return D.SetRelationship(stage) end
function TDDUP_HF66_Relationship_Release() return D.ClearRelationshipOverride() end
function TDDUP_HF66_DebugInseminate(query) return D.Inseminate(query) end
function TDDUP_HF66_DebugConceive(query) return D.Conceive(query) end
function TDDUP_HF66_VisualMorph_Status(query) return D.VisualMorphProviderStatus(query) end
function TDDUP_HF66_PregnancyMonth(month,query) return D.SetPregnancyMonth(month,query) end
function TDDUP_HF66_PregnancyMorph_Status(query) return D.PregnancyMorphStatus(query) end
function TDDUP_HF66_PregnancyMorph_Reapply(query) return D.ReapplyPregnancyMorph(query) end
function TDDUP_HF66_Labor(query) return D.Labor(query) end
function TDDUP_HF66_Birth(query) return D.Birth(query) end
function TDDUP_HF66_NewbornStatus(query) return D.NewbornStatus(query) end
function TDDUP_HF66_ChildBirthday(name,hair,query) return D.OpenChildBirthday(name,hair,query) end
function TDDUP_HF66_ChildAge(age,query) return D.SetChildAge(age,query) end

-- HF67 primary console API.
function TDDUP_HF67_Lifecycle_Help() return D.Help() end
function TDDUP_HF67_Lifecycle_Status(query) return D.Status(query) end
function TDDUP_HF67_Lifecycle_Next(query) return D.Next(query) end
function TDDUP_HF67_Relationship_Set(stage) return D.SetRelationship(stage) end
function TDDUP_HF67_Relationship_Release() return D.ClearRelationshipOverride() end
function TDDUP_HF67_DebugInseminate(query) return D.Inseminate(query) end
function TDDUP_HF67_DebugConceive(query) return D.Conceive(query) end
function TDDUP_HF67_VisualMorph_Status(query) return D.VisualMorphProviderStatus(query) end
function TDDUP_HF67_PregnancyMonth(month,query) return D.SetPregnancyMonth(month,query) end
function TDDUP_HF67_PregnancyMorph_Status(query) return D.PregnancyMorphStatus(query) end
function TDDUP_HF67_PregnancyMorph_Reapply(query) return D.ReapplyPregnancyMorph(query) end
function TDDUP_HF67_Labor(query) return D.Labor(query) end
function TDDUP_HF67_Birth(query) return D.Birth(query) end
function TDDUP_HF67_NewbornStatus(query) return D.NewbornStatus(query) end
function TDDUP_HF67_ChildBirthday(name,hair,query) return D.OpenChildBirthday(name,hair,query) end
function TDDUP_HF67_ChildAge(age,query) return D.SetChildAge(age,query) end

-- HF65 compatibility aliases.
TDDUP_HF65_Lifecycle_Help=TDDUP_HF66_Lifecycle_Help
TDDUP_HF65_Lifecycle_Status=TDDUP_HF66_Lifecycle_Status
TDDUP_HF65_Lifecycle_Next=TDDUP_HF66_Lifecycle_Next
TDDUP_HF65_Relationship_Set=TDDUP_HF66_Relationship_Set
TDDUP_HF65_Relationship_Release=TDDUP_HF66_Relationship_Release
TDDUP_HF65_DebugInseminate=TDDUP_HF66_DebugInseminate
TDDUP_HF65_DebugConceive=TDDUP_HF66_DebugConceive
TDDUP_HF65_VisualMorph_Status=TDDUP_HF66_VisualMorph_Status
TDDUP_HF65_PregnancyMonth=TDDUP_HF66_PregnancyMonth
TDDUP_HF65_PregnancyMorph_Status=TDDUP_HF66_PregnancyMorph_Status
TDDUP_HF65_PregnancyMorph_Reapply=TDDUP_HF66_PregnancyMorph_Reapply
TDDUP_HF65_Labor=TDDUP_HF66_Labor
TDDUP_HF65_Birth=TDDUP_HF66_Birth
TDDUP_HF65_NewbornStatus=TDDUP_HF66_NewbornStatus
TDDUP_HF65_ChildBirthday=TDDUP_HF66_ChildBirthday
TDDUP_HF65_ChildAge=TDDUP_HF66_ChildAge

-- HF64 aliases retained so existing debug notes/scripts keep working.
function TDDUP_HF64_Lifecycle_Help() return D.Help() end
function TDDUP_HF64_Lifecycle_Status(query) return D.Status(query) end
function TDDUP_HF64_Lifecycle_Next(query) return D.Next(query) end
function TDDUP_HF64_Relationship_Set(stage) return D.SetRelationship(stage) end
function TDDUP_HF64_Relationship_Release() return D.ClearRelationshipOverride() end
function TDDUP_HF64_DebugInseminate(query) return D.Inseminate(query) end
function TDDUP_HF64_DebugConceive(query) return D.Conceive(query) end
function TDDUP_HF64_VisualMorph_Status(query) return D.VisualMorphProviderStatus(query) end
function TDDUP_HF64_PregnancyMonth(month,query) return D.SetPregnancyMonth(month,query) end
function TDDUP_HF64_PregnancyMorph_Status(query) return D.PregnancyMorphStatus(query) end
function TDDUP_HF64_PregnancyMorph_Reapply(query) return D.ReapplyPregnancyMorph(query) end
function TDDUP_HF64_Labor(query) return D.Labor(query) end
function TDDUP_HF64_Birth(query) return D.Birth(query) end
function TDDUP_HF64_NewbornStatus(query) return D.NewbornStatus(query) end
function TDDUP_HF64_ChildBirthday(name,hair,query) return D.OpenChildBirthday(name,hair,query) end
function TDDUP_HF64_ChildAge(age,query) return D.SetChildAge(age,query) end

-- HF63 aliases retained so existing debug notes/scripts keep working.
TDDUP_HF63_Lifecycle_Help=TDDUP_HF64_Lifecycle_Help
TDDUP_HF63_Lifecycle_Status=TDDUP_HF64_Lifecycle_Status
TDDUP_HF63_Lifecycle_Next=TDDUP_HF64_Lifecycle_Next
TDDUP_HF63_Relationship_Set=TDDUP_HF64_Relationship_Set
TDDUP_HF63_Relationship_Release=TDDUP_HF64_Relationship_Release
TDDUP_HF63_DebugInseminate=TDDUP_HF64_DebugInseminate
TDDUP_HF63_DebugConceive=TDDUP_HF64_DebugConceive
TDDUP_HF63_VisualMorph_Status=TDDUP_HF64_VisualMorph_Status
TDDUP_HF63_PregnancyMonth=TDDUP_HF64_PregnancyMonth
TDDUP_HF63_PregnancyMorph_Status=TDDUP_HF64_PregnancyMorph_Status
TDDUP_HF63_PregnancyMorph_Reapply=TDDUP_HF64_PregnancyMorph_Reapply
TDDUP_HF63_Labor=TDDUP_HF64_Labor
TDDUP_HF63_Birth=TDDUP_HF64_Birth
TDDUP_HF63_NewbornStatus=TDDUP_HF64_NewbornStatus
TDDUP_HF63_ChildBirthday=TDDUP_HF64_ChildBirthday
TDDUP_HF63_ChildAge=TDDUP_HF64_ChildAge

local function lifecycleContextDisabled()
    return true
end


function TDDUP_HF67E_ChildBirthday(name,hair,query)
    return D.OpenChildBirthday(name or "Child",hair or "Messy",query)
end

function TDDUP_HF67E_AgeNewbornToChild(query)
    return D.ConvertNewbornToChild(query)
end

TDDUP_HF67G1_AgeNewbornToChild = function(query) return D.ConvertNewbornToChild(query) end
TDDUP_HF67G_AgeNewbornToChild = TDDUP_HF67G1_AgeNewbornToChild

log("loaded "..D.VERSION.." debugContext=false consoleHelpers=true relationshipStages=7 pregnancyClock=90day-authoritative pregnancyMorph=verified childAge3Route=hf67g1_direct_no_ui childMorphAges=3to18")
