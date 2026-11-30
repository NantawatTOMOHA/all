-- Survivor PDA 1.0.12 (user): BANDIT ATTACKS - real consequences of the threat missions, independent of the A-Life and
-- Bandits mods. A gang that threatened you by mail sends its people: 1-5 bandits a wave (1-5 waves), dressed as the game's
-- own bandit outfits, spawned out of sight near buildings 35-60 tiles away, coming at you. They are Survivor PDA's own
-- people (shared/PRPGE_Human.lua): a human look and animations, a weapon in the hands, their own brain - armed ones
-- stop, aim and fire while they see you, melee ones run in and swing. A bandit counts as a hostile bandit for the rewards (double kill XP) and World Danger leaves it
-- alone (PRPGE_NPCs wrapped below). server/PRPGE_RaidServer.lua decides everything.
local D={}
D.TAG='PRPGE_Raider'
-- the gangs: their look (the game's outfits), what they carry, their leader (the mails' sender)
-- (user: their own clothing style by what they are) the game's own outfits, one set for the armed members and one
-- for the melee ones of each gang
D.GANGS={
 tollmen={from='Mack',arms='melee',outfits={'Redneck','Thug','Bandit_Early','Bandit'},
  gun={'Redneck','Hunter'},melee={'Redneck','Thug','Bandit_Early'}},                       -- toll men of the back roads
 silk={from='Silk',arms='mixed',outfits={'Raider','PrivateMilitia','Bandit_Mid'},
  gun={'PrivateMilitia','Raider'},melee={'Raider','Bandit_Mid'}},                          -- a polite man's hired guns
 rook={from='Rook',arms='mixed',outfits={'Bandit_Mid','Biker','Raider','Thug'},
  gun={'Bandit_Mid','Raider'},melee={'Biker','Thug','Bandit_Mid'}},                        -- river kidnappers
 hunters={from='Sal Benedetto',arms='firearm',outfits={'BountyHunter','Hunter','Survivalist'},
  gun={'BountyHunter','Hunter'},melee={'Survivalist','Redneck'}},                          -- paid trackers
 raiders={arms='mixed',outfits={'Bandit','Raider','Thug','Biker','Punk','Bandit_Late'},
  gun={'Raider','Bandit_Late','PrivateMilitia'},melee={'Bandit','Thug','Punk','Biker'}},   -- road raiders
 -- (user: every relevant survivor mission can send its people) the gangs of the other missions
 carvers={from='Dale Carver',arms='mixed',gun={'Redneck','Farmer'},melee={'Redneck','Farmer','Thug'}},          -- Fool's Gold
 club={arms='firearm',gun={'Hunter','Ghillie','Survivalist02'},melee={'Hunter','Survivalist03'}},              -- The Hunt Club
 earl={from='Earl',arms='mixed',gun={'Biker','Redneck'},melee={'Biker','Thug'}},                               -- All In
 grays={from='Abel Gray',arms='melee',gun={'Farmer'},melee={'Chef','Farmer','Redneck'}},                       -- Fresh Meat
 court={from='Judge Harlan Voss',arms='mixed',gun={'Security','PrivateMilitia'},melee={'Security','Bandit_Mid'}}, -- The Highway Court
 lures={arms='mixed',gun={'Bandit_Late','Raider'},melee={'Punk','Bandit','Bandit_Early'}},                     -- Little Voice
 cleaners={arms='firearm',gun={'HazardSuit'},melee={'HazardSuit'}},                                           -- Patient Zero
 kestrels={arms='mixed',gun={'Survivalist_Mid','Bandit_Mid'},melee={'Survivalist02_Mid','Thug'}},             -- Two Strays
 claimers={from='Ferris',arms='mixed',gun={'Veteran','PrivateMilitia'},melee={'Veteran','Mechanic','Thug'}},   -- Squatters' Rights
}
for _,g in pairs(D.GANGS) do g.outfits=g.outfits or {};if #g.outfits==0 then for _,o in ipairs(g.gun or {}) do g.outfits[#g.outfits+1]=o end;for _,o in ipairs(g.melee or {}) do g.outfits[#g.outfits+1]=o end end end
-- the outfit of one member: by the gang and what it carries ('g' gun, 'm' melee)
function D.Outfit(gang,a,rnd)
 local g=D.GANGS[gang] or D.GANGS.raiders;local list=(a=='g' and g.gun) or (a=='m' and g.melee) or g.outfits
 return list[1+rnd(#list)]
end
D.ORDER={'raiders','tollmen','silk','rook','hunters','carvers','club','earl','grays','court','lures','cleaners','kestrels','claimers'}
D.ARMS={'melee','firearm','mixed'}
D.MELEE={'Base.BaseballBat','Base.Crowbar','Base.Machete','Base.HuntingKnife','Base.Hammer','Base.Axe','Base.LeadPipe'}
-- guns: the item, its rounds and the game's own shot sound
-- guns (user: base game only, mostly pistols, the long guns rare): the item, its round (the game's AmmoType item), the
-- game's own shot sound (the script's SwingSound) and a weight - pistols / revolvers 88 %, shotgun / rifles 12 %
D.GUNS={{w='Base.Pistol',ammo='Base.Bullets9mm',snd='M9Shoot',wt=40},{w='Base.Pistol2',ammo='Base.Bullets45',snd='M1911Shoot',wt=18},
 {w='Base.Revolver_Short',ammo='Base.Bullets38',snd='M36Shoot',wt=14},{w='Base.Revolver',ammo='Base.Bullets357',snd='M625Shoot',wt=12},
 {w='Base.Pistol3',ammo='Base.Bullets44',snd='DesertEagleShoot',wt=4},{w='Base.Shotgun',ammo='Base.ShotgunShells',snd='JS2000ShotgunShoot',wt=5},
 {w='Base.VarmintRifle',ammo='Base.556Bullets',snd='MSR700Shoot',wt=4},{w='Base.HuntingRifle',ammo='Base.308Bullets',snd='MSR788Shoot',wt=3}}
function D.PickGun(rnd)
 local tot=0;for _,g in ipairs(D.GUNS) do tot=tot+g.wt end
 local r=rnd(tot);for _,g in ipairs(D.GUNS) do if r<g.wt then return g end;r=r-g.wt end
 return D.GUNS[1]
end
D.AMMO_CHANCE=55        -- % of armed bandits that carry spare rounds (only for their own gun)
D.AMMO_N={4,14}         -- that many
D.LATE_MAIL_MS=20*60*1000   -- the 'beaten' mail comes this long (real time) after the last bandit fell (user: not at once)
D.TWO_HANDED={['Base.BaseballBat']=true,['Base.Axe']=true,['Base.LeadPipe']=true}
D.LOOT={'Base.TinnedBeans','Base.CigarettePack','Base.Bandage','Base.Pills','Base.Matches','Base.DuctTape','Base.Money'}
-- the threat missions and the answer that sends a gang: chance, bandits a wave (more at a high danger stage), the
-- in-game hours until they come (night preferred), and a story step the mission goes on with when they come (instead
-- of the mail that says they gave up)
-- (user: raids are rare; usually there is a reason) the answers that anger a gang: the story step, the gang, the chance
-- (x BanditRaidChancePercent), bandits a wave (one more at danger stage 5), the in-game hours until they come (never
-- before the days between attacks are over), night preferred, and a story step the mission goes on with instead
D.HOOKS={
 ['tribute:t_refuse']={gang='tollmen',chance=.45,n={2,4},delay={10,28},night=true,redirect='t_raided'},
 ['informant:x_lie']={gang='silk',chance=.40,n={3,4},delay={24,72},night=true},
 ['ransom:r_ines']={gang='rook',chance=.35,n={2,3},delay={12,48}},
 ['ransom:r_run']={gang='rook',chance=.25,n={2,3},delay={12,48}},
 ['bookie:b_no']={gang='hunters',chance=.30,n={2,3},delay={24,96}},
 ['gold:g_keep']={gang='carvers',chance=.40,n={2,3},delay={18,60},night=true},     -- kept the Carvers' bar
 ['gold:g_betray']={gang='carvers',chance=.20,n={2,3},delay={24,72},night=true},   -- 'we believe you, mostly'
 ['hunt:u_rifle']={gang='club',chance=.40,n={2,4},delay={20,72}},                  -- took a hunter's rifle and horse
 ['hunt:u_camp']={gang='club',chance=.45,n={2,4},delay={20,72}},                   -- freed the Club's prisoners
 ['poker:p_fight']={gang='earl',chance=.35,n={2,3},delay={12,48},night=true},      -- called Big Earl a cheat
 ['butcher:f_pigs']={gang='grays',chance=.45,n={2,3},delay={10,40},night=true},    -- 'now you're on the other list'
 ['court:h_debt']={gang='court',chance=.40,n={3,4},delay={24,72}},                 -- left the court's debt unpaid
 ['lostgirl:g_visit']={gang='lures',chance=.50,n={3,5},delay={8,36},night=true},   -- 'we'll be back for the rest'
 ['lostgirl:g_trap']={gang='lures',chance=.35,n={3,5},delay={12,48},night=true},   -- 'we'll find you another way'
 ['lostgirl:g_curse']={gang='lures',chance=.30,n={3,4},delay={12,48},night=true},  -- 'we know what tower your signal comes from'
 ['vial:z_cdc']={gang='cleaners',chance=.40,n={2,4},delay={24,96}},                -- 'who else had she told?'
 ['vial:z_run']={gang='cleaners',chance=.25,n={2,3},delay={24,96}},
 ['confession:n_killer']={gang='raiders',chance=.20,n={2,3},delay={24,96}},        -- Nate joined the highway crew
 ['watchers:w_come']={gang='raiders',chance=.60,n={3,4},delay={10,30},night=true}, -- Eyes on You: refused Wren
 ['watchers:w_lead']={gang='raiders',chance=.10,n={2,3},delay={24,72},night=true}, -- paid Wren: most believed him
 ['strays:s_kept']={gang='kestrels',chance=.55,n={2,4},delay={12,48},night=true},  -- Two Strays: fed the runaways
 ['claim:c_war']={gang='claimers',chance=.60,n={3,5},delay={12,36}},               -- Squatters' Rights: refused Ferris
}
-- the missions the admin panel can start for one survivor (the gang each one can send)
D.FORCE={{st='watchers',gang='raiders'},{st='strays',gang='kestrels'},{st='claim',gang='claimers'},{st='tribute',gang='tollmen'},
 {st='informant',gang='silk'},{st='ransom',gang='rook'},{st='bookie',gang='hunters'},{st='gold',gang='carvers'},{st='hunt',gang='club'},
 {st='poker',gang='earl'},{st='butcher',gang='grays'},{st='court',gang='court'},{st='lostgirl',gang='lures'},{st='vial',gang='cleaners'},
 {st='confession',gang='raiders'}}
-- raids without a reason (user: very low chance, and days must pass between raids)
D.COOLDOWN_DAYS=5       -- default of BanditRaidCooldownDays
D.RANDOM_PCT=1          -- default of BanditRandomRaidChancePercent (% an in-game day)
D.RANDOM_FROM_DAY=7     -- never in the first week
D.RANDOM_N={2,3}
D.RANDOM_DELAY={2,12}
D.MAX_N=5;D.MAX_WAVES=5
D.RING={38,52}          -- spawn distance (tiles): outdoors, out of sight, inside the loaded map (about 52 tiles each way), they walk in
D.MIN_ANY=35            -- never this close to any survivor
D.FEMALE=30             -- % women, only in outfits the game has for women
-- health: the game's zombie health x 1.0 (stage 1) .. 1.4 (stage 5) x the strength setting (user: not too strong)
function D.HealthMult(stage,pct)
 local s=math.max(1,math.min(5,tonumber(stage) or 1))
 return (.9+.1*s)*math.max(.25,math.min(3,(tonumber(pct) or 100)/100))
end
D.RUSH=14               -- melee bandits rush in from this close
D.GUN_RANGE=20          -- armed bandits shoot from this close (while they see the survivor)
D.GAP={45,90}           -- real seconds between the waves
D.HOURS=3               -- in-game hours a raid lasts before the bandits give up
function D.Clamp(v,a,b) v=math.floor(tonumber(v) or a);if v<a then return a end;if v>b then return b end;return v end
-- the weapons of a wave: arms 'melee' / 'firearm' / 'mixed' (mixed: half and half, at least one of each from two)
function D.Arms(arms,n,rnd)
 local out={}
 for i=1,n do
  if arms=='melee' then out[i]='m' elseif arms=='firearm' then out[i]='g'
  else out[i]=(i==1 and 'g') or (i==2 and 'm') or (rnd(2)==0 and 'g' or 'm') end
 end
 return out
end
-- the chance a gunshot hits from d tiles (crouched / sneaking and running make it harder)
function D.HitChance(d,sneak,run)
 local c=.40-(math.max(0,d-3))*.02;if c<.08 then c=.08 end;if c>.40 then c=.40 end
 if sneak then c=c*.7 end;if run then c=c*.75 end
 return c
end
-- a raider counts as a hostile bandit (double kill XP) and is not a zombie for World Danger / the extra zombies
function D.Is(z) local ok,v=pcall(function() local md=z:getModData();return md and md[D.TAG]~=nil end);return ok and v==true end
do
 local okN,N=pcall(require,'PRPGE_NPCs')
 if okN and type(N)=='table' and not N.PRPGE_Raids then
  N.PRPGE_Raids=true
  local kind,isNPC=N.Kind,N.IsNPC
  if kind then N.Kind=function(z,player) if z and D.Is(z) then return 'bandit' end;return kind(z,player) end end
  if isNPC then N.IsNPC=function(z,...) if z and D.Is(z) then return true end;return isNPC(z,...) end end
 end
end
PRPGE_RaidData=D
return D
