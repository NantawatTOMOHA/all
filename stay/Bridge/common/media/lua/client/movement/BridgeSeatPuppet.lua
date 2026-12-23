BridgeSeatPuppet = BridgeSeatPuppet or {}
local S = BridgeSeatPuppet

S.VAR = "SWMSeatPuppet"
S.RETRY_TICKS = 120
S.MAX_TRIES = 3
S.FINE = 0.02
S.COARSE = 0.10
S.LIMIT = 1.00
S.SWEEP_TICKS = 18000
S.IS_CACHE_TICKS = 60
S.SWEEP_CACHE_TICKS = 240
S.ENABLED_CACHE_TICKS = 30
S.KEY_NAME = "Companion Seat Puppet"
S.KEY_SECTION = "[Companion]"
S.DEFAULT_KEY = (Keyboard and Keyboard.KEY_F7) or 0

S.p = nil
S.voiceTicks = 0
S.car = nil
S.seat = nil
S.snap = nil
S.retryAt = nil
S.losses = 0
S.offForEntry = false
S.playerSeat = nil
S.playerPrevSeat = nil
S.swap = false
S.sweepUntil = nil
S.sweepQueue = {}
S.sweepCount = 0
S.corpseUntil = nil
S.corpseX = nil
S.corpseY = nil
S.corpseZ = nil
S.isCache = setmetatable({}, { __mode = "k" })
S.sweepCache = setmetatable({}, { __mode = "k" })
S.offsetCache = setmetatable({}, { __mode = "k" })
S.seatCache = setmetatable({}, { __mode = "k" })
S.enabledCache = nil
S.strippedCache = nil
S.treatAnim = nil
S.treatApplied = nil
S.TREAT_FALLBACK = {
    TreatHigh = "BandageHead",
    TreatMid = "BandageUpperBody",
    TreatLow = "BandageLowerBody",
}

local function log(text)
    if BridgeLog ~= nil and BridgeLog.on() then print("[SeatPuppet] " .. tostring(text)) end
end

local function store(create)
    local md = nil
    pcall(function() md = BridgeData.world() end)
    if type(md) ~= "table" then return nil end
    local st = md.seatPuppet
    if type(st) ~= "table" then
        if create ~= true then return nil end
        st = { off = {}, ids = {}, on = false }
        md.seatPuppet = st
        return st
    end
    if create == true then
        if type(st.off) ~= "table" then st.off = {} end
        if type(st.ids) ~= "table" then st.ids = {} end
    end
    return st
end

local function viewpointDefaultOn()
    if getActivatedMods == nil then return false end
    local okMods, mods = pcall(getActivatedMods)
    if not okMods or mods == nil then return false end
    local okContains, on = pcall(function() return mods:contains("Viewpoint") == true end)
    return okContains and on == true
end

local function currentStore()
    local st = store(false)
    if st == nil and viewpointDefaultOn() then
        st = store(true)
        if st ~= nil then st.on = true end
    end
    return st
end

local function pidOf(z)
    local id = nil
    pcall(function() id = z:getPersistentOutfitID() end)
    if id == nil then return nil end
    local s = tostring(id)
    if s == "" or s == "0" or s == "-1" then return nil end
    return s
end

local function clamp(v)
    v = tonumber(v) or 0
    if v > S.LIMIT then return S.LIMIT end
    if v < -S.LIMIT then return -S.LIMIT end
    return v
end

local function round2(v)
    v = tonumber(v) or 0
    if v >= 0 then return math.floor(v * 100 + 0.5) / 100 end
    return math.ceil(v * 100 - 0.5) / 100
end

function S.enabled()
    if Bridge ~= nil and Bridge.mp then return false end
    local now = (Bridge ~= nil and Bridge.time) or 0
    local c = S.enabledCache
    if c ~= nil and now - c.tick < S.ENABLED_CACHE_TICKS then return c.value end
    local st = currentStore()
    local value = st ~= nil and st.on == true
    S.enabledCache = { tick = now, value = value }
    return value
end

function S.toggle()
    if Bridge ~= nil and Bridge.mp then return false end
    local st = currentStore()
    if st == nil then
        st = store(true)
        if st == nil then return false end
    end
    st.on = not st.on
    S.enabledCache = nil
    if st.on then
        if BridgeCar ~= nil and BridgeCar.state == "inside" and BridgeCar.car ~= nil then
            S.show(BridgeCar.car)
        end
    elseif S.p ~= nil then
        S.hide("toggle")
    end
    return st.on == true
end

function S.is(z)
    if z == nil then return false end
    if S.p == nil then return false end
    if z == S.p then return true end
    local now = (Bridge ~= nil and Bridge.time) or 0
    local c = S.isCache[z]
    if c ~= nil and now - c.tick < S.IS_CACHE_TICKS then return c.value end
    local v = false
    pcall(function() v = z:getVariableBoolean(S.VAR) == true end)
    S.isCache[z] = { tick = now, value = v }
    return v
end

