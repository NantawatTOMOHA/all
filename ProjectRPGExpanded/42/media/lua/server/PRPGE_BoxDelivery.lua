-- v0.10.51: Mystery Box rewards are delivered when their scene is claimed.
-- The server rolls and consumes the box as before, but keeps the reward in the
-- player's server state ("hold") instead of adding it at once, so the item does
-- not show up in the inventory before the draw has been played. The client claims
-- each scene (CLAIM, CONTINUE or closing it); the server then adds that item.
-- Nothing can be lost: a hold that is not claimed within D.HOLD_MS (or left from an
-- earlier session) is delivered automatically. If the item cannot be created the
-- box (or the skill points) is given back.
local State=require 'RPG_Server_State'
local Commands=require 'RPG_Server_Commands'
local D={MODULE='PRPGEBoxDelivery',HOLD_MS=120000}
local counter=0
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function holds(player)
 local s=player and State.Ensure(player);if not s then return nil,nil end
 if type(s.prpgeBoxHold)~='table' then s.prpgeBoxHold={} end
 return s.prpgeBoxHold,s
end
-- The claim id of a request (the client's request id, or a server one).
function D.NewId(args)
 local id=tostring(args and args.requestId or '')
 if id=='' or #id>48 or id:find('[%c]') then counter=counter+1;id='srv-'..tostring(ms())..'-'..counter end
 return id
end
-- Build 42 script registry check before a box is spent.
function D.CanCreate(fullType)
 if type(fullType)~='string' then return false end
 local mgr=ScriptManager and ScriptManager.instance or getScriptManager and getScriptManager()
 if mgr and mgr.FindItem then
  local ok,script=pcall(function() return mgr:FindItem(fullType) end)
  return ok and script~=nil
 end
 return true
end
function D.Hold(player,id,index,fullType,extra)
 local list=holds(player);if not list then return false end
 extra=extra or {}
 list[#list+1]={id=tostring(id),index=math.floor(tonumber(index) or 1),type=fullType,at=ms(),box=extra.box,boxId=extra.boxId,refundSP=extra.refundSP,n=extra.n}   -- 1.0.12: n = the amount (Zombie Blood x5)
 return true
end
local function syncAdd(player,inv,item)
 if player.sendAddItemToContainer then pcall(function() player:sendAddItemToContainer(inv,item) end)
 elseif sendAddItemToContainer then pcall(function() sendAddItemToContainer(inv,item) end) end
end
local function give(player,e)
 local inv=player.getInventory and player:getInventory();if not inv then return false end
 local ok,item=pcall(function() return inv:AddItem(e.type) end)
 if ok and item then syncAdd(player,inv,item)
  local n=math.min(1000,math.floor(tonumber(e.n) or 1))   -- 1.0.12: Zombie Blood x5 ... x100
  if n>1 then   -- the rest in one go and one packet (Mystery Box x100)
   local okM,list=pcall(function() return inv:AddItems(e.type,n-1) end)
   if okM and list and sendAddItemsToContainer and not (isMultiplayer and not isMultiplayer()) then pcall(sendAddItemsToContainer,inv,list)
   elseif not okM or not list then for _=2,n do local ok2,more=pcall(function() return inv:AddItem(e.type) end);if ok2 and more then syncAdd(player,inv,more) end end end
  end
  return true
 end
 print('[PRPGE Box] could not create '..tostring(e.type)..'; returned')
 if e.box then
  local ok2,box=pcall(function() return inv:AddItem(e.box) end)
  if ok2 and box then
   if e.boxId and e.boxId~='default' then pcall(function() require('RPG_Shared_BoxCatalog').markItem(box,e.boxId) end) end
   syncAdd(player,inv,box)
  end
 elseif e.refundSP then
  -- Skill points back; the roll no longer counts as paid.
  local s=State.Ensure(player)
  if s then
   s.skillPoints=(tonumber(s.skillPoints) or 0)+e.refundSP
   s.prpgeBoxSpent=math.max(0,(tonumber(s.prpgeBoxSpent) or 0)-e.refundSP)
   if Commands.SyncPlayer then Commands.SyncPlayer(player) end
  end
 end
 return false
end
function D.Deliver(player,match)
 local list,state=holds(player);if not list or #list==0 then return 0 end
 local keep,n={},0
 for _,e in ipairs(list) do
  if match(e) then give(player,e);n=n+1 else keep[#keep+1]=e end
 end
 state.prpgeBoxHold=keep
 return n
end
function D.Claim(player,args)
 if not player or type(args)~='table' then return 0 end
 local id=tostring(args.id or '');local index=tonumber(args.index)
 if id=='' then return 0 end
 return D.Deliver(player,function(e) return e.id==id and (index==nil or e.index==index) end)
end
-- Unclaimed holds older than maxAge (all of them with maxAge=0).
function D.Flush(player,maxAge)
 local t=ms();maxAge=maxAge or D.HOLD_MS
 return D.Deliver(player,function(e) local at=tonumber(e.at) or 0;return at>t or t-at>=maxAge end)
end
function D.Pending(player) local list=holds(player);return list and #list or 0 end
-- v0.10.97: a reward thrown away is never delivered. Sometimes (7%) SURVIVOR.NET mails a Mystery Box as
-- compensation: usually Common, more rarely Rare, Legendary the rarest - better odds for a better box thrown away.
D.TRASH_CHANCE=70   -- per thousand
D.SORRY={Normal={85,13,2},Rare={70,24,6},Legendary={55,32,13}}
D.SORRY_BOX={'RPGSkillTree.Randombox_Normal','RPGSkillTree.Randombox_Rare','RPGSkillTree.Randombox_Legendary'}
local function tierOf(e) local b=tostring(e.box or '');if b:find('Legendary',1,true) then return 'Legendary' elseif b:find('Rare',1,true) then return 'Rare' end;return 'Normal' end
function D.Trash(player,args)
 if not player or type(args)~='table' then return nil end
 local id=tostring(args.id or '');local index=tonumber(args.index);if id=='' then return nil end
 local list,state=holds(player);if not list then return nil end
 local keep,gone={},nil
 for _,e in ipairs(list) do if not gone and e.id==id and (index==nil or e.index==index) then gone=e else keep[#keep+1]=e end end
 if not gone then return nil end
 state.prpgeBoxHold=keep
 if ZombRand(1000)>=D.TRASH_CHANCE then return 'trashed' end
 local odds=D.SORRY[tierOf(gone)];local r=ZombRand(100);local k=r<odds[1] and 1 or r<odds[1]+odds[2] and 2 or 3
 local ok,Mail=pcall(require,'PRPGE_MailServer');local u=player.getUsername and tostring(player:getUsername() or '') or ''
 if ok and type(Mail)=='table' and Mail.SystemMail and Mail.SystemMail(u,{sys='BoxSorry',v=1+ZombRand(3),gift={{t=D.SORRY_BOX[k],n=1}}}) then return 'mailed',k end
 return 'trashed'
end
local function everyone(fn)
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then fn(p) end;return end
 if getOnlinePlayers then local l=getOnlinePlayers();for i=0,l:size()-1 do fn(l:get(i)) end end
end
if Events then
 if Events.OnClientCommand then
  Events.OnClientCommand.Add(function(module,command,player,args)
   if module==D.MODULE and command=='Claim' then D.Claim(player,args) end
   if module==D.MODULE and command=='Trash' then D.Trash(player,args) end
  end)
 end
 if Events.EveryOneMinute then Events.EveryOneMinute.Add(function() if isClient and isClient() then return end;everyone(function(p) D.Flush(p) end) end) end   -- 1.0.9: only the server delivers
end
PRPGE_SP_BoxTrash=function(player,args)
 if not single() then return false end
 D.Trash(player,args);return true
end
PRPGE_SP_BoxClaim=function(player,args)
 if not single() then return false end
 D.Claim(player,args);return true
end
return D
