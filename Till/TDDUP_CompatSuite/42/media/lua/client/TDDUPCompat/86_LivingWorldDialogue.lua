-- HF94 R2: optional read-only chronology adapter. No BTF/WF imports or gameplay ownership.
local ok, T = pcall(require, "WolfBond/WolfBond_DialogueExtension")
-- PZ require may return a boolean; use the public interface table.
T = WolfBond and WolfBond.DialogueExtension
if not ok or not T or T.interfaceVersion ~= 1 then
    print("[CompatSuite P16.14] Living World needs the matching dialogue interface; skipped")
    return
end
if T.livingWorldInstalled then return T end
T.livingWorldInstalled = true
TDDUPCompat = TDDUPCompat or {}
TDDUPCompat.LivingWorld = T
T.version = "p16.14-r1-threat-dialogue"

local function active(id)
    local ok, found = pcall(function() return getActivatedMods():contains(id) end)
    return ok and found == true
end
local function player0()
    return (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer())
end
local function loreHour()
    if WF_BTF_Bridge and WF_BTF_Bridge.hour then return WF_BTF_Bridge.hour() end
    local gt = getGameTime()
    local y, m = gt:getYear(), gt:getMonth() + 1
    if y < 1993 or (y == 1993 and m < 7) then return -1 end
    if y > 1993 or m > 7 then return 181 end
    return (gt:getDay() + 1 - 9) * 24 + gt:getTimeOfDay() - 9
end
local function wfWindow(h)
    if h >= 180 then return "silence" end
    if h >= 150 then return "retreat" end
    if h >= 132 then return "fading" end
    if h >= 108 then return "checkpoint" end
    if h >= 48 then return "riot" end
    if h >= 24 then return "panic" end
    if h >= 0 then return "opening" end
    return "before"
end
local function read()
    local btf = active("BeforeTheFall") or (BTF and BTF.Phase ~= nil)
    local wf = active("WF_BTF_Immersion_R1") or WF_BTF_Bridge ~= nil
    if not btf and not wf then return {enabled=false, full=true, phase="Vanilla"} end
    local s = {enabled=true, full=false, phase="Pending", btf=btf, wf=wf}
    if wf then s.hour=loreHour(); s.window=wfWindow(s.hour) end
    if btf then
        local p, ph, regions = player0(), BTF and BTF.Phase, BTF and BTF.Regions
        if not (p and ph and regions and ph.isInitialized and ph.isInitialized()) then return s end
        local x,y=p:getX(),p:getY()
        local id=regions.getRegionAt(x,y)
        s.region=id
        s.phase=ph.stageName(id)
        s.day=ph.dayF()
        s.finalDay=ph.finalDay() + (tonumber(ph.FALL_DAYS) or 2)
        -- Both the last regional fall and its two-day conversion must finish.
        -- Recheck actual regional progress, including living-outbreak thresholds.
        if s.day >= s.finalDay then
            s.btfFull=true
            local ids=regions.allIds()
            for i=1,#ids do
                if ph.getRegionPhase(ids[i]) ~= ph.COLLAPSE or ph.fallProgress(ids[i]) < 1 then
                    s.btfFull=false; break
                end
            end
        end
        if s.phase == "Collapse" and ph.fallProgress(id) >= 1 then s.phase="LocalAftermath" end
    else
        -- WF is declared dependent on BTF; this fallback is only for load order.
        s.phase="Pending"
    end
    s.full = (not btf or s.btfFull == true) and (not wf or s.hour >= 180)
    if s.full then s.phase="TotalCollapse" end
    return s
