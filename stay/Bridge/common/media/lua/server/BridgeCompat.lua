BridgeCompat = BridgeCompat or {}
BridgeCompat.wrapped = nil
BridgeCompat.wrappedVariant = nil
BridgeCompat.ticks = 0
BridgeCompat.missingLogged = false

local function log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeCompat] " .. tostring(text)) end end


local function markedOurs(z)
    if z == nil then return false end
    if Bridge ~= nil and Bridge.body == z then return true end
    local ok, marked = pcall(function() return z:getVariableBoolean("NotAloneBody") end)
    if ok and marked == true then return true end
    local md = nil
    pcall(function() if z:hasModData() then md = z:getModData() end end)
    return type(md) == "table" and md.notAloneBody == true
end


local function modActive(id)
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        on = mods ~= nil and (mods:contains(id) or mods:contains("\\" .. id))
    end)
    return on
end

function BridgeCompat.isOurBody(z)
    if markedOurs(z) then return true end
    local ours = false
    if BridgeServer ~= nil and type(BridgeServer.isCompanionBody) == "function" then
        pcall(function() ours = BridgeServer.isCompanionBody(z) end)
    end
    return ours
end

function BridgeCompat.isOurId(pid)
    local ours = false
    if BridgeServer ~= nil and type(BridgeServer.isCompanionId) == "function" then
        pcall(function() ours = BridgeServer.isCompanionId(pid) end)
    end
    if ours then return true end
    if pid ~= nil and Bridge ~= nil and Bridge.body ~= nil then
        pcall(function() ours = Bridge.body:getPersistentOutfitID() == pid end)
    end
    return ours
end

function BridgeCompat.install()
    local pzm = rawget(_G, "PZTheMutants")
    local installed = false

    local fo = pzm ~= nil and pzm.ForeignOwnership or nil
    if fo ~= nil and type(fo.isClaimed) == "function" then
        if fo.isClaimed ~= BridgeCompat.wrapped then
            local original = fo.isClaimed
            local wrapper
            wrapper = function(zombie, outfitName)
                local claimed, owner, reason = original(zombie, outfitName)
                if claimed then return claimed, owner, reason end
                if BridgeCompat.isOurBody(zombie) then return true, "Bridge", "companion-marker" end
                return claimed, owner, reason
            end
            BridgeCompat.wrapped = wrapper
            fo.isClaimed = wrapper
            log("PZTheMutants compat guard installed")
        end
        installed = true
    end

    local identity = pzm ~= nil and pzm.Identity or nil
    if identity ~= nil and type(identity.getPersistentVariant) == "function" then
        if identity.getPersistentVariant ~= BridgeCompat.wrappedVariant then
            local originalVariant = identity.getPersistentVariant
            local wrapperVariant = function(persistentOutfitID)
                if BridgeCompat.isOurId(persistentOutfitID) then return nil end
                return originalVariant(persistentOutfitID)
            end
            BridgeCompat.wrappedVariant = wrapperVariant
            identity.getPersistentVariant = wrapperVariant
            log("PZTheMutants variant guard installed")
        end
        installed = true
    end

    if installed then
        BridgeCompat.missingLogged = false
        return true
    end

    if not BridgeCompat.missingLogged then
        BridgeCompat.missingLogged = true
        log("PZTheMutants gate not found; compat guard will keep retrying")
    end
    return false
end

function BridgeCompat.tick()
    if not modActive("PZTheMutants") then return end
    BridgeCompat.ticks = BridgeCompat.ticks + 1
    if BridgeCompat.ticks > 1 and BridgeCompat.ticks % 60 ~= 0 then return end
    BridgeCompat.install()
end

BridgeCompat.survivorsWanted = nil
BridgeCompat.survivorsTicks = 0
BridgeCompat.survivorsOurs = nil

function BridgeCompat.survivorsInstall()
    if BridgeCompat.survivorsWanted == nil then BridgeCompat.survivorsWanted = modActive("ProjectSurvivors") end
    if not BridgeCompat.survivorsWanted then return false end
    local ps = rawget(_G, "ProjectSurvivors")
    local bodies = type(ps) == "table" and ps.Bodies or nil
    if type(bodies) ~= "table" or type(bodies.isOurs) ~= "function" then return false end
    if bodies.isOurs == BridgeCompat.survivorsOurs then return true end
    local original = bodies.isOurs
    BridgeCompat.survivorsOurs = function(zombie)
        if BridgeCompat.isOurBody(zombie) then return true end
        return original(zombie)
    end
    bodies.isOurs = BridgeCompat.survivorsOurs
    log("ProjectSurvivors compat guard installed (her body is left alone)")
    return true
