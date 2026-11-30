-- Project RPG 1.10.00: personal vault, per-tab weight and distinct-type limits.
local V={MODULE='ProjectRPGVault',NODE='DimensionalVault',PARENT='GravityAdaptation',
    ANCHOR='RPGSkillTree.VaultAnchor',FORMAT=1,MAX_TABS=3}
V.prerequisites={
    DimensionalVault='GravityAdaptation',
    VaultWeight1='DimensionalVault',VaultWeight2='VaultWeight1',
    VaultCount1='DimensionalVault',VaultCount2='VaultCount1',
    VaultTabs1='DimensionalVault',VaultTabs2='VaultTabs1',
}
V.upgrades={weight={'VaultWeight1','VaultWeight2'},
    count={'VaultCount1','VaultCount2'},tabs={'VaultTabs1','VaultTabs2'}}
function V.finite(n)
    return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge
end
function V.validId(n)
    return V.finite(n) and n==math.floor(n) and n>=-2147483648 and n<=2147483647
end
function V.idKey(n) return string.format('%.0f',n) end
function V.inMP()
    return (isClient and isClient()) or (isServer and isServer())
        or (isMultiplayer and isMultiplayer()) or false
end
function V.text(key,fallback)
    local k='UI_RPG_Vault_'..key
    local t=getText and getText(k)
    return t and t~=k and t or fallback or key
end
function V.limits(nodes)
    nodes=nodes or {}
    local active=nodes[V.NODE]==true and nodes[V.PARENT]==true
    local w,c,t=0,0,0
    if active then
        for _,id in ipairs(V.upgrades.weight) do if not nodes[id] then break end;w=w+1 end
        for _,id in ipairs(V.upgrades.count) do if not nodes[id] then break end;c=c+1 end
        for _,id in ipairs(V.upgrades.tabs) do if not nodes[id] then break end;t=t+1 end
    end
    return {active=active,weight=active and 20+15*w or 0,
        count=active and 5+5*c or 0,tabs=active and 1+t or 0,
        weightRank=w,countRank=c,tabsRank=t}
