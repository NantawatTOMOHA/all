-- P16.17-19: observation, bounded per-save memory, and chatter consolidation.
-- Optional SP-only integrations. No actor, economy, movement or combat authority.
local E=WolfBond and WolfBond.DialogueExtension
if not E or not E.livingWorldInstalled or E.continuityInstalled then return end
E.continuityInstalled=true
local L={version="0.16.19",pending={},counts={},installed={},lastVisit={},lastCheck={},lastReceipt={}}
TDDUPCompat.LivingWorldContinuity=L
local function log(msg) print("[CompatSuite P16.19 LivingWorld] "..msg) end
local function safe(fn,...) local ok,a,b,c,d=pcall(fn,...); if ok then return a,b,c,d end end
local function now() return getGameTime():getWorldAgeHours() end
local function sp() return not ((isClient and isClient()) or (isServer and isServer())) end
local function status() return E.status() end
local function enabled() local s=status(); return sp() and s.enabled and s.phase~="Pending" end
local function key(pair) return tostring(pair.pairId or (tostring(pair.spouseAKey)..":"..tostring(pair.spouseBKey))) end
local function distance(a,b) if not a or not b or a:getZ()~=b:getZ() then return math.huge end; return (a:getX()-b:getX())^2+(a:getY()-b:getY())^2 end
local function pairNear(player,allowVehicle)
    if not player then return end
    local bi,pd=WolfBond.BondIdentity,WolfBond.PairedDialogue
    local pair=bi and bi.getActivePairRecord(); if not pair or not pd then return end
    local a,b=pd.resolveSpeaker(pair,"spouseA"),pd.resolveSpeaker(pair,"spouseB")
    local partner,role,other
    if player==a then partner,role,other=b,"spouseB","spouseA" elseif player==b then partner,role,other=a,"spouseA","spouseB" end
    if not partner or distance(player,partner)>36 or player:isDead() or partner:isDead() or player:isAsleep() or partner:isAsleep() then return end
    local v1,v2=player:getVehicle(),partner:getVehicle()
    if v1 or v2 then if not allowVehicle or not v1 or v1~=v2 then return end end
    local sa,sb=player:getCurrentSquare(),partner:getCurrentSquare()
    if not sa or not sb or sa:getBuilding()~=sb:getBuilding() then return end
    return pair,partner,role,other
end
local function root()
    local d=ModData.getOrCreate("TDDUP_LivingWorld_P16_19")
    if type(d.pairs)~="table" then d.pairs={} end
    if type(d.thefts)~="table" then d.thefts={} end
    d.schema=1; return d
end
local function cap(t,n,keep)
    local count,oldest,at=0,nil,math.huge
    for k,v in pairs(t) do count=count+1; if k~=keep and (tonumber(v.at) or 0)<at then oldest,at=k,tonumber(v.at) or 0 end end
    if count>n and oldest then t[oldest]=nil end
end
local function memory(pair)
    local d=root(); local k=key(pair); local m=d.pairs[k]
    if type(m)~="table" then m={places={},social={},events={},at=now()}; d.pairs[k]=m end
    m.at=now(); cap(d.pairs,8,k); return m
end
local function remember(pair,kind,id,extra)
    local m=memory(pair); local t=m[kind]; local old=t[id]; local count=old and old.count or 0
    local rec=extra or {}; rec.count=count+1; rec.at=now(); rec.first=old and old.first or rec.at
    t[id]=rec; cap(t,kind=="places" and 96 or kind=="social" and 128 or 48,id); return count
end
-- Only stable, source-verified NPC identities. No claimed fate or relationship knowledge.
function L.socialRemember(pair,id)
    if not enabled() or status().full then return 0 end
    return remember(pair,"social",tostring(id),{})
end
function L.recordCivilian(pair,topic)
    if enabled() and not status().full then remember(pair,"events",topic,{topic=topic}) end
