Bridge = Bridge or {}
local CFG = Bridge.CFG
local log = Bridge.log
local vlog = Bridge.vlog
local warn = Bridge.warn
local split = Bridge.split
local decode = Bridge.decode
local dist2d = Bridge.dist2d
local ownerNearBody = Bridge.ownerNearBody
local tail = Bridge.tail
local isFragment = Bridge.isFragment
local sigOf = Bridge.sigOf
local perfAge = Bridge.perfAge
local bodyCacheOn = Bridge.bodyCacheOn
local zombieBodyVar = Bridge.zombieBodyVar
local zombieOutfitId = Bridge.zombieOutfitId
local aliveUncached = Bridge.aliveUncached
local engineState = Bridge.engineState
local traceState = Bridge.traceState
local handProbe = Bridge.handProbe
local probeT = Bridge.probeT
local probeAdd = Bridge.probeAdd
local setWant = Bridge.setWant
local outfitStore = Bridge.outfitStore
local checkInventoryWarning = Bridge.checkInventoryWarning
local updatePlayerBody = Bridge.updatePlayerBody
local carTick = Bridge.carTick
local driveTick = Bridge.driveTick

function Bridge.setMode(mode)
    if mode == "waitcar" then mode = "wait" end
    if not BridgeData.MODES[mode] then return "unknown mode " .. tostring(mode) end
    local homeAnchor = nil
    if mode == "home" then
        if BridgeHome == nil or type(BridgeHome.anchor) ~= "function" then return "no home" end
        local az = nil
        local hb = Bridge.alive() and Bridge.body or nil
        if hb ~= nil then az = math.floor(hb:getZ()) end
        local ax, ay, awz = BridgeHome.anchor(az)
        if ax == nil then return "no home" end
        homeAnchor = { x = ax, y = ay, z = awz }
    end
    if BridgeHorse ~= nil and type(BridgeHorse.release) == "function" then pcall(BridgeHorse.release, "mode", true) end
    if BridgeTask ~= nil and BridgeTask.active then BridgeTask.cancel("mode") end

    Bridge.newLifePending = nil
    Bridge.mode = mode
    if mode ~= "follow" and mode ~= "wait" then
        Bridge.floorPull = nil
    end
    Bridge.floorMismatchSince = nil
    Bridge.zPrev = nil
    Bridge.xyPrev = nil
    Bridge.follow = (mode == "follow")
    Bridge.target = nil
    BridgeMove.moving = false
    if BridgeRoute ~= nil then BridgeRoute.reset() end
    BridgeFight.guardOnly = (mode ~= "follow")
    if Bridge.alive() then BridgeMove.stopPath(Bridge.body) end
    if Bridge.alive() and BridgeMove.follow ~= nil
            and (BridgeMove.follow.back ~= nil or BridgeMove.backActive) then
        pcall(BridgeMove.backEnd, Bridge.body, BridgeMove.follow, "mode", nil)
    end
    local wx, wy, wz = nil, nil, nil

    local seated = Bridge.pose ~= nil and Bridge.pose.seat == true
    if mode == "follow" then

        if not seated then Bridge.pose = nil end
    elseif mode == "home" and homeAnchor ~= nil then
        wx, wy, wz = homeAnchor.x, homeAnchor.y, homeAnchor.z
        Bridge.pose = nil
    else
        local b = Bridge.alive() and Bridge.body or BridgeData.owner()
        if b ~= nil then wx, wy, wz = b:getX(), b:getY(), b:getZ() end


        pcall(function()
            local c = BridgeMove.seat and BridgeMove.seat.chair
            if seated and c ~= nil then wx, wy = c.ax, c.ay end
        end)
        Bridge.pose = (mode == "rest") and { anim = "Sit" } or nil
    end
    local st = Bridge.store
    if st ~= nil and st.ladder ~= nil and BridgeMove ~= nil and type(BridgeMove.sendLadder) == "function" then
        pcall(BridgeMove.sendLadder, nil)
    end


    local wasLeft = st ~= nil and st.left == true
    if st ~= nil then
        st.mode = mode
        st.waitX, st.waitY, st.waitZ = wx, wy, wz
        st.left = nil
    end
    if BridgeChores ~= nil then
        if mode == "home" and type(BridgeChores.arm) == "function" then
            pcall(BridgeChores.arm)
        elseif type(BridgeChores.disarm) == "function" then
            pcall(BridgeChores.disarm)
        end
    end
    if BridgeCar ~= nil then BridgeCar.leftLocal = nil end
    if Bridge.mp then
        pcall(function()
            local args = { mode = mode }
            if wx ~= nil then args.waitX, args.waitY, args.waitZ = wx, wy, wz else args.clearWait = true end
            if wasLeft then args.left = false end
            sendClientCommand(BridgeData.owner(), "Bridge", "state", args)
        end)
    end
    return "mode=" .. mode
