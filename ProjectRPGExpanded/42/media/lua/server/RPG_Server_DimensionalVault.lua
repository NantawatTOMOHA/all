-- Per-character virtual vault. No physical anchor, corpse API, or item userdata in save data.
-- Inventory mutations are server-authoritative. Player ModData persists the vault.
local V=require 'RPG_Shared_DimensionalVault'
local Items=require 'RPG_Server_VaultItems'
local State=require 'RPG_Server_State'
local Commands=require 'RPG_Server_Commands'
local S={}
local locks=setmetatable({},{__mode='k'})
local clocks=setmetatable({},{__mode='k'})
local function now()
    if getTimestampMs then return getTimestampMs()/1000 end
    if getTimeInMillis then return getTimeInMillis()/1000 end
    return os.time()
end
local function reply(player,p)
    p.playerNum=player.getPlayerNum and player:getPlayerNum() or 0
    if not V.inMP() then
        if triggerEvent then triggerEvent('OnServerCommand',V.MODULE,'Result',p) end
    elseif sendServerCommand then sendServerCommand(player,V.MODULE,'Result',p) end
end
local function has(container,item)
    local list=container:getItems()
    for i=0,list:size()-1 do if list:get(i)==item then return true end end
    return false
end
local function remove(container,item)
    local ok=pcall(function() container:Remove(item) end)
    return ok and not has(container,item)
end
local function add(container,item)
    local ok=pcall(function() container:AddItem(item) end)
    return ok and has(container,item)
end
local function dirty(container)
    if container.setDirty then container:setDirty(true) end
    if container.setDrawDirty then container:setDrawDirty(true) end
end
local function sync(player,kind,container,item)
    if not V.inMP() then return end
    local method=kind=='add' and 'sendAddItemToContainer' or 'sendRemoveItemFromContainer'
    if player[method] and pcall(function() player[method](player,container,item) end) then return end
    local fn=kind=='add' and sendAddItemToContainer or sendRemoveItemFromContainer
    if fn then pcall(fn,container,item) end
end
local function commit(player,d)
    if player.transmitModData then player:transmitModData() end
    -- Do not send bulky vault contents via the RPG state sync command;
    -- the vault sends a compact snapshot separately.
end
local function ensureVault(player)
    local md=player:getModData()
    if type(md.ProjectRPGDimensionalVault)~='table' or md.ProjectRPGDimensionalVault.format~=2 then
        md.ProjectRPGDimensionalVault={format=2,revision=0,items={},labels={},tabCount=1}
    end
    local m=md.ProjectRPGDimensionalVault
    if type(m.items)~='table' then m.items={} end
    if type(m.labels)~='table' then m.labels={} end
    if type(m.revision)~='number' then m.revision=0 end
    if type(m.tabCount)~='number' then m.tabCount=1 end
    -- Repair the saved zero weight of already-deposited Project RPG items.
    -- A decoded temporary copy is weighed without touching stored contents,
    -- item IDs, and enhancements. Keep old records unchanged on any failure.
    local repaired=false
    for _,record in pairs(m.items) do
        if type(record)=='table' and record.weight==0 and
            type(record.fullType)=='string' and record.fullType:sub(1,13)=='RPGSkillTree.' then
            local ok,rebuilt=pcall(Items.decode,record)
            if ok and rebuilt then
                local okWeight,weight=pcall(V.measureItem,rebuilt)
                if okWeight and V.finite(weight) and weight>0 then
                    record.weight=weight
                    repaired=true
                end
            end
        end
    end
    if repaired then
        m.revision=m.revision+1
        commit(player)
    end
    return m
end
local function findLegacy(player,d)
    local anchor,container
    V.walk(player:getInventory(),function(item,c)
        if V.isAnchor(item) then
            local md=item:getModData().ProjectRPGVault
            if (d.vaultAnchorId and item:getID()==d.vaultAnchorId) or
               (type(md)=='table' and type(d.vaultOwner)=='string' and md.owner==d.vaultOwner) then
               anchor=item;container=c;return false
            end
        end
    end)
    return anchor,container