end
function T.status()
    -- Cache only for one world-clock value and player tile; candidate filtering
    -- may call this hundreds of times during a single Chatterbox selection.
    local ok,k=pcall(function()
        local gt,p=getGameTime(),player0()
        return tostring(gt:getWorldAgeHours()) .. ":" .. tostring(p and math.floor(p:getX())) .. ":" .. tostring(p and math.floor(p:getY()))
            .. ":" .. tostring(BTF and BTF.Phase and BTF.Phase.isInitialized and BTF.Phase.isInitialized())
            .. ":" .. tostring(WF_BTF_Bridge ~= nil)
    end)
    if ok and T.cacheKey==k and T.cached then return T.cached end
    local success,s=pcall(read)
    if not success then
        local enabled=active("BeforeTheFall") or active("WF_BTF_Immersion_R1") or BTF~=nil or WF_BTF_Bridge~=nil
        s={enabled=enabled, full=not enabled, phase=enabled and "Pending" or "Vanilla", error=tostring(s)}
    end
    if ok then T.cacheKey=k; T.cached=s end
    return s
end
function T.restrictLegacy() local s=T.status(); return s.enabled and not s.full end

-- Use the uploaded P16.13 suite's existing allegiance resolver, without making
-- the suite a dependency. Preserve hostile BTF NPCs as threat candidates.
local genericProtected=T.protectedActor
function T.protectedActor(z)
    if not z then return false end
    local ok,dragged=pcall(function() return z:isReanimatedForGrappleOnly() end)
    if ok and dragged==true then return true end
    local npc=BTF and BTF.Npc
    if npc and npc.isNpcZombie then
        local identified,isNPC=pcall(npc.isNpcZombie,z)
        if identified and isNPC==true then
            local link=BTF.PetsLink
            if link and link.hostile then
                local checked,hostile=pcall(link.hostile,z)
                if checked then return hostile~=true end
            end
            -- Tagged civilian whose allegiance provider is still loading.
            return true
        end
    end
    -- Actor allegiance is independent of the outbreak calendar. The same
    -- resolver handles normal life, collapse, and non-BTF NPC integrations.
    local g=TDDUPCompat and TDDUPCompat.NPCProtection
    if g and g.protected then
        local ok,v=pcall(g.protected,z); if ok and v==true then return true end
    end
    if g and g.isStayWithMe then
        local ok,v=pcall(g.isStayWithMe,z); if ok and v==true then return true end
    end
    local link=BTF and BTF.PetsLink
    if link and link.friendly then
        local ok,v=pcall(link.friendly,z); if ok and v==true then return true end
    end
    return genericProtected and genericProtected(z)==true or false
end
function T.excludeFromMemories(z)
    local npc=BTF and BTF.Npc
    if npc and npc.isNpcZombie then
        local ok,v=pcall(npc.isNpcZombie,z); if ok and v==true then return true end
    end
    return false
end