end

function Bridge.setKeep(side)
    if not BridgeData.keepAllowed(side) then return "unknown side " .. tostring(side) end
    local st = Bridge.store
    if st ~= nil then st.keep = side end
    pcall(function() BridgeMove.spotReset() end)
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { keep = side }) end)
    end
    return "keep=" .. side
end

function Bridge.setFar(far)
    far = far == true
    local st = Bridge.store
    if st ~= nil then st.far = far end
    pcall(function() BridgeMove.spotReset() end)
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { far = far }) end)
    end
    return "far=" .. tostring(far)
end

function Bridge.setFollowDist(which, value)
    if which ~= "close" and which ~= "far" then return "unknown follow distance " .. tostring(which) end
    local key = which == "close" and "followCloseDist" or "followFarDist"
    local min = which == "close" and BridgeData.FOLLOW_CLOSE_MIN or BridgeData.FOLLOW_FAR_MIN
    local max = which == "close" and BridgeData.FOLLOW_CLOSE_MAX or BridgeData.FOLLOW_FAR_MAX
    local fallback = which == "close" and BridgeData.DEFAULT_FOLLOW_CLOSE_DIST or BridgeData.DEFAULT_FOLLOW_FAR_DIST
    local v = BridgeData.cleanFollowDist(value, min, max, fallback)
    if Bridge.store ~= nil then Bridge.store[key] = v end
    pcall(function() BridgeMove.spotReset() end)
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { [key] = v }) end)
    end
    log(key .. "=" .. string.format("%.1f", v))
    return key .. "=" .. string.format("%.1f", v)
end

function Bridge.setCombat(mode)
    if not BridgeData.COMBAT_MODES[mode] then return "unknown combat " .. tostring(mode) end
    local st = Bridge.store
    if st ~= nil then st.combat = mode end
    pcall(function() BridgeFight.reset(Bridge.body) end)
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { combat = mode }) end)
    end
    return "combat=" .. mode
end

function Bridge.applyStoredMode()
    local mode = BridgeData.modeOf(Bridge.store)
    Bridge.mode = mode
    Bridge.follow = (mode == "follow")
    BridgeFight.guardOnly = (mode ~= "follow")
    Bridge.pose = (mode == "rest") and { anim = "Sit" } or nil
    if mode == "home" and BridgeChores ~= nil and type(BridgeChores.arm) == "function" then
        pcall(BridgeChores.arm)
    end
end

function Bridge.saveHome(h)
    local clean = BridgeData.cleanHome(h)
    if clean == nil then
        log("home save rejected: bad home")
        return "bad home"
    end
    local st = Bridge.store
    if st ~= nil then st.home = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { home = clean }) end)
    end
    if BridgeHome ~= nil and type(BridgeHome.invalidate) == "function" then BridgeHome.invalidate() end
    log(string.format("home saved %d,%d z%s..z%s %dx%d bld=%s mp=%s", clean.x, clean.y,
        tostring(clean.z1 or clean.z), tostring(clean.z2 or clean.z), clean.w, clean.h,
        tostring(clean.bld), tostring(Bridge.mp == true)))
    return "home set"
end

