-- Survivor PDA: the server events on this machine (the XP event and the Mystery Box hunt) - what the server sent
-- (value, end on the server's real clock, the server's clock when it was sent), for the HUD side tag, the mails and
-- the admin panel. Presentation only.
local B={MODULE='PRPGEBoost',state=nil,hunt=nil,offset=0}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function T(k,fb) local ok,s=pcall(getText,'UI_PRPGE_'..k);if ok and type(s)=='string' and s~='UI_PRPGE_'..k then return s end;return fb end
-- the XP event
function B.Accept(a)
 if type(a)~='table' then return end
 local e,n=tonumber(a.endsAt),tonumber(a.now)
 if e and n and e>n and (tonumber(a.mult) or 0)>1 then B.state={mult=tonumber(a.mult),endsAt=e,id=a.id,mins=a.mins};B.offset=n-ms()
 else B.state=nil end
 B.label=nil
end
-- the Mystery Box hunt
function B.AcceptHunt(a)
 if type(a)~='table' then return end
 local e,n=tonumber(a.endsAt),tonumber(a.now)
 if e and n and e>n and (tonumber(a.chance) or 0)>0 then B.hunt={chance=tonumber(a.chance),endsAt=e,id=a.id,mins=a.mins};B.offset=n-ms()
 else B.hunt=nil end
end
local function left(s) if not s then return 0 end;local r=s.endsAt-(ms()+B.offset);if r<=0 then return 0 end;return math.floor(r/1000) end
-- seconds left (the server's clock, as far as this machine knows it)
function B.Remaining() return left(B.state) end
function B.HuntRemaining() return left(B.hunt) end
function B.Active() return B.state~=nil and left(B.state)>0 end
function B.HuntActive() return B.hunt~=nil and left(B.hunt)>0 end
function B.Mult() return B.Active() and B.state.mult or 1 end
function B.FmtMult(m) m=tonumber(m) or 1;if math.abs(m-math.floor(m))<.001 then return tostring(math.floor(m)) end;return (string.format('%.2f',m):gsub('0+$','')) end
function B.Clock(sec)
 sec=math.max(0,math.floor(tonumber(sec) or 0));local h=math.floor(sec/3600);local m=math.floor(sec%3600/60);local s=sec%60
 if h>0 then return string.format('%d:%02d:%02d',h,m,s) end
 return string.format('%02d:%02d',m,s)
end
function B.Duration(mins)
 mins=math.floor(tonumber(mins) or 0)
 if mins>=60 and mins%60==0 then return string.format(T('BoostHours','%s h'),tostring(mins/60)) end
 return string.format(T('BoostMinutes','%s min'),tostring(mins))
end
-- one line about the XP event (admin panel, tests), rebuilt once a second
local lastS
function B.Label()
 local r=B.Remaining()
 if B.label and r==lastS then return B.label end
 lastS=r;B.label=string.format(T('XPBoostHud','XP x%s  -  %s'),B.FmtMult(B.state and B.state.mult),B.Clock(r))
 return B.label
end
----------------------------------------------------------------------------
-- On screen: a tag fixed to the side of the player HUD card (right of it, left when the card is at the right edge of
-- the screen), never over the card or its alerts. One row per event running: the XP event (gold) and the Mystery
-- Box hunt (blue), each with its value and countdown (orange in the last minute). When an event starts, the
-- survivors online hear a chime and the tag opens wider with the announcement for a few seconds.
----------------------------------------------------------------------------
local GOLD={1,.80,.25};local BLUE={.45,.75,1};local LATE={1,.48,.28}
local tex={}
local function icon(n) if tex[n]==nil then tex[n]=getTexture and getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..n..'.png') or false end;return tex[n] or nil end
B.INTRO=4.5
B.seen={}
-- the start of an event this machine shows: once per event, only when it began moments ago (not on every login)
local function intro(kind,s)
 if not s or not s.id then return nil end
 local seen=B.seen[kind]
 if not seen or seen.id~=s.id then
  seen={id=s.id};B.seen[kind]=seen
  local started=s.endsAt-(tonumber(s.mins) or 0)*60000
  if (ms()+B.offset)-started<20000 then seen.at=ms();pcall(function() require('PRPGE_PDA').Sound('XPEvent') end) end
 end
 return seen.at
