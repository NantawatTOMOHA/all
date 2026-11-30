-- Reuse the original cinematic and sound/reward cards; never roll on the client.
require 'PRPGE_BoxBalance'
local L=require 'PRPGE_Localization'
local Reveal=require 'RPG_Client_RandomboxRevealUI'
local B={pending=nil,message=nil,split={}}
local function now() return getTimestampMs and getTimestampMs() or 0 end
-- v0.10.51: when more boxes are left the scene ends with two keys: CLAIM (or BACK
-- outside the PDA) and CONTINUE (n). With none left, a single CLAIM/BACK key.
function B.TwoKeys(self)
 if self._prpgeSP or not (self.stage=='reveal' or self.stage=='empty') then return nil end
 if self._back=='wheel' then return nil end   -- 1.0.12: a box won on the wheel keeps its own single key
 local n=math.floor(tonumber(self.remainingTotal) or 0)
 -- 1.0.12 (user): a box bought in the bank never continues with the inventory's boxes: BACK TO THE BANK and
 -- OPEN ANOTHER (the same box bought again from the account and opened here, as long as the money lasts)
 if self._bank then n=1 end
 if n<=0 then return nil end
 local _,__,___,____,sx,sy,sw,sh=self:buttonRects()
 local kw=math.min(230,math.floor((self.pw or 600)/2-40));local gap=16;local x0=sx+sw/2-kw-gap/2
 return {x=x0,y=sy,w=kw,h=sh,act='close'},{x=x0+kw+gap,y=sy,w=kw,h=sh,act='continue',n=n,bank=self._bank~=nil}
end
local function keyLabel(self,k)
 if k.act=='continue' and k.bank then local A=PRPGE_BankBoxAgain;if A and A.Label then return A.Label(self) end end   -- 1.0.12
 if k.act=='continue' then
  local ok,s=pcall(getText,'UI_RPG_Reveal_Continue',tostring(k.n))
  if not ok or type(s)~='string' or s=='UI_RPG_Reveal_Continue' then s='CONTINUE ('..k.n..')' end
  return s
 end
 if self._bank then return L.Get('BankBoxBack') end   -- 1.0.12: back to the bank's box shop
 return L.Get(self._pdaDock and 'BoxClaim' or 'BoxReturn')
end
function B.DrawTwoKeys(self)
 local a,b=B.TwoKeys(self);if not a then return end
 -- Cover the original single key, then draw both.
 local _,__,___,____,sx,sy,sw,sh=self:buttonRects()
 local okP,PDAm=pcall(require,'PRPGE_PDA');local P=okP and type(PDAm)=='table' and PDAm.P or nil;local bg=(P and (P.screen or P.bg)) or {.035,.06,.045}
 self:drawRect(sx-2,sy-2,sw+4,sh+4,1,bg[1],bg[2],bg[3])   -- 1.0.12: the original key is covered (it showed in the gap)
 local mx,my=self:getMouseX(),self:getMouseY()
 for _,k in ipairs({a,b}) do
  B.DrawKey(self,k.x,k.y,k.w,k.h)
  if mx>=k.x and my>=k.y and mx<k.x+k.w and my<k.y+k.h then self:drawRectBorder(k.x+2,k.y+2,k.w-4,k.h-4,.6,1,1,1) end
  local tc=B.KeyText();local s=keyLabel(self,k);local tm=getTextManager()
  local w=tm:MeasureStringX(UIFont.Medium,s);local sc=math.min(1,(k.w-16)/math.max(1,w))
  self:drawTextZoomed(s,k.x+(k.w-w*sc)/2,k.y+(k.h-tm:MeasureStringY(UIFont.Medium,'Ag')*sc)/2,sc,tc[1],tc[2],tc[3],1,UIFont.Medium)
 end
end
local twoRender=Reveal.render
Reveal.render=function(self,...)
 local r=twoRender(self,...)
 B.DrawTwoKeys(self)
 return r
end
local twoDown=Reveal.onMouseDown
Reveal.onMouseDown=function(self,x,y,...)
 local a,b=B.TwoKeys(self)
 if a then
  for _,k in ipairs({a,b}) do
   if x>=k.x and y>=k.y and x<k.x+k.w and y<k.y+k.h then
    if k.act=='close' then self:onCloseX() else self:onContinue() end
    return true
   end
  end
  local _,__,___,____,sx,sy,sw,sh=self:buttonRects()
  if x>=sx and y>=sy and x<sx+sw and y<sy+sh then return true end
 end
 return twoDown(self,x,y,...)