function Bridge.setHome(rect)
    if type(rect) == "table" then
        log(string.format("home set request %s,%s z%s %sx%s", tostring(rect.x), tostring(rect.y),
            tostring(rect.z), tostring(rect.w), tostring(rect.h)))
    end
    local h = BridgeData.cleanHome(rect)
    if h == nil then
        log("home set rejected: bad home")
        return "bad home"
    end
    local minSide, maxSide = BridgeData.homeLimits()
    if h.w < minSide or h.h < minSide or h.w > maxSide or h.h > maxSide then
        log(string.format("home set rejected: size %dx%d outside %d-%d", h.w, h.h, minSide, maxSide))
        return "bad home"
    end
    if BridgeHome ~= nil and type(BridgeHome.computeRange) == "function" then
        local z1, z2, bld = BridgeHome.computeRange(h)
        if z1 ~= nil then
            h.z1, h.z2, h.bld = z1, z2, bld
        else
            h.z1, h.z2, h.bld = h.z, h.z, nil
            log(string.format("home set: no range for %d,%d z%d, saved as single floor", h.x, h.y, h.z))
        end
    end
    return Bridge.saveHome(h)
end

function Bridge.clearHome()
    local st = Bridge.store
    local prev = st ~= nil and st.home or nil
    if st ~= nil then st.home = nil end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { clearHome = true }) end)
    end
    Bridge.clearCorpseSpot()
    if type(prev) == "table" then
        log(string.format("home cleared %s,%s z%s %sx%s", tostring(prev.x), tostring(prev.y),
            tostring(prev.z), tostring(prev.w), tostring(prev.h)))
    else
        log("home cleared: none set")
    end
    return "home cleared"
end

function Bridge.saveCorpseSpot(spot)
    local clean = BridgeData.cleanCorpseSpot(spot)
    if clean == nil then
        log("corpse spot save rejected: bad spot")
        return "bad spot"
    end
    local st = Bridge.store
    if st ~= nil then st.corpseSpot = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { corpseSpot = clean }) end)
    end
    log(string.format("corpse spot saved %d,%d z%d %dx%d mp=%s", clean.x, clean.y, clean.z,
        clean.w, clean.h, tostring(Bridge.mp == true)))
    return "corpse spot set"
end

function Bridge.clearCorpseSpot()
    local st = Bridge.store
    if st ~= nil then st.corpseSpot = nil end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { clearCorpseSpot = true }) end)
    end
    log("corpse spot cleared")
    return "corpse spot cleared"
end

function Bridge.bedObject()
    local st = Bridge.store
    if st == nil or type(st.bed) ~= "table" then return nil end
    local bed = st.bed
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(bed.x, bed.y, bed.z) end)
    if sq == nil then return nil end
    local found = nil
    pcall(function()
        local objs = sq:getObjects()
        if objs == nil then return end
        local n = objs:size()
        for i = 0, n - 1 do
            local o = objs:get(i)
            if o ~= nil and BridgeTask ~= nil and BridgeTask.layTarget ~= nil
                    and BridgeTask.layTarget(o) == true then
                found = o
                return
            end
        end
    end)
    return found
end

function Bridge.saveBed(t)
    local clean = BridgeData.cleanBed(t)
    if clean == nil then
        log("bed save rejected: bad bed")
        return "bad bed"
    end
    local st = Bridge.store
    if st ~= nil then st.bed = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { bed = clean }) end)
    end
    log(string.format("bed saved %d,%d z%d mp=%s", clean.x, clean.y, clean.z, tostring(Bridge.mp == true)))
    return "bed set"
end

function Bridge.setBed(obj)
    if obj == nil then return false end
    local ok = false
    pcall(function()
        ok = BridgeTask ~= nil and BridgeTask.sitIsRealBed ~= nil and BridgeTask.sitIsRealBed(obj) == true
    end)
    if not ok then return false end
    local sq = nil
    pcall(function() sq = obj:getSquare() end)
    if sq == nil then return false end
    local res = Bridge.saveBed({ x = sq:getX(), y = sq:getY(), z = sq:getZ() })
    return res == "bed set"
end

function Bridge.clearBed()
    local st = Bridge.store
    if st ~= nil then st.bed = nil end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { clearBed = true }) end)
    end
    log("bed cleared")
    return "bed cleared"
end

function Bridge.setName(text)
    local name = BridgeData.cleanName(text)
    if Bridge.store ~= nil then
        if BridgeData.isMale(Bridge.store) then
            Bridge.store.maleName = name
        else
            Bridge.store.name = name
        end
    end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { name = name or "" }) end)
    end
    return "name=" .. tostring(BridgeData.nameOf(Bridge.store))
