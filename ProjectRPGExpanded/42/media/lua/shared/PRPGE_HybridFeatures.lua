-- Unique native systems attached to the eight hybrid paths.
-- Native IDs are deliberate: original drop, gene, vault and endurance services read them.
local F={DEFS={},ORDER={},HYBRIDS={'ST','GS','RC','CM','WM','FE','SW','MR'}}
local function add(id,track,stage,offset,radius,parents,main,image)
 F.ORDER[#F.ORDER+1]=id
 F.DEFS[id]={id=id,track=track,stage=stage,offset=offset,radius=radius,parents=parents,main=main,
  image='media/ui/RPGSkillTree/RPG_'..(image or id)..'.png'}
end
add('EnduranceKeystone','ST',6,10,2120,{'PRPGE_ST_HY_06'},true)
add('EnduranceChance1','ST',6,10,1920,{'EnduranceKeystone'},false,'EnduranceChance')
add('EnduranceChance2','ST',6,10,1760,{'EnduranceChance1'},false,'EnduranceChance')
add('ItemFind1','GS',3,10,1940,{'PRPGE_GS_HY_03'},true,'ItemFind')
add('ItemFind2','GS',5,10,2110,{'ItemFind1','PRPGE_GS_HY_05'},false,'ItemFind')
add('ItemFind3','GS',6,10,2270,{'ItemFind2','PRPGE_GS_HY_06'},false,'ItemFind')
add('AmmoCollector','RC',3,13,1740,{'PRPGE_RC_HY_03'},true)
local ammo={'Ammo9mm','Ammo38','Ammo45','Ammo357','Ammo44','Ammo12g','Ammo3030','Ammo308','Ammo556'}
for i,id in ipairs(ammo) do
 local row=math.floor((i-1)/3);local col=(i-1)-row*3
 add(id,'RC',3,8+col*5,1940+row*160,{'AmmoCollector'},false)
end
add('SacrificeCollector','CM',6,11,2100,{'PRPGE_CM_HY_06'},true)
-- Survivor PDA 1.0.4e: the Memory Stone node is retired (Memory Stones are gone); Gene Editing opens this path
add('GeneEditing','WM',6,11,2140,{'PRPGE_WM_HY_06'},true)
add('BloodCollector','FE',3,11,2010,{'PRPGE_FE_HY_03'},true)
add('SoulCollector','CM',3,11,2010,{'PRPGE_SW_HY_03'},true)
add('GravityAdaptation','MR',3,10,1760,{'PRPGE_MR_HY_03'},false)
add('DimensionalVault','MR',6,10,1980,{'GravityAdaptation','PRPGE_MR_HY_06'},true)
for col,kind in ipairs({'Weight','Count','Tabs'}) do
 add('Vault'..kind..'1','MR',6,5+(col-1)*6,2180,{'DimensionalVault'},false,'Vault'..kind)
 add('Vault'..kind..'2','MR',6,5+(col-1)*6,2340,{'Vault'..kind..'1'},false,'Vault'..kind)
end
for _,id in ipairs({'EnduranceKeystone','ItemFind1','AmmoCollector','SacrificeCollector','GeneEditing','BloodCollector','SoulCollector','DimensionalVault','GravityAdaptation'}) do F.DEFS[id].image='media/ui/RPGSkillTreeExpanded/PRPGE_Feature_'..id..'.png' end
-- Detached mastery-only islands: one bridge to an activation node,
-- then all improvements fan outward, beyond every normal/prestige route.
add('PRPGE_BoxSalvager','SW',6,0,0,{'PRPGE_SW_HY_06'},true)
add('PRPGE_BoxChance1','SW',6,0,0,{'PRPGE_BoxSalvager'},false)
add('PRPGE_BoxChance2','SW',6,0,0,{'PRPGE_BoxChance1'},false)
for i,id in ipairs({'PRPGE_BoxSalvager','PRPGE_BoxChance1','PRPGE_BoxChance2'}) do
 F.DEFS[id].image='media/ui/RPGSkillTreeExpanded/PRPGE_Feature_Box'..tostring(i-1)..'.png'
end
F.ROOTS={ST='EnduranceKeystone',GS='ItemFind1',RC='AmmoCollector',CM='SacrificeCollector',
 WM='GeneEditing',FE='BloodCollector',SW='PRPGE_BoxSalvager',MR='DimensionalVault'}
for _,entry in ipairs({{'Blood','FE','BloodCollector'},{'Soul','CM','SoulCollector'},{'Sacrifice','CM','SacrificeCollector'}}) do
 local name,track,root=entry[1],entry[2],entry[3]
 add('PRPGE_'..name..'Chance1',track,6,0,0,{root},false)
 add('PRPGE_'..name..'Chance2',track,6,0,0,{'PRPGE_'..name..'Chance1'},false)
 F.DEFS['PRPGE_'..name..'Chance1'].image=F.DEFS[root].image
 F.DEFS['PRPGE_'..name..'Chance2'].image=F.DEFS[root].image
end
local slots={}
local function slot(id,dr,dt) slots[id]={dr,dt} end
for track,id in pairs(F.ROOTS) do F.DEFS[id].parents={'PRPGE_'..track..'_HY_06'};slot(id,0,0) end
slot('EnduranceChance1',220,0);slot('EnduranceChance2',440,0)
F.DEFS.ItemFind2.parents={'ItemFind1'};F.DEFS.ItemFind3.parents={'ItemFind2'}
slot('ItemFind2',220,0);slot('ItemFind3',440,0)
for i,id in ipairs(ammo) do
 local row=math.floor((i-1)/3);local col=(i-1)-row*3
 slot(id,220+row*180,(col-1)*220)
end
F.DEFS.GravityAdaptation.parents={'DimensionalVault'};slot('GravityAdaptation',220,440)
for col,kind in ipairs({'Weight','Count','Tabs'}) do
 slot('Vault'..kind..'1',220,(col-2)*220);slot('Vault'..kind..'2',440,(col-2)*220)
end
for _,name in ipairs({'Blood','Soul','Sacrifice'}) do slot('PRPGE_'..name..'Chance1',220,0);slot('PRPGE_'..name..'Chance2',440,0) end
-- Parallel optional branches from Combat Medic Mastery; neither blocks the other.
F.EXTRA_ROOTS={CM={'SoulCollector'}}
F.DEFS.SoulCollector.parents={'PRPGE_CM_HY_06'}
slot('SacrificeCollector',0,-220);slot('SoulCollector',0,220)
for rank=1,2 do
 slot('PRPGE_SacrificeChance'..rank,rank*220,-220)
 slot('PRPGE_SoulChance'..rank,rank*220,220)
end
slot('PRPGE_BoxSalvager',0,220);slot('PRPGE_BoxChance1',220,220);slot('PRPGE_BoxChance2',440,220)
function F.Attach(R)
 if R._PRPGE_FEATURES_28 then return end
 for _,id in ipairs(F.ORDER) do
  local d=F.DEFS[id];d.stage=6;local anchor=assert(R.NODES['PRPGE_'..d.track..'_HY_06'])
  local angle=math.atan2(anchor.y,anchor.x)
  local position=assert(slots[id]);local radial=2570+position[1];local tangent=position[2]
  R.NODES[id]={id=id,x=math.floor(math.cos(angle)*radial-math.sin(angle)*tangent+.5),
   y=math.floor(math.sin(angle)*radial+math.cos(angle)*tangent+.5),kind='feature',track=d.track,stage=6,
   main=d.main,parents=d.parents,image=d.image}
  R.ORDER[#R.ORDER+1]=id
 end
 R.LAYOUT_VERSION='0.10.33';R.LAYOUT_RADIUS=3300;R._PRPGE_FEATURES_28=true
end
-- Vault activation now precedes every upgrade, including Gravity Anchor.
local Vault=require 'RPG_Shared_DimensionalVault'
Vault.PARENT='PRPGE_MR_HY_06';Vault.prerequisites.DimensionalVault=Vault.PARENT
Vault.prerequisites.GravityAdaptation='DimensionalVault'
Vault.limits=function(nodes)
 nodes=nodes or {};local active=nodes.DimensionalVault==true;local ranks={weight=0,count=0,tabs=0}
 if active then for kind,ids in pairs(Vault.upgrades) do
  for _,id in ipairs(ids) do if nodes[id]~=true then break end;ranks[kind]=ranks[kind]+1 end
 end end
 return {active=active,weight=active and 20+15*ranks.weight or 0,count=active and 5+5*ranks.count or 0,
  tabs=active and 1+ranks.tabs or 0,weightRank=ranks.weight,countRank=ranks.count,tabsRank=ranks.tabs}
end
function F.Lines(id,state)
 local L=require 'PRPGE_Localization';local lines=L.NodeLines(id)
 local kinds={BloodCollector='Evil_Blood',SoulCollector='Evil_Soul',SacrificeCollector='Evil_Sacrifice'}
 if id=='PRPGE_BoxSalvager' or id=='PRPGE_BoxChance1' or id=='PRPGE_BoxChance2' then
  lines[#lines+1]=string.format(L.Get('BoxSalvageCurrent'),require('PRPGE_BoxSalvage').Bonus((state or {}).nodes))
 end
 if kinds[id] then
  lines[#lines+1]=string.format(L.Get('CollectorBaseChance'),require('PRPGE_CollectorUpgrades').Percent(kinds[id],(state or {}).nodes or {}))
 end
 return lines
end
require 'PRPGE_CollectorUpgrades'
-- Only these two native gates refer to nodes now on unrelated hybrid paths.
-- Purchase access is validated by the new graph, not by invisible prerequisite flags.
local K=require 'RPG_Shared_EnduranceKeystone'
K.PARENT=K.NODE -- the native MP service still requires the actually purchased special node
local Find=require 'RPG_Shared_ItemFindChance'
Find.bonus=function(nodes)
 if type(nodes)~='table' or nodes.ItemFind1~=true then return 0 end
 local value=Find.STEP
 if nodes.ItemFind2==true then value=value+Find.STEP;if nodes.ItemFind3==true then value=value+Find.STEP end end
 return value
end
return F