end
-- "Open All" leaves the inventory menu: boxes are opened one by one and the scene
-- offers CONTINUE while more are left.
function B.RemoveOpenAll(context)
 if not context or not context.options or not context.removeOptionByName then return end
 local ok,probe=pcall(getText,'UI_RPG_Randombox_OpenAll','987654')
 local prefix=ok and type(probe)=='string' and probe:match('^(.-)987654') or nil
 if not prefix or prefix=='' then return end
 local names={}
 for _,o in ipairs(context.options) do
  local n=o and o.name
  if type(n)=='string' and n:sub(1,#prefix)==prefix and n:sub(#prefix+1):match('^%d+') then names[#names+1]=n end
 end
 for _,n in ipairs(names) do context:removeOptionByName(n) end
 -- v0.10.52: the odds window opens with the clicked box type (Rare/Legendary odds).
 local okO,oddsName=pcall(getText,'UI_RPG_BoxOdds_Context')
 for _,o in ipairs(context.options) do
  if okO and o and o.name==oddsName and o.target and o.target.getFullType then
   local box=o.target
   o.onSelect=function()
    local okC,Cat=pcall(require,'RPG_Shared_BoxCatalog')
    local id=okC and Cat.itemId and Cat.itemId(box) or 'default'
    if RPG_RandomboxOddsUI and RPG_RandomboxOddsUI.Open then RPG_RandomboxOddsUI.Open(id or 'default',box:getFullType()) end
   end
  end
 end
end
if Events and Events.OnFillInventoryObjectContextMenu then
 Events.OnFillInventoryObjectContextMenu.Add(function(_,context) pcall(B.RemoveOpenAll,context) end)
end
-- v0.10.49: a multi-box open (Open All) arrives as one server packet. It is played
-- as one scene per box: the first now, the others on CONTINUE (or after the
-- delivery scene when the page is closed). Presentation only: the server already
-- granted every item.
local REMAIN_KEY={['RPGSkillTree.Randombox_Normal']='remainingNormal',['RPGSkillTree.Randombox_Rare']='remainingRare',['RPGSkillTree.Randombox_Legendary']='remainingLegendary'}
function B.Split(args)
 local rewards=type(args)=='table' and type(args.rewards)=='table' and args.rewards or {}
 local n=math.min(#rewards,200)
 if n<=1 or args.prpgeSP then return {args} end
 local out={}
 for i=1,n do
  local p={};for k,v in pairs(args) do p[k]=v end
  p.rewards={rewards[i]}
  p.rewardTiers={type(args.rewardTiers)=='table' and args.rewardTiers[i] or nil}
  p.rewardCounts={type(args.rewardCounts)=='table' and tonumber(args.rewardCounts[i]) or 1}   -- 1.0.12
  p.opened=1;p.sceneIndex=i;p.sceneCount=n
  local extra=n-i
  p.remainingMatching=(tonumber(args.remainingMatching) or 0)+extra
  p.remainingTotal=p.remainingMatching
  local key=REMAIN_KEY[args.boxType];if key then p[key]=(tonumber(args[key]) or 0)+extra end
  if i>1 then p.requestId='' end
  p.claimId=args.claimId
  out[i]=p
 end
 return out
end
local oldResult=Reveal.OnResult
Reveal.OnResult=function(args)
 local scenes=B.Split(args)
 if #scenes>1 then
  B.split={};for i=2,#scenes do B.split[#B.split+1]=scenes[i] end
  B.nextAt=nil
 end
 return oldResult(scenes[1])
end
-- The next queued scene plays in the same window (no new page, no transition).
function B.NextScene(self)
 local p=table.remove(B.split,1);if not p then return false end
 self._sceneCount=(self._sceneCount or 1)+1
 self:present(p.tier,1,'');self:accept(p)
 return true
end
local oldAccept=Reveal.accept
-- The original cinematic accepts at most 80 preview candidates. Sample the
-- expanded pool across all tiers so entries after slot 80 are not always hidden.
-- This affects only the reel: the server's winner and probabilities are unchanged.
function B.PreviewEntries(entries,requestId)
 if type(entries)~='table' or #entries<=80 then return entries end
 local seed=1
 for i=1,#tostring(requestId or '') do seed=(seed*31+string.byte(tostring(requestId or ''),i))%2147483647 end
 local shuffled={};for i,row in ipairs(entries) do shuffled[i]=row end
 for i=#shuffled,2,-1 do
  seed=(seed*16807+17)%2147483647
  local j=1+math.floor(seed/2147483647*i)
  shuffled[i],shuffled[j]=shuffled[j],shuffled[i]
 end
 local result={};local selected={};local tiers={}
 for _,row in ipairs(shuffled) do
  local tier=row.tier or 'Normal'
  if not tiers[tier] then result[#result+1]=row;selected[row]=true;tiers[tier]=true end
 end
 for _,row in ipairs(shuffled) do
  if #result>=80 then break end
  if not selected[row] then result[#result+1]=row end
 end
 return result
end
-- v0.10.51: the server holds each reward until its scene is claimed.
function B.Claim(self)
 if not self or self._claimed or not self._claimId then return false end
 self._claimed=true
 local args={id=self._claimId,index=self._claimIndex or 1}
 local single=isMultiplayer and not isMultiplayer()
 local p=(getPlayer and getPlayer()) or (getSpecificPlayer and getSpecificPlayer(0))
 if single and type(PRPGE_SP_BoxClaim)=='function' then PRPGE_SP_BoxClaim(p,args)
 elseif sendClientCommand and p then sendClientCommand(p,'PRPGEBoxDelivery','Claim',args) end
 return true
end
Reveal.accept=function(self,payload)
 -- A new scene in the same window claims the previous one first.
 B.Claim(self);self._trashed=false;self._trashArm=nil
 self._claimId=payload.claimId;self._claimIndex=payload.sceneIndex or payload.claimIndex or 1;self._claimed=false
 self._prpgeSP=payload.prpgeSP==true
 if type(payload.previewEntries)=='table' and #payload.previewEntries>80 then
  local copy={};for k,v in pairs(payload) do copy[k]=v end
  copy.previewEntries=B.PreviewEntries(payload.previewEntries,payload.requestId);payload=copy
 end
 return oldAccept(self,payload)
end
local oldContinue=Reveal.onContinue
Reveal.onContinue=function(self,...)
 if self._prpgeSP then return self:onCloseX() end
 if #B.split>0 and (self.stage=='reveal' or self.stage=='empty') then return B.NextScene(self) end
 return oldContinue(self,...)
end
local oldSkip=Reveal.onSkip
Reveal.onSkip=function(self,...)
 if self._prpgeSP and self.stage~='rolling' then return self:onCloseX() end
 if #B.split>0 and (self.stage=='reveal' or self.stage=='empty') then return B.NextScene(self) end
 return oldSkip(self,...)
end
local function pal()
 local ok,PDA=pcall(require,'PRPGE_PDA');return ok and type(PDA)=='table' and PDA.P or nil
end
function B.DrawKey(self,x,y,w,h)
 local P=pal();local bg=P and P.button or {.026,.078,.052};local c=P and P.phosphor or {.36,.92,.60}
 self:drawRect(x,y,w,h,1,bg[1],bg[2],bg[3])
 self:drawRectBorder(x,y,w,h,1,c[1],c[2],c[3])
 self:drawRect(x+4,y+h-3,w-8,2,1,c[1],c[2],c[3])
end
function B.KeyText() local P=pal();return P and P.text or {.84,.95,.87} end
local oldRender=Reveal.render
Reveal.render=function(self,...)
 if not self._prpgeSP then return oldRender(self,...) end
 -- Keep the underlying skill-tree HUD visible around the existing reveal card.
 local originalDraw=self.drawRect
 self.drawRect=function(o,x,y,w,h,a,r,g,b)
  if x==0 and y==0 and w==o.width and h==o.height and a==.91 then a=.35 end
  return originalDraw(o,x,y,w,h,a,r,g,b)
 end
 oldRender(self,...)
 self.drawRect=originalDraw
 if self.stage=='reveal' or self.stage=='empty' then
  local _,__,___,____,x,y,w,h=self:buttonRects()
  -- PDA key: phosphor body and edge (v0.10.45).
  B.DrawKey(self,x,y,w,h)
  local tc=B.KeyText();self:drawTextCentre(L.Get(self._pdaDock and 'BoxClaim' or 'BoxReturn'),x+w/2,y+9,tc[1],tc[2],tc[3],1,UIFont.Medium)
 end
end
-- v0.10.47: a box played as a PDA page ends with CLAIM NOW and the PDA delivery
-- scene ("sending the item to your inventory"), then the skill tree. Items were
-- already granted by the server; this is presentation only.
local function itemName(ft)
 local ok,item=pcall(function() return getScriptManager():FindItem(ft) end)
 local name=ok and item and item.getDisplayName and item:getDisplayName()
 return name or tostring(ft or '')
end
function B.ClaimTitle(self)
 local n=math.max(tonumber(self.opened) or 0,self._sceneCount or 1)
 if n>1 then return string.format(L.Get('ClaimItems'),math.floor(n)) end
 return itemName(self.reward)
end
local function claimable(self) return self._pdaDock and (self.stage=='reveal' or self.stage=='empty') end
-- Inventory boxes with none left: the greyed CONTINUE key becomes CLAIM NOW.
local function claimKey(self)
 if not claimable(self) or self._prpgeSP or self.stage~='reveal' then return false end
 if self._bank then return false end   -- 1.0.12: a bank box has its own two keys (BACK TO THE BANK / OPEN ANOTHER)
 return (tonumber(self.remainingTotal) or 0)<=0
end
B.ClaimKey=claimKey
local oldClose=Reveal.onCloseX
Reveal.onCloseX=function(self,...)
 B.Claim(self)
 local claimed=false
 if claimable(self) and self.stage=='reveal' and not self._trashed then   -- v0.10.97: nothing to deliver once thrown away
  local ui=RPGSkillTreeUI and RPGSkillTreeUI.instance
  if ui then claimed=pcall(function() require('PRPGE_PDA').Claim(ui,B.ClaimTitle(self)) end) end
 end
 if #B.split>0 then
  local PDA=require('PRPGE_PDA')
  B.nextAt=now()+(claimed and math.floor(((PDA.CLAIM_TIME or 2.9)+.25)*1000) or 150)
 end
 return oldClose(self,...)
end
local oldDown=Reveal.onMouseDown
Reveal.onMouseDown=function(self,x,y,...)
 if claimKey(self) then
  local _,__,___,____,sx,sy,sw,sh=self:buttonRects()
  if x>=sx and y>=sy and x<sx+sw and y<sy+sh then self:onCloseX();return true end
 end
 return oldDown(self,x,y,...)
end
local plainRender=Reveal.render
Reveal.render=function(self,...)
 local r=plainRender(self,...)
 if not self._prpgeSP and claimKey(self) then
  local _,__,___,____,x,y,w,h=self:buttonRects()
  B.DrawKey(self,x,y,w,h)
  local tc=B.KeyText();self:drawTextCentre(L.Get('BoxClaim'),x+w/2,y+9,tc[1],tc[2],tc[3],1,UIFont.Medium)
 end
 return r
end
-- v0.10.97: throw the reward away. The key sits at the top left of the card, away from CLAIM; the first click arms
-- it ("Click again to throw it away", 3 s), the second throws it away with a sound. The server never delivers it.
B.TRASH_ARM_MS=3000
function B.TrashRect(self)
 if self.stage~='reveal' or self._claimed or not self._claimId then return nil end
 return {x=self.cx+18,y=self.cy+18,w=40,h=40}
end
local function armed(self) return self._trashArm and now()-self._trashArm<B.TRASH_ARM_MS end
function B.DrawTrash(self)
 local r=B.TrashRect(self);if not r then return end
 local mx,my=self:getMouseX(),self:getMouseY();local hover=mx>=r.x and my>=r.y and mx<r.x+r.w and my<r.y+r.h
 local P=pal();local bg=P and P.button or {.026,.078,.052};local c=armed(self) and {1,.45,.36} or (P and P.phosphor or {.36,.92,.60})
 self:drawRect(r.x,r.y,r.w,r.h,1,bg[1],bg[2],bg[3]);self:drawRectBorder(r.x,r.y,r.w,r.h,1,c[1],c[2],c[3])
 local a=hover and 1 or .85
 self:drawRect(r.x+r.w/2-5,r.y+7,10,3,a,c[1],c[2],c[3])                     -- handle
 self:drawRect(r.x+8,r.y+10,r.w-16,3,a,c[1],c[2],c[3])                      -- lid
 self:drawRectBorder(r.x+11,r.y+15,r.w-22,r.h-22,a,c[1],c[2],c[3])          -- bin
 for i=1,3 do self:drawRect(r.x+11+(r.w-22)*i/4-1,r.y+18,2,r.h-28,a,c[1],c[2],c[3]) end
 local label=armed(self) and L.Get('BoxTrashConfirm') or hover and L.Get('BoxTrash') or nil
 if label then self:drawText(label,r.x+r.w+10,r.y+r.h/2-8,c[1],c[2],c[3],1,UIFont.Small) end
end
function B.Trash(self)
 if not B.TrashRect(self) then return false end
 self._claimed=true;self._trashed=true;self._trashArm=nil
 local args={id=self._claimId,index=self._claimIndex or 1}
 local single=isMultiplayer and not isMultiplayer()
 local p=(getPlayer and getPlayer()) or (getSpecificPlayer and getSpecificPlayer(0))
 if single and type(PRPGE_SP_BoxTrash)=='function' then PRPGE_SP_BoxTrash(p,args)
 elseif sendClientCommand and p then sendClientCommand(p,'PRPGEBoxDelivery','Trash',args) end
 pcall(function() require('RPG_Client_ModAudio').play('PRPGE_Box_Trash') end)
 B.message=L.Get('BoxTrashed');B.messageUntil=now()+4000
 if #B.split>0 then B.NextScene(self) else self:onCloseX() end
 return true
end
local trashDown=Reveal.onMouseDown
Reveal.onMouseDown=function(self,x,y,...)
 local r=B.TrashRect(self)
 if r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h then
  if armed(self) then B.Trash(self) else self._trashArm=now() end
  return true
 end
 return trashDown(self,x,y,...)
end
local trashRender=Reveal.render
Reveal.render=function(self,...)
 local res=trashRender(self,...)
 B.DrawTrash(self)
 return res
end
function B.Status()
 if B.messageUntil and now()>B.messageUntil and not B.pending then B.message=nil end
 return B.message
end
function B.RetryReady() return B.pending and now()-(B.sentAt or 0)>8000 end
function B.CanRoll(state)
 local cfg=require 'PRPGE_Settings'
 if not cfg.Get('BoxSPEnabled') then return false end
 if not require('PRPGE_BoxGate').Open(state) then return false end   -- 1.0.12: a trader unlocked first
 local sp=(tonumber(state.skillPoints) or 0)-(tonumber(state.spentPoints) or 0)-(tonumber(state.geneSpentPoints) or 0)
 return (B.pending and B.RetryReady() or not B.pending and sp>=cfg.Get('BoxSPCost')) and not Reveal.instance
end
function B.Roll(player)
 local state=RPG_ClientState and RPG_ClientState.state or {}
 if not B.CanRoll(state) then return false end
 local single=not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer()))
 if single and type(PRPGE_SP_BoxRoll)~='function' then B.message=L.Get('BoxUnavailable');return false end
 if not single and type(sendClientCommand)~='function' then B.message=L.Get('BoxUnavailable');return false end
 local id=B.pending or Reveal.BeginRequest('Normal',1)
 B.pending=id;B.sentAt=now();B.message=L.Get('BoxWaiting')
 if single then PRPGE_SP_BoxRoll(player,{requestId=id})
 else sendClientCommand(player,'PRPGEBoxes','Roll',{requestId=id}) end
 return true
end
function B.Result(data)
 if type(data)~='table' or data.requestId~=B.pending then return end
 B.pending=nil;B.messageUntil=now()+7000
 if not data.ok then Reveal.pending[data.requestId]=nil;B.message=L.Get(data.error or 'BoxGrantFailed');return end
 B.message=L.Get('BoxGranted')
 Reveal.OnResult({requestId=data.requestId,claimId=data.claimId,prpgeSP=true,tier='Normal',boxId='default',
  boxType='PRPGE_SkillPoint',opened=1,rewards={data.reward},rewardTiers={data.rewardTier},rewardCounts={tonumber(data.n) or 1},
  previewEntries=data.previewEntries or {},remainingMatching=0,remainingTotal=0})
end
Events.OnServerCommand.Add(function(module,command,args)
 if module=='PRPGEBoxes' and command=='Result' then B.Result(args) end
end)
function B.Tick()
 if not B.nextAt or now()<B.nextAt or Reveal.instance then return end
 B.nextAt=nil
 local p=table.remove(B.split,1);if not p then return end
 Reveal.queue[#Reveal.queue+1]=p
 Reveal.showNext()
end
if Events.OnTick then require('PRPGE_Tick').Add(function() pcall(B.Tick) end,1,'BoxClient') end
Events.OnGameStart.Add(function() B.pending=nil;B.message=nil;B.split={};B.nextAt=nil end)
return B
