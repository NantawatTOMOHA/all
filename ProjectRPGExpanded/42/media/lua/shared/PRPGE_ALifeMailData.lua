-- Survivor PDA 1.0.5: mail from the people of Project A-Life (used only while that mod is active).
-- GROUP: A-Life's faction bloc -> the kind of people writing (texts per group). COUNT: text variants per kind.
-- Texts: UI_PRPGE_AL_<kind>_<group>_<n>_S / _B for intro and news, UI_PRPGE_AL_<kind>_<n>_S / _B for the others;
-- fields [NAME] (who writes), [GROUP] (their faction), [DEAD] (the one who died), [OTHER] (a hostile crew).
-- TRICKS: delivery missions of a crew posing as a friendly group ([FROM], [GROUP] the mask, [REAL] the crew):
-- texts UI_PRPGE_Story_<id>_..., started only by PRPGE_ALifeMailServer (manual = never by the mission schedule).
local D={}
D.GROUP={law='law',military='military',elite='military',rescue='rescue',family='family',federation='family',
 worker='worker',civilian='civilian',crime='outlaw',club='outlaw',gang='outlaw',raider='outlaw',prison='outlaw'}
D.GROUPS={'law','military','rescue','family','worker','civilian','outlaw'}
D.COUNT={intro=2,news=3,loss=4,blame=3,warn=4,threat=3}
D.PER_GROUP={intro=true,news=true}
D.TRICKS={'alife_trick_food','alife_trick_meds','alife_trick_ammo'}
local function trick(item,n)
 return {start='s1',from='[FROM]',timeout='timeout',weight=0,manual=true,steps={
  s1={wait=24,opts={{to='t_sent',delay=3},{to='t_no',delay=4}},need={[1]={{t=item,n=n}}},deliver=true},
  t_sent={finish='failed'},
  t_no={finish='done'},
  timeout={finish='done',silent=true},
 }}
end
D.STORIES={alife_trick_food=trick('Base.TinnedBeans',3),alife_trick_meds=trick('Base.Bandage',4),alife_trick_ammo=trick('Base.Bullets9mmBox',1)}
-- demands: a crew (outlaw groups) wants a tribute. Paid: a truce with that faction (no threats, demands or tricks from
-- it for a while). Refused or not answered: the hooks of PRPGE_ALifeMailServer act in A-Life - that faction's standing
-- drops (careful: hostile for a day; neutral: hostile) and A-Life's own raid warning is sent (its scouts come; a full
-- raid only when A-Life's rules allow one). Texts [FROM] (the crew member), [GROUP] (the crew).
D.DEMANDS={'alife_demand_food','alife_demand_meds','alife_demand_ammo'}
local function demand(item,n)
 return {start='s1',from='[FROM]',timeout='timeout',weight=0,manual=true,steps={
  s1={wait=18,crit=true,opts={{to='d_paid',delay=2},{to='d_refused',delay=1}},need={[1]={{t=item,n=n}}},deliver=true},
  d_paid={finish='done',hook='alife_paid'},
  d_refused={finish='failed',hook='alife_refused'},
  timeout={finish='failed',hook='alife_refused'},
 }}
end
D.STORIES.alife_demand_food=demand('Base.TinnedSoup',4)
D.STORIES.alife_demand_meds=demand('Base.Pills',2)
D.STORIES.alife_demand_ammo=demand('Base.ShotgunShellsBox',1)
-- help requests: a friendly or neutral faction the player knows asks for supplies. Sent: A-Life's own good deed
-- (personal reputation and that faction's standing, 'answered_call'). Refused or not answered: they are let down
-- (personal reputation, 'party_fail'); after S.SNUBS refusals that faction stops asking for a while.
D.HELPS={'alife_help_food','alife_help_meds','alife_help_tools'}
local function help(item,n)
 return {start='s1',from='[FROM]',timeout='timeout',weight=0,manual=true,steps={
  s1={wait=24,opts={{to='h_sent',delay=3},{to='h_no',delay=2}},need={[1]={{t=item,n=n}}},deliver=true},
  h_sent={finish='done',hook='alife_helped'},
  h_no={finish='failed',hook='alife_snubbed'},
  timeout={finish='failed',hook='alife_snubbed'},
 }}
end
D.STORIES.alife_help_food=help('Base.CannedCorn',3)
D.STORIES.alife_help_meds=help('Base.Disinfectant',1)
D.STORIES.alife_help_tools=help('Base.NailsBox',1)
-- the Operations page lists every A-Life mission (demands, help requests and tricks, which pose as help) under FACTIONS
function D.IsFaction(st) return tostring(st or ''):sub(1,6)=='alife_' end
-- the missions join the mission engine's list (they never start by themselves: manual)
local ok,SD=pcall(require,'PRPGE_StoryData')
if ok and type(SD)=='table' and type(SD.STORIES)=='table' then for id,st in pairs(D.STORIES) do SD.STORIES[id]=st end end
PRPGE_ALifeMailData=D
return D
