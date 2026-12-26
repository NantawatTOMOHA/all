require "PZVideoNetwork"
require "CamRecorderTVInput"

PZVideoRCASocket={}
local S=PZVideoRCASocket
local N=CamRecorderNet
S.cableType="CamRecorder.RcaCablePrototype"

function S.get(tv)
    local data=tv and tv:getModData().movableData
    return data and data.camRecorderRca
end

function S.set(tv,plug)
    local data=tv:getModData()
    data.movableData=data.movableData or {}
    data.movableData.camRecorderRca=plug
end

function S.owned(plug,player)
    return plug and player and (not plug.owner or plug.owner==player:getUsername())
end

function S.attach(tv,player,item,networked)
    if not CamRecorderTVInput.allows(tv,"rca") then return false end
    local inv=player:getInventory()
    local md=tv:getModData();local data=tv:getDeviceData()
    if data and (data:isPlayingMedia() or data.hasMedia and data:hasMedia()) then return false end
    if S.get(tv) or not item or item:getFullType()~=S.cableType or not inv:contains(item,true) then return false end
    local container=item:getContainer()
    if not container then return false end
    local plug={id=getRandomUUID(),owner=networked and player:getUsername() or nil}
    if item.isCustomName and item:isCustomName() then plug.name=item:getName() end
    container:Remove(item)
    if inv:contains(item,true) then return false end
    if networked then sendRemoveItemFromContainer(container,item) end
    S.set(tv,plug)
    if tv.transmitModData then tv:transmitModData() end
    return true
end

function S.detach(tv,player,id,networked)
    if not CamRecorderTVInput.on(tv) then return false end
    local plug=S.get(tv)
    if not S.owned(plug,player) or plug.id~=id then return false end
    local inv=player:getInventory()
    local item=inv:AddItem(S.cableType)
    if not item then return false end
    if plug.name then item:setName(plug.name);item:setCustomName(true) end
    if networked then sendAddItemToContainer(inv,item) end
    S.set(tv,nil)
    if tv.transmitModData then tv:transmitModData() end
    return true
end

function S.packet(args,tv,square)
    args.x=square:getX();args.y=square:getY();args.z=square:getZ()
    args.index=tv:getObjectIndex()
    local sprite=tv:getSprite()
    args.sprite=sprite and sprite:getName()
    return args
end

function S.command(player,args)
    local x=N.integer(args.x,-1000000,1000000)
    local y=N.integer(args.y,-1000000,1000000)
    local z=N.integer(args.z,-32,32)
    local index=N.integer(args.index,0,4096)
    if not N.validId(args.requestId) or not x or not y or not z or not index
        or math.abs(player:getZ()-z)>=1 or (player:getX()-x-.5)^2+(player:getY()-y-.5)^2>9 then return false end
    local square=getCell():getGridSquare(x,y,z)
    local objects=square and square:getObjects()
    local tv=objects and index<objects:size() and objects:get(index)
    if not tv or not instanceof(tv,"IsoTelevision") then return false end
    local sprite=tv:getSprite()
    if not sprite or sprite:getName()~=args.sprite then return false end
    if args.action=="attach" then
        local id=N.integer(args.itemId,-9007199254740991,9007199254740991)
        local inv=player:getInventory()
        local item=id and inv:getItemById(id)
        return S.attach(tv,player,item,true),S.get(tv)
    elseif args.action=="detach" then
        return S.detach(tv,player,args.socketId,true),S.get(tv)
    end
    return false
end