end

function Bridge.setOption(key, value)
    if BridgeData.OPTIONS[key] == nil then return "no such option: " .. tostring(key) end
    value = value == true
    if Bridge.store ~= nil then Bridge.store[key] = value end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { [key] = value }) end)
    end

    if key == "redKit" and BridgeHeal ~= nil then BridgeHeal.emptySig = nil end
    log("option " .. tostring(key) .. "=" .. tostring(value))
    return tostring(key) .. "=" .. tostring(value)
end

function Bridge.setDoorMode(which, mode)
    if which ~= "follow" and which ~= "work" then return "unknown door setting " .. tostring(which) end
    mode = BridgeData.cleanDoorMode(mode)
    if mode == nil then return "unknown door mode " .. tostring(mode) end
    local key = which == "follow" and "followDoorMode" or "workDoorMode"
    if Bridge.store ~= nil then
        Bridge.store[key] = mode
        if which == "follow" then Bridge.store.followCloseDoors = nil end
    end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { [key] = mode }) end)
    end
    log(key .. "=" .. mode)
    return key .. "=" .. mode
end

function Bridge.setTorchMode(mode)
    mode = BridgeData.cleanTorchMode(mode)
    if mode == nil then return "unknown torch mode " .. tostring(mode) end
    if Bridge.store ~= nil then Bridge.store.torch = mode end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { torch = mode }) end)
    end
    log("torch=" .. mode)
    return "torch=" .. mode
end

function Bridge.setGunUse(mode)
    mode = BridgeData.cleanGunUse(mode)
    if mode == nil then return "unknown gun use " .. tostring(mode) end
    if Bridge.store ~= nil then Bridge.store.gunUse = mode end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { gunUse = mode }) end)
    end
    log("gunUse=" .. mode)
    return "gunUse=" .. mode
end

function Bridge.setAmmoReserve(mode)
    mode = BridgeData.cleanAmmoReserve(mode)
    if mode == nil then return "unknown ammo reserve " .. tostring(mode) end
    if Bridge.store ~= nil then Bridge.store.ammoReserve = mode end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { ammoReserve = mode }) end)
    end
    log("ammoReserve=" .. mode)
    return "ammoReserve=" .. mode
end

function Bridge.setEquipScale(value)
    local scale = BridgeData.cleanEquipScale(value)
    if scale == nil then return "unknown equip scale " .. tostring(value) end
    if Bridge.store ~= nil then Bridge.store.equipScale = scale end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { equipScale = scale }) end)
    end
    if BridgeEquip ~= nil and type(BridgeEquip.applyScale) == "function" then pcall(BridgeEquip.applyScale) end
    log("equipScale=" .. tostring(scale))
    return "equipScale=" .. tostring(scale)
end

function Bridge.setAimSense(value)
    local v = BridgeData.cleanAimSense(value)
    if v == nil then return "unknown aim sense " .. tostring(value) end
    if Bridge.store ~= nil then Bridge.store.aimSense = v end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { aimSense = v }) end)
    end
    log("aimSense=" .. tostring(v))
    return "aimSense=" .. tostring(v)
end

function Bridge.setMenuOrder(list)
    local order = BridgeData.cleanMenuOrder(list)
    if order == nil then return "bad menu order" end
    if Bridge.store ~= nil then Bridge.store.menuOrder = order end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { menuOrder = order }) end)
    end
    log("menuOrder=" .. table.concat(order, ","))
    return "menuOrder=" .. table.concat(order, ",")
end

function Bridge.resetMenuOrder()
    return Bridge.setMenuOrder(BridgeData.MENU_ORDER_IDS)
end

function Bridge.setMenuShown(id, on)
    if type(id) ~= "string" or not BridgeData.MENU_ORDER_SET[id] then return "bad menu item" end
    local hidden = BridgeData.menuHidden(Bridge.store)
    local nextHidden = {}
    for i = 1, #hidden do
        if hidden[i] ~= id then nextHidden[#nextHidden + 1] = hidden[i] end
    end
    if on ~= true then nextHidden[#nextHidden + 1] = id end
    nextHidden = BridgeData.cleanMenuHidden(nextHidden)
    if Bridge.store ~= nil then Bridge.store.menuHidden = nextHidden end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { menuHidden = nextHidden }) end)
    end
    log("menuShown " .. id .. "=" .. tostring(on == true))
    return id .. "=" .. tostring(on == true)