end
local deck={
 helicopter={{"That sounds like a helicopter.","I wonder where it's headed."},{"A helicopter overhead?","Let's keep listening for news."}},
 jet={{"Was that a jet?","It certainly sounded like one."},{"Those engines are loud even from here.","I wonder what's happening farther away."}},
 siren={{"Do you hear those sirens?","Someone must need help. Let's stay out of the way."},{"Those sound like emergency sirens.","I hope the responders are all right."}},
 infrastructure={{"Did you hear that noise in the distance?","Yes. We should check whether the utilities are still working."}},
 crowd={{"That sounds like a lot of people in the distance.","Let's give the area some space."}},
 riot={{"That sounds like trouble farther away.","We don't need to get closer to find out."}},
 fighting={{"That sounded like gunfire or something breaking.","Let's stay clear of it."}},
 fading={{"That noise sounds so distant now.","I wonder how much help is still out there."}},
 explosion={{"That was a loud sound. Did you hear it too?","Yes. Let's not head toward it."}},
 news={{"Did you catch that news broadcast?","Yes. Let's keep listening for updates."},{"I wish we knew how much of that applies here.","We'll take the reports one at a time."}},
 checkpoint={{"They're stopping people here.","Let's see what they ask us to do."}},
 cleared={{"I'm glad that check is over.","Let's get on with our day."}},
 checkpoint_danger={{"That checkpoint encounter was worrying.","Let's get somewhere quiet when we can."}},
 robbery={{"Are you all right after that robbery?","I'm here. We'll deal with what we lost later."}},
 crime={{"That encounter was unsettling.","Let's give ourselves a little space."}},
 theft={{"The car isn't where we left it.","We should make another plan for getting around."}},
 phase={{"Things seem to be changing around here.","Let's keep an eye on what we actually know."}},
}
local function capture(topic,player,details)
    if not enabled() or not deck[topic] then return false end
    local pair=pairNear(player,true); if not pair then return false end
    local t=now(); local k=key(pair); local tag=k..":"..topic
    local last=L.lastReceipt[tag]; if last and t>=last and t-last<0.15 then return false end
    L.lastReceipt[tag]=t
    local s=status(); if not s.full then remember(pair,"events",topic,{topic=topic,phase=s.phase}) end
    -- One pending event per topic and pair; never replay events from a save.
    local q=L.pending[k] or {}; L.pending[k]=q
    q[topic]={at=t,topic=topic,priority=(topic=="robbery" or topic=="theft" or topic=="checkpoint_danger") and 3 or 2,details=details}
    L.counts[topic]=(L.counts[topic] or 0)+1
    log("observed="..topic.." phase="..tostring(s.phase)); return true
end
local function soundTopic(sound)
    local n=tostring(sound or ""):lower()
    if n:find("chopper",1,true) or n:find("heli",1,true) then return "helicopter" end
    if n:find("jet",1,true) or n:find("a10",1,true) then return "jet" end
    if n:find("siren",1,true) then return "siren" end
    if n:find("metapistol",1,true) or n:find("metashotgun",1,true) or n:find("metarifle",1,true) or n:find("metaassaultrifle",1,true) or n:find("gunshot",1,true) then return "fighting" end
    if n:find("fadingresponse",1,true) then return "fading" end
    if n:find("riot",1,true) then return "riot" end
    if n:find("looting",1,true) or n:find("crowd",1,true) or n:find("metascream",1,true) then return "crowd" end
    if n:find("warzone",1,true) or n:find("shots",1,true) or n:find("firefight",1,true) then return "fighting" end
    if n:find("strike",1,true) or n:find("explos",1,true) or n:find("bomb",1,true) then return "explosion" end
    if n:find("collapse_",1,true) then return "infrastructure" end
end
-- Called only on a successful non-debug WF playback start, not on timer eligibility.
function TDDUP_LivingWorld_WFEvent(kind,sound,x,y,z,debug)
    if debug or not sp() then return end
    if kind=="theft" then
        if not enabled() or type(sound)~="string" or type(x)~="number" or type(y)~="number" then return end
        local d=root(); d.thefts[sound]={x=x,y=y,z=z or 0,at=now()}; cap(d.thefts,16,sound); return
    end
    local topic=kind=="jet" and "jet" or kind=="helicopter" and "helicopter" or soundTopic(sound)
    if topic then safe(capture,topic,getPlayer(),nil) end
end
local function checkTheft(player)
    local d=root(); local t=now(); local cell=getCell()
    for token,r in pairs(d.thefts) do
        if t<r.at or t-r.at>72 then d.thefts[token]=nil
        elseif player:getZ()==r.z and (player:getX()-r.x)^2+(player:getY()-r.y)^2<=36 and cell:getGridSquare(math.floor(r.x),math.floor(r.y),r.z) then
            local nearby=false; local vehicles=cell:getVehicles()
            for i=0,vehicles:size()-1 do local v=vehicles:get(i); if v:getModData().WF_R14_OwnedToken==token and (v:getX()-r.x)^2+(v:getY()-r.y)^2<=100 then nearby=true; break end end
            if nearby then d.thefts[token]=nil elseif capture("theft",player) then d.thefts[token]=nil end
        end
    end
