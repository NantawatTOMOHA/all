-- TDDUP Farm Commands / P3 B42.21 crop + ranch patrol branch.
-- Owns spouse movement temporarily during crop/livestock chores; restores Follow/Stay/Guard.
-- Offscreen: stored farm metadata only. Loaded-only actions never manufacture produce.
-- Simplified care (free water/feed) is always explicit, never implicit.

TDDUPFarmCommands = TDDUPFarmCommands or {}
local F = TDDUPFarmCommands
F.VERSION = "1.1.40-FARM-P3"
F.config = F.config or {
    assignmentRadius = 200,       -- distance from the saved Stay location
    fieldClusterRadius = 26,     -- group nearest crop patch / livestock trough cluster
    scheduleHours = 2,          -- in-game hours between maintenance passes
    workDistance = 2.5,         -- only adjacent LIVE actions; no tele-harvest or tele-collection
    maxPlants = 512,
    maxTroughs = 80,
    maxAnimals = 64,
    maxHutches = 24,
    nearbyWorkRadius = 16,   -- one-shot commands can work a nearby crop cluster
    maxWorkTargets = 48,    -- one patrol never owns unbounded movement
    ambientEveryTicks = 2400, -- rare, proximity-based two-spouse chatter
    pathTimeoutTicks = 720, -- skip unreachable crops instead of indefinitely blocking Follow/Stay
}
F.runtime = F.runtime or { tick = 0, lastReport = nil, job = nil, nextAmbientHour = -1 }

local function guard(label, fn, otherwise)
    local ok, result = pcall(fn)
    if ok then return result end
    print("[TDDUP Farm P3] guarded " .. tostring(label) .. " err=" .. tostring(result))
    return otherwise
end
local function n(x, alt) return tonumber(x) or (alt or 0) end
local function core() return TDDUPCompanionCore and TDDUPCompanionCore.state or nil end
local function actor() local s = core(); return s and s.npc or nil end
local function md(npc)
    if not npc or not npc.getModData then return nil end
    return guard("moddata", function() return npc:getModData() end, nil)
end
local function pos(o)
    if not o then return nil end
    local x = guard("x", function() return o:getX() end, nil)
    local y = guard("y", function() return o:getY() end, nil)
    local z = guard("z", function() return o:getZ() end, nil)
    if x == nil or y == nil or z == nil then return nil end
    return n(x), n(y), n(z)
end
local function dist2(ax, ay, az, bx, by, bz)
    if az ~= bz then return math.huge end
    return (ax-bx)^2 + (ay-by)^2
end
local function ageHours()
    return guard("worldAge", function() return getGameTime():getWorldAgeHours() end, 0)
end
local function isSP()
    -- Java WorldMeta and SGlobalObject writes are deliberately excluded from MP clients.
    return guard("singleplayer", function() return not isClient() and not isServer() end, false)
end
local function cropSystem()
    local sys = SFarmingSystem and SFarmingSystem.instance or nil
    if sys and sys.getLuaObjectCount and sys.getLuaObjectByIndex and sys.getLuaObjectAt then return sys end
    return nil
end
local function troughSystem()
    local sys = SFeedingTroughSystem and SFeedingTroughSystem.instance or nil
    if sys and sys.getLuaObjectCount and sys.getLuaObjectByIndex and sys.getLuaObjectAt then return sys end
    return nil
end
local function say(npc, message)
    if not npc or not message then return end
    if WolfCompanion and type(WolfCompanion.sayDialogue) == "function" then
        guard("sayDialogue", function()
            WolfCompanion.sayDialogue(npc, "farm.reply", message, { cooldownKey = "farm.reply", cooldownTicks = 70 })
        end)
    end
end
local function isStay(npc)
    local m = md(npc)
    local s = core()
    return (m and m.wolfCompanionStayMode == true)
        or (s and s.brain and tostring(s.brain.order or "") == "stay") or false
end
local function suspended(npc)
    local m = md(npc)
    local s = core()
    return (m and m.TDDUPPassiveOrderSuspended == true)
        or (s and s.passiveOrderSuspended == true and s.npc == npc) or false
end
local function coords(entry)
    return n(entry.x), n(entry.y), n(entry.z)
