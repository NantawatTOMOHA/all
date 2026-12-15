-- P16.16: optional single-player BTF social participation and era-safe persona.
-- Observes actual BTF emissions/returned outcomes; no NPC AI, economy or relationship changes.
local E=WolfBond and WolfBond.DialogueExtension
if not E or E.socialInstalled then return end
E.socialInstalled=true
local S={seen={},pending=nil,counts={greetings=0,replies=0,recognitions=0,outcomes=0,spoken=0},version="p16.16"}
TDDUPCompat.LivingWorldSocial=S
local function report(msg) local p=TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print; p("[CompatSuite P16.16 Social] "..msg) end
local function safe(fn,default) local ok,v=pcall(fn); if ok then return v end; return default end
local function now() return getGameTime():getWorldAgeHours() end
local function phase() local v=E.status(); if v.btf and not v.full and v.phase~="Pending" then return v.phase end end
local function dist(a,b) if not a or not b or a:getZ()~=b:getZ() then return math.huge end; local dx,dy=a:getX()-b:getX(),a:getY()-b:getY(); return dx*dx+dy*dy end
local function pairInfo(player)
    local bi,pd=WolfBond.BondIdentity,WolfBond.PairedDialogue
    if not player or not bi or not pd then return end
    local pair=bi.getActivePairRecord(); if not pair then return end
    local a,b=pd.resolveSpeaker(pair,"spouseA"),pd.resolveSpeaker(pair,"spouseB")
    local partner,role,other
    if player==a then partner,role,other=b,"spouseB","spouseA" elseif player==b then partner,role,other=a,"spouseA","spouseB" end
    if not partner or dist(player,partner)>36 or player:isDead() or partner:isDead() or player:isAsleep() or partner:isAsleep() then return end
    if player:getVehicle() or partner:getVehicle() then return end
    local sa,sb=player:getCurrentSquare(),partner:getCurrentSquare()
    if not sa or not sb or sa:getBuilding()~=sb:getBuilding() then return end
    return pair,partner,role,other
end
local function witness(player,z)
    local pair,partner,role,other=pairInfo(player)
    if not pair or not z or dist(player,z)>36 or dist(partner,z)>36 then return end
    local f=BTF.Combat and BTF.Combat.Fight
    if not f or not f.los or not f.los(z,player) or not f.los(z,partner) then return end
    return pair,partner,role,other
end
local function pairKey(pair) return tostring(pair.pairId or (tostring(pair.spouseAKey)..":"..tostring(pair.spouseBKey))) end
local function stableIdentity(npc,id)
    local registry=npc.Registry
    local rec=registry and registry.get(id)
    if not rec then return false end
    if not (registry.transient and registry.transient[id]) then return true end
    local res=BTF.Town and BTF.Town.Residents
    if not rec.resident or not rec.town or not rec.idx or not res or not res.raw then return false end
    local raw=res.raw(rec.town,rec.idx)
    return raw~=nil and tostring(id)==("r"..rec.town.."_"..rec.idx) and raw.i==rec.idx and raw.s==rec.seed
end
local function remember(pair,id)
    local lw=TDDUPCompat.LivingWorldContinuity
    if lw then local ok,count=pcall(lw.socialRemember,pair,id); if ok then return count end end
    local k=pairKey(pair)..":"..tostring(id)
    local old=S.seen[k]
    local count=old and old.count or 0
    S.seen[k]={count=count+1,at=now()}
    local n,oldest,oldAt=0,nil,math.huge
    for i,v in pairs(S.seen) do n=n+1; if v.at<oldAt and i~=k then oldest,oldAt=i,v.at end end
    if n>128 and oldest then S.seen[oldest]=nil end
    return count
end
local function nearThreat(actor)
    local list=getCell():getZombieList()
    for i=0,list:size()-1 do local z=list:get(i); if z and dist(actor,z)<=64 and E.isThreatActor(z) then return true end end
    return false
end
local function ready(pair,partner,player)
    local pd=WolfBond.PairedDialogue
    local gate=WolfBond.IntroScene
    if gate and gate.canBeginFamilyCommentary and not gate.canBeginFamilyCommentary() then return false end
    if pd.isDialogueBusy() or pd.isPassiveOrderSpeechSuspended() or not pd.isSceneProximityOk(pair) then return false end
    if BTF.TalkWindow and BTF.TalkWindow.panel then return false end
    if BTF.ShopWindow and BTF.ShopWindow.panel then return false end
    local care=WolfBond.PartnerCare and WolfBond.PartnerCare.state
    if care and care.active then return false end
    local hh=TDDUPHousehold and TDDUPHousehold.state
    if hh and hh.active then return false end
    if nearThreat(player) or nearThreat(partner) then return false end
    return true