end
local function placeVisit(player,pair,partner)
    local LC=WolfBond.LocationChatter; if not LC or not LC.classify then return end
    local kind,_,site=LC.classify(player:getCurrentSquare())
    local k2,_,s2=LC.classify(partner:getCurrentSquare())
    local k=key(pair); local m=memory(pair)
    if not kind or kind~=k2 or site~=s2 or not site or tostring(site):find("unknown:",1,true)==1 then m.lastSite=nil; L.lastVisit[k]=nil; return end
    if m.lastSite==site then return end
    m.lastSite=site; L.lastVisit[k]=nil
    local old=m.places[site]; local time=now()
    local st=status(); if st.phase=="Normal" or st.phase=="Alarm" or st.phase=="Quarantine" then
        if not old or time-old.at>=1 then remember(pair,"places",site,{kind=kind,site=site}) end
    elseif st.full and old and old.kind==kind and time-old.at>=24 and not old.recalled then
        L.lastVisit[k]={site=site,kind=kind,at=time}
    end
end
local function ready(pair,player,partner)
    local pd=WolfBond.PairedDialogue; local gate=WolfBond.IntroScene
    if gate and gate.canBeginFamilyCommentary and not gate.canBeginFamilyCommentary() then return false end
    if pd.isDialogueBusy() or pd.isPassiveOrderSpeechSuspended() or not pd.isSceneProximityOk(pair) then return false end
    if BTF and ((BTF.TalkWindow and BTF.TalkWindow.panel) or (BTF.ShopWindow and BTF.ShopWindow.panel)) then return false end
    local care=WolfBond.PartnerCare and WolfBond.PartnerCare.state; if care and care.active then return false end
    local hh=TDDUPHousehold and TDDUPHousehold.state; if hh and hh.active then return false end
    local list=getCell():getZombieList(); for i=0,list:size()-1 do local z=list:get(i); if (distance(player,z)<=64 or distance(partner,z)<=64) and E.isThreatActor(z) then return false end end
    return true
end
local function scene(pair,cf,topic,role,other,texts,priority,category,cooldown,variant)
    local id="tddup_lw19_"..topic.."_"..role.."_"..tostring(variant or 1)
    local pd=WolfBond.PairedDialogue
    if not pd.getScene(id) then cf.registerScene(id,{category=category,subcategory=id,source="TDDUP_LivingWorldContinuity",extensionContext=true,severity=priority,minRelationshipStage="stranger",oncePerPair=false,cooldownMinutes=cooldown,familyCareAllowed=false,startDelayTicks=20,lineSpacingTicks=180,pauseAfter=60,lines={{speaker=role,text=texts[1]},{speaker=other,text=texts[2]}}}) end
    if pd.canPlay(id,pair) then return {id=id,category=category,severity=priority,reason="observed_living_world",cooldown=cooldown} end
