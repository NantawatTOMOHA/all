local Features=require 'PRPGE_HybridFeatures'
local Cache=require 'PRPGE_NodeCache'
local Balance=require 'PRPGE_Balance'
-- Display-only catalogue: every purchased node remains visible in the ledger.
local R=require 'PRPGE_CircularReflow'
local L=require 'PRPGE_Localization'
local A=require 'PRPGE_AscensionCore'
local M={}
M.ORDER={'VG','MK','SH','TC','MD','SV','EN','SC'}
M.COLORS={VG={.88,.18,.22},MK={.92,.74,.30},SH={.67,.44,.88},TC={.30,.57,.94},MD={.24,.83,.77},SV={.44,.73,.36},EN={.77,.43,.24},SC={.73,.59,.34}}
for h,pair in pairs(R.HYBRIDS) do
 local a,b=M.COLORS[pair.a],M.COLORS[pair.b]
 M.COLORS[h]={(a[1]+b[1])/2,(a[2]+b[2])/2,(a[3]+b[3])/2}
end
for _,d in pairs(A.DEFS) do if d.kind=='prestige' then M.COLORS[d.track]={.95,.73,.32} end end
local names={VG='Vanguard',MK='Marksman',SH='Shadow',TC='Tactician',MD='Medic',SV='Survivalist',EN='Engineer',SC='Scavenger'}
local cores={}
for code,name in pairs(names) do cores[code]=require('PRPGE_'..name..'Core') end
local ring=require 'PRPGE_FirstRingCore'
function M.Rewards(id)
 if A.DEFS[id] then return A.DEFS[id].rewards end
 if ring.BY_ID[id] then return ring.BY_ID[id].rewards end
 local n=R.NODES[id]
 if n and n.kind=='class' then return cores[n.track].REWARDS[n.stage] end
 return nil
end
function M.Category(field)
 -- v0.10.89: the node rework's fields
 if field=='magazineTime' then return 'Combat' end
 if field:sub(-4)=='Find' or field:sub(-4)=='Time' or field=='scrapYield' or field=='patientCare' or field=='genFuelSave' then return 'Utility' end
 if string.sub(field,-2)=='XP' then return 'Skills' end
 if field:sub(-6)=='Supply' or field=='batterySave' then return 'Utility' end   -- v0.10.85
 if string.find(field,'Damage') or field=='reloadSave' or field=='swingSave' or field=='shortBladeSwingSave' then return 'Combat' end
 if field=='ammoChance' or field=='gunChance' or field=='loot' or field=='foodMedicalLoot' or field=='transfer' or field=='salvage' or field=='toolSave' or field=='craftTime' or field=='vehicleTime' or field=='partRepair' or field=='engineRepair' or field=='generatorRepair' or field=='failureSave' or field=='structureHP' then return 'Utility' end
 return 'Survival'
