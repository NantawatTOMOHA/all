-- Survivor PDA 1.0.12 compat (user): monster mods. Each part runs only while ITS mod is active (PRPGE_Compat), so any
-- one, two or all three can be used; without them nothing here changes anything.
--   Silent Hill Monsters (SilentHillMonsters, Workshop 3821752171), Cry of Fear Monsters (CryOfFearMonsters,
--   Workshop 3813406470), Special Infected - All-in-One (CheolsSpecialInfected_All, Workshop 3826415783), Dying Light X
--   Zomboid (DyingLightZombies, Workshop 3823149123: its virals, howlers, volatiles and alpha volatiles; its sleepers are
--   ordinary zombies that sleep by day, 30 percent of all, and stay ordinary here), Knox Aberrations (KnoxAberrations,
--   Workshop 3816607600: its 12 aberrations, two of them bosses), The Mutants (PZTheMutants, Workshop 3796669056: its six
--   mutants).
-- M.Of(z) = 'shm:<Name>' / 'cof:<Name>' / 'csi:<Name>' or nil. Silent Hill and Cry of Fear know a monster by its
-- outfit (their <Mod>_MonsterOutfits.name: the persistent outfit id, on the server and every game); Special Infected
-- by md.CSI_Type on the server (outfits on clients), its Bloated by its own mark.
--  * KILL XP: a monster is its own kind for shared/PRPGE_KillXP.lua: the walker's kill XP (KillXP) x M.Mult(key) x
--    MonsterKillXPPercent / 100, then the danger stage share like every kill. M.Mult comes from the monster's health
--    (x its mod's own Health option), its damage (x its mod's Damage option), speed and abilities; bosses x1.5.
--  * WORLD DANGER leaves monsters alone (their mods run speed and health; in single player Silent Hill / Cry of Fear
--    keep a hidden 1000 health pad that a multiplier made unkillable): Danger.applyZombie and the spawn wait skip
--    them; a monster danger already changed in an old save gets its own health back once (M.Repair).
--  * SINGLE PLAYER kills of Silent Hill / Cry of Fear monsters: those mods add the kill to the counter when their death
--    clip STARTS (P.begin) and the death comes seconds later (Pyramid Head never dies: it stays standing), so the
--    death is noted at P.begin for PRPGE_KillGuard and PRPGE_KillXP and the later death is the same one.
--  * DROPS: the monster mods empty their bodies; our rewards (RPGSkillTree.* / Base.PRPGE_* items) go into the body where
--    its mod leaves them, else beside it (M.Where: servers, Special Infected, Silent Hill in single player = the body;
--    Pyramid Head and Cry of Fear in single player = the ground).
--  * Special Infected's Rupturing One death proxy (a second body that explodes) pays nothing (an NPC for KillGuard).
local Compat=require 'PRPGE_Compat'
local M={MODS={shm='SilentHillMonsters',cof='CryOfFearMonsters',csi='CheolsSpecialInfected_All',dlz='DyingLightZombies',ka='KnoxAberrations',pzm='PZTheMutants'},noted=setmetatable({},{__mode='k'}),
 entries=setmetatable({},{__mode='k'}),rescued=setmetatable({},{__mode='k'}),stats={}}
