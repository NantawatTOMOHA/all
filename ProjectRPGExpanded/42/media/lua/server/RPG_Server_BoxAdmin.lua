-- Project RPG admin-only random box editor (server is the ONLY authority).
local Catalog=require('RPG_Shared_BoxCatalog')
local MODULE='RPGSkillTree'
local function isAdmin(player)
    -- Never mistake a dedicated server for single player, even if a game
    -- helper returns an unexpected value during initialization.
    local server = type(isServer)=='function' and isServer()
    local client = type(isClient)=='function' and isClient()
    if not server and not client and type(isMultiplayer)=='function' and not isMultiplayer() then return true end
    if not player then return false end
    -- Survivor PDA 1.0.12: like the game's own admin screens (a renamed admin role counts too)
    local okR,R=pcall(require,'PRPGE_AdminRole');if okR and type(R)=='table' and R.IsAdmin and R.IsAdmin(player) then return true end
    if not player.getAccessLevel then return false end
    local access=tostring(player:getAccessLevel() or ''):lower()
    if access=='admin' then return true end
    -- Survivor PDA 1.0.8: B42 roles - a role with the game's admin power (renamed or custom) is an admin too
    local p=player
    local ok,r=pcall(function() local role=p:getRole();return role~=nil and role:hasAdminPower()==true end)
    return ok and r==true
end
local function respond(player,cmd,args)
    if type(isMultiplayer)=='function' and not isMultiplayer() then
        if triggerEvent then triggerEvent('OnServerCommand',MODULE,cmd,args) end
    elseif player and sendServerCommand then
        sendServerCommand(player,MODULE,cmd,args)
    end
end
local function snapshot(player)
    respond(player,'BoxAdminData',{boxes=Catalog.list(),revision=Catalog.revision(),admin=isAdmin(player)})
end
local function warn(player,message)
    respond(player,'BoxAdminError',{message=tostring(message)})
end
local function syncClients(requestingPlayer)
    -- Always deliver the authoritative snapshot directly to the editor first.
    -- Some dedicated server builds omit/getOnlinePlayers late: broadcasting
    -- alone can leave the deleting admin with a stale list until reconnect.
    if requestingPlayer then snapshot(requestingPlayer) end
    local players=getOnlinePlayers and getOnlinePlayers()
    if not players then return end
    for i=0,players:size()-1 do
        local player=players:get(i)
        if player and player~=requestingPlayer then snapshot(player) end
    end
end
local function grant(player,id,count)
    local box=Catalog.get(id)
    if not box then return false,'Unknown box' end
    local inv=player:getInventory()
    if not inv then return false,'No inventory' end
    count=Catalog.finite(count)
    if not count or count<1 or count>20 or count~=math.floor(count) then
        return false,'Quantity must be 1-20'
    end
    for _=1,count do
        local item=inv:AddItem(Catalog.PHYSICAL)
        if not item then return false,'Could not add item' end
        Catalog.markItem(item,id)
        if player.sendAddItemToContainer then player:sendAddItemToContainer(inv,item)
        elseif sendAddItemToContainer then sendAddItemToContainer(inv,item) end
    end
    return true
end
local function handle(player,cmd,args)
    if not player then return end
    -- Lightweight, server-authoritative recheck when the skill tree opens.
    -- The client cannot grant access by changing its own local player flags.
    if cmd=='BoxAdminPermission' then
        local requestId=type(args)=='table' and tonumber(args.requestId) or nil
        respond(player,'BoxAdminPermissionData',{admin=isAdmin(player),requestId=requestId})
        return
    end
    if cmd=='BoxAdminList' then snapshot(player);return end
    if cmd~='BoxAdminSave' and cmd~='BoxAdminDelete' and cmd~='BoxAdminGrant' then return end
    if not isAdmin(player) then
        print('[ProjectRPG][BoxAdmin] unauthorized '..tostring(cmd)..' from '..tostring(player.getUsername and player:getUsername()))
        warn(player,'Admin permission required')
        return
    end
    args=type(args)=='table' and args or {}
    local ok,err
    if cmd=='BoxAdminSave' then
        ok,err=Catalog.save(args.box,args.revision)
    elseif cmd=='BoxAdminDelete' then
        ok,err=Catalog.delete(args.id,args.revision)
    elseif cmd=='BoxAdminGrant' then
        ok,err=grant(player,args.id,args.count)
    end
    if not ok then warn(player,err or 'Failed');return end
    if cmd=='BoxAdminGrant' then
        respond(player,'BoxAdminSaved',{message='Box granted',action=cmd})
    else
        -- Put the fresh post-mutation catalog in the success packet. This is
        -- an acknowledgement of a successful save/delete, not a client-side
        -- optimistic guess; a separate full snapshot is sent as well.
        respond(player,'BoxAdminSaved',{
            message=cmd=='BoxAdminDelete' and 'Box deleted' or 'Changes saved',
            action=cmd,id=cmd=='BoxAdminDelete' and args.id or (args.box and args.box.id),
            boxes=Catalog.list(),revision=Catalog.revision()
        })
        if type(isMultiplayer)=='function' and not isMultiplayer() then snapshot(player)
        else syncClients(player) end
    end
end
Events.OnClientCommand.Add(function(module,command,player,args)
    if module~=MODULE then return end
    handle(player,command,args)
end)
-- SP client/server Lua is in the same VM, as with RPG_SP_OpenRandombox.
RPG_SP_BoxAdminRequest=function(player,command,args)
    if (type(isServer)=='function' and isServer()) or
       (type(isClient)=='function' and isClient()) or
       (type(isMultiplayer)=='function' and isMultiplayer()) then return false end
    handle(player,command,args)
    return true
end
print('[ProjectRPG][BoxAdmin] admin catalog handler loaded')
