-- Survivor PDA 1.0.12 (user): BANDIT ATTACKS on the survivor's own game (see shared/PRPGE_RaidData.lua):
--  * the gangs' mails (sys 'Raid': warn / beaten / fled) and the halo lines when a wave comes;
--  * the admin panel's MISSIONS section (force a threat mission for ONE survivor, send bandits now: 1-5 a wave, melee /
--    firearms / mixed, 1-5 waves; the raid settings).
-- The bandits themselves (look, brain, shots, swings) are Survivor PDA's own people: shared/PRPGE_Human.lua.
local D=require 'PRPGE_RaidData'
local Skin=require 'PRPGE_Skin'
local C={raids={}}
local function T(k,f) local key='UI_PRPGE_'..k;local s=getText and getText(key);if s==nil or s==key then return f end;return s end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function sub(s,k,v) local a,b=string.find(s,'['..k..']',1,true);if a then return string.sub(s,1,a-1)..tostring(v)..string.sub(s,b+1) end;return s end
local function me() return getSpecificPlayer and getSpecificPlayer(0) or nil end
function C.GangName(g) return T('RaidGang_'..tostring(g),tostring(g)) end
----------------------------------------------------------------------------
-- Mails.
----------------------------------------------------------------------------
function C.MailText(m,part)
 local g=D.GANGS[m.g] and m.g or 'raiders';local k=m.k or 'warn'
 local s=T('RaidMail_'..g..'_'..k..'_'..part,'')
 if s=='' then s=T('RaidMail_raiders_'..k..'_'..part,'...') end
 s=sub(s,'N',tonumber(m.n) or 0)
 return s
end
do
 local okM,Mail=pcall(require,'PRPGE_MailClient')
 if okM and type(Mail)=='table' and not Mail._prpgeRaid then
  Mail._prpgeRaid=true
  local s0,b0,f0,g0=Mail.Subject,Mail.Body,Mail.From,Mail.Glyph
  Mail.Subject=function(m) if type(m)=='table' and m.sys=='Raid' then return C.MailText(m,'S') end;return s0(m) end
  Mail.Body=function(m) if type(m)=='table' and m.sys=='Raid' then return C.MailText(m,'B') end;return b0(m) end
  Mail.From=function(m) if type(m)=='table' and m.sys=='Raid' then local g=D.GANGS[m.g];return g and g.from or C.GangName(m.g) end;return f0(m) end
  if g0 then Mail.Glyph=function(m) if type(m)=='table' and m.sys=='Raid' then return m.k=='beaten' and 'Kills' or 'Danger' end;return g0(m) end end
 end
