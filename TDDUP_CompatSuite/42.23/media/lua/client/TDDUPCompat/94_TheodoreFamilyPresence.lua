-- P16.20 R2: optional family-aware first meeting and ambient care.
require 'TDDUPCompat/92_TheodoreSupervision'
local C=TDDUPCompat
if C.TheodoreFamilyPresence then return end
local A,S,T=C.TheodoreCareAdapter,C.TheodoreSupervision,C.ChildCareTargets
local F={nextPoll=0,nextSpeech=0,lastKey=nil}
C.TheodoreFamilyPresence=F
local function flag(k)
    local f=Theodore and Theodore[k]
    if type(f)~='function' then return false end
    local ok,v=pcall(f);return ok and v==true
end
local function family()
    if not A.enabled() or A.directControl() then return end
    local p=C.getControl();local z,d=A.resolve(p)
    if not z then return end
    local b=C.getPartner(p)
    if not b or not C.isLiveSpouse(b) or C.call(b,'isDead') or C.call(b,'getVehicle') then return end
    return p,b,z,d
end
local function presentUnsafe()
    local p,b,z,d=family()
    if not p then return end
    local sa,sb=C.call(z,'getCurrentSquare'),C.call(b,'getCurrentSquare')
    if not sa or not sb or z:getZ()~=b:getZ() or C.call(sa,'getBuilding')~=C.call(sb,'getBuilding') then return end
    local dx,dy=z:getX()-b:getX(),z:getY()-b:getY()
    if dx*dx+dy*dy>100 then return end
    return p,b,z,d
end
local function present()
    local ok,p,b,z,d=pcall(presentUnsafe)
    if ok then return p,b,z,d end
end
local function copy(t) local r={} for k,v in pairs(t) do r[k]=v end return r end
local function install()
    if not A.enabled() or not Theodore then return end
    if type(Theodore.say)=='function' and not F.say then
        local original=Theodore.say
        F.say=function(line,...)
            local p,b,z,d=present()
            if d and d.chat and d.chat.firstMeeting=='playing' then
                if line=="Mom isn't back yet..." or line=="Dad isn't back yet..." then
                    line="I'm glad you're both here..."
                    C.trace('P16.20 R2 Theodore intro speech adapted')
                elseif line=="Should we stock up on food? We might not have much left. And Mom still isn't back yet." or line=="Should we stock up on food? We might not have much left. And Dad still isn't back yet." then
                    line="Should we stock up on food? We can all help."
                    C.trace('P16.20 R2 Theodore older intro speech adapted')
                end
            end
            return original(line,...)
        end
        Theodore.say=F.say
    end
    if type(Theodore.openTalkDialog)=='function' and not F.dialog then
        local original=Theodore.openTalkDialog
        F.dialog=function(convo,...)
            local p,b,z,d=present()
            if d and d.chat and d.chat.firstMeeting=='done' and type(convo)=='table' and convo.endLabel=='(hug him)' and type(convo.choices)=='table' then
                local q=convo.question
                local young=q=="{parent}... {otherParent} isn't back yet. What do we do?"
                local older=q=="So... what do we do now?"
                if young or older then
                    local r=copy(convo);r.choices={}
                    r.question=young and "{parent}... we're all here, right? What are we going to do?" or "So... what's our plan? We can work together."
                    for i,v in ipairs(convo.choices) do
                        local a=copy(v)
                        if a.remember=='otherParentWillFindUs' then
                            a.text="We're here together. We'll look after each other."
                            a.reply=young and "...okay. I'll stay close." or "Yeah. We look after each other."
                            a.remember=nil
                        elseif older and i==1 then a.text="Let's stock up on food and find somewhere safe together." end
                        r.choices[i]=a
                    end
                    local ok=original(r,...)
                    if ok then C.trace('P16.20 R2 Theodore family intro choices adapted') end
                    return ok
                end
            end
            return original(convo,...)
        end
        Theodore.openTalkDialog=F.dialog
    end
    if F.say and F.dialog and not F.reported then F.reported=true;C.trace('P16.20 R2 Theodore family presence hooks installed') end
end
local function dialogueBusy()
    local pd=WolfBond and WolfBond.PairedDialogue
    if pd and type(pd.isDialogueBusy)=='function' and pd.isDialogueBusy() then return true end
    local why
    if type(Theodore.badMoment)=='function' then local ok,v=pcall(Theodore.badMoment);if ok then why=v end end
    return flag('talkDialogOpen') or flag('chatBusy') or flag('speechBusy') or flag('inDanger')
        or why=='in danger' or why=='zombies near' or why=='on fire' or why=='just had a scare'
end
local function say(b,key,line)
    if getTimestampMs()<T.nextSpeech then return false end
    if not WolfCompanion or type(WolfCompanion.sayDialogue)~='function' then return false end
    local ok,v=pcall(WolfCompanion.sayDialogue,b,'theodore_family_'..key,line,{cooldownKey='theodore_family',cooldownTicks=300})
    if ok and v==true then T.nextSpeech=getTimestampMs()+30000;C.trace('P16.20 R2 Theodore spouse dialogue accepted: '..key);return true end
    return false
