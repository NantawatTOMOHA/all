-- v0.10.57/58: SURVIVOR.NET traders (PDA "Traders" and "Operations" tabs). Data only.
-- One trader per class, each with her or his own business and personality. They
-- exist only on the PDA (radio contacts). A trader is unlocked by her node in the
-- skill tree (1 SP), placed after the class's mixed node of the first ring.
-- v0.10.58: relationship -100..100 (starts at 0) in six levels; traders like or
-- dislike each other; stock restocks every 3 in-game days (5 items to buy, 5
-- wanted); a board of 3 jobs rotates one job per in-game day.
local T={}
T.CURRENCY='Base.Money';T.BUNDLE='Base.MoneyBundle';T.BUNDLE_VALUE=100
T.MAX_ACTIVE=3                 -- jobs followed at the same time (Operations)
T.REL_MIN=-100;T.REL_MAX=100
T.RESTOCK_HOURS=72             -- in-game hours between restocks (shop and wanted list)
T.BOARD=3                      -- jobs on a trader's board
T.BOARD_HOURS=24               -- in-game hours: the oldest job leaves, a new one arrives
T.EXTRA_HOURS=6                -- in-game hours between requests for extra work
T.OFFERS={sells=5,buys=5}
-- Relationship levels. min = lowest relationship of the level; price = markup (+) or
-- discount (-) on her shop; pay = extra (+) or less (-) paid for wanted items; extra =
-- chance she gives extra work when asked; items = best item tier she offers; bonus =
-- job reward bonus; gift = she may send gifts.
T.TIERS={
 {key='Hostile', min=-100,price=nil, pay=nil, extra=0,  items=0,bonus=0,  gift=false},
 {key='Distrust',min=-60, price=.25, pay=-.25,extra=.05,items=1,bonus=0,  gift=false},
 {key='Neutral', min=-20, price=0,   pay=0,   extra=.20,items=1,bonus=0,  gift=false},
 {key='Friendly',min=20,  price=-.05,pay=.05, extra=.40,items=2,bonus=.15,gift=false},
 {key='Trusted', min=50,  price=-.10,pay=.10, extra=.65,items=3,bonus=.30,gift=true},
 {key='Family',  min=80,  price=-.20,pay=.20, extra=.90,items=5,bonus=.50,gift=true},
}
function T.Clamp(v) return math.max(T.REL_MIN,math.min(T.REL_MAX,math.floor((tonumber(v) or 0)+.5))) end
function T.Tier(rel)
 rel=tonumber(rel) or 0;local n=1
 for i,t in ipairs(T.TIERS) do if rel>=t.min then n=i end end
 return n,T.TIERS[n]