function S.isCorpse(c)
    if c == nil then return false end
    local v = false
    pcall(function() v = c:hasModData() and c:getModData().swmSeatPuppet == true end)
    return v
end

function S.modelOf(car)
    local name = nil
    pcall(function()
        local script = car:getScript()
        if script == nil then return end
        local model = script:getModel()
        if model ~= nil then name = model:getFile() end
        if name == nil or name == "" then name = script:getFullName() end
        if name == nil or name == "" then name = script:getName() end
    end)
    if name == nil or name == "" then name = "unknown" end
    return tostring(name)
end

function S.offsetKey(car, seat)
    return S.modelOf(car) .. "|" .. tostring(seat)
end

function S.offset(car, seat)
    if car ~= nil and seat ~= nil then
        local bySeat = S.offsetCache[car]
        if bySeat ~= nil then
            local hit = bySeat[seat]
            if hit ~= nil then return { u = hit.u, r = hit.r, f = hit.f } end
        end
    end
    local st = store(false)
    local rec = nil
    if st ~= nil and type(st.off) == "table" then rec = st.off[S.offsetKey(car, seat)] end
    local out
    if type(rec) ~= "table" then
        out = { u = 0, r = 0, f = 0 }
    else
        out = { u = tonumber(rec.u) or 0, r = tonumber(rec.r) or 0, f = tonumber(rec.f) or 0 }
    end
    if car ~= nil and seat ~= nil then
        local bySeat = S.offsetCache[car]
        if bySeat == nil then bySeat = {}; S.offsetCache[car] = bySeat end
        bySeat[seat] = out
    end
    return { u = out.u, r = out.r, f = out.f }
end

function S.setOffset(car, seat, t)
    if car == nil or seat == nil then return end
    local st = store(true)
    if st == nil then return end
    local key = S.offsetKey(car, seat)
    local u = clamp(t and t.u)
    local r = clamp(t and t.r)
    local f = clamp(t and t.f)
    if u == 0 and r == 0 and f == 0 then
        st.off[key] = nil
    else
        st.off[key] = { u = u, r = r, f = f }
    end
    S.offsetCache[car] = nil
end

function S.nudge(car, seat, du, dr, df)
    local a = S.offset(car, seat)
    local u = round2(a.u + (tonumber(du) or 0))
    local r = round2(a.r + (tonumber(dr) or 0))
    local f = round2(a.f + (tonumber(df) or 0))
    S.setOffset(car, seat, { u = u, r = r, f = f })
    if S.p ~= nil and S.car == car and S.seat == seat then S.reposition() end
end

local function capture()
    local snap = (Bridge ~= nil) and Bridge.rebuildSnap or nil
    if (snap == nil or snap == "") and Bridge ~= nil and Bridge.body ~= nil
            and type(Bridge.liveOutfitSnapshot) == "function" then
        local ok, fresh = pcall(Bridge.liveOutfitSnapshot)
        if ok and type(fresh) == "string" and fresh ~= "" then snap = fresh end
    end
    if snap ~= nil and snap ~= "" then
        S.snap = snap
        return
    end
    local st = Bridge ~= nil and Bridge.store or nil
    if S.snap == nil and st ~= nil and type(st.items) == "string" and st.items ~= "" then
        S.snap = st.items
    end
end

local function seatFree(car, seat)
    if car == nil or seat == nil then return false end
    local pos = nil
    pcall(function() pos = car:getPassengerPosition(seat, "inside") end)
    if pos == nil then return false end
    local who = nil
    pcall(function() who = car:getCharacter(seat) end)
    if who ~= nil then return false end
    local holding = false
    pcall(function() holding = car:isSeatHoldingItems(seat) == true end)
    return not holding
end

local function freeSeat(car, avoid)
    local max = 0
    pcall(function() max = car:getMaxPassengers() end)
    for i = 1, max - 1 do
        if i ~= avoid and seatFree(car, i) then return i end
    end
    if 0 ~= avoid and seatFree(car, 0) then return 0 end
    return nil
end

local function targetSeat(car, red)
    local his = S.playerSeat
    if his == -1 then his = nil end
    local want = (BridgeCar ~= nil) and BridgeCar.seat or nil
    local lap = (BridgeCar ~= nil) and BridgeCar.lap == true or false
    if want == nil or lap then
        S.swap = false
        return freeSeat(car, his)
    end
    local taken = false
    if red ~= nil then pcall(function() taken = car:getCharacter(want) == red end) end
    if taken then
        S.swap = true
        local prev = S.playerPrevSeat
        if prev ~= nil and prev ~= 0 and prev ~= want and seatFree(car, prev) then return prev end
        return freeSeat(car, his)
    end
    S.swap = false
    if seatFree(car, want) then return want end
    return freeSeat(car, his)
end