end
local oldCandidates=E.candidates
E.candidates=function(pair,cf)
    L.selected=nil
    local results=oldCandidates(pair,cf)
    if not enabled() then return results end
    local p=getPlayer(); local pp,partner,role,other=pairNear(p,false)
    if not pp or key(pp)~=key(pair) then return results end
    local k=key(pair); local t=now()
    safe(placeVisit,p,pp,partner); safe(checkTheft,p)
    local m=memory(pair); m.lastSpoken=m.lastSpoken or {}
    local q=L.pending[k] or {}; local best
    for topic,e in pairs(q) do
        if t<e.at or t-e.at>(e.priority==3 and 3 or 1.5) then q[topic]=nil
        elseif t-(m.lastSpoken[topic] or -99999)>=(e.priority==3 and 1.5 or 2) and (not best or e.priority>best.priority or (e.priority==best.priority and e.at<best.at)) then best=e end
    end
    if not best and not status().full then return results end
    if not safe(ready,pp,p,partner) then return results end
    if best then
        local variants=deck[best.topic]; local idx=((L.counts[best.topic] or 1)-1)%#variants+1
        local stage=status().phase
        local texts=variants[idx]
        if best.topic=="helicopter" and (stage=="Chaos" or stage=="Collapse" or stage=="LocalAftermath") then texts={"An aircraft overhead. I hope someone still knows what is happening.","We can keep listening, but let us not count on help arriving."}; idx=3 end
        if best.topic=="siren" and (stage=="Chaos" or stage=="Collapse" or stage=="LocalAftermath") then texts={"Those sirens sound so distant.","I wonder how much the emergency services can still manage."}; idx=3 end
        local cd=best.priority==3 and 90 or 120
        local v=scene(pair,cf,best.topic,role,other,texts,best.priority,"living_world_event",cd,idx)
        if v then L.selected={id=v.id,pair=k,topic=best.topic,at=t}; return {v} end
    end
    -- Recall only recorded experiences after the combined collapse gate.
    if status().full and t-(m.lastRecall or -99999)>=24 then
        local place=L.lastVisit[k]
        local currentSite
        if WolfBond.LocationChatter and WolfBond.LocationChatter.classify then local _,_,site=WolfBond.LocationChatter.classify(p:getCurrentSquare()); currentSite=site end
        if place and place.site==currentSite and t-place.at<=0.25 and m.places[place.site] and not m.places[place.site].recalled then
            local v=scene(pair,cf,"revisit",role,other,{"We were here together before all of this changed.","I remember. It feels different coming back now."},1,"living_world_memory",1440)
            if v then L.selected={id=v.id,pair=k,site=place.site,at=t}; return {v} end
        end
        for _,topic in ipairs({"purchase","expensive","wage","news","helicopter","jet","siren","robbery","theft"}) do
            local r=m.events[topic]; if r and not r.recalled and t-r.at>=48 then
                local texts={purchase={"I remember when shopping was just an ordinary errand.","Things were so different then."},expensive={"Remember when we worried about how much things cost?","It seems like a different life."},wage={"I remember when getting paid was part of ordinary life.","Ordinary life feels a long way away now."},news={"I remember listening to those news reports together.","We didn't know what would happen next."},helicopter={"I remember the helicopters we heard back then.","We kept wondering what was happening."},jet={"Remember those aircraft engines we heard?","I do. There was so much we didn't know."},siren={"I remember those sirens in the distance.","It was hard to know what was happening."},robbery={"I still remember that robbery.","I'm glad we made it through."},theft={"I remember going back for the car and finding it gone.","That was a difficult day."}}
                local v=scene(pair,cf,"memory_"..topic,role,other,texts[topic],1,"living_world_memory",1440)
                if v then L.selected={id=v.id,pair=k,memoryTopic=topic,at=t}; return {v} end
            end
        end
        for id,r in pairs(m.social) do
            if r.count>=2 and not r.recalled and t-r.at>=48 then
                local v=scene(pair,cf,"memory_social",role,other,{"I remember some of the people we used to greet when we went out.","I wonder how they're doing. I hope they found somewhere safe."},1,"living_world_memory",1440)
                if v then L.selected={id=v.id,pair=k,socialId=id,at=t}; return {v} end
            end
        end
    end
    return results
end
-- Do not allow a previously registered event or nostalgia scene to become random idle filler.
local oldAllowed=E.allowed
E.allowed=function(sc)
    if type(sc)=="table" and sc.source=="TDDUP_LivingWorldContinuity" then
        if not enabled() then return false,"living_world_inactive" end
        local sel=L.selected; if not sel or sc.subcategory~=sel.id or now()-sel.at>0.1 or now()<sel.at then return false,"living_world_no_pending" end
        local active=WolfBond.BondIdentity.getActivePairRecord(); if not active or key(active)~=sel.pair then return false,"living_world_wrong_pair" end
        if sc.category=="living_world_memory" and not status().full then return false,"living_world_memory_early" end
    end
    return oldAllowed(sc)
