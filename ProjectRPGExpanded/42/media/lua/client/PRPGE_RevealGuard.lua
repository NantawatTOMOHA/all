-- Survivor PDA 1.0.12 (user report, again after 1.0.11: Bank > MYSTERY BOXES > OPEN NOW "does nothing"; the game log
-- showed the server opening every box - "[RPG Randombox][SV] OPEN ... DONE opened=1" - so the reveal window is what
-- never came up). The reveal makes a new window only while no other one is registered (showNext returns at once when
-- RPG_RandomboxRevealUI.instance is set), so one old window that is hidden, gone from the game's UI list or finished off
-- screen kept every later box waiting in the queue for good. This guard:
--  * clears such an old window before a new box is shown (its own close first: its reward is claimed as usual; the
--    server delivers a held reward after 2 minutes anyway, so nothing is lost),
--  * watches a box asked for by the bank: when its reveal is not on screen 2.5 s after the box result, it is brought up
--    (queued box shown, a stuck window cleared), and the reason goes to console.txt once,
--  * reports a box that never came back from the opener (the bank called it inside a pcall that hid its error).
if isServer and isServer() and not (isClient and isClient()) then return {} end
require 'RPG_Client_RandomboxRevealUI'
local R=RPG_RandomboxRevealUI
local G={WAIT=2500,GIVEUP=9000,NORESULT=3000}
if type(R)~='table' then return G end
if R._PRPGE_GUARD then return R._PRPGE_GUARD end
R._PRPGE_GUARD=G
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function log(s) print('[PRPGE Box] '..s) end
local function inList(w)
 if not (UIManager and UIManager.getUI) or not w.javaObject then return true end
 local ok,l=pcall(UIManager.getUI);if not ok or not l or not l.contains then return true end
 local ok2,v=pcall(function() return l:contains(w.javaObject) end)
 return not ok2 or v==true
end
local function shown(w)
 if not w then return false end
 local okV,vis=pcall(function() return w:isVisible() end)
 return okV and vis==true and inList(w) and (tonumber(w.x) or 0)>-1000 and (tonumber(w.y) or 0)>-1000
end
G.Shown=shown
-- why an old window can no longer show anything (nil = it is fine)
function G.Why(w)
 if not w then return nil end
 local okV,vis=pcall(function() return w:isVisible() end)
 if okV and vis==false then return 'hidden' end
 if w._prpgeMade and ms()-w._prpgeMade>600 and not inList(w) then return 'closed' end
 return nil
end
function G.Drop(w,why)
 log('an old Mystery Box window ('..tostring(why)..', stage '..tostring(w.stage)..') was cleared so the new box can show')
 if type(w.onCloseX)=='function' then pcall(w.onCloseX,w) end
 if R.instance==w then pcall(function() w:removeFromUIManager() end);R.instance=nil end
end
-- before a new box is shown: an old window that cannot show it goes; a finished one parked off screen too
local show=R.showNext
R.showNext=function(...)
 local w=R.instance
 if w and #(R.queue or {})>0 then
  local why=G.Why(w)
  if not why and (w.stage=='reveal' or w.stage=='empty') and w._pdaParked and not shown(w) then why='finished, off screen' end
  if why then G.Drop(w,why) end
 end
 local r=show(...)
 local n=R.instance;if n and not n._prpgeMade then n._prpgeMade=ms() end
 return r
end
-- the bank's OPEN NOW: watched until its reveal is on screen
local onResult=R.OnResult
R.OnResult=function(args,...)
 local o=R.bankOpen;local id=type(args)=='table' and tostring(args.requestId or '') or ''
 if o and id~='' and id==tostring(o.rid or '') then G.want={rid=id,at=ms()};G.asked=nil end
 return onResult(args,...)
end
function G.Asked(rid) if rid and rid~='' then G.asked={rid=tostring(rid),at=ms()} end end
function G.Tick()
 local t=ms()
 local a=G.asked
 if a and t-a.at>G.NORESULT then G.asked=nil;log('OPEN NOW: the box opener sent no result for '..a.rid..' (see the line before for its error)') end
 local g=G.want;if not g then return end
 local w=R.instance
 if w and tostring(w.requestId or '')==g.rid and shown(w) then G.want=nil;return end
 if t-g.at<G.WAIT then return end
 if t-g.at>G.GIVEUP then G.want=nil;return end
 if not g.logged then
  g.logged=true
  log('OPEN NOW: the reveal was not on screen after '..math.floor((t-g.at)/100)/10 ..' s (window '..(w and ('stage '..tostring(w.stage)..', request '..tostring(w.requestId)..', visible '..tostring(w.isVisible and w:isVisible())..', parked '..tostring(w._pdaParked)..', docked '..tostring(w._pdaDock)..', x '..tostring(w.x)) or 'none')..', queued '..#(R.queue or {})..'): bringing it up')
 end
 if w and tostring(w.requestId or '')~=g.rid then
  local why=G.Why(w) or ((w.stage=='reveal' or w.stage=='empty') and not shown(w) and 'finished, off screen') or nil
  if why then G.Drop(w,why);w=nil end
 end
 if not R.instance and #(R.queue or {})>0 then pcall(R.showNext) end
 w=R.instance
 -- a window of its own that stays off screen while the PDA is not showing it: shown full screen
 if w and tostring(w.requestId or '')==g.rid and not shown(w) and not w._pdaDock then
  pcall(function() w.keepOnScreen=false;w._pdaParked=false;w._pdaWaiting=false;w:setVisible(true);w:setX(0);w:setY(0);w:bringToTop() end)
 end
end
local okT,Tick=pcall(require,'PRPGE_Tick')
if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() if G.want or G.asked then G.Tick() end end,10,'RevealGuard') end
PRPGE_RevealGuard=G
return G
