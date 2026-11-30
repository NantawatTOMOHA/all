-- v0.10.95 (Survivor PDA): a warning signal when the world's danger rises - one per stage, each more frightening
-- (media/sound/PRPGE_Danger_Stage1..5). Every client (and single player) plays it for its own players when the stage
-- goes up (world age or a stage fixed by the admin), with the stage name over the survivor. The stage already
-- reached is remembered on the survivor, so loading a game or reconnecting never replays it; a lower stage
-- (settings changed) is just remembered.
local Danger=require 'PRPGE_DangerForce'
local Audio=require 'RPG_Client_ModAudio'
local A={KEY='PRPGE_DangerAlarmStage',played={},heard={}}
local function text(key,fallback)
 local ok,s=pcall(getText,key);if ok and type(s)=='string' and s~=key then return s end;return fallback
end
function A.MPClient() return isClient~=nil and isClient()==true end
function A.Synced()
 if A.synced then return true end
 local ok,C=pcall(require,'PRPGE_SettingsClient');if ok and type(C)=='table' and C.ready==true then A.synced=true end
 return A.synced==true
end
function A.Sound(stage) return 'PRPGE_Danger_Stage'..math.max(1,math.min(5,stage)) end
function A.Check(p)
 if not p or p:isDead() then return false end
 local ok,enabled=pcall(Danger.enabled);if not ok or not enabled then return false end
 local stage=math.max(1,math.min(5,math.floor(tonumber(Danger.stage()) or 1)))
 -- a multiplayer client reads the stage from the server's settings: nothing before they arrived (the defaults gave
 -- stage 1 for a moment after joining, and the real stage then counted as new - the alarm on every join)
 if A.MPClient() and not A.Synced() then return false end
 local md=p:getModData();local last=tonumber(md[A.KEY])
 -- the highest stage ever announced to this survivor: it never goes down (a lower stage for a moment - settings being
 -- synced, an admin change - can never make the same alarm play again)
 if last==nil or stage>last then md[A.KEY]=stage end
 -- 1.0.10 (player report: the alarm played every 30 s): each stage sounds at most once per survivor in a session, even
 -- if the remembered stage is lost or the stage goes down and up again (a stage not heard yet, e.g. raised by an
 -- admin, still sounds); the PDA setting "Danger alarm" mutes it
 local who=tostring(p.getUsername and p:getUsername() or '')..'#'..tostring(p.getPlayerNum and p:getPlayerNum() or 0)
 local heard=A.heard[who] or {};A.heard[who]=heard
 if last==nil or stage<=last then heard[stage]=true;return false end
 if heard[stage] then return false end
 heard[stage]=true
 local okP,PDA=pcall(require,'PRPGE_PDA')
 local mute=okP and type(PDA)=='table' and PDA.Pref and PDA.Pref('alarm')==0
 if not mute then Audio.play(A.Sound(stage)) end;A.played[#A.played+1]=stage
 if HaloTextHelper and HaloTextHelper.addTextWithArrow and HaloTextHelper.getColorRed then
  pcall(HaloTextHelper.addTextWithArrow,p,text('UI_RPG_WD_Stage'..stage,'STAGE '..stage),true,HaloTextHelper.getColorRed())
 end
 return true
end
function A.Tick()
 local n=getNumActivePlayers and getNumActivePlayers() or 1
 for i=0,math.max(0,n-1) do local p=getSpecificPlayer(i);if p then pcall(A.Check,p) end end
end
if Events then
 if Events.EveryOneMinute then Events.EveryOneMinute.Add(A.Tick) end
 if Events.OnGameStart then Events.OnGameStart.Add(A.Tick) end
end
return A