-- Original IDs, line timing, onComplete callbacks and relationship stages are retained.
local INTRO = {
    stranger={"I'm not sure we've met. I'm glad to have someone to talk to.","We haven't. We can start with names.","No promises, then. Just a little company?","That sounds fair."},
    acquaintance={"Hey, I know you. Small town, isn't it?","I thought that was you. How have you been?","We should catch up while we have a minute.","Sure. Let's go together."},
    friend={"Good to see you. What are you doing today?","Not much that can't wait. Want some company?","Actually, I could use that.","Then you've got it."},
    close_friend={"I was just about to come find you.","You know you never have to ask twice.","It's good having someone I can count on.","Same here. What's the plan?"},
    romantic_interest={"I wasn't sure you'd want to spend the day with me.","I was hoping you'd ask, actually.","Well, then. Shall we?","I'd like that."},
    lover={"Morning, {partner}. What have we got planned?","A little time together would be nice.","Then let's make some room for it.","Deal. I'm coming with you."},
    spouse={"Morning, {partner}. What's on our list today?","A few errands, maybe something nice for dinner.","Let's get the boring stuff done together.","Always. Lead the way, {partner}."},
}
local OPEN = {
    Alarm={"Something feels off today. Have you noticed?","A little. Let's keep an ear on the news before we make plans."},
    Quarantine={"With the restrictions around here, we should think before going out.","Agreed. Let's keep our plans flexible and check what we actually know."},
    Chaos={"Things are getting dangerous around here. We need to be careful.","Let's stay together and avoid trouble. We don't know how far this has spread."},
    Collapse={"It feels like things are breaking down around here.","We should be ready to look after ourselves. There may still be help elsewhere."},
    LocalAftermath={"This area has changed so much. I wonder how other towns are doing.","We can't know from here. Let's take care of what we can."},
}
local RADIO = {
    stranger={"Hello? Is this frequency in use?","I'm here. Is there something you need?","Just looking for someone to talk to.","All right. We can meet and introduce ourselves."},
    acquaintance={"Hey, I recognize that voice.","Small world. Are you nearby?","Yes. Want to meet up?","Sure. Let's find each other."},
    friend={"Hey, it's me. Got a minute?","Of course. What's up?","Thought we could get together.","Sounds good. See you soon."},
    close_friend={"There you are. I've been trying your channel.","I'm listening. Want me to come over?","Yeah, I'd like that.","On my way."},
    romantic_interest={"I was hoping you'd be on this channel.","I was hoping you'd call.","Would you like to meet?","I'd like that very much."},
    lover={"Hey, {partner}. Are you free?","For you, yes. Where are you?","Come see me when you can.","I'll be there."},
    spouse={"Hey, {partner}. Can you hear me?","Loud and clear. What's the plan?","Let's meet up and go together.","Of course. See you soon, {partner}."},
}
local CLOSERS={
    stranger={"We can travel together for now, if that's all right.","Fair. Let's see how it goes."},
    acquaintance={"We know each other a little. Want to stick together?","Sure. We can help each other out."},
    friend={"I'm glad you're here. Let's look out for each other.","That's what friends are for."},
    close_friend={"You're not doing this alone, you know.","Neither are you. Let's go."},
    romantic_interest={"I'm glad I get to be here with you.","Me too. Stay close, okay?"},
    lover={"Whatever happens, I'm here with you, {partner}.","I know. We'll figure it out together."},
    spouse={"Whatever comes next, we face it together, {partner}.","Together. Always."},
}
function T.opening(scene,id)
    if not T.restrictLegacy() then return scene end
    local stage=tostring(id):match("^TDDUP_moodarc_start_(.+)$")
    local radio=tostring(id):match("^TDDUP_moodarc_radio_(.+)$")
    local legacy=id=="new_save_outbreak_intro"
    if legacy then stage="spouse" end
    if not stage and not radio then return scene end
    local state=T.status()
    local texts=radio and RADIO[radio] or INTRO[stage]
    if not texts then return scene end
    local result={}
    for k,v in pairs(scene) do result[k]=v end
    result.lines={}
    local opening=OPEN[state.phase]
    local closing=CLOSERS[stage or radio]
    for i,line in ipairs(scene.lines or {}) do
        local c={}; for k,v in pairs(line) do c[k]=v end
        local t=texts[i]
        if opening and not radio then t=i<=2 and opening[i] or closing[i-2] end
        if opening and radio and i==3 then t="Let's meet somewhere we can talk safely." end
        if legacy and i==5 then t=opening and "Till death do us part, {partner_vow}." or "I wouldn't have it any other way, {partner}." end
        c.text=t or line.text; c.template=nil; c.stageVariants=nil
        result.lines[i]=c
    end
    result.outbreakOpening=true
    return result
end

-- Conservative admission gate for authored apocalypse assumptions. Situational
-- medical/combat/needs warnings remain eligible, unless the actual text assumes ruin.
local heldCats={looting_scavenging=true,milestones_memory=true}
local heldSubs={future_loss_reflection=true,friends_family_missing=true,outbreak_origin_questions=true,
    old_world_luxuries=true,intimate_memory_callback=true,unchanged_absurdities=true,days_survived=true,
    safehouse_claimed=true,first_power_generator_on=true}