end
local lines={greet={"Hello! Have a good day.","Hello there!"}, known={"Good to see you again!","Hello again!"}, alarm={"Hello. Take care out there.","Hope your day goes well."}, quarantine={"Take care of yourself.","Stay safe out there."}, work={"Hello! Hope your shift goes well.","Hi there!"}, positive={"That seemed to go well.","Yeah, I'm glad we had a chance to talk."}, negative={"That didn't seem to go very well.","Let's give them some space."}, introduction={"It's nice meeting people while we're out.","Yeah, a friendly face is always welcome."}, trade={"Let's see what they have before deciding.","Agreed. We can take our time."}, hostile={"That person didn't seem very friendly.","Let's keep our distance."}}
local function scene(pair,role,other,topic,cf)
    local id="tddup_social_"..topic.."_"..role
    local pd=WolfBond.PairedDialogue
    if not pd.getScene(id) then
        local text=lines[topic]; if not text then return end
        local out={}
        if topic=="greet" or topic=="known" or topic=="alarm" or topic=="quarantine" or topic=="work" then
            out[1]={speaker=role,text=text[role=="spouseA" and 2 or 1]}
        else
            out={{speaker=role,text=text[1]},{speaker=other,text=text[2]}}
        end
        cf.registerScene(id,{category="npc_social",subcategory=id,source="TDDUP_LivingWorldSocial",severity=1,minRelationshipStage="stranger",oncePerPair=false,cooldownMinutes=topic=="greet" and 15 or 30,familyCareAllowed=false,startDelayTicks=15,lineSpacingTicks=150,pauseAfter=50,lines=out})
    end
    return id
end
local oldAllowed=E.allowed
E.allowed=function(sc)
    if type(sc)=="table" and sc.source=="TDDUP_LivingWorldSocial" and not phase() then return false,"social_phase_ended" end
    -- Do not call an ordinary shop a safehouse while the town is functioning.
    if E.restrictLegacy() and type(sc)=="table" and sc.subcategory=="indoors_safe_shelter" then return false,"outbreak_legacy_shelter" end
    return oldAllowed(sc)