end
local function migrateLegacy(player,d,m)
    if m.migrationChecked then return nil end
    -- Check at most once per save. On failure keep the old item intact.
    local anchor,container=findLegacy(player,d)
    if not anchor then return nil end
    local ok,oldCodec=pcall(require,'RPG_Server_VaultCodec')
    if not ok or not oldCodec then return 'LegacyBackup' end
    local loaded,body=pcall(function() return oldCodec.read(anchor,d.vaultOwner) end)
    if not loaded or not body then return 'LegacyBackup' end
    local old=oldCodec.metadata(body)
    if not old then return 'LegacyBackup' end
    local staged={}
    local roots=body:getContainer():getItems()
    for i=0,roots:size()-1 do
        local item=roots:get(i)
        local r,err=Items.verify(item)
        if not r then return 'LegacyBackup' end
        local w,c=V.measureItem(item)
        if not w then return 'LegacyBackup' end
        r.weight=w;r.count=c;r.tab=old.tabById[V.idKey(item:getID())] or 1
        staged[V.idKey(item:getID())]=r
    end
    -- Preserve the backup if any key clashes; no item is silently replaced.
    for key in pairs(staged) do if m.items[key] then return 'LegacyBackup' end end
    for key,r in pairs(staged) do m.items[key]=r end
    m.labels=old.labels or {}
    m.tabCount=old.tabCount or 1
    m.revision=m.revision+1
    m.migrationChecked=true
    if not remove(container,anchor) then
        -- Revert staged migration if physical item could not be removed.
        for key in pairs(staged) do m.items[key]=nil end
        m.migrationChecked=nil
        return 'LegacyBackup'
    end
    dirty(container);sync(player,'remove',container,anchor)
    d.vaultAnchorId=nil;d.vaultOwner=nil
    commit(player,d)
    return 'Migrated'
end
-- Compute usage independently for each vault tab. Count distinct root
-- item fullTypes, not the number of physical objects or bag contents.
local function tabUsage(m,tab)
    local weight,items,types=0,0,{}
    for _,r in pairs(m.items) do
        if r.tab==tab then
            if not V.finite(r.weight) or r.weight<0 or type(r.fullType)~='string' then return nil end
            weight=weight+r.weight;items=items+1;types[r.fullType]=true
        end
    end
    local kinds=0
    for _ in pairs(types) do kinds=kinds+1 end
    return {weight=weight,count=kinds,items=items,types=types}
end
local function summary(m,d)
    local limits=V.limits(d.nodes)
    local tabs,rows={},{}
    local totalW,totalItems=0,0
    local visible=math.max(1,limits.tabs,tonumber(m.tabCount) or 1)
    for t=1,V.MAX_TABS do
        local u=tabUsage(m,t)
        if not u then return nil end
        tabs[t]={id=t,name=m.labels[t],weight=u.weight,count=u.count,items=u.items,unlocked=t<=limits.tabs}
        totalW=totalW+u.weight;totalItems=totalItems+u.items
        if u.items>0 then visible=math.max(visible,t) end
    end
    for _,r in pairs(m.items) do
        local t=tonumber(r.tab) or 1
        if t<1 or t>V.MAX_TABS then return nil end
        rows[#rows+1]={id=r.id,tab=t,name=r.name or r.fullType,fullType=r.fullType,
            weight=r.weight,count=r.count,condition=r.condition,conditionMax=r.conditionMax}
    end
    table.sort(rows,function(a,b)
        if a.name==b.name then return a.id<b.id end
        return a.name<b.name
    end)
    local nextNodes={}
    for kind,ids in pairs(V.upgrades) do
        for _,id in ipairs(ids) do if not d.nodes[id] then nextNodes[kind]=id;break end end
    end
    return {revision=m.revision,rows=rows,tabs=tabs,visibleTabs=math.min(V.MAX_TABS,visible),
        weight=totalW,count=totalItems,limits=limits,nextNodes=nextNodes,
        canUnlockRoot=not d.nodes[V.NODE] and d.nodes[V.PARENT]==true,
        sp=math.max(0,(d.skillPoints or 0)-(d.spentPoints or 0)-(d.geneSpentPoints or 0))}
end
-- Client only supplies a representative ID and a quantity. The server
-- resolves the actual matching owned items; IDs are never blindly trusted.
local function quantity(args)
    local q=tonumber(args.quantity or 1)
    if not V.finite(q) or q~=math.floor(q) or q<1 or q>500 then return nil end
    return q