local phrases={"before all this","before everything fell","before the outbreak","before the world","before we ran",
    "world fell","world ended","world went","world is gone","world's gone","world has ended","world was gone",
    "world we lost","world we knew","old world","old-world","end of the world","end of civilization","civilization is gone",
    "civilization ended","everything fell apart","everything we lost","lost everything","after the collapse","since the collapse",
    "after the outbreak","since the outbreak","apocalypse","post-apocalyptic","last people","anyone left","anyone is left","anyone else left","everyone else is gone",
    "nobody left","no one left","everyone is gone","the world got","different world","what's left of the world",
    "what we left behind","life we lost","used to be normal","when things were normal","back when we","before things went",
    "before things got","before this happened","before this started","before it all","when the world","after everything started",
    "before everything changed","world outside is","surviving recipe","abandoned town","abandoned city","no more police",
    "nobody's coming","no help is coming","no one is coming","ruins of","in ruins","all that's left","all that is left",
    "civilization have left","the world like this","world still allows","world made necessary","world is ending",
    "what this world takes","what this world has","world has become","the world changed","everything changed",
    "no deadheads","deadheads","place we came from anymore","this was our neighborhood","what it used to be",
    "people used to","everyone used to","nobody's going to","nobody comes","world took","world takes",
    "what we used to have","used to have a life","used to go to","before we lost","never coming back",
    "back when things","when people still","what's left of civilization","no more civilization","we're all that's left"}
function T.textAllowed(text)
    local low=string.lower(tostring(text or ""))
    for i=1,#phrases do if low:find(phrases[i],1,true) then return false end end
    return true
end
local function inspect(lines)
    if type(lines) ~= "table" then return true end
    for _,l in ipairs(lines) do
        if type(l)=="string" and not T.textAllowed(l) then return false end
        if type(l)=="table" then
            if not T.textAllowed(l.text or l.template) then return false end
            for _,v in pairs(type(l.stageVariants)=="table" and l.stageVariants or {}) do
                if type(v)=="string" and not T.textAllowed(v) then return false end
                if type(v)=="table" and not T.textAllowed(v.text or v.template) then return false end
            end
        end
    end
    return true
end
function T.allowed(scene)
    if not T.restrictLegacy() or type(scene)~="table" then return true end
    if scene.outbreakOpening or scene.outbreakChronology or scene.extensionContext then return true end
    local id=tostring(scene.id or "")
    if id=="new_save_outbreak_intro" or id:match("^TDDUP_moodarc_start_") or id:match("^TDDUP_moodarc_radio_") then return true end
    local cat,sub=tostring(scene.category or ""),tostring(scene.subcategory or "")
    if heldCats[cat] or heldSubs[sub] or sub:match("^location_") then return false,"outbreak_legacy_context" end
    if not inspect(scene.lines) then return false,"outbreak_future_knowledge" end
    for _,variant in pairs(type(scene.stageVariants)=="table" and scene.stageVariants or {}) do
        if type(variant)=="table" and not inspect(variant.lines) then return false,"outbreak_future_knowledge" end
    end
    return true
end

