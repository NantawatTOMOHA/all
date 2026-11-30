-- Survivor PDA 1.0.12 (user): 'Keep the bank account after death' (BankKeepOnDeath, OFF by default).
-- A bank account now belongs to one survivor: a.char = the survivor id the keep-progress code gives every survivor
-- (md.PRPGE_CharId, server/PRPGE_KeepProgressServer K.Check). When a player's NEXT survivor shows up:
--  off  the old account is set aside (world ModData PRPGE_Bank gone[username], the last one only, never deleted) and
--       the new survivor starts with a fresh bank (no account: it opens one like a new player)
--  on   the new survivor takes the account over as it is - money, shares, orders, history - under its own name (the
--       snapshot writes a.name from the survivor); the account number stays.
-- Multiplayer accounts are kept by the player's account name, which stays the same. In single player the game names a
-- survivor's username after its first and last name, so the account is moved from the last survivor's name to the new
-- one (S.Data().spLast remembers it), with its marketplace listings and deliveries. An account made before this (no
-- a.char) is adopted by the survivor playing now: nobody loses anything by the update. Server only (SP and MP).
local S=require 'PRPGE_BankServer'
if type(S)~='table' or S.PRPGE_Keep then return S and S.PRPGE_Keep end
local K={}
S.PRPGE_Keep=K
local function client() return isClient and isClient() end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function uname(p) local ok,u=pcall(function() return p:getUsername() end);return ok and u and tostring(u) or '' end
local function charId(p) local ok,md=pcall(function() return p:getModData() end);return ok and type(md)=='table' and md.PRPGE_CharId or nil end
function K.On()
 local ok,v=pcall(function() return require('PRPGE_Settings').Get('BankKeepOnDeath') end)
 return ok and v==true
end
-- the marketplace's lists name the seller / buyer by username: they move with the account (single player)
function K.MoveMarket(old,new)
 if not (ModData and ModData.getOrCreate) then return end
 local d=ModData.getOrCreate('PRPGE_PawnMarket')
 for _,l in ipairs(type(d.list)=='table' and d.list or {}) do
  if l.u==old then l.u=new end
  for _,o in ipairs(type(l.o)=='table' and l.o or {}) do if o.u==old then o.u=new end end
 end
 if type(d.queue)=='table' and type(d.queue[old])=='table' then
  d.queue[new]=type(d.queue[new])=='table' and d.queue[new] or {}
  for _,s in ipairs(d.queue[old]) do table.insert(d.queue[new],s) end
  d.queue[old]=nil
 end
end
local function empty(a)
 if type(a)~='table' then return true end
 if a.opened then return false end
 if (tonumber(a.bal) or 0)>0 then return false end
 for _ in pairs(type(a.shares)=='table' and a.shares or {}) do return false end
 return true
end
-- one survivor seen by the bank: true when its account changed hands (kept or set aside)
function K.Check(p)
 if client() or not p then return false end
 if p.isDead and p:isDead() then return false end
 local id=charId(p);local u=uname(p)
 if not id or u=='' then return false end   -- (the keep-progress code gives the id a moment after the survivor appears)
 local d=S.Data();local on=K.On();local changed=false
 if single() then
  local last=type(d.spLast)=='table' and d.spLast or nil
  if last and last.u and last.u~=u and last.char~=id then
   local old=d.users[last.u]
   if on and type(old)=='table' and empty(d.users[u]) then
    d.users[u]=old;d.users[last.u]=nil;old.char=id;old.name=nil
    K.MoveMarket(last.u,u);changed=true
    print('[Survivor PDA] bank account kept after death: '..tostring(last.u)..' -> '..u)
   end
  end
  d.spLast={u=u,char=id}
 end
 local a=d.users[u]
 if type(a)~='table' then return changed end
 if a.char==nil then a.char=id;return changed end   -- an account from before: the survivor playing now
 if a.char==id then return changed end
 if on then
  a.char=id;a.name=nil
  print('[Survivor PDA] bank account kept after death for '..u)
 else
  d.gone=type(d.gone)=='table' and d.gone or {}
  d.gone[u]={a=a,at=ms(),char=a.char}
  d.users[u]=nil
  print('[Survivor PDA] new survivor of '..u..': a fresh bank (the old account is set aside)')
 end
 return true
end
-- every account read goes through the check first (the new survivor never spends the last one's money by mistake)
local account=S.Account
function S.Account(p)
 if p and not K.busy then K.busy=true;pcall(K.Check,p);K.busy=false end
 return account(p)
end
-- and every survivor online now and then (money paid to an account while its survivor does not use the bank)
function K.Run()
 if client() then return end
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then pcall(K.Check,p) end;return end
 local l=getOnlinePlayers and getOnlinePlayers();if not l then return end
 for i=0,l:size()-1 do local p=l:get(i);if p then pcall(K.Check,p) end end
end
if not client() then
 local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(K.Run,120,'BankKeep') end
end
return K