end
function F.update()
    if not A.enabled() then return end
    local t=getTimestampMs();if t<F.nextPoll then return end;F.nextPoll=t+2000
    if F.reply and t>F.reply.expires then F.reply=nil end
    install()
    if not C.Config.TheodoreAmbientCare or S.active then F.reply=nil;return end
    local p,b,z,d=family();if not p then return end
    if not F.recognized then F.recognized=true;C.trace('P16.20 R2 Theodore and bonded spouse resolved') end
    if not A.near(b,z,4) or not A.near(p,b,6) or dialogueBusy() then return end
    if not d.chat or not d.chat.firstMeeting or d.chat.firstMeeting=='playing' then return end
    local s=A.read(p);if not s or s.danger then return end
    if C.active or (C.CareCycle and C.CareCycle.active) or (C.FamilyLeisure and C.FamilyLeisure.active) then return end
    if C.call(b,'isAsleep') or C.call(b,'isPlayerMoving') or C.call(b,'isAiming') or C.call(b,'isPerformingAnAction') then return end
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state
    if state and state.householdTaskActive then return end
    local md=C.call(b,'getModData');local cmd=md and md.wolfCompanionCommand
    if cmd and cmd~='' and cmd~='follow' and cmd~='stay' and cmd~='guardposition' then return end
    -- Read-only observation: sitting/reading children can be spoken to; no movement ownership.
    local pmd=C.call(p,'getModData');if not pmd then return end
    if F.reply then
        local r=F.reply
        if t>r.expires or r.p~=p or r.b~=b or r.z~=z then F.reply=nil
        elseif t>=r.at then
            if type(Theodore.say)=='function' then
                local ok=pcall(Theodore.say,"Okay... I'll stay close.")
                if ok then C.trace('P16.20 R2 Theodore welcome reply requested') end
            end
            F.reply=nil
        end
        return
    end
    if t<F.nextSpeech then return end
    if pmd.TDDUPCompatTheodoreWelcomed~=true then
        if say(b,'welcome',"Theodore, we're here with you. We'll get through this together.") then
            pmd.TDDUPCompatTheodoreWelcomed=true;F.nextSpeech=t+30000;F.reply={p=p,b=b,z=z,at=t+4000,expires=t+20000};return
        end
        F.nextSpeech=t+10000;return
    end
    s.kind='external'
    local key,line=T.priority(s)
    if key=='well' then
        F.lastKey=nil
        if t>=(F.ambientAt or 0) then
            local phrase,idx=T.ambientLine(s)
            if T.speak(b,s,'ambient',phrase,idx) then F.ambientAt=t+90000+(ZombRand and ZombRand(60000) or 0) else F.ambientAt=t+10000 end
        end
        return
    end
    if key~=F.lastKey or t>=(F.repeatAt or 0) then
        if say(b,key,line) then F.lastKey=key;F.repeatAt=t+120000 end
        F.nextSpeech=t+30000
    end
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function()
    F.nextPoll=0;F.nextSpeech=0;F.ambientAt=getTimestampMs()+60000;F.lastKey=nil;F.repeatAt=0;F.failed=false;F.reply=nil;F.recognized=false
    local ok,e=pcall(install);if not ok then C.warn('P16.20 R2 intro install: '..tostring(e)) end
end) end
if Events and Events.OnTick then Events.OnTick.Add(function()
    if F.failed then return end
    local ok,e=pcall(F.update);if not ok then F.failed=true;C.warn('P16.20 R2 family presence paused: '..tostring(e)) end
end) end

-- Native child ambient dialogue never calls Theodore's speech or needs APIs.
local nextNativePoll,nextNativeSpeech=0,0
local function nativeAmbient()
    if not T.enabled() or not C.Config.TheodoreAmbientCare or S.active then return end
    local t=getTimestampMs();if t<nextNativePoll then return end;nextNativePoll=t+2000
    if F.reply and t>F.reply.expires then F.reply=nil end
    if t<nextNativeSpeech or t<T.nextSpeech or T.dialogueBusy() or F.reply then return end
    local p=C.getControl();local b=p and C.getPartner(p)
    if not b or not C.isLiveSpouse(b) or C.call(b,'isDead') or C.call(b,'getVehicle') then return end
    local s=T.read(p,'native')
    if not s or s.danger or s.busy or not A.near(b,s.body,4) or not A.near(p,b,6) then return end
    if A.enabled() and dialogueBusy() then return end
    if C.active or (C.CareCycle and C.CareCycle.active) or (C.FamilyLeisure and C.FamilyLeisure.active) then return end
    if C.call(b,'isAsleep') or C.call(b,'isPlayerMoving') or C.call(b,'isAiming') or C.call(b,'isPerformingAnAction') then return end
    local core=TDDUPCompanionCore and TDDUPCompanionCore.state
    if core and core.householdTaskActive then return end
    local m=C.call(b,'getModData');local cmd=m and m.wolfCompanionCommand
    if cmd and cmd~='' and cmd~='follow' and cmd~='stay' and cmd~='guardposition' then return end
    local key,line=T.priority(s);local idx
    if key=='well' then key='ambient';line,idx=T.ambientLine(s) end
    if T.speak(b,s,key,line,idx) then nextNativeSpeech=t+90000+(ZombRand and ZombRand(60000) or 0) else nextNativeSpeech=t+10000 end
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() nextNativePoll=0;nextNativeSpeech=getTimestampMs()+60000 end) end
if Events and Events.OnTick then Events.OnTick.Add(function()
    local ok,e=pcall(nativeAmbient)
    if not ok then nextNativePoll=getTimestampMs()+60000;C.warn('P16.20 R4 native child ambient: '..tostring(e)) end
end) end