end
local oldCandidates=E.candidates
E.candidates=function(pair,cf)
    local results=oldCandidates(pair,cf)
    local e=S.pending
    if not e then return results end
    if not phase() or now()<e.at or now()-e.at>0.75 or e.pair~=pairKey(pair) then S.pending=nil; return results end
    local p=getPlayer(); local pp,partner,role,other=pairInfo(p)
    if not pp or not ready(pp,partner,p) then return results end
    local id=scene(pair,role,other,e.topic,cf)
    if id and WolfBond.PairedDialogue.canPlay(id,pair) then results[#results+1]={id=id,category="npc_social",severity=1,reason="confirmed_npc_outcome",cooldown=30} end
    return results
end
local function installPersona()
    local P=WolfBond.BaylonScarlettPersonaDialogue
    if not P or not P.transformScene or S.personaInstalled then return end
    local original=P.transformScene
    P.transformScene=function(sc,pair,...)
        if E.restrictLegacy() and type(sc)=="table" then
            if sc.extensionContext or sc.outbreakOpening or sc.outbreakChronology then return sc end
            if tostring(sc.source or ""):find("TDDUP_LocationChatter",1,true)==1 then return sc end
            local result=original(sc,pair,...)
            -- Retain safe character voice, reject future-history rewrites.
            if type(result)=="table" then
                for _,l in ipairs(result.lines or {}) do if not E.textAllowed(l.text or l.template) then return sc end end
            end
            return result
        end
        return original(sc,pair,...)
    end
    S.personaInstalled=true
end
local function install()
    installPersona()
    if not BTF or (isClient and isClient()) or (isServer and isServer()) then return end
    local npc=BTF.Npc; local social=npc and npc.Social; local brain=npc and npc.Brain
    if social and brain and social.emit and brain.greetPool and not S.greetInstalled then
        -- greetPool is called only in the directed player greeting branch in BTF 0.9.8.
        -- Use a short-lived synchronous token and the record's player-specific greeting timestamp.
        local origPool=brain.greetPool
        brain.greetPool=function(x,y,atWork,...)
            local pool=origPool(x,y,atWork,...)
            S.greeting={x=x,y=y,pool=pool,ms=getTimestampMs()}
            return pool
        end
        local origEmit=social.emit
        social.emit=function(z,id,text,k,...)
            local g=S.greeting; S.greeting=nil
            local event=safe(function()
                if not g or not phase() or not z or not id or not text or text=="" or not E.protectedActor(z) then return end
                local ms=getTimestampMs(); if ms-g.ms<0 or ms-g.ms>100 or math.abs(z:getX()-g.x)>0.1 or math.abs(z:getY()-g.y)>0.1 then return end
                if k and not tostring(k):find("IGUI_BTF_Say_"..g.pool.."_",1,true) then return end
                local rec=npc.Registry and npc.Registry.get(id); local p=getPlayer()
                local stamp=rec and rec.greetedPlayers and p and rec.greetedPlayers[tostring(p:getUsername())]
                if not stamp or ms-stamp<0 or ms-stamp>200 then return end
                local pair,partner,role,other=witness(p,z); if not pair then return end
                local stable=stableIdentity(npc,id)
                local old=stable and remember(pair,id) or 0
                local topic=g.pool=="greet_alarm" and "alarm" or g.pool=="greet_quarantine" and "quarantine" or g.pool=="work" and "work" or g.pool=="greet_chaos" and "quarantine" or old>0 and "known" or "greet"
                return {pair=pair,partner=partner,role=role,other=other,player=p,topic=topic,recognize=old>0 and g.pool=="greet" and phase()=="Normal" and stable}
            end,nil)
            -- Preserve the original line and key. Only a repeat ordinary greeting from a stable NPC receives an appended acknowledgement.
            if event and event.recognize then text=text.." Good to see you both again."; S.counts.recognitions=S.counts.recognitions+1 end
            local result=origEmit(z,id,text,k,...)
            if event then pcall(function()
                S.counts.greetings=S.counts.greetings+1
                if ready(event.pair,event.partner,event.player) then
                    local cf=WolfBond.ChatterFramework
                    local sid=scene(event.pair,event.role,event.other,event.topic,cf)
                    if sid and cf.playScene(sid,{pairRecord=event.pair,clearExisting=false,startDelayTicks=15})==true then S.counts.replies=S.counts.replies+1 end
                end
            end) end
            return result
        end
        S.greetInstalled=true
    end
    local dlg=BTF.Dialogue
    if dlg and dlg.handle and not S.talkInstalled then
        local original=dlg.handle
        dlg.handle=function(player,args,...)
            local observed=safe(function()
                if not phase() or type(args)~="table" or not args.id or args.ping or args.quiet or args.opt=="bye" then return end
                local z=npc.Registry.validate(args.id)
                local pair,partner,role,other=witness(player,z)
                if not pair then return end
                return {pair=pair,role=role,other=other,id=args.id,z=z,opt=args.opt}
            end,nil)
            local result=original(player,args,...)
            if observed and type(result)=="table" and result.id==observed.id and result.line and result.line~="" then pcall(function()
                local o=observed; local topic
                local trust=tonumber(result.tr)
                local previous=S.lastTalk
                local same=previous and previous.id==o.id and previous.pair==pairKey(o.pair)
                if result.thost==true then topic="hostile"
                elseif not result.close then
                    if o.opt==nil then
                        if stableIdentity(npc,o.id) then remember(o.pair,o.id) end
                        topic="introduction"
                    elseif result.action=="shop" then topic="trade"
                    elseif same and trust and previous.trust and trust>previous.trust then topic="positive"
                    elseif same and trust and previous.trust and trust<previous.trust then topic="negative" end
                end
                if trust then S.lastTalk={id=o.id,pair=pairKey(o.pair),trust=trust} end
                if topic then S.pending={topic=topic,pair=pairKey(o.pair),at=now()}; S.counts.outcomes=S.counts.outcomes+1; report("outcome="..topic.." npc="..tostring(o.id)) end
            end) end
            return result
        end
        S.talkInstalled=true
    end
    local cf=WolfBond.ChatterFramework
    if cf and not S.playInstalled then
        local orig=cf.playScene
        cf.playScene=function(id,opts,...)
            local ok,why=orig(id,opts,...)
            if ok==true and S.pending and tostring(id):find("tddup_social_"..S.pending.topic.."_",1,true)==1 then S.pending=nil; S.counts.spoken=S.counts.spoken+1 end
            return ok,why
        end
        S.playInstalled=true
    end
    report("READY persona="..tostring(S.personaInstalled).." greetings="..tostring(S.greetInstalled).." talk="..tostring(S.talkInstalled))
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() local ok,err=pcall(install); if not ok then report("install failed: "..tostring(err)) end end) end
function TDDUP_LivingWorldSocial_Status()
    report("persona="..tostring(S.personaInstalled).." greetings="..tostring(S.greetInstalled).." talk="..tostring(S.talkInstalled).." observed="..S.counts.greetings.." replies="..S.counts.replies.." recognized="..S.counts.recognitions.." outcomes="..S.counts.outcomes.." spoken="..S.counts.spoken.." pending="..tostring(S.pending and S.pending.topic))
    return S
end
return S