end

function Bridge.setWorkOrder(list)
    local order = BridgeData.cleanWorkOrder(list)
    if order == nil then return "bad work order" end
    if Bridge.store ~= nil then Bridge.store.workOrder = order end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { workOrder = order }) end)
    end
    log("workOrder=" .. table.concat(order, ","))
    return "workOrder=" .. table.concat(order, ",")
end

function Bridge.resetWorkOrder()
    return Bridge.setWorkOrder(BridgeData.WORK_ORDER_IDS)
end

function Bridge.setWorkShown(id, on)
    if type(id) ~= "string" or not BridgeData.WORK_ORDER_SET[id] then return "bad work item" end
    local hidden = BridgeData.workHidden(Bridge.store)
    local nextHidden = {}
    for i = 1, #hidden do
        if hidden[i] ~= id then nextHidden[#nextHidden + 1] = hidden[i] end
    end
    if on ~= true then nextHidden[#nextHidden + 1] = id end
    nextHidden = BridgeData.cleanWorkHidden(nextHidden)
    if Bridge.store ~= nil then Bridge.store.workHidden = nextHidden end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { workHidden = nextHidden }) end)
    end
    log("workShown " .. id .. "=" .. tostring(on == true))
    return id .. "=" .. tostring(on == true)
end

function Bridge.setChore(id, on)
    if type(id) ~= "string" or not BridgeData.CHORE_SET[id] then return "bad chore: " .. tostring(id) end
    local map = BridgeData.choresOf(Bridge.store)
    map[id] = on == true
    local clean = BridgeData.cleanChores(map) or {}
    if Bridge.store ~= nil then Bridge.store.chores = clean end
    if BridgeChores ~= nil and type(BridgeChores.clearStatus) == "function" then
        pcall(BridgeChores.clearStatus)
    end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { chores = clean }) end)
    end
    log("chore " .. id .. "=" .. tostring(on == true))
    return tostring(id) .. "=" .. tostring(on == true)
end

function Bridge.setLightHours(id, which, hour)
    if id ~= "lightsOn" and id ~= "lightsOff" then return "bad light row: " .. tostring(id) end
    if which ~= "from" and which ~= "to" then return "bad light field: " .. tostring(which) end
    local h = tonumber(hour)
    if h == nil or h ~= h then return "bad hour: " .. tostring(hour) end
    local hours = BridgeData.lightHoursOf(Bridge.store)
    local sub = hours[id]
    if sub == nil then sub = { from = 0, to = 0 } end
    sub[which] = math.floor(h)
    local clean = BridgeData.cleanLightHours(hours)
    if clean == nil then return "bad light hours" end
    if Bridge.store ~= nil then Bridge.store.lightHours = clean end
    if BridgeChores ~= nil and type(BridgeChores.clearStatus) == "function" then
        pcall(BridgeChores.clearStatus)
    end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { lightHours = clean }) end)
    end
    log("lightHours " .. id .. "." .. which .. "=" .. tostring(clean[id][which]))
    return id .. "." .. which .. "=" .. tostring(clean[id][which])
end

function Bridge.setLootCat(cat, on)
    if type(cat) ~= "string" or not BridgeData.LOOT_CAT_SET[cat] then
        return "no such loot category: " .. tostring(cat)
    end
    local cats = BridgeData.lootCatsOf(Bridge.store)
    if on == true then cats[cat] = nil else cats[cat] = false end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { lootCats = cats }) end)
    end
    log("lootCat " .. cat .. "=" .. tostring(on == true))
    return tostring(cat) .. "=" .. tostring(on == true)
end

function Bridge.setStoreCat(cat, on)
    if type(cat) ~= "string" or not BridgeData.LOOT_CAT_SET[cat] then
        return "no such storage category: " .. tostring(cat)
    end
    local cats = BridgeData.storeCatsOf(Bridge.store)
    if on == true then cats[cat] = nil else cats[cat] = false end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { storeCats = cats }) end)
    end
    log("storeCat " .. cat .. "=" .. tostring(on == true))
    return tostring(cat) .. "=" .. tostring(on == true)