local function seatPos(car, seat)
    local c = nil
    if car ~= nil and seat ~= nil then
        local bySeat = S.seatCache[car]
        if bySeat ~= nil then c = bySeat[seat] end
    end
    if c == nil then
        local pos = nil
        pcall(function() pos = car:getPassengerPosition(seat, "inside") end)
        if pos == nil then return nil end
        local o = nil
        pcall(function() o = pos:getOffset() end)
        if o == nil then return nil end
        local mx, my, mz = 0, 0, 0
        pcall(function()
            local model = car:getScript():getModel()
            if model ~= nil then
                local mo = model:getOffset()
                if mo ~= nil then mx, my, mz = mo:x(), mo:y(), mo:z() end
            end
        end)
        c = { ox = o:x(), oy = o:y(), oz = o:z(), mx = mx, my = my, mz = mz }
        if car ~= nil and seat ~= nil then
            local bySeat = S.seatCache[car]
            if bySeat == nil then bySeat = {}; S.seatCache[car] = bySeat end
            bySeat[seat] = c
        end
    end
    local a = S.offset(car, seat)
    local h = (c.oy + c.my + a.u) / 2.44949
    local v = nil
    pcall(function()
        v = car:getWorldPos(c.ox + c.mx - a.r, h, c.oz + c.mz + a.f, Vector3f.new())
    end)
    if v == nil then return nil end
    S.lastX, S.lastY, S.lastZ, S.lastH = v:x(), v:y(), v:z(), h
    return v:x(), v:y(), v:z()
end

local function stripped(encoded)
    if encoded == nil or encoded == "" then return nil end
    if S.strippedCache ~= nil and S.strippedCache.src == encoded then return S.strippedCache.out end
    if BridgeInventory == nil then return nil end
    local ok, list = pcall(BridgeInventory.decode, encoded)
    if not ok or type(list) ~= "table" then return nil end
    for _, rec in ipairs(list) do
        if type(rec) == "table" then
            rec.h = nil
            rec.as = nil
        end
    end
    local ok2, enc = pcall(BridgeInventory.encode, list)
    if ok2 and type(enc) == "string" and enc ~= "" then
        S.strippedCache = { src = encoded, out = enc }
        return enc
    end
    return nil
end

local function keepInert(p)
    if p == nil then return end
    pcall(function() p:setReanimatedForGrappleOnly(true) end)
    if BridgeVoice ~= nil and type(BridgeVoice.applyPrefix) == "function" then
        pcall(BridgeVoice.applyPrefix, p)
    end
    S.voiceTicks = (S.voiceTicks or 0) + 1
    if S.voiceTicks >= 10 then
        S.voiceTicks = 0
        if BridgeVoice ~= nil and type(BridgeVoice.suppress) == "function" then
            pcall(BridgeVoice.suppress, p)
        end
    end
end

local function place(car, seat)
    local p = S.p
    if p == nil then return end
    local x, y, z = seatPos(car, seat)
    if x == nil then return end
    pcall(function()
        p:setX(x)
        p:setY(y)
        p:setZ(z)
        p:setLastX(x)
        p:setLastY(y)
        p:setLastZ(z)
        p:setNextX(x)
        p:setNextY(y)
        p:setCurrentSquareFromPosition()
    end)
    local fx, fy = nil, nil
    pcall(function()
        local f = car:getForwardVector(Vector3f.new())
        fx, fy = f:x(), f:z()
    end)
    if fx ~= nil then pcall(function() p:setTargetAndCurrentDirection(fx, fy) end) end
    pcall(function() p:setbClimbing(true) end)
    pcall(function() p:setCollidable(false) end)
    pcall(function() p:setTarget(nil) end)
    pcall(function() p:setCanWalk(true) end)
    pcall(function() p:setCrawler(false) end)
    pcall(function() p:setKnockedDown(false) end)
    pcall(function() p:setOnFloor(false) end)
    pcall(function() p:setFallOnFront(false) end)
    pcall(function() p:setInvulnerable(true) end)
    local shoot = true
    pcall(function() shoot = p:isShootable() == true end)
    if shoot then pcall(function() p:setShootable(false) end) end
end

function S.reposition()
    if S.p == nil or S.car == nil or S.seat == nil then return end
    place(S.car, S.seat)
end

local function rgb(c)
    if c == nil then return nil end
    return { c:getRedFloat(), c:getGreenFloat(), c:getBlueFloat() }
end

local function color(t)
    if type(t) ~= "table" then return nil end
    return ImmutableColor.new(t[1], t[2], t[3], 1)
end

local function captureVisual(iv)
    if iv == nil then return nil end
    local rec = {}
    pcall(function() rec.type = iv:getItemType() end)
    pcall(function() rec.name = iv:getClothingItemName() end)
    pcall(function() rec.alt = iv:getAlternateModelName() end)
    pcall(function() rec.tint = rgb(iv:getTint()) end)
    pcall(function() rec.hue = iv:getHue() end)
    pcall(function() rec.base = iv:getBaseTexture() end)
    pcall(function() rec.choice = iv:getTextureChoice() end)
    pcall(function() rec.decal = iv:getDecal(iv:getClothingItem()) end)
    return rec
end