end
----------------------------------------------------------------------------
-- The server's word: a raid's bandits, its end, the halo lines.
----------------------------------------------------------------------------
local function halo(text,r,g,b) local p=me();if p and p.setHaloNote then pcall(function() p:setHaloNote(text,r,g,b,300) end) end end
function C.OnServer(module,command,args)
 if module~='PRPGERaid' or type(args)~='table' then return end
 if command=='Raid' then
  local e={id=args.id,g=args.g,ids={},at=ms()}
  for _,x in ipairs(args.list or {}) do if tonumber(x.i) and x.i>=0 then e.ids[x.i]={a=x.a,s=x.s} end end
  C.raids[args.id]=e
 elseif command=='End' then C.raids[args.id]=nil
  if args.how=='beaten' then halo(T('RaidHaloBeaten','The bandits are down.'),.55,1,.6) end
 elseif command=='Note' then
  if args.k=='wave' then
   local s=(tonumber(args.n) or 1)>1 and sub(sub(T('RaidHaloWave','BANDITS! Wave [W] of [N]'),'W',args.w),'N',args.n) or T('RaidHalo','BANDITS ARE COMING!')
   halo(s,1,.35,.3)
  elseif args.k=='gap' then halo(T('RaidHaloGap','That wave is down. More are coming.'),1,.75,.35) end
 end
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(C.OnServer) end
----------------------------------------------------------------------------
-- The admin panel: MISSIONS.
----------------------------------------------------------------------------
function C.InstallAdmin()
 local okA,A=pcall(require,'PRPGE_AdminConsole')
 if not okA or type(A)~='table' or type(A.SECTIONS)~='table' or C.adminOn then return false end
 C.adminOn=true
 local at=#A.SECTIONS+1;for i,s in ipairs(A.SECTIONS) do if s=='settings' then at=i end end
 table.insert(A.SECTIONS,at,'missions')
 A.SEC.missions={'AdminSecMissions','Missions','Kills'}
 local GOLD,RED,GREEN,BLUE={1,.80,.30},{1,.40,.35},{.45,1,.62},{.45,.75,1}
 local function PS() return require 'PRPGE_PDASettings' end
 local function admin(cmd,args) PS().Admin(cmd,args or {}) end
 local function lh() return getTextManager():MeasureStringY(UIFont.Small,'Ag') end
 -- (user: nothing of 'test' here; the online survivors listed, pick one and trigger) four columns: the survivors online,
 -- the missions that can send a gang, send bandits now, the bandit settings
 A.DRAW.missions=function(self,r)
  local P=PS();local names={}
  for _,n in ipairs(P.Players()) do if n~='*' then names[#names+1]=n end end
  local who=P.Target()
  local one=who~=nil and who~='*'
  if not one and #names>0 then P.admin.target=names[1];who=names[1];one=true end
  local name=one and (P.TargetName and P.TargetName(who) or who) or T('RaidNobody','Nobody is online.')
  local gap=12;local pw=math.min(250,math.floor(r.w*.19));local cw=math.floor((r.w-pw-3*gap)/3)
  -- 0. the survivors online
  local c0={x=r.x,y=r.y,w=pw,h=r.h};local y=self:card(c0,T('RaidPlayers','SURVIVORS ONLINE'),'Profession',GREEN)
  y=y+self:wrap(T('RaidPlayersHint','Click a survivor, then start a mission or send bandits.'),c0.x+12,y,c0.w-24,Skin.MUTED,UIFont.Small,3)+6
  if #names==0 then self:text(T('RaidNobody','Nobody is online.'),c0.x+12,y,RED,UIFont.Small,c0.w-24) end
  self:list('raidPlayers',{x=c0.x+8,y=y,w=c0.w-12,h=c0.y+c0.h-y-8},#names,46,function(i,rr)
   local n=names[i];local sel=n==who
   local over=self:hit(rr,function() P.admin.target=n end,'rpl'..n)
   Skin.Rounded(self,rr.x,rr.y,rr.w,rr.h,6,sel and {.08,.22,.15} or (over and {.05,.12,.085} or {.025,.06,.045}),1)
   self:drawRectBorder(rr.x,rr.y,rr.w,rr.h,sel and .9 or .3,GREEN[1],GREEN[2],GREEN[3])
   self:icon('Profession',rr.x+8,rr.y+(rr.h-26)/2,26,sel and GOLD or GREEN)
   self:text(P.TargetName(n),rr.x+40,rr.y+(rr.h-lh())/2,sel and Skin.IVORY or Skin.TEXT,UIFont.Small,rr.w-48)
  end)
  -- 1. the missions that can send a gang
  local c1={x=r.x+pw+gap,y=r.y,w=cw,h=r.h};y=self:card(c1,T('RaidForceTitle','FORCE A MISSION'),'Contract',GOLD)
  self:text(T('RaidFor','For')..': '..name,c1.x+14,y,one and Skin.IVORY or RED,UIFont.Small,c1.w-28);y=y+lh()+6
  y=y+self:wrap(T('RaidForceHint','Starts the mission now for this survivor only, even one they already played. Its threats are real: the answer that angers the gang can send bandits.'),c1.x+14,y,c1.w-28,Skin.MUTED,UIFont.Small,4)+6
  self:list('raidForce',{x=c1.x+10,y=y,w=c1.w-14,h=c1.y+c1.h-y-8},#D.FORCE,58,function(i,rr)
   local f=D.FORCE[i];local st=f.st
   Skin.Rounded(self,rr.x,rr.y,rr.w,rr.h,6,{.025,.06,.045},1);self:drawRectBorder(rr.x,rr.y,rr.w,rr.h,.35,GOLD[1],GOLD[2],GOLD[3])
   self:text(T('Story_'..st..'_Title',st),rr.x+10,rr.y+6,Skin.TEXT,UIFont.Small,rr.w-112)
   self:text(C.GangName(f.gang),rr.x+10,rr.y+8+lh(),Skin.MUTED,UIFont.Small,rr.w-112)
   self:key({x=rr.x+rr.w-96,y=rr.y+(rr.h-34)/2,w=88,h=34},T('RaidStart','Start'),function()
    if not one then self.status=T('RaidNobody','Nobody is online.');return end
    admin('ForceMission',{st=st});self.status=T('Story_'..st..'_Title',st)..' -> '..name end,one and 'gold' or 'dim','Mail',nil,'rf'..st)
  end)
  -- 2. send bandits now
  local c2={x=c1.x+cw+gap,y=r.y,w=cw,h=r.h};y=self:card(c2,T('RaidSendTitle','SEND BANDITS'),'Kills',RED)
  self:text(T('RaidFor','For')..': '..name,c2.x+14,y,one and Skin.IVORY or RED,UIFont.Small,c2.w-28);y=y+lh()+6
  self.rsGang=D.GANGS[self.rsGang or ''] and self.rsGang or 'raiders';self.rsN=self.rsN or 3;self.rsArms=self.rsArms or 'mixed';self.rsWaves=self.rsWaves or 1
  self:text(T('RaidGang','Gang'),c2.x+14,y,GOLD,UIFont.Small);y=y+lh()+4
  local per=3;local gw=math.floor((c2.w-28-(per-1)*6)/per)
  for i,g in ipairs(D.ORDER) do
   local row=math.floor((i-1)/per);local col=(i-1)-row*per
   self:key({x=c2.x+14+col*(gw+6),y=y+row*34,w=gw,h=30},C.GangName(g),function() self.rsGang=g;self.rsArms=D.GANGS[g].arms end,self.rsGang==g and 'gold' or nil,nil,nil,'rg'..g)
  end
  y=y+math.ceil(#D.ORDER/per)*34+6
  local function step(label,v,dec,inc,key)
   self:text(label,c2.x+14,y+7,Skin.TEXT,UIFont.Small,c2.w-200)
   self:stepper({x=c2.x+c2.w-170,y=y,w=156,h=30},tostring(v),dec,inc,nil,{get=function() return v end,set=key,min=1,max=5})
   y=y+38
  end
  step(T('RaidCount','Bandits a wave (1-5)'),self.rsN,function() self.rsN=math.max(1,self.rsN-1) end,function() self.rsN=math.min(D.MAX_N,self.rsN+1) end,function(x) self.rsN=D.Clamp(x,1,D.MAX_N) end)
  step(T('RaidWaves','Waves (1 = all at once)'),self.rsWaves,function() self.rsWaves=math.max(1,self.rsWaves-1) end,function() self.rsWaves=math.min(D.MAX_WAVES,self.rsWaves+1) end,function(x) self.rsWaves=D.Clamp(x,1,D.MAX_WAVES) end)
  self:text(T('RaidArms','Weapons'),c2.x+14,y,GOLD,UIFont.Small);y=y+lh()+4
  local aw=math.floor((c2.w-28-2*6)/3)
  for i,a in ipairs(D.ARMS) do
   local lab=a=='melee' and T('RaidMelee','Melee') or a=='firearm' and T('RaidGuns','Firearms') or T('RaidMixed','Mixed')
   self:key({x=c2.x+14+(i-1)*(aw+6),y=y,w=aw,h=32},lab,function() self.rsArms=a end,self.rsArms==a and 'on' or nil,nil,nil,'ra'..a)
  end
  y=y+42
  local bw=math.floor((c2.w-34)/2)
  self:key({x=c2.x+14,y=y,w=bw,h=44},T('RaidSend','Send the bandits'),function()
   if not one then self.status=T('RaidNobody','Nobody is online.');return end
   admin('SendRaid',{gang=self.rsGang,n=self.rsN,arms=self.rsArms,waves=self.rsWaves});self.status=T('RaidSent','Bandits sent')..' -> '..name end,one and 'red' or 'dim','Kills',nil,'rsSend')
  self:key({x=c2.x+20+bw,y=y,w=bw,h=44},T('RaidEnd','Call them off'),function()
   if not one then self.status=T('RaidNobody','Nobody is online.');return end
   admin('EndRaid',{}) end,one and 'on' or 'dim','Reset',nil,'rsEnd')
  y=y+52
  self:wrap(T('RaidSendHint','They come from about 40-50 tiles away, out of sight near buildings, walk towards the survivor and break into the building they are in. Armed ones shoot while they see the survivor. A wave comes when the one before is down.'),c2.x+14,y,c2.w-28,Skin.MUTED,UIFont.Small,5)
  -- 3. the bandit settings
  self:switchCard({x=c2.x+cw+gap,y=r.y,w=r.x+r.w-(c2.x+cw+gap),h=r.h},T('RaidOptions','BANDIT ATTACKS'),'Danger',{'BanditRaidsEnabled'},
   {{'BanditRaidChancePercent',''},{'BanditRaidStrengthPercent',''},{'BanditRaidCooldownDays',''},{'BanditRandomRaidChancePercent',''}},
   T('RaidOptionsHint','Whether missions can send bandits, how likely (100 = as written for each mission), how tough they are (100 = about a zombie\'s health), the days between attacks and the daily chance of an attack without a reason.'))
 end
 return true
end
if not C.InstallAdmin() and Events and Events.OnGameStart then Events.OnGameStart.Add(C.InstallAdmin) end
PRPGE_RaidClient=C
return C