end

function Bridge.setDoorIgnore(x, y, z, north, ignore, key)
    if Bridge.store == nil then return nil end
    if type(key) ~= "string" or key == "" then
        key = tostring(x) .. "," .. tostring(y) .. "," .. tostring(z) .. (north and "N" or "W")
    end
    local set = Bridge.store.doorIgnore
    if type(set) ~= "table" then set = {} end
    if ignore == true then set[key] = true else set[key] = nil end
    local clean = BridgeData.cleanDoorIgnore(set) or {}
    Bridge.store.doorIgnore = clean
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { doorIgnore = clean }) end)
    end
    log("doorIgnore " .. key .. "=" .. tostring(ignore == true))
    return key
end

function Bridge.setLootOption(key, value)
    if key ~= "lootCorpses" and key ~= "lootVehicles" then
        return "no such loot option: " .. tostring(key)
    end
    value = value == true
    if Bridge.store ~= nil then Bridge.store[key] = value end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { [key] = value }) end)
    end
    log("lootOption " .. tostring(key) .. "=" .. tostring(value))
    return tostring(key) .. "=" .. tostring(value)
end

function Bridge.setLootMaxWeight(value)
    local v = BridgeData.cleanLootMaxWeight(value)
    if Bridge.store ~= nil then Bridge.store.lootMaxWeight = v end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { lootMaxWeight = v }) end)
    end
    log("lootMaxWeight=" .. tostring(v))
    return "lootMaxWeight=" .. tostring(v)
end

function Bridge.setHutchFertCap(value)
    local v = BridgeData.cleanHutchFertCap(value)
    if v == nil then return "bad hutch egg cap" end
    if Bridge.store ~= nil then Bridge.store.hutchFertCap = v end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { hutchFertCap = v }) end)
    end
    log("hutchFertCap=" .. tostring(v))
    return "hutchFertCap=" .. tostring(v)
end

function Bridge.setHair(style)
    local hair = BridgeData.cleanHair(style)
    if hair == nil then return "bad hair: " .. tostring(style) end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).hair = hair end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { hair = hair }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("hair=" .. hair)
    return "hair=" .. hair
end

function Bridge.setBeard(name)
    local beard = BridgeData.cleanBeard(name)
    if beard == nil then return "bad beard: " .. tostring(name) end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).beard = beard end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { beard = beard }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("beard=" .. tostring(beard))
    return "beard=" .. tostring(beard)
end

function Bridge.setBeardColor(r, g, b)
    local color = BridgeData.cleanHairColor({ r = r, g = g, b = b })
    if color == nil then return "bad beard color" end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).beardColor = color end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state",
            { beardColor = { r = color.r, g = color.g, b = color.b } }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log(string.format("beardColor=%.2f,%.2f,%.2f", color.r, color.g, color.b))
    return "beardColor"
end

function Bridge.setSkin(name)
    local gender = BridgeData.genderOf(Bridge.store)
    local skin = BridgeData.cleanSkinFor(name, gender)
    if skin == nil then return "bad skin: " .. tostring(name) end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).skin = skin end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { skin = skin }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("skin=" .. skin)
    return "skin=" .. skin
end

function Bridge.setAnimSet(id)
    local clean = BridgeData.cleanAnimSet(id) or "default"
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).animSet = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { animSet = clean }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("animSet=" .. clean)
    return "animSet=" .. clean
end

function Bridge.setHairColor(r, g, b)
    local color = BridgeData.cleanHairColor({ r = r, g = g, b = b })
    if color == nil then return "bad hair color" end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).hairColor = color end
    if Bridge.mp then
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "state",
                { hairColor = { r = color.r, g = color.g, b = color.b } })
        end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log(string.format("hairColor=%.2f,%.2f,%.2f", color.r, color.g, color.b))
    return "hairColor"
end

function Bridge.setFace(name)
    local face = BridgeData.cleanFace(name, BridgeData.genderOf(Bridge.store))
    if BridgeInventory ~= nil and BridgeInventory.dbg ~= nil then
        BridgeInventory.dbg("setFace " .. tostring(name) .. " -> " .. tostring(face) ..
            " alive=" .. tostring(Bridge.alive()) .. " kind=" .. tostring(Bridge.kind))
    end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).face = face end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { face = face or "" }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("face=" .. tostring(face))
    return "face=" .. tostring(face)
