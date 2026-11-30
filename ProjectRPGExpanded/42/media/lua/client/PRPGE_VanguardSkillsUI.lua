-- Project RPG Expanded v0.9.9. No extra DLC labels or misleading book-multiplier changes.
-- Each line comes from the same reward table used by live gameplay handlers.
local V=require 'PRPGE_VanguardCore'
local S=require 'PRPGE_SurvivalistCore'
local SH=require 'PRPGE_ShadowCore'
local MD=require 'PRPGE_MedicCore'
local MK=require 'PRPGE_MarksmanCore'
local SC=require 'PRPGE_ScavengerCore'
local EN=require 'PRPGE_EngineerCore'
local R1=require 'PRPGE_FirstRingCore'
local TC=require 'PRPGE_TacticianCore'
local L=require 'PRPGE_Localization'
local attached=false
-- 1.0.12 review: nodes tagged with the other name of a skill show too
local ALIAS={electrical='electricity',carpentry='woodwork',welding='metalwelding'}
local function aliased(M)
 if type(M)~='table' or type(M.SkillLines)~='function' or M._PRPGE_ALIAS then return end
 M._PRPGE_ALIAS=true;local f=M.SkillLines
 M.SkillLines=function(nodes,skill,...) local l=f(nodes,skill,...);local a=ALIAS[skill]
  if a then for _,x in ipairs(f(nodes,a,...) or {}) do l[#l+1]=x end end;return l end
end
for _,M in ipairs({V,S,SH,MD,MK,SC,EN,TC,R1}) do aliased(M) end
do local ok,AC=pcall(require,'PRPGE_AscensionCore');if ok then aliased(AC) end end
local function findSkill(perk)
    if not Perks then return nil end
    if perk==Perks.Aiming then return 'aiming' end
    if perk==Perks.Reloading then return 'reloading' end
    if perk==Perks.Axe then return 'axe' end
    if perk==Perks.Blunt then return 'blunt' end
    if perk==Perks.Strength then return 'strength' end
    if perk==Perks.Fitness then return 'fitness' end
    if perk==Perks.PlantScavenging then return 'foraging' end
    if perk==Perks.Fishing then return 'fishing' end
    if perk==Perks.Trapping then return 'trapping' end
    if perk==Perks.Farming then return 'farming' end
    if perk==Perks.Tracking then return 'tracking' end
    if perk==Perks.Maintenance then return 'maintenance' end
    if perk==Perks.Tailoring then return 'tailoring' end
    if perk==Perks.Mechanics then return 'mechanics' end
    if perk==Perks.Electricity then return 'electrical' end
    if perk==Perks.MetalWelding then return 'welding' end
    if perk==Perks.Woodwork then return 'carpentry' end
    if perk==Perks.Sneak then return 'sneak' end
    if perk==Perks.SmallBlade then return 'smallblade' end
    if perk==Perks.Sprinting then return 'sprinting' end
    if perk==Perks.Lightfoot then return 'lightfoot' end
    if perk==Perks.Nimble then return 'nimble' end
    if perk==Perks.Doctor then return 'firstaid' end
    -- 1.0.12 review: the skills the panel never named
    local more={LongBlade='longblade',SmallBlunt='smallblunt',Spear='spear',Carving='carving',Glassmaking='glassmaking',Masonry='masonry',
     Cooking='cooking',Husbandry='husbandry',Butchering='butchering',Blacksmith='blacksmith',Pottery='pottery',FlintKnapping='knapping'}
    for name,tag in pairs(more) do if Perks[name] and perk==Perks[name] then return tag end end
    return nil
end
local function tryAttach()
    if attached or not ISSkillProgressBar or type(ISSkillProgressBar.updateTooltip)~='function' then return attached end
    if ISSkillProgressBar._PRPGE_SKILLS_099 then attached=true;return true end
    local original=ISSkillProgressBar.updateTooltip
    ISSkillProgressBar.updateTooltip=function(self,level)
        original(self,level)
        if not self or not self.perk or not self.char or not self.message then return end
        local skill=findSkill(self.perk:getType())
        if not skill then return end
        local nodes=V.GetNodes(self.char)
        local lines=V.SkillLines(nodes,skill)
        for _,line in ipairs(S.SkillLines(nodes,skill)) do
            lines[#lines+1]=line
        end
        for _,line in ipairs(SH.SkillLines(nodes,skill)) do
            lines[#lines+1]=line
        end
        for _,line in ipairs(MD.SkillLines(nodes,skill)) do
            lines[#lines+1]=line
        end
        for _,line in ipairs(MK.SkillLines(nodes,skill)) do
            lines[#lines+1]=line
        end
        for _,line in ipairs(SC.SkillLines(nodes,skill)) do
            lines[#lines+1]=line
        end
        for _,line in ipairs(EN.SkillLines(nodes,skill)) do
            lines[#lines+1]=line
        end
        for _,line in ipairs(TC.SkillLines(nodes,skill)) do
            lines[#lines+1]=line
        end
        for _,line in ipairs(R1.SkillLines(nodes,skill)) do
            lines[#lines+1]=line
        end
        for _,line in ipairs(require('PRPGE_AscensionCore').SkillLines(nodes,skill)) do
            lines[#lines+1]=line
        end
        for _,line in ipairs(lines) do
            local title,reward=string.match(line,'^(.-)  (.+)$')
            if title and reward then
                local codeMap={Vanguard='VG',Marksman='MK',Shadow='SH',Tactician='TC',Medic='MD',Survivalist='SV',Engineer='EN',Scavenger='SC'}
                local a,b=string.match(title,'^(%a+) %+ (%a+)$')
                if codeMap[title] then title=L.Class(codeMap[title])
                elseif a and b and codeMap[a] and codeMap[b] then title=L.Class(codeMap[a])..' + '..L.Class(codeMap[b])
                else
                    local name,roman=string.match(title,'^(%a+) (%u+)$')
                    if name and codeMap[name] then title=L.Class(codeMap[name])..' '..(roman=='VI' and L.Get('Proficiency') or roman=='XII' and L.Get('Mastery') or roman) end
                end
                line=title..'  '..L.Reward(reward)
            end
            self.message=self.message..' <LINE><RGB:1,0.78,0.38>'..line
        end
    end
    ISSkillProgressBar._PRPGE_SKILLS_099=true
    attached=true
    print('[PRPGE v0.9.9] Skills-panel Vanguard / Survivalist / Shadow / Medic / Marksman tooltips registered')
    return true
end
tryAttach()
if Events then
    Events.OnGameStart.Add(tryAttach)
    local attempts=0
    local function retry()
        attempts=attempts+1
        if tryAttach() or attempts>=600 then Events.OnTick.Remove(retry) end
    end
    Events.OnTick.Add(retry)
end
