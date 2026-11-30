-- Native B42 item snapshots. No full-type-only recreation or property copying.
-- A zero-weight, non-container anchor holds the engine's WVER byteData.
-- The virtual body used for the native codec is NEVER added to a square/world.
local V=require 'RPG_Shared_DimensionalVault'
local C={}
local function create(fullType)
    if instanceItem then
        local ok,item=pcall(instanceItem,fullType)
        if ok and item then return item end
    end
    if InventoryItemFactory then
        local ok,item=pcall(function() return InventoryItemFactory.CreateItem(fullType) end)
        if ok and item then return item end
    end
    return nil
end
function C.metadata(body)
    local md=body and body.getModData and body:getModData()
    return md and md.ProjectRPGVault
end
function C.manifest(body)
    local container=body and body.getContainer and body:getContainer()
    if not container then return nil end
    local ids,roots={},{}
    local items=container:getItems()
    for i=0,items:size()-1 do
        local item=items:get(i)
        if not item or not V.validId(item:getID()) then return nil end
        roots[V.idKey(item:getID())]=true
    end
    local valid=V.walk(container,function(item)
        local id=item.getID and item:getID()
        if not V.validId(id) or V.isAnchor(item) then return false end
        local k=V.idKey(id)
        if ids[k] then return false end
        ids[k]=item:getFullType()
    end)
    return valid and {ids=ids,roots=roots} or nil
end
local function sameMap(a,b)
    if type(a)~='table' or type(b)~='table' then return false end
    for k,v in pairs(a) do if b[k]~=v then return false end end
    for k,v in pairs(b) do if a[k]~=v then return false end end
    return true
end
function C.read(anchor,owner)
    if not V.isAnchor(anchor) or not anchor.getByteData or not anchor:getByteData() then return nil,'LoadFailed' end
    local a=anchor:getModData().ProjectRPGVault
    if type(a)~='table' or a.format~=V.FORMAT or a.owner~=owner then return nil,'NotOwner' end
    local ok,body=pcall(function() return anchor:loadCorpseFromByteData(nil) end)
    if not ok or not body then return nil,'LoadFailed' end
    local m=C.metadata(body)
    if type(m)~='table' or m.format~=V.FORMAT or m.owner~=owner
       or not V.finite(m.revision) or m.revision~=a.revision
       or m.revision<0 or m.revision~=math.floor(m.revision)
       or not V.finite(m.tabCount) or m.tabCount~=math.floor(m.tabCount)
       or m.tabCount<1 or m.tabCount>V.MAX_TABS
       or type(m.tabById)~='table' or type(m.labels)~='table' then return nil,'LoadFailed' end
    local mf=C.manifest(body)
    if not mf or not sameMap(mf.ids,a.ids) or not sameMap(mf.roots,a.roots) then
        -- A removed/unsupported mod item must not silently disappear on the
        -- next save. Keep the original byteData intact and refuse the move.
        return nil,'LoadFailed'
    end
    for id in pairs(mf.roots) do
        local tab=m.tabById[id]
        if not V.finite(tab) or tab~=math.floor(tab) or tab<1 or tab>V.MAX_TABS then return nil,'LoadFailed' end
    end
    return body
end
function C.empty(owner)
    local carrier=create('Base.CorpseMale')
    if not carrier or not carrier.createAndStoreDefaultDeadBody then return nil,'Unsupported' end
    -- nil is essential: the native helper creates no square/world object.
    local ok,body=pcall(function() return carrier:createAndStoreDefaultDeadBody(nil) end)
    if not ok or not body or not body:getContainer() then return nil,'Unsupported' end
    if body:getContainer().removeItemsFromProcessItems then
        body:getContainer():removeItemsFromProcessItems()
    end
    body:getContainer():getItems():clear()
    if body.getWornItems then body:getWornItems():clear() end
    if body.getAttachedItems then body:getAttachedItems():clear() end
    if body.setPrimaryHandItem then body:setPrimaryHandItem(nil) end
    if body.setSecondaryHandItem then body:setSecondaryHandItem(nil) end
    body:getModData().ProjectRPGVault={format=V.FORMAT,owner=owner,
        revision=0,tabCount=1,tabById={},labels={}}
    return body
end
function C.write(body,owner)
    local m=C.metadata(body)
    local mf=C.manifest(body)
    if not m or not mf then return nil,'SaveFailed' end
    local anchor=create(V.ANCHOR)
    if not anchor or not anchor.storeInByteData then return nil,'Unsupported' end
    if not V.validId(anchor:getID()) or mf.ids[V.idKey(anchor:getID())] then return nil,'SaveFailed' end
    anchor:setActualWeight(0);anchor:setWeight(0);anchor:setCustomWeight(true)
    anchor:setFavorite(true)
    anchor:getModData().ProjectRPGVault={format=V.FORMAT,owner=owner,
        revision=m.revision,ids=mf.ids,roots=mf.roots}
    local ok=pcall(function() anchor:storeInByteData(body) end)
    if not ok then return nil,'SaveFailed' end
    -- Native serializers can skip invalid items or catch Java exceptions.
    -- Verify the complete round trip BEFORE removing any owned item.
    local verified=C.read(anchor,owner)
    if not verified then return nil,'SaveFailed' end
    return anchor
end
return C