end

function Bridge.setDetails(list)
    local details = BridgeData.cleanDetails(list, BridgeData.genderOf(Bridge.store))
    if details == nil then return "bad details" end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).details = details end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { details = details }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("details=" .. tostring(#details))
    return "details=" .. tostring(#details)
end

function Bridge.setMuscle(level)
    local m = tonumber(level)
    if m == nil or m ~= m then return "bad muscle" end
    m = math.floor(m)
    if m < 0 then m = 0 end
    if m > BridgeData.MUSCLE_MAX then m = BridgeData.MUSCLE_MAX end
    if BridgeInventory ~= nil and BridgeInventory.dbg ~= nil then
        BridgeInventory.dbg("setMuscle " .. tostring(m) .. " alive=" .. tostring(Bridge.alive()) .. " kind=" .. tostring(Bridge.kind))
    end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).muscle = m end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { muscle = m }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("muscle=" .. tostring(m))
    return "muscle=" .. tostring(m)
end

function Bridge.setVsmBody(profile)
    local clean = nil
    if BridgeSizeMatterCompat ~= nil and type(BridgeSizeMatterCompat.cleanProfile) == "function" then
        clean = BridgeSizeMatterCompat.cleanProfile(profile)
    end
    if clean == nil then return "bad size" end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).vsmBody = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { vsmBody = clean }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log(string.format("vsmBody height=%d shape=%d muscle=%d", clean.height, clean.shape, clean.muscle))
    return string.format("size height=%d shape=%d muscle=%d", clean.height, clean.shape, clean.muscle)
end

function Bridge.setRbsShape(weight, height)
    if Bridge.store == nil then return "no store" end
    local compat = BridgeRealBodyShapeCompat
    local w = nil
    local h = nil
    if compat ~= nil then
        if type(compat.cleanWeight) == "function" then w = compat.cleanWeight(weight) end
        if type(compat.cleanHeight) == "function" then h = compat.cleanHeight(height) end
    end
    local app = BridgeData.appearanceOf(Bridge.store)
    app.rbsWeight = w
    app.rbsHeight = h
    if Bridge.mp then
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "state", {
                rbsWeight = w or 0,
                rbsHeight = h or 0,
            })
        end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    if type(BridgeAppearance) == "table" and type(BridgeAppearance.refreshPreview) == "function" then
        pcall(BridgeAppearance.refreshPreview)
        if type(BridgeAppearance.schedulePreviewRefresh) == "function" then
            pcall(BridgeAppearance.schedulePreviewRefresh)
        end
    end
    log(string.format("rbs weight=%s height=%s", tostring(w), tostring(h)))
    return string.format("rbs weight=%s height=%s", tostring(w), tostring(h))
end

