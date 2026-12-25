--[[
    Stay With Me: Sim Life - the RV is home too (Project RV Interior).
      * Inside the RV: "This is our RV" makes it her second home. "Go chill" works there,
        and "This is our bed" sets an RV bed, so she lives there too.
      * The house and the RV each keep their own home, beds and "how long we've lived here".
        Walk into the RV and she switches to the RV; walk back into the house and it's the house again.
      * She knows the difference between coming home (you were out together) and just being told to chill.
      * Her home shows on every floor (basement, upstairs) for a few seconds when you open Home on the wheel.
]]
require "StayWithMeChill"

SWMRV = SWMRV or {}
local V = SWMRV
local C = SWMChill
local function log(m) print("[SWMRV] " .. tostring(m)) end

C.RV_NEW = { "Our little home on wheels. I love it.", "The RV? Okay. Cosy. I'm in.", "Home sweet RV." }
C.awayCheck = true   -- homeBack: only real comings-back count

-- what each home keeps for itself
local KEYS = { "SWMHome", "SWMHerBed", "SWMTheirBed", "SWMHomeSince", "SWMHomeVisits", "SWMAway" }

local function md() local p = getPlayer() return p and p:getModData() or nil end
local function bkey(sq)
    local k = nil
    pcall(function()
        local b = sq and sq:getBuilding()
        local d = b and b:getDef()
        if d then k = d:getX() .. "," .. d:getY() end
    end)
    return k
end
local function playerKey() local p = getPlayer() return p and bkey(p:getCurrentSquare()) or nil end

-- ------------------------------------------------------------- which buildings are RV insides
-- the RV mod moves you into its interior: the building you land in is an RV
local function hookRV()
    if not (PRVIR and PRVIR.enterRV) or PRVIR.SWMHooked then return PRVIR ~= nil end
    PRVIR.SWMHooked = true
    local base = PRVIR.enterRV
    PRVIR.enterRV = function(...)
        V.fromKey = playerKey()
        V.pendingUntil = getTimestampMs() + 15000
        return base(...)
    end
    log("hooked the RV mod")
    return true
end
Events.OnGameStart.Add(hookRV)

-- the RV mod's own list of RV rooms (same list RV Keep Alive uses): are we standing in one?
local RVT = nil
pcall(function() RVT = require("RVVehicleTypes") end)
function V.rvRoomAt(x, y, z)
    if not (RVT and RVT.VehicleTypes and ModData) then return nil end
    local found = nil
    pcall(function()
        local data = ModData.getOrCreate("modPROJECTRVInterior")
        for typeKey, def in pairs(RVT.VehicleTypes) do
            local rooms = data[(typeKey == "normal") and "AssignedRooms" or ("AssignedRooms" .. typeKey)]
            if rooms then
                local w, h = def.roomWidth or 2, def.roomHeight or 3
                for _, r in pairs(rooms) do
                    if r and r.x and r.y and r.z and math.floor(z) == r.z
                       and x >= r.x - 2 and x <= r.x + w + 1 and y >= r.y - 2 and y <= r.y + h + 1 then
                        found = typeKey .. ":" .. r.x .. "," .. r.y
                        return
                    end
                end
            end
        end
    end)
    return found
end
local function playerInRV()
    local p = getPlayer() if not p then return false end
    if V.rvRoomAt(p:getX(), p:getY(), p:getZ()) then return true end
    local m = md()
    local key = playerKey()
    return key ~= nil and m and m.SWMRVBuildings ~= nil and m.SWMRVBuildings[key] == true
end
V.playerInRV = playerInRV

-- going in or out of the RV moves you across the map: Stay With Me leaves her behind if she was
-- told to wait (or was chilling). Unless you said "Wait here", she comes with you.
local function hookPull()
    if not (Bridge and Bridge.pullOnTeleport) or Bridge.SWMRVPull then return Bridge ~= nil end
    Bridge.SWMRVPull = true
    local base = Bridge.pullOnTeleport
    Bridge.pullOnTeleport = function(...)
        pcall(function()
            local p, at = getPlayer(), Bridge.redAt
            if not (p and at) then return end
            local dx, dy = p:getX() - at.x, p:getY() - at.y
            if dx * dx + dy * dy < 60 * 60 then return end   -- not a jump
            local wasRV = V.rvRoomAt(at.x, at.y, p:getZ()) ~= nil or V.lastInRV == true
            local nowRV = playerInRV()
            if not (wasRV or nowRV) then return end
            -- chilling at home (house or RV) or told to wait: she stays put and is there when you come back
            if (SWMWaitHold and SWMWaitHold.on) or C.on then
                if Bridge.mode == "follow" then Bridge.setMode("wait") end
                log("RV door: she stays (" .. (C.on and "chilling" or "waiting") .. ")")
                return
            end
            if Bridge.mode ~= "follow" then Bridge.setMode("follow") end
            log("RV door: she comes with you")
        end)
        return base(...)
    end
    return true
end

-- ------------------------------------------------------------- swap house <-> RV
local function switchTo(place)
    local m = md() if not m then return end
    local cur = m.SWMActive or "house"
    if cur == place then return end
    if C.on then pcall(function() C.stop(true) end) end
    m.SWMSlots = m.SWMSlots or {}
    local keep = {}
    for _, k in ipairs(KEYS) do keep[k] = m[k] end
    m.SWMSlots[cur] = keep
    local load = m.SWMSlots[place] or {}
    for _, k in ipairs(KEYS) do m[k] = load[k] end
    m.SWMActive = place
    if m.SWMHome then m.SWMAway = true end   -- you've just come in from outside: it's a real coming home
    C.home = m.SWMHome and { m.SWMHome[1], m.SWMHome[2], m.SWMHome[3] } or nil
    C.floorsFor = nil
    log("now at the " .. place .. (C.home and " (home set)" or " (no home set yet)"))