end
function B.Intro() return intro('xp',B.state) end
local function rounded(ui,x,y,w,h,r,fill,fa)
 local ok,Skin=pcall(require,'PRPGE_Skin')
 if ok and Skin.Rounded then Skin.Rounded(ui,x,y,w,h,r,fill,fa) else ui:drawRect(x,y,w,h,fa,fill[1],fill[2],fill[3]) end
end
-- the rows running now: {icon, big, small, colour, intro title, intro line, intro start}
function B.Rows()
 local rows={}
 if B.Active() then
  local r=B.Remaining()
  rows[#rows+1]={'XP','x'..B.FmtMult(B.state.mult),B.Clock(r),r<60 and LATE or GOLD,T('XPBoostStart','XP EVENT STARTED!'),
   string.format(T('XPBoostStartSub','Every XP reward x%s for %s'),B.FmtMult(B.state.mult),B.Duration(B.state.mins)),intro('xp',B.state),T('XPTag','XP EVENT')}
 end
 if B.HuntActive() then
  local r=B.HuntRemaining()
  rows[#rows+1]={'Parcel',B.FmtMult(B.hunt.chance)..'%',B.Clock(r),r<60 and LATE or BLUE,T('HuntStart','BOX HUNT STARTED!'),
   string.format(T('HuntStartSub','Every kill can drop a Mystery Box (%s) for %s'),B.FmtMult(B.hunt.chance)..'%',B.Duration(B.hunt.mins)),intro('hunt',B.hunt),T('HuntTag','BOX HUNT')}
 end
 return rows
end
-- ui: the HUD card; ox, oy: its shake; h: its height; s: its scale
-- 1.0.12: a tag never thinner than its three lines (the name, the value, the time: B.MinRow, read once from the fonts);
-- with more events than fit beside the card the column grows under it
B.MIN_ROW=58
function B.MinRow(s)
 if not B._minRow then local tm=getTextManager and getTextManager();local ok,bh,sh=pcall(function() return tm:MeasureStringY(UIFont.Medium,'A'),tm:MeasureStringY(UIFont.Small,'A') end)
  B._minRow=(ok and tonumber(bh) and tonumber(sh)) and math.max(B.MIN_ROW,bh+sh*2+8) or B.MIN_ROW end
 return math.max(math.floor(B.MIN_ROW*(s or 1)),B._minRow)
end
-- 1.0.12 (user: the tags ran off the screen with the card low on it): the column grows down beside the card when it
-- fits, up when it fits above, else it is split into columns side by side (the next one farther from the card) that
-- fit the taller room; it never leaves the screen. top = where the column starts, from the card's top
function B.Layout(ui,h,s,n)
 s=s or 1;n=n or #B.Rows();h=h or 0;local gy=4*s
 local rh=math.max(B.MinRow(s),math.floor((h-(n-1)*gy)/math.max(1,n)))
 local sh,ay=1080,0;pcall(function() sh=getCore():getScreenHeight();ay=ui:getAbsoluteY() end)
 local down=sh-4-ay;local up=ay+h-4
 local function tall(k) return k*rh+(k-1)*gy end
 local per=math.max(1,n);local full=tall(per)
 if full>down and full>up then
  local room=math.max(down,up,h);per=math.max(1,math.floor((room+gy)/(rh+gy)));per=math.ceil(n/math.ceil(n/per));full=tall(per)
 end
 local top=0
 if full>down then if full<=up then top=h-full else top=math.max(4-ay,math.min(0,down-full)) end end
 return {rh=rh,per=per,cols=math.ceil(math.max(1,n)/per),top=top,full=full}
