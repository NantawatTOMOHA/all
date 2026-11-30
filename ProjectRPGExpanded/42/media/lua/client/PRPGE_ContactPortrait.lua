-- v0.10.54: 3D portraits of other survivors (PDA contacts, contact requests).
-- A contact loaded on this client is drawn from their live character; anyone
-- else from the look the server saved (sex, skin, hair, beard, worn clothes),
-- rebuilt once into a SurvivorDesc and cached. A small pool of top-level models
-- is shared by every slot on screen. Presentation only.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local Portrait=require 'PRPGE_Portrait'
local C={MAX=10,pool={},descs={}}
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
-- Live character of a survivor, if this client has it (online and nearby enough).
local function liveChar(u)
 if not u or u=='' then return nil end
 local me=getSpecificPlayer and getSpecificPlayer(0)
 if me and me.getUsername and me:getUsername()==u then return me end
 if type(getPlayerFromUsername)~='function' then return nil end
 local ok,p=pcall(getPlayerFromUsername,u)
 return ok and p or nil
end
C.LiveChar=liveChar
local function key(look)
 local parts={look.f and 'F' or 'M',tostring(look.skin or ''),tostring(look.hair or ''),tostring(look.beard or '')}
 if type(look.hc)=='table' then for i=1,3 do parts[#parts+1]=string.format('%.2f',tonumber(look.hc[i]) or 0) end end
 for _,t in ipairs(type(look.worn)=='table' and look.worn or {}) do parts[#parts+1]=tostring(t) end
 if type(look.tint)=='table' then for t,c in pairs(look.tint) do parts[#parts+1]=tostring(t)..'='..tostring(c[1])..','..tostring(c[2])..','..tostring(c[3]) end end
 if type(look.tex)=='table' then parts[#parts+1]='tex';for t,i in pairs(look.tex) do parts[#parts+1]=tostring(t)..'#'..tostring(i) end end
 if tonumber(look.dirt) then parts[#parts+1]='dirt'..tostring(look.dirt) end   -- v0.10.80
 return table.concat(parts,'|')
end
-- One SurvivorDesc per distinct look (false = could not be built: not retried).
function C.Desc(look)
 if type(look)~='table' or not SurvivorFactory then return nil end
 local k=key(look);local d=C.descs[k]
 if d~=nil then return d or nil end
 local ok,desc=pcall(function()
  local desc=SurvivorFactory.CreateSurvivor()
  desc:setFemale(look.f==true)
  if look.f then pcall(function() desc:getExtras():clear() end) end
  local hv=desc:getHumanVisual()
  if look.skin then pcall(function() hv:setSkinTextureIndex(look.skin) end) end
  if look.hair then pcall(function() hv:setHairModel(look.hair) end) end
  if look.beard and not look.f then pcall(function() hv:setBeardModel(look.beard) end) end
  -- v0.10.80: a grimy look (Dusty, the scrapper): dirt on every body part, like vanilla's own dirt.
  local dirt=tonumber(look.dirt)
  local function grime(v) if dirt and BloodBodyPartType then pcall(function() for i=0,BloodBodyPartType.MAX:index()-1 do v:setDirt(BloodBodyPartType.FromIndex(i),dirt) end end) end end
  grime(hv)
  if type(look.hc)=='table' and ImmutableColor then
   pcall(function()
    local c=ImmutableColor.new(look.hc[1] or .3,look.hc[2] or .2,look.hc[3] or .1,1)
    hv:setHairColor(c);hv:setBeardColor(c);hv:setNaturalHairColor(c);hv:setNaturalBeardColor(c)
   end)
  end
  pcall(function() desc:getWornItems():clear() end)
  if instanceItem then
   for _,t in ipairs(type(look.worn)=='table' and look.worn or {}) do
    pcall(function()
     local it=instanceItem(t)
     local loc=it and it.getBodyLocation and it:getBodyLocation()
     -- v0.10.74: a bag (Hank's hiking pack) is worn where it can be equipped, as vanilla wears backpacks.
     if (loc==nil or loc=='') and it and it.canBeEquipped then local e=it:canBeEquipped();if e and e~='' then loc=e end end
     -- v0.10.65: a tinted item (Kade's black hood).
     local c=type(look.tint)=='table' and look.tint[t]
     if c and ImmutableColor then it:getVisual():setTint(ImmutableColor.new(c[1],c[2],c[3],1)) end
     -- v0.10.75: a trader always wears the same colours (vanilla picks a random texture and tint per item).
     if type(look.tex)=='table' then
      local i=tonumber(look.tex[t]) or 0
      pcall(function() it:getVisual():setTextureChoice(i) end);pcall(function() it:getVisual():setBaseTexture(i) end)
      if not c and ImmutableColor then pcall(function() it:getVisual():setTint(ImmutableColor.new(1,1,1,1)) end) end
     end
     if dirt then pcall(function() grime(it:getVisual()) end) end   -- v0.10.80
     if loc then desc:setWornItem(loc,it) end
    end)
   end
  end
  return desc
 end)
 C.descs[k]=ok and desc or false
 return ok and desc or nil
end
-- The model for a slot (reused; the least recently placed one is taken over).
local function model(slot,opts)
 local e=C.pool[slot];if e then return e.m end
 local n=0;for _ in pairs(C.pool) do n=n+1 end
 if n>=C.MAX then
  local oldest,oslot
  for s,v in pairs(C.pool) do if not oldest or v.at<oldest.at then oldest=v;oslot=s end end
  C.pool[oslot]=nil;C.pool[slot]=oldest;Portrait.Hide(oldest.m);oldest.m.character=nil;oldest.m._desc=nil
  -- v0.10.58: the camera of the new slot (a trader close-up or a contact).
  local m=oldest.m;local o=opts or {}
  pcall(function() if m.setZoom then m:setZoom(o.zoom or 0) end;if m.setYOffset then m:setYOffset(o.yOffset or 0) end;if m.setDoRandomExtAnimations then m:setDoRandomExtAnimations(o.ext==true) end end)
  return m
 end
 local m=Portrait.New(opts or {})
 if not m then return nil end
 C.pool[slot]={m=m,at=now()};return m
end
-- Place a survivor's portrait. c = {u, look, on}; offline survivors get the glitch.
-- v0.10.57: opts = camera framing for a new slot (zoom, yOffset), e.g. a trader's upper body.
function C.Place(slot,owner,x,y,w,h,c,glitchText,opts)
 if not c then return false end
 -- v0.10.62: not before the page is on screen (PDA boot and loading transition), like
 -- the Dossier's survivor; meanwhile the well stays empty (no fallback icon either).
 local okP,PDA=pcall(require,'PRPGE_PDA')
 if okP and type(PDA)=='table' and PDA.ContentReady and not PDA.ContentReady(owner) then
  local e=C.pool[slot];if e and e.m then Portrait.Hide(e.m) end
  return true
 end
 local m=model(slot,opts);if not m then return false end
 C.pool[slot].at=now()
 local who={glitch=not c.on,glitchText=not c.on and glitchText or nil,connect=c.connect,connectText=c.connectText}   -- v0.10.100 / v0.10.101: connect = when the trader camera link opened
 local live=c.on and liveChar(c.u)
 if live then who.char=live else who.desc=C.Desc(c.look) end
 return Portrait.PlaceFor(m,owner,x,y,w,h,who)
end
function C.HideAll() for _,v in pairs(C.pool) do Portrait.Hide(v.m) end end
function C.Destroy() for s,v in pairs(C.pool) do Portrait.Destroy(v.m);C.pool[s]=nil end end
PRPGE_ContactPortrait=C
return C
