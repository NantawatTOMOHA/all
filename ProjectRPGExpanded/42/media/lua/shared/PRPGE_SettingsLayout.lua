-- Survivor PDA 1.0.12 (user: "a better distribution of the config ... the important options come in the top and the more
-- detailed customizations go down ... ON/OFF functionalities together with their options"): the ORDER every settings view
-- shows the world settings in - the server settings window (client/PRPGE_SettingsPanel.lua), the admin panel's Settings
-- section and the sandbox pages (tools/parts_1_0_12/cfglayout_112.py re-sorts sandbox-options.txt by this file). Ten
-- sections, the most important first; in each one its ON / OFF switch and the main values, then MORE OPTIONS: the detailed
-- tuning. shared/PRPGE_SettingsData.lua keeps the settings themselves (keys, defaults, limits, needs); a setting missing
-- here is shown at the end of its old group's section (L.FALLBACK), never lost.
local L={}
L.SECTIONS={
 {id='Leveling',page='PRPGE_Progression',key='CfgSecLeveling',fb='LEVELING',icon='XP',
  main={'SkillTreeEnabled','SessionPace','NodePowerScale','KillXP','KillXPFastShambler','KillXPSprinter','KillXPCrawler','MonsterKillXPPercent','PrestigeEnabled','SpecializationsEnabled','KeepProgressOnDeath','BankKeepOnDeath','BoxSPEnabled','BoxSPCost','BoxSPNeedsTrader'},
  more={'CompanionKillXP','DangerKillXP1','DangerKillXP2','DangerKillXP3','DangerKillXP4','DangerKillXP5'}},
 {id='Danger',page='PRPGE_Hordes',key='CfgSecDanger',fb='WORLD DANGER',icon='Danger',
  main={'WorldDangerEnabled','WorldDangerDifficulty','WorldDangerForcedStage','DangerZombieRules','DangerZombieRespawn','DangerZombieInfection','DangerZombieSenses','DangerZombieSpeed',
   'HordesEnabled','HordeRaidChancePercent','HordeRaidSize','HordeRaidDurationHours','HordeRaidCooldownHours'},
  more={},custom=true},   -- (the custom danger values: days per stage and the five stages, in their data order)
 {id='Traders',page='PRPGE_Traders',key='CfgSecTraders',fb='TRADERS & MISSIONS',icon='Trader',
  main={'TradersEnabled','TraderPriceMult','TraderPayMult','TraderRewardMult','ALifeJobsEnabled','ALifeJobsFrequency','ALifeJobsReward'},
  more={'TraderJobSizeMult'}},
 {id='Mail',page='PRPGE_Mail',key='CfgSecMail',fb='MAIL & TRADES',icon='Mail',
  main={'MailEnabled','SurvivorMail','PlayerTradeEnabled','TradeFreeTiles'},
  more={'TradeFeeBase','TradeFeeKg','TradeFeeMoneyPercent'}},
 {id='Missions',page='PRPGE_Missions',key='CfgSecMissions',fb='MISSIONS',icon='Kills',   -- 1.0.12 (user): the missions' own options (bandit attacks)
  main={'BanditRaidsEnabled','BanditRaidChancePercent','BanditRaidStrengthPercent','BanditRaidCooldownDays','BanditRandomRaidChancePercent'},
  more={}},
 {id='Bank',page='PRPGE_Bank',key='CfgSecBank',fb='BANK',icon='Bank',
  main={'BankEnabled','BankAccountFee','BankFeePercent','BankInterestPercent','BankMarketEnabled','BankBoxShopEnabled','BankBoxNormal','BankBoxRare','BankBoxLegendary',
   'BankTransferEnabled','BankPawnEnabled','BankPawnEveryDay','BankPawnWeekCap','BankPawnPlayerCap'},
  more={'BankBoxPrice','BankTransferFeePercent','BankTransferFeeMin','BankTransferMax','BankPawnPricePercent','BankPawnListFee','BankPawnListFeeKg'}},
 {id='Casino',page='PRPGE_Casino',key='CfgSecCasino',fb='CASINO',icon='Slots',
  main={'BankCasinoEnabled','BankSlotsEnabled','BankSlotMaxBet','BankWheelEnabled','BankWheelPrice','BankWheelCooldown','BankBlackjackEnabled','BankPachinkoEnabled','BankRouletteEnabled','BankPokerEnabled','BankPokerBigBlind','BankDiceEnabled'},
  more={'BankJackpotSeed','BankJackpotCut','BankWheelSkipPrice','BankBJMin','BankBJMax','BankPachiMin','BankPachiMax','BankRouletteMin','BankRouletteMax','BankRouletteMaxPlayers',
   'BankRouletteBetSeconds','BankPokerMinBuy','BankPokerMaxBuy','BankPokerMaxPlayers','BankPokerTurnSeconds','BankDiceMinStake','BankDiceMaxStake','BankDiceMaxPlayers','BankDiceTurnSeconds','BankPayD','BankPayR','BankPayB','BankPayW','BankPayG','BankPayL','BankPayC','BankPayCC','BankPayDD','BankPayD1'}},
 {id='Forge',page='PRPGE_Forge',key='CfgSecForge',fb='FORGE',icon='Forge',
  main={'BankForgeEnabled','BankForgeBreak','BankSoulMendEnabled','BankClothForgeEnabled'},
  more={'BankForgePricePercent','BankForgeBloodPercent','BankMendPricePercent','BankMendSoulPercent','BankWeavePricePercent','BankWeaveMarrowPercent','BankStitchPricePercent','BankStitchBilePercent'}},
 {id='Events',page='PRPGE_Events',key='CfgSecEvents',fb='EVENTS & TICKETS',icon='CZStar',
  main={'TicketDropPercent','TicketMinutes'},
  more={'TicketWeightXPEvent','TicketWeightBox','TicketWeightBlood','TicketWeightSoul','TicketWeightMarrow','TicketWeightBile','TicketWeightMoney',
   'TicketXPMult','TicketBoxChance','TicketBloodChance','TicketSoulChance','TicketMarrowChance','TicketBileChance','TicketMoneyMult'}},
 {id='PDA',page='PRPGE_PDA',key='CfgSecPDA',fb='PDA & ADMIN',icon='Server',
  main={'AdminPanelEnabled','PDAEnabled','PDAMode','PDAStartWithPDA','PDAKeepOnDeath','PDABatteryMinutes'},
  more={'PDATabHome','PDATabTree','PDATabDanger','PDATabOps','PDATabTraders','PDATabContacts','PDATabSettings'}},
 {id='ActionXP',page='PRPGE_ActionXP',key='CfgSecActionXP',fb='XP PER ACTION',icon='SP',
  main={'ActionXPEnabled'},
  more={'BandageXP','BandageOtherXP','BurnXP','BurnOtherXP','GlassXP','GlassOtherXP','BulletXP','BulletOtherXP','StitchXP','StitchOtherXP','SplintXP','SplintOtherXP',
   'PartRepairXP','EngineRepairXP','GeneratorRepairXP','UninstallXP',
   'CraftXP','AdvancedCraftXP','TreeXP','SowXP','WaterXP','FertilizeXP','CureCropXP','HarvestXP','ForageXP','FishXP','TrapXP','MealXP','HeartyMealXP','CookingRecipeXP'}},
}
-- a setting not listed above goes to the section of its old group
L.FALLBACK={Features='Leveling',Progression='Leveling',Traders='Traders',Hordes='Danger',Danger='Danger',PDA='PDA',Medical='ActionXP',Work='ActionXP',Production='ActionXP'}
L.BY_ID={};L.OF={};L.RANK={}
for si,s in ipairs(L.SECTIONS) do
 L.BY_ID[s.id]=s
 for i,k in ipairs(s.main) do L.OF[k]=s.id;L.RANK[k]=si*1000+i end
 for i,k in ipairs(s.more) do L.OF[k]=s.id;L.RANK[k]=si*1000+500+i end
end
function L.Ids() local out={};for _,s in ipairs(L.SECTIONS) do out[#out+1]=s.id end;return out end
-- the section of a setting (its old group's when it is not listed)
function L.SectionOf(d) if type(d)~='table' then return nil end;return L.OF[d.key] or L.FALLBACK[d.group] or 'Leveling' end
-- the rows of a section, in order: {d=def} for the main settings, {head='more'} once, then the detailed ones.
-- defs = the settings (PRPGE_Settings.DEFS); keep(d) = whether a setting is shown (panel, custom danger ...)
function L.Rows(id,defs,keep)
 local s=L.BY_ID[id];if not s then return {} end
 local by={};for _,d in ipairs(defs or {}) do by[d.key]=d end
 local main,more,seen={},{},{}
 local function add(list,k) local d=by[k];if d and not seen[k] and (not keep or keep(d)) then seen[k]=true;list[#list+1]={d=d} end end
 for _,k in ipairs(s.main) do add(main,k) end
 for _,k in ipairs(s.more) do add(more,k) end
 -- the settings of this section not listed (a later part's): more, in their data order; the custom danger stages too
 for _,d in ipairs(defs or {}) do if not seen[d.key] and L.SectionOf(d)==id and (not keep or keep(d)) then seen[d.key]=true;more[#more+1]={d=d} end end
 local out={};for _,r in ipairs(main) do out[#out+1]=r end
 if #more>0 then out[#out+1]={head='more'};for _,r in ipairs(more) do out[#out+1]=r end end
 return out
end
-- the settings of a section (the defaults key of a window resets these)
function L.Keys(id,defs) local out={};for _,r in ipairs(L.Rows(id,defs)) do if r.d then out[#out+1]=r.d end end;return out end
PRPGE_SettingsLayout=L
return L
