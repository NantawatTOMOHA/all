-- Survivor PDA 1.0.8 (player report: the carry capacity of the skill tree does nothing on a server). In Build 42.21
-- multiplayer an item transfer also runs on the server, which checks the room with ITS copy of the player's max
-- weight (the game never sends the client's value), so the bonus the owning client applies (client/PRPGE_CarryWeight)
-- was refused there. The server now applies the same bonus to its copy, with the same rule: a base set by anyone else
-- (a trait mod, strength) is taken as the new unbuffed base, the bonus goes on top, never twice. Multiplayer server
-- only: in single player the client file already does it on the same player.
local W={EVERY=60}
local track={}   -- username -> {base, set}
local function clamp(n,lo,hi) return math.max(lo,math.min(hi,n)) end
local function factorOf(p)
 local md=p:getModData();local st=md and md.RPGSkillTree
 local f=st and type(st.factors)=='table' and st.factors or nil
 local okC,CFD=pcall(require,'PRPGE_ClothForgeData');local cm=(okC and type(CFD)=='table' and CFD.CarryMul) and CFD.CarryMul(p) or 1   -- 1.0.12: woven clothing's carry bonus
 return clamp((tonumber(f and f.carryWeightMul) or 1)*cm,.1,10),md
end
function W.Target(base,mul) return clamp(math.floor(base*mul),1,100) end
-- what the server set, to the owner's game (a multiplayer client copies it, never computes its own: 1.0.10 report)
W.sent={}
function W.Publish(p,u,b,s,m)
 local now=getTimestampMs and getTimestampMs() or 0;local L=W.sent[u]
 if L and L.b==b and L.s==s and L.m==m and now>=L.at and now-L.at<15000 then return end
 W.sent[u]={b=b,s=s,m=m,at=now}
 if sendServerCommand then sendServerCommand(p,'PRPGEWeight','Base',{b=b,s=s,d=m~=nil,m=m}) end   -- 1.0.12: m = the multiplier way
end
-- 1.0.12 (report: a carry weight framework writes the base every update): the game's own last factor, on the server's copy
W.FIGHTS=3
function W.Delta(p,v)
 if not p.setMaxWeightDelta then return end
 local ok,d=pcall(p.getMaxWeightDelta,p)
 if ok and type(d)=='number' and math.abs(d-v)<1e-4 then return end
 pcall(p.setMaxWeightDelta,p,v)
end
function W.Apply(p)
 local mul,md=factorOf(p)
 local cur=p:getMaxWeightBase();if type(cur)~='number' then return end
 local u=tostring(p:getUsername() or '');local t=track[u]
 if t and t.mode=='delta' then W.Delta(p,mul);W.Publish(p,u,cur,cur,mul);return end   -- 1.0.12: the base belongs to another mod
 if math.abs(mul-1)<1e-6 then
  if t then
   if cur==t.set and t.base~=cur then p:setMaxWeightBase(t.base);cur=t.base end
   track[u]=nil
  end
  if md then md.PRPGE_SrvWeightBase=nil;md.PRPGE_SrvWeightSet=nil end
  W.Publish(p,u,cur,cur)
  return
 end
 if not t then
  -- after a restart the saved base may already carry the bonus: the base saved with it comes back
  local sb,ss=md and tonumber(md.PRPGE_SrvWeightBase),md and tonumber(md.PRPGE_SrvWeightSet)
  t={base=(sb and ss and cur==ss) and sb or clamp(math.floor(cur),1,100)};track[u]=t
 elseif cur~=t.set then
  t.base=clamp(math.floor(cur),1,100)
  if t.set and t.other==cur then t.fights=(t.fights or 1)+1 else t.fights=1 end   -- 1.0.12: the same value again and again
  t.other=cur
  if t.fights>=W.FIGHTS and p.setMaxWeightDelta then
   t.mode='delta';if md then md.PRPGE_SrvWeightBase=nil;md.PRPGE_SrvWeightSet=nil end
   print('[Survivor PDA] carry weight ('..u..'): another mod sets the base carry weight on every update - the bonus now multiplies the total')
   W.Delta(p,mul);W.Publish(p,u,cur,cur,mul);return
  end
 end
 local target=W.Target(t.base,mul)
 if cur~=target then p:setMaxWeightBase(target) end
 t.set=target
 if md then md.PRPGE_SrvWeightBase=t.base;md.PRPGE_SrvWeightSet=target end
 W.Publish(p,u,t.base,target)
end
local failed=false
function W.Run()
 if failed or not (isServer and isServer()) or not getOnlinePlayers then return end
 local l=getOnlinePlayers();if not l then return end
 for i=0,l:size()-1 do
  local p=l:get(i)
  if p then local ok,err=pcall(W.Apply,p);if not ok then failed=true;print('[Survivor PDA] server carry weight disabled: '..tostring(err));return end end
 end
end
if isServer and isServer() then require('PRPGE_Tick').Add(W.Run,W.EVERY,'CarryWeightServer') end
-- 1.0.12 review: the bonus only through the multiplier (see the part errfix_112.py); a base raised before goes back once
W.seen={}
-- (report: Evolving Traits World's traits lost) a multiplier another mod wrote (Unified Carry Weight Framework) stays:
-- the bonus goes on top of it; the owner's game gets the whole value
W.share={}
function W.Share(p,u,mul)
 if not (p.getMaxWeightDelta and p.setMaxWeightDelta) then return mul end
 local s=W.share[u];if not s or s.p~=p then s={other=1,p=p};W.share[u]=s end
 local ok,d=pcall(p.getMaxWeightDelta,p)
 if ok and type(d)=='number' and d>0 and (s.wrote==nil or math.abs(d-s.wrote)>1e-4) then s.other=d end
 local v=math.max(.1,math.min(20,s.other*mul))
 W.Delta(p,v);s.wrote=v
 return v
end
function W.Apply(p)
 local mul,md=factorOf(p)
 local u=tostring(p:getUsername() or '')
 if not W.seen[u] then
  W.seen[u]=true
  local cur=p:getMaxWeightBase();local sb,ss=md and tonumber(md.PRPGE_SrvWeightBase),md and tonumber(md.PRPGE_SrvWeightSet)
  if type(cur)=='number' and sb and ss and cur==ss and sb~=cur then p:setMaxWeightBase(sb) end
  if md then md.PRPGE_SrvWeightBase=nil;md.PRPGE_SrvWeightSet=nil end
 end
 local v=W.Share(p,u,mul)
 local cur=p:getMaxWeightBase()
 W.Publish(p,u,cur,cur,v)
end
PRPGE_CarryWeightServer=W
return W
