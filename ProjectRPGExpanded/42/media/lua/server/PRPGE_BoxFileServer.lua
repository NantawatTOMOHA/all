-- Survivor PDA 1.0.10 (player report: custom Mystery Boxes and chances are gone in a new save): the box catalog lives
-- in each world's save. Every change made by an admin is also written to Zomboid/Lua/SurvivorPDA_MysteryBoxes.txt on the
-- computer that runs the world (single player, the host, or a dedicated server), and the admin console's
-- "Load saved boxes" key copies that file into the current world. The server decides: it reads its own file,
-- checks every box like the box editor does and keeps the world's catalog if the file is missing or unusable.
if isClient and isClient() then return end
local Catalog=require 'RPG_Shared_BoxCatalog'
local F={FILE='SurvivorPDA_MysteryBoxes.txt',MODULE='PRPGEBoxFile'}
PRPGE_BoxFile=F
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function isAdmin(player)
 if single() then return true end
 local okR,R=pcall(require,'PRPGE_AdminRole');if okR and type(R)=='table' and R.IsAdmin and player and R.IsAdmin(player) then return true end   -- 1.0.12
 if not player or not player.getAccessLevel then return false end
 if tostring(player:getAccessLevel() or ''):lower()=='admin' then return true end
 local p=player
 local ok,r=pcall(function() local role=p:getRole();return role~=nil and role:hasAdminPower()==true end)
 return ok and r==true
end
local function clean(s) return (tostring(s or ''):gsub('[\t\r\n]',' ')) end
local function num(v) return string.format('%.6f',tonumber(v) or 0):gsub('0+$',''):gsub('%.$','') end
-- One box per 'box' line, its rewards on the 'r' lines under it (tab separated, plain text).
function F.Encode(boxes)
 local out={'# Survivor PDA - Mystery Boxes. Written automatically after every change in the admin console.',
  '# Copy this file to keep the boxes; in a new save: admin console > Mystery Boxes > Load saved boxes.'}
 for _,b in ipairs(boxes or {}) do
  out[#out+1]=table.concat({'box',clean(b.id),num(b.drop),b.kills==false and '0' or '1',b.hunt==false and '0' or '1',
   b.price~=nil and num(b.price) or '-',clean(b.name)},'\t')
  for _,r in ipairs(b.rewards or {}) do out[#out+1]=table.concat({'r',clean(r.type),num(r.chance),clean(r.tier or 'Normal'),tostring(math.floor(tonumber(r.n) or 1))},'\t') end
 end
 return table.concat(out,'\n')..'\n'
end
function F.Decode(text)
 local boxes,cur={},nil
 for line in tostring(text or ''):gmatch('[^\r\n]+') do
  if line:sub(1,1)~='#' then
   local f={};for part in (line..'\t'):gmatch('([^\t]*)\t') do f[#f+1]=part end
   if f[1]=='box' and #f>=7 then
    cur={id=f[2],drop=tonumber(f[3]),kills=f[4]~='0',hunt=f[5]~='0',price=f[6]~='-' and tonumber(f[6]) or nil,
     name=table.concat(f,'\t',7),rewards={}}
    boxes[#boxes+1]=cur
   elseif f[1]=='r' and cur and #f>=4 then
    cur.rewards[#cur.rewards+1]={type=f[2],chance=tonumber(f[3]),tier=f[4]~='' and f[4] or nil,n=(tonumber(f[5]) or 1)>1 and tonumber(f[5]) or nil}   -- 1.0.12: the amount (files of 1.0.10 / 1.0.11 have none)
   end
  end
 end
 return boxes
end
function F.Write()
 if not getFileWriter then return false end
 local ok=pcall(function()
  local w=getFileWriter(F.FILE,true,false);if not w then error('no writer') end
  w:write(F.Encode(Catalog.list()));w:close()
 end)
 return ok
end
function F.Read()
 if not getFileReader then return nil end
 local ok,text=pcall(function()
  local r=getFileReader(F.FILE,false);if not r then return nil end
  local lines={};local ln=r:readLine()
  while ln do lines[#lines+1]=ln;ln=r:readLine() end
  r:close();return table.concat(lines,'\n')
 end)
 return ok and text or nil
end
-- The file's boxes replace the world's: each one checked by Catalog.validate (items that do not exist in this game,
-- a total other than 100 %% or a combined kill drop chance over 100 %% leave that box out); the original box stays.
function F.Import()
 local text=F.Read()
 if not text then return {ok=false,code='none'} end
 local rows=F.Decode(text)
 if #rows==0 then return {ok=false,code='none'} end
 if single() and (not ModData or not ModData.getOrCreate) then return {ok=false,code='notready'} end
 local db=Catalog.load();local list,seen,skipped,drops={},{},0,0
 for _,raw in ipairs(rows) do
  local box=Catalog.validate(raw)
  if box and not seen[box.id] and drops+box.drop<=100.00001 and #list<(Catalog.MAX_BOXES or 64) then
   seen[box.id]=true;drops=drops+box.drop;list[#list+1]=box
  else skipped=skipped+1 end
 end
 if #list==0 then return {ok=false,code='bad',skipped=skipped} end
 if not seen.default then
  for _,b in ipairs(db.boxes) do if b.id=='default' then table.insert(list,1,b);break end end
 end
 db.boxes=list;db.revision=(tonumber(db.revision) or 1)+1
 return {ok=true,code='loaded',n=#list,skipped=skipped}
end
-- Every successful save or delete of a box is written to the file.
if not Catalog._PRPGE_FILE_110 then
 Catalog._PRPGE_FILE_110=true
 for _,name in ipairs({'save','delete'}) do
  local orig=Catalog[name]
  Catalog[name]=function(...)
   local ok,err=orig(...)
   if ok then pcall(F.Write) end
   return ok,err
  end
 end
end
local function reply(player,args)
 if single() then
  if triggerEvent then triggerEvent('OnServerCommand',F.MODULE,'Result',args) end
 elseif player and sendServerCommand then sendServerCommand(player,F.MODULE,'Result',args) end
end
function F.Handle(player,command)
 if command~='Import' then return nil end
 if not isAdmin(player) then reply(player,{ok=false,code='admin'});return false end
 local res=F.Import()
 if res.ok then
  local args={boxes=Catalog.list(),revision=Catalog.revision(),admin=true}
  if single() then
   if triggerEvent then triggerEvent('OnServerCommand','RPGSkillTree','BoxAdminData',args) end
  elseif sendServerCommand then sendServerCommand(player,'RPGSkillTree','BoxAdminData',args) end
  pcall(F.Write)
 end
 reply(player,res)
 return res.ok
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,player,args) if module==F.MODULE then F.Handle(player,command) end end)
end
return F