end
-- Group only the UI representation. Physical items stay separate to preserve
-- condition, enhancements, ammunition, mod data and unique IDs.
function V.groupRows(rows)
    local grouped,index={},{}
    for _,r in ipairs(rows or {}) do
        local key=(r.fullType or '')..'\0'..(r.error or '')
        local g=index[key]
        if not g then
            g={}
            for k,v in pairs(r) do g[k]=v end
            g.quantity=0;g.weight=0;g.included=0
            index[key]=g;grouped[#grouped+1]=g
        end
        g.quantity=g.quantity+1
        g.weight=g.weight+(r.weight or 0)
        g.included=g.included+(r.count or 1)
    end
    for _,g in ipairs(grouped) do
        g.name=(g.name or g.fullType or '?')..'  x'..tostring(g.quantity)
        g.count=g.quantity
        g.condition=nil;g.conditionMax=nil
    end
    return grouped
end
-- Apply these additional prerequisite checks only to this new branch.
function V.canToggle(nodes,id)
    nodes=nodes or {}
    local parent=V.prerequisites[id]
    if parent and not nodes[id] and not nodes[parent] then return false end
    if nodes[id] then
        for child,p in pairs(V.prerequisites) do
            if p==id and nodes[child] then return false end
        end
    end
    return true
end
function V.isAnchor(item)
    return item and item.getFullType and item:getFullType()==V.ANCHOR or false
end
-- Visitors never reach ground containers or somebody else's inventory.
function V.walk(container,visitor,depth,visited)
    depth=depth or 0;visited=visited or {}
    if not container or not container.getItems or visited[container] or depth>16 then return false end
    visited[container]=true
    local items=container:getItems()
    for i=0,items:size()-1 do
        local item=items:get(i)
        if item and visitor(item,container,depth)==false then return false end
        if item and item.getItemContainer then
            local child=item:getItemContainer()
            if child and not V.walk(child,visitor,depth+1,visited) then return false end
        end
    end
    return true
end
function V.findOwned(player,id)
    if not player or not V.validId(id) or not player.getInventory then return nil end
    local found,owner
    V.walk(player:getInventory(),function(item,container)
        if item.getID and item:getID()==id then found,owner=item,container;return false end
    end)
    return found,owner
end
function V.hasAnchor(player)
    if not player or not player.getInventory then return false end
    local found=false
    V.walk(player:getInventory(),function(item)
        if V.isAnchor(item) then found=true;return false end
    end)
    return found
end
-- Recovery access remains inside the skill tree after a skill reset.
function V.hasSavedItems(player)
    if not player or not player.getModData then return false end
    local md=player:getModData()
    local m=md and md.ProjectRPGDimensionalVault
    if type(m)~='table' or type(m.items)~='table' then return false end
    for _ in pairs(m.items) do return true end
    return false
end
function V.hasOwnAnchor(player,state)
    if not player or not player.getInventory then return false end
    state=state or (player.getModData and player:getModData().RPGSkillTree)
    local owner=state and state.vaultOwner
    if type(owner)~='string' then return false end
    local found=false
    V.walk(player:getInventory(),function(item)
        local a=V.isAnchor(item) and item:getModData().ProjectRPGVault
        if a and a.owner==owner then found=true;return false end
    end)
    return found
end
function V.equipped(player,item)
    if item.isEquipped and item:isEquipped() then return true end
    if player.isEquipped and player:isEquipped(item) then return true end
    if player.isAttachedItem and player:isAttachedItem(item) then return true end
    if player.getPrimaryHandItem and player:getPrimaryHandItem()==item then return true end
    if player.getSecondaryHandItem and player:getSecondaryHandItem()==item then return true end
    return item.getAttachedSlot and item:getAttachedSlot()>=0 or false
end
-- Count every actual item, including bags and their contents. Bag reduction
-- does not reduce vault usage, so nesting bags cannot evade either limit.
function V.measureItem(item,player,seen,depth)
    seen=seen or {};depth=depth or 0
    if not item or seen[item] or depth>16 or V.isAnchor(item) then return nil,nil,'InvalidItem' end
    seen[item]=true
    if player and V.equipped(player,item) then return nil,nil,'Equipped' end
    if player and item.getWorldItem and item:getWorldItem() then return nil,nil,'InvalidItem' end
    if player and item.getJobDelta and item:getJobDelta()>0 then return nil,nil,'BusyItem' end
    local id=item.getID and item:getID()
    if not V.validId(id) then return nil,nil,'InvalidItem' end
    -- On a multiplayer server some Project RPG inventory instances may expose
    -- getActualWeight() as 0 even though the item definition has Weight > 0.
    -- Never change weight of vanilla/third-party items or positive live weights.
    local w=item.getActualWeight and item:getActualWeight() or item:getWeight()
    if (not V.finite(w) or w<=0) and item.getFullType then
        local fullType=item:getFullType()
        if type(fullType)=='string' and fullType:sub(1,13)=='RPGSkillTree.' then
            local function positiveWeight(obj,method)
                if not obj or not obj[method] then return nil end
                local ok,value=pcall(function() return obj[method](obj) end)
                if ok and V.finite(value) and value>0 then return value end
                return nil
            end
            -- Use the native item weight first; only then consult the script.
            local fallback=positiveWeight(item,'getWeight') or positiveWeight(item,'getUnequippedWeight')
            if not fallback then
                local definition
                if item.getScriptItem then
                    local ok,script=pcall(function() return item:getScriptItem() end)
                    if ok then definition=script end
                end
                if not definition and getScriptManager then
                    local ok,script=pcall(function()
                        local manager=getScriptManager()
                        if not manager then return nil end
                        local script
                        if manager.getItem then script=manager:getItem(fullType) end
                        if not script and manager.FindItem then script=manager:FindItem(fullType) end
                        return script
                    end)
                    if ok then definition=script end
                end
                fallback=positiveWeight(definition,'getActualWeight') or positiveWeight(definition,'getWeight')
            end
            if fallback then w=fallback end
        end
    end
    if not V.finite(w) or w<0 then return nil,nil,'InvalidItem' end
    local count=1
    local child=item.getItemContainer and item:getItemContainer()
    if child then
        local items=child:getItems()
        for i=0,items:size()-1 do
            local cw,cc,err=V.measureItem(items:get(i),player,seen,depth+1)
            if not cw then return nil,nil,err end
            w=w+cw;count=count+cc
        end
    elseif item.getContentsWeight then
        local contents=item:getContentsWeight() -- native fluid / loaded-ammo weight
        if not V.finite(contents) or contents<0 then return nil,nil,'InvalidItem' end
        w=w+contents
    end
    return w,count
end
return V
