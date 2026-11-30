-- v0.10.53 gave every survivor a Survivor PDA item from the server.
-- v0.10.55: nothing creates PDAs any more. Permanent mode has no PDA item (the PDA
-- works without one); immersive mode needs one, and it is only crafted
-- (PRPGE_MakeSurvivorPDA). Old clients asking for one get nothing.
local S={MODULE='PRPGEPDAItem',TYPE='Base.PRPGE_SurvivorPDA'}
function S.Has(player)
 local inv=player and player.getInventory and player:getInventory();if not inv then return false end
 local ok,item=pcall(function() return inv:getFirstTypeRecurse(S.TYPE) end)
 return ok and item~=nil
end
function S.Grant() return false end
PRPGE_SP_GrantPDA=function() return false end
-- v0.10.56: immersive mode with "start with a PDA": a new character gets one PDA
-- (its battery full), once per character (marked on the survivor).
-- Survivor PDA 1.0.5: also a survivor who meets the mod mid-game (the mod added to a running world) or is still at
-- level 1 with no node bought: without a PDA they could not open it (nor spend their points). Once (prpgeStarterPDA105).
function S.Fresh(player)
 local md=player.getModData and player:getModData();local d=md and md.RPGSkillTree
 if type(d)~='table' then return true end
 if (tonumber(d.level) or 1)>1 then return false end
 for _ in pairs(type(d.nodes)=='table' and d.nodes or {}) do return false end
 return true
end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
S.NEW_HOURS=1
function S.Starter(player)
 local okM,Mode=pcall(require,'PRPGE_PDAMode');if not okM or type(Mode)~='table' then return false end
 if not player or not Mode.Immersive() or not Mode.StartWithPDA() then return false end
 if player.isDead and player:isDead() then return false end
 local md=player.getModData and player:getModData();if not md or md.prpgeStarterPDA105 then return false end
 local okH,h=pcall(function() return player:getHoursSurvived() end)
 local new=not md.prpgeStarterPDA and not (okH and tonumber(h) and tonumber(h)>S.NEW_HOURS)
 if not new and not S.Fresh(player) then md.prpgeStarterPDA=true;md.prpgeStarterPDA105=true;return false end   -- 1.0.5
 md.prpgeStarterPDA=true;md.prpgeStarterPDA105=true
 if S.Has(player) then return false end
 local inv=player:getInventory()
 local ok,item=pcall(function() return inv:AddItem(S.TYPE) end)
 if not ok or not item then return false end
 if sendAddItemToContainer then pcall(sendAddItemToContainer,inv,item) end
 return true
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,player) if module==S.MODULE and command=='Starter' then S.Starter(player) end end)
end
PRPGE_SP_StarterPDA=function(player) if not single() then return false end;return S.Starter(player) end
return S