end
local function listIterator(list, fn, cap)
    if not list then return end
    if type(list) == "table" then
        for i=1,math.min(#list,cap or #list) do fn(list[i]) end
    elseif list.size and list.get then
        local sz = guard("list.size", function() return list:size() end, 0)
        for i=0,math.min(sz, cap or sz)-1 do
            fn(guard("list.get", function() return list:get(i) end, nil))
        end
    end
end
local function sortedNear(entries, x, y, z, cluster)
    table.sort(entries, function(a,b)
        return dist2(x,y,z,a.x,a.y,a.z) < dist2(x,y,z,b.x,b.y,b.z)
    end)
    if #entries < 2 then return entries end
    local primary = entries[1]
    local result = {}
    for _,e in ipairs(entries) do
        if dist2(primary.x, primary.y, primary.z, e.x,e.y,e.z) <= cluster*cluster then
            result[#result+1] = e
        end
    end
    return result
end
local function discoverGlobal(sys, x,y,z, limit, max)
    local out = {}
    if not sys then return out end
    local total = n(guard("system.count", function() return sys:getLuaObjectCount() end, 0),0)
    -- Global farm systems may have thousands of persistent objects. Assignment is deliberate
    -- and never scanned per tick; cap time rather than scanning a 401x401 tile rectangle.
    for i=1,math.min(total, 40000) do
        local o = guard("system.object", function() return sys:getLuaObjectByIndex(i) end, nil)
        if o then
            local ox, oy, oz = n(o.x, 999999), n(o.y, 999999), n(o.z,-999)
            if dist2(x,y,z,ox,oy,oz) <= limit*limit then
                out[#out+1] = { x=ox, y=oy, z=oz }
                if #out >= max then break end
            end
        end
    end
    return sortedNear(out,x,y,z,n(F.config.fieldClusterRadius,26))
end
local function loadedObjectsNear(x,y,z,r,klass,cap)
    local out={}
    local cell=guard("getCell",function()return getCell()end,nil)
    if not cell or not cell.getGridSquare then return out end
    local seen={};local step=math.floor(r)
    -- Only loaded squares. B42 structures can live in objects OR specialObjects.
    for xx=math.floor(x-step),math.floor(x+step) do
        for yy=math.floor(y-step),math.floor(y+step) do
            if #out>=cap then return out end
            if dist2(x,y,z,xx,yy,z)<=r*r then
                local sq=guard("square",function()return cell:getGridSquare(xx,yy,z)end,nil)
                if sq then
                    local function visit(obj)
                        if #out>=cap or not obj or seen[obj] then return end
                        seen[obj]=true
                        if guard("instanceof",function()return instanceof(obj,klass)end,false) then
                            out[#out+1]={x=xx,y=yy,z=z}
                        end
                    end
                    if sq.getObjects then
                        listIterator(guard("square.objects",function()return sq:getObjects()end,nil),visit,64)
                    end
                    if sq.getSpecialObjects then
                        listIterator(guard("square.special",function()return sq:getSpecialObjects()end,nil),visit,32)
                    end
                end
            end
        end
    end
    return out
end
local function loadedAnimalsNear(npc, r)
    local x,y,z=pos(npc); if not x then return {} end
    local cell=guard("cell",function()return getCell()end,nil)
    if not cell or (not cell.getAnimals and not cell.getObjectList) then return {} end
    local out={}
    local objects=guard("cell.animals",function()
        if cell.getAnimals then return cell:getAnimals() end
        return cell:getObjectList()
    end,nil)
    listIterator(objects,function(o)
        if #out<n(F.config.maxAnimals,64) and guard("animalType",function() return instanceof(o,"IsoAnimal") end,false) then
            local ax,ay,az=pos(o)
            if ax and dist2(x,y,z,ax,ay,az)<=r*r then out[#out+1]=o end
        end
    end,16000)
    return out
end
local function getLiveObject(e,name)
    local cell=guard("cell",function()return getCell()end,nil)
    local sq=cell and guard("square",function()return cell:getGridSquare(e.x,e.y,e.z)end,nil) or nil
    if not sq then return nil end
    local found=nil
    local function visit(o)
        if not found and o and guard("obj.type",function()return instanceof(o,name)end,false) then found=o end
    end
    if sq.getObjects then
        listIterator(guard("objects",function()return sq:getObjects()end,nil),visit,64)
    end
    if not found and sq.getSpecialObjects then
        listIterator(guard("special",function()return sq:getSpecialObjects()end,nil),visit,32)
    end
    return found
end

local function assign(npc, duties, simple, radiusOverride)
    local x,y,z=pos(npc)
    if not x then return false,"invalid_spouse_position" end
    local c=cropSystem(); local t=troughSystem()
    -- Loaded livestock and hutches can still be worked when a global trough registry is absent.
    local radius=n(radiusOverride, n(F.config.assignmentRadius,200))
    local cropTargets=discoverGlobal(c,x,y,z,radius,n(F.config.maxPlants,512))
    local troughTargets=discoverGlobal(t,x,y,z,radius,n(F.config.maxTroughs,80))
    -- Do not accidentally bind a remote crop field and a different livestock farm.
    -- Both categories must belong to the closest coherent farm cluster.
    local primary=(duties.water or duties.harvest) and cropTargets[1] or troughTargets[1]
    if troughTargets[1] and (not primary or
        dist2(x,y,z,troughTargets[1].x,troughTargets[1].y,troughTargets[1].z)
        < dist2(x,y,z,primary.x,primary.y,primary.z)) then
        primary=troughTargets[1]
    end
    if primary then
        local function sameFarm(entries)
            local filtered={}
            for _,e in ipairs(entries) do
                if dist2(primary.x,primary.y,primary.z,e.x,e.y,e.z)
                    <= n(F.config.fieldClusterRadius,26)^2 then
                    filtered[#filtered+1]=e
                end
            end
            return filtered
        end
        cropTargets=sameFarm(cropTargets)
        troughTargets=sameFarm(troughTargets)
    end
    -- Some farms have only hutches and no persistent feeding trough / crops.
    -- Discover these only if their squares are already loaded; never force chunks.
    local hutchTargets={}
    if duties.eggs or duties.pet or duties.milk or duties.feed or duties.waterTrough then
        hutchTargets=loadedObjectsNear(x,y,z,math.min(radius,26),"IsoHutch",n(F.config.maxHutches,24))
    end
    -- B42 has physical IsoFeedingTrough objects even when the SGlobalObject index is empty.
    if duties.feed or duties.waterTrough then
        local physical=loadedObjectsNear(x,y,z,math.min(radius,26),"IsoFeedingTrough",n(F.config.maxTroughs,80))
        local seen={}
        for _,entry in ipairs(troughTargets) do seen[entry.x..":"..entry.y..":"..entry.z]=true end
        for _,entry in ipairs(physical) do
            local key=entry.x..":"..entry.y..":"..entry.z
            if not seen[key] then troughTargets[#troughTargets+1]=entry;seen[key]=true end
        end
    end
    local animalTargets={}
    if duties.pet or duties.milk or duties.eggs or duties.feed or duties.waterTrough then
        animalTargets=loadedAnimalsNear(npc,math.min(radius,26))
    end
    if #cropTargets==0 and #troughTargets==0 and #hutchTargets==0 and #animalTargets==0 then
        return false,"no_registered_farm_or_loaded_animals_in_range"
    end
    if duties.water or duties.harvest then
        if not duties.feed and not duties.waterTrough and not duties.pet
           and not duties.eggs and not duties.milk and #cropTargets==0 then
            return false,"no_crops_in_range"
        end
    end
    if not duties.water and not duties.harvest and #troughTargets==0
       and #hutchTargets==0 and #animalTargets==0 then
        return false,"no_animals_or_hutches_in_range"
    end
    local a={
        version=F.VERSION, active=true, anchor={x=x,y=y,z=z},
        crops=cropTargets, troughs=troughTargets, hutches=hutchTargets,
        animalsFound=#animalTargets,
        duties=duties, simplified=simple==true,
        lastServiceHour=-99999, assignedHour=ageHours(),
        counts={watered=0,troughs=0,harvested=0,fed=0,petted=0,eggs=0,milked=0},
    }
    local m=md(npc); if not m then return false,"spouse_moddata_unavailable" end
    m.TDDUPFarmAssignment=a
    print("[TDDUP Farm P3] ASSIGNED mode=" .. (simple and "simplified" or "supplies-required")
        .. " crops=" .. #cropTargets .. " troughs=" .. #troughTargets .. " hutches=" .. #hutchTargets .. " animals=" .. #animalTargets
        .. " radius=" .. tostring(radius) .. " stay=" .. tostring(isStay(npc)))
    say(npc,"I'll keep an eye on the farm.")
    return true,"assigned"
end

-- P1 deliberately never consumes unidentified water/feed containers. In resource mode,
-- only loaded collection/petting is enabled; water/feed are pending supply adapters.
-- This prevents resource dupes, negative water values and fake livestock feed.
local function cropWater(a, p, stats)
    if not a.duties.water or not a.simplified then return end
    local sys=cropSystem(); if not sys then return end
    local plant=guard("plant",function()return sys:getLuaObjectAt(p.x,p.y,p.z)end,nil)
    if not plant or tostring(plant.state or "") == "plow" then return end
    local alive=guard("alive",function()return plant:isAlive()end,false)
    local level=n(plant.waterLvl,100)
    local desired=math.max(60,math.min(85,n(plant.waterNeededMax,70)))
    if alive and level<desired and type(plant.water)=="function" then
        local uses=math.max(1,math.min(9,math.ceil((desired-level)/10)))
        local success=guard("water.plant",function()plant:water(nil,uses);return true end,false)
        if success then
            stats.watered=stats.watered+1
            print("[TDDUP Farm P3] ACTION water crop="..p.x..","..p.y
                .." before="..tostring(level).." after="..tostring(plant.waterLvl))
        end
    end
end
local function cropHarvest(a,p,npc,stats)
    if not a.duties.harvest then return end
    local x,y,z=pos(npc); if not x then return end
    if dist2(x,y,z,p.x,p.y,p.z)>n(F.config.workDistance,2.5)^2 then return end
    local sys=cropSystem(); if not sys then return end
    local plant=guard("plant.harvest",function()return sys:getLuaObjectAt(p.x,p.y,p.z)end,nil)
    if not plant then return end
    local can=guard("canHarvest",function()return plant:canHarvest()end,false)
    if not can then return end
    local sq=guard("harvest.loaded",function()return getCell():getGridSquare(p.x,p.y,p.z)end,nil)
    if not sq then return end
    -- Vanilla harvest alters the plant's own state and produces output only once.
    local ok=guard("farming.harvest",function()sys:harvest(plant,npc);return true end,false)
    if ok then
        stats.harvested=stats.harvested+1
        print("[TDDUP Farm P3] ACTION harvest crop="..p.x..","..p.y)
    end
end
local function troughWater(a,p,stats)
    if not a.duties.waterTrough or not a.simplified then return end
    local sys=troughSystem(); if not sys then return end
    local obj=guard("trough",function()return sys:getLuaObjectAt(p.x,p.y,p.z)end,nil)
    if not obj or type(obj.addWater)~="function" then return end
    local max=n(obj.maxWater,0)
    local have=n(obj.water,0)
    local missing=math.floor((max-have)*10)/10
    -- PZ trough addWater has a potential overfill bug, avoid rounding upward.
    if max>0 and missing>0.1 then
        local ok=guard("trough.addWater",function()obj:addWater(missing);return true end,false)
        if ok then stats.troughs=stats.troughs+1 end
    end
end
local function troughFeed(a,p,stats)
    if not a.duties.feed or not a.simplified then return end
    local sys=troughSystem(); if not sys then return end
    local obj=guard("feed.trough",function()return sys:getLuaObjectAt(p.x,p.y,p.z)end,nil)
    if not obj or type(obj.addFeed)~="function" or type(obj.feedAmount)~="table" then return end
    local max=n(obj.maxFeed,0)
    local total=0; local chosen=nil
    for feed,amount in pairs(obj.feedAmount) do
        total=total+n(amount,0)
        if not chosen and type(feed)=="string" and feed~="" then chosen=feed end
    end
    local missing=math.floor(max-total)
    -- Only top up an EXISTING feed type: never guess species diet or spawn feed items.
    if chosen and max>0 and missing>0 then
        local ok=guard("trough.addFeed",function()obj:addFeed(chosen,missing);return true end,false)
        if ok then stats.fed=stats.fed+1 end
    end
end
local function eggCollect(npc,a,stats)
    if not a.duties.eggs then return end
    local x,y,z=pos(npc); if not x then return end
    local hutches=loadedObjectsNear(x,y,z,math.min(n(F.config.workDistance,2.5),26),"IsoHutch",n(F.config.maxHutches,24))
    local inv=guard("spouse.inventory",function()return npc:getInventory()end,nil)
    if not inv then return end
    for _,e in ipairs(hutches) do
        local hut=getLiveObject(e,"IsoHutch")
        if hut then
            local max=math.min(n(guard("hutch.nests",function()return hut:getMaxNestBox()end,0),0),20)
            for idx=0,max-1 do
                local box=guard("nest",function()return hut:getNestBox(idx)end,nil)
                if box then
                    local eggs=n(guard("egg.count",function()return box:getEggsNb()end,0),0)
                    for _=1,math.min(eggs,24) do
                        -- Retrieve the EXISTING egg; never call createEgg/addEgg.
                        local egg=guard("egg.remove",function()return box:removeEgg(0)end,nil)
                        if egg then
                            local accepted=guard("egg.inventory",function()return inv:AddItem(egg)end,nil)
                            if accepted then
                                stats.eggs=stats.eggs+1
                            else
                                -- Stop to avoid losing or duplicating eggs on a failed transfer.
                                guard("egg.rollback",function()box:addEgg(egg)end,nil)
                                return
                            end
                        end
                    end
                end
            end
            if stats.eggs>0 and hut.sync then guard("hutch.sync",function()hut:sync()end,nil) end
        end
    end
end
local function animalWork(npc,a,stats)
    if not a.duties.pet and not a.duties.milk then return end
    local animals=loadedAnimalsNear(npc,n(F.config.workDistance,2.5))
    local inv=guard("spouse.inventory",function()return npc:getInventory()end,nil)
    local items=inv and guard("inventory.items",function()return inv:getItems()end,nil) or nil
    local bucket=nil
    listIterator(items,function(item)
        if bucket or not item then return end
        local key=guard("item.name",function()return item:getFullType()end,"")
        if key=="Base.BucketEmpty" or key=="Base.EmptyBucket" then bucket=item end
    end,400)
    for _,animal in ipairs(animals) do
        local x,y,z=pos(npc);local ax,ay,az=pos(animal)
        -- No remote pet/milk of animals dozens of tiles away; P1 has no animal pathing.
        if x and ax and dist2(x,y,z,ax,ay,az) <= 2.5^2 then
            if a.duties.pet and animal.petAnimal then
                local ok=guard("pet",function()
                    if animal.petTimerDone and not animal:petTimerDone() then return false end
                    animal:petAnimal(npc);return true
                end,false)
                if ok then stats.petted=stats.petted+1 end
            end
            if a.duties.milk and bucket and animal.canBeMilked and animal.milkAnimal then
                local eligible=guard("milk.eligible",function()return animal:canBeMilked()end,false)
                if eligible then
                    local milked=guard("milk",function()return animal:milkAnimal(npc,bucket)end,nil)
                    if milked then stats.milked=stats.milked+1;bucket=nil end
                end
            end
        end
    end
end
local function service(npc,a,offscreen)
    local stats={watered=0,troughs=0,harvested=0,fed=0,petted=0,eggs=0,milked=0}
    local c=a.crops or {};local t=a.troughs or {}
    local x,y,z=pos(npc)
    local range=n(F.config.workDistance,2.5)
    local function canTouch(p)
        return offscreen or (x and dist2(x,y,z,p.x,p.y,p.z) <= range*range)
    end
    for _,p in ipairs(c) do
        if canTouch(p) then cropWater(a,p,stats) end
        if not offscreen then cropHarvest(a,p,npc,stats) end
    end
    for _,p in ipairs(t) do
        if not offscreen and canTouch(p) then
            troughWater(a,p,stats)
            troughFeed(a,p,stats)
        end
    end
    if not offscreen then
        eggCollect(npc,a,stats)
        animalWork(npc,a,stats)
    end
    a.counts=a.counts or {}
    for k,v in pairs(stats) do a.counts[k]=n(a.counts[k],0)+v end
    a.lastServiceHour=ageHours()
    F.runtime.lastReport=stats
    print("[TDDUP Farm P3] SERVICE offscreen="..tostring(offscreen)
        .." simplified="..tostring(a.simplified)
        .." cropsWatered="..stats.watered.." troughsWatered="..stats.troughs
        .." fed="..stats.fed.." harvested="..stats.harvested
        .." eggs="..stats.eggs.." petted="..stats.petted.." milked="..stats.milked)
    return stats
end
local commandDuties={
    farm_animals={waterTrough=true,feed=true,pet=true,eggs=true,milk=true},
    farm_crops={water=true,harvest=true},
    farm_crops_simple={water=true,harvest=true},
    farm_animals_simple={waterTrough=true,feed=true,pet=true,eggs=true,milk=true},
    farm_water={water=true},
    farm_water_simple={water=true},
    farm_harvest={harvest=true},
    farm_feed={feed=true},
    farm_feed_simple={feed=true},
    farm_troughs={waterTrough=true},
    farm_troughs_simple={waterTrough=true},
    farm_pet={pet=true},
    farm_eggs={eggs=true},
    farm_milk={milk=true},
    farm_maintain={water=true,waterTrough=true,feed=true,pet=true,eggs=true,milk=true,harvest=true},
    farm_maintain_simple={water=true,waterTrough=true,feed=true,pet=true,eggs=true,milk=true,harvest=true},
}
-- Paired conversation uses the registered WolfBond chatter lane, not native Say() on
-- the unregistered spouse (which can display the bubble on the wrong character).
local function farmPairTalk(subcategory, cooldownHours)
    if not (WolfBond and WolfBond.ChatterFramework
        and type(WolfBond.ChatterFramework.playByCategory)=="function") then return false end
    local npc=actor(); local player=guard("dialogue.player",function()return getPlayer()end,nil)
    local px,py,pz=pos(player);local nx,ny,nz=pos(npc)
    if not (px and nx) or dist2(px,py,pz,nx,ny,nz)>12*12 then return false end
    F.runtime.talkTimes=F.runtime.talkTimes or {}
    local key=tostring(subcategory)
    local now=ageHours()
    if now-n(F.runtime.talkTimes[key],-99999)<(cooldownHours or 4) then return false end
    local ok,reason=guard("dialogue."..key,function()
        return WolfBond.ChatterFramework.playByCategory("farming_animals",key,1,{
            clearExisting=false, ignoreIdeaCooldown=false, startDelayTicks=50
        })
    end,false)
    if ok then
        F.runtime.talkTimes[key]=now
        print("[TDDUP Farm P3] DIALOGUE sub="..key.." accepted=true")
        return true
    end
    return false
end
F.tryPairDialogue=farmPairTalk

-- P3: Crop and livestock work temporarily own spouse locomotion.
-- Neither a menu selection nor a map registration is counted as completed farm work.
local function cropNeedsWork(a,p)
    local sys=cropSystem()
    local plant=sys and guard("plan.plant",function() return sys:getLuaObjectAt(p.x,p.y,p.z) end,nil)
    if not plant then return false,"plant_missing" end
    if a.duties.harvest and guard("plan.canHarvest",function() return plant:canHarvest() end,false) then
        return true,"harvest"
    end
    if a.duties.water and a.simplified and tostring(plant.state or "")~="plow" then
        local alive=guard("plan.alive",function() return plant:isAlive() end,false)
        local desired=math.max(60,math.min(85,n(plant.waterNeededMax,70)))
        if alive and n(plant.waterLvl,100)<desired then return true,"water" end
    end
    return false,"already_tended_or_unripe"
end

local function movementOwner(npc, yes)
    local s=core()
    local m=md(npc)
    if s and (yes==true or s.householdTaskName=="farm") then
        s.householdTaskActive=yes==true
        s.householdTaskNpc=yes==true and npc or nil
        s.householdTaskName=yes==true and "farm" or nil
    end
    if m and (yes==true or m.TDDUPHouseholdTaskName=="farm") then
        m.TDDUPHouseholdTaskActive=yes==true
        m.TDDUPHouseholdTaskName=yes==true and "farm" or nil
    end
end
local function clearFarmMovement(npc)
    local corePublic=TDDUPCompanionCore
    local P=corePublic and corePublic.Private
    if P and P.clearAIControls then guard("farm.clearAIControls",function() P.clearAIControls(npc) end) end
    if npc and npc.setAutoWalk then guard("farm.stopWalk",function() npc:setAutoWalk(false) end) end
    if npc and npc.setRunning then guard("farm.stopRun",function() npc:setRunning(false) end) end
end
local function restoreFarmOrder(npc)
    if not npc or not npc.setBlockMovement then return end
    local s=core()
    local m=md(npc)
    local hold=(m and (m.wolfCompanionStayMode==true or m.wolfCompanionGuardPositionActive==true))
        or (s and s.brain and (s.brain.order=="stay" or s.brain.order=="guard")) or false
    guard("farm.restoreLock",function() npc:setBlockMovement(hold==true) end)
end
local function endFarmJob(reason)
    local job=F.runtime.job
    if not job then return end
    local npc=job.npc
    local a=job.assignment
    local counts=job.counts or {}
    local cropDone=n(counts.watered)+n(counts.harvested)
    local ranchDone=n(counts.troughs)+n(counts.fed)+n(counts.petted)+n(counts.eggs)+n(counts.milked)
    -- On preemption another task may already own the route: do not wipe its movement.
    local s=core()
    local otherTask=s and s.householdTaskActive and s.householdTaskName~="farm"
    if not otherTask then
        clearFarmMovement(npc)
        movementOwner(npc,false)
        restoreFarmOrder(npc)
    end
    F.runtime.job=nil
    a.lastServiceHour=ageHours()
    if not job.ongoing or reason=="stay_cancelled" then a.active=false end
    F.runtime.lastReport=counts
    print("[TDDUP Farm P3] FINISH reason="..tostring(reason)
        .." command="..tostring(job.command)
        .." watered="..n(counts.watered).." harvested="..n(counts.harvested)
        .." troughs="..n(counts.troughs).." fed="..n(counts.fed)
        .." petted="..n(counts.petted).." eggs="..n(counts.eggs)
        .." milked="..n(counts.milked).." skipped="..n(job.skipped)
        .." processed="..tostring((job.index or 1)-1))
    if reason=="nearby_threat" then say(npc,"There's danger nearby. I'll stop working.") end
    if reason=="stopped_by_user" or reason=="replaced_by_new_command" then return end
    if cropDone>0 then
        say(npc,"I tended "..tostring(cropDone).." crop"..(cropDone==1 and "." or "s."))
        farmPairTalk(n(counts.harvested)>0 and "crop_harvested" or "crop_watered",3)
    end
    if ranchDone>0 then
        say(npc,"Animal chores done. Watered "..n(counts.troughs).." troughs, fed "
            ..n(counts.fed)..", petted "..n(counts.petted)..", gathered "
            ..n(counts.eggs).." eggs, milked "..n(counts.milked)..".")
        farmPairTalk((n(counts.eggs)+n(counts.milked)>0) and "animal_products" or "animal_cared",3)
    end
    if cropDone==0 and ranchDone==0 and reason=="completed" then
        say(npc,"I checked the farm. Nothing needs doing with what we've got.")
        farmPairTalk(job.ranchAttempted and "animal_no_work" or "crop_no_work",5)
    end
    if (job.skipped or 0)>0 and cropDone+ranchDone==0 then
        say(npc,"Some of that work was out of reach or needed supplies.")
    end
end
local function farmPathTo(npc,p)
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
    if npc.setBlockMovement then guard("farm.unlock",function() npc:setBlockMovement(false) end) end
    if P and P.tryPathToLocation then
        return guard("farm.path",function() return P.tryPathToLocation(npc,p.x,p.y,p.z,false,false) end,false)==true
    end
    if npc.pathToLocationF then
        return guard("farm.directPath",function() npc:pathToLocationF(p.x,p.y,p.z);return true end,false)==true
    end
    return false
end
-- Physical ranching chores use the same bounded, preemptible walker as crops.
-- Only loaded animals/structures enter the queue. Live objects are rechecked on arrival.
local function animalReady(a,animal)
    if not animal then return false end
    if a.duties.pet and animal.petAnimal then
        local pettable=guard("animal.canBePet",function()
            if animal.canBePet and not animal:canBePet() then return false end
            return not animal.petTimerDone or animal:petTimerDone()
        end,false)
        if pettable then return true end
    end
    if a.duties.milk and animal.milkAnimal then
        return guard("animal.readyMilk",function()
            return (not animal.canBeMilked or animal:canBeMilked())
                and (not animal.readyToBeMilked or animal:readyToBeMilked())
        end,false)==true
    end
    return false
end
local function hutchEggs(hut)
    if not hut or not hut.getMaxNestBox then return 0 end
    local total=0
    local max=math.min(24,n(guard("hutch.boxcount",function()return hut:getMaxNestBox()end,0)))
    for i=0,max-1 do
        local box=guard("hutch.box",function()return hut:getNestBox(i)end,nil)
        if box then total=total+n(guard("hutch.eggs",function()return box:getEggsNb()end,0)) end
    end
    return total
end
local function liveTrough(p)
    local iso=getLiveObject(p,"IsoFeedingTrough")
    if iso and iso.getMasterTrough then
        local master=guard("trough.master",function()return iso:getMasterTrough()end,iso)
        if master then return master end
    end
    return iso
end
local function troughState(a,p)
    local iso=liveTrough(p)
    local luaSys=troughSystem()
    local luaObj=luaSys and guard("trough.global",function()return luaSys:getLuaObjectAt(p.x,p.y,p.z)end,nil)
    local water=iso and n(guard("trough.water",function()return iso:getWater()end,0)) or n(luaObj and luaObj.water)
    local maxWater=iso and n(guard("trough.maxWater",function()return iso:getMaxWater()end,0)) or n(luaObj and luaObj.maxWater)
    local feed=iso and n(guard("trough.currentFeed",function()return iso:getCurrentFeedAmount()end,0)) or 0
    local maxFeed=iso and n(guard("trough.maxFeed",function()return iso:getMaxFeed()end,0)) or n(luaObj and luaObj.maxFeed)
    if not iso and luaObj and type(luaObj.feedAmount)=="table" then
        for _,amount in pairs(luaObj.feedAmount) do feed=feed+n(amount) end
    end
    return iso,luaObj,water,maxWater,feed,maxFeed
end
local VALID_FEED={ ["Base.HayTuft"]=true,["Base.GrassTuft"]=true,["Base.AnimalFeedBag"]=true }
local function inventoryFeed(npc,iso)
    local inv=guard("feed.inventory",function()return npc:getInventory()end,nil)
    local items=inv and guard("feed.items",function()return inv:getItems()end,nil)
    local chosen=nil
    listIterator(items,function(item)
        if chosen or not item then return end
        local id=item.getFullType and guard("feed.id",function()return item:getFullType()end,"") or ""
        if VALID_FEED[id] then
            local cont=iso and guard("feed.cont",function()return iso:getContainer()end,nil)
            local allowed=not cont or guard("feed.allowed",function()
                if not iso.isItemAllowedInContainer then return true end
                return iso:isItemAllowedInContainer(cont,item)
            end,false)
            if allowed then chosen=item end
        end
    end,400)
    return chosen,inv
end
local function inventoryBucket(npc)
    local inv=guard("milk.inventory",function()return npc:getInventory()end,nil)
    local items=inv and guard("milk.items",function()return inv:getItems()end,nil)
    local found=nil
    listIterator(items,function(item)
        if found or not item then return end
        local key=item.getFullType and guard("bucket.type",function()return item:getFullType()end,"") or ""
        if key=="Base.BucketEmpty" or key=="Base.EmptyBucket" then found=item end
    end,400)
    return found
end
local function troughNeedsWork(npc,a,p)
    local iso,luaObj,water,maxWater,feed,maxFeed=troughState(a,p)
    if not iso and not luaObj then return false,"trough_unloaded" end
    if a.duties.waterTrough and a.simplified and maxWater>0 and water<maxWater-0.2
        and (iso or (luaObj and luaObj.addWater)) then return true,"trough_water" end
    if a.duties.feed and maxFeed>0 and feed<maxFeed-0.2 then
        if a.simplified and (iso or (luaObj and luaObj.addFeed)) then
            return true,"trough_feed"
        elseif not a.simplified and iso and inventoryFeed(npc,iso) then
            return true,"trough_feed"
        end
    end
    return false,"full_or_supply_unavailable"
end
local function doTrough(npc,a,p,stats)
    local iso,luaObj,water,maxWater,feed,maxFeed=troughState(a,p)
    if not iso and not luaObj then return end
    if a.duties.waterTrough and a.simplified and maxWater>0 and water<maxWater-0.2 then
        local missing=math.max(0,math.min(30,maxWater-water))
        local ok=guard("trough.water.apply",function()
            if iso and iso.addWater and FluidType and FluidType.Water then
                iso:addWater(FluidType.Water,missing)
            elseif luaObj and luaObj.addWater then luaObj:addWater(missing)
            else return false end
            return true
        end,false)
        if ok then
            stats.troughs=stats.troughs+1
            print("[TDDUP Farm P3] ACTION trough_water x="..p.x.." y="..p.y.." amount="..missing)
        end
    end
    if a.duties.feed and maxFeed>0 and feed<maxFeed-0.2 then
        if a.simplified then
            local accepted=false
            if luaObj and luaObj.addFeed then
                -- Prefer the existing configured feed type rather than guessing a diet.
                local feedType=nil
                for typeName in pairs(luaObj.feedAmount or {}) do
                    if type(typeName)=="string" and typeName~="" then feedType=typeName;break end
                end
                if feedType then
                    accepted=guard("trough.feed.simple.global",function()
                        luaObj:addFeed(feedType,math.min(10,math.floor(maxFeed-feed)))
                        return true
                    end,false)
                end
            end
            if not accepted and iso and iso.getContainer then
                -- Vanilla-generated trough inventories contain hay/grass/feed bag items.
                -- Simplified care explicitly allows spawning one hay tuft at the trough.
                local cont=guard("trough.cont",function()return iso:getContainer()end,nil)
                if cont and cont.AddItem then
                    accepted=guard("trough.feed.simple.iso",function()
                        local supplied=0
                        -- Bound the simplified free-feed option to the trough's actual gap.
                        for i=1,math.min(10,math.floor(maxFeed-feed)) do
                            local added=cont:AddItem("Base.HayTuft")
                            if not added then break end
                            supplied=supplied+1
                            if iso.onFoodAdded then iso:onFoodAdded() end
                        end
                        return supplied>0
                    end,false)
                end
            end
            if accepted then stats.fed=stats.fed+1; print("[TDDUP Farm P3] ACTION trough_feed simplified x="..p.x.." y="..p.y) end
        elseif iso then
            local item,inv=inventoryFeed(npc,iso)
            local cont=guard("feed.cont",function()return iso:getContainer()end,nil)
            if item and inv and cont then
                local removed=guard("feed.remove",function()
                    if not inv.Remove or not cont.AddItem then return false end
                    inv:Remove(item)
                    return true
                end,false)
                if removed then
                    local added=guard("feed.add",function()return cont:AddItem(item)end,nil)
                    if added then
                        if iso.onFoodAdded then guard("feed.onFoodAdded",function()iso:onFoodAdded()end,nil) end
                        stats.fed=stats.fed+1
                        print("[TDDUP Farm P3] ACTION trough_feed consumed_item x="..p.x.." y="..p.y)
                    else
                        guard("feed.rollback",function()inv:AddItem(item)end,nil)
                        print("[TDDUP Farm P3] SKIP feed reason=transfer_failed_rolled_back")
                    end
                end
            end
        end
    end
end
local function doHutch(npc,a,p,stats)
    if not a.duties.eggs then return end
    local hut=getLiveObject(p,"IsoHutch")
    if not hut then return end
    local inv=guard("eggs.inv",function()return npc:getInventory()end,nil)
    if not inv then return end
    local max=math.min(24,n(guard("eggs.boxcount",function()return hut:getMaxNestBox()end,0)))
    local moved=0
    for i=0,max-1 do
        local box=guard("eggs.box",function()return hut:getNestBox(i)end,nil)
        if box then
            local amount=math.min(12-moved,n(guard("eggs.count",function()return box:getEggsNb()end,0)))
            for j=1,amount do
                local egg=guard("eggs.remove",function()return box:removeEgg(0)end,nil)
                if egg then
                    local accepted=guard("eggs.transfer",function()return inv:AddItem(egg)end,nil)
                    if accepted then stats.eggs=stats.eggs+1;moved=moved+1
                    else guard("eggs.rollback",function()box:addEgg(egg)end,nil);break end
                end
            end
        end
        if moved>=12 then break end
    end
    if moved>0 then
        if hut.sync then guard("hutch.sync",function()hut:sync()end,nil) end
        print("[TDDUP Farm P3] ACTION eggs x="..p.x.." y="..p.y.." count="..moved)
    end
end
local function doAnimal(npc,a,p,stats)
    local animal=p.ref
    local ax,ay,az=pos(animal);local x,y,z=pos(npc)
    if not (ax and x) or dist2(x,y,z,ax,ay,az)>n(F.config.workDistance,2.5)^2 then return end
    if a.duties.pet and animal.petAnimal then
        local ready=guard("pet.ready",function()
            return (not animal.canBePet or animal:canBePet())
                and (not animal.petTimerDone or animal:petTimerDone())
        end,false)
        if ready then
            local ok=guard("pet.perform",function()animal:petAnimal(npc);return true end,false)
            if ok then stats.petted=stats.petted+1;print("[TDDUP Farm P3] ACTION pet animal="..tostring(animal)) end
        end
    end
    if a.duties.milk and animal.milkAnimal then
        local ready=guard("milk.ready",function()
            return (not animal.canBeMilked or animal:canBeMilked())
                and (not animal.readyToBeMilked or animal:readyToBeMilked())
        end,false)
        if ready then
            local bucket=inventoryBucket(npc)
            if bucket then
                local milk=guard("milk.perform",function()return animal:milkAnimal(npc,bucket)end,nil)
                if milk then stats.milked=stats.milked+1
                    print("[TDDUP Farm P3] ACTION milk animal="..tostring(animal)) end
            else print("[TDDUP Farm P3] SKIP milk reason=missing_empty_bucket") end
        end
    end
end
local function getWorkLocation(p)
    if p.kind=="animal" then
        local ax,ay,az=pos(p.ref)
        if ax then p.x=ax;p.y=ay;p.z=az else return nil end
    end
    return p
end
local function startFarmPatrol(npc,a,command,ongoing)
    if F.runtime.job then return false,"farm_job_running" end
    local s=core();if s and s.householdTaskActive then return false,"another_household_task_running" end
    local x,y,z=pos(npc);if not x then return false,"invalid_spouse_position" end
    local targets={};local summary={water=0,harvest=0,trough=0,hutch=0,animal=0,unloaded=0}
    local radius=ongoing and math.min(26,n(F.config.fieldClusterRadius,26)) or n(F.config.nearbyWorkRadius,16)
    local cell=guard("plan.cell",function()return getCell()end,nil)
    local seen={}
    local function add(p)
        local key=p.kind..":"..p.x..":"..p.y..":"..p.z
        if not seen[key] and #targets<n(F.config.maxWorkTargets,48) then
            targets[#targets+1]=p;seen[key]=true;summary[p.kind]=(summary[p.kind] or 0)+1
        end
    end
    if a.duties.water or a.duties.harvest then
        for _,p in ipairs(a.crops or {}) do
            if dist2(x,y,z,p.x,p.y,p.z)<=radius*radius then
                local sq=cell and guard("plan.crop.square",function()return cell:getGridSquare(p.x,p.y,p.z)end,nil)
                if sq then
                    local needed,kind=cropNeedsWork(a,p)
                    if needed then add({x=p.x,y=p.y,z=p.z,kind=kind}) end
                else summary.unloaded=summary.unloaded+1 end
            end
        end
    end
    if a.duties.feed or a.duties.waterTrough then
        for _,p in ipairs(a.troughs or {}) do
            if dist2(x,y,z,p.x,p.y,p.z)<=radius*radius then
                local work=troughNeedsWork(npc,a,p)
                if work then add({x=p.x,y=p.y,z=p.z,kind="trough"}) end
            end
        end
    end
    if a.duties.eggs then
        for _,p in ipairs(a.hutches or {}) do
            if dist2(x,y,z,p.x,p.y,p.z)<=radius*radius and hutchEggs(getLiveObject(p,"IsoHutch"))>0 then
                add({x=p.x,y=p.y,z=p.z,kind="hutch"})
            end
        end
    end
    if a.duties.pet or (a.duties.milk and inventoryBucket(npc)) then
        local animals=loadedAnimalsNear(npc,radius)
        for _,animal in ipairs(animals) do
            local ax,ay,az=pos(animal)
            if ax and animalReady(a,animal) then
                add({x=math.floor(ax),y=math.floor(ay),z=az,kind="animal",ref=animal})
            end
        end
    end
    if #targets==0 then
        a.lastServiceHour=ageHours()
        if not ongoing then a.active=false end
        local ranch=a.duties.feed or a.duties.waterTrough or a.duties.pet or a.duties.milk or a.duties.eggs
        local reason=ranch and "no_ranch_work_or_supplies" or "no_crop_work"
        print("[TDDUP Farm P3] PLAN no_work reason="..reason
            .." crops="..#(a.crops or {}).." troughs="..#(a.troughs or {})
            .." hutches="..#(a.hutches or {}).." animals="..n(a.animalsFound)
            .." simplified="..tostring(a.simplified))
        if ranch then
            say(npc,"I checked the livestock. Nothing ready nearby, or I need feed, water, or a bucket.")
            farmPairTalk("animal_no_work",5)
        else
            say(npc,"The crops are either watered already or not ready to harvest.")
            farmPairTalk("crop_no_work",5)
        end
        return true,"nothing_needs_tending"
    end
    table.sort(targets,function(p,q)
        return dist2(x,y,z,p.x,p.y,p.z)<dist2(x,y,z,q.x,q.y,q.z)
    end)
    F.runtime.job={npc=npc,assignment=a,command=command,ongoing=ongoing,
        targets=targets,index=1,stage="ready",startedTick=F.runtime.tick,
        skipped=0,ranchAttempted=(a.duties.pet or a.duties.milk or a.duties.eggs or a.duties.feed or a.duties.waterTrough),
        counts={watered=0,harvested=0,troughs=0,fed=0,petted=0,eggs=0,milked=0}}
    movementOwner(npc,true)
    print("[TDDUP Farm P3] PLAN work="..#targets.." water="..summary.water
        .." harvest="..summary.harvest.." troughs="..summary.trough
        .." hutches="..summary.hutch.." animals="..summary.animal
        .." unloaded="..summary.unloaded.." radius="..radius)
    say(npc,"I'll make a round of the farm.")
    return true,"farm_patrol_started"
end
local function stepFarmPatrol()
    local job=F.runtime.job;if not job then return end
    local npc=job.npc;local s=core()
    if s and s.householdTaskActive and s.householdTaskName~="farm" then
        job.assignment.active=false;F.runtime.job=nil
        print("[TDDUP Farm P3] FINISH reason=preempted_by_household_task")
        return
    end
    if not npc or (s and s.npc~=npc) or (s and s.directControlActive) or suspended(npc) then
        return endFarmJob("ownership_changed")
    end
    if job.ongoing and not isStay(npc) then return endFarmJob("stay_cancelled") end
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
    if P and P.findNearestZombie then
        local near,range=guard("farm.threat",function()return P.findNearestZombie(npc,5)end,nil)
        if near and (range==nil or n(range,99)<=5) then return endFarmJob("nearby_threat") end
    end
    local p=job.targets[job.index]
    if not p then
        if job.ongoing and job.assignment.anchor then
            local anchor=job.assignment.anchor
            local ax,ay,az=pos(npc)
            if ax and dist2(ax,ay,az,anchor.x,anchor.y,anchor.z)<=n(F.config.workDistance,2.5)^2 then
                return endFarmJob("completed_returned")
            end
            if job.stage~="return" then
                job.stage="return";job.startedTick=F.runtime.tick
                if not farmPathTo(npc,anchor) then return endFarmJob("return_path_failed") end
                print("[TDDUP Farm P3] RETURN anchor="..anchor.x..","..anchor.y)
                return
            end
            if F.runtime.tick-n(job.startedTick)>n(F.config.pathTimeoutTicks,720) then
                return endFarmJob("return_timeout")
            end
            return
        end
        return endFarmJob("completed")
    end
    if not getWorkLocation(p) then
        job.skipped=job.skipped+1;job.index=job.index+1;job.stage="ready";return
    end
    local x,y,z=pos(npc)
    if not x then return endFarmJob("invalid_position") end
    if dist2(x,y,z,p.x,p.y,p.z)<=n(F.config.workDistance,2.5)^2 then
        local result={watered=0,harvested=0,troughs=0,fed=0,petted=0,eggs=0,milked=0}
        if p.kind=="water" then cropWater(job.assignment,p,result)
        elseif p.kind=="harvest" then cropHarvest(job.assignment,p,npc,result)
        elseif p.kind=="trough" then doTrough(npc,job.assignment,p,result)
        elseif p.kind=="hutch" then doHutch(npc,job.assignment,p,result)
        elseif p.kind=="animal" then doAnimal(npc,job.assignment,p,result) end
        local done=0
        for k,v in pairs(result) do
            done=done+v
            job.counts[k]=n(job.counts[k])+v
            job.assignment.counts=job.assignment.counts or {}
            job.assignment.counts[k]=n(job.assignment.counts[k])+v
        end
        if done==0 then job.skipped=job.skipped+1 end
        job.index=job.index+1;job.stage="ready";return
    end
    if job.stage=="ready" then
        if not farmPathTo(npc,p) then
            job.skipped=job.skipped+1
            print("[TDDUP Farm P3] PATH FAILED kind="..p.kind.." x="..p.x.." y="..p.y)
            job.index=job.index+1
        else job.stage="path";job.startedTick=F.runtime.tick end
        return
    end
    if job.stage=="path" and F.runtime.tick-n(job.startedTick)>n(F.config.pathTimeoutTicks,720) then
        job.skipped=job.skipped+1
        print("[TDDUP Farm P3] PATH TIMEOUT kind="..p.kind.." x="..p.x.." y="..p.y)
        job.index=job.index+1;job.stage="ready"
    end
end
local function ambientFarmDialogue()
    if F.runtime.job then return end
    local npc=actor();local px,py,pz=pos(guard("ambient.player",function()return getPlayer()end,nil))
    local nx,ny,nz=pos(npc)
    if not (nx and px) or dist2(px,py,pz,nx,ny,nz)>10*10 then return end
    local hour=ageHours()
    if hour<n(F.runtime.nextAmbientHour,-99999) then return end
    if #loadedAnimalsNear(npc,9)>0 then
        if farmPairTalk("animal_ambient",4) then F.runtime.nextAmbientHour=hour+4 end
        return
    end
    local sys=cropSystem();if not sys then return end
    -- Sparse sample, not a global 40k plant scan or a continuous OnTick check.
    for dx=-7,7,2 do
        for dy=-7,7,2 do
            local plant=guard("ambient.crop",function()
                return sys:getLuaObjectAt(math.floor(nx+dx),math.floor(ny+dy),nz)
            end,nil)
            if plant then
                if farmPairTalk("crop_ambient",4) then F.runtime.nextAmbientHour=hour+4 end
                return
            end
        end
    end
end

function F.issue(npc, command)
    npc=npc or actor(); command=tostring(command or "")
    if command=="farm_stop" then
        if F.runtime.job then endFarmJob("stopped_by_user") end
        local m=md(npc); if not m or type(m.TDDUPFarmAssignment)~="table" then return false,"no_assignment" end
        m.TDDUPFarmAssignment.active=false
        print("[TDDUP Farm P3] STOP")
        say(npc,"I'll leave the farm chores for now.")
        return true,"stopped"
    end
    local duties=commandDuties[command]
    if not duties then return false,"unknown_farm_command" end
    local s=core(); if not npc or (s and s.npc and s.npc~=npc) then return false,"spouse_unavailable" end
    if s and s.directControlActive then return false,"direct_control_active" end
    if F.runtime.job then endFarmJob("replaced_by_new_command") end
    if s and s.householdTaskActive then return false,"another_household_task_running" end
    if not isSP() then return false,"singleplayer_only_p3" end
    local ongoing=(command=="farm_maintain" or command=="farm_maintain_simple")
    if ongoing and not isStay(npc) then
        say(npc,"Ask me to stay here first, then I'll maintain this farm.")
        return false,"stay_required"
    end
    if suspended(npc) then return false,"spouse_snapshot_active_return_first" end
    local simplified=(command=="farm_maintain_simple" or string.sub(command,-7)=="_simple")
    -- One-shot chores require physical proximity. Stay maintenance records a wider
    -- anchor zone but only live, loaded crops and animals enter patrols.
    local assignmentRange=ongoing and n(F.config.assignmentRadius,200)
        or n(F.config.nearbyWorkRadius,16)
    local ok,why=assign(npc,duties,simplified,assignmentRange)
    if not ok then
        print("[TDDUP Farm P3] ASSIGN FAILED "..tostring(why))
        say(npc,"I can't find a registered farm to tend from here.")
        return false,why
    end
    local a=md(npc).TDDUPFarmAssignment
    -- All live farm chores (including livestock) must physically approach targets.
    -- Pure offscreen mutation / instant one-shot animal interaction is retired.
    return startFarmPatrol(npc,a,command,ongoing)
end
function F.onTick()
    F.runtime.tick=n(F.runtime.tick,0)+1
    if not isSP() then return end
    if F.runtime.job then
        if F.runtime.tick%12==0 then stepFarmPatrol() end
        return
    end
    if F.runtime.tick%n(F.config.ambientEveryTicks,2400)==0 then ambientFarmDialogue() end
    if F.runtime.tick%180~=0 then return end
    local npc=actor();local m=md(npc)
    local a=m and m.TDDUPFarmAssignment or nil
    if not a or a.active~=true then return end
    if not isStay(npc) then
        a.active=false
        print("[TDDUP Farm P3] CANCEL order_no_longer_stay")
        return
    end
    if core() and core().directControlActive then return end
    local hours=ageHours()
    if hours-n(a.lastServiceHour,-99999)<n(F.config.scheduleHours,2) then return end
    local offscreen=suspended(npc)
    -- Keep the previous explicit simplified offscreen simulation, without remote harvesting.
    if offscreen then
        service(npc,a,true)
        return
    end
    startFarmPatrol(npc,a,"farm_maintain_scheduled",true)
end
function F.status()
    local npc=actor();local m=md(npc)
    local a=m and m.TDDUPFarmAssignment or nil
    print("[TDDUP Farm P3] STATUS active="..tostring(a and a.active)
        .." stay="..tostring(isStay(npc)).." suspended="..tostring(suspended(npc))
        .." crops="..tostring(a and a.crops and #a.crops or 0)
        .." troughs="..tostring(a and a.troughs and #a.troughs or 0)
        .." hutches="..tostring(a and a.hutches and #a.hutches or 0)
        .." animalsFound="..tostring(a and a.animalsFound or 0)
        .." lastHour="..tostring(a and a.lastServiceHour)
        .." simple="..tostring(a and a.simplified)
        .." job="..tostring(F.runtime.job and F.runtime.job.command or "none")
        .." counts="..tostring(a and a.counts and a.counts.harvested or 0).." harvested/"
        ..tostring(a and a.counts and a.counts.petted or 0).." petted/"
        ..tostring(a and a.counts and a.counts.eggs or 0).." eggs")
    return a
end
TDDUP_Farm_Status=F.status
if Events and Events.OnTick then Events.OnTick.Add(F.onTick) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function()
    print("[TDDUP Farm P3] LOAD version="..F.VERSION.." radius="..n(F.config.assignmentRadius,200)
        .." SP_only=true movementOwner=householdTaskActive pathing=bounded")
end) end