end

local tick = 0
Events.OnTick.Add(function()
    tick = tick + 1
    if tick % 30 ~= 0 then return end
    local m = md() if not m then return end
    hookRV()
    hookPull()
    local key = playerKey()
    -- just came through the RV door: remember this building as an RV
    if V.pendingUntil then
        if getTimestampMs() > V.pendingUntil then V.pendingUntil = nil
        elseif key and key ~= V.fromKey then
            m.SWMRVBuildings = m.SWMRVBuildings or {}
            m.SWMRVBuildings[key] = true
            V.pendingUntil = nil
            log("RV inside remembered: " .. key)
        end
    end
    local inRV = playerInRV()
    -- just went through the RV door and she got left behind (parked): call her over
    if V.lastInRV ~= nil and V.lastInRV ~= inRV then V.callAt = getTimestampMs() + 2500 end
    if V.callAt and getTimestampMs() > V.callAt then
        V.callAt = nil
        pcall(function()
            if not Bridge.alive() and Bridge.homeParked and not C.on and not (SWMWaitHold and SWMWaitHold.on) then
                Bridge.call()
                log("called her over after the RV door")
            end
        end)
    end
    V.lastInRV = inRV
    C.inRV = inRV
    -- swap only when she's with you (not left chilling back at the house)
    local place = inRV and "rv" or "house"
    if place ~= (m.SWMActive or "house") then
        local near = true
        if C.on then
            pcall(function()
                local b, p = Bridge.body, getPlayer()
                local dx, dy = b:getX() - p:getX(), b:getY() - p:getY()
                near = dx * dx + dy * dy < 30 * 30
            end)
        end
        if near then switchTo(place) end
    end
    -- you were out together: next "go chill" at home is a real coming-back
    if C.home and not C.on and C.atHome and not C.atHome() then m.SWMAway = true end
end)

-- ------------------------------------------------------------- RV info for her wheel
local function rvSlot()
    local m = md() if not m then return nil end
    if (m.SWMActive or "house") == "rv" then return m end
    return m.SWMSlots and m.SWMSlots.rv or nil
end
function V.rvSet() local r = rvSlot() return r ~= nil and r.SWMHome ~= nil end
function V.rvBedSet() local r = rvSlot() return r ~= nil and r.SWMHerBed ~= nil end
function V.houseSet()
    local m = md() if not m then return false end
    if (m.SWMActive or "house") == "house" then return m.SWMHome ~= nil end
    return m.SWMSlots and m.SWMSlots.house and m.SWMSlots.house.SWMHome ~= nil or false
end
-- forget the RV (like moving out of a house), from anywhere
function V.forgetRV()
    local m = md() if not m then return end
    if (m.SWMActive or "house") == "rv" then
        if C.on then pcall(function() C.stop(true) end) end
        for _, k in ipairs(KEYS) do m[k] = nil end
        C.home = nil
    elseif m.SWMSlots then
        m.SWMSlots.rv = nil
    end
    if C.say then C.say(({ "Bye bye, RV.", "Okay. No more RV life.", "Fine, the RV's just a car again." })[1 + ZombRand(3)]) end
    log("RV forgotten")
end

-- ------------------------------------------------------------- show home on every floor
-- (their blue Home box only shows one floor; this shows the floor you're on, for a few seconds)
function V.showHome(secs) V.showUntil = getTimestampMs() + (secs or 10) * 1000 end
Events.OnTick.Add(function()
    if not V.showUntil or getTimestampMs() > V.showUntil then return end
    pcall(function()
        local h = BridgeHome and BridgeHome.get and BridgeHome.get()
        local p = getPlayer()
        if not h or not p then return end
        local z = math.floor(p:getZ())
        if z == h.z then return end   -- their own box covers this floor
        -- only floors that belong to the same house
        local cell = getCell()
        local hb = cell:getGridSquare(h.x + math.floor(h.w / 2), h.y + math.floor(h.h / 2), h.z)
        hb = hb and hb:getBuilding()
        local here = p:getCurrentSquare()
        if not (hb and here and here:getBuilding() == hb) then return end
        addAreaHighlightForPlayer(p:getPlayerNum(), h.x, h.y, h.x + h.w, h.y + h.h, z, 0.2, 0.6, 1.0, 0.35)
    end)
end)

-- ------------------------------------------------------------- loading a save
-- She loads in following you, unless she was chilling at home or you'd told her to wait.
local loadTick, loadDone = 0, false
Events.OnTick.Add(function()
    loadTick = loadTick + 1
    local m = md() if not m then return end
    if loadDone then
        if loadTick % 60 == 0 then m.SWMWaitSaved = (SWMWaitHold and SWMWaitHold.on) == true end
        return
    end
    if loadTick < 300 then return end   -- ~5 s in: her own mod and the chill state are loaded by now
    loadDone = true
    pcall(function()
        if not BridgeData.wants(Bridge.store) then return end   -- you'd sent her away
        if m.SWMWaitSaved then
            if SWMWaitHold then SWMWaitHold.on = true end
            log("loaded: still waiting where you left her")
        elseif C.on then
            log("loaded: still chilling at home")
        elseif not Bridge.alive() then
            Bridge.call()
            log("loaded: called her to you (following)")
        elseif Bridge.mode ~= "follow" then
            Bridge.setMode("follow")
            log("loaded: following you")
        end
    end)
end)

log("ready: RV as a second home, coming home vs chill, home on every floor")
