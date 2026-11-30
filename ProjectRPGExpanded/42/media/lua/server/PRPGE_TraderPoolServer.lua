-- v0.10.72: trader stock editor, server side (the only authority). Admins (single player:
-- the player) read and change what each trader sells and wants; the lists live in the
-- world ModData PRPGE_TraderPools and every client command is checked here.
local P=require 'PRPGE_TraderPool'
local T=require 'PRPGE_TradersData'
local S={MODULE='PRPGETraderPool',STORE='PRPGE_TraderPools'}
local function authority() return not (isClient and isClient()) end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
function S.CanEdit(p)
 if not authority() or not p then return false end
 local ok,SS=pcall(require,'PRPGE_SettingsServer')
 if ok and type(SS)=='table' and SS.CanEdit then local ok2,v=pcall(SS.CanEdit,p);return ok2 and v==true end
 return single()
end
function S.Data()
 local d=ModData and ModData.getOrCreate and ModData.getOrCreate(S.STORE) or S._mem
 if not d then S._mem={};d=S._mem end
 d.pools=type(d.pools)=='table' and d.pools or {};d.rev=type(d.rev)=='table' and d.rev or {}
 return d
end
function S.Load() if authority() then P.Apply(S.Data()) end end
function S.Reply(p,command,args)
 if single() then if triggerEvent then triggerEvent('OnServerCommand',S.MODULE,command,args) end
 elseif p and sendServerCommand then sendServerCommand(p,S.MODULE,command,args) end
end
-- An item the game knows (any loaded mod).
function S.Known(item)
 if not getScriptManager then return true end
 local ok,it=pcall(function() return getScriptManager():FindItem(item) end)
 return ok and it~=nil
end
local function clean(list,kind)
 local out={}
 if type(list)~='table' then return out end
 for i=1,math.min(#list,P.MAX+1) do
  local e=list[i]
  if type(e)=='table' then
   local q=kind=='sells' and e.stock or e.want;q=type(q)=='table' and q or {}
   local c={item=tostring(e.item or ''),price=tonumber(e.price)}
   if kind=='sells' then c.stock={tonumber(q[1]),tonumber(q[2])};c.tier=tonumber(e.tier) else c.want={tonumber(q[1]),tonumber(q[2])} end
   out[#out+1]=c
  end
 end
 return out
end
-- nil = saved, else an error code (UI_PRPGE_TrPool<code>) and the row.
function S.Save(p,a)
 local id=tostring(a.tr or '');local t=T.Get(id)
 if not t or not t.active then return 'BadTrader' end
 local d=S.Data()
 if tonumber(a.rev)~=P.Rev(id) then return 'Changed' end
 local sells,buys=clean(a.sells,'sells'),clean(a.buys,'buys')
 local why,row=P.CheckList(sells,'sells');if why then return why,row,'sells' end
 why,row=P.CheckList(buys,'buys');if why then return why,row,'buys' end
 for i,e in ipairs(sells) do if not S.Known(e.item) then return 'Unknown',i,'sells' end end
 for i,e in ipairs(buys) do if not S.Known(e.item) then return 'Unknown',i,'buys' end end
 d.pools[id]={sells=sells,buys=buys};d.rev[id]=P.Rev(id)+1
 P.Apply(d);return nil
end
function S.Reset(p,a)
 local id=tostring(a.tr or '');if not T.Get(id) then return 'BadTrader' end
 local d=S.Data();d.pools[id]=nil;d.rev[id]=P.Rev(id)+1;P.Apply(d);return nil
end
function S.Handle(p,command,args)
 if not authority() or not p then return false end
 args=type(args)=='table' and args or {}
 if not S.CanEdit(p) then S.Reply(p,'Result',{ok=false,code='Denied'});return false end
 if command=='Get' then local snap=P.Snapshot();snap.admin=true;S.Reply(p,'Pools',snap);return true end
 local fn=command=='Save' and S.Save or command=='Reset' and S.Reset or nil
 if not fn then return false end
 local ok,err,row,list=pcall(fn,p,args)
 if not ok then print('[PRPGE TraderPool] '..tostring(err));err='Failed' end
 S.Reply(p,'Result',{ok=err==nil,code=err or (command=='Reset' and 'ResetDone' or 'Saved'),row=row,list=list,tr=args.tr})
 if err==nil then local snap=P.Snapshot();snap.admin=true;S.Reply(p,'Pools',snap) end
 return err==nil
end
if Events then
 if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(S.Load) end
 if Events.OnGameStart then Events.OnGameStart.Add(S.Load) end
 if Events.OnServerStarted then Events.OnServerStarted.Add(S.Load) end
 if Events.OnClientCommand then Events.OnClientCommand.Add(function(module,command,p,args) if module==S.MODULE then S.Handle(p,command,args) end end) end
end
PRPGE_SP_TraderPool=function(p,command,args) if not single() then return false end;S.Load();return S.Handle(p,command,args) end
PRPGE_TraderPoolServer=S
return S