-- Regional scenes and separate national atmosphere windows. No claim of actually
-- seeing a helicopter, hearing a specific broadcast, or witnessing a riot.
local PHASE={
    Normal={"It's good having a quiet moment. What are you thinking about today?","Just taking the day as it comes. We can make plans as we go."},
    Alarm={"Something about the way people are acting worries me.","Let's check the news and not jump to conclusions."},
    Quarantine={"Restrictions make even ordinary errands complicated.","Let's find out what's open and avoid taking chances."},
    Chaos={"Things are getting out of hand around here.","We should keep our distance from trouble and have a way home."},
    Collapse={"I don't know how much help we can count on here anymore.","We can look after each other and keep checking what is still working."},
    LocalAftermath={"This town doesn't feel like the place it used to be.","There may still be people and help elsewhere. We can't assume the worst everywhere."},
    TotalCollapse={"I kept hoping things would settle down. I don't think we can count on that now.","Then we build a life with what we have, one day at a time."},
}
local WINDOW={
    opening={"I wonder if there's anything on the news worth paying attention to.","We can check later. I don't want to spend the whole day worrying."},
    panic={"If people start panic buying, ordinary shopping could become a mess.","Let's get what we actually need, without getting caught in a crowd."},
    riot={"If the unrest spreads here, I don't want to be stuck in a crowd.","Agreed. We'll take the quieter route and keep our options open."},
    checkpoint={"If there are roadblocks or fighting, we shouldn't try to push through.","Let's stay clear of checkpoints until we know what's happening."},
    fading={"I'm worried the emergency services may be stretched thin.","Let's be ready to manage on our own, but keep listening for updates."},
    retreat={"I wonder how long outside help can keep going.","We shouldn't rely on it. Let's keep a plan for ourselves."},
    silence={"I wish we knew how much help was still out there.","Until we know, let's take things a day at a time."},
    infrastructure={"Maybe we should keep a little water and a flashlight handy, just in case.","Good idea. No reason to wait until something stops working."},
    sirens={"If we hear emergency sirens, let's give the responders room to work.","Agreed. We can stay out of their way."},
    helicopters={"If helicopters start passing over, I wonder what they're doing.","Could be any number of things. Let's not guess until we know more."},
    warzone={"If we hear gunfire, we're not going to investigate it, are we?","No. We stay clear and look for somewhere safe."},
    jets={"Military aircraft don't necessarily mean help is coming here.","Right. Let's listen for instructions instead of following the noise."},
    airstrike={"If there's fighting close enough for us to hear, we need to stay well away.","We will. No trying to find out what's happening by getting closer."},
}
-- Exact half-open R14 atmosphere windows, with the same regional restrictions
-- as WF_BTF_Bridge.allowCue. These are conversational opportunities, not cues.
local WF_WINDOWS={
    {"opening",0,24}, {"panic",24,72,"not_normal"}, {"riot",48,96,"riot"},
    {"checkpoint",108,150,"battle"}, {"fading",132,180}, {"retreat",150,180},
    {"infrastructure",0.75,60}, {"sirens",2,180}, {"helicopters",8,180},
    {"warzone",54,180,"battle"}, {"jets",118,180}, {"airstrike",124,174},
}
local function wfAllowed(rule,phase)
    if rule=="not_normal" then return phase~="Normal" end
    if rule=="riot" then return phase=="Quarantine" or phase=="Chaos" end
    if rule=="battle" then return phase=="Chaos" or phase=="Collapse" or phase=="LocalAftermath" end
    return true
end
local REL={
    stranger="For now, let's keep each other informed.", acquaintance="We can keep in touch and help where we can.",
    friend="I'm glad I've got a friend here.", close_friend="You know you can count on me, right?",
    romantic_interest="I'm glad I'm spending this time with you.", lover="I'm here with you, {partner}.",
    spouse="Whatever comes, we're a team, {partner}.", estranged="We can work together, even if things between us are complicated."
}
local NEIGHBOR = {
    Normal={"It's nice seeing the neighborhood going about its day.","Maybe we should take a walk while we have the time.","That sounds good. Let's go together."},
    Pending={"What's on your mind today?","Just thinking about what we should do next.","We can figure that out together."},
    Alarm={"I wonder how everyone around here is doing.","We can check in if it's safe. Let's not spread rumors.","Good idea. People need to look out for each other."},
    Quarantine={"This street feels different with the restrictions.","Let's check what we're allowed to do before we go far.","We can stay close to home for now."},
    Chaos={"We should be careful around the neighborhood now.","Agreed. Let's keep a way back and avoid trouble.","We'll look out for each other."},
    Collapse={"I don't know who we can count on around here anymore.","We can't assume everyone's gone. Let's keep our eyes open.","And keep each other safe."},
    LocalAftermath={"It's hard seeing what's happened to this neighborhood.","There may still be people who need help elsewhere.","We'll take things carefully, together."},
}
function T.neighborhood()
    local s=T.status()
    if not s.enabled or s.full then return nil end
    return NEIGHBOR[s.phase] or NEIGHBOR.Pending
