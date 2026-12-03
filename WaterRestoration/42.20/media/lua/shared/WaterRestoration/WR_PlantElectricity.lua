require "WaterRestoration/WR_Power"

-- Native generator relays provide actual electricity to the plant's fixtures.
-- They have no sprite, inventory fuel or independent simulation. The IG-80's
-- existing server data is the only source of fuel consumption and wear.
WR.PlantElectricity=WR.PlantElectricity or {}
local E=WR.PlantElectricity
E.bounds={minX=7970,maxX=8090,minY=15235,maxY=15390}
E.relays=E.relays or {}
E.relayStates=E.relayStates or {}

function E.inside(square)
    if not square then return false end
    local b=E.bounds;local x,y=square:getX(),square:getY()
    return x>=b.minX and x<=b.maxX and y>=b.minY and y<=b.maxY
end
function E.isRelay(object)
    return object and instanceof(object,"IsoGenerator") and object:getModData().WRPlantPowerRelay==true
end
local function key(square) return square:getX()..":"..square:getY()..":"..square:getZ() end
local function freeze(generator)
    -- Also run on clients and after a saved chunk is loaded: addToWorld puts
    -- native generators back into this list. Never consume fuel a second time.
    local cell=generator:getCell()
    -- stopAllSounds is private in B42.21. The public lifecycle releases the
    -- native emitter, then restores coverage registration without engine ticks.
    generator:removeFromWorld()
    generator:addToWorld()
    if cell then cell:addToProcessIsoObjectRemove(generator) end
end
local function apply(generator,enabled)
    if generator:isActivated()==enabled then return end
    local square=generator:getSquare();local building=square and square:getBuilding()
    local toxic=building and building:isToxic()
    generator:setActivated(enabled)
    -- These are electrical distribution relays, not indoor combustion engines.
    if building then building:setToxic(toxic) end
    freeze(generator)
end
local function remember(generator)
    freeze(generator)
    E.dirty=true
    local square=generator:getSquare()
    if square then
        local id=key(square);E.relays[id]=generator;E.relayStates[id]=generator:isActivated()
    end
end
function E.loadSquare(square)
    if not E.inside(square) then return end
    E.dirty=true
    local objects=square:getObjects();local relay;local fixture=false
    for i=0,objects:size()-1 do
        local object=objects:get(i)
        if E.isRelay(object) then relay=object;remember(object)
        elseif instanceof(object,"IsoLightSwitch") then fixture=true end
    end
    if isClient() then return end
    -- No new objects until startup has restored the existing mission journal.
    if not WR.Server or not WR.Server.startedLocalPower then return end
    local data=WR.Server.getData();local enabled=WR.Power.generatorAvailable(data)
    if not relay and fixture and enabled then
        relay=IsoGenerator.new(getCell())
        relay:setSquare(square)
        relay:getModData().WRPlantPowerRelay=true
        square:AddSpecialObject(relay)
        relay:setConnected(true)
        -- Zero fuel is deliberate: without this mod a relay shuts down rather
        -- than becoming an unlimited portable generator in an existing save.
        relay:setFuel(0);relay:setCondition(100)
        remember(relay)
        if isServer() then relay:transmitCompleteItemToClients() end
    end
    if relay then apply(relay,enabled) end
end
function E.scan()
    if isClient() then return end
    local cell=getCell();if not cell then return end
    local b=E.bounds
    -- All currently loaded floors, including basements and upper offices.
    for x=b.minX,b.maxX do for y=b.minY,b.maxY do
        for z=-1,3 do
            local square=cell:getGridSquare(x,y,z)
            if square then E.loadSquare(square) end
        end
    end end
end
function E.sync(data)
    if isClient() then return end
    local enabled=WR.Power.generatorAvailable(data)
    for id,generator in pairs(E.relays) do
        local square=generator:getSquare()
        if not square or getCell():getGridSquare(square:getX(),square:getY(),square:getZ())~=square or generator:getObjectIndex()<0 then
            E.relays[id]=nil
        else apply(generator,enabled) end
    end
    if enabled and E.enabled~=true then E.scan() end
    E.enabled=enabled
end
Events.LoadGridsquare.Add(E.loadSquare)
Events.OnObjectAdded.Add(function(object) if E.isRelay(object) then remember(object) end end)
Events.OnTick.Add(function()
    local now=getTimestampMs()
    if E.lastRefresh and now-E.lastRefresh<1000 then return end
    E.lastRefresh=now
    if isClient() then
        -- Network-created objects can arrive after LoadGridsquare. Catch them
        -- before allowing a native engine loop to keep playing on a client.
        local cell=getCell();local objects=cell and cell:getProcessIsoObjects()
        if objects then for i=objects:size()-1,0,-1 do
            local object=objects:get(i)
            if E.isRelay(object) then remember(object) end
        end end
        for id,generator in pairs(E.relays) do
            if generator:getObjectIndex()<0 then E.relays[id]=nil;E.relayStates[id]=nil
            elseif E.relayStates[id]~=generator:isActivated() then
                freeze(generator);E.relayStates[id]=generator:isActivated()
            end
        end
    end
    if not E.dirty then return end
    E.dirty=false
    -- Loading adjacent chunks marks native generator coverage dirty. Our
    -- relays do not tick as engines, so flush that native update explicitly.
    IsoGenerator.updateSurroundingNow()
end)
Events.OnMainMenuEnter.Add(function() E.relays={};E.relayStates={};E.enabled=nil end)