end
local aliases={carryFirst='carry',carryMaster='carry'}
local factorFields={hungerSave='hungerGain',thirstSave='thirstGain',wetSave='wetGain',panicSave='panicGain',painSave='painGain',stressSave='stressGain',foodSicknessSave='foodSicknessGain',carry='carryWeightMul',regen='staminaRegen'}
local factors={
 {'hungerGain','HungerFactor','Survival'},{'thirstGain','ThirstFactor','Survival'},
 {'panicGain','PanicFactor','Survival'},{'painGain','PainFactor','Survival'},
 {'stressGain','StressFactor','Survival'},{'wetGain','WetFactor','Survival'},
 {'foodSicknessGain','FoodFactor','Survival'},{'carryWeightMul','CarryFactor','Survival'},
 {'staminaDrain','StaminaDrain','Survival'},{'staminaRegen','StaminaRegen','Survival'},
 {'xpGain','XPFactor','Skills'},{'boredomRecovery','Boredom','Survival'},{'unhappyRecovery','Unhappy','Survival'},
}
function M.Signature(state)
 local parts={tostring(state.skillPoints),tostring(state.spentPoints),tostring(state.geneSpentPoints),tostring(A.Rank(state)),tostring(A.Points(state)),tostring((state.prestige or {}).revision)}
 local cached=Cache.Entry(state.nodes);parts[#parts+1]=cached.uid..':'..cached.version
 for k,v in pairs(state.factors or {}) do if type(v)=='number' then parts[#parts+1]=k..'='..tostring(v) end end
 for _,k in ipairs({'RPG_ZOMBIE_XP_FACTOR','RPG_LOOT_CHANCE_FACTOR','RPG_BOX_RARE_CHANCE_FACTOR','RPG_WORK_SPEED_FACTOR'}) do parts[#parts+1]=k..'='..tostring(_G[k]) end
 -- v0.10.50: titles and lines are texts of the PDA language.
 local okL,Lang=pcall(require,'PRPGE_PDALang');parts[#parts+1]='lang='..tostring(okL and type(Lang)=='table' and Lang.revision or 0)
 table.sort(parts)
 return table.concat(parts,'|')
end
function M.Build(state)
 local model={totals={},sources={},groups={},owned=0,pending=0,counts={}}
 local grouped={}
 for _,id in ipairs(R.ORDER) do
  if (state.nodes or {})[id]==true then
   local node=R.NODES[id]
   model.owned=model.owned+1
   local code=node.kind=='ring' and 'R1' or node.track
   model.counts[code]=(model.counts[code] or 0)+1
   local rewards=M.Rewards(id)
   local source={id=id,title=L.NodeTitle(id),code=code,lines={},pending=not rewards}
   if node.kind=='trader' then
    -- v0.10.57: a trader node unlocks a trader on the PDA (no stat rewards).
    local t=require('PRPGE_TradersData').Get(node.track)
    local ok,s=pcall(getText,'UI_PRPGE_TrNodeEffect');if not ok or type(s)~='string' or s=='UI_PRPGE_TrNodeEffect' then s='Trader on the PDA: [NAME]' end
    source.lines={(s:gsub('%[NAME%]',t and t.name or ''))};source.pending=false
   elseif Features.DEFS[id] then
    source.lines=Features.Lines(id,state);table.remove(source.lines,1);source.pending=false
   elseif rewards then
    for _,bonus in ipairs(rewards) do
     local text=L.Reward(bonus.text)
     local duplicate=false
     for _,line in ipairs(source.lines) do if line==text then duplicate=true end end
     if not duplicate then source.lines[#source.lines+1]=text end
     local field=aliases[bonus.field] or bonus.field
     local row=grouped[field]
     if not row then
      local labelText=text
      if field=='axeDamage' then labelText=L.Reward('+0% Axe Damage') end
      if field=='bluntDamage' then labelText=L.Reward('+0% Long Blunt Damage') end
      local prefix,label=string.match(labelText,'^([%+%-][%d%.]+%%%s*)(.+)$')
      row={field=field,label=label or text,sign=string.sub(prefix or '+',1,1),amount=0,category=M.Category(field),sources={}}
      grouped[field]=row
     end
     row.amount=row.amount+(bonus.value or 0)
     row.sources[#row.sources+1]={id=id,title=source.title,text=text}
    end
   else
    model.pending=model.pending+1
    source.lines={L.Get('Placeholder')}
   end
   model.sources[#model.sources+1]=source
  end
 end
 -- Old saves can contain original-tree purchases. Keep them in the ledger.
 local original={}
 for id,on in pairs(state.nodes or {}) do
  if on and id~='Start' and not R.NODES[id] then original[#original+1]=id end
 end
 table.sort(original)
 for _,id in ipairs(original) do
  local lines=L.NodeLines(id)
  local title=table.remove(lines,1) or L.Get('Original')
  model.sources[#model.sources+1]={id=id,title=title,code='Original',lines=lines}
  model.owned=model.owned+1
 end
 -- Use synchronized factors where available: these include original-tree effects and caps.
 for _,def in ipairs(factors) do
  local v=tonumber((state.factors or {})[def[1]])
  if v and math.abs(v-1)>.0001 then
   local sources={}
   for field,row in pairs(grouped) do if factorFields[field]==def[1] then for _,s in ipairs(row.sources) do sources[#sources+1]=s end end end
   model.totals[#model.totals+1]={label=L.Get(def[2]),amount=math.abs(v-1),sign=v<1 and '-' or '+',category=def[3],sources=sources,synced=true}
  end
 end
 local function extra(label,value,category,display)
  if not value then return end
  local n=tonumber(value)
  if not n or n==0 then return end
  model.totals[#model.totals+1]={label=label,amount=n,sign='+',category=category,sources={},synced=true,display=display}
 end
 for _,spec in ipairs({{'strengthXP','Strength XP'},{'fitnessXP','Fitness XP'},{'nimbleXP','Nimble XP'},{'runningXP','Sprinting XP'}}) do
  local n=tonumber((state.factors or {})[spec[1]]) or 0
  if n>0 then extra(L.Get('Original')..': '..L.Reward('+0% '..spec[2]):sub(5),n,'Skills','x'..tostring(n)) end
 end
 for _,def in ipairs({{'RPG_ZOMBIE_XP_FACTOR','WorldXP','Skills'},{'RPG_LOOT_CHANCE_FACTOR','WorldLoot','Utility'},{'RPG_BOX_RARE_CHANCE_FACTOR','WorldRare','Utility'},{'RPG_WORK_SPEED_FACTOR','WorldWork','Utility'}}) do
  local v=tonumber(_G[def[1]])
  if v and math.abs(v-1)>.0001 then
   local row={label=L.Get(def[2]),amount=math.abs(v-1),sign=v<1 and '-' or '+',category=def[3],sources={},synced=true}
   model.totals[#model.totals+1]=row
  end
 end
 local nodes=state.nodes or {}
 local proc=1
 for _,id in ipairs({'XPVer21','XPVer22','XPVer23','XPVer24'}) do if nodes[id] then proc=proc+5 end end
 for _,id in ipairs({'XPVer2Big1','XPVer2Big2','XPVer2Big3','XPVer2Big4','XPVer2Big5'}) do if nodes[id] then proc=proc+30 end end
 if nodes.XPMixedBig then proc=proc+15 end
 if proc>1 then extra(L.Get('Proc'),proc,'Skills','x'..tostring(proc)) end
 for field,row in pairs(grouped) do
  if not (factorFields[field] and tonumber((state.factors or {})[factorFields[field]])) then
   -- Canonical combined limits from existing gameplay handlers.
   if field=='firearmDamage' then row.amount=Balance.Limited(row.amount,state.nodes,'FIREARM_DAMAGE_CAP','firearmDamage') end
   if field=='axeDamage' or field=='bluntDamage' or field=='shortBladeDamage' then row.amount=Balance.Limited(row.amount,state.nodes,'MELEE_DAMAGE_CAP',field) end
   if field=='healthRecovery' then row.amount=Balance.Limited(row.amount,state.nodes,'HEALING_CAP','healthRecovery') end
   if field=='ammoChance' then row.amount=math.min(Balance.AMMO_CAP,row.amount) end
   if field=='gunChance' then row.amount=math.min(Balance.GUN_CAP,row.amount) end
   if string.sub(field,-2)=='XP' then row.amount=Balance.XP(row.amount,state.nodes,field) end
   if field=='loot' then row.amount=math.min(Balance.LOOT_CAP,row.amount) end
   if Balance.CAPS[field] then row.amount=Balance.Field(row.amount,state.nodes,field) end
   if field=='runSpeed' then row.amount=Balance.Limited(row.amount,state.nodes,'RUN_SPEED_CAP',field) end
   if field=='runningEnduranceSave' then row.amount=Balance.Limited(row.amount,state.nodes,'RUN_ENDURANCE_CAP',field) end
   model.totals[#model.totals+1]=row
  end
 end
 table.sort(model.totals,function(a,b) return a.category==b.category and a.label<b.label or a.category<b.category end)
 return model
end
-- Position both halves along the actual vector between the adjacent spokes.
-- The reward and class ownership share this one mapping; screen-left is never assumed.
local function rewardIcon(code,reward)
 local chosen=1
 -- Prefer the class's single-reward badge; milestone artwork has several themes.
 for i=1,12 do
  for _,bonus in ipairs(cores[code].REWARDS[i]) do
   if bonus.field==reward.field then
    chosen=i
    if #cores[code].REWARDS[i]==1 then return string.format('PRPGE_%s_%02d.png',code,i) end
   end
  end
 end
 return string.format('PRPGE_%s_%02d.png',code,chosen)
end
function M.RingSides(id)
 local n=R.NODES[id];local def=ring.BY_ID[id]
 if not n or not def then return nil end
 local pa=R.NODES['PRPGE_'..n.track..'_03'];local pb=R.NODES['PRPGE_'..n.neighbor..'_03']
 local dx,dy=pa.x-pb.x,pa.y-pb.y;local distance=math.sqrt(dx*dx+dy*dy)
 local sides={}
 for _,reward in ipairs(def.rewards) do
  local code=reward.owner;local sign=code==n.track and 1 or -1
  sides[#sides+1]={code=code,dx=sign*dx/distance,dy=sign*dy/distance,reward=reward,icon=rewardIcon(code,reward)}
 end
 return sides
end
local sides={}
local calculateSides=M.RingSides
M.RingSides=function(id)
 if id==nil then return calculateSides(id) end
 if sides[id]==nil then sides[id]=calculateSides(id) end
 return sides[id]
end
return M