end
-- Text band for dialogue and mail: 1 negative, 2 neutral, 3 positive, 4 close.
function T.Band(rel) local n=T.Tier(rel);return n<=2 and 1 or n==3 and 2 or n<=5 and 3 or 4 end
-- How actions move the relationship.
-- Balanced for -100..100: about 3-5 points per finished job (accept +1, finish +1 and the
-- job's own 1-3), so Family (80) takes some 20-25 jobs; trading adds at most 1 per stock
-- cycle; declining and abandoning cost more than one job gives.
T.REP={accept=1,complete=1,declineOffer=-2,abandon=-6,trade=1,tradeCap=1}
-- v0.10.60: trading gives +1 every TRADE_EVERY trades (buys or sells), and sometimes a
-- thank-you mail (TRADE_MAIL chance). Talking gives +1, then she needs a while (3-24
-- in-game hours, random, not shown) before talking moves her again; sometimes she writes.
T.TRADE_EVERY=5;T.TRADE_MAIL=.15
T.TALK={rep=1,min=3,max=24,mail=.20}   -- v0.10.100: .25 -> .20
-- Job offers by mail (the only way jobs reach Operations): per in-game hour, by level,
-- at most one every OFFER_GAP hours per trader; an offer waits OFFER_HOURS; at most
-- MAIL_OFFERS wait at once (then she writes that you look busy instead).
T.OFFER_CHANCE={0,.01,.015,.025,.035,.05};T.OFFER_GAP=24;T.OFFER_HOURS=72;T.MAIL_OFFERS=3
-- Between traders: +1 allies, -1 rivals. Working for one moves the others.
T.LINKS={
 MD={SV=1,TC=1,SC=-1,SH=-1},
 SV={MD=1,EN=1,SH=-1},
 TC={MD=1,VG=1,SC=-1},
 VG={TC=1,MK=1,SH=-1},
 MK={VG=1,SV=1,SC=-1},
 SH={SC=1,TC=-1,VG=-1,MD=-1,SV=-1},
 EN={SV=1,SC=1,MK=0},
 SC={SH=1,EN=1,MD=-1,TC=-1,MK=-1},
}
T.LINK_GAIN=1;T.LINK_LOSS=-1   -- per job completed for the other trader
function T.Link(a,b) local l=T.LINKS[a];return l and l[b] or 0 end
T.ORDER={'VG','MK','SH','TC','MD','SV','EN','SC'}
-- Node: after the mixed node of the first ring between the class and the next one.
T.NODE_RADIUS=520
T.TRADERS={
 -- v0.10.73: active. A retired sergeant in his sixties: grey crew cut and moustache, army beret,
 -- dog tags, olive T-shirt under a flak vest, fingerless gloves, camo trousers, army boots, webbing.
 VG={id='VG',node='PRPGE_TR_VG',mix='PRPGE_R1_VG_MK_01',name='Sgt. Roy Hollis',active=true,look={f=false,skin=2,hair='CrewCut',beard='Moustache',hc={.58,.55,.52},worn={'Base.Hat_BeretArmy','Base.Necklace_DogTag','Base.Tshirt_ArmyGreen','Base.Vest_BulletArmy','Base.Gloves_FingerlessGloves','Base.Trousers_CamoGreen','Base.Shoes_ArmyBoots','Base.Bag_ALICE_BeltSus'},tex={}}},
 -- v0.10.67: active. An old gunsmith: grey hair and full beard, lumberjack shirt under a leather
 -- apron, shooting ear protectors and glasses, leather gloves, jeans and boots.
 MK={id='MK',node='PRPGE_TR_MK',mix='PRPGE_R1_MK_SH_01',name='Silas Crane',active=true,look={f=false,skin=1,hair='Recede',beard='LongScruffy',hc={.80,.78,.74},worn={'Base.Hat_Cowboy','Base.Glasses_Shooting','Base.Shirt_Lumberjack','Base.Apron_Leather','Base.AmmoStrap_Shells','Base.HolsterShoulder','Base.Gloves_LeatherGloves','Base.Trousers_Denim','Base.Shoes_WorkBoots'},tex={['Base.Shirt_Lumberjack']=4,['Base.Hat_Cowboy']=1,['Base.Gloves_LeatherGloves']=1,['Base.HolsterShoulder']=1}}},
 -- v0.10.65: active. Nobody has seen his face: black hood up over a balaclava, black fingerless
 -- gloves, black trousers and boots (the hoodie is tinted near-black).
 SH={id='SH',node='PRPGE_TR_SH',mix='PRPGE_R1_SH_TC_01',name='Kade "Wraith"',active=true,look={f=false,skin=1,hair='Bald',hc={.06,.05,.05},worn={'Base.HoodieUP_WhiteTINT','Base.Hat_BalaclavaFull','Base.PRPGE_SkiGogglesBlack','Base.Gloves_FingerlessLeatherGloves_Black','Base.Trousers_Black','Base.Shoes_BlackBoots'},tint={['Base.HoodieUP_WhiteTINT']={.09,.09,.10},['Base.Hat_BalaclavaFull']={.07,.07,.08}},tex={}}},
 -- v0.10.63: active. A retired army logistics officer: peaked cap, olive drab jacket over a
 -- camo shirt, camo trousers, army boots, aviators; grey hair in a tight bun.
 TC={id='TC',node='PRPGE_TR_TC',mix='PRPGE_R1_TC_MD_01',name='Major Irene Volk',active=true,look={f=true,skin=1,hair='Bun',hc={.55,.52,.48},worn={'Base.Hat_PeakedCapArmy','Base.Jacket_ArmyOliveDrab','Base.Shirt_CamoGreen','Base.Trousers_CamoGreen','Base.Shoes_ArmyBoots','Base.Glasses_Aviators'},tex={}}},
 MD={id='MD',node='PRPGE_TR_MD',mix='PRPGE_R1_MD_SV_01',name='Dr. Evelyn Hart',active=true,
  -- A doctor from the base game's hospital outfits: lab coat over scrubs, surgical gloves.
  look={f=true,skin=1,hair='Bun',hc={.42,.20,.10},worn={'Base.JacketLong_Doctor','Base.Tshirt_Scrubs','Base.Trousers_Scrubs','Base.Shoes_BlueTrainers','Base.Gloves_Surgical'},tex={}}},
 -- v0.10.74: active. v0.10.75: dressed in what he made from the land (hide hat, deer-hide jacket and trousers,
 -- hide boots, leather-wrapped hands) and loaded like a mule (crafted frame pack, tarp rig, water skin, fanny pack).
 SV={id='SV',node='PRPGE_TR_SV',mix='PRPGE_R1_SV_EN_01',name='Hank Redfern',active=true,look={f=false,skin=3,hair='Back',beard='Long',hc={.52,.46,.40},worn={'Base.Hat_HideHat','Base.Shirt_Crafted_Cotton','Base.Jacket_DeerHide','Base.Gloves_LeatherWrap','Base.Trousers_DeerHide','Base.Shoes_HideBoots','Base.Bag_CraftedFramepack_Large','Base.Bag_ChestRig_Tarp','Base.Bag_LeatherWaterBag','Base.Bag_FannyPackFront'},tex={}}},
 -- v0.10.75: active. A wild junkyard mechanic: balding with mutton chops, backwards tire-shop cap and old welding
 -- goggles, blue-red boilersuit, a tire shoulder pad and a scrap one, scrap forearm guard, one knee pad, wellies.
 EN={id='EN',node='PRPGE_TR_EN',mix='PRPGE_R1_EN_SC_01',name='Gus Kowalczyk',active=true,look={f=false,skin=1,hair='Picard',beard='Chops',hc={.34,.32,.30},worn={'Base.Hat_BaseballCap_AmericanTire_Reverse','Base.Glasses_OldWeldingGoggles','Base.Boilersuit_BlueRed','Base.Shoulderpad_Tire_L','Base.Shoulderpad_MetalScrap_R','Base.VambraceScrap_Left','Base.Kneepad_Right_Workman','Base.Gloves_LeatherGlovesBlack','Base.Shoes_Wellies'},tex={}}},
 -- v0.10.76: active. A scrapper: scratched hard hat, rock-band T-shirt under a hi-vis vest, dungarees, brown leather
 -- gloves, desert boots, a workman's knee and elbow pad, a worker's backpack full of junk.
 SC={id='SC',node='PRPGE_TR_SC',mix='PRPGE_R1_SC_VG_01',name='Dusty Marlowe',active=true,look={f=false,skin=2,hair='Mullet',beard='Full',hc={.33,.29,.25},dirt=.75,worn={'Base.Hat_BandanaTied','Base.Vest_DefaultTEXTURE_TINT','Base.Cuirass_MetalScrap','Base.GreaveScrap_Right','Base.Trousers_Crafted_DenimRandom','Base.Gloves_RagWrap','Base.Shoes_ArmyBootsDesert','Base.Locket'},tint={['Base.Vest_DefaultTEXTURE_TINT']={.78,.74,.62}},tex={['Base.Hat_BandanaTied']=2,['Base.Trousers_Crafted_DenimRandom']=2}}},
}
-- What each trader sells. tier = item tier (1..5), price in dollars (Base.Money bills),
-- stock = units per restock.
T.SELLS={MD={
 {item='Base.Bandaid',price=6,stock={3,8},tier=1},
 {item='Base.Bandage',price=12,stock={3,8},tier=1},
 {item='Base.CottonBalls',price=8,stock={2,6},tier=1},
 {item='Base.AlcoholWipes',price=15,stock={2,6},tier=1},
 {item='Base.Gloves_Surgical',price=20,stock={1,3},tier=1},
 {item='Base.Hat_SurgicalMask',price=15,stock={1,3},tier=1},
 {item='Base.PillsVitamins',price=20,stock={1,4},tier=1},
 {item='Base.Coldpack',price=25,stock={1,3},tier=1},
 {item='Base.AlcoholBandage',price=25,stock={2,5},tier=2},
 {item='Base.Splint',price=35,stock={1,3},tier=2},
 {item='Base.Pills',price=35,stock={1,3},tier=2},
 {item='Base.PlantainCataplasm',price=30,stock={1,3},tier=2},
 {item='Base.ComfreyCataplasm',price=30,stock={1,3},tier=2},
 {item='Base.WildGarlicCataplasm',price=30,stock={1,3},tier=2},
 {item='Base.Disinfectant',price=40,stock={1,3},tier=2},
 {item='Base.PillsSleepingTablets',price=30,stock={1,2},tier=3},
 {item='Base.PillsAntiDep',price=40,stock={1,2},tier=3},
 {item='Base.PillsBeta',price=45,stock={1,2},tier=3},
 {item='Base.Tweezers',price=50,stock={1,2},tier=3},
 {item='Base.SutureNeedle',price=60,stock={1,3},tier=3},
 {item='Base.Stethoscope',price=70,stock={1,1},tier=3},
 {item='Base.Scalpel',price=80,stock={1,1},tier=3},
 {item='Base.SutureNeedleHolder',price=90,stock={1,1},tier=4},
 {item='Base.Antibiotics',price=120,stock={1,2},tier=4},
 {item='Base.FirstAidKit',price=250,stock={1,1},tier=4},
 {item='Base.Bag_MedicalBag',price=400,stock={1,1},tier=5},
}}
-- What each trader is looking for (price paid per unit; want = units per restock).
T.BUYS={MD={
 {item='Base.Bandaid',price=3,want={4,10}},
 {item='Base.Bandage',price=6,want={4,10}},
 {item='Base.CottonBalls',price=4,want={3,8}},
 {item='Base.Thread',price=5,want={3,8}},
 {item='Base.Needle',price=8,want={2,5}},
 {item='Base.AlcoholWipes',price=7,want={3,6}},
 {item='Base.PillsVitamins',price=9,want={2,5}},
 {item='Base.Gloves_Surgical',price=8,want={2,4}},
 {item='Base.Hat_SurgicalMask',price=6,want={2,4}},
 {item='Base.Coldpack',price=10,want={1,4}},
 {item='Base.Splint',price=15,want={1,3}},
 {item='Base.Pills',price=15,want={1,4}},
 {item='Base.Disinfectant',price=18,want={1,3}},
 {item='Base.PillsBeta',price=20,want={1,3}},
 {item='Base.Tweezers',price=20,want={1,2}},
 {item='Base.SutureNeedle',price=25,want={1,3}},
 {item='Base.Scalpel',price=35,want={1,2}},
 {item='Base.Antibiotics',price=60,want={1,2}},
}}
-- Jobs. kind: kill (zombies, from the survivor's own kill counter), deliver (items she
-- needs), craft (made by the survivor, then delivered), survive (stay alive N in-game
-- hours after accepting). n = {min,max}; money / xp / sp = base reward before the level
-- bonus; rep = relationship gained; minTier = lowest relationship level (TIERS index).
T.MISSIONS={MD={
 {id='md_clear_clinic',kind='kill',n={15,30},money=90,rep=1,xp=600,minTier=2},
 {id='md_quarantine',kind='kill',n={25,45},money=140,rep=2,xp=900,minTier=3},
 {id='md_cover_runs',kind='kill',n={30,60},money=180,rep=2,xp=1200,minTier=4},
 {id='md_horde_cull',kind='kill',n={60,120},money=350,rep=3,xp=2500,sp=1,minTier=5},
 {id='md_bandages',kind='deliver',item='Base.Bandage',n={4,8},money=70,rep=1,xp=300,minTier=2},
 {id='md_bandaids',kind='deliver',item='Base.Bandaid',n={6,12},money=50,rep=1,xp=250,minTier=2},
 {id='md_wipes',kind='deliver',item='Base.AlcoholWipes',n={3,6},money=60,rep=1,xp=300,minTier=2},
 {id='md_cotton',kind='deliver',item='Base.CottonBalls',n={4,8},money=45,rep=1,xp=200,minTier=2},
 {id='md_thread',kind='deliver',item='Base.Thread',n={3,6},money=40,rep=1,xp=200,minTier=2},
 {id='md_needles',kind='deliver',item='Base.Needle',n={2,4},money=55,rep=1,xp=250,minTier=3},
 {id='md_vitamins',kind='deliver',item='Base.PillsVitamins',n={2,4},money=60,rep=1,xp=300,minTier=3},
 {id='md_gloves',kind='deliver',item='Base.Gloves_Surgical',n={2,4},money=55,rep=1,xp=250,minTier=3},
 {id='md_masks',kind='deliver',item='Base.Hat_SurgicalMask',n={2,4},money=50,rep=1,xp=250,minTier=3},
 {id='md_painkillers',kind='deliver',item='Base.Pills',n={2,4},money=110,rep=2,xp=500,minTier=4},
 {id='md_disinfectant',kind='deliver',item='Base.Disinfectant',n={1,3},money=120,rep=2,xp=500,minTier=4},
 {id='md_sleeping',kind='deliver',item='Base.PillsSleepingTablets',n={1,3},money=100,rep=2,xp=450,minTier=4},
 {id='md_sutures',kind='deliver',item='Base.SutureNeedle',n={1,3},money=150,rep=2,xp=800,minTier=5},
 {id='md_tools',kind='deliver',item='Base.Tweezers',n={1,2},money=130,rep=2,xp=700,minTier=5},
 {id='md_antibiotics',kind='deliver',item='Base.Antibiotics',n={1,2},money=260,rep=3,xp=1500,sp=1,minTier=6},
 {id='md_sterile',kind='craft',item='Base.AlcoholBandage',n={2,5},money=120,rep=2,xp=700,minTier=3},
 {id='md_splints',kind='craft',item='Base.Splint',n={2,4},money=110,rep=2,xp=700,minTier=3},
 {id='md_plantain',kind='craft',item='Base.PlantainCataplasm',n={2,4},money=130,rep=2,xp=800,minTier=4},
 {id='md_comfrey',kind='craft',item='Base.ComfreyCataplasm',n={2,4},money=140,rep=2,xp=800,minTier=4},
 {id='md_garlic',kind='craft',item='Base.WildGarlicCataplasm',n={2,4},money=140,rep=2,xp=800,minTier=5},
 {id='md_hold_on',kind='survive',n={24,48},money=100,rep=1,xp=600,minTier=2},
 {id='md_long_watch',kind='survive',n={72,72},money=260,rep=3,xp=1600,sp=1,minTier=5},
-- v0.10.58: more jobs.
 {id='md_night_shift',kind='kill',n={20,35},money=110,rep=1,xp=700,minTier=3},
 {id='md_ambulance',kind='kill',n={30,50},money=170,rep=2,xp=1100,minTier=4},
 {id='md_pharmacy',kind='kill',n={45,80},money=260,rep=2,xp=1800,minTier=5},
 {id='md_soap',kind='deliver',item='Base.Soap2',n={2,4},money=45,rep=1,xp=200,minTier=2},
 {id='md_tissue',kind='deliver',item='Base.Tissue',n={3,6},money=35,rep=1,xp=150,minTier=2},
 {id='md_scissors',kind='deliver',item='Base.Scissors',n={1,2},money=50,rep=1,xp=250,minTier=2},
 {id='md_crayons',kind='deliver',item='Base.Crayons',n={1,3},money=50,rep=1,xp=200,minTier=2},
 {id='md_sweets',kind='deliver',item='Base.Lollipop',n={3,6},money=40,rep=1,xp=200,minTier=2},
 {id='md_bleach',kind='deliver',item='Base.Bleach',n={1,3},money=70,rep=1,xp=300,minTier=3},
 {id='md_coffee',kind='deliver',item='Base.Coffee2',n={1,2},money=90,rep=1,xp=300,minTier=3},
 {id='md_tea',kind='deliver',item='Base.Teabag2',n={3,6},money=60,rep=1,xp=250,minTier=3},
 {id='md_honey',kind='deliver',item='Base.Honey',n={1,2},money=80,rep=1,xp=300,minTier=3},
 {id='md_purify',kind='deliver',item='Base.WaterPurificationTablets',n={1,2},money=120,rep=2,xp=500,minTier=4},
 {id='md_scalpel',kind='deliver',item='Base.Scalpel',n={1,2},money=140,rep=2,xp=600,minTier=4},
 {id='md_antidep',kind='deliver',item='Base.PillsAntiDep',n={1,2},money=130,rep=2,xp=550,minTier=4},
 {id='md_beta',kind='deliver',item='Base.PillsBeta',n={1,2},money=140,rep=2,xp=600,minTier=5},
 {id='md_holder',kind='deliver',item='Base.SutureNeedleHolder',n={1,1},money=170,rep=2,xp=800,minTier=5},
 {id='md_gasmask',kind='deliver',item='Base.Hat_GasMask',n={1,1},money=200,rep=2,xp=900,minTier=5},
 {id='md_rags',kind='craft',item='Base.RippedSheets',n={6,12},money=50,rep=1,xp=250,minTier=2},
 {id='md_first_night',kind='survive',n={12,24},money=70,rep=1,xp=400,minTier=2},
 {id='md_weekend',kind='survive',n={48,48},money=180,rep=2,xp=1100,minTier=4},
-- v0.10.61: toys for the children of the clinic.
 {id='md_teddy',kind='deliver',item='Base.ToyBear',n={1,3},money=40,rep=1,xp=200,minTier=2},
 {id='md_toy_cars',kind='deliver',item='Base.ToyCar',n={2,4},money=40,rep=1,xp=200,minTier=2},
 {id='md_spiffo',kind='deliver',item='Base.Spiffo',n={1,2},money=50,rep=1,xp=250,minTier=3},
-- v0.10.61: medical books and manuals.
 {id='md_book_aid1',kind='deliver',item='Base.BookFirstAid1',n={1,1},money=30,rep=1,xp=200,minTier=2},
 {id='md_book_aid3',kind='deliver',item='Base.BookFirstAid3',n={1,1},money=60,rep=2,xp=400,minTier=3},
 {id='md_book_aid5',kind='deliver',item='Base.BookFirstAid5',n={1,1},money=120,rep=2,xp=800,minTier=5},
 {id='md_book_medical',kind='deliver',item='Base.Book_Medical',n={1,2},money=40,rep=1,xp=250,minTier=3},
 {id='md_herbalist',kind='deliver',item='Base.HerbalistMag',n={1,1},money=40,rep=1,xp=250,minTier=2},
 {id='md_health_mags',kind='deliver',item='Base.Magazine_Health',n={1,3},money=20,rep=1,xp=150,minTier=2},
}}
-- Gifts: trusted traders may send one from their shop (chance per in-game hour, at most
-- one per GIFT_HOURS for the same survivor and trader).
T.GIFT_CHANCE=.02;T.GIFT_HOURS=96
-- v0.10.88: discount vouchers (attached to her mail, claimed there; the countdown starts when claimed).
-- Tiers: 3 Neutral, 4 Friendly, 5 Trusted, 6 Family. Every price of her shop x (1 - pct) while it lasts.
T.VOUCHER={job={chance={[3]=.10,[4]=.20,[5]=.30,[6]=.40},pct={[3]=.05,[4]=.10,[5]=.15,[6]=.20},hours=48},
 spend={every=2000,pct=.10,hours=72},tier={pct={[4]=.10,[5]=.15,[6]=.20},hours=120}}
-- Occasional mail (tips, chat, reminders, requests): at most one per MAIL_HOURS in-game
-- hours for the same survivor and trader, MAIL_CHANCE per hour after that.
T.MAIL_HOURS=48;T.MAIL_CHANCE=.05
-- v0.10.100: of those, tips / chat / gossip / grudges go out 80% of the time (reminders and requests always)
T.CHATTER=.80
-- Text pools: how many variants each kind of line has (keys UI_PRPGE_TrSay_<id>_<kind>_<band>_<n>
-- and mail UI_PRPGE_TrMail_<id>_<cat>_<band>_<n>_S / _B). Bands: 1 negative .. 4 close.
T.SAY={MD={Greet=8,Talk=12,JobOffer=6,NoJob=6,ExtraYes=5,ExtraNo=6,Bought=5,Sold=5,Accepted=5,Declined=5,Done=6,Closed=4}}
T.AMBIENT={MD={Tip=6,Chat=7,Reminder=4,Request=4}}
-- Event mails (UI_PRPGE_TrMail_<id>_<ev>_<band>_S / _B; variant n>1: _<band>_<n>_S / _B):
-- EVENT_N variants per band, always picked by the relationship at the moment it is sent.
T.EVENTS={'Welcome','Thanks','Gift','Decline','Threat','Abandon','Rival'}
T.EVENT_N={MD={Welcome=1,Thanks=3,Gift=3,Decline=3,Threat=3,Abandon=3,Rival=3}}
-- Event mails are not automatic: each has a chance, and no trader writes again less than
-- EVENT_GAP in-game hours after her last mail (welcome and gifts excepted).
T.EVENT_CHANCE={Welcome=1,Gift=1,Thanks=.35,Decline=.20,Threat=.50,Abandon=.50,Rival=.30}
T.EVENT_GAP=12
-- v0.10.60: each trader's own cycles in in-game hours: shop restock, wanted list restock,
-- and a new job on the board. Weapons and the black market change slowest.
T.CYCLES={
 VG={sells=96,buys=72,board=36}, MK={sells=120,buys=96,board=48}, SH={sells=144,buys=72,board=48},
 TC={sells=96,buys=72,board=36}, MD={sells=72,buys=48,board=24}, SV={sells=48,buys=48,board=24},
 EN={sells=96,buys=72,board=36}, SC={sells=48,buys=36,board=24},
}
function T.Cycle(id,k) local c=T.CYCLES[id] or {};return c[k] or (k=='board' and T.BOARD_HOURS or T.RESTOCK_HOURS) end
-- Mail pools of v0.10.60 (ambient categories): job offer, busy, trade thanks.
T.AMBIENT.MD.JobOffer=3;T.AMBIENT.MD.Busy=3;T.AMBIENT.MD.Trade=3
-- v0.10.60 economy. Shop prices x PRICE_MULT (wanted-item pay unchanged). Job rewards from
-- how hard the job is (worth in dollars): kill 3 per zombie, survive 1.5 per hour,
-- deliver 1.5x what she pays for the items, craft 2x; at least 15 + 5 per required level.
-- Money = worth, XP = 8 x worth, relationship by worth, a skill point only for her hardest.
T.PRICE_MULT=3.0   -- v0.10.92: x1.25 (was 2.4; v0.10.82 x1.5 of 1.6)
-- v0.10.82: what a trader pays for the items she wants, x PAY_MULT. v0.10.92: halved (was 2.5) - her shop asks
-- about 7x more for the same item.
T.PAY_MULT=1.25
-- v0.10.63: everything in the shops costs more, x1.5 (tier 1) up to x3 (tier 5).
T.PRICE_TIER={1.5,1.8,2.2,2.6,3.0}
function T.ShopMult(e) return (T.PRICE_MULT or 1)*(T.PRICE_TIER[e and e.tier or 1] or T.PRICE_TIER[1]) end
-- v0.10.82: a delivery pays 3x and a craft job 3.5x the item's worth (selling it to her pays 1.25x since v0.10.92).
T.JOB={kill=3,survive=1.5,deliver=3,craft=3.5,xp=8,rep={60,150},sp=120}
-- Worth of job items she neither buys nor sells (dollars per unit).
T.WORTH={
 ['Base.ScrapMetal']=1,['Base.CopperScrap']=2,['Base.AluminumScrap']=2,['Base.GoldScrap']=6,['Base.SilverScrap']=4,['Base.UnusableMetal']=1,
 ['Base.BarbedWire']=3,['Base.TirePiece']=1,['Base.LongHandle']=2,['Base.Log']=3,['Base.Necklace_Gold']=10,['Base.Necklace_Silver']=6,
 ['Base.Ring_Left_RingFinger_Gold']=10,['Base.Wallet']=3,['Base.ComicBook']=4,['Base.Magazine_Humor']=5,['Base.Spoon']=1,['Base.Fork']=1,
 ['Base.Pot']=4,['Base.Pan']=4,['Base.TinCanEmpty']=1,['Base.RubberBand']=1,['Base.WristWatch_Left_DigitalBlack']=6,['Base.Bag_Schoolbag']=8,
 ['Base.TableLeg']=2,['Base.Plunger']=3,['Base.Broom']=3,['Base.Golfclub']=9,['Base.BaseballBat_Nails']=12,['Base.BaseballBat_Metal_Bolts']=40,
 ['Base.Nails']=1,['Base.DuctTape']=4,['Base.Battery']=3,['Base.RadioRed']=10,['Base.NormalTire1']=30,['Base.CarBattery1']=45,
 ['Base.EngineParts']=9,['Base.Wrench']=15,['Base.Pliers']=6,['Base.BlowTorch']=35,['Base.PropaneTank']=40,['Base.MechanicMag1']=12,
 ['Base.Generator']=220,['Base.Glue']=3,['Base.Screws']=1,['Base.Cuirass_Tire']=20,
 ['Base.Twine']=2,['Base.Rope']=4,['Base.Matches']=2,['Base.Lighter']=5,['Base.Tarp']=8,['Base.CarrotBagSeed2']=6,['Base.TomatoBagSeed2']=6,
 ['Base.DryFirestarterBlock']=4,['Base.CompassDirectional']=10,['Base.Venison']=10,['Base.FishingNet']=15,['Base.Bag_DuffelBag']=20,
 ['Base.TrapStick']=4,['Base.CraftedFishingRod']=8,
 ['Base.SpearCrafted']=6,['Base.Bullets45']=2,['Base.556Bullets']=2,
 ['Base.Nails']=1,['Base.Plank']=2,['Base.SheetMetal']=6,['Base.DuctTape']=6,['Base.Rope']=4,['Base.Twine']=2,['Base.Tarp']=8,['Base.Hammer']=10,
 ['Base.TinnedBeans']=4,['Base.CannedCorn']=3,['Base.CannedBolognese']=4,['Base.Bandage']=3,['Base.Battery']=3,['Base.HandTorch']=8,
 ['Base.Necklace_DogTag']=10,['Base.MilitaryMedal']=15,['Base.Saw']=10,['Base.NailsBox']=12,['Base.Shoes_ArmyBoots']=15,['Base.Whistle']=3,
 ['Base.Crowbar']=18,['Base.HandAxe']=15,['Base.CanteenMilitary']=8,['Base.WalkieTalkie2']=12,['Base.Hat_Army']=20,['Base.Hat_GasMask']=25,
 ['Base.Sledgehammer']=45,['Base.Bag_ALICEpack']=35,['Base.Vest_BulletArmy']=70,['Base.BaseballBat_Nails']=12,
 ['Base.GunPowder']=4,['Base.ScrapMetal']=2,['Base.Screws']=2,['Base.LeatherStrips']=2,['Base.Bullets9mm']=1,['Base.ShotgunShells']=1,['Base.Bullets38']=1,
 ['Base.Tobacco']=5,['Base.Coffee2']=8,['Base.AlcoholWipes']=2,['Base.HuntingMag2']=6,['Base.HuntingMag3']=8,['Base.Gloves_LeatherGloves']=6,
 ['Base.SmallSheetMetal']=3,['Base.MetalPipe']=4,['Base.File']=8,['Base.Pliers']=8,['Base.Wrench']=8,['Base.BallPeenHammer']=8,['Base.308Bullets']=2,
 ['Base.Whiskey']=8,['Base.Glasses_SafetyGoggles']=6,['Base.Hat_EarMuff_Protectors']=8,['Base.Vest_Hunting_Orange']=8,['Base.Bag_ProtectiveCaseSmall']=15,
 ['Base.ShotgunSawnoff']=40,['Base.Jacket_HuntingCamo']=15,['Base.GunLight']=20,['Base.Laser']=25,['Base.RecoilPad']=15,['Base.ChokeTubeImproved']=25,
 ['Base.Lollipop']=3,['Base.Candle']=2,['Base.Matches']=2,['Base.Notebook']=2,['Base.Tarp']=10,['Base.Rope']=6,['Base.Bag_Schoolbag']=12,
 ['Base.BookFirstAid1']=10,['Base.Bandage']=4,['Base.PillsSleepingTablets']=10,['Base.Crowbar']=18,['Base.Hat_BalaclavaFull']=10,
 ['Base.Gloves_LeatherGlovesBlack']=10,['Base.Shoes_BlackBoots']=15,['Base.SmokeBomb']=20,['Base.SheetRope']=4,['Base.NoiseTrap']=12,
 ['Base.KeyRing']=3,['Base.Paperclip']=1,['Base.Garbagebag']=1,['Base.Thread']=2,['Base.Needle']=2,['Base.CannedSardines']=3,['Base.Crisps']=2,
 ['Base.Magazine_Crime']=4,['Base.Disc_Retail']=4,['Base.Headphones']=6,['Base.Earbuds']=4,['Base.CarKey']=8,['Base.WristWatch_Left_DigitalBlack']=6,
 ['Base.Glasses_Sun']=4,['Base.Wine']=6,['Base.Screwdriver']=6,
 ['Base.MuldraughMap']=8,['Base.WestpointMap']=8,['Base.RiversideMap']=8,['Base.RosewoodMap']=8,['Base.MarchRidgeMap']=8,['Base.LouisvilleMap1']=14,
 ['Base.Notebook']=2,['Base.Pencil']=1,['Base.Whistle']=3,['Base.Padlock']=8,['Base.Tarp']=10,['Base.PetrolCan']=25,['Base.Vest_BulletArmy']=80,
 ['Base.Book_Military']=12,['Base.Book_MilitaryHistory']=8,['Base.ElectronicsMag4']=20,['Base.SheetMetal']=6,['Base.FirstAidKit_Military']=40,
 ['Base.TinnedBeans']=4,['Base.Candle']=2,['Base.Plank']=2,['Base.WalkieTalkieMakeShift']=15,['Base.CanteenMilitary']=8,['Base.ElectricWire']=5,
 ['Base.HamRadio1']=80,['Base.WalkieTalkie4']=40,['Base.WalkieTalkie1']=10,['Base.WalkieTalkie2']=18,['Base.Battery']=3,['Base.DuctTape']=5,['Base.Rope']=6,['Base.ElectronicsScrap']=2,
 ['Base.RippedSheets']=1,['Base.Coffee2']=20,['Base.Teabag2']=4,['Base.Honey']=15,['Base.Soap2']=6,['Base.Tissue']=4,
 ['Base.Scissors']=10,['Base.Crayons']=6,['Base.Lollipop']=3,['Base.Bleach']=10,['Base.WaterPurificationTablets']=25,['Base.Hat_GasMask']=60,
 ['Base.ToyBear']=8,['Base.ToyCar']=5,['Base.Spiffo']=12,
 ['Base.BookFirstAid1']=15,['Base.BookFirstAid3']=30,['Base.BookFirstAid5']=60,['Base.Book_Medical']=15,['Base.HerbalistMag']=20,['Base.Magazine_Health']=5}
function T.ItemWorth(id,item,minTier)
 -- v0.10.82: never below what she pays for it (a job that hands it over beats selling it)
 if T.WORTH[item] then local w=T.WORTH[item];for _,e in ipairs(T.BUYS[id] or {}) do if e.item==item then w=math.max(w,e.price) end end;return w end
 for _,e in ipairs(T.BUYS[id] or {}) do if e.item==item then return e.price end end
 for _,e in ipairs(T.SELLS[id] or {}) do if e.item==item then return e.price*.5 end end
 return 4*(minTier or 2)
end
function T.JobReward(id,e,n)
 local w
 if e.kind=='kill' then w=T.JOB.kill*n
 elseif e.kind=='survive' then w=T.JOB.survive*n
 else w=T.ItemWorth(id,e.item,e.minTier)*n*(e.kind=='craft' and T.JOB.craft or T.JOB.deliver) end
 w=math.max(w,15+5*(e.minTier or 2))
 local rep=w<T.JOB.rep[1] and 1 or w<T.JOB.rep[2] and 2 or 3
 return {money=math.floor(w+.5),xp=math.floor(w*T.JOB.xp+.5),rep=rep,sp=(e.sp and w>=T.JOB.sp) and e.sp or nil}
end
-- (1.0.12, user: easy and normal trader jobs $50 - $100, hard ones $100 - $150) from the job's worth w (the old pay):
-- w 25 - 100 = $50 - $100, w 100 - 300 = $100 - $150; XP 100 - 200 / 200 - 500, relationship +1 - +2 / +3 - +4
T.PAY_LO=50;T.PAY_MID=100;T.PAY_HI=150
-- (1.0.12 second balance, user: 1,000 XP for a trader job was far too much) XP 100 - 200 for an easy / normal job, 200 - 500
-- for a hard one; the relationship +1 - +2 / +3 - +4 (as before: the completion no longer adds one on top)
T.XP_LO=100;T.XP_MID=200;T.XP_HI=500
function T.XpOf(w)
 w=tonumber(w) or 0
 local v
 if w<=100 then v=T.XP_LO+(w-25)*(T.XP_MID-T.XP_LO)/75 else v=T.XP_MID+math.min(1,(w-100)/200)*(T.XP_HI-T.XP_MID) end
 return math.max(T.XP_LO,math.min(T.XP_HI,math.floor(v+.5)))
end
function T.RepOf(w) w=tonumber(w) or 0;if w<=100 then return w<60 and 1 or 2 end;return w<200 and 3 or 4 end
function T.PayOf(w)
 w=tonumber(w) or 0
 local v
 if w<=100 then v=T.PAY_LO+(w-25)*(T.PAY_MID-T.PAY_LO)/75 else v=T.PAY_MID+math.min(1,(w-100)/200)*(T.PAY_HI-T.PAY_MID) end
 return math.max(T.PAY_LO,math.min(T.PAY_HI,math.floor(v+.5)))
end
do local jr0=T.JobReward
 function T.JobReward(id,e,n)
  local r=jr0(id,e,n)
  if type(r)=='table' then
   local w=tonumber(r.money) or 0
   r.money=T.PayOf(w);r.xp=T.XpOf(w);r.rep=T.RepOf(w)
   if type(e)=='table' and e.sp and e.kind=='survive' and not r.sp then r.sp=e.sp end   -- a long survive job keeps its skill point at the days its story says
  end
  return r
 end
end
-- v0.10.62: moods. Distrust: she may shut her shop to you for a while (the more negative,
-- the more often and the longer; her jobs stay open). Trusted / Family: deals on one item.
T.SHUT={top=-20,bottom=-60,chance={.02,.08},short={3,12},long={24,72}}
function T.ShutDepth(rep) return math.max(0,math.min(1,(T.SHUT.top-(tonumber(rep) or 0))/(T.SHUT.top-T.SHUT.bottom))) end
function T.ShutChance(rep) local k=T.ShutDepth(rep);return T.SHUT.chance[1]+(T.SHUT.chance[2]-T.SHUT.chance[1])*k end
function T.ShutHours(rep,r)
 local k=T.ShutDepth(rep);local lo=T.SHUT.short[1]+(T.SHUT.long[1]-T.SHUT.short[1])*k;local hi=T.SHUT.short[2]+(T.SHUT.long[2]-T.SHUT.short[2])*k
 return lo+(hi-lo)*(r or .5)
end
T.DEAL={chance={[5]=.02,[6]=.04},pct={[5]={20,35},[6]={30,50}}}
-- Low trust: share of her occasional mails that are resentment (Grudge, band 1 only).
T.GRUDGE=.65;T.AMBIENT.MD.Grudge=4
-- v0.10.63: the Major has as much to say as the doctor.
T.SAY.TC={Greet=8,Talk=12,JobOffer=6,NoJob=6,ExtraYes=5,ExtraNo=6,Bought=5,Sold=5,Accepted=5,Declined=5,Done=6,Closed=4}
T.AMBIENT.TC={Tip=6,Chat=7,Reminder=4,Request=4,JobOffer=3,Busy=3,Trade=3,Grudge=4}
T.EVENT_N.TC={Welcome=1,Thanks=3,Gift=3,Decline=3,Threat=3,Abandon=3,Rival=3}
-- v0.10.63 stances: how a trader (the observer) takes it when you work for another one. She
-- counts the jobs you finish for that trader, and every STANCE_RULE[stance].every of them her
-- trust moves by .rep and she may mail about it (.ev; an ally's mail is 'Ally'..trader, about
-- her friend by name). Accepting a job moves nobody else. Observers without a STANCE row
-- keep the old T.LINKS (every job).
T.STANCE_RULE={ally={every=3,rep=1},friendly={every=5,rep=1,ev='Nod'},wary={every=5,rep=-1,ev='Wary'},enemy={every=3,rep=-1,ev='Rival'}}
T.STANCE={
 MD={TC='ally',SH='friendly',SV='friendly',MK='wary',EN='wary',SC='enemy',VG='enemy'},
 TC={MD='ally',SH='friendly',SV='friendly',MK='wary',EN='wary',SC='enemy',VG='enemy'},
 -- v0.10.65: Kade. Hank is his ally; the doctor, the Major and Gus he respects; Silas and Dusty he
 -- does not trust; Sgt. Hollis hunts people like him.
 SH={SV='ally',MD='friendly',TC='friendly',EN='friendly',MK='wary',SC='wary',VG='enemy'},
 -- v0.10.67: Silas. Sgt. Hollis is an old army friend; Hank and Gus he respects; the doctor, the
 -- Major and Kade he does not know; Dusty once sold him stolen, rusted guns.
 MK={VG='ally',SV='friendly',EN='friendly',MD='wary',TC='wary',SH='wary',SC='enemy'},
 -- v0.10.73: Sgt. Hollis. Silas is his oldest friend; the doctor patches his people, the Major outranks
 -- him and Hank pays his debts (he respects all three, whatever they think of him); Gus fixes things
 -- for anyone, looters too; Kade and Dusty are the looters he hunts.
 VG={MK='ally',MD='friendly',TC='friendly',SV='friendly',EN='wary',SH='enemy',SC='enemy'},
 -- v0.10.74: Hank. Kade is his ally (the tunnel kids); the doctor, Silas and Gus he likes; the Major (radio
 -- schedules, audits) and the sergeant (too hard on hungry people) he is wary of; Dusty strips the land.
 SV={SH='ally',MD='friendly',MK='friendly',EN='friendly',TC='wary',VG='wary',SC='enemy'},
 -- v0.10.75: Gus. Dusty is his ally (scrap, no questions); Silas (the lathe), Hank (the bicycle) and Kade (quiet)
 -- he likes; the Major (schedules, runners) and the doctor (his burns) he is wary of; the sergeant wrecks engines.
 EN={SC='ally',MK='friendly',SV='friendly',SH='friendly',TC='wary',MD='wary',VG='enemy'},
 -- v0.10.76: Dusty. Gus is his ally (laughs at his jokes); Kade (a fellow outsider) and the doctor (the bandages) he
 -- likes; Hank, Silas and the Major are wary of him and he of them; the sergeant's patrols hunt him.
 SC={EN='ally',SH='friendly',MD='friendly',SV='wary',MK='wary',TC='wary',VG='enemy'},
}
function T.Stance(observer,worked) local s=T.STANCE[observer];return s and s[worked] end
for _,e in ipairs({'AllyMD','AllyTC','Nod','Wary'}) do T.EVENTS[#T.EVENTS+1]=e end
T.EVENT_CHANCE.AllyMD=1;T.EVENT_CHANCE.AllyTC=1;T.EVENT_CHANCE.Nod=.5;T.EVENT_CHANCE.Wary=.6
T.EVENT_N.MD.AllyTC=3;T.EVENT_N.MD.Nod=3;T.EVENT_N.MD.Wary=3
T.EVENT_N.TC.AllyMD=3;T.EVENT_N.TC.Nod=3;T.EVENT_N.TC.Wary=3
-- v0.10.65: Kade has as much to say as the doctor and the Major.
T.SAY.SH={Greet=8,Talk=12,JobOffer=6,NoJob=6,ExtraYes=5,ExtraNo=6,Bought=5,Sold=5,Accepted=5,Declined=5,Done=6,Closed=4}
T.AMBIENT.SH={Tip=6,Chat=7,Reminder=4,Request=4,JobOffer=3,Busy=3,Trade=3,Grudge=4}
T.EVENT_N.SH={Welcome=1,Thanks=3,Gift=3,Decline=3,Threat=3,Abandon=3,Rival=3,AllySV=3,Nod=3,Wary=3}
T.EVENTS[#T.EVENTS+1]='AllySV';T.EVENT_CHANCE.AllySV=1
-- v0.10.67: Silas has as much to say as the others.
T.SAY.MK={Greet=8,Talk=12,JobOffer=6,NoJob=6,ExtraYes=5,ExtraNo=6,Bought=5,Sold=5,Accepted=5,Declined=5,Done=6,Closed=4}
T.AMBIENT.MK={Tip=6,Chat=7,Reminder=4,Request=4,JobOffer=3,Busy=3,Trade=3,Grudge=4}
T.EVENT_N.MK={Welcome=1,Thanks=3,Gift=3,Decline=3,Threat=3,Abandon=3,Rival=3,AllyVG=3,Nod=3,Wary=3}
T.EVENTS[#T.EVENTS+1]='AllyVG';T.EVENT_CHANCE.AllyVG=1
-- v0.10.70: bigger pools for every active trader: 18 talk lines, 12 chats and 10 tips per band,
-- 5 variants per band of each event mail that had 3 (the welcome stays one).
for _,id in ipairs({'MD','TC','SH','MK'}) do
 T.SAY[id].Talk=18;T.AMBIENT[id].Chat=12;T.AMBIENT[id].Tip=10
 for _,ev in ipairs(T.EVENTS) do if T.EVENT_N[id][ev]==3 then T.EVENT_N[id][ev]=5 end end
end
-- v0.10.70: gossip. Some of a trader's tips and chats are about another trader instead (any of the
-- eight, active or not), praise or a complaint (UI_PRPGE_TrMail_<id>_Gos<other>_<P|N>_<n>_S / _B,
-- GOSSIP_N of each). How she sees that trader (T.STANCE) only weighs the odds: friends get mostly
-- praise, rivals mostly complaints, and either can happen.
-- v0.10.73: Sgt. Roy Hollis (Hollis Army Surplus) has as much to say as the others (the pool sizes
-- of v0.10.70: 18 talk lines, 12 chats, 10 tips a band, 5 variants of each event mail).
T.SAY.VG={Greet=8,Talk=18,JobOffer=6,NoJob=6,ExtraYes=5,ExtraNo=6,Bought=5,Sold=5,Accepted=5,Declined=5,Done=6,Closed=4}
T.AMBIENT.VG={Tip=10,Chat=12,Reminder=4,Request=4,JobOffer=3,Busy=3,Trade=3,Grudge=4}
T.EVENT_N.VG={Welcome=1,Thanks=5,Gift=5,Decline=5,Threat=5,Abandon=5,Rival=5,AllyMK=5,Nod=5,Wary=5}
T.EVENTS[#T.EVENTS+1]='AllyMK';T.EVENT_CHANCE.AllyMK=1
-- v0.10.74: Hank Redfern has as much to say as the others (the v0.10.70 pool sizes).
T.SAY.SV={Greet=8,Talk=18,JobOffer=6,NoJob=6,ExtraYes=5,ExtraNo=6,Bought=5,Sold=5,Accepted=5,Declined=5,Done=6,Closed=4}
T.AMBIENT.SV={Tip=10,Chat=12,Reminder=4,Request=4,JobOffer=3,Busy=3,Trade=3,Grudge=4}
T.EVENT_N.SV={Welcome=1,Thanks=5,Gift=5,Decline=5,Threat=5,Abandon=5,Rival=5,AllySH=5,Nod=5,Wary=5}
T.EVENTS[#T.EVENTS+1]='AllySH';T.EVENT_CHANCE.AllySH=1
-- v0.10.75: Gus Kowalczyk has as much to say as the others (the v0.10.70 pool sizes).
T.SAY.EN={Greet=8,Talk=18,JobOffer=6,NoJob=6,ExtraYes=5,ExtraNo=6,Bought=5,Sold=5,Accepted=5,Declined=5,Done=6,Closed=4}
T.AMBIENT.EN={Tip=10,Chat=12,Reminder=4,Request=4,JobOffer=3,Busy=3,Trade=3,Grudge=4}
T.EVENT_N.EN={Welcome=1,Thanks=5,Gift=5,Decline=5,Threat=5,Abandon=5,Rival=5,AllySC=5,Nod=5,Wary=5}
T.EVENTS[#T.EVENTS+1]='AllySC';T.EVENT_CHANCE.AllySC=1
-- v0.10.76: Dusty Marlowe has as much to say as the others (the v0.10.70 pool sizes).
T.SAY.SC={Greet=8,Talk=18,JobOffer=6,NoJob=6,ExtraYes=5,ExtraNo=6,Bought=5,Sold=5,Accepted=5,Declined=5,Done=6,Closed=4}
T.AMBIENT.SC={Tip=10,Chat=12,Reminder=4,Request=4,JobOffer=3,Busy=3,Trade=3,Grudge=4}
T.EVENT_N.SC={Welcome=1,Thanks=5,Gift=5,Decline=5,Threat=5,Abandon=5,Rival=5,AllyEN=5,Nod=5,Wary=5}
T.EVENTS[#T.EVENTS+1]='AllyEN';T.EVENT_CHANCE.AllyEN=1
T.GOSSIP=.30;T.GOSSIP_N=5
T.GOSSIP_POS={ally=.8,friendly=.65,wary=.35,enemy=.2}
function T.Gossip(id,ra,rp)
 local others={};for _,o in ipairs(T.ORDER) do if o~=id then others[#others+1]=o end end
 if #others==0 then return nil end
 local ab=others[1+math.floor((ra or 0)*#others)%#others]
 local pos=T.GOSSIP_POS[T.Stance(id,ab) or 'wary'] or .5
 return ab,((rp or 0)<pos) and 'P' or 'N'
end
-- v0.10.76: Dusty Marlowe (Marlowe Salvage).
T.SELLS.SC={
 {item='Base.BaseballBat',price=20,stock={1,2},tier=1},
 {item='Base.Hammer',price=15,stock={1,2},tier=1},
 {item='Base.Nails',price=1,stock={20,40},tier=1},
 {item='Base.Plank',price=3,stock={4,10},tier=1},
 {item='Base.Woodglue',price=6,stock={1,2},tier=1},
 {item='Base.Golfclub',price=18,stock={1,1},tier=1},
 {item='Base.BaseballBat_Nails',price=35,stock={1,1},tier=2},
 {item='Base.BallPeenHammer',price=25,stock={1,1},tier=2},
 {item='Base.LeadPipe',price=30,stock={1,1},tier=2},
 {item='Base.Shovel',price=35,stock={1,1},tier=2},
 {item='Base.Saw',price=30,stock={1,1},tier=2},
 {item='Base.BookCarpentry1',price=20,stock={1,1},tier=2},
 {item='Base.BaseballBat_Metal',price=70,stock={1,1},tier=3},
 {item='Base.ClubHammer',price=55,stock={1,1},tier=3},
 {item='Base.MetalPipe',price=40,stock={1,1},tier=3},
 {item='Base.PickAxe',price=90,stock={1,1},tier=3},
 {item='Base.NailsBox',price=30,stock={1,2},tier=3},
 {item='Base.BookCarpentry2',price=35,stock={1,1},tier=3},
 {item='Base.BaseballBat_Metal_Bolts',price=110,stock={1,1},tier=4},
 {item='Base.IceHockeyStick',price=45,stock={1,1},tier=4},
 {item='Base.Bag_WorkerBag',price=80,stock={1,1},tier=4},
 {item='Base.BookCarpentry3',price=50,stock={1,1},tier=4},
 {item='Base.SheetMetal',price=25,stock={1,3},tier=4},
 {item='Base.BaseballBat_Metal_Sawblade',price=180,stock={1,1},tier=5},
 {item='Base.BaseballBat_RailSpike',price=160,stock={1,1},tier=5},
 {item='Base.NailsCarton',price=90,stock={1,1},tier=5},
 {item='Base.Toolbox',price=70,stock={1,1},tier=5},
}
T.BUYS.SC={
 {item='Base.ScrapMetal',price=2,want={4,12}},
 {item='Base.CopperScrap',price=4,want={2,6}},
 {item='Base.AluminumScrap',price=3,want={2,6}},
 {item='Base.GoldScrap',price=12,want={1,2}},
 {item='Base.SilverScrap',price=8,want={1,3}},
 {item='Base.UnusableMetal',price=2,want={2,6}},
 {item='Base.BarbedWire',price=6,want={1,3}},
 {item='Base.TirePiece',price=2,want={2,6}},
 {item='Base.Hinge',price=3,want={2,4}},
 {item='Base.Doorknob',price=2,want={2,4}},
 {item='Base.LongHandle',price=4,want={1,3}},
 {item='Base.Log',price=5,want={1,3}},
 {item='Base.Necklace_Gold',price=20,want={1,1}},
 {item='Base.Necklace_Silver',price=12,want={1,1}},
 {item='Base.Wallet',price=6,want={1,3}},
 {item='Base.ComicBook',price=8,want={1,2}},
 {item='Base.Magazine_Humor',price=10,want={1,2}},
 {item='Base.Spoon',price=1,want={2,6}},
}
T.MISSIONS.SC={
 {id='sc_bad_customers',kind='kill',n={15,25},money=0,rep=1,xp=0,minTier=2},
 {id='sc_competition',kind='kill',n={20,30},money=0,rep=1,xp=0,minTier=2},
 {id='sc_door_policy',kind='kill',n={20,35},money=0,rep=1,xp=0,minTier=2},
 {id='sc_returns_desk',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='sc_clearance_sale',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='sc_pest_control',kind='kill',n={30,45},money=0,rep=1,xp=0,minTier=3},
 {id='sc_late_fees',kind='kill',n={35,55},money=0,rep=1,xp=0,minTier=4},
 {id='sc_final_notice',kind='kill',n={40,65},money=0,rep=1,xp=0,minTier=4},
 {id='sc_black_friday',kind='kill',n={80,130},money=0,rep=1,xp=0,sp=1,minTier=5},
 {id='sc_scrap',kind='deliver',item='Base.ScrapMetal',n={6,12},money=0,rep=1,xp=0,minTier=2},
 {id='sc_copper',kind='deliver',item='Base.CopperScrap',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='sc_aluminum',kind='deliver',item='Base.AluminumScrap',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='sc_gold',kind='deliver',item='Base.GoldScrap',n={1,2},money=0,rep=1,xp=0,minTier=4},
 {id='sc_silver',kind='deliver',item='Base.SilverScrap',n={1,3},money=0,rep=1,xp=0,minTier=3},
 {id='sc_junk',kind='deliver',item='Base.UnusableMetal',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='sc_barbed',kind='deliver',item='Base.BarbedWire',n={1,3},money=0,rep=1,xp=0,minTier=3},
 {id='sc_rubber',kind='deliver',item='Base.TirePiece',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='sc_hinges',kind='deliver',item='Base.Hinge',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='sc_knobs',kind='deliver',item='Base.Doorknob',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='sc_handles',kind='deliver',item='Base.LongHandle',n={2,3},money=0,rep=1,xp=0,minTier=2},
 {id='sc_logs',kind='deliver',item='Base.Log',n={2,4},money=0,rep=1,xp=0,minTier=3},
 {id='sc_planks',kind='deliver',item='Base.Plank',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='sc_nails',kind='deliver',item='Base.Nails',n={15,30},money=0,rep=1,xp=0,minTier=2},
 {id='sc_gold_chain',kind='deliver',item='Base.Necklace_Gold',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='sc_silver_chain',kind='deliver',item='Base.Necklace_Silver',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='sc_ring',kind='deliver',item='Base.Ring_Left_RingFinger_Gold',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='sc_wallets',kind='deliver',item='Base.Wallet',n={2,3},money=0,rep=1,xp=0,minTier=2},
 {id='sc_comics',kind='deliver',item='Base.ComicBook',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='sc_jokes',kind='deliver',item='Base.Magazine_Humor',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sc_spoons',kind='deliver',item='Base.Spoon',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='sc_forks',kind='deliver',item='Base.Fork',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='sc_pot',kind='deliver',item='Base.Pot',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='sc_pan',kind='deliver',item='Base.Pan',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='sc_tins',kind='deliver',item='Base.TinCanEmpty',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='sc_rubber_bands',kind='deliver',item='Base.RubberBand',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='sc_watch',kind='deliver',item='Base.WristWatch_Left_DigitalBlack',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sc_schoolbag',kind='deliver',item='Base.Bag_Schoolbag',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='sc_table_legs',kind='deliver',item='Base.TableLeg',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='sc_plunger',kind='deliver',item='Base.Plunger',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='sc_broom',kind='deliver',item='Base.Broom',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='sc_golf',kind='deliver',item='Base.Golfclub',n={1,2},money=0,rep=1,xp=0,minTier=5},
 {id='sc_nail_bats',kind='craft',item='Base.BaseballBat_Nails',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sc_bolt_bats',kind='craft',item='Base.BaseballBat_Metal_Bolts',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='sc_open_late',kind='survive',n={24,48},money=0,rep=1,xp=0,minTier=2},
 {id='sc_business_hours',kind='survive',n={36,60},money=0,rep=1,xp=0,minTier=3},
 {id='sc_going_concern',kind='survive',n={48,72},money=0,rep=1,xp=0,minTier=4},
 {id='sc_grand_reopening',kind='survive',n={72,96},money=0,rep=1,xp=0,sp=1,minTier=5},
}
-- v0.10.75: Gus Kowalczyk (Kowalczyk Workshop).
T.SELLS.EN={
 {item='Base.Screws',price=3,stock={5,15},tier=1},
 {item='Base.Wire',price=4,stock={1,3},tier=1},
 {item='Base.Glue',price=6,stock={1,2},tier=1},
 {item='Base.Funnel',price=5,stock={1,2},tier=1},
 {item='Base.WeldingRods',price=8,stock={2,5},tier=1},
 {item='Base.Hat_BaseballCap_AmericanTire',price=8,stock={1,1},tier=1},
 {item='Base.Wrench',price=30,stock={1,1},tier=2},
 {item='Base.LugWrench',price=25,stock={1,1},tier=2},
 {item='Base.TirePump',price=20,stock={1,1},tier=2},
 {item='Base.Jack',price=40,stock={1,1},tier=2},
 {item='Base.Epoxy',price=12,stock={1,2},tier=2},
 {item='Base.RubberHose',price=10,stock={1,2},tier=2},
 {item='Base.MechanicMag1',price=25,stock={1,1},tier=2},
 {item='Base.PipeWrench',price=45,stock={1,1},tier=3},
 {item='Base.BlowTorch',price=70,stock={1,1},tier=3},
 {item='Base.WeldingMask',price=45,stock={1,1},tier=3},
 {item='Base.NormalTire1',price=60,stock={1,2},tier=3},
 {item='Base.NormalBrake1',price=55,stock={1,2},tier=3},
 {item='Base.BookMechanic1',price=30,stock={1,1},tier=3},
 {item='Base.CarBattery1',price=90,stock={1,1},tier=4},
 {item='Base.PropaneTank',price=80,stock={1,1},tier=4},
 {item='Base.NormalSuspension1',price=75,stock={1,1},tier=4},
 {item='Base.EngineParts',price=18,stock={2,6},tier=4},
 {item='Base.MechanicMag2',price=45,stock={1,1},tier=4},
 {item='Base.Generator',price=450,stock={1,1},tier=5},
 {item='Base.CarBatteryCharger',price=160,stock={1,1},tier=5},
 {item='Base.Toolbox_Mechanic',price=120,stock={1,1},tier=5},
}
T.BUYS.EN={
 {item='Base.ScrapMetal',price=2,want={4,12}},
 {item='Base.SmallSheetMetal',price=3,want={2,6}},
 {item='Base.SheetMetal',price=6,want={1,3}},
 {item='Base.MetalPipe',price=4,want={1,4}},
 {item='Base.MetalBar',price=5,want={1,3}},
 {item='Base.ElectronicsScrap',price=2,want={3,10}},
 {item='Base.ElectricWire',price=4,want={1,4}},
 {item='Base.Hinge',price=3,want={2,4}},
 {item='Base.Doorknob',price=2,want={2,4}},
 {item='Base.Amplifier',price=10,want={1,2}},
 {item='Base.Speaker',price=6,want={1,2}},
 {item='Base.Receiver',price=12,want={1,1}},
 {item='Base.OldTire1',price=15,want={1,2}},
 {item='Base.OldCarMuffler1',price=20,want={1,1}},
 {item='Base.CarKey',price=8,want={1,3}},
 {item='Base.PetrolCan',price=20,want={1,1}},
 {item='Base.Coffee2',price=8,want={1,2}},
 {item='Base.Pickles',price=6,want={1,2}},
}
T.MISSIONS.EN={
 {id='en_door_knockers',kind='kill',n={15,25},money=0,rep=1,xp=0,minTier=2},
 {id='en_paint_scratchers',kind='kill',n={20,30},money=0,rep=1,xp=0,minTier=2},
 {id='en_bertha_dents',kind='kill',n={20,35},money=0,rep=1,xp=0,minTier=2},
 {id='en_grinder_crowd',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='en_quiet_shop',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='en_road_test',kind='kill',n={30,45},money=0,rep=1,xp=0,minTier=3},
 {id='en_junkyard_dogs',kind='kill',n={35,55},money=0,rep=1,xp=0,minTier=4},
 {id='en_tow_line',kind='kill',n={40,65},money=0,rep=1,xp=0,minTier=4},
 {id='en_redline',kind='kill',n={80,130},money=0,rep=1,xp=0,sp=1,minTier=5},
 {id='en_scrap',kind='deliver',item='Base.ScrapMetal',n={6,12},money=0,rep=1,xp=0,minTier=2},
 {id='en_small_sheets',kind='deliver',item='Base.SmallSheetMetal',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='en_sheets',kind='deliver',item='Base.SheetMetal',n={2,4},money=0,rep=1,xp=0,minTier=3},
 {id='en_pipes',kind='deliver',item='Base.MetalPipe',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='en_bars',kind='deliver',item='Base.MetalBar',n={1,3},money=0,rep=1,xp=0,minTier=3},
 {id='en_guts',kind='deliver',item='Base.ElectronicsScrap',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='en_wire',kind='deliver',item='Base.ElectricWire',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='en_hinges',kind='deliver',item='Base.Hinge',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='en_doorknobs',kind='deliver',item='Base.Doorknob',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='en_screws',kind='deliver',item='Base.Screws',n={10,20},money=0,rep=1,xp=0,minTier=2},
 {id='en_nails',kind='deliver',item='Base.Nails',n={15,30},money=0,rep=1,xp=0,minTier=2},
 {id='en_tape',kind='deliver',item='Base.DuctTape',n={1,3},money=0,rep=1,xp=0,minTier=2},
 {id='en_glue',kind='deliver',item='Base.Glue',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='en_batteries',kind='deliver',item='Base.Battery',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='en_amplifier',kind='deliver',item='Base.Amplifier',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='en_speakers',kind='deliver',item='Base.Speaker',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='en_receiver',kind='deliver',item='Base.Receiver',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='en_radio',kind='deliver',item='Base.RadioRed',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='en_old_tires',kind='deliver',item='Base.OldTire1',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='en_good_tires',kind='deliver',item='Base.NormalTire1',n={1,2},money=0,rep=1,xp=0,minTier=4},
 {id='en_muffler',kind='deliver',item='Base.OldCarMuffler1',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='en_car_battery',kind='deliver',item='Base.CarBattery1',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='en_car_keys',kind='deliver',item='Base.CarKey',n={1,3},money=0,rep=1,xp=0,minTier=2},
 {id='en_fuel',kind='deliver',item='Base.PetrolCan',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='en_engine_parts',kind='deliver',item='Base.EngineParts',n={2,4},money=0,rep=1,xp=0,minTier=4},
 {id='en_wrench',kind='deliver',item='Base.Wrench',n={1,1},money=0,rep=1,xp=0,minTier=2},
 {id='en_pliers',kind='deliver',item='Base.Pliers',n={1,1},money=0,rep=1,xp=0,minTier=2},
 {id='en_torch',kind='deliver',item='Base.BlowTorch',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='en_propane',kind='deliver',item='Base.PropaneTank',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='en_manual',kind='deliver',item='Base.MechanicMag1',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='en_coffee',kind='deliver',item='Base.Coffee2',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='en_generator',kind='deliver',item='Base.Generator',n={1,1},money=0,rep=1,xp=0,minTier=5},
 {id='en_cut_sheets',kind='craft',item='Base.SmallSheetMetal',n={4,8},money=0,rep=1,xp=0,minTier=3},
 {id='en_tire_armor',kind='craft',item='Base.Cuirass_Tire',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='en_night_shift',kind='survive',n={24,48},money=0,rep=1,xp=0,minTier=2},
 {id='en_long_haul',kind='survive',n={36,60},money=0,rep=1,xp=0,minTier=3},
 {id='en_breakdown',kind='survive',n={48,72},money=0,rep=1,xp=0,minTier=4},
 {id='en_million_miles',kind='survive',n={72,96},money=0,rep=1,xp=0,sp=1,minTier=5},
}
-- v0.10.74: Hank Redfern (Redfern Trading Post).
T.SELLS.SV={
 {item='Base.BeefJerky',price=8,stock={2,4},tier=1},
 {item='Base.MagnesiumFirestarter',price=8,stock={1,2},tier=1},
 {item='Base.Twine',price=4,stock={1,3},tier=1},
 {item='Base.FishingLine',price=6,stock={1,2},tier=1},
 {item='Base.WaterBottle',price=6,stock={1,2},tier=1},
 {item='Base.Hat_BonnieHat',price=12,stock={1,1},tier=1},
 {item='Base.Bag_FannyPackFront',price=14,stock={1,1},tier=1},
 {item='Base.Axe_Old',price=40,stock={1,1},tier=2},
 {item='Base.FishingRod',price=30,stock={1,1},tier=2},
 {item='Base.TrapSnare',price=18,stock={1,2},tier=2},
 {item='Base.Bag_NormalHikingBag',price=55,stock={1,1},tier=2},
 {item='Base.Shoes_HikingBoots',price=35,stock={1,1},tier=2},
 {item='Base.BookForaging1',price=20,stock={1,1},tier=2},
 {item='Base.Bag_TarpFramepack_Large',price=95,stock={1,1},tier=3},
 {item='Base.WoodAxe',price=140,stock={1,1},tier=3},
 {item='Base.TrapCage',price=30,stock={1,1},tier=3},
 {item='Base.KnifeFillet',price=25,stock={1,1},tier=3},
 {item='Base.BookTrapping1',price=20,stock={1,1},tier=3},
 {item='Base.SleepingBag_Green_Packed',price=60,stock={1,1},tier=3},
 {item='Base.Scythe',price=110,stock={1,1},tier=4},
 {item='Base.TentGreen_Packed',price=150,stock={1,1},tier=4},
 {item='Base.BookFishing2',price=30,stock={1,1},tier=4},
 {item='Base.Bag_HydrationBackpack',price=80,stock={1,1},tier=4},
 {item='Base.Jacket_Padded_HuntingCamo',price=70,stock={1,1},tier=4},
 {item='Base.Bag_CraftedFramepack_Large',price=230,stock={1,1},tier=5},
 {item='Base.Toolbox_Fishing',price=90,stock={1,1},tier=5},
 {item='Base.BookForaging3',price=45,stock={1,1},tier=5},
}
T.BUYS.SV={
 {item='Base.Rabbitmeat',price=6,want={1,3}},
 {item='Base.Smallbirdmeat',price=4,want={1,3}},
 {item='Base.SpottedBass',price=6,want={1,2}},
 {item='Base.BerryBlack',price=1,want={5,15}},
 {item='Base.BerryBlue',price=1,want={5,15}},
 {item='Base.MushroomGeneric1',price=2,want={3,8}},
 {item='Base.WildGarlic2',price=2,want={2,6}},
 {item='Base.PlantainDried',price=3,want={2,5}},
 {item='Base.ComfreyDried',price=3,want={2,5}},
 {item='Base.ChamomileDried',price=3,want={2,5}},
 {item='Base.Pinecone',price=1,want={4,10}},
 {item='Base.Honey',price=8,want={1,2}},
 {item='Base.Salt',price=4,want={1,2}},
 {item='Base.Teabag2',price=2,want={2,6}},
 {item='Base.FishingHook',price=2,want={3,8}},
 {item='Base.WildEggs',price=3,want={2,4}},
 {item='Base.SunflowerSeeds',price=2,want={3,8}},
 {item='Base.HerbalistMag',price=12,want={1,1}},
}
T.MISSIONS.SV={
 {id='sv_quiet_woods',kind='kill',n={15,25},money=0,rep=1,xp=0,minTier=2},
 {id='sv_trampled_snares',kind='kill',n={20,30},money=0,rep=1,xp=0,minTier=2},
 {id='sv_fire_ring',kind='kill',n={20,35},money=0,rep=1,xp=0,minTier=2},
 {id='sv_spooked_deer',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='sv_rotten_wind',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='sv_clean_water',kind='kill',n={30,45},money=0,rep=1,xp=0,minTier=3},
 {id='sv_long_winter',kind='kill',n={35,55},money=0,rep=1,xp=0,minTier=4},
 {id='sv_lost_trail',kind='kill',n={40,65},money=0,rep=1,xp=0,minTier=4},
 {id='sv_great_migration',kind='kill',n={80,130},money=0,rep=1,xp=0,sp=1,minTier=5},
 {id='sv_rabbit',kind='deliver',item='Base.Rabbitmeat',n={1,3},money=0,rep=1,xp=0,minTier=2},
 {id='sv_birds',kind='deliver',item='Base.Smallbirdmeat',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='sv_bass',kind='deliver',item='Base.SpottedBass',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='sv_blackberries',kind='deliver',item='Base.BerryBlack',n={8,16},money=0,rep=1,xp=0,minTier=2},
 {id='sv_blueberries',kind='deliver',item='Base.BerryBlue',n={8,16},money=0,rep=1,xp=0,minTier=2},
 {id='sv_mushrooms',kind='deliver',item='Base.MushroomGeneric1',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='sv_wild_garlic',kind='deliver',item='Base.WildGarlic2',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='sv_plantain',kind='deliver',item='Base.PlantainDried',n={2,5},money=0,rep=1,xp=0,minTier=2},
 {id='sv_comfrey',kind='deliver',item='Base.ComfreyDried',n={2,5},money=0,rep=1,xp=0,minTier=2},
 {id='sv_chamomile',kind='deliver',item='Base.ChamomileDried',n={2,5},money=0,rep=1,xp=0,minTier=2},
 {id='sv_pinecones',kind='deliver',item='Base.Pinecone',n={6,12},money=0,rep=1,xp=0,minTier=2},
 {id='sv_honey',kind='deliver',item='Base.Honey',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sv_salt',kind='deliver',item='Base.Salt',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sv_tea',kind='deliver',item='Base.Teabag2',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='sv_hooks',kind='deliver',item='Base.FishingHook',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='sv_eggs',kind='deliver',item='Base.WildEggs',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='sv_sunflower',kind='deliver',item='Base.SunflowerSeeds',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='sv_herbalist',kind='deliver',item='Base.HerbalistMag',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='sv_twine',kind='deliver',item='Base.Twine',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='sv_rope',kind='deliver',item='Base.Rope',n={1,3},money=0,rep=1,xp=0,minTier=2},
 {id='sv_matches',kind='deliver',item='Base.Matches',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='sv_lighter',kind='deliver',item='Base.Lighter',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sv_tarp',kind='deliver',item='Base.Tarp',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sv_carrot_seeds',kind='deliver',item='Base.CarrotBagSeed2',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sv_tomato_seeds',kind='deliver',item='Base.TomatoBagSeed2',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sv_leather',kind='deliver',item='Base.LeatherStrips',n={3,6},money=0,rep=1,xp=0,minTier=3},
 {id='sv_firestarter',kind='deliver',item='Base.DryFirestarterBlock',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sv_compass',kind='deliver',item='Base.CompassDirectional',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='sv_venison',kind='deliver',item='Base.Venison',n={1,2},money=0,rep=1,xp=0,minTier=4},
 {id='sv_net',kind='deliver',item='Base.FishingNet',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='sv_duffel',kind='deliver',item='Base.Bag_DuffelBag',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='sv_hiking_bag',kind='deliver',item='Base.Bag_NormalHikingBag',n={1,1},money=0,rep=1,xp=0,minTier=5},
 {id='sv_stick_traps',kind='craft',item='Base.TrapStick',n={2,3},money=0,rep=1,xp=0,minTier=3},
 {id='sv_rods',kind='craft',item='Base.CraftedFishingRod',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sv_sleep_rough',kind='survive',n={24,48},money=0,rep=1,xp=0,minTier=2},
 {id='sv_three_fires',kind='survive',n={36,60},money=0,rep=1,xp=0,minTier=3},
 {id='sv_no_roof',kind='survive',n={48,72},money=0,rep=1,xp=0,minTier=4},
 {id='sv_full_moon',kind='survive',n={72,96},money=0,rep=1,xp=0,sp=1,minTier=5},
}
-- v0.10.74: Hollis and Silas never sell the same weapon or ammunition (tools/patch_pools_1074.py).
-- v0.10.73: Sgt. Roy Hollis (Hollis Army Surplus).
T.SELLS.VG={
 {item='Base.Hat_BeretArmy',price=15,stock={1,2},tier=1},
 {item='Base.Tshirt_ArmyGreen',price=10,stock={1,3},tier=1},
 {item='Base.Trousers_ArmyService',price=18,stock={1,2},tier=1},
 {item='Base.Gloves_FingerlessGloves',price=8,stock={1,3},tier=1},
 {item='Base.CanteenMilitary',price=20,stock={1,2},tier=1},
 {item='Base.WaterRationCan',price=12,stock={2,4},tier=1},
 {item='Base.Shoes_ArmyBoots',price=35,stock={1,1},tier=2},
 {item='Base.Jacket_ArmyCamoGreen',price=40,stock={1,1},tier=2},
 {item='Base.Bag_ALICE_BeltSus',price=25,stock={1,1},tier=2},
 {item='Base.Crowbar',price=40,stock={1,1},tier=2},
 {item='Base.EntrenchingTool',price=45,stock={1,1},tier=2},
 {item='Base.FightingKnife',price=40,stock={1,1},tier=2},
 {item='Base.Hat_Army',price=50,stock={1,1},tier=3},
 {item='Base.WalkieTalkie3',price=45,stock={1,1},tier=3},
 {item='Base.Bag_ALICEpack',price=90,stock={1,1},tier=3},
 {item='Base.Sledgehammer',price=110,stock={1,1},tier=3},
 {item='Base.Hat_GasMask',price=60,stock={1,1},tier=3},
 {item='Base.Vest_BulletArmy',price=190,stock={1,1},tier=4},
 {item='Base.Bag_ALICEpack_Army',price=170,stock={1,1},tier=4},
 {item='Base.Pistol2',price=160,stock={1,1},tier=4},
 {item='Base.45Clip',price=35,stock={1,2},tier=4},
 {item='Base.Bullets45Box',price=35,stock={1,2},tier=4},
 {item='Base.WalkieTalkie5',price=120,stock={1,1},tier=4},
 {item='Base.Bag_Military',price=240,stock={1,1},tier=5},
 {item='Base.AssaultRifle',price=420,stock={1,1},tier=5},
 {item='Base.556Clip',price=60,stock={1,2},tier=5},
 {item='Base.556Box',price=70,stock={1,2},tier=5},
}
T.BUYS.VG={
 {item='Base.Nails',price=1,want={10,30}},
 {item='Base.Plank',price=2,want={3,8}},
 {item='Base.SheetMetal',price=6,want={1,3}},
 {item='Base.ScrapMetal',price=2,want={4,10}},
 {item='Base.DuctTape',price=6,want={1,3}},
 {item='Base.Rope',price=4,want={1,3}},
 {item='Base.Tarp',price=8,want={1,2}},
 {item='Base.TinnedBeans',price=4,want={2,6}},
 {item='Base.CannedBolognese',price=4,want={2,5}},
 {item='Base.Bandage',price=3,want={2,6}},
 {item='Base.Battery',price=3,want={2,4}},
 {item='Base.Necklace_DogTag',price=10,want={1,3}},
 {item='Base.MilitaryMedal',price=15,want={1,1}},
 {item='Base.Coffee2',price=8,want={1,2}},
 {item='Base.Bullets45',price=2,want={8,20}},
 {item='Base.556Bullets',price=2,want={8,24}},
 {item='Base.Pistol2',price=70,want={1,1}},
 {item='Base.AssaultRifle',price=160,want={1,1}},
}
T.MISSIONS.VG={
 {id='vg_front_door',kind='kill',n={20,30},money=0,rep=1,xp=0,minTier=2},
 {id='vg_roll_call',kind='kill',n={20,35},money=0,rep=1,xp=0,minTier=2},
 {id='vg_hold_line',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=2},
 {id='vg_breach',kind='kill',n={30,45},money=0,rep=1,xp=0,minTier=3},
 {id='vg_meat_grinder',kind='kill',n={30,50},money=0,rep=1,xp=0,minTier=3},
 {id='vg_iron_wall',kind='kill',n={35,55},money=0,rep=1,xp=0,minTier=3},
 {id='vg_no_retreat',kind='kill',n={45,70},money=0,rep=1,xp=0,minTier=4},
 {id='vg_last_stand',kind='kill',n={50,80},money=0,rep=1,xp=0,minTier=4},
 {id='vg_operation_hammer',kind='kill',n={100,160},money=0,rep=1,xp=0,sp=1,minTier=5},
 {id='vg_nails',kind='deliver',item='Base.Nails',n={15,30},money=0,rep=1,xp=0,minTier=2},
 {id='vg_planks',kind='deliver',item='Base.Plank',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='vg_scrap',kind='deliver',item='Base.ScrapMetal',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='vg_tape',kind='deliver',item='Base.DuctTape',n={1,3},money=0,rep=1,xp=0,minTier=2},
 {id='vg_rope',kind='deliver',item='Base.Rope',n={1,3},money=0,rep=1,xp=0,minTier=2},
 {id='vg_twine',kind='deliver',item='Base.Twine',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='vg_beans',kind='deliver',item='Base.TinnedBeans',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='vg_corn',kind='deliver',item='Base.CannedCorn',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='vg_bolognese',kind='deliver',item='Base.CannedBolognese',n={2,5},money=0,rep=1,xp=0,minTier=2},
 {id='vg_bandages',kind='deliver',item='Base.Bandage',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='vg_batteries',kind='deliver',item='Base.Battery',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='vg_coffee',kind='deliver',item='Base.Coffee2',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='vg_torch',kind='deliver',item='Base.HandTorch',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='vg_sheet',kind='deliver',item='Base.SheetMetal',n={1,3},money=0,rep=1,xp=0,minTier=3},
 {id='vg_tarp',kind='deliver',item='Base.Tarp',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='vg_hammer',kind='deliver',item='Base.Hammer',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='vg_saw',kind='deliver',item='Base.Saw',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='vg_nails_box',kind='deliver',item='Base.NailsBox',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='vg_dog_tags',kind='deliver',item='Base.Necklace_DogTag',n={1,3},money=0,rep=1,xp=0,minTier=3},
 {id='vg_medal',kind='deliver',item='Base.MilitaryMedal',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='vg_boots',kind='deliver',item='Base.Shoes_ArmyBoots',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='vg_gloves',kind='deliver',item='Base.Gloves_LeatherGloves',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='vg_whistle',kind='deliver',item='Base.Whistle',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='vg_crowbar',kind='deliver',item='Base.Crowbar',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='vg_hand_axe',kind='deliver',item='Base.HandAxe',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='vg_canteen',kind='deliver',item='Base.CanteenMilitary',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='vg_radio',kind='deliver',item='Base.WalkieTalkie2',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='vg_helmet',kind='deliver',item='Base.Hat_Army',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='vg_gas_mask',kind='deliver',item='Base.Hat_GasMask',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='vg_sledge',kind='deliver',item='Base.Sledgehammer',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='vg_alice',kind='deliver',item='Base.Bag_ALICEpack',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='vg_flak',kind='deliver',item='Base.Vest_BulletArmy',n={1,1},money=0,rep=1,xp=0,minTier=5},
 {id='vg_pikes',kind='craft',item='Base.SpearCrafted',n={2,4},money=0,rep=1,xp=0,minTier=3},
 {id='vg_lumber',kind='craft',item='Base.Plank',n={8,14},money=0,rep=1,xp=0,minTier=3},
 {id='vg_night_watch',kind='survive',n={24,48},money=0,rep=1,xp=0,minTier=2},
 {id='vg_double_shift',kind='survive',n={36,60},money=0,rep=1,xp=0,minTier=3},
 {id='vg_dug_in',kind='survive',n={48,72},money=0,rep=1,xp=0,minTier=4},
 {id='vg_long_haul',kind='survive',n={72,96},money=0,rep=1,xp=0,sp=1,minTier=5},
}
-- v0.10.67: Silas Crane (Crane Gunsmithing).
T.SELLS.MK={
 {item='Base.Bullets38Box',price=20,stock={1,3},tier=1},
 {item='Base.Bullets9mmBox',price=22,stock={1,3},tier=1},
 {item='Base.ShotgunShellsBox',price=24,stock={1,3},tier=1},
 {item='Base.Hat_EarMuffs',price=12,stock={1,2},tier=1},
 {item='Base.Glasses_Shooting',price=12,stock={1,2},tier=1},
 {item='Base.AmmoStraps',price=15,stock={1,2},tier=1},
 {item='Base.HuntingMag1',price=10,stock={1,2},tier=1},
 {item='Base.Revolver_Short',price=70,stock={1,1},tier=2},
 {item='Base.Pistol',price=90,stock={1,1},tier=2},
 {item='Base.9mmClip',price=25,stock={1,2},tier=2},
 {item='Base.DoubleBarrelShotgun',price=110,stock={1,1},tier=2},
 {item='Base.x2Scope',price=35,stock={1,1},tier=2},
 {item='Base.BookAiming1',price=20,stock={1,1},tier=2},
 {item='Base.Revolver',price=120,stock={1,1},tier=3},
 {item='Base.Bullets357Box',price=30,stock={1,2},tier=3},
 {item='Base.Shotgun',price=150,stock={1,1},tier=3},
 {item='Base.L94_Rifle',price=170,stock={1,1},tier=3},
 {item='Base.3030Box',price=34,stock={1,2},tier=3},
 {item='Base.x4Scope',price=60,stock={1,1},tier=3},
 {item='Base.RedDot',price=50,stock={1,1},tier=3},
 {item='Base.HuntingRifle',price=220,stock={1,1},tier=4},
 {item='Base.308Box',price=40,stock={1,2},tier=4},
 {item='Base.Revolver_Long',price=180,stock={1,1},tier=4},
 {item='Base.Bullets44Box',price=38,stock={1,2},tier=4},
 {item='Base.x8Scope',price=110,stock={1,1},tier=4},
 {item='Base.MSR7T_Rifle',price=400,stock={1,1},tier=5},
 {item='Base.Pistol3',price=260,stock={1,1},tier=5},
 {item='Base.44Clip',price=45,stock={1,2},tier=5},
}
T.BUYS.MK={
 {item='Base.GunPowder',price=4,want={2,6}},
 {item='Base.ScrapMetal',price=2,want={4,10}},
 {item='Base.SmallSheetMetal',price=3,want={2,6}},
 {item='Base.MetalPipe',price=4,want={1,3}},
 {item='Base.Screws',price=2,want={3,8}},
 {item='Base.File',price=8,want={1,2}},
 {item='Base.Pliers',price=8,want={1,2}},
 {item='Base.LeatherStrips',price=2,want={3,8}},
 {item='Base.Bullets9mm',price=1,want={10,30}},
 {item='Base.ShotgunShells',price=1,want={8,24}},
 {item='Base.Bullets38',price=1,want={10,30}},
 {item='Base.308Bullets',price=2,want={6,20}},
 {item='Base.Tobacco',price=5,want={1,3}},
 {item='Base.Coffee2',price=8,want={1,2}},
 {item='Base.Whiskey',price=8,want={1,2}},
 {item='Base.HuntingMag2',price=6,want={1,1}},
 {item='Base.Gloves_LeatherGloves',price=6,want={1,2}},
 {item='Base.AlcoholWipes',price=2,want={2,6}},
}
T.MISSIONS.MK={
 {id='mk_range',kind='kill',n={15,25},money=0,rep=1,xp=0,minTier=2},
 {id='mk_porch',kind='kill',n={20,30},money=0,rep=1,xp=0,minTier=2},
 {id='mk_deer_stand',kind='kill',n={20,35},money=0,rep=1,xp=0,minTier=2},
 {id='mk_gun_store',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='mk_lodge',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='mk_quarry',kind='kill',n={30,45},money=0,rep=1,xp=0,minTier=3},
 {id='mk_armory',kind='kill',n={35,55},money=0,rep=1,xp=0,minTier=4},
 {id='mk_overpass',kind='kill',n={40,65},money=0,rep=1,xp=0,minTier=4},
 {id='mk_cull',kind='kill',n={80,130},money=0,rep=1,xp=0,sp=1,minTier=5},
 {id='mk_powder',kind='deliver',item='Base.GunPowder',n={2,5},money=0,rep=1,xp=0,minTier=2},
 {id='mk_scrap',kind='deliver',item='Base.ScrapMetal',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='mk_screws',kind='deliver',item='Base.Screws',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='mk_strips',kind='deliver',item='Base.LeatherStrips',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='mk_nines',kind='deliver',item='Base.Bullets9mm',n={12,24},money=0,rep=1,xp=0,minTier=2},
 {id='mk_shells',kind='deliver',item='Base.ShotgunShells',n={10,20},money=0,rep=1,xp=0,minTier=2},
 {id='mk_thirty_eights',kind='deliver',item='Base.Bullets38',n={12,24},money=0,rep=1,xp=0,minTier=2},
 {id='mk_tobacco',kind='deliver',item='Base.Tobacco',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='mk_coffee',kind='deliver',item='Base.Coffee2',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='mk_wipes',kind='deliver',item='Base.AlcoholWipes',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='mk_matches',kind='deliver',item='Base.Matches',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='mk_hunting_mag',kind='deliver',item='Base.HuntingMag2',n={1,1},money=0,rep=1,xp=0,minTier=2},
 {id='mk_gloves',kind='deliver',item='Base.Gloves_LeatherGloves',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='mk_sheet',kind='deliver',item='Base.SmallSheetMetal',n={2,4},money=0,rep=1,xp=0,minTier=3},
 {id='mk_pipe',kind='deliver',item='Base.MetalPipe',n={1,3},money=0,rep=1,xp=0,minTier=3},
 {id='mk_file',kind='deliver',item='Base.File',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='mk_pliers',kind='deliver',item='Base.Pliers',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='mk_wrench',kind='deliver',item='Base.Wrench',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='mk_hammer',kind='deliver',item='Base.BallPeenHammer',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='mk_thirty_aught',kind='deliver',item='Base.308Bullets',n={8,16},money=0,rep=1,xp=0,minTier=3},
 {id='mk_whiskey',kind='deliver',item='Base.Whiskey',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='mk_goggles',kind='deliver',item='Base.Glasses_SafetyGoggles',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='mk_protectors',kind='deliver',item='Base.Hat_EarMuff_Protectors',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='mk_orange',kind='deliver',item='Base.Vest_Hunting_Orange',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='mk_case',kind='deliver',item='Base.Bag_ProtectiveCaseSmall',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='mk_hunting_mag3',kind='deliver',item='Base.HuntingMag3',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='mk_sawn_off',kind='deliver',item='Base.ShotgunSawnoff',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='mk_camo',kind='deliver',item='Base.Jacket_HuntingCamo',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='mk_gun_light',kind='deliver',item='Base.GunLight',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='mk_laser',kind='deliver',item='Base.Laser',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='mk_recoil_pad',kind='deliver',item='Base.RecoilPad',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='mk_choke',kind='deliver',item='Base.ChokeTubeImproved',n={1,1},money=0,rep=1,xp=0,minTier=5},
 {id='mk_load_nines',kind='craft',item='Base.Bullets9mm',n={20,40},money=0,rep=1,xp=0,minTier=3},
 {id='mk_load_shells',kind='craft',item='Base.ShotgunShells',n={12,24},money=0,rep=1,xp=0,minTier=3},
 {id='mk_patience',kind='survive',n={24,48},money=0,rep=1,xp=0,minTier=2},
 {id='mk_long_watch',kind='survive',n={48,48},money=0,rep=1,xp=0,minTier=3},
 {id='mk_blind',kind='survive',n={72,72},money=0,rep=1,xp=0,minTier=4},
 {id='mk_season',kind='survive',n={96,96},money=0,rep=1,xp=0,sp=1,minTier=5},
}
-- v0.10.65: Kade "Wraith" (The Back Door).
T.SELLS.SH={
 {item='Base.CigarettePack',price=10,stock={2,5},tier=1},
 {item='Base.Chocolate',price=5,stock={2,6},tier=1},
 {item='Base.Whiskey',price=18,stock={1,3},tier=1},
 {item='Base.Garbagebag',price=2,stock={4,10},tier=1},
 {item='Base.SheetRope',price=8,stock={1,3},tier=1},
 {item='Base.Screwdriver',price=12,stock={1,2},tier=1},
 {item='Base.KitchenKnife',price=10,stock={1,3},tier=1},
 {item='Base.KnifePocket',price=12,stock={1,2},tier=1},
 {item='Base.SwitchKnife',price=25,stock={1,2},tier=2},
 {item='Base.HuntingKnife',price=30,stock={1,2},tier=2},
 {item='Base.Crowbar',price=35,stock={1,1},tier=2},
 {item='Base.Hat_BalaclavaFace',price=20,stock={1,2},tier=2},
 {item='Base.Gloves_LeatherGlovesBlack',price=20,stock={1,2},tier=2},
 {item='Base.Firecracker',price=10,stock={2,4},tier=2},
 {item='Base.NoiseTrap',price=25,stock={1,2},tier=2},
 {item='Base.Machete',price=70,stock={1,1},tier=3},
 {item='Base.HandAxe',price=55,stock={1,1},tier=3},
 {item='Base.SmokeBomb',price=40,stock={1,2},tier=3},
 {item='Base.Bag_DuffelBagTINT',price=45,stock={1,1},tier=3},
 {item='Base.Magazine_Crime',price=15,stock={1,2},tier=3},
 {item='Base.Pistol',price=150,stock={1,1},tier=4},
 {item='Base.9mmClip',price=40,stock={1,2},tier=4},
 {item='Base.Bullets9mmBox',price=60,stock={1,2},tier=4},
 {item='Base.Bag_BigHikingBag',price=200,stock={1,1},tier=5},
 {item='Base.Katana',price=260,stock={1,1},tier=5},
}
T.BUYS.SH={
 {item='Base.CigaretteSingle',price=2,want={3,8}},
 {item='Base.CannedSardines',price=3,want={2,6}},
 {item='Base.Crisps',price=2,want={2,6}},
 {item='Base.BeerCan',price=2,want={2,6}},
 {item='Base.Wine',price=6,want={1,3}},
 {item='Base.KeyRing',price=3,want={1,4}},
 {item='Base.CarKey',price=8,want={1,2}},
 {item='Base.Paperclip',price=1,want={4,10}},
 {item='Base.Disc_Retail',price=4,want={1,3}},
 {item='Base.Headphones',price=6,want={1,2}},
 {item='Base.Earbuds',price=4,want={1,2}},
 {item='Base.WristWatch_Left_DigitalBlack',price=6,want={1,2}},
 {item='Base.Glasses_Sun',price=4,want={1,2}},
 {item='Base.Magazine_Crime',price=3,want={1,2}},
 {item='Base.Thread',price=2,want={2,5}},
 {item='Base.Needle',price=2,want={1,3}},
 {item='Base.RippedSheets',price=1,want={4,10}},
 {item='Base.Screwdriver',price=5,want={1,2}},
}
T.MISSIONS.SH={
 {id='sh_alley',kind='kill',n={15,25},money=0,rep=1,xp=0,minTier=2},
 {id='sh_quiet_street',kind='kill',n={20,30},money=0,rep=1,xp=0,minTier=2},
 {id='sh_night_walk',kind='kill',n={20,35},money=0,rep=1,xp=0,minTier=2},
 {id='sh_rooftops',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='sh_back_road',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='sh_tunnel',kind='kill',n={30,45},money=0,rep=1,xp=0,minTier=3},
 {id='sh_bell_tower',kind='kill',n={35,55},money=0,rep=1,xp=0,minTier=4},
 {id='sh_mall_basement',kind='kill',n={40,65},money=0,rep=1,xp=0,minTier=4},
 {id='sh_purge',kind='kill',n={80,130},money=0,rep=1,xp=0,sp=1,minTier=5},
 {id='sh_keys',kind='deliver',item='Base.KeyRing',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='sh_paperclips',kind='deliver',item='Base.Paperclip',n={5,10},money=0,rep=1,xp=0,minTier=2},
 {id='sh_bags',kind='deliver',item='Base.Garbagebag',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='sh_sheets',kind='deliver',item='Base.RippedSheets',n={6,12},money=0,rep=1,xp=0,minTier=2},
 {id='sh_thread',kind='deliver',item='Base.Thread',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='sh_needles',kind='deliver',item='Base.Needle',n={1,3},money=0,rep=1,xp=0,minTier=2},
 {id='sh_sardines',kind='deliver',item='Base.CannedSardines',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='sh_crisps',kind='deliver',item='Base.Crisps',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='sh_sweets',kind='deliver',item='Base.Lollipop',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='sh_candles',kind='deliver',item='Base.Candle',n={2,5},money=0,rep=1,xp=0,minTier=2},
 {id='sh_matches',kind='deliver',item='Base.Matches',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='sh_notebook',kind='deliver',item='Base.Notebook',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='sh_crime_mag',kind='deliver',item='Base.Magazine_Crime',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='sh_music',kind='deliver',item='Base.Disc_Retail',n={1,3},money=0,rep=1,xp=0,minTier=2},
 {id='sh_headphones',kind='deliver',item='Base.Headphones',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='sh_earbuds',kind='deliver',item='Base.Earbuds',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sh_car_key',kind='deliver',item='Base.CarKey',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='sh_watch',kind='deliver',item='Base.WristWatch_Left_DigitalBlack',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='sh_shades',kind='deliver',item='Base.Glasses_Sun',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sh_wine',kind='deliver',item='Base.Wine',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sh_screwdriver',kind='deliver',item='Base.Screwdriver',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sh_tarp',kind='deliver',item='Base.Tarp',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sh_rope',kind='deliver',item='Base.Rope',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sh_schoolbag',kind='deliver',item='Base.Bag_Schoolbag',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sh_kids_book',kind='deliver',item='Base.BookFirstAid1',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='sh_clinic_door',kind='deliver',item='Base.Bandage',n={3,6},money=0,rep=1,xp=0,minTier=3},
 {id='sh_sleep',kind='deliver',item='Base.PillsSleepingTablets',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sh_crowbar',kind='deliver',item='Base.Crowbar',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='sh_balaclava',kind='deliver',item='Base.Hat_BalaclavaFull',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='sh_gloves',kind='deliver',item='Base.Gloves_LeatherGlovesBlack',n={1,2},money=0,rep=1,xp=0,minTier=4},
 {id='sh_boots',kind='deliver',item='Base.Shoes_BlackBoots',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='sh_smoke',kind='deliver',item='Base.SmokeBomb',n={1,2},money=0,rep=1,xp=0,minTier=5},
 {id='sh_sheet_rope',kind='craft',item='Base.SheetRope',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='sh_noise',kind='craft',item='Base.NoiseTrap',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='sh_lie_low',kind='survive',n={24,48},money=0,rep=1,xp=0,minTier=2},
 {id='sh_unseen',kind='survive',n={48,48},money=0,rep=1,xp=0,minTier=3},
 {id='sh_ghost',kind='survive',n={72,72},money=0,rep=1,xp=0,minTier=4},
 {id='sh_vanish',kind='survive',n={96,96},money=0,rep=1,xp=0,sp=1,minTier=5},
}
-- v0.10.63: Major Irene Volk (Volk Logistics).
T.SELLS.TC={
 {item='Base.Battery',price=6,stock={3,8},tier=1},
 {item='Base.Matches',price=3,stock={3,8},tier=1},
 {item='Base.Lighter',price=6,stock={2,5},tier=1},
 {item='Base.DuctTape',price=10,stock={2,5},tier=1},
 {item='Base.Rope',price=12,stock={1,4},tier=1},
 {item='Base.HandTorch',price=15,stock={1,3},tier=1},
 {item='Base.TinnedBeans',price=8,stock={3,8},tier=1},
 {item='Base.CanteenMilitaryFull',price=20,stock={1,3},tier=1},
 {item='Base.WalkieTalkie2',price=30,stock={1,2},tier=2},
 {item='Base.CompassDirectional',price=25,stock={1,2},tier=2},
 {item='Base.FlashLight_AngleHead_Army',price=30,stock={1,2},tier=2},
 {item='Base.Bag_Satchel_Military',price=40,stock={1,2},tier=2},
 {item='Base.Book_Military',price=25,stock={1,2},tier=2},
 {item='Base.Padlock',price=20,stock={1,3},tier=2},
 {item='Base.WalkieTalkie4',price=60,stock={1,1},tier=3},
 {item='Base.Bag_ALICEpack_Army',price=90,stock={1,1},tier=3},
 {item='Base.Hat_Army',price=35,stock={1,2},tier=3},
 {item='Base.FirstAidKit_Military',price=90,stock={1,1},tier=3},
 {item='Base.ElectronicsMag4',price=70,stock={1,1},tier=3},
 {item='Base.Vest_BulletArmy',price=120,stock={1,1},tier=4},
 {item='Base.WalkieTalkie5',price=110,stock={1,1},tier=4},
 {item='Base.Hat_GasMask',price=60,stock={1,1},tier=4},
 {item='Base.HamRadio1',price=180,stock={1,1},tier=4},
 {item='Base.Bag_Military',price=250,stock={1,1},tier=5},
}
T.BUYS.TC={
 {item='Base.Battery',price=3,want={4,10}},
 {item='Base.ElectronicsScrap',price=2,want={6,15}},
 {item='Base.ElectricWire',price=4,want={3,8}},
 {item='Base.WalkieTalkie1',price=8,want={1,3}},
 {item='Base.RadioRed',price=10,want={1,2}},
 {item='Base.MuldraughMap',price=6,want={1,1}},
 {item='Base.WestpointMap',price=6,want={1,1}},
 {item='Base.RiversideMap',price=6,want={1,1}},
 {item='Base.RosewoodMap',price=6,want={1,1}},
 {item='Base.MarchRidgeMap',price=6,want={1,1}},
 {item='Base.LouisvilleMap1',price=10,want={1,1}},
 {item='Base.Notebook',price=2,want={2,6}},
 {item='Base.Pencil',price=1,want={3,8}},
 {item='Base.DuctTape',price=5,want={2,5}},
 {item='Base.Twine',price=2,want={2,6}},
 {item='Base.PetrolCan',price=15,want={1,2}},
 {item='Base.Book_MilitaryHistory',price=6,want={1,2}},
 {item='Base.CanteenMilitary',price=6,want={1,2}},
}
T.MISSIONS.TC={
 {id='tc_night_ops',kind='kill',n={20,30},money=0,rep=1,xp=0,minTier=2},
 {id='tc_patrol',kind='kill',n={20,35},money=0,rep=1,xp=0,minTier=2},
 {id='tc_bridge',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='tc_escort_medic',kind='kill',n={25,40},money=0,rep=1,xp=0,minTier=3},
 {id='tc_radio_tower',kind='kill',n={30,45},money=0,rep=1,xp=0,minTier=3},
 {id='tc_perimeter',kind='kill',n={30,50},money=0,rep=1,xp=0,minTier=3},
 {id='tc_supply_drop',kind='kill',n={35,55},money=0,rep=1,xp=0,minTier=4},
 {id='tc_convoy',kind='kill',n={40,70},money=0,rep=1,xp=0,minTier=4},
 {id='tc_purge',kind='kill',n={80,140},money=0,rep=1,xp=0,sp=1,minTier=5},
 {id='tc_batteries',kind='deliver',item='Base.Battery',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='tc_tape',kind='deliver',item='Base.DuctTape',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='tc_rope',kind='deliver',item='Base.Rope',n={2,3},money=0,rep=1,xp=0,minTier=2},
 {id='tc_scrap',kind='deliver',item='Base.ElectronicsScrap',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='tc_walkie',kind='deliver',item='Base.WalkieTalkie1',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='tc_map_muldraugh',kind='deliver',item='Base.MuldraughMap',n={1,1},money=0,rep=1,xp=0,minTier=2},
 {id='tc_map_westpoint',kind='deliver',item='Base.WestpointMap',n={1,1},money=0,rep=1,xp=0,minTier=2},
 {id='tc_notebooks',kind='deliver',item='Base.Notebook',n={2,4},money=0,rep=1,xp=0,minTier=2},
 {id='tc_pencils',kind='deliver',item='Base.Pencil',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='tc_whistles',kind='deliver',item='Base.Whistle',n={1,2},money=0,rep=1,xp=0,minTier=2},
 {id='tc_rations',kind='deliver',item='Base.TinnedBeans',n={4,8},money=0,rep=1,xp=0,minTier=2},
 {id='tc_candles',kind='deliver',item='Base.Candle',n={3,6},money=0,rep=1,xp=0,minTier=2},
 {id='tc_history',kind='deliver',item='Base.Book_MilitaryHistory',n={1,1},money=0,rep=1,xp=0,minTier=2},
 {id='tc_wire',kind='deliver',item='Base.ElectricWire',n={2,4},money=0,rep=1,xp=0,minTier=3},
 {id='tc_map_riverside',kind='deliver',item='Base.RiversideMap',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='tc_map_rosewood',kind='deliver',item='Base.RosewoodMap',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='tc_map_marchridge',kind='deliver',item='Base.MarchRidgeMap',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='tc_fuel',kind='deliver',item='Base.PetrolCan',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='tc_padlocks',kind='deliver',item='Base.Padlock',n={2,3},money=0,rep=1,xp=0,minTier=3},
 {id='tc_tarps',kind='deliver',item='Base.Tarp',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='tc_canteens',kind='deliver',item='Base.CanteenMilitary',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='tc_manual',kind='deliver',item='Base.Book_Military',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='tc_clinic_radio',kind='deliver',item='Base.WalkieTalkie2',n={1,1},money=0,rep=1,xp=0,minTier=3},
 {id='tc_map_louisville',kind='deliver',item='Base.LouisvilleMap1',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='tc_mil_radio',kind='deliver',item='Base.WalkieTalkie4',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='tc_gasmask',kind='deliver',item='Base.Hat_GasMask',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='tc_generator_mag',kind='deliver',item='Base.ElectronicsMag4',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='tc_sheet_metal',kind='deliver',item='Base.SheetMetal',n={2,4},money=0,rep=1,xp=0,minTier=4},
 {id='tc_clinic_kit',kind='deliver',item='Base.FirstAidKit_Military',n={1,1},money=0,rep=1,xp=0,minTier=4},
 {id='tc_armour',kind='deliver',item='Base.Vest_BulletArmy',n={1,1},money=0,rep=1,xp=0,minTier=5},
 {id='tc_ham_radio',kind='deliver',item='Base.HamRadio1',n={1,1},money=0,rep=1,xp=0,sp=1,minTier=5},
 {id='tc_field_radio',kind='craft',item='Base.WalkieTalkieMakeShift',n={1,2},money=0,rep=1,xp=0,minTier=3},
 {id='tc_planks',kind='craft',item='Base.Plank',n={6,12},money=0,rep=1,xp=0,minTier=2},
 {id='tc_hold',kind='survive',n={24,48},money=0,rep=1,xp=0,minTier=2},
 {id='tc_overwatch',kind='survive',n={48,72},money=0,rep=1,xp=0,minTier=4},
 {id='tc_recon',kind='survive',n={72,96},money=0,rep=1,xp=0,sp=1,minTier=5},
 {id='tc_clinic_fuel',kind='deliver',item='Base.PetrolCan',n={1,1},money=0,rep=1,xp=0,minTier=2},
 {id='tc_clinic_watch',kind='survive',n={12,24},money=0,rep=1,xp=0,minTier=2},
}
-- v0.10.103: more to say. Every trader talks and writes about the others (their history, true to T.STANCE);
-- Hart, Volk, Kade and Crane get 12 chats, 6 tips, 12 lines and 2 grudges more, Hollis, Hank, Gus and Dusty
-- new everyday chats, tips and lines (tools/parts_10103/traders_10103.py).
do
 T.SAY.MD.Talk=36;T.AMBIENT.MD.Chat=27;T.AMBIENT.MD.Tip=16;T.AMBIENT.MD.Grudge=6
 T.SAY.TC.Talk=36;T.AMBIENT.TC.Chat=27;T.AMBIENT.TC.Tip=16;T.AMBIENT.TC.Grudge=6
 T.SAY.SH.Talk=36;T.AMBIENT.SH.Chat=27;T.AMBIENT.SH.Tip=16;T.AMBIENT.SH.Grudge=6
 T.SAY.MK.Talk=36;T.AMBIENT.MK.Chat=27;T.AMBIENT.MK.Tip=16;T.AMBIENT.MK.Grudge=6
 T.SAY.VG.Talk=30;T.AMBIENT.VG.Chat=20;T.AMBIENT.VG.Tip=13;T.AMBIENT.VG.Grudge=4
 T.SAY.SV.Talk=30;T.AMBIENT.SV.Chat=20;T.AMBIENT.SV.Tip=13;T.AMBIENT.SV.Grudge=4
 T.SAY.EN.Talk=30;T.AMBIENT.EN.Chat=20;T.AMBIENT.EN.Tip=13;T.AMBIENT.EN.Grudge=4
 T.SAY.SC.Talk=30;T.AMBIENT.SC.Chat=20;T.AMBIENT.SC.Tip=13;T.AMBIENT.SC.Grudge=4
end
function T.Get(id) return T.TRADERS[id] end
function T.Active(id) local t=T.TRADERS[id];return t~=nil and t.active==true end
-- Survivor PDA 1.0.4f: item types a player cannot tell apart (the same name in the game): a trader buying or asking
-- for one of them takes any of its group (zombies carry the male / female dog tags and wallets, a forged hammer is a
-- hammer...). Never bags (they hold things), subject books or magazines, berries or other look-alikes - except the
-- two garbage bags (1.0.9: a bag with something inside is kept anyway).
T.SAME={
 {'Base.Necklace_DogTag','Base.Necklace_DogTag_Female','Base.Necklace_DogTag_Male'},
 {'Base.Wallet','Base.Wallet_Female','Base.Wallet_Male'},
 {'Base.WristWatch_Left_DigitalBlack','Base.WristWatch_Left_DigitalRed','Base.WristWatch_Right_DigitalBlack','Base.WristWatch_Right_DigitalRed'},
 {'Base.CanteenMilitary','Base.CanteenMilitaryFull','Base.Canteen','Base.CanteenClay'},   -- every B42 'Canteen' (a filled one keeps its type)
 {'Base.Magazine_Health','Base.Magazine_Health_New'},{'Base.Magazine_Humor','Base.Magazine_Humor_New'},{'Base.Magazine_Crime','Base.Magazine_Crime_New'},
 {'Base.Gloves_LeatherGloves','Base.Gloves_LeatherGlovesBlack','Base.Gloves_LeatherGlovesBrown'},
 {'Base.MushroomGeneric1','Base.MushroomGeneric2','Base.MushroomGeneric3','Base.MushroomGeneric4','Base.MushroomGeneric5','Base.MushroomGeneric6','Base.MushroomGeneric7','Base.MushroomsButton'},
 {'Base.OldTire1','Base.OldTire2','Base.OldTire3'},
 {'Base.OldCarMuffler1','Base.OldCarMuffler2','Base.OldCarMuffler3'},
 {'Base.Screwdriver','Base.Screwdriver_Old'},
 {'Base.Tweezers','Base.Tweezers_Forged'},
 {'Base.ComicBook','Base.ComicBook_Retail'},
 {'Base.KeyRing','Base.KeyRing_CarDealer'},
 {'Base.Garbagebag','Base.Bag_TrashBag'},   -- 1.0.9: both are "Garbage Bag" in the game
 -- 1.0.12 (report: a job's item must be any of a kind or named exactly): variants with one name in the game
 {'Base.Bag_ALICEpack','Base.Bag_ALICEpack_Army','Base.Bag_ALICEpack_DesertCamo','Base.Bag_SurvivorBag'},
 {'Base.Bag_DuffelBag','Base.Bag_DuffelBagTINT','Base.Bag_BaseballBag','Base.Bag_BreakdownBag','Base.Bag_BurglarBag','Base.Bag_FoodCanned','Base.Bag_FoodSnacks','Base.Bag_InmateEscapedBag','Base.Bag_Military','Base.Bag_MoneyBag','Base.Bag_ShotgunBag','Base.Bag_ShotgunDblBag','Base.Bag_ShotgunDblSawnoffBag','Base.Bag_ShotgunSawnoffBag','Base.Bag_TennisBag','Base.Bag_ToolBag','Base.Bag_WeaponBag','Base.Bag_WorkerBag'},
 {'Base.Bag_NormalHikingBag','Base.Bag_HikingBag_Travel'},
 {'Base.Bag_ProtectiveCaseSmall','Base.Bag_ProtectiveCaseSmall_Armorer','Base.Bag_ProtectiveCaseSmall_Electronics','Base.Bag_ProtectiveCaseSmall_FirstAid','Base.Bag_ProtectiveCaseSmall_KeyCutting','Base.Bag_ProtectiveCaseSmall_Pistol1','Base.Bag_ProtectiveCaseSmall_Pistol2','Base.Bag_ProtectiveCaseSmall_Pistol3','Base.Bag_ProtectiveCaseSmall_Revolver1','Base.Bag_ProtectiveCaseSmall_Revolver2','Base.Bag_ProtectiveCaseSmall_Revolver3','Base.Bag_ProtectiveCaseSmall_Survivalist','Base.Bag_ProtectiveCaseSmall_WalkieTalkie','Base.Bag_ProtectiveCaseSmall_WalkieTalkiePolice'},
 {'Base.Bag_Schoolbag','Base.Bag_Schoolbag_Kids','Base.Bag_Schoolbag_Medical','Base.Bag_Schoolbag_Patches','Base.Bag_Schoolbag_Travel'},
 {'Base.TinCanEmpty','Base.WaterRationCanEmpty'},
 -- in trader jobs
 {'Base.Ring_Left_RingFinger_Gold','Base.Ring_Left_MiddleFinger_Gold','Base.Ring_Right_RingFinger_Gold','Base.Ring_Right_MiddleFinger_Gold'},
 {'Base.NormalTire1','Base.NormalTire2','Base.NormalTire3'},
 {'Base.CarBattery1','Base.CarBattery2','Base.CarBattery3'},
 {'Base.Hammer','Base.HammerForged'},{'Base.HandAxe','Base.HandAxeForged'},{'Base.Crowbar','Base.CrowbarForged'},
 {'Base.Pan','Base.PanForged'},{'Base.Pot','Base.PotForged'},{'Base.BallPeenHammer','Base.BallPeenHammerForged'},
 {'Base.Sledgehammer','Base.Sledgehammer2','Base.SledgehammerForged'},{'Base.SutureNeedleHolder','Base.Forceps_Forged'},
 {'Base.Hat_Army','Base.Hat_ArmyDesert','Base.Hat_ArmyDesertNew'},
 {'Base.Vest_BulletArmy','Base.Vest_BulletDesert','Base.Vest_BulletDesertNew','Base.Vest_BulletOliveDrab'},
}
-- Survivor PDA 1.0.12: the traders' own name for an item the game names vaguely ("Book", "Magazine", "Berries"): a text key
T.LABEL={['Base.Book_Medical']='TrItem_BookMedical',['Base.Book_Military']='TrItem_BookMilitary',['Base.Book_MilitaryHistory']='TrItem_BookMilHistory',['Base.Magazine_Crime']='TrItem_MagCrime',['Base.Magazine_Crime_New']='TrItem_MagCrime',['Base.Magazine_Health']='TrItem_MagHealth',['Base.Magazine_Health_New']='TrItem_MagHealth',['Base.Magazine_Humor']='TrItem_MagHumor',['Base.Magazine_Humor_New']='TrItem_MagHumor',['Base.BerryBlack']='TrItem_BerryBlack',['Base.BerryBlue']='TrItem_BerryBlue',['Base.BeerCan']='TrItem_BeerCan'}
-- Survivor PDA 1.0.5: the T.SAME group of an item type (nil when none); another module may add groups at game start
-- (Guns of Marz ammo): it raises T.SAME_REV and the lookup is rebuilt
T.SAME_REV=0
local sameOf,sameRev=nil,nil
function T.SameOf(t)
 if not sameOf or sameRev~=T.SAME_REV then sameOf={};sameRev=T.SAME_REV;for _,g in ipairs(T.SAME or {}) do for _,a in ipairs(g) do sameOf[a]=g end end end
 return sameOf[t]
end
PRPGE_TradersData=T
return T