end
-- how far below the card's top the tags reach (the A-Life tracker goes under that)
function B.Height(h,s,ui) local n=#B.Rows();if n==0 then return 0 end;local L=B.Layout(ui,h,s,n);return math.max(h or 0,L.top+L.full) end
function B.Draw(ui,animated,ox,oy,h,s)
 local rows=B.Rows();if #rows==0 then return end
 local tm=getTextManager();local core=getCore();if not (tm and core) then return end
 ox,oy,s=ox or 0,oy or 0,s or 1;h=h or ui.height
 local now=ms();local t=now/1000
 local opening=0
 for _,r in ipairs(rows) do if r[7] and now-r[7]<B.INTRO*1000 then opening=math.max(opening,math.min(1,(now-r[7])/250,(B.INTRO*1000-(now-r[7]))/600)) end end
 local tw=math.floor((132+170*opening)*s);local gap=math.floor(7*s)
 local n=#rows;local L=B.Layout(ui,h,s,n);local rh=L.rh   -- 1.0.12: down, up or in columns, always on the screen
 local right=ui:getAbsoluteX()+ui.width+gap+L.cols*(tw+gap)-gap<=core:getScreenWidth()-4
 local x0=right and ui.width+gap+ox or -gap-tw+ox
 for i,r in ipairs(rows) do
  local col=math.floor((i-1)/L.per);local row=(i-1)-col*L.per
  local x=right and x0+col*(tw+gap) or x0-col*(tw+gap)
  local y=oy+L.top+row*(rh+4*s);local c=r[4]
  local pulse=animated and .6+.4*math.sin(t*(c==LATE and 6 or 2.2)+i) or .8
  -- the connector to the card
  if col==0 then local cx=right and ui.width+ox or x+tw;ui:drawRect(cx,y+rh/2-2*s,gap,4*s,.75,c[1],c[2],c[3]) end   -- the first column is joined to the card
  ui:drawRect(x-3,y-3,tw+6,rh+6,.10*pulse,c[1],c[2],c[3])
  rounded(ui,x,y,tw,rh,math.floor(8*s),{c[1]*.11,c[2]*.11,c[3]*.11},.94)
  ui:drawRectBorder(x,y,tw,rh,.55+.45*pulse,c[1],c[2],c[3])
  if animated then local sx=x+8+((t*.30+i*.4)%1)*(tw-24);ui:drawRect(sx,y+3,10*s,rh-6,.08,1,1,.95) end
  local is=math.floor(math.min(rh-12*s,30*s));local item=tostring(r[1]):sub(1,5)=='Item_';local ic=item and B.ItemTex and B.ItemTex(r[1]) or icon(r[1])   -- 1.0.12: item icons in their own colours
  if ic then if item then ui:drawTextureScaled(ic,x+8*s,y+(rh-is)/2,is,is,1,1,1,1) else ui:drawTextureScaled(ic,x+8*s,y+(rh-is)/2,is,is,1,c[1],c[2],c[3]) end end
  local tx=x+is+16*s;local room=tw-is-30*s
  local fresh=r[7] and now-r[7]<B.INTRO*1000
  if fresh and opening>.6 then
   ui:drawTextZoomed(r[5],tx,y+rh/2-tm:MeasureStringY(UIFont.Medium,'A')-1,math.min(1,room/math.max(1,tm:MeasureStringX(UIFont.Medium,r[5]))),c[1],c[2],c[3],1,UIFont.Medium)
   ui:drawTextZoomed(r[6],tx,y+rh/2+1,math.min(1,room/math.max(1,tm:MeasureStringX(UIFont.Small,r[6]))),1,.95,.85,1,UIFont.Small)
  else
   local big=UIFont.Medium;local small=UIFont.Small
   local bh,sh=tm:MeasureStringY(big,'A'),tm:MeasureStringY(small,'A')
   if rh>=bh+sh*2+6 then ui:drawTextZoomed(r[8],tx,y+(rh-bh-2*sh)/2,math.min(1,room/math.max(1,tm:MeasureStringX(small,r[8]))),c[1],c[2],c[3],.75,small) end
   local y0=rh>=bh+sh*2+6 and y+(rh-bh-2*sh)/2+sh or y+(rh-bh-sh)/2
   ui:drawTextZoomed(r[2],tx,y0,math.min(1,room/math.max(1,tm:MeasureStringX(big,r[2]))),c[1],c[2],c[3],1,big)
   ui:drawTextZoomed(r[3],tx,y0+bh,math.min(1,room/math.max(1,tm:MeasureStringX(small,r[3]))),1,.95,.85,1,small)
  end
 end
end
function B.Request()
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p then return end
 if single() then
  local ok,S=pcall(require,'PRPGE_XPBoostServer');if ok and type(S)=='table' and S.State then B.Accept(S.State()) end
  local okH,H=pcall(require,'PRPGE_BoxHuntServer');if okH and type(H)=='table' and H.State then B.AcceptHunt(H.State()) end
 elseif sendClientCommand then sendClientCommand(p,B.MODULE,'Get',{}) end
end
if Events then
 if Events.OnServerCommand then Events.OnServerCommand.Add(function(module,command,args)
  if module~=B.MODULE then return end
  if command=='State' then B.Accept(args) elseif command=='Hunt' then B.AcceptHunt(args) end
 end) end
 if Events.OnGameStart then Events.OnGameStart.Add(B.Request) end
 if Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function() B.Request() end) end
end
PRPGE_XPBoostClient=B
return B
