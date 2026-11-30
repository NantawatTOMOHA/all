-- Client transport and inventory views; all moves are server-authorized.
local V=require 'RPG_Shared_DimensionalVault'
local C={snapshots={},pending={}}
local sequence=0
local function now()
    if getTimestampMs then return getTimestampMs()/1000 end
    if getTimeInMillis then return getTimeInMillis()/1000 end
    return 0
end
local function index(player) return player:getPlayerNum() end
function C.busy(player) return C.pending[index(player)]~=nil end
function C.request(player,command,args)
    if not player or (player.isDead and player:isDead()) or C.busy(player) then return false end
    local pn=index(player)
    local snapshot=C.snapshots[pn]
    if command~='Open' and command~='Refresh' and not snapshot then return false end
    sequence=sequence+1
    args=args or {}
    args.requestId=string.format('%.0f-%d-%d',now()*1000,pn,sequence)
    if snapshot then args.revision=snapshot.revision end
    C.pending[pn]={id=args.requestId,deadline=now()+10,command=command}
    if not V.inMP() then
        if not RPG_SP_VaultCommand then pcall(require,'RPG_Server_DimensionalVault') end
        if RPG_SP_VaultCommand and RPG_SP_VaultCommand(player,command,args) then return true end
    elseif sendClientCommand then
        sendClientCommand(player,V.MODULE,command,args);return true
    end
    C.pending[pn]=nil
    if C.onResult then C.onResult(player,{ok=false,code='NotReady'}) end
    return false
end
function C.poll(player)
    local pn=index(player)
    local p=C.pending[pn]
    if p and now()>p.deadline then
        C.pending[pn]=nil
        if C.onResult then C.onResult(player,{ok=false,code='Timeout'}) end
        -- Refresh may discover that the move completed. Never automatically
        -- resend a deposit/withdrawal after a lost response.
        C.request(player,'Refresh',{})
    end
end
function C.receive(module,command,args)
    if module~=V.MODULE or command~='Result' or type(args)~='table' then return false end
    local pn=args.playerNum
    local p=C.pending[pn]
    if not p or p.id~=args.requestId then return false end
    local player=getSpecificPlayer and getSpecificPlayer(pn)
    if not player then return false end
    C.pending[pn]=nil
    if type(args.snapshot)=='table' then C.snapshots[pn]=args.snapshot end
    if C.onResult then C.onResult(player,args) end
    return true
end
-- Stored records carry a server-side name from the time of deposit. Display
-- the current client's localized item name instead, leaving save records and
-- multiplayer payloads intact.
local function validDisplay(name,fullType)
    return type(name)=='string' and name~='' and name~=fullType
        and name~=(fullType:match('%.(.+)$') or fullType)
        and not name:match('^ItemName_')
        and not name:match('^RPGSkillTree[%.:]')
end
function C.storedName(fullType,savedName)
    if type(fullType)~='string' or fullType=='' then return savedName or '?' end
    if getItemNameFromFullType then
        local ok,name=pcall(getItemNameFromFullType,fullType)
        if ok and validDisplay(name,fullType) then return name end
    end
    if getText then
        for _,key in ipairs({'ItemName_'..fullType,'ItemName_'..fullType:gsub('%.','_')}) do
            local ok,name=pcall(getText,key)
            if ok and name~=key and validDisplay(name,fullType) then return name end
        end
    end
    if getScriptManager then
        local ok,item=pcall(function()
            local manager=getScriptManager()
            return (manager.getItem and manager:getItem(fullType))
                or (manager.FindItem and manager:FindItem(fullType))
        end)
        if ok and item and item.getDisplayName then
            local named,display=pcall(function() return item:getDisplayName() end)
            if named and validDisplay(display,fullType) then return display end
        end
    end
    if validDisplay(savedName,fullType) then return savedName end
    return fullType:match('%.(.+)$') or fullType
end

-- Use the EXISTING game item textures, never generate or add an icon.
-- Do not cache a missing texture, since B42 can load textures after this UI.
local storedIconCache={}
function C.storedIcon(fullType)
    if type(fullType)~='string' or fullType=='' then return nil end
    local cached=storedIconCache[fullType]
    if cached then return cached end
    if not getTexture then return nil end
    local function texture(name)
        if not name or name=='' then return nil end
        local ok,tex=pcall(getTexture,name)
        return ok and tex or nil
    end
    local tex=nil
    -- The original mythic elixir PNG already ships in media/textures.
    if fullType=='RPGSkillTree.MythicElixir' then
        tex=texture('Item_RPGMythicElixir')
            or texture('media/textures/Item_RPGMythicElixir.png')
    end
    if not tex and getScriptManager then
        local ok,item=pcall(function()
            local manager=getScriptManager()
            return (manager.getItem and manager:getItem(fullType))
                or (manager.FindItem and manager:FindItem(fullType))
        end)
        if ok and item then
            if item.getNormalTexture then
                local good,result=pcall(function() return item:getNormalTexture() end)
                if good and result then tex=result end
            end
            if not tex and item.getIcon then
                local good,icon=pcall(function() return item:getIcon() end)
                if good and type(icon)=='string' and icon~='' then
                    tex=texture(icon:sub(1,5)=='Item_' and icon or 'Item_'..icon)
                        or texture(icon)
                        or texture('media/textures/Item_'..icon..'.png')
                end
            end
        end
    end
    if tex then storedIconCache[fullType]=tex end
    return tex
end
function C.inventoryRows(player)
    local rows={}
    V.walk(player:getInventory(),function(item,container,depth)
        if not V.isAnchor(item) then
            local w,count,err=V.measureItem(item,player)
            if err then w,count=V.measureItem(item) end
            rows[#rows+1]={id=item:getID(),name=item:getDisplayName(),fullType=item:getFullType(),
                weight=w or 0,count=count or 1,error=err,depth=depth,item=item,
                icon=item.getTex and item:getTex() or nil}
        end
    end)
    table.sort(rows,function(a,b) if a.name==b.name then return a.id<b.id end;return a.name<b.name end)
    return V.groupRows(rows)
end
Events.OnServerCommand.Add(C.receive)
Events.OnCreatePlayer.Add(function(pn)
    C.snapshots[pn]=nil;C.pending[pn]=nil
    if C.onNewPlayer then C.onNewPlayer(pn) end
end)
-- Vault access is exclusively through the learned Skill Tree node.
return C