local function captureLook(body)
    if body == nil then return nil end
    local hv = body:getHumanVisual()
    if hv == nil then return nil end
    local look = { female = body:isFemale(), body = {}, items = {} }
    pcall(function() look.skin = hv:getSkinTexture() end)
    pcall(function() look.skinColor = rgb(hv:getSkinColor()) end)
    pcall(function() look.hair = hv:getHairModel() end)
    pcall(function() look.hairColor = rgb(hv:getHairColor()) end)
    pcall(function() look.beard = hv:getBeardModel() end)
    pcall(function() look.beardColor = rgb(hv:getBeardColor()) end)
    pcall(function() look.bodyHair = hv:getBodyHairIndex() end)
    pcall(function()
        local bv = hv:getBodyVisuals()
        for i = 0, bv:size() - 1 do
            local rec = captureVisual(bv:get(i))
            if rec ~= nil and rec.type ~= nil then look.body[#look.body + 1] = rec end
        end
    end)
    pcall(function()
        local visuals = body:getItemVisuals()
        for i = 0, visuals:size() - 1 do
            local rec = captureVisual(visuals:get(i))
            if rec ~= nil and rec.type ~= nil then look.items[#look.items + 1] = rec end
        end
    end)
    log("look capture body=" .. tostring(#look.body) .. " items=" .. tostring(#look.items))
    return look
end

local function applyVisual(iv, rec)
    if iv == nil or type(rec) ~= "table" then return end
    if rec.name then pcall(function() iv:setClothingItemName(rec.name) end) end
    if rec.alt then pcall(function() iv:setAlternateModelName(rec.alt) end) end
    if rec.tint then pcall(function() iv:setTint(color(rec.tint)) end) end
    if rec.hue then pcall(function() iv:setHue(rec.hue) end) end
    if rec.base then pcall(function() iv:setBaseTexture(rec.base) end) end
    if rec.choice then pcall(function() iv:setTextureChoice(rec.choice) end) end
    if rec.decal then pcall(function() iv:setDecal(rec.decal) end) end
end

local function dressLook(z, look)
    if z == nil or type(look) ~= "table" then return false end
    pcall(function() z:setFemaleEtc(look.female == true) end)
    local hv = z:getHumanVisual()
    if hv == nil then return false end
    pcall(function() hv:removeBlood() end)
    pcall(function() hv:removeDirt() end)
    if look.skin then pcall(function() hv:setSkinTextureName(look.skin) end) end
    if look.skinColor then pcall(function() hv:setSkinColor(color(look.skinColor)) end) end
    if look.hair then pcall(function() hv:setHairModel(look.hair) end) end
    if look.hairColor then pcall(function() hv:setHairColor(color(look.hairColor)) end) end
    if look.beard then pcall(function() hv:setBeardModel(look.beard) end) end
    if look.beardColor then pcall(function() hv:setBeardColor(color(look.beardColor)) end) end
    if look.bodyHair then pcall(function() hv:setBodyHairIndex(look.bodyHair) end) end
    pcall(function()
        hv:getBodyVisuals():clear()
        for _, rec in ipairs(look.body or {}) do
            local iv = hv:addBodyVisualFromItemType(rec.type)
            if iv ~= nil then applyVisual(iv, rec) end
        end
    end)
    local visuals = z:getItemVisuals()
    visuals:clear()
    for _, rec in ipairs(look.items or {}) do
        pcall(function()
            local iv = ItemVisual.new()
            iv:setItemType(rec.type)
            applyVisual(iv, rec)
            visuals:add(iv)
        end)
    end
    pcall(function() z:resetModelNextFrame() end)
    local bn, vn = 0, 0
    pcall(function() bn = hv:getBodyVisuals():size() end)
    pcall(function() vn = visuals:size() end)
    log("look dress body=" .. tostring(bn) .. " items=" .. tostring(vn))
    return true
end

local function hookCapture()
    if Bridge == nil or type(Bridge.despawn) ~= "function" or Bridge.swmSeatLookWrapped then return end
    local original = Bridge.despawn
    Bridge.despawn = function(...)
        if Bridge.body ~= nil then
            if BridgeGore ~= nil and type(BridgeGore.guard) == "function" then pcall(BridgeGore.guard, Bridge.body) end
            local ok, look = pcall(captureLook, Bridge.body)
            if ok and look ~= nil then S.look = look end
        end
        return original(...)
    end
    Bridge.swmSeatLookWrapped = true
end

hookCapture()
if Events ~= nil and Events.OnGameStart ~= nil then Events.OnGameStart.Add(hookCapture) end

local function create(car, seat)
    if S.offForEntry then return false end
    if S.losses >= S.MAX_TRIES then
        S.offForEntry = true
        log("disabled for this ride after " .. tostring(S.losses) .. " tries")
        return false
    end
    local enc = stripped(S.snap)
    if enc == nil then
        S.retryAt = (Bridge ~= nil and Bridge.time or 0) + S.RETRY_TICKS
        return false
    end
    local cx = math.floor(car:getX())
    local cy = math.floor(car:getY())
    local cz = math.floor(car:getZ())
    local chance = (BridgeData ~= nil and BridgeData.isFemale(Bridge.store)) and 100 or 0
    local outfit = "Naked"
    if BridgeBanditsCompat ~= nil and type(BridgeBanditsCompat.outfit) == "function" then
        outfit = BridgeBanditsCompat.outfit() or "Naked"
    end
    local ok, list = pcall(addZombiesInOutfit, cx, cy, cz, 1, outfit, chance,
        false, false, false, false, false, false, 1)
    if not ok or list == nil or list:size() == 0 then
        S.retryAt = (Bridge ~= nil and Bridge.time or 0) + S.RETRY_TICKS
        log("spawn failed")
        return false
    end
    local p = list:get(0)
    if p == nil then return false end
    S.p = p
    S.treatApplied = nil
    pcall(function() p:setVariable(S.VAR, true) end)
    pcall(function() p:getModData().swmSeatPuppet = true end)
    pcall(function() p:getModData().ST_Ignore = true end)
    pcall(function() p:getModData().RandomZedsExcluded = true end)
    pcall(function() p:getModData().bScroungerorIncomprehensiveRolled = true end)
    pcall(function() p:setUseless(true) end)
    pcall(function() p:setNoTeeth(true) end)
    pcall(function() p:setTarget(nil) end)
    pcall(function() p:clearAggroList() end)
    pcall(function() p:setInvulnerable(true) end)
    pcall(function() p:setShootable(false) end)
    pcall(function() p:setSceneCulled(false) end)
    pcall(function() p:setDressInRandomOutfit(false) end)
    pcall(function() p:setCollidable(false) end)
    pcall(function() p:setbClimbing(true) end)
    if S.look ~= nil then
        pcall(dressLook, p, S.look)
    elseif BridgeInventory ~= nil and type(BridgeInventory.dressVisual) == "function" then
        pcall(BridgeInventory.dressVisual, p, enc, Bridge.store)
    end
    pcall(function() p:setPrimaryHandItem(nil) end)
    pcall(function() p:setSecondaryHandItem(nil) end)
    pcall(function() p:resetModelNextFrame() end)
    if BridgeRealBodyShapeCompat ~= nil and type(BridgeRealBodyShapeCompat.apply) == "function" then
        pcall(BridgeRealBodyShapeCompat.apply, p, Bridge.store)
    end
    pcall(function() p:getEmitter():stopAll() end)
    if BridgeVoice ~= nil and type(BridgeVoice.ensure) == "function" then
        pcall(BridgeVoice.ensure, p)
    end
    S.voiceTicks = 0
    keepInert(p)
    local id = pidOf(p)
    local st = store(true)
    if st ~= nil and id ~= nil then st.ids[id] = true end
    log("created seat " .. tostring(seat))
    return true
end

local function sweepTick()
    if S.sweepQueue == nil or (S.sweepCount or 0) <= 0 then return end
    local st = store(false)
    local body = (Bridge ~= nil) and Bridge.body or nil
    for z, id in pairs(S.sweepQueue) do
        S.sweepQueue[z] = nil
        if z ~= S.p and z ~= body then
            pcall(function() z:removeFromSquare() end)
            pcall(function() z:removeFromWorld() end)
        end
        if st ~= nil and type(st.ids) == "table" and id ~= nil then st.ids[id] = nil end
    end
    S.sweepCount = 0
end

local function puppetCorpseSweep()
    if S.corpseUntil == nil then return end
    local now = (Bridge ~= nil and Bridge.time) or 0
    if now > S.corpseUntil then
        S.corpseUntil, S.corpseX, S.corpseY, S.corpseZ = nil, nil, nil, nil
        return
    end
    local cell = getCell()
    if cell == nil or S.corpseX == nil then return end
    local cx, cy, cz = math.floor(S.corpseX), math.floor(S.corpseY), math.floor(S.corpseZ)
    for dx = -1, 1 do
        for dy = -1, 1 do
            local sq = cell:getGridSquare(cx + dx, cy + dy, cz)
            if sq ~= nil then
                local list = sq:getDeadBodys()
                for i = (list and list:size() or 0) - 1, 0, -1 do
                    local c = list:get(i)
                    if c ~= nil and S.isCorpse(c) then
                        pcall(function() sq:removeCorpse(c, false) end)
                        log("puppet corpse removed at " .. tostring(cx + dx) .. "," .. tostring(cy + dy))
                    end
                end
            end
        end
    end
end

local function trackPlayerSeat(car, red)
    if red == nil then
        S.playerSeat, S.playerPrevSeat = nil, nil
        return
    end
    local his = nil
    pcall(function() his = car:getSeat(red) end)
    if his == nil or his == -1 then
        S.playerSeat, S.playerPrevSeat = nil, nil
        return
    end
    if S.playerSeat ~= his then
        S.playerPrevSeat = S.playerSeat
        S.playerSeat = his
    end
end

function S.show(car)
    if car == nil then return end
    if not S.enabled() then return end
    if S.p ~= nil then S.hide("show") end
    S.car = car
    S.seatCache[car] = nil
    S.offsetCache[car] = nil
    S.seat = nil
    S.retryAt = nil
    S.tickNext = nil
    S.losses = 0
    S.offForEntry = false
    S.voiceTicks = 0
    S.treatAnim, S.treatApplied = nil, nil
    S.playerSeat, S.playerPrevSeat, S.swap = nil, nil, false
    capture()
    log("show")
end

function S.hide(why)
    local p = S.p
    local id = nil
    if p ~= nil then id = pidOf(p) end
    S.p, S.car, S.seat = nil, nil, nil
    S.retryAt = nil
    S.tickNext = nil
    S.voiceTicks = 0
    S.treatAnim, S.treatApplied = nil, nil
    S.playerSeat, S.playerPrevSeat, S.swap = nil, nil, false
    if p == nil then return end
    S.isCache[p] = nil
    S.sweepCache[p] = nil
    if BridgeGore ~= nil and type(BridgeGore.release) == "function" then pcall(BridgeGore.release, p) end
    if id ~= nil then
        local st = store(false)
        if st ~= nil and type(st.ids) == "table" then st.ids[id] = nil end
    end
    pcall(function() p:setReanimatedForGrappleOnly(false) end)
    if BridgeVoice ~= nil and type(BridgeVoice.restore) == "function" then
        pcall(BridgeVoice.restore, p)
    end
    pcall(function() p:setUseless(false) end)
    pcall(function() p:setInvulnerable(false) end)
    pcall(function() p:setShootable(true) end)
    pcall(function() p:setCollidable(true) end)
    pcall(function() p:setbClimbing(false) end)
    pcall(function() p:setDressInRandomOutfit(true) end)
    local dead = why == "dead"
    pcall(function()
        local md = p:getModData()
        if type(md) == "table" then
            if not dead then md.swmSeatPuppet = nil end
            md.ST_Ignore = nil
            md.RandomZedsExcluded = nil
            md.bScroungerorIncomprehensiveRolled = nil
        end
    end)
    pcall(function() p:setVariable(S.VAR, false) end)
    pcall(function() p:removeFromSquare() end)
    pcall(function() p:removeFromWorld() end)
    log("hide " .. tostring(why))
end

function S.setTreatAnim(name)
    S.treatAnim = name
end

local function applyTreatAnim()
    local p = S.p
    if p == nil then
        S.treatApplied = nil
        return
    end
    if S.treatAnim ~= nil then
        local want = S.TREAT_FALLBACK[S.treatAnim] or S.treatAnim
        pcall(function()
            if p:getBumpType() ~= want then p:setBumpType(want) end
        end)
        S.treatApplied = want
    elseif S.treatApplied ~= nil then
        pcall(function() p:setBumpType("") end)
        S.treatApplied = nil
    end
end

function S.tick()
    sweepTick()
    puppetCorpseSweep()
    if not S.enabled() then
        S.treatAnim, S.treatApplied = nil, nil
        if S.p ~= nil then S.hide("off") end
        return
    end
    if BridgeCar == nil or BridgeCar.state ~= "inside" or BridgeCar.car == nil then
        S.treatAnim, S.treatApplied = nil, nil
        if S.p ~= nil then S.hide("not inside") end
        return
    end
    if Bridge ~= nil and Bridge.body ~= nil then return end
    if S.offForEntry then return end
    local now = (Bridge ~= nil and Bridge.time) or 0
    if S.retryAt ~= nil and now < S.retryAt then return end
    S.retryAt = nil
    if Bridge ~= nil and type(Bridge.companionUpdateDue) == "function" then
        local gap = 1
        if type(Bridge.companionUpdateGap) == "function" then
            gap = tonumber(Bridge.companionUpdateGap()) or 1
        end
        if gap < 1 then gap = 1 end
        if not Bridge.companionUpdateDue(S, "tickNext", gap) then return end
    end
    local car = BridgeCar.car
    if S.car ~= car then
        S.car = car
        if S.snap == nil then capture() end
    end
    local red = (BridgeData ~= nil) and BridgeData.owner() or nil
    trackPlayerSeat(car, red)
    if S.p ~= nil then
        local alive, sq = false, nil
        pcall(function() alive = S.p:isAlive() == true end)
        pcall(function() sq = S.p:getCurrentSquare() end)
        if not alive or sq == nil then
            S.losses = S.losses + 1
            S.hide(alive and "lost" or "gone")
            S.retryAt = now + S.RETRY_TICKS
            return
        end
    end
    local seat = targetSeat(car, red)
    if seat == nil then
        if S.p ~= nil then S.hide("no seat") end
        return
    end
    if S.p == nil then
        if S.snap == nil then capture() end
        if S.snap == nil then return end
        if not create(car, seat) then return end
    end
    S.seat = seat
    place(car, seat)
    keepInert(S.p)
    applyTreatAnim()
    if BridgeGore ~= nil and type(BridgeGore.guard) == "function" then pcall(BridgeGore.guard, S.p) end
    if Bridge ~= nil and type(Bridge.clearHitMarks) == "function" then pcall(Bridge.clearHitMarks, S.p) end
end

function S.diagLine()
    local car = S.car
    if car == nil and BridgeCar ~= nil then car = BridgeCar.car end
    local seat = S.seat
    local a = { u = 0, r = 0, f = 0 }
    if car ~= nil and seat ~= nil then a = S.offset(car, seat) end
    local tracked = 0
    local st = store(false)
    if st ~= nil and type(st.ids) == "table" then
        for _ in pairs(st.ids) do tracked = tracked + 1 end
    end
    local key = (car ~= nil and seat ~= nil) and S.offsetKey(car, seat) or "-"
    local carSeat = (BridgeCar ~= nil and BridgeCar.seat ~= nil) and tostring(BridgeCar.seat) or "-"
    local storeKey = (BridgeData ~= nil and BridgeData.KEY ~= nil) and tostring(BridgeData.KEY) or "NotAlone"
    local text = string.format(
        "enabled=%s active=%s seat=%s car_seat=%s key=%s offset=u=%.2f,r=%.2f,f=%.2f losses=%d off=%s tracked=%d store=%s/seatPuppet",
        tostring(S.enabled()), tostring(S.p ~= nil), seat ~= nil and tostring(seat) or "-", carSeat, key,
        a.u, a.r, a.f, tonumber(S.losses) or 0, tostring(S.offForEntry == true), tracked, storeKey)
    if S.p ~= nil then
        local state = "-"
        local voice = "-"
        local inert = false
        pcall(function() state = tostring(S.p:getActionStateName()) end)
        pcall(function() inert = S.p:isReanimatedForGrappleOnly() == true end)
        if BridgeVoice ~= nil and type(BridgeVoice.info) == "function" then
            pcall(function() voice = BridgeVoice.info(S.p) end)
        end
        text = text .. " inert=" .. tostring(inert) .. " state=" .. state .. " voice=" .. voice
    end
    local px, py, pz = nil, nil, nil
    if S.p ~= nil then
        pcall(function() px, py, pz = S.p:getX(), S.p:getY(), S.p:getZ() end)
    end
    local carZ, upZ, centerZ = nil, nil, nil
    if car ~= nil then
        pcall(function() carZ = car:getZ() end)
        pcall(function()
            local up = car:getWorldPos(0, 1, 0, Vector3f.new())
            local center = car:getWorldPos(0, 0, 0, Vector3f.new())
            if up ~= nil then upZ = up:z() end
            if center ~= nil then centerZ = center:z() end
        end)
    end
    local upDelta = nil
    if upZ ~= nil and centerZ ~= nil then upDelta = upZ - centerZ end
    local function n(v)
        if v == nil then return "-" end
        return string.format("%.2f", tonumber(v) or 0)
    end
    text = text .. string.format(" puppet=%s,%s,%s target=%s,%s,%s h=%s car_z=%s up=%s center=%s up_delta=%s",
        n(px), n(py), n(pz), n(S.lastX), n(S.lastY), n(S.lastZ), n(S.lastH),
        n(carZ), n(upZ), n(centerZ), n(upDelta))
    return text
end

function S.offsetLines()
    local out = {}
    local st = store(false)
    if st == nil or type(st.off) ~= "table" then return out end
    local keys = {}
    for key in pairs(st.off) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local rec = st.off[key]
        if type(rec) == "table" then
            out[#out + 1] = string.format("seat_puppet_off[%s] = u=%.2f r=%.2f f=%.2f",
                tostring(key), tonumber(rec.u) or 0, tonumber(rec.r) or 0, tonumber(rec.f) or 0)
        end
    end
    return out
end

function S.installKeybind()
    if S.keybindDone then return end
    if type(keyBinding) ~= "table" then return end
    for _, bind in ipairs(keyBinding) do
        if type(bind) == "table" and bind.value == S.KEY_NAME then
            S.keybindDone = true
            return
        end
    end
    local hasSection = false
    for _, bind in ipairs(keyBinding) do
        if type(bind) == "table" and bind.value == S.KEY_SECTION then hasSection = true break end
    end
    if not hasSection then table.insert(keyBinding, { value = S.KEY_SECTION }) end
    local key = (Keyboard and Keyboard.KEY_F7) or S.DEFAULT_KEY
    table.insert(keyBinding, { value = S.KEY_NAME, key = key })
    S.keybindDone = true
    log("keybind registered")
end

function S.applyKeybind()
    if type(keyBinding) ~= "table" then return false end
    local index = nil
    if SandboxVars ~= nil and SandboxVars.StayWithMe ~= nil then
        index = tonumber(SandboxVars.StayWithMe.SeatPuppetKey)
    end
    local code = nil
    if index ~= nil and BridgeRadial ~= nil and type(BridgeRadial.sandboxKeyCode) == "function" then
        code = BridgeRadial.sandboxKeyCode(index)
    end
    if type(code) ~= "number" then code = (Keyboard and Keyboard.KEY_F7) or S.DEFAULT_KEY end
    for _, bind in ipairs(keyBinding) do
        if type(bind) == "table" and bind.value == S.KEY_NAME then
            bind.key = code
            break
        end
    end
    if MainOptions ~= nil and type(MainOptions.keys) == "table" then
        for _, bind in ipairs(MainOptions.keys) do
            if type(bind) == "table" and bind.value == S.KEY_NAME then bind.key = code end
        end
    end
    pcall(function() getCore():addKeyBinding(S.KEY_NAME, code, 0, false, false, false) end)
    return true
end

function S.onKeyPressed(key)
    if Bridge ~= nil and Bridge.mp then return end
    if getSpecificPlayer(0) == nil then return end
    if MainScreen == nil or MainScreen.instance == nil or not MainScreen.instance.inGame then return end
    local hit = false
    pcall(function() hit = getCore():isKey(S.KEY_NAME, key) == true end)
    if hit then S.toggle() end
end

local function installMutants()
    local m = nil
    pcall(function() m = PZTheMutants end)
    if m == nil then return end
    local fo = nil
    pcall(function() fo = m.ForeignOwnership end)
    if fo == nil or type(fo.isClaimed) ~= "function" then return end
    if fo.__notAloneSeatPuppet == true then return end
    local orig = fo.isClaimed
    local function wrapper(a, b, ...)
        local z = a
        if type(a) == "table" and a.isClaimed ~= nil then z = b end
        if S.is(z) then return true, "NotAloneSeatPuppet", "seated puppet" end
        if z ~= nil then
            local st = store(false)
            if st ~= nil and type(st.ids) == "table" then
                local id = pidOf(z)
                if id ~= nil and st.ids[id] then return true, "NotAloneSeatPuppet", "seated puppet" end
            end
        end
        return orig(a, b, ...)
    end
    fo.isClaimed = wrapper
    fo.__notAloneSeatPuppet = true
end

installMutants()

Events.OnGameStart.Add(function()
    S.sweepQueue = {}
    S.sweepCount = 0
    S.isCache = setmetatable({}, { __mode = "k" })
    S.sweepCache = setmetatable({}, { __mode = "k" })
    S.offsetCache = setmetatable({}, { __mode = "k" })
    S.seatCache = setmetatable({}, { __mode = "k" })
    S.enabledCache = nil
    S.strippedCache = nil
    S.tickNext = nil
    S.sweepUntil = nil
    S.corpseUntil, S.corpseX, S.corpseY, S.corpseZ = nil, nil, nil, nil
    if S.enabled() then
        local st = store(false)
        local hasIds = false
        if st ~= nil and type(st.ids) == "table" then
            pcall(function()
                for _ in pairs(st.ids) do hasIds = true break end
            end)
        end
        if hasIds then
            S.sweepUntil = (Bridge ~= nil and Bridge.time or 0) + S.SWEEP_TICKS
        end
    end
    installMutants()
    S.installKeybind()
    S.applyKeybind()
end)

Events.OnSave.Add(function() S.hide("save") end)

Events.OnZombieDead.Add(function(z)
    if not S.is(z) then return end
    local now = (Bridge ~= nil and Bridge.time) or 0
    pcall(function()
        S.corpseX, S.corpseY, S.corpseZ = z:getX(), z:getY(), z:getZ()
        S.corpseUntil = now + 300
    end)
    S.losses = S.losses + 1
    S.hide("dead")
    S.retryAt = now + S.RETRY_TICKS
end)

Events.OnZombieUpdate.Add(function(z)
    if z == nil then return end
    if S.is(z) then
        pcall(function() z:setVehicle4TestCollision(nil) end)
        return
    end
    local now = (Bridge ~= nil and Bridge.time) or 0
    if S.sweepUntil == nil or now > S.sweepUntil then return end
    if Bridge == nil then return end
    if z == Bridge.body or z == S.p then return end
    local c = S.sweepCache[z]
    if c ~= nil and now - c.tick < S.SWEEP_CACHE_TICKS then return end
    local id = pidOf(z)
    if id == nil then
        S.sweepCache[z] = { tick = now, value = false }
        return
    end
    local st = store(false)
    if st == nil or type(st.ids) ~= "table" or not st.ids[id] then
        S.sweepCache[z] = { tick = now, value = false }
        return
    end
    local companion = false
    if type(Bridge.isCompanion) == "function" then
        pcall(function() companion = Bridge.isCompanion(z) == true end)
    end
    if companion then
        S.sweepCache[z] = { tick = now, value = false }
        return
    end
    local body = false
    pcall(function() body = z:getVariableBoolean("NotAloneBody") == true end)
    if body then
        S.sweepCache[z] = { tick = now, value = false }
        return
    end
    if S.sweepQueue[z] == nil then S.sweepCount = (S.sweepCount or 0) + 1 end
    S.sweepQueue[z] = id
    S.sweepCache[z] = { tick = now, value = true }
end)

S.installKeybind()
if Events ~= nil and Events.OnKeyStartPressed ~= nil then
    Events.OnKeyStartPressed.Add(S.onKeyPressed)
end