end
local function depositBatch(player,item,q)
    local matches={}
    V.walk(player:getInventory(),function(other,c)
        if other and other.getFullType and other:getFullType()==item:getFullType() then
            local w=V.measureItem(other,player)
            if w then matches[#matches+1]={item=other,container=c} end
        end
    end)
    table.sort(matches,function(a,b) return a.item:getID()<b.item:getID() end)
    -- Prefer the clicked physical item as the first member.
    for i,entry in ipairs(matches) do
        if entry.item==item then table.remove(matches,i);table.insert(matches,1,entry);break end
    end
    if #matches<q then return nil end
    local result,chosen={},{}
    for i=1,q do
        result[i]=matches[i]
        chosen[result[i].item]=true
    end
    -- A nested container and its contents must never be transferred in the
    -- same batch: the parent snapshot already includes each child. That
    -- could otherwise duplicate or delete real items on withdrawal.
    for _,entry in ipairs(result) do
        local child=entry.item.getItemContainer and entry.item:getItemContainer()
        if child then
            local overlaps=false
            V.walk(child,function(nested)
                if chosen[nested] then overlaps=true;return false end
            end)
            if overlaps then return nil end
        end
    end
    return result
end
local function storedBatch(m,r,q)
    local matches={}
    for key,entry in pairs(m.items) do
        if entry.tab==r.tab and entry.fullType==r.fullType then
            matches[#matches+1]={key=key,record=entry}
        end
    end
    table.sort(matches,function(a,b) return a.record.id<b.record.id end)
    for i,entry in ipairs(matches) do
        if entry.record==r then table.remove(matches,i);table.insert(matches,1,entry);break end
    end
    if #matches<q then return nil end
    local selected={}
    for i=1,q do selected[i]=matches[i] end
    return selected
end
local function rollbackRemoved(entries)
    local good=true
    for i=#entries,1,-1 do
        local e=entries[i]
        if not add(e.container,e.item) then good=false end
    end
    return good
end
local function packet(m,d,ok,code,requestId)
    return {ok=ok,code=code,requestId=requestId,snapshot=summary(m,d)}
end
local function handle(player,action,args)
    local d=State.Ensure(player)
    if not d then return {ok=false,code='NotReady',requestId=args.requestId} end
    local m=ensureVault(player)
    local limits=V.limits(d.nodes)
    local message
    if action=='Open' then message=migrateLegacy(player,d,m) end
    if action=='Open' or action=='Refresh' then
        return packet(m,d,true,message,args.requestId)
    end
    if not V.finite(args.revision) or args.revision~=m.revision then
        return packet(m,d,false,'Stale',args.requestId)
    end
    if action=='Upgrade' then
        local id=args.nodeId
        if type(id)~='string' or not V.prerequisites[id] or d.nodes[id]
           or (id~=V.NODE and not limits.active) or not V.canToggle(d.nodes,id) then
            return packet(m,d,false,'SkillRequired',args.requestId)
        end
        if (d.skillPoints or 0)-(d.spentPoints or 0)-(d.geneSpentPoints or 0)<1 then
            return packet(m,d,false,'NoSP',args.requestId)
        end
        Commands.ToggleNode(player,{nodeId=id})
        return packet(m,d,d.nodes[id]==true,d.nodes[id] and 'Upgraded' or 'SkillRequired',args.requestId)
    end
    local tab=tonumber(args.tab)
    if action~='Withdraw' and (not limits.active or not V.finite(tab) or tab~=math.floor(tab)
        or tab<1 or tab>limits.tabs) then
        return packet(m,d,false,'LockedTab',args.requestId)
    end
    local item,container,r
    if action=='Deposit' then
        local q=quantity(args)
        if not q or not V.validId(args.itemId) then return packet(m,d,false,'InvalidQuantity',args.requestId) end
        item,container=V.findOwned(player,args.itemId)
        if not item then return packet(m,d,false,'MissingItem',args.requestId) end
        local batch=depositBatch(player,item,q)
        if not batch then return packet(m,d,false,'InvalidQuantity',args.requestId) end
        local usage=tabUsage(m,tab)
        if not usage then return packet(m,d,false,'LoadFailed',args.requestId) end
        local staged,totalW={},0
        for _,entry in ipairs(batch) do
            local source,origin=entry.item,entry.container
            local w,c,reason=V.measureItem(source,player)
            if not w then return packet(m,d,false,reason,args.requestId) end
            local key=V.idKey(source:getID())
            if m.items[key] then return packet(m,d,false,'DuplicateId',args.requestId) end
            local record,err=Items.verify(source)
            if not record then return packet(m,d,false,err,args.requestId) end
            record.id=source:getID();record.weight=w;record.count=c;record.tab=tab
            record.name=source:getDisplayName()
            record.condition=source.getCondition and source:getCondition() or nil
            record.conditionMax=source.getConditionMax and source:getConditionMax() or nil
            staged[#staged+1]={key=key,record=record,item=source,container=origin}
            totalW=totalW+w
        end
        if usage.weight+totalW>limits.weight+0.0001 then return packet(m,d,false,'WeightLimit',args.requestId) end
        if not usage.types[item:getFullType()] and usage.count+1>limits.count then
            return packet(m,d,false,'CountLimit',args.requestId)
        end
        local removed={}
        for _,entry in ipairs(staged) do
            if not remove(entry.container,entry.item) then
                rollbackRemoved(removed)
                return packet(m,d,false,'MoveFailed',args.requestId)
            end
            removed[#removed+1]=entry
        end
        for _,entry in ipairs(staged) do
            m.items[entry.key]=entry.record
            dirty(entry.container);sync(player,'remove',entry.container,entry.item)
        end
    elseif action=='Withdraw' then
        local q=quantity(args)
        if not q or not V.validId(args.itemId) then return packet(m,d,false,'InvalidQuantity',args.requestId) end
        r=m.items[V.idKey(args.itemId)]
        if not r then return packet(m,d,false,'MissingItem',args.requestId) end
        local batch=storedBatch(m,r,q)
        if not batch then return packet(m,d,false,'InvalidQuantity',args.requestId) end
        local inv=player:getInventory()
        local staged={}
        for _,entry in ipairs(batch) do
            local rebuilt,reason=Items.decode(entry.record)
            if not rebuilt then return packet(m,d,false,reason,args.requestId) end
            if inv.hasRoomFor then
                local ok,room=pcall(function() return inv:hasRoomFor(player,rebuilt) end)
                if not ok or not room then return packet(m,d,false,'InventoryFull',args.requestId) end
            end
            staged[#staged+1]={key=entry.key,item=rebuilt}
        end
        local added={}
        for _,entry in ipairs(staged) do
            if not add(inv,entry.item) then
                for _,prev in ipairs(added) do remove(inv,prev.item) end
                return packet(m,d,false,'MoveFailed',args.requestId)
            end
            added[#added+1]=entry
        end
        for _,entry in ipairs(staged) do
            m.items[entry.key]=nil
            sync(player,'add',inv,entry.item)
        end
        dirty(inv)
    elseif action=='Move' then
        if not V.validId(args.itemId) then return packet(m,d,false,'InvalidItem',args.requestId) end
        r=m.items[V.idKey(args.itemId)]
        if not r then return packet(m,d,false,'MissingItem',args.requestId) end
        local q=quantity(args)
        if not q then return packet(m,d,false,'InvalidQuantity',args.requestId) end
        local batch=storedBatch(m,r,q)
        if not batch then return packet(m,d,false,'InvalidQuantity',args.requestId) end
        if tab~=r.tab then
            local u=tabUsage(m,tab)
            if not u then return packet(m,d,false,'LoadFailed',args.requestId) end
            local transferW=0
            for _,entry in ipairs(batch) do transferW=transferW+entry.record.weight end
            if u.weight+transferW>limits.weight+0.0001 then
                return packet(m,d,false,'WeightLimit',args.requestId)
            end
            if not u.types[r.fullType] and u.count+1>limits.count then
                return packet(m,d,false,'CountLimit',args.requestId)
            end
            for _,entry in ipairs(batch) do entry.record.tab=tab end
        end
    elseif action=='RenameTab' then
        if type(args.name)~='string' then return packet(m,d,false,'InvalidName',args.requestId) end
        local name=args.name:gsub('[%c]',''):match('^%s*(.-)%s*$')
        if #name>48 then return packet(m,d,false,'InvalidName',args.requestId) end
        m.labels[tab]=name~='' and name or nil
    else
        return packet(m,d,false,'InvalidAction',args.requestId)
    end
    m.tabCount=math.max(tonumber(m.tabCount) or 1,limits.tabs)
    m.revision=m.revision+1
    commit(player,d)
    return packet(m,d,true,action=='Deposit' and 'Deposited' or action=='Withdraw' and 'Withdrawn' or 'Saved',args.requestId)
end
function S.dispatch(player,action,args)
    if isClient and isClient() and not (isServer and isServer()) then return false end
    if not player or type(args)~='table' or type(action)~='string' then return false end
    if type(args.requestId)~='string' or #args.requestId<1 or #args.requestId>80 then return false end
    if player.isDead and player:isDead() then reply(player,{ok=false,code='Dead',requestId=args.requestId});return false end
    if locks[player] then reply(player,{ok=false,code='Busy',requestId=args.requestId});return false end
    local time=now()
    local rate=clocks[player] or {time=time,tokens=8}
    rate.tokens=math.min(8,rate.tokens+math.max(0,time-rate.time)*4);rate.time=time;clocks[player]=rate
    if rate.tokens<1 then reply(player,{ok=false,code='Busy',requestId=args.requestId});return false end
    rate.tokens=rate.tokens-1
    locks[player]=true
    local ok,result=pcall(handle,player,action,args)
    locks[player]=nil
    if not ok then
        print('[Project RPG][Vault] '..tostring(result))
        reply(player,{ok=false,code='SaveFailed',requestId=args.requestId});return false
    end
    reply(player,result)
    return result.ok==true
end
Events.OnClientCommand.Add(function(module,command,player,args)
    if module==V.MODULE then S.dispatch(player,command,args) end
end)
RPG_SP_VaultCommand=function(player,command,args)
    if V.inMP() then return false end
    S.dispatch(player,command,args);return true
end
return S