end

function BridgeCompat.survivorsTick()
    if BridgeCompat.survivorsWanted == nil then BridgeCompat.survivorsWanted = modActive("ProjectSurvivors") end
    if not BridgeCompat.survivorsWanted then return end
    BridgeCompat.survivorsTicks = BridgeCompat.survivorsTicks + 1
    if BridgeCompat.survivorsTicks > 1 and BridgeCompat.survivorsTicks % 60 ~= 0 then return end
    BridgeCompat.survivorsInstall()
end

BridgeCompat.divgadgetsWanted = nil
BridgeCompat.divgadgetsTicks = 0
BridgeCompat.divgadgetsWrapped = nil

function BridgeCompat.divgadgetsInstall()
    if BridgeCompat.divgadgetsWanted == nil then BridgeCompat.divgadgetsWanted = modActive("DivisionGadgets") end
    if not BridgeCompat.divgadgetsWanted then return false end
    local original = rawget(_G, "shdIsFriendly")
    if type(original) ~= "function" then return false end
    if original == BridgeCompat.divgadgetsWrapped then return true end
    local wrapper = function(zombie, owner)
        if BridgeCompat.isOurBody(zombie) then return true end
        return original(zombie, owner)
    end
    BridgeCompat.divgadgetsWrapped = wrapper
    rawset(_G, "shdIsFriendly", wrapper)
    log("Division Gadgets turret guard installed (her body is left alone)")
    return true
end

function BridgeCompat.divgadgetsTick()
    if BridgeCompat.divgadgetsWanted == nil then BridgeCompat.divgadgetsWanted = modActive("DivisionGadgets") end
    if not BridgeCompat.divgadgetsWanted then return end
    BridgeCompat.divgadgetsTicks = BridgeCompat.divgadgetsTicks + 1
    if BridgeCompat.divgadgetsTicks > 1 and BridgeCompat.divgadgetsTicks % 60 ~= 0 then return end
    BridgeCompat.divgadgetsInstall()
end

BridgeCompat.dogsTicks = 0
BridgeCompat.dogsWrapped = nil

function BridgeCompat.dogsInstall()
    local cd = rawget(_G, "CompanionDogs")
    if type(cd) ~= "table" or type(cd.isFriendlyNPC) ~= "function" then return false end
    if cd.isFriendlyNPC == BridgeCompat.dogsWrapped then return true end
    local original = cd.isFriendlyNPC
    local wrapper = function(z)
        local md = nil
        pcall(function() md = z:getModData() end)
        if type(md) == "table" and md.notAloneBody == true then return true end
        return original(z)
    end
    BridgeCompat.dogsWrapped = wrapper
    cd.isFriendlyNPC = wrapper
    log("CompanionDogs compat guard installed (Rin is not a dog target)")
    return true
end

function BridgeCompat.dogsTick()
    BridgeCompat.dogsTicks = BridgeCompat.dogsTicks + 1
    if BridgeCompat.dogsTicks > 1 and BridgeCompat.dogsTicks % 60 ~= 0 then return end
    BridgeCompat.dogsInstall()
end

