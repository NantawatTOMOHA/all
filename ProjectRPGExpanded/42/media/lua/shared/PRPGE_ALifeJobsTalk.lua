-- Survivor PDA: the SURVIVOR.NET choices in Project A-Life's own talk menu (only while that mod is active).
-- Registered on both sides (A-Life's server only answers a choice it knows); whether a choice shows for the NPC you
-- talk to is decided on your game from your contracts (PRPGE_ALifeJobsClient); the server checks everything again
-- (PRPGE_ALifeJobsServer handlers in A-Life's Talk.choiceHandlers).
local K={}
local function jobs() local c=PRPGE_ALifeJobsClient;return c and c.state and c.state.jobs or {} end
local function find(uid,f) for _,j in ipairs(jobs()) do if f(j) then return j end end end
local function giverIs(j,uid) return j.giver and j.giver.uid==uid end
local function targetIs(j,uid) return j.target and j.target.uid==uid end
local function openN() local n=0;for _,j in ipairs(jobs()) do if j.st=='invited' or j.st=='offered' or j.st=='active' or j.st=='ready' then n=n+1 end end;return n end
local function near(x,y,r)
 local p=getSpecificPlayer and getSpecificPlayer(0);if not (p and x and y) then return false end
 local ok,px,py=pcall(function() return p:getX(),p:getY() end);return ok and (px-x)*(px-x)+(py-y)*(py-y)<=r*r
end
-- the rules (view = A-Life's talk window: uid, stance, record...)
K.SHOW={
 PRPGEJ_MEET=function(v) return find(v.uid,function(j) return giverIs(j,v.uid) and j.st=='invited' end)~=nil end,
 PRPGEJ_ACCEPT=function(v) return find(v.uid,function(j) return giverIs(j,v.uid) and j.st=='offered' end)~=nil end,
 PRPGEJ_DECLINE=function(v) return find(v.uid,function(j) return giverIs(j,v.uid) and j.st=='offered' end)~=nil end,
 PRPGEJ_ABOUT=function(v) return find(v.uid,function(j) return giverIs(j,v.uid) and j.st=='active' end)~=nil end,
 PRPGEJ_DONE=function(v) return find(v.uid,function(j) return giverIs(j,v.uid) and j.st=='ready' end)~=nil end,
 PRPGEJ_HANDIN=function(v) return find(v.uid,function(j) return j.st=='active' and ((j.kind=='supply' and giverIs(j,v.uid)) or (j.kind=='resupply' and j.target and near(j.target.x,j.target.y,70))) end)~=nil end,
 PRPGEJ_ESCORT=function(v) return find(v.uid,function(j) return j.st=='active' and j.kind=='escort' and targetIs(j,v.uid) end)~=nil end,
 PRPGEJ_COURIER=function(v) return find(v.uid,function(j) return j.st=='active' and j.kind=='courier' and targetIs(j,v.uid) end)~=nil end,
 PRPGEJ_FOLLOW=function(v) return false end,   -- 1.10.16: kill jobs, nobody follows (the giver answers ABOUT)
 PRPGEJ_WORK=function(v)
  if v.stance~='friendly' and v.stance~='neutral' then return false end
  if find(v.uid,function(j) return giverIs(j,v.uid) and (j.st=='invited' or j.st=='offered' or j.st=='active' or j.st=='ready') end) then return false end
  return openN()<2
 end,
}
-- the words you say (your PDA language); 'words' let A-Life's typed talk find them too
K.ROWS={
 {'PRPGEJ_MEET','ALJC_meet','I got your message on SURVIVOR.NET.','i got your message'},
 {'PRPGEJ_ACCEPT','ALJC_accept','Alright, I will do it.','i will do the job'},
 {'PRPGEJ_DECLINE','ALJC_decline','Not this time, sorry.','not this time'},
 {'PRPGEJ_ABOUT','ALJC_about','About the job...','about the job'},
 {'PRPGEJ_DONE','ALJC_done','It is done.','the job is done'},
 {'PRPGEJ_HANDIN','ALJC_handin','I have the supplies for you.','i have the supplies'},
 {'PRPGEJ_ESCORT','ALJC_escort','Your people sent me. Come with me, I will take you home.','come with me home'},
 {'PRPGEJ_COURIER','ALJC_courier','I bring word for you.','i bring word'},
 {'PRPGEJ_FOLLOW','ALJC_follow','Stay close to me, let us clear the area.','stay close clear the area'},
 {'PRPGEJ_WORK','ALJC_work','Got any work for me?','got any work for me'},
}
local function txt0(key,fb)
 local ok,L=pcall(require,'PRPGE_Localization')
 if ok and type(L)=='table' and L.Get then local s=L.Get(key);if type(s)=='string' and s~='' and s~=key and not s:find('UI_PRPGE_',1,true) then return s end end
 if getText then local s=getText('UI_PRPGE_'..key);if s and s~='UI_PRPGE_'..key then return s end end
 return fb
end
-- what your survivor says, in the form of your survivor's gender ({P:...|...})
local function txt(key,fb) local s=txt0(key,fb);local ok,X=pcall(require,'PRPGE_ALifeSex');if ok and type(X)=='table' then return X.Resolve(s,{_P=X.Player()}) end;return s end
function K.Register()
 if K.done then return true end
 local A=type(ProjectALife)=='table' and ProjectALife or nil;local I=A and A.TalkIntents
 if not (I and type(I.addChoice)=='function' and type(I.addGroup)=='function') then return false end
 local okC,C=pcall(require,'PRPGE_Compat');if not (okC and type(C)=='table' and C.Active and C.Active('ProjectALifeNPCs')) then return false end
 K.group={id='SurvivorNet',label=txt('ALJC_group','SURVIVOR.NET')};pcall(I.addGroup,K.group)
 K.choices={}
 for _,r in ipairs(K.ROWS) do
  local id=r[1];local show=K.SHOW[id];local row=r
  local c={id=id,text=txt(r[2],r[3]),words=r[4],topic='SurvivorNet',group='SurvivorNet'}
  -- A-Life keeps this table: its words follow the PDA language each time its talk menu asks (they were registered at
  -- game boot, before the PDA knew the language)
  c.show=function(v) c.text=txt(row[2],row[3]);local ok,s=pcall(show,v);return ok and s==true end
  K.choices[id]=c;pcall(I.addChoice,c)
 end
 K.done=true;return true
end
function K.Relabel() if not K.choices then return end;for _,r in ipairs(K.ROWS) do local c=K.choices[r[1]];if c then c.text=txt(r[2],r[3]) end end;if K.group then K.group.label=txt('ALJC_group','SURVIVOR.NET') end end
----------------------------------------------------------------------------
-- Right-click next to an A-Life person who is part of one of your contracts: "SURVIVOR.NET: <the job>" opens A-Life's
-- own talk window with them, on the SURVIVOR.NET topic, and says the line that fits (the message you got, the report,
-- the supplies, "come with me", the word you carry). Your game only; the server checks the choice as always.
----------------------------------------------------------------------------
local function openJob(j) return j.st=='invited' or j.st=='offered' or j.st=='active' or j.st=='ready' end
-- the job this person is part of, and what to say to them
function K.JobFor(uid)
 for _,j in ipairs(jobs()) do
  if openJob(j) then
   if giverIs(j,uid) then
    if j.st=='invited' then return j,'PRPGEJ_MEET' end
    if j.st=='offered' then return j,nil end   -- the offer is open: the topic only (accept or decline is yours)
    if j.st=='ready' then return j,'PRPGEJ_DONE' end
    if j.kind=='supply' then return j,'PRPGEJ_HANDIN' end
    return j,'PRPGEJ_ABOUT'
   end
   if targetIs(j,uid) and j.st=='active' then
    if j.kind=='escort' then return j,'PRPGEJ_ESCORT' end
    if j.kind=='courier' then return j,'PRPGEJ_COURIER' end
   end
  end
 end
 for _,j in ipairs(jobs()) do if j.st=='active' and j.kind=='resupply' and j.target and near(j.target.x,j.target.y,70) then return j,'PRPGEJ_HANDIN','camp' end end
 return nil
end
K.pending=nil
local function later()
 local w=K.pending;if not w then Events.OnTick.Remove(later);return end
 local now=getTimestampMs and getTimestampMs() or 0
 if now-w.at>6000 then K.pending=nil;Events.OnTick.Remove(later);return end
 local A=ProjectALife;local M=A and A.TalkMenu;local win=M and M.instance
 if not (win and win.uid==w.uid) or win.waitingAt~=nil then return end   -- A-Life's greeting first
 K.pending=nil;Events.OnTick.Remove(later)
 pcall(function()
  win.topic,win.page='SurvivorNet',1;win:refreshChoices()
  local c=w.choice and A.TalkIntents.choiceById(w.choice)
  if c then c.text=txt((function() for _,r in ipairs(K.ROWS) do if r[1]==w.choice then return r[2] end end end)(),c.text);win:choose({choice=c}) end
 end)
end
function K.Talk(num,uid,shell,choice)
 local A=ProjectALife;local M=A and A.TalkMenu;local S=A and A.Speech;if not (M and M.open) then return false end
 local ok=pcall(function()
  local record=M.recordFor(uid);if record==nil or (M.canTalk and not M.canTalk(shell,record)) then error('unavailable') end
  local p=getSpecificPlayer(num);local key=S and type(S.playerKey)=='function' and S.playerKey(p) or nil
  local _,name,faction,role,known=M.describe(record,key,1)
  M.open(num,uid,shell,name,faction,role,known)
 end)
 if not ok then return false end
 K.Relabel();K.pending={uid=uid,choice=choice,at=getTimestampMs and getTimestampMs() or 0}
 Events.OnTick.Remove(later);Events.OnTick.Add(later)
 return true
end
function K.Fill(num,context)
 if not (K.done and type(context)=='table' and context.addOption) then return end
 local A=ProjectALife;local S=A and A.Speech;if not (S and S.variable) then return end
 local p=getSpecificPlayer(num);if not p or p:isDead() then return end
 local cell=getCell and getCell();if not cell then return end
 local px,py,pz=math.floor(p:getX()),math.floor(p:getY()),math.floor(p:getZ())
 local seen,added={},0
 for x=px-6,px+6 do for y=py-6,py+6 do
  local sq=cell:getGridSquare(x,y,pz);local mo=sq and sq:getMovingObjects()
  if mo then for i=0,mo:size()-1 do local sh=mo:get(i)
   if sh and not seen[sh] and instanceof(sh,'IsoZombie') and not sh:isDead() then seen[sh]=true
    local uid=S.variable(sh,'ALifeUID');uid=uid and tostring(uid) or ''
    if uid~='' and added<4 then
     local j,choice=K.JobFor(uid)
     if j then
      local V=PRPGE_PDAContracts;local title=V and V.Title and V.Title(j) or tostring(j.kind)
      local who=(j.giver and j.giver.uid==uid and j.giver.name) or (j.target and j.target.name) or '?'
      local opt=context:addOption(txt('ALJC_group','SURVIVOR.NET')..': '..title..'  ('..tostring(who)..')',num,function() K.Talk(num,uid,sh,choice) end)
      local tex=getTexture and getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_InfoContract.png');if opt and tex then opt.iconTexture=tex end
      added=added+1
     end
    end
   end
  end end
 end end
end
if Events then
 if Events.OnGameStart then Events.OnGameStart.Add(function() pcall(K.Register);pcall(K.Relabel) end) end
 if Events.OnFillWorldObjectContextMenu then Events.OnFillWorldObjectContextMenu.Add(function(num,context) local ok,e=pcall(K.Fill,num,context);if not ok and not K.fillErr then K.fillErr=true;print('[Survivor PDA] A-Life contract menu: '..tostring(e)) end end) end
 if Events.OnServerStarted then Events.OnServerStarted.Add(function() pcall(K.Register) end) end
 if Events.OnGameBoot then Events.OnGameBoot.Add(function() pcall(K.Register) end) end
end
PRPGE_ALifeJobsTalk=K
return K