end
function T.candidates(pair,cf)
    local s=T.status(); if not s.enabled or s.phase=="Pending" then return {} end
    local stage=cf.getRelationshipStage(pair)
    local pd=WolfBond.PairedDialogue
    local results={}
    local function add(key, texts)
        if not texts then return end
        local id="tddup_outbreak_"..key.."_"..stage
        if not pd.getScene(id) then
            local lines={}
            local all={texts[1],texts[2],REL[stage] or REL.stranger,"Agreed. Let's take it as it comes."}
            for i=1,#all do lines[i]={speaker=i%2==1 and "spouseA" or "spouseB",lineId=id.."_"..i,idea=id.."_"..i,text=all[i]} end
            cf.registerScene(id,{category="outbreak_chronology",subcategory=id,severity=1,source="TDDUP_OutbreakDialogue",minRelationshipStage=stage,maxRelationshipStage=stage,oncePerPair=true,cooldownMinutes=999999,outbreakChronology=true,familyCareAllowed=false,lines=lines})
        end
        if pd.canPlay(id,pair) then results[#results+1]={id=id,category="outbreak_chronology",severity=1,reason="outbreak_phase",cooldown=999999} end
    end
    add("region_"..s.phase,PHASE[s.phase])
    if not s.full and s.wf then
        for _,w in ipairs(WF_WINDOWS) do
            if (not WF_BTF_LivingWorldEmitter or w[1]=="opening") and s.hour>=w[2] and s.hour<w[3] and wfAllowed(w[4],s.phase) then
                add("wf_"..w[1],WINDOW[w[1]])
            end
        end
        if s.hour>=180 then add("wf_silence",WINDOW.silence) end
        -- R14 theft attempts are available only during its configured phases
        -- and before hour 180. Mention a risk, not an actual theft.
        local theft=WF_BTF_VehicleTheft
        if s.hour and s.hour>=0 and s.hour<180 and theft and theft.enabled and theft.chances and theft.chances[s.phase] then
            add("vehicle_risk",{"We should be careful about leaving a car unattended with things like this.","Agreed. Let's keep track of where we park and have another way home."})
        end
    end
    return results
end
function T.idleOptions(options)
    if not T.restrictLegacy() then return options end
    return {{subcategory="quiet_idle_no_zombies",severity=1},{subcategory="relationship_reassurance",severity=1},{subcategory="apology_regret",severity=2}}
end
function T.radioText(text)
    return T.restrictLegacy() and "This channel is open. Can anyone hear me?" or text
end
function T.lockboxText(role)
    if not T.restrictLegacy() then return nil end
    if role=="opening" then return "I put our wedding keepsakes together in this lockbox. I like having them all in one place." end
    if role=="reply" then return "I love that you kept those. Let's look through them together when we have a little time." end
end
function T.memoryLines()
    if T.restrictLegacy() then return {"I love looking back at the memories we made together.","Me too. We have plenty of memories still to make."} end
end
function TDDUP_OutbreakDialogue_Status()
    T.cacheKey=nil
    local s=T.status()
    print("[TDDUP OutbreakDialogue] enabled="..tostring(s.enabled).." region="..tostring(s.region).." phase="..tostring(s.phase).." day="..tostring(s.day).." finalBTFDay="..tostring(s.finalDay).." WFHour="..tostring(s.hour).." window="..tostring(s.window).." full="..tostring(s.full).." error="..tostring(s.error))
    return s
end
return T