function Bridge.setMakeup(list)
    local makeup = BridgeData.cleanMakeup(list)
    if makeup == nil then return "bad makeup" end
    if BridgeInventory ~= nil and BridgeInventory.dbg ~= nil then
        BridgeInventory.dbg("setMakeup n=" .. tostring(#makeup) .. " alive=" .. tostring(Bridge.alive()) .. " kind=" .. tostring(Bridge.kind))
    end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).makeup = makeup end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { makeup = makeup }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("makeup=" .. tostring(#makeup))
    return "makeup=" .. tostring(#makeup)
end

function Bridge.setVoice(voice)
    local gender = BridgeData.genderOf(Bridge.store)
    local clean = BridgeData.cleanVoice(voice, gender)
    if clean == nil then return "bad voice" end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).voice = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { voice = clean }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" and BridgeVoice ~= nil and type(BridgeVoice.applyStyle) == "function" then
        pcall(BridgeVoice.applyStyle, Bridge.body, clean)
    end
    log(string.format("voice name=%s prefix=%s type=%d pitch=%d", clean.name, clean.prefix, clean.type, clean.pitch))
    return string.format("voice %s type=%d pitch=%d", tostring(clean.prefix), clean.type, clean.pitch)
end

function Bridge.setGender(gender)
    gender = BridgeData.cleanGender(gender)
    local st = Bridge.store
    if st == nil then return "no store" end
    if BridgeData.genderOf(st) == gender then
        Bridge.genderPending = nil
        return "gender=" .. gender
    end

    Bridge.genderPending = nil
    Bridge.rebuildSnap = nil
    local wasAlive = Bridge.alive()
    local canSnap = wasAlive and Bridge.kind == "zombie"

    local mode, reason, wait = Bridge.genderGate()
    if mode == "defer" then
        Bridge.genderPending = { gender = gender, at = Bridge.time or 0 }
        Bridge.genderNotice(Bridge.genderGateMessage(mode, reason, wait), 300)
        log("gender deferred: " .. tostring(reason))
        return "gender deferred: " .. tostring(reason)
    elseif mode == "block" then
        Bridge.genderNotice(Bridge.genderGateMessage(mode, reason, wait), 300)
        log("gender blocked: " .. tostring(reason))
        return "gender blocked: " .. tostring(reason)
    end

    local fresh = false
    local snap = nil

    if canSnap then
        local saved, why = Bridge.saveOutfitForRebuild()
        if not saved then
            Bridge.genderNotice(Bridge.genderSnapshotMessage(why), 300)
            log("gender blocked: " .. tostring(why))
            return "gender blocked: " .. tostring(why)
        end
        snap = Bridge.rebuildSnap
    else
        local canReset = false
        pcall(function()
            canReset = st.outfitGiven ~= true and st.items == nil
        end)
        if canReset then pcall(function() fresh = BridgeData.untouched(st) end) end
    end

    st.gender = gender
    if not Bridge.mp then
        st.genderAt = os.time()
    end
    Bridge.genderCooldownUntil = os.time() + Bridge.GENDER_SWAP_COOLDOWN
    Bridge.genderNotice(nil, 0)


    if BridgeAppearance ~= nil and type(BridgeAppearance.close) == "function" then
        pcall(BridgeAppearance.close)
    end


    BridgeData.appearanceOf(st)


    if Bridge.mp then
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "state",
                { gender = gender, resetOutfit = fresh or nil, items = snap })
        end)
    end
    Bridge.dressFresh = fresh or nil

    if wasAlive then
        setWant(true)
        Bridge.setMode("follow")

        Bridge.parked = false
        pcall(function() Bridge.despawn(true) end)
        Bridge.genderRespawnAt = Bridge.time + 30
    end
    if fresh then

        st.items, st.saved, st.outfitGiven = nil, nil, nil
    end
    log("gender=" .. gender .. " alive=" .. tostring(wasAlive) .. " fresh=" .. tostring(fresh))
    return "gender=" .. gender
end

function Bridge.pickStartGender()
    local st = Bridge.store
    local status = nil
    if not Bridge.mp and st ~= nil and BridgePregame ~= nil
        and type(BridgePregame.consumeInto) == "function" then
        local okPre, res = pcall(BridgePregame.consumeInto, st)
        if okPre then status = res end
    end
    if st == nil or not Bridge.gotData then return false end
    if (status == "wait" or status == "retry" or status == "invalid")
        and BridgePregame ~= nil and type(BridgePregame.shouldWait) == "function"
        and BridgePregame.shouldWait(st) then
        return false
    end
    if not BridgeData.neverSpawned(st) then return false end
    local owner = BridgeData.owner()
    if owner == nil then return false end
    local fem = nil
    pcall(function() fem = owner:isFemale() end)
    if fem == nil then return false end
    local g = fem and "male" or "female"
    st.gender = g
    if Bridge.mp then
        pcall(function() sendClientCommand(owner, "Bridge", "state", { gender = g }) end)
    end
    log("start gender: " .. g)
    return true
end

function Bridge.setPose(anim, seconds)
    if anim == nil then
        Bridge.pose = nil
        return "pose=none"
    end
    Bridge.pose = { anim = anim, untilTick = seconds and (Bridge.time + seconds * 60) or nil }
    if Bridge.alive() then
        BridgeMove.stopPath(Bridge.body)
        pcall(function() Bridge.body:setBumpType(anim) end)
    end
    return "pose=" .. anim .. (seconds and (" for " .. tostring(seconds) .. "s") or "")
end