local SBT_CARDINAL = { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local SBT_ALL = { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

BridgeCompat.sbtTicks = 0
BridgeCompat.sbtWrapped = nil
BridgeCompat.sbtLogged = false
BridgeCompat.sbtMissingLogged = false

function BridgeCompat.sbtInKillZone(sq, cfg)
    local cell = getCell()
    if cell == nil or cfg == nil or sq == nil then return false end
    local offsets = cfg.killCardinalOnly and SBT_CARDINAL or SBT_ALL
    local cx, cy = sq:getX() + 0.5, sq:getY() + 0.5
    local r = cfg.killRadius or 0
    local r2 = r * r
    for i = 1, #offsets do
        local s = cell:getGridSquare(sq:getX() + offsets[i][1],
            sq:getY() + offsets[i][2], sq:getZ())
        if s ~= nil then
            local movers = s:getMovingObjects()
            if movers ~= nil then
                for j = 0, movers:size() - 1 do
                    local z = movers:get(j)
                    if z ~= nil and instanceof(z, "IsoZombie") and not z:isDead() then
                        local dx, dy = z:getX() - cx, z:getY() - cy
                        if dx * dx + dy * dy <= r2 and BridgeCompat.isOurBody(z) then
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

function BridgeCompat.sbtInstall()
    if type(SBT) ~= "table" or type(SBT.config) ~= "table"
            or type(SBT.registerSquare) ~= "function" then
        return false
    end
    if BridgeCompat.sbtWrapped == SBT.registerSquare then return true end

    local original = SBT.registerSquare
    local wrapper = function(sq, loading)
        local kind = original(sq, loading)
        if kind == "spike" and sq ~= nil and BridgeCompat.sbtInKillZone(sq, SBT.config) then
            return "protected"
        end
        return kind
    end

    BridgeCompat.sbtWrapped = wrapper
    SBT.bridgeGuardWrapper = wrapper
    SBT.registerSquare = wrapper

    if not BridgeCompat.sbtLogged then
        BridgeCompat.sbtLogged = true
        log("Spiked Barrel Traps companion guard active")
    end
    return true
end

function BridgeCompat.sbtTick()
    BridgeCompat.sbtTicks = BridgeCompat.sbtTicks + 1
    if BridgeCompat.sbtTicks > 1 and BridgeCompat.sbtTicks % 10 ~= 0 then return end

    if BridgeCompat.sbtInstall() then
        BridgeCompat.sbtMissingLogged = false
        return
    end

    if BridgeCompat.sbtTicks > 300 and modActive("SpikedBarrelTraps")
            and not BridgeCompat.sbtMissingLogged then
        BridgeCompat.sbtMissingLogged = true
        log("SpikedBarrelTraps is active but SBT.registerSquare was not found; trap immunity is off")
    end
end

BridgeCompat.rainingWanted = nil
BridgeCompat.rainingTicks = 0
BridgeCompat.rainingLogged = false

local RAINING_RETRY_EVERY = 30

function BridgeCompat.rainingModActive()
    if BridgeCompat.rainingWanted == nil then BridgeCompat.rainingWanted = modActive("RainingZombies") end
    return BridgeCompat.rainingWanted
end

function BridgeCompat.rainingApply(body)
    if body == nil then return end
    local want = BridgeCompat.rainingModActive()
    local ok, current = pcall(function() return body:getVariableBoolean("ClimbWindow") end)
    if not ok then return end
    if current == want then return end
    if want then
        pcall(function() body:setVariable("ClimbWindow", true) end)
        if not BridgeCompat.rainingLogged then
            BridgeCompat.rainingLogged = true
            log("RainingZombies fall guard active")
        end
    else
        pcall(function() body:clearVariable("ClimbWindow") end)
    end
end

function BridgeCompat.rainingClear(body)
    if body == nil then return end
    pcall(function() body:clearVariable("ClimbWindow") end)
end

local function eachRainingBody()
    local server = rawget(_G, "BridgeServer")
    if type(server) ~= "table" or type(server.bodies) ~= "table" then return end
    for _, body in pairs(server.bodies) do BridgeCompat.rainingApply(body) end
end

function BridgeCompat.rainingTick()
    if not BridgeCompat.rainingModActive() then return end
    BridgeCompat.rainingTicks = BridgeCompat.rainingTicks + 1
    if BridgeCompat.rainingTicks < RAINING_RETRY_EVERY then return end
    BridgeCompat.rainingTicks = 0
    eachRainingBody()
end

function BridgeCompat.rainingStart()
    BridgeCompat.rainingWanted = nil
    BridgeCompat.rainingTicks = 0
    eachRainingBody()
end

BridgeCompat.rvlifeWanted = nil
BridgeCompat.rvlifeTicks = 0
BridgeCompat.rvlifeWrapped = nil

function BridgeCompat.rvlifeInstall()
    if BridgeCompat.rvlifeWanted == nil then BridgeCompat.rvlifeWanted = modActive("RVLife") end
    if not BridgeCompat.rvlifeWanted then return true end
    local rf = rawget(_G, "RVLifeFunction")
    if type(rf) ~= "table" or type(rf.ClearZombiesInZones) ~= "function" then return false end
    if rf.ClearZombiesInZones == BridgeCompat.rvlifeWrapped then return true end
    local original = rf.ClearZombiesInZones
    local wrapper = function()
        if isClient() then return original() end
        local zones = rf.NoZombieZones
        local cell = getCell()
        if type(zones) ~= "table" or cell == nil then return original() end
        local list = cell:getZombieList()
        if list == nil then return original() end
        local companion = false
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and not z:isDead() and BridgeCompat.isOurBody(z) then
                local zx, zy, zz = z:getX(), z:getY(), z:getZ()
                for j = 1, #zones do
                    local zone = zones[j]
                    if zone ~= nil and zz == zone.z and zx >= zone.x1 and zx <= zone.x2
                            and zy >= zone.y1 and zy <= zone.y2 then
                        companion = true
                        break
                    end
                end
                if companion then break end
            end
        end
        if not companion then return original() end
        local removedCount = 0
        for i = list:size() - 1, 0, -1 do
            local zombie = list:get(i)
            if zombie ~= nil and not zombie:isDead() then
                local zx, zy, zz = zombie:getX(), zombie:getY(), zombie:getZ()
                for j = 1, #zones do
                    local zone = zones[j]
                    if zone ~= nil and zz == zone.z and zx >= zone.x1 and zx <= zone.x2
                            and zy >= zone.y1 and zy <= zone.y2 then
                        if not BridgeCompat.isOurBody(zombie) then
                            print("RVLife Cleaner: Eliminando zombi en (" .. zx .. ", " .. zy .. ", " .. zz .. ")")
                            zombie:removeFromWorld()
                            zombie:removeFromSquare()
                            removedCount = removedCount + 1
                        end
                        break
                    end
                end
            end
        end
        if removedCount > 0 then
            print("RVLife Cleaner: Eliminados " .. removedCount .. " zombis en total.")
        else
            print("RVLife Cleaner: No zombis encontrados en zonas definidas.")
        end
    end
    BridgeCompat.rvlifeWrapped = wrapper
    rf.ClearZombiesInZones = wrapper
    log("RV Life zone cleaner guard installed (her body is left alone)")
    return true
end

function BridgeCompat.rvlifeTick()
    if BridgeCompat.rvlifeWanted == nil then BridgeCompat.rvlifeWanted = modActive("RVLife") end
    if not BridgeCompat.rvlifeWanted then return end
    BridgeCompat.rvlifeTicks = BridgeCompat.rvlifeTicks + 1
    if BridgeCompat.rvlifeTicks > 1 and BridgeCompat.rvlifeTicks % 60 ~= 0 then return end
    BridgeCompat.rvlifeInstall()
end

Events.OnTick.Add(function()
    pcall(BridgeCompat.tick)
    pcall(BridgeCompat.survivorsTick)
    pcall(BridgeCompat.divgadgetsTick)
    pcall(BridgeCompat.dogsTick)
    pcall(BridgeCompat.sbtTick)
    pcall(BridgeCompat.rainingTick)
    pcall(BridgeCompat.rvlifeTick)
end)
Events.OnGameStart.Add(function()
    BridgeCompat.ticks = 0
    BridgeCompat.survivorsTicks = 0
    BridgeCompat.divgadgetsTicks = 0
    BridgeCompat.dogsTicks = 0
    BridgeCompat.sbtTicks = 0
    BridgeCompat.rvlifeTicks = 0
    pcall(BridgeCompat.install)
    pcall(BridgeCompat.survivorsInstall)
    pcall(BridgeCompat.divgadgetsInstall)
    pcall(BridgeCompat.dogsInstall)
    pcall(BridgeCompat.sbtInstall)
    pcall(BridgeCompat.rainingStart)
    pcall(BridgeCompat.rvlifeInstall)
end)
Events.OnServerStarted.Add(function()
    BridgeCompat.ticks = 0
    BridgeCompat.survivorsTicks = 0
    BridgeCompat.divgadgetsTicks = 0
    BridgeCompat.dogsTicks = 0
    BridgeCompat.sbtTicks = 0
    BridgeCompat.rvlifeTicks = 0
    pcall(BridgeCompat.install)
    pcall(BridgeCompat.survivorsInstall)
    pcall(BridgeCompat.divgadgetsInstall)
    pcall(BridgeCompat.dogsInstall)
    pcall(BridgeCompat.sbtInstall)
    pcall(BridgeCompat.rainingStart)
    pcall(BridgeCompat.rvlifeInstall)
end)