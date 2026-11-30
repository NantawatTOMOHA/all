-- v0.10.72: world rules in the order the settings page shows them: features first, then
-- values, the XP per action last. decimal = accepts decimals; choices = named values
-- (translation keys UI_PRPGE_<choice>); needs = another feature that must be on too.
return {
-- Features (on / off).
{key="SkillTreeEnabled",group="Features",default=true,min=0,max=1000},
{key="TradersEnabled",group="Features",default=true,min=0,max=1000},
{key="MailEnabled",group="Features",default=true,min=0,max=1000},
{key="SurvivorMail",group="Features",default=3,min=1,max=4,choices={"Off","MailRare","MailNormal","MailFrequent"},needs="MailEnabled"},
-- Survivor PDA 1.0.12: live trades between online contacts (CONTACTS > TRADE)
{key="PlayerTradeEnabled",group="Features",default=true,min=0,max=1000,needs="MailEnabled"},
{key="HordesEnabled",group="Features",default=true,min=0,max=1000},
{key="WorldDangerEnabled",group="Features",default=true,min=0,max=1000,native="WorldDangerEnabled"},
{key="PrestigeEnabled",group="Features",default=true,min=0,max=1000,needs="SkillTreeEnabled"},
{key="SpecializationsEnabled",group="Features",default=true,min=0,max=1000,needs="SkillTreeEnabled"},
{key="ActionXPEnabled",group="Features",default=true,min=0,max=1000},
{key="BoxSPEnabled",group="Features",default=true,min=0,max=1000},
{key="BankEnabled",group="Features",default=true,min=0,max=1000},   -- Survivor PDA 1.0.9: the SURVIVOR.NET BANK
-- Survivor PDA 1.0.12 (Workshop report: the stock market alone off): every part of the bank on its own (shared/PRPGE_BankParts.lua)
{key="BankMarketEnabled",group="Features",default=true,min=0,max=1000,needs="BankEnabled"},
{key="BankBoxShopEnabled",group="Features",default=true,min=0,max=1000,needs="BankEnabled"},
{key="BankCasinoEnabled",group="Features",default=true,min=0,max=1000,needs="BankEnabled"},
{key="BankSlotsEnabled",group="Features",default=true,min=0,max=1000,needs="BankCasinoEnabled"},
{key="BankWheelEnabled",group="Features",default=true,min=0,max=1000,needs="BankCasinoEnabled"},
{key="BankBlackjackEnabled",group="Features",default=true,min=0,max=1000,needs="BankCasinoEnabled"},
{key="BankPachinkoEnabled",group="Features",default=true,min=0,max=1000,needs="BankCasinoEnabled"},
{key="BankRouletteEnabled",group="Features",default=true,min=0,max=1000,needs="BankCasinoEnabled"},
{key="BankPokerEnabled",group="Features",default=true,min=0,max=1000,needs="BankCasinoEnabled"},   -- 1.0.12: POKER NIGHT
{key="BankDiceEnabled",group="Features",default=true,min=0,max=1000,needs="BankCasinoEnabled"},   -- 1.0.12: LUCKY DICE
{key="BankSoulMendEnabled",group="Features",default=true,min=0,max=1000,needs="BankForgeEnabled"},
-- Survivor PDA 1.0.12: the clothing forge (MARROW WEAVING / BILE STITCHING)
{key="BankClothForgeEnabled",group="Features",default=true,min=0,max=1000,needs="BankForgeEnabled"},
{key="BankPawnEnabled",group="Features",default=true,min=0,max=1000,needs="BankEnabled"},   -- 1.0.12: the PAWN
{key="BankPawnEveryDay",group="Features",default=false,min=0,max=1000,needs="BankPawnEnabled"},   -- 1.0.12: the PAWN every day, not only on the weekend
-- v0.10.87: the admin tools on the PDA settings page (off by default, also in single player).
{key="AdminPanelEnabled",group="Features",default=false,min=0,max=1000},
-- Progression.
{key="KillXP",group="Progression",default=16,min=0,max=1000000,old={15}},   -- v0.10.100: 15 -> 16
-- Survivor PDA 1.0.12 (user): kill XP by the kind of zombie (KillXP = a walker) and the share of each danger stage (shared/PRPGE_KillXP.lua)
{key="KillXPFastShambler",group="Progression",default=22,min=0,max=1000000},
{key="KillXPSprinter",group="Progression",default=32,min=0,max=1000000},
{key="KillXPCrawler",group="Progression",default=12,min=0,max=1000000},
{key="MonsterKillXPPercent",group="Progression",default=100,min=0,max=10000},
{key="BanditRaidsEnabled",group="Features",default=true,min=0,max=1000,needs="MailEnabled"},   -- 1.0.12: bandit attacks (PRPGE_RaidServer)
{key="BanditRaidChancePercent",group="Features",default=100,min=0,max=300},
{key="BanditRaidStrengthPercent",group="Features",default=100,min=25,max=400},
{key="BanditRaidCooldownDays",group="Features",default=5,min=0,max=60},   -- 1.0.12: days between bandit attacks
{key="BanditRandomRaidChancePercent",group="Features",default=1,min=0,max=100},   -- 1.0.12: attacks without a reason (% a day)   -- 1.0.12: monster mods (shared/PRPGE_MonsterMods.lua)
{key="DangerKillXP1",group="Progression",default=100,min=0,max=10000},
{key="DangerKillXP2",group="Progression",default=125,min=0,max=10000},
{key="DangerKillXP3",group="Progression",default=150,min=0,max=10000},
{key="DangerKillXP4",group="Progression",default=200,min=0,max=10000},
{key="DangerKillXP5",group="Progression",default=300,min=0,max=10000},
-- Survivor PDA 1.0.6: the share of a kill's XP a companion's kill gives its owner (Companion Dogs, other companion mods).
{key="CompanionKillXP",group="Progression",default=50,min=0,max=100},
-- Survivor PDA 1.0.9: what a player's next survivor keeps after a death (server/PRPGE_KeepProgressServer.lua)
{key="KeepProgressOnDeath",group="Progression",default=1,min=1,max=3,choices={"KeepOff","KeepPoints","KeepAll"}},
{key="BankKeepOnDeath",group="Progression",default=false,min=0,max=1000,needs="BankEnabled"},   -- 1.0.12 (user): the next survivor keeps the bank account
{key="BoxSPCost",group="Progression",default=1,min=1,max=1000},
-- Survivor PDA 1.0.12 (Workshop report): Mystery Boxes for skill points only once a trader is unlocked
{key="BoxSPNeedsTrader",group="Progression",default=true,needs="BoxSPEnabled"},
-- Survivor PDA 1.0.12: the EVENT TICKETS (server/PRPGE_DropEventsServer.lua): how rare, how they share it, how long, how strong
{key="TicketDropPercent",group="Progression",default=0.05,min=0,max=100,decimal=true},
{key="TicketMinutes",group="Progression",default=15,min=1,max=1440},
{key="TicketWeightXPEvent",group="Progression",default=1,min=0,max=100},
{key="TicketWeightBox",group="Progression",default=1,min=0,max=100},
{key="TicketWeightBlood",group="Progression",default=1,min=0,max=100},
{key="TicketWeightSoul",group="Progression",default=1,min=0,max=100},
{key="TicketWeightMoney",group="Progression",default=1,min=0,max=100},
{key="TicketXPMult",group="Progression",default=2,min=1.1,max=10,decimal=true},
{key="TicketBoxChance",group="Progression",default=6,min=0.5,max=100,decimal=true},
{key="TicketBloodChance",group="Progression",default=25,min=0.5,max=100,decimal=true},
{key="TicketSoulChance",group="Progression",default=25,min=0.5,max=100,decimal=true},
{key="TicketMoneyMult",group="Progression",default=2,min=1.1,max=10,decimal=true},
-- Survivor PDA 1.0.12: the Evil Marrow / Evil Bile tickets (the clothing forge)
{key="TicketWeightMarrow",group="Progression",default=1,min=0,max=100},
{key="TicketWeightBile",group="Progression",default=1,min=0,max=100},
{key="TicketMarrowChance",group="Progression",default=25,min=0.5,max=100,decimal=true},
{key="TicketBileChance",group="Progression",default=25,min=0.5,max=100,decimal=true},
-- v0.10.87: session length (XP each level needs) and node power (every node effect x1..x5).
{key="SessionPace",group="Progression",default=1,min=1,max=3,choices={"PaceLong","PaceBalanced","PaceFast"}},
{key="NodePowerScale",group="Progression",default=2,min=1,max=4,choices={"PowerX05","PowerX1","PowerX2","PowerX3"}},   -- 1.0.0: x0.5 / x1 / x2 / x3 (a new key: old NodePower indices are not read)
-- Traders.
{key="TraderPriceMult",group="Traders",default=1,min=0.1,max=10,decimal=true},
{key="TraderPayMult",group="Traders",default=1,min=0.1,max=10,decimal=true},
-- Job size: set before the game (sandbox) only, not in the in-game window (panel=false).
{key="TraderJobSizeMult",group="Traders",default=1,min=0.1,max=10,decimal=true,panel=false},
{key="TraderRewardMult",group="Traders",default=1,min=0,max=10,decimal=true},
-- Survivor PDA 1.0.9: the SURVIVOR.NET BANK (server/PRPGE_BankServer.lua)
{key="BankFeePercent",group="Traders",default=2,min=0,max=50,decimal=true},
{key="BankInterestPercent",group="Traders",default=0.2,min=0,max=10,decimal=true},
{key="BankBoxPrice",group="Traders",default=300,min=0,max=10000000},
{key="BankSlotMaxBet",group="Traders",default=10000,min=0,max=100000},
{key="BankAccountFee",group="Traders",default=100,min=0,max=1000000},
{key="BankBoxNormal",group="Traders",default=150,min=0,max=10000000,old={100},oldWith={'BankBoxNormal','BankBoxRare','BankBoxLegendary'}},
{key="BankBoxRare",group="Traders",default=400,min=0,max=10000000,old={250},oldWith={'BankBoxNormal','BankBoxRare','BankBoxLegendary'}},
{key="BankBoxLegendary",group="Traders",default=900,min=0,max=10000000,old={500},oldWith={'BankBoxNormal','BankBoxRare','BankBoxLegendary'}},
{key="BankPayD",group="Traders",default=250,min=0,max=10000},
{key="BankPayR",group="Traders",default=120,min=0,max=10000},
{key="BankPayB",group="Traders",default=80,min=0,max=10000},
{key="BankPayW",group="Traders",default=50,min=0,max=10000},
{key="BankPayG",group="Traders",default=25,min=0,max=10000},
{key="BankPayL",group="Traders",default=12,min=0,max=10000},
{key="BankPayC",group="Traders",default=6,min=0,max=10000},
{key="BankPayCC",group="Traders",default=3,min=0,max=10000},
{key="BankPayDD",group="Traders",default=10,min=0,max=10000},
{key="BankPayD1",group="Traders",default=1,min=0,max=10000},
{key="BankJackpotSeed",group="Traders",default=1000,min=0,max=250000},
{key="BankJackpotCut",group="Traders",default=3,min=0,max=20,decimal=true},
-- Survivor PDA 1.0.10: transfers between survivors (multiplayer)
{key="BankTransferEnabled",group="Traders",default=true,min=0,max=1000},
{key="BankTransferFeePercent",group="Traders",default=1,min=0,max=50,decimal=true},
{key="BankTransferFeeMin",group="Traders",default=1,min=0,max=1000000},
{key="BankTransferMax",group="Traders",default=0,min=0,max=1000000000},
-- Survivor PDA 1.0.11: the SURVIVOR CASINO games (price 0 / maximum 0 = that game is closed)
{key="BankWheelPrice",group="Traders",default=300,min=0,max=1000000},
{key="BankWheelCooldown",group="Traders",default=60,min=0,max=10080},
{key="BankWheelSkipPrice",group="Traders",default=100,min=0,max=1000000},
{key="BankBJMin",group="Traders",default=10,min=1,max=1000000},
{key="BankBJMax",group="Traders",default=500,min=0,max=1000000},
-- Survivor PDA 1.0.12: the FORGE of the bank (Bank > FORGE)
{key="BankForgeEnabled",group="Traders",default=true},
{key="BankForgeBreak",group="Traders",default=true},
{key="BankForgePricePercent",group="Traders",default=100,min=0,max=1000},
{key="BankForgeBloodPercent",group="Traders",default=100,min=0,max=1000},
-- Survivor PDA 1.0.12: SOUL MENDING at the forge (100 = the listed money / Evil Souls)
{key="BankMendPricePercent",group="Traders",default=100,min=0,max=1000},
{key="BankMendSoulPercent",group="Traders",default=100,min=0,max=1000},
-- Survivor PDA 1.0.12: the clothing forge (100 = the listed money / Evil Marrow / Evil Bile)
{key="BankWeavePricePercent",group="Traders",default=100,min=0,max=1000},
{key="BankWeaveMarrowPercent",group="Traders",default=100,min=0,max=1000},
{key="BankStitchPricePercent",group="Traders",default=100,min=0,max=1000},
{key="BankStitchBilePercent",group="Traders",default=100,min=0,max=1000},
-- Survivor PDA 1.0.12: the PAWN (100 = his rolled prices; the most one survivor gets a weekend, 0 = no limit)
{key="BankPawnPricePercent",group="Traders",default=100,min=0,max=1000},
{key="BankPawnWeekCap",group="Traders",default=150000,min=0,max=10000000},
{key="BankPawnPlayerCap",group="Traders",default=5000,min=0,max=10000000},   -- 2026-11-05: what one survivor can sell him a weekend
-- the MARKETPLACE listing fee (user: by the weight of the item): a fixed part + a price per weight unit
{key="BankPawnListFee",group="Traders",default=5,min=0,max=1000000},
{key="BankPawnListFeeKg",group="Traders",default=10,min=0,max=1000000},
-- Survivor PDA 1.0.12: the courier fee of live trades (free near each other)
{key="TradeFeeBase",group="Traders",default=5,min=0,max=1000000},
{key="TradeFeeKg",group="Traders",default=10,min=0,max=1000000},
{key="TradeFeeMoneyPercent",group="Traders",default=5,min=0,max=100},
{key="TradeFreeTiles",group="Traders",default=40,min=0,max=100000},
-- Survivor PDA 1.0.12: PACHINKO of the casino (a stake per ball; 0 = the machine is closed)
{key="BankPachiMin",group="Traders",default=10,min=1,max=1000000},
{key="BankPachiMax",group="Traders",default=500,min=0,max=1000000},
-- Survivor PDA 1.0.12: ROULETTE rooms of the casino (a survivor's chips in one round; 0 = the tables are closed)
{key="BankRouletteMin",group="Traders",default=10,min=1,max=1000000},
{key="BankRouletteMax",group="Traders",default=5000,min=0,max=10000000},
{key="BankRouletteMaxPlayers",group="Traders",default=8,min=1,max=10},
{key="BankRouletteBetSeconds",group="Traders",default=30,min=10,max=300},
-- Survivor PDA 1.0.12: POKER NIGHT tables (No-Limit Texas Hold'em between survivors)
{key="BankPokerBigBlind",group="Traders",default=20,min=2,max=1000000},
{key="BankPokerMinBuy",group="Traders",default=400,min=1,max=100000000},
{key="BankPokerMaxBuy",group="Traders",default=4000,min=1,max=100000000},
{key="BankPokerMaxPlayers",group="Traders",default=6,min=2,max=8},
{key="BankPokerTurnSeconds",group="Traders",default=30,min=10,max=120},
-- Survivor PDA 1.0.12: LUCKY DICE tables (Liar's Dice between survivors)
{key="BankDiceMinStake",group="Traders",default=50,min=1,max=100000000},
{key="BankDiceMaxStake",group="Traders",default=5000,min=1,max=100000000},
{key="BankDiceMaxPlayers",group="Traders",default=6,min=2,max=6},
{key="BankDiceTurnSeconds",group="Traders",default=20,min=10,max=120},
-- A-Life contracts (only while Project A-Life is active)
{key="ALifeJobsEnabled",group="Traders",default=true,min=0,max=1000},
{key="ALifeJobsFrequency",group="Traders",default=2,min=0,max=3},
{key="ALifeJobsReward",group="Traders",default=100,min=25,max=300},
-- Hordes.
{key="HordeRaidChancePercent",group="Hordes",default=0.10,min=0,max=100,decimal=true,native="HordeRaidChancePercent",old={0.2,0.17}},   -- 1.0.0: 0.10 (worlds made with 0.17 or 0.2 get it)
{key="HordeRaidSize",group="Hordes",default=100,min=1,max=5000,native="HordeRaidSize",old={300,1000}},
{key="HordeRaidDurationHours",group="Hordes",default=1,min=0.5,max=72,decimal=true,native="HordeRaidDurationHours",old={2}},
{key="HordeRaidCooldownHours",group="Hordes",default=18,min=0,max=720,native="HordeRaidCooldownHours",old={24}},   -- v0.10.100
-- World danger.
-- v0.10.92: on top of every stage value (2 = Normal). v0.10.93: 6 = Custom - only then the detailed values below
-- (custom=true, shown only while Custom is chosen) are used, exactly as set.
{key="WorldDangerDifficulty",group="Danger",default=2,min=1,max=6,choices={"DangerEasy","DangerNormal","DangerHard","DangerVeryHard","DangerInsane","DangerCustom"}},
{key="WorldDangerForcedStage",group="Danger",default=0,min=0,max=5},
-- v0.10.94: the danger stage sets the zombie rules, their damage and the infection of their wounds.
{key="DangerZombieRules",group="Danger",default=true,min=0,max=1000},
-- Survivor PDA 1.0.5: off = the world keeps its own respawn (the danger stage still sets the other zombie rules).
{key="DangerZombieRespawn",group="Danger",default=true,min=0,max=1000,needs="DangerZombieRules"},
-- Survivor PDA 1.0.5: off = the world keeps its own infection rules (the danger stage still sets the other zombie rules).
{key="DangerZombieInfection",group="Danger",default=true,min=0,max=1000,needs="DangerZombieRules"},
{key="DangerZombieSenses",group="Danger",default=true,min=0,max=1000,needs="DangerZombieRules"},   -- 1.0.12 (Workshop request)
-- Survivor PDA 1.0.6: off = zombies keep the world's own speed (the danger stage still sets their health).
{key="DangerZombieSpeed",group="Danger",default=true,min=0,max=1000},
{key="WorldDangerDaysPerStage",group="Danger",default=30,min=1,max=365,native="WorldDangerDaysPerStage",custom=true},
{key="WorldDangerS1Slow",group="Danger",default=80,min=0,max=100,native="WorldDangerS1Slow",custom=true,old={30}},
{key="WorldDangerS1Fast",group="Danger",default=20,min=0,max=100,native="WorldDangerS1Fast",custom=true,old={70}},
{key="WorldDangerS1Sprint",group="Danger",default=0,min=0,max=100,native="WorldDangerS1Sprint",custom=true,old={0}},
{key="WorldDangerS1HealthPercent",group="Danger",default=90,min=10,max=1000,native="WorldDangerS1HealthPercent",custom=true,old={100}},
{key="WorldDangerS1RaidMultiplier",group="Danger",default=0.5,min=0.1,max=10,decimal=true,native="WorldDangerS1RaidMultiplier",custom=true,old={1,0.5}},
{key="WorldDangerS1PopulationPercent",group="Danger",default=100,min=0,max=1000,custom=true,old={60}},
{key="WorldDangerS1DamagePercent",group="Danger",default=70,min=10,max=500,custom=true},
{key="WorldDangerS1ScratchInfect",group="Danger",default=3,min=0,max=100,custom=true},
{key="WorldDangerS1LacerationInfect",group="Danger",default=15,min=0,max=100,custom=true},
{key="WorldDangerS1BiteInfect",group="Danger",default=85,min=0,max=100,custom=true},
{key="WorldDangerS2Slow",group="Danger",default=60,min=0,max=100,native="WorldDangerS2Slow",custom=true,old={20}},
{key="WorldDangerS2Fast",group="Danger",default=40,min=0,max=100,native="WorldDangerS2Fast",custom=true,old={80}},
{key="WorldDangerS2Sprint",group="Danger",default=0,min=0,max=100,native="WorldDangerS2Sprint",custom=true,old={0}},
{key="WorldDangerS2HealthPercent",group="Danger",default=100,min=10,max=1000,native="WorldDangerS2HealthPercent",custom=true,old={110}},
{key="WorldDangerS2RaidMultiplier",group="Danger",default=1,min=0.1,max=10,decimal=true,native="WorldDangerS2RaidMultiplier",custom=true,old={2,1}},
{key="WorldDangerS2PopulationPercent",group="Danger",default=130,min=0,max=1000,custom=true,old={85}},
{key="WorldDangerS2DamagePercent",group="Danger",default=100,min=10,max=500,custom=true},
{key="WorldDangerS2ScratchInfect",group="Danger",default=5,min=0,max=100,custom=true},
{key="WorldDangerS2LacerationInfect",group="Danger",default=20,min=0,max=100,custom=true},
{key="WorldDangerS2BiteInfect",group="Danger",default=95,min=0,max=100,custom=true},
{key="WorldDangerS3Slow",group="Danger",default=40,min=0,max=100,native="WorldDangerS3Slow",custom=true,old={10}},
{key="WorldDangerS3Fast",group="Danger",default=57,min=0,max=100,native="WorldDangerS3Fast",custom=true,old={89}},
{key="WorldDangerS3Sprint",group="Danger",default=3,min=0,max=100,native="WorldDangerS3Sprint",custom=true,old={1}},
{key="WorldDangerS3HealthPercent",group="Danger",default=115,min=10,max=1000,native="WorldDangerS3HealthPercent",custom=true,old={120}},
{key="WorldDangerS3RaidMultiplier",group="Danger",default=1.25,min=0.1,max=10,decimal=true,native="WorldDangerS3RaidMultiplier",custom=true,old={3,1.5}},
{key="WorldDangerS3PopulationPercent",group="Danger",default=170,min=0,max=1000,custom=true,old={110}},
{key="WorldDangerS3DamagePercent",group="Danger",default=115,min=10,max=500,custom=true},
{key="WorldDangerS3ScratchInfect",group="Danger",default=7,min=0,max=100,custom=true},
{key="WorldDangerS3LacerationInfect",group="Danger",default=25,min=0,max=100,custom=true},
{key="WorldDangerS3BiteInfect",group="Danger",default=100,min=0,max=100,custom=true},
{key="WorldDangerS4Slow",group="Danger",default=25,min=0,max=100,native="WorldDangerS4Slow",custom=true,old={0}},
{key="WorldDangerS4Fast",group="Danger",default=68,min=0,max=100,native="WorldDangerS4Fast",custom=true,old={95}},
{key="WorldDangerS4Sprint",group="Danger",default=7,min=0,max=100,native="WorldDangerS4Sprint",custom=true,old={5}},
{key="WorldDangerS4HealthPercent",group="Danger",default=130,min=10,max=1000,native="WorldDangerS4HealthPercent",custom=true,old={130}},
{key="WorldDangerS4RaidMultiplier",group="Danger",default=1.5,min=0.1,max=10,decimal=true,native="WorldDangerS4RaidMultiplier",custom=true,old={4,2}},
{key="WorldDangerS4PopulationPercent",group="Danger",default=215,min=0,max=1000,custom=true,old={140}},
{key="WorldDangerS4DamagePercent",group="Danger",default=130,min=10,max=500,custom=true},
{key="WorldDangerS4ScratchInfect",group="Danger",default=10,min=0,max=100,custom=true},
{key="WorldDangerS4LacerationInfect",group="Danger",default=30,min=0,max=100,custom=true},
{key="WorldDangerS4BiteInfect",group="Danger",default=100,min=0,max=100,custom=true},
{key="WorldDangerS5Slow",group="Danger",default=15,min=0,max=100,native="WorldDangerS5Slow",custom=true,old={0}},
{key="WorldDangerS5Fast",group="Danger",default=73,min=0,max=100,native="WorldDangerS5Fast",custom=true,old={90}},
{key="WorldDangerS5Sprint",group="Danger",default=12,min=0,max=100,native="WorldDangerS5Sprint",custom=true,old={10}},
{key="WorldDangerS5HealthPercent",group="Danger",default=150,min=10,max=1000,native="WorldDangerS5HealthPercent",custom=true,old={150}},
{key="WorldDangerS5RaidMultiplier",group="Danger",default=2,min=0.1,max=10,decimal=true,native="WorldDangerS5RaidMultiplier",custom=true,old={5,2.5}},
{key="WorldDangerS5PopulationPercent",group="Danger",default=275,min=0,max=1000,custom=true,old={180}},
{key="WorldDangerS5DamagePercent",group="Danger",default=150,min=10,max=500,custom=true},
{key="WorldDangerS5ScratchInfect",group="Danger",default=15,min=0,max=100,custom=true},
{key="WorldDangerS5LacerationInfect",group="Danger",default=40,min=0,max=100,custom=true},
{key="WorldDangerS5BiteInfect",group="Danger",default=100,min=0,max=100,custom=true},
-- v0.10.49: PDA access for players (admins always keep access).
{key="PDAEnabled",group="PDA",default=true,min=0,max=1000},
{key="PDATabHome",group="PDA",default=true,min=0,max=1000},
{key="PDATabTree",group="PDA",default=true,min=0,max=1000},
{key="PDATabDanger",group="PDA",default=true,min=0,max=1000},
{key="PDATabOps",group="PDA",default=true,min=0,max=1000},
{key="PDATabTraders",group="PDA",default=true,min=0,max=1000},
{key="PDATabContacts",group="PDA",default=true,min=0,max=1000},
{key="PDATabSettings",group="PDA",default=true,min=0,max=1000},
-- XP per action (0 = none).
{key="BandageXP",group="Medical",default=1,min=0,max=1000,decimal=true},
{key="BandageOtherXP",group="Medical",default=2,min=0,max=1000,decimal=true},
{key="BurnXP",group="Medical",default=1,min=0,max=1000,decimal=true},
{key="BurnOtherXP",group="Medical",default=2,min=0,max=1000,decimal=true},
{key="GlassXP",group="Medical",default=3,min=0,max=1000,decimal=true},
{key="GlassOtherXP",group="Medical",default=5,min=0,max=1000,decimal=true},
{key="BulletXP",group="Medical",default=5,min=0,max=1000,decimal=true},
{key="BulletOtherXP",group="Medical",default=8,min=0,max=1000,decimal=true},
{key="StitchXP",group="Medical",default=3,min=0,max=1000,decimal=true},
{key="StitchOtherXP",group="Medical",default=5,min=0,max=1000,decimal=true},
{key="SplintXP",group="Medical",default=5,min=0,max=1000,decimal=true},
{key="SplintOtherXP",group="Medical",default=8,min=0,max=1000,decimal=true},
{key="PartRepairXP",group="Work",default=2,min=0,max=1000,decimal=true},
{key="EngineRepairXP",group="Work",default=5,min=0,max=1000,decimal=true},
{key="GeneratorRepairXP",group="Work",default=3,min=0,max=1000,decimal=true},
{key="UninstallXP",group="Work",default=1,min=0,max=1000,decimal=true},
{key="CraftXP",group="Production",default=1,min=0,max=1000,decimal=true},
{key="AdvancedCraftXP",group="Production",default=3,min=0,max=1000,decimal=true},
{key="TreeXP",group="Production",default=3,min=0,max=1000,decimal=true},
{key="SowXP",group="Production",default=1,min=0,max=1000,decimal=true},
{key="WaterXP",group="Production",default=1,min=0,max=1000,decimal=true},
{key="FertilizeXP",group="Production",default=1,min=0,max=1000,decimal=true},
{key="CureCropXP",group="Production",default=2,min=0,max=1000,decimal=true},
{key="HarvestXP",group="Production",default=5,min=0,max=1000,decimal=true},
{key="ForageXP",group="Production",default=1,min=0,max=1000,decimal=true},
{key="FishXP",group="Production",default=3,min=0,max=1000,decimal=true},
{key="TrapXP",group="Production",default=3,min=0,max=1000,decimal=true},
{key="MealXP",group="Production",default=1,min=0,max=1000,decimal=true},
{key="HeartyMealXP",group="Production",default=2,min=0,max=1000,decimal=true},
{key="CookingRecipeXP",group="Production",default=2,min=0,max=1000,decimal=true}
}