local function on(k) return Compat.Active(M.MODS[k]) end
M.on=on
local function now() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
local function md(z) local ok,d=pcall(function() return z:getModData() end);if ok and type(d)=='table' then return d end end
local function outfit(z) local ok,o=pcall(function() return z:getOutfitName() end);if ok and type(o)=='string' then return o end end
local function req(name) local ok,m=pcall(require,name);if ok and type(m)=='table' then return m end;return false end
local function mp() return type(isClient)=='function' and isClient()==true end
-- monster data: h health (zombie units, before the mod's Health option), d damage of a hit (before its Damage option),
-- s speed 0..3, a abilities 0..4, boss x1.5, none = no reward
M.DATA={
 -- Silent Hill Monsters (SHM_Roster health, SHM_<Name> damage); SH3/4 monsters go down and must be finished (a+1)
 ['shm:NumbBody']={h=1.5,d=7,s=0,a=1},['shm:Nurse']={h=1.5,d=12,s=0,a=1},['shm:LyingFigure']={h=1.5,d=10,s=0,a=1},
 ['shm:DoubleHead']={h=3,d=10,s=0,a=2},['shm:Slurper']={h=3,d=13,s=0,a=1},['shm:NumbBodyBig']={h=3,d=11,s=0,a=1},
 ['shm:Mannequin']={h=4,d=10,s=0,a=1},['shm:Pendulum']={h=4,d=16,s=0,a=1},['shm:Sh3Nurse']={h=5,d=15,s=0,a=1},
 ['shm:Closer']={h=6,d=24,s=0,a=1},['shm:Scraper']={h=6,d=16,s=0,a=2},['shm:Twins']={h=6,d=19,s=0,a=2},
 ['shm:AbstractDaddy']={h=8,d=15,s=0,a=2},['shm:InsaneCancer']={h=10,d=24,s=0,a=3},
 ['shm:PyramidHead']={h=60,d=25,s=0,a=3,boss=true},
 -- Cry of Fear Monsters (COF_ServerMonsters.Health, Config.damage; s from their run speeds)
 ['cof:Slower']={h=2,d=8,s=0,a=0},['cof:Crawler']={h=2,d=8,s=0,a=0},['cof:Crawler2']={h=2,d=8,s=0,a=0},
 ['cof:Croucher']={h=2,d=8,s=.5,a=0},['cof:Croucher2']={h=2,d=8,s=.5,a=0},['cof:Croucher3']={h=2,d=8,s=.5,a=0},
 ['cof:Dreamer']={h=2,d=8,s=.5,a=0},['cof:Faceless']={h=1.85,d=5,s=.5,a=0},['cof:Child']={h=2,d=6,s=.5,a=0},
 ['cof:Baby']={h=1.5,d=13,s=.5,a=1},['cof:Sewmo']={h=2,d=12,s=0,a=1},['cof:Drowned']={h=2,d=15,s=0,a=2},
 ['cof:Faster']={h=2,d=10,s=1.2,a=0},['cof:Slower3']={h=2,d=14,s=2.3,a=0},['cof:RunningCrazy']={h=2,d=8,s=1.9,a=0},
 ['cof:Citalopram']={h=2,d=8,s=2.1,a=0},['cof:Psycho']={h=2,d=8,s=2.5,a=0},['cof:Flygare']={h=4.4,d=12,s=0,a=2},
 ['cof:Stranger']={h=5.25,d=6,s=0,a=2},['cof:Sawcrazy']={h=5,d=25,s=.5,a=2},['cof:Sawrunner']={h=5,d=35,s=3,a=2},
 ['cof:Taller']={h=12,d=35,s=0,a=2,boss=true},['cof:HumanFlower']={h=12,d=40,s=0,a=3,boss=true},
 -- Special Infected (health from its own options in M.CsiHealth)
 ['csi:FakeSurvivor']={h=3,d=10,s=2,a=2},['csi:NightWalker']={h=.9,d=10,s=3,a=2},['csi:RupturingOne']={h=2.25,d=12,s=0,a=2},
 ['csi:GluttonousOne']={h=4,d=0,s=0,a=2},['csi:DoomBringer']={h=10,d=0,s=1,a=3},['csi:Whirlwind']={h=1.5,d=12,s=1,a=2},
 ['csi:TearingOne']={h=24,d=15,s=1,a=2},['csi:Wanderer']={h=1.5,d=10,s=2,a=1},['csi:HopeCaller']={h=1,d=0,s=0,a=2},
 ['csi:Bloated']={h=4.5,d=5,s=0,a=3},['csi:Proxy']={none=true},
 -- Dying Light X Zomboid: health = an ordinary zombie (1.5) x its own Toughness option (M.DlzHealth), a volatile's hit
 -- = its Volatile claw damage option; viral = a sprinting biter, howler = calls the horde, volatile = night hunter
 -- (takedowns, acid, pack, stalking), alpha = twice its health
 ['dlz:Viral']={h=1.125,d=8,s=2,a=0},['dlz:Howler']={h=1.2,d=8,s=0,a=3},['dlz:Volatile']={h=9,d=20,s=3,a=4},
 ['dlz:Alpha']={h=18,d=20,s=3,a=4,boss=true},
 -- Knox Aberrations (KnoxAberrations, Workshop 3816607600): its own health (x its HealthMultiplier option), its tier
 -- (1 uncommon, 2 threat, 3 boss: harder hits, more abilities) and speed (its 2 = fast shambler, 3 = shambler)
 ['ka:Locksmith']={h=5,d=8,s=1,a=1},['ka:Wireman']={h=5.25,d=8,s=1,a=1},['ka:Stitcher']={h=5.5,d=8,s=1,a=1.5},
 ['ka:Droughtwalker']={h=5,d=8,s=1,a=1},['ka:Insomniac']={h=5.125,d=8,s=1,a=1},
 ['ka:Broodcarrier']={h=11.25,d=11,s=0,a=2.5},['ka:Glassback']={h=10,d=11,s=1,a=2},['ka:Nightstalker']={h=9.5,d=11,s=1,a=2},
 ['ka:Rootbound']={h=12.5,d=11,s=0,a=2},['ka:Siphon']={h=10,d=11,s=1,a=2},
 ['ka:Colossus']={h=35,d=15,s=0,a=3,boss=true},['ka:Regent']={h=30,d=14,s=1,a=3,boss=true},
 -- The Mutants (PZTheMutants, Workshop 3796669056): its own health (Husk 6 with bullet-proof armour = 9 here, Wrecker /
 -- Weeper 5, Skitter .8, Puker / Leaper a zombie's), the Wrecker's 60-damage charge, speed and abilities (no options)
 ['pzm:Puker']={h=1.5,d=8,s=0,a=2},['pzm:Husk']={h=9,d=8,s=1,a=2},['pzm:Skitter']={h=.8,d=8,s=.5,a=1},
 ['pzm:Wrecker']={h=5,d=40,s=1,a=3},['pzm:Leaper']={h=1.5,d=8,s=2.5,a=2},['pzm:Weeper']={h=5,d=8,s=2.5,a=2},
}
M.CSI_TYPES={FAKE_SURVIVOR='FakeSurvivor',NIGHT_WALKER='NightWalker',RUPTURING_ONE='RupturingOne',GLUTTONOUS_ONE='GluttonousOne',
 DOOM_BRINGER='DoomBringer',Whirlwind='Whirlwind',TearingOne='TearingOne',Wanderer='Wanderer',HOPE_CALLER='HopeCaller'}
M.CSI_OUTFIT={CSI_NightWalker_VisualV2='NightWalker',CSI_GO_Chef='GluttonousOne',CSI_DB_Prototype='DoomBringer',CSI_HC_Hazmat='HopeCaller'}
-- ---------- who is a monster ----------
local function byOutfit(z,pre,mod,O)
 if O and O.name then local ok,n=pcall(O.name,z);if ok and type(n)=='string' and n~='' then return n end end
 local o=outfit(z);if not o or o:sub(1,#pre)~=pre then return nil end
 local n=o:sub(#pre+1);if n=='DrownedAwake' then n='Drowned' end
 if M.DATA[mod..':'..n] then return n end
end
function M.SHM(z)
 if not on('shm') then return nil end
 if M._shmO==nil then M._shmO=req('SHM_MonsterOutfits') end
 local n=byOutfit(z,'SHM_','shm',M._shmO);if n=='Creeper' then return nil end   -- removed by its mod: an ordinary zombie
 return n
end
function M.COF(z)
 if not on('cof') then return nil end
 if M._cofO==nil then M._cofO=req('COF_MonsterOutfits') end
 return byOutfit(z,'COF_','cof',M._cofO)
end
function M.CSI(z)
 if not on('csi') then return nil end
 local d=md(z)
 if d then
  if d.CSI_RO_DeathProxy==true then return 'Proxy' end
  if d.CSI_Type~=nil then return M.CSI_TYPES[tostring(d.CSI_Type)] end
  if d['CSI_Bloated.NativeZombiePrototype']==true then return 'Bloated' end
 end
 local o=outfit(z);if not o then return nil end
 if M.CSI_OUTFIT[o] then return M.CSI_OUTFIT[o] end
 if o:sub(1,7)=='CSI_RO_' then return 'RupturingOne' end
 if o:sub(1,4)=='CFS_' then return 'FakeSurvivor' end
end
-- Dying Light X Zomboid: the role its own code keeps (md.DLZ_t on the game that runs the zombie; on a multiplayer server
-- its DLZ.serverRole), else its own outfits; never one it calls foreign (md.DLZ_n: another mod's character)
M.DLZ_ROLE={V='Viral',H='Howler',X='Volatile'}
M.DLZ_OUTFIT={DLZ_Volatile='X',DLZ_Howler='H'}
function M.DLZ(z)
 if not on('dlz') then return nil end
 local d=md(z);if d and (d.DLZ_n or d.DLZ_ignore) then return nil end
 local t=d and d.DLZ_t
 local G=rawget(_G,'DLZ')
 if t==nil and isServer and isServer() and type(G)=='table' and G.serverRole then local ok,v=pcall(G.serverRole,z);if ok then t=v end end
 if t==nil then local o=outfit(z);t=o and M.DLZ_OUTFIT[o] end
 local n=t and M.DLZ_ROLE[t];if not n then return nil end
 if n=='Volatile' then
  local al=d and d.DLZ_al
  if al==nil and type(G)=='table' and G.alphaRoll then local ok,v=pcall(G.alphaRoll,z);al=ok and v or nil end
  if al then return 'Alpha' end
 end
 return n
end
-- Knox Aberrations: an aberration wears its own outfit KA_<Id> (its persistent outfit id: the server and every game);
-- a Broodcarrier's offspring are ordinary zombies (md.KA_brood, the game's Naked outfit)
function M.KA(z)
 if not on('ka') then return nil end
 local o=outfit(z);if not o or o:sub(1,3)~='KA_' then return nil end
 local n=o:sub(4);if M.DATA['ka:'..n] then return n end
end
-- The Mutants: its own public API (PZTheMutants.API.getMutantType: the server and every game, once the type is given),
-- else its outfits PZTheMutants_<Type>
function M.PZM(z)
 if not on('pzm') then return nil end
 local G=rawget(_G,'PZTheMutants');local n=nil
 if type(G)=='table' and type(G.API)=='table' and G.API.getMutantType then local ok,v=pcall(G.API.getMutantType,z);if ok and type(v)=='string' then n=v end end
 if not n then local o=outfit(z);if o and o:sub(1,13)=='PZTheMutants_' then n=o:sub(14) end end
 if n and M.DATA['pzm:'..n] then return n end
end
function M.Of(z)
 if not z then return nil end
 local n=M.SHM(z);if n then return 'shm:'..n end
 n=M.COF(z);if n then return 'cof:'..n end
 n=M.CSI(z);if n then return 'csi:'..n end
 n=M.DLZ(z);if n then return 'dlz:'..n end
 n=M.KA(z);if n then return 'ka:'..n end
 n=M.PZM(z);if n then return 'pzm:'..n end
end
function M.Any() return on('shm') or on('cof') or on('csi') or on('dlz') or on('ka') or on('pzm') end
-- ---------- how strong it is ----------
local function sv(group,key,default)
 local ok,v=pcall(function() return SandboxVars[group][key] end);v=ok and tonumber(v) or nil
 if not v or v~=v then return default end;return v
end
local function pick(list,i,default) i=math.floor(tonumber(i) or 0);return list[i] or default end
function M.HealthShare(mod)
 if mod=='shm' then return pick({.75,1,1.25},sv('SHM_Monsters','Health',2),1) end
 if mod=='ka' then return math.max(.1,math.min(5,sv('KnoxAberrations','HealthMultiplier',1))) end
 if mod=='cof' then return pick({.75,1,1.25,1.5},sv('COF_Monsters','Health',2),1) end
 return 1
end
function M.DamageShare(mod)
 if mod=='shm' then return pick({.5,.75,1},sv('SHM_Monsters','Damage',3),1) end
 if mod=='cof' then return pick({.5,.75,1},sv('COF_Monsters','Damage',3),1) end
 return 1
end
-- Special Infected's own health options
function M.CsiHealth(name,h)
 if name=='FakeSurvivor' then return 1.5*math.max(.5,math.min(5,sv('CheolsSpecialInfectedFramework','FakeSurvivorHealthMultiplier',2))) end
 if name=='NightWalker' then return 1.5*math.max(.1,math.min(.95,sv('CheolsSpecialInfectedFramework','NightWalkerHealthMultiplier',.6))) end
 if name=='DoomBringer' then return math.max(.1,math.min(20,sv('CSI_DoomBringer','Health',8)))*1.25 end   -- half damage from guns
 if name=='TearingOne' then return math.max(1,math.min(100,sv('CSI_TearingOne','Health',20)))*1.2 end   -- its armour
 if name=='Bloated' then return 1.5*pick({2,3,4.5,6},sv('CSI_Bloated','Difficulty',2),3) end
 return h
end
-- Dying Light X Zomboid's own Toughness options (its health = an ordinary zombie's x that, at most 30)
M.DLZ_TOUGH={Viral={'ViralToughness',.75},Howler={'HowlerToughness',.8},Volatile={'VolatileToughness',6},Alpha={'VolatileToughness',6}}
function M.DlzHealth(name,h)
 local o=M.DLZ_TOUGH[name];if not o then return h end
 local v=1.5*math.max(.1,math.min(50,sv('DyingLightZombies',o[1],o[2])))
 if name=='Alpha' then v=v*2 end
 return math.min(30,v)
end
function M.Health(key)
 local e=M.DATA[key];if not e or e.none then return 0 end
 local mod,name=key:match('^(%a+):(.+)$')
 if mod=='csi' then return M.CsiHealth(name,e.h) end
 if mod=='dlz' then return M.DlzHealth(name,e.h) end
 return e.h*M.HealthShare(mod)
end
function M.Mult(key)
 local e=M.DATA[key];if not e then return 1 end
 if e.none then return 0 end
 local mod=key:match('^(%a+):')
 local h=M.Health(key);local d=(e.d or 0)*M.DamageShare(mod)
 if key=='dlz:Volatile' or key=='dlz:Alpha' then d=math.max(0,math.min(100,sv('DyingLightZombies','VolatileClawDamage',e.d))) end
 local m=1.5+1.4*math.sqrt(math.max(0,h)/1.5)+d/15+(e.s or 0)*.5+(e.a or 0)*.5
 if e.boss then m=m*1.5 end
 m=math.floor(m*4+.5)/4
 return math.max(2,math.min(25,m))
end
local function pct() local ok,v=pcall(function() return require('PRPGE_Settings').Get('MonsterKillXPPercent') end);v=ok and tonumber(v) or nil;if not v or v~=v then return 100 end;return math.max(0,v) end
M.Percent=pct
-- ---------- kill XP ----------
local function hookKillXP()
 local okK,K=pcall(require,'PRPGE_KillXP');if not okK or type(K)~='table' or K.PRPGE_Monsters then return end
 K.PRPGE_Monsters=true
 local typeOf,base,note=K.TypeOf,K.Base,K.Note
 K.TypeOf=function(z) local k=M.Of(z);if k then return 'mon:'..k end;return typeOf(z) end
 K.Base=function(kind)
  if type(kind)=='string' and kind:sub(1,4)=='mon:' then
   return math.max(0,math.floor(base('walker')*M.Mult(kind:sub(5))*pct()/100+.5))
  end
  return base(kind)
 end
 K.Note=function(p,z)
  local t=z and M.noted[z]
  if t and now()>=t and now()-t<=120000 then return end   -- noted when its death clip started (single player)
  return note(p,z)
 end
end
-- ---------- KillGuard: the death noted at the start of the clip is the death ----------
local function hookGuard()
 local okG,G=pcall(require,'PRPGE_KillGuard');if not okG or type(G)~='table' or G.PRPGE_Monsters then return end
 G.PRPGE_Monsters=true
 local note=G.Note
 G.Note=function(z)
  local e=z and M.entries[z]
  if e and now()>=e.t and now()-e.t<=120000 then return e end
  return note(z)
 end
end
local function hookNPCs()
 local okN,N=pcall(require,'PRPGE_NPCs');if not okN or type(N)~='table' or N.PRPGE_Monsters then return end
 N.PRPGE_Monsters=true
 local kind=N.Kind
 N.Kind=function(z,player) if z and M.CSI(z)=='Proxy' then return 'npc' end;return kind(z,player) end   -- the exploding copy: no reward
end
-- ---------- World Danger ----------
local function fullOf(key)
 local mod,name=key:match('^(%a+):(.+)$')
 if mod=='shm' then
  local R=rawget(_G,'SHM_Roster');local h=R and R.Monsters and R.Monsters[name] and tonumber(R.Monsters[name].health)
  h=(h or (M.DATA[key] and M.DATA[key].h) or 0)*M.HealthShare('shm')
  if isServer and isServer() then h=math.min(h,32.7) end   -- its multiplayer server caps health there
  local Net=rawget(_G,'SHM_Net');return h,(Net and tonumber(Net.Pad)) or nil,Net
 elseif mod=='cof' then
  local h=(M.DATA[key] and M.DATA[key].h or 0)*M.HealthShare('cof')
  local Net=rawget(_G,'COF_Net');return h,(Net and tonumber(Net.Pad)) or nil,Net
 end
end
-- a monster World Danger changed before this compat (an old save): its own health once, on the game that owns it
function M.Repair(z)
 if mp() then return false end
 local d=md(z);if not d or d.RPGWorldDangerStage67==nil or d.PRPGE_MonFix then return false end
 local key=M.Of(z);if not key then return false end
 d.PRPGE_MonFix=true
 local full,pad=fullOf(key)
 if not full or full<=0 or pad==nil then return false end
 if key=='cof:HumanFlower' then return false end   -- its mod sets its health every tick
 local ok,h=pcall(function() return z:getHealth() end);h=ok and tonumber(h) or nil
 if not h or h<=pad+full*1.05 then return false end
 local ok2=pcall(function() z:setHealth(pad+full) end)
 M.stats.repaired=(M.stats.repaired or 0)+1
 return ok2
end
local function guard(fn)
 return function(z,a,c)
  if z and M.Any() and M.Of(z) then pcall(M.Repair,z);M.stats.skipped=(M.stats.skipped or 0)+1;return false end
  return fn(z,a,c)
 end
end
local function hookDanger()
 local okD,Danger=pcall(require,'RPG_Shared_WorldDanger');if not okD or type(Danger)~='table' then return end
 if not Danger.PRPGE_Monsters and type(Danger.applyZombie)=='function' then Danger.PRPGE_Monsters=true;Danger.applyZombie=guard(Danger.applyZombie) end
 local W=Danger.PRPGE_SpawnWait   -- 1.0.12: a new zombie waits a tick; its later look goes through W.apply
 if type(W)=='table' and not W.PRPGE_Monsters and type(W.apply)=='function' then W.PRPGE_Monsters=true;W.apply=guard(W.apply) end
end
-- ---------- single player: the kill counted when the death clip starts ----------
function M.Begun(z)
 local a=nil;pcall(function() a=z:getAttackedBy() end)
 if not (a and instanceof and instanceof(a,'IsoPlayer')) then return false end
 local t=now()
 local okG,G=pcall(require,'PRPGE_KillGuard')
 if okG and type(G)=='table' and G.Note then local e=G.Note(z);if e then M.entries[z]=e end end
 local okK,K=pcall(require,'PRPGE_KillXP')
 if okK and type(K)=='table' and K.Note then M.noted[z]=nil;K.Note(a,z);M.noted[z]=t end
 M.stats.begun=(M.stats.begun or 0)+1
 pcall(M.Drop,z)   -- the kill is now (Pyramid Head never dies)
 return true
end
local function hookBegin(P)
 if type(P)~='table' or P.PRPGE_MonHook or type(P.begin)~='function' then return end
 P.PRPGE_MonHook=true
 local begin=P.begin
 P.begin=function(z,name,opts,...)
  local pre=false
  if z and not mp() then
   local ok,v=pcall(function() return (not z:isDead()) and not (opts and (opts.selfKill or opts.vanish)) and not (P.isDying and P.isDying(z)) end)
   pre=ok and v==true
  end
  begin(z,name,opts,...)
  if pre and (P.isDying==nil or P.isDying(z)) then pcall(M.Begun,z) end
 end
end
-- ---------- drops: our rewards in a dead monster's body where its mod leaves them (user), else beside it ----------
-- M.Where(key): 'inv' = into the monster's own inventory at its death (it becomes the body: a multiplayer server - the
-- mods empty bodies only once there, before our late handler -, and Special Infected), 'body' = kept on the monster's
-- mod data until its body appears, then put in it (Silent Hill in single player: it empties the body once, when it
-- falls), 'ground' = beside it (Pyramid Head never falls; Cry of Fear in single player empties its bodies again each
-- time the area loads, and its Stranger vanishes without one)
local function ours(ft) return type(ft)=='string' and (ft:sub(1,13)=='RPGSkillTree.' or ft:sub(1,11)=='Base.PRPGE_') end
function M.Where(key)
 local mod,name=tostring(key or ''):match('^(%a+):(.+)$')
 if isServer and isServer() then return 'inv' end
 if mod=='shm' then return name=='PyramidHead' and 'ground' or 'body' end
 if mod=='cof' then return 'ground' end
 return 'inv'
end
local function floorAdd(sq,t) return pcall(function() sq:AddWorldInventoryItem(t,.2+ZombRand(60)/100,.2+ZombRand(60)/100,0) end) end
-- the items {type=count} where M.Where says; returns how many
function M.Place(z,key,got)
 local where=M.Where(key);local made=0
 if where=='body' then
  local d=md(z)
  if d then
   local rec=type(d.PRPGE_MonDrop)=='table' and d.PRPGE_MonDrop or {}
   for t,c in pairs(got) do rec[t]=(rec[t] or 0)+c;made=made+c end
   d.PRPGE_MonDrop=rec;M.stats.held=(M.stats.held or 0)+made;return made
  end
  where='ground'
 end
 if where=='inv' then
  local okI,inv=pcall(function() return z:getInventory() end)
  if okI and inv then
   for t,c in pairs(got) do for _=1,c do local ok,it=pcall(function() return inv:AddItem(t) end);if ok and it then made=made+1 end end end
   M.stats.inbody=(M.stats.inbody or 0)+made;return made
  end
 end
 local okS,sq=pcall(function() return z:getSquare() end);if not okS or not sq then return 0 end
 for t,c in pairs(got) do for _=1,c do if floorAdd(sq,t) then made=made+1 end end end
 M.stats.ground=(M.stats.ground or 0)+made
 return made
end
-- our rewards other parts put in a monster's inventory (drop events, node drops): where M.Where says ('inv' = left there)
function M.Rescue(z)
 if mp() or not z then return 0 end
 local key=M.Of(z);if not key or M.Where(key)=='inv' then return 0 end
 local okI,inv=pcall(function() return z:getInventory() end);if not okI or not inv then return 0 end
 local got,n={},0
 pcall(function()
  local items=inv:getItems()
  for i=items:size()-1,0,-1 do
   local it=items:get(i)
   if it and ours(it:getFullType()) then local t=it:getFullType();inv:DoRemoveItem(it);got[t]=(got[t] or 0)+1;n=n+1 end
  end
 end)
 if n==0 then return 0 end
 M.stats.rescued=(M.stats.rescued or 0)+n
 return M.Place(z,key,got)
end
-- the body of a monster with drops kept for it (its mod data is the zombie's): they go in, after its mod emptied it
function M.BodySpawn(body)
 if mp() or not body then return 0 end
 local ok,d=pcall(function() return body:getModData() end);if not ok or type(d)~='table' or type(d.PRPGE_MonDrop)~='table' then return 0 end
 local rec=d.PRPGE_MonDrop;d.PRPGE_MonDrop=nil
 local okC,c=pcall(function() return body:getContainer() end);if not okC or not c then return 0 end
 local made=0
 for t,n in pairs(rec) do for _=1,math.max(0,math.floor(tonumber(n) or 0)) do local okA,it=pcall(function() return c:AddItem(t) end);if okA and it then made=made+1 end end end
 M.stats.bodies=(M.stats.bodies or 0)+made
 return made
end
-- ---------- forge materials from every monster kill (user: always, whatever the nodes, tickets or events) ----------
-- by strength (M.Mult): weakest 1-2, mid 2-4, strong 4-6, giants and bosses 10; each one a random forge material
M.MATERIALS={'RPGSkillTree.Evil_Blood','RPGSkillTree.Evil_Soul','Base.PRPGE_EvilMarrow','Base.PRPGE_EvilBile'}
M.TIERS={{max=4.5,lo=1,hi=2},{max=8,lo=2,hi=4},{max=12,lo=4,hi=6},{max=1e9,lo=10,hi=10}}
function M.Tier(key)
 local e=M.DATA[key];if not e or e.none then return nil end
 if e.boss then return 4 end
 local m=M.Mult(key)
 for i,t in ipairs(M.TIERS) do if m<t.max then return i end end
 return 4
end
function M.DropCount(key)
 local i=M.Tier(key);if not i then return 0 end
 local t=M.TIERS[i];return t.lo+ZombRand(t.hi-t.lo+1)
end
-- once per monster death a survivor caused (KillGuard tag 'mondrop'; the exploding copy is an NPC: nothing)
function M.Drop(z)
 if mp() or not z then return 0 end
 local key=M.Of(z);if not key or not M.Tier(key) then return 0 end
 local okG,G=pcall(require,'PRPGE_KillGuard');if not okG or type(G)~='table' or not G.First then return 0 end
 local e=G.Note(z);if not e then return 0 end
 local who=e.by
 if not (who and instanceof and instanceof(who,'IsoPlayer')) then
  local okK,K=pcall(require,'PRPGE_KillXP');who=okK and K.Killer and K.Killer(z) or nil
 end
 if not who then return 0 end
 if not G.First(z,'mondrop') then return 0 end
 local n=M.DropCount(key);local got={}
 for _=1,n do local t=M.MATERIALS[ZombRand(#M.MATERIALS)+1];got[t]=(got[t] or 0)+1 end
 local made=M.Place(z,key,got)
 M.stats.drops=(M.stats.drops or 0)+made
 return made
end
-- a server empties the body in its death handler: our rewards are taken out first and put back after it
local function hookStrip(S)
 if type(S)~='table' or S.PRPGE_MonHook or type(S.strip)~='function' then return end
 S.PRPGE_MonHook=true
 local strip=S.strip
 S.strip=function(z,...)
  local keep={}
  pcall(function() local inv=z:getInventory();local items=inv:getItems()
   for i=items:size()-1,0,-1 do local it=items:get(i);if it and ours(it:getFullType()) then inv:DoRemoveItem(it);keep[#keep+1]=it end end end)
  local ok,err=pcall(strip,z,...)
  if #keep>0 then pcall(function() local inv=z:getInventory();for _,it in ipairs(keep) do inv:AddItem(it) end end) end
  M.stats.kept=(M.stats.kept or 0)+#keep
  if not ok then error(err) end
 end
end
-- ---------- boot ----------
function M.Boot()
 if not M.Any() then return false end
 hookKillXP();hookGuard();hookNPCs();hookDanger()
 if on('shm') then hookBegin(rawget(_G,'SHM_MonsterPresentation'));hookStrip(rawget(_G,'SHM_ServerMonsters')) end
 if on('cof') then hookBegin(rawget(_G,'COF_MonsterPresentation'));hookStrip(rawget(_G,'COF_ServerMonsters')) end
 if not M.lateDead and Events and Events.OnZombieDead then M.lateDead=true;Events.OnZombieDead.Add(function(z) pcall(M.Rescue,z);pcall(M.Drop,z) end) end
 if not M.lateBody and Events and Events.OnDeadBodySpawn then M.lateBody=true;Events.OnDeadBodySpawn.Add(function(b) pcall(M.BodySpawn,b) end) end
 M.booted=true
 return true
end
if M.Any() then hookKillXP();hookGuard();hookNPCs();hookDanger() end   -- at load too: kill XP and danger before the first zombie
if Events then
 if Events.OnGameStart then Events.OnGameStart.Add(M.Boot) end
 if Events.OnServerStarted then Events.OnServerStarted.Add(M.Boot) end
end
PRPGE_MonsterMods=M
return M