end
local function install()
    if not sp() then return end
    local cf=WolfBond.ChatterFramework
    if cf and cf.playScene and not L.installed.play then
        local orig=cf.playScene; cf.playScene=function(id,opts,...)
            local ok,why=orig(id,opts,...); local s=L.selected
            if ok==true and s and s.id==id then
                safe(function()
                    local m=root().pairs[s.pair]
                    if s.topic and L.pending[s.pair] then L.pending[s.pair][s.topic]=nil; if m then m.lastSpoken=m.lastSpoken or {}; m.lastSpoken[s.topic]=now() end end
                    if s.site and m and m.places[s.site] then m.places[s.site].recalled=true end
                    if s.memoryTopic and m and m.events[s.memoryTopic] then m.events[s.memoryTopic].recalled=true end
                    if s.socialId and m and m.social[s.socialId] then m.social[s.socialId].recalled=true end
                    if m and (s.site or s.memoryTopic or s.socialId) then m.lastRecall=now() end
                    L.counts.spoken=(L.counts.spoken or 0)+1; log("queued="..id)
                end); L.selected=nil
            end
            return ok,why
        end; L.installed.play=true
    end
    -- Sample shared locations through the core's existing minute callback, not a new loop.
    local LC=WolfBond.LocationChatter
    if LC and LC.onPlayerMove and not L.installed.locations then
        local orig=LC.onPlayerMove; LC.onPlayerMove=function(player,source,...)
            local a,b=orig(player,source,...)
            if source=="minute" then safe(function()
                if not enabled() then return end
                local t=now(); if L.sampleAt and t>=L.sampleAt and t-L.sampleAt<0.083 then return end
                L.sampleAt=t; local pair,partner=pairNear(player,false); if pair then placeVisit(player,pair,partner); checkTheft(player) end
            end) end
            return a,b
        end; L.installed.locations=true
    end
    if BTF then
        local amb=BTF.Town and BTF.Town.Ambience
        if amb and amb.play and not L.installed.ambience then
            local orig=amb.play; amb.play=function(name,x,y,...)
                local em,id=orig(name,x,y,...)
                if em and id and id~=0 and not L.nativeDebug and not (WF_BTF_EventDebug and WF_BTF_EventDebug.capture) then safe(function()
                    local topic=soundTopic(name); local p=getPlayer()
                    if topic and p and type(x)=="number" and type(y)=="number" and (p:getX()-x)^2+(p:getY()-y)^2<=22500 then capture(topic,p) end
                end) end
                return em,id
            end; L.installed.ambience=true
            if amb.test then local test=amb.test; amb.test=function(...)
                L.nativeDebug=true; local ok,a,b=pcall(test,...); L.nativeDebug=false
                if not ok then error(a) end; return a,b
            end end
        end
        local net=BTF.Npc and BTF.Npc.Net
        if net and net.note and not L.installed.notes then
            local orig=net.note; net.note=function(p,text,...)
                local r=orig(p,text,...)
                safe(function()
                    local topics={IGUI_BTF_Cp_stop="checkpoint",IGUI_BTF_Cp_clear="cleared",IGUI_BTF_Cp_clear_q="cleared",IGUI_BTF_Cp_fire="checkpoint_danger",IGUI_BTF_Cp_evaded="checkpoint_danger",IGUI_BTF_Cp_banned="checkpoint_danger",IGUI_BTF_Cp_infected="checkpoint_danger",IGUI_BTF_Raid_robbed="robbery",IGUI_BTF_Raid_carSeen="crime",IGUI_BTF_Raid_watched="crime",IGUI_BTF_Raid_carComing="crime",IGUI_BTF_Raid_coming="crime"}
                    for k,topic in pairs(topics) do if text==getText(k) then capture(topic,p); break end end
                end); return r
            end; L.installed.notes=true
        end
        if BTF.Events and BTF.Events.Add and not L.installed.phase then
            BTF.Events.Add("phaseChanged",function(region,new,old,day,catchUp)
                safe(function() if not catchUp and new>old then E.cacheKey=nil; if status().region==region then capture("phase",getPlayer()) end end end)
            end,"TDDUP_LW19_phase"); L.installed.phase=true
        end
    end
    log("READY notes="..tostring(L.installed.notes).." phase="..tostring(L.installed.phase).." radio="..tostring(L.installed.radio).." memory=true")
end
-- Device delivery, not the server's broadcast scheduling. Require both actors near the device.
if Events and Events.OnDeviceText then
    Events.OnDeviceText.Add(function(guid,codes,x,y,z,message,device)
        safe(function()
            if not enabled() or not device or not message or message=="" then return end
            local dd=device:getDeviceData(); if not dd or not dd:getIsTurnedOn() or dd:getDeviceVolume()<=0 then return end
            local freq=dd:getChannel(); local st=getGameTime():getModData().BTF_Radio or {}
            if freq~=98400 and freq~=st.radioFreq and freq~=st.tvFreq then return end
            local p=getPlayer(); local pair,partner=pairNear(p,true); if not pair then return end
            if type(x)~="number" or type(y)~="number" then return end
            if p:getZ()~=z or partner:getZ()~=z or (p:getX()-x)^2+(p:getY()-y)^2>36 or (partner:getX()-x)^2+(partner:getY()-y)^2>36 then return end
            capture("news",p)
        end)
    end); L.installed.radio=true
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() L.pending={}; L.selected=nil; L.lastReceipt={}; L.lastVisit={}; L.sampleAt=nil; safe(install) end) end
function TDDUP_LivingWorld_Status()
    log("phase="..tostring(status().phase).." hooks notes="..tostring(L.installed.notes).." radio="..tostring(L.installed.radio).." phase="..tostring(L.installed.phase).." ambience="..tostring(L.installed.ambience).." locations="..tostring(L.installed.locations).." WFEmitter="..tostring(WF_BTF_LivingWorldEmitter))
    for k,v in pairs(L.counts) do log(k.."="..v) end
    local p=getPlayer(); local pair=pairNear(p,true); if pair then local m=memory(pair); for _,kind in ipairs({"places","social","events"}) do local n=0; for _ in pairs(m[kind]) do n=n+1 end; log("memory "..kind.."="..n) end end
    return L
end
return L
