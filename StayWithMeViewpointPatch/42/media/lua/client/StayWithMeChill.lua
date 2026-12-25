--[[
    Stay With Me - "Go chill" mode (personal add-on)
    At your base she lives her own little life: wanders, sits on couches,
    showers, fake-cooks, fake-eats, naps on a bed, rests, tidies up.
    Only CALLS Stay With Me's own functions (setPose, sit task, wash), no code copied.
]]

SWMChill = SWMChill or {}
function SWMScope(f) f() end
-- their speech colour: blue for a man, pink for a woman, light grey for anyone else
function SWMLineColor()
    local g = nil pcall(function() g = BridgeData.genderOf(Bridge.store) end)
    if g == "male" then return 0.55, 0.78, 1.0 end
    if g == "female" then return 0.95, 0.55, 0.75 end
    return 0.85, 0.85, 0.85
end
-- you saying something out loud: in your own colour (blue for a man, pink for a woman), in the chosen language
function SWMPlayerSay(p, text)
    if not p or not text then return end
    pcall(function() if SWMLang and SWMLang.tr then text = SWMLang.tr(text) end end)
    local r, g, b = 0.55, 0.78, 1.0
    local woman = false
    pcall(function() woman = p:getDescriptor():isFemale() == true end)
    if woman then r, g, b = 0.95, 0.55, 0.75 end
    if not SWMPlayerSayLogged then
        SWMPlayerSayLogged = true
        print("[SWMChill] your lines: " .. (woman and "woman, pink" or "man, blue"))
    end
    -- say it with your speech colour set to blue/pink for that one line, then put your own colour back
    local ok = pcall(function()
        local old = p:getSpeakColour()
        local keep = old and ColorInfo.new(old:getR(), old:getG(), old:getB(), 1) or nil
        p:setSpeakColourInfo(ColorInfo.new(r, g, b, 1))
        p:Say(text)
        if keep then p:setSpeakColourInfo(keep) end
    end)
    if not ok then
        ok = pcall(function() p:addLineChatElement(text, r, g, b) end)
        if not ok then pcall(function() p:Say(text) end) end
    end
end
-- white text above your head (works on B42; the old HaloTextHelper call doesn't)
function SWMHalo(p, text)
    if not p or not text then return end
    pcall(function() if SWMLang and SWMLang.tr then text = SWMLang.tr(text) end end)
    local ok = pcall(function() p:setHaloNote(text, 255, 255, 255, 300) end)
    if not ok then pcall(function() HaloTextHelper.addText(p, text) end) end
end   -- runs a section in its own scope (Lua allows only 200 locals per file)
local C = SWMChill
local TAG = "[SWMChill] "
C.RADIUS = 14          -- how far from the chill spot she roams (tiles)
C.on = false

local function log(m) print(TAG .. tostring(m)) end
local function now() return (Bridge and Bridge.time) or 0 end
local function secs(s) return math.floor(s * 60) end
local function worldHours() local h = 0 pcall(function() h = getGameTime():getWorldAgeHours() end) return h end
local function rnd(a, b) return a + ZombRand(b - a + 1) end
local function body() if Bridge and Bridge.alive and Bridge.alive() then return Bridge.body end end
-- her lines: one at a time, at least 4s apart, and each one shown twice as long
-- (so they don't vanish before you've read them, or get pushed off by the next one)
local sayQ, sayLast, sayRefresh = {}, -1e9, nil
local function sayNow(t)
    pcall(function() Bridge.say(t) end)
    sayLast = (Bridge and Bridge.time) or 0
    -- the second showing uses the same language as the first (not the English original)
    local shown = t
    pcall(function() if SWMLang and SWMLang.tr then shown = SWMLang.tr(t) end end)
    sayRefresh = { text = shown, at = sayLast + 210 }
end
local sayRecent = {}
local function say(t)
    if not t or t == "" then return end
    -- a job is being tried: keep its line until we know it really starts (no "Off for a shower" and then nothing)
    if C.holdLines then table.insert(C.holdLines, t) return end
    -- you're driving: no chatter (she rides along, nobody should see lines popping up by the road)
    local driving = false
    pcall(function() driving = getPlayer():getVehicle() ~= nil end)
    if driving then return end
    -- never the same line twice within 3 minutes
    local ms = getTimestampMs()
    if sayRecent[t] and ms - sayRecent[t] < 180000 then return end
    sayRecent[t] = ms
    local tm = (Bridge and Bridge.time) or 0
    if #sayQ == 0 and tm - sayLast >= 240 then sayNow(t) return end
    if #sayQ < 3 then sayQ[#sayQ + 1] = t end   -- don't pile up a backlog
end
C.say = say
Events.OnTick.Add(function()
    local tm = (Bridge and Bridge.time) or 0
    if sayRefresh and tm >= sayRefresh.at then
        local txt = sayRefresh.text
        sayRefresh = nil
        if #sayQ == 0 then
            pcall(function() if Bridge.alive() then local r, g, b = SWMLineColor() Bridge.body:addLineChatElement(txt, r, g, b) end end)
        end
    end
    if #sayQ > 0 and tm - sayLast >= 240 then sayNow(table.remove(sayQ, 1)) end
end)

local LINES = {
    start  = { "Home sweet home.", "Back home. Finally.", "Ah, home. I missed this place.", "Good to be back." },
    stop   = { "Okay, coming.", "Break's over then.", "Right behind you." },
    cook   = { "Making something to eat.", "Let's see what we've got...", "Cooking. Don't touch." },
    eat    = { "Mm, not bad.", "Could use salt.", "Better than tinned beans." },
    shower = { "Gonna get cleaned up.", "I need a shower.", "Two minutes, I stink." },
    sleep  = { "Just a quick nap.", "Wake me if anything happens.", "So tired..." },
    rest   = { "Just sitting for a bit.", "Feet up for five minutes.", "Bit of me time." },
    tidy   = { "This place is a mess.", "Tidying up a bit.", "Who keeps tracking mud in?" },
    bath   = { "Bubble bath time.", "Gonna soak for a bit.", "Don't come in!" },
    laundry= { "Doing some washing.", "These clothes are filthy." },
    smoke  = { "Smoke break.", "Just popping out for a smoke.", "Need a cig." },
    smokeOk= { "Lead the way.", "Thought you'd never ask.", "Yeah, I could go for one." },
    lightUp= { "Light me up.", "Ahh, that's the stuff.", "Cheers." },
    snack  = { "Grabbing a snack.", "Anything good in here?" },
    loo    = { "Need the loo.", "Bathroom break.", "Be right back, nature calls." },
    next   = { "Right... what now?", "Hmm, what should I do...", "Okay, something else.", "I'm bored. Let's see...",
               "Oh! I know.", "Can't sit still today.", "Actually, I'll do something else." },
}
local function line2(l) if l and #l > 0 and not (SWMChatty and not SWMChatty()) then say(l[1 + ZombRand(#l)]) end end
-- the same kind of line at most once every 5 minutes (no "my feet are killing me" on repeat);
-- answers to you (start, stop, smoke) always come
local LINE_NOW = { start = true, stop = true, smokeOk = true, lightUp = true }
local function line(k)
    local l = LINES[k]
    if not l or (SWMChatty and not SWMChatty()) then return end
    C.lineAt = C.lineAt or {}
    if not LINE_NOW[k] and now() - (C.lineAt[k] or -1e12) < secs(300) then return end
    C.lineAt[k] = now()
    say(l[1 + ZombRand(#l)])
end

-- ---------------------------------------------------------------- saving
C.needs = C.needs or { bladder = 20, hygiene = 20 }

local function save()
    local p = getPlayer() if not p then return end
    local md = p:getModData()
    md.SWMChill = C.on and { x = C.cx, y = C.cy, z = C.cz } or nil
    md.SWMNeeds = C.needs
    md.SWMLastDone = C.lastDone
end
Events.OnGameStart.Add(function()
    local p = getPlayer()
    if p and p:getModData().SWMLastDone then C.lastDone = p:getModData().SWMLastDone end
end)

-- her own bladder / hygiene (0-100), fill up every in-game hour
Events.EveryHours.Add(function()
    if not C.on or not body() then return end   -- only builds up while she's at base
    C.needs.bladder = math.min(100, C.needs.bladder + rnd(10, 18))
    C.needs.hygiene = math.min(100, C.needs.hygiene + rnd(3, 6))
    save()
end)

-- ---------------------------------------------------------------- world scan
local function dist2(x1, y1, x2, y2) local dx, dy = x1 - x2, y1 - y2 return dx * dx + dy * dy end

-- base is indoors -> she stays indoors (only smoking takes her outside)
-- "inside" = a real room of a building (a roofed porch or carport doesn't count)
-- no zombies (other than her) within r tiles of x,y: safe to be outside there
local function safeAt(x, y, r, floor)
    -- floor given: zombies two or more floors away don't count (a base up on the 3rd floor isn't
    -- "under attack" because a few are shuffling about the street)
    r = r or 25
    local me, safe = (Bridge and Bridge.body), true
    pcall(function()
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= me and not z:isDead() and (floor == nil or math.abs(math.floor(z:getZ()) - math.floor(floor)) < 2) then
                local dx, dy = z:getX() - x, z:getY() - y
                if dx * dx + dy * dy < r * r then safe = false return end
            end
        end
    end)
    return safe
end
C.safeAt = safeAt

-- an object's sprite name ("" when it has no sprite: half-built walls, new player-built things)
function C.sprName(o)
    local n = ""
    pcall(function() local sp = o and o:getSprite() if sp then n = sp:getName() or "" end end)
    return n
end
local function inRoom(sq)
    return sq ~= nil and sq:getRoom() ~= nil and not sq:isOutside()
end
local function baseIndoors()
    local yes = false
    pcall(function()
        local sq = C.cx and getCell():getGridSquare(C.cx, C.cy, C.cz)
        if not sq then sq = getPlayer():getSquare() end
        yes = inRoom(sq)
    end)
    return yes
end
C.baseIndoors = baseIndoors

local scanCache = {}
local function scan(test)
    local c = scanCache[test]
    if c and c.cx == C.cx and c.cy == C.cy and now() < c.untilT then return c.list end
    local found = {}
    local cell = getCell()
    local inOnly = baseIndoors()
    -- home is your building only: never the house next door
    local bld = nil
    pcall(function() local c0 = cell:getGridSquare(C.cx, C.cy, C.cz) bld = c0 and c0:getBuilding() end)
    for x = C.cx - C.RADIUS, C.cx + C.RADIUS do
        for y = C.cy - C.RADIUS, C.cy + C.RADIUS do
            local sq = cell:getGridSquare(x, y, C.cz)
            if sq and not (inOnly and not inRoom(sq)) and not (inOnly and bld and C.ourBuilding and not C.ourBuilding(sq, bld)) then
                local objs = sq:getObjects()
                for i = 0, objs:size() - 1 do
                    local o = objs:get(i)
                    if o and test(o) then table.insert(found, o) end
                end
            end
        end
    end
    scanCache[test] = { list = found, cx = C.cx, cy = C.cy, untilT = now() + secs(60) }
    return found
end

-- everything in the SAME building as her chill spot, on every floor (basements and upstairs too)
local houseCache = {}
-- part of this home? Basements are often their own building in the map, so any room
-- under the house counts too
function C.ourBuilding(sq, bld)
    if not sq then return false end
    if sq:getBuilding() == bld then return true end
    if sq:getRoom() == nil then return false end
    -- a room under the house (basement)
    if sq:getZ() < 0 then return true end
    -- living IN the basement: the house above it is home too (up the stairs to smoke, shower...)
    return (C.cz or 0) < 0
end
local function scanHouse(test)
    local c = houseCache[test]
    if c and c.cx == C.cx and c.cy == C.cy and now() < c.untilT then return c.list end
    local found = {}
    local cell = getCell()
    local centre = cell:getGridSquare(C.cx, C.cy, C.cz)
    local bld = centre and centre:getBuilding()
    if not bld then return scan(test) end
    local x1, y1, x2, y2 = C.cx - C.RADIUS, C.cy - C.RADIUS, C.cx + C.RADIUS, C.cy + C.RADIUS
    pcall(function()
        local def = bld:getDef()
        x1, y1, x2, y2 = def:getX(), def:getY(), def:getX2(), def:getY2()
    end)
    -- a big building (flats, tower block, shared terrace): home is just your flat - your floor, close by
    local floors = C.homeFloors and C.homeFloors() or { C.cz }
    if C.bigHome then x1, y1, x2, y2 = C.cx - C.RADIUS, C.cy - C.RADIUS, C.cx + C.RADIUS, C.cy + C.RADIUS end
    for _, z in ipairs(floors) do
        local m = z < 0 and 4 or 0   -- a basement can stick out past the house a bit
        for x = x1 - m, x2 + m do
            for y = y1 - m, y2 + m do
                local sq = cell:getGridSquare(x, y, z)
                if sq and C.ourBuilding(sq, bld) then
                    local objs = sq:getObjects()
                    for i = 0, objs:size() - 1 do
                        local o = objs:get(i)
                        if o and test(o) then table.insert(found, o) end
                    end
                end
            end
        end
    end
    houseCache[test] = { list = found, cx = C.cx, cy = C.cy, untilT = now() + secs(90) }
    return found
end

local function prop(o, k)
    if not o then return nil end
    -- some modded objects have no getProperties: use their sprite's instead (no errors)
    local v = nil
    local p = nil
    if o.getProperties then p = o:getProperties()
    elseif o.getSprite then local sp = o:getSprite() if sp and sp.getProperties then p = sp:getProperties() end end
    -- Build 42 reads properties with get(); older builds used Val()
    if p then pcall(function() if p.get then v = p:get(k) elseif p.Val then v = p:Val(k) end end) end
    if v == "" then v = nil end
    return v
end

-- boarded up (planks or metal sheet, either side), or a door that wouldn't open for her lately: a wall to her
C.badDoorUntil = C.badDoorUntil or {}
function C.boarded(o)
    if not o then return false end
    local t = C.badDoorUntil[o]
    if t and now() < t then return true end
    local yes = false
    pcall(function() if o:isBarricaded() then yes = true end end)
    if yes then return true end
    pcall(function()
        if (o.getBarricadeOnSameSquare and o:getBarricadeOnSameSquare()) or (o.getBarricadeOnOppositeSquare and o:getBarricadeOnOppositeSquare()) then yes = true end
    end)
    if yes then return true end
    pcall(function()
        for _, q in ipairs({ o:getSquare(), o.getOppositeSquare and o:getOppositeSquare() or nil }) do
            local objs = q and q:getObjects()
            for i = 0, (objs and objs:size() or 0) - 1 do
                if instanceof(objs:get(i), "IsoBarricade") then yes = true return end
            end
        end
    end)
    return yes
end
local function isBed(o)
    if prop(o, "BedType") ~= nil then return true end
    local yes = false
    pcall(function() local pr = o:getProperties() yes = pr ~= nil and pr:has("BedType") end)
    return yes
end
local function isStove(o) return instanceof(o, "IsoStove") end
local function isFridge(o)
    if not o or not o.getContainer then return false end
    local c = o:getContainer()
    if not c then return false end
    local t = c:getType()
    return t == "fridge" or t == "freezer"
end
-- a real shower / tub: the name says so AND it's bathroom furniture or stands in a bathroom
-- (a bed or other bedroom thing with "tub"/"bath" in its name had her bathing naked in the bedroom)
local function inBathroom(o)
    local ok = false
    pcall(function()
        local sp = o:getSprite() local sn = sp and sp:getName() or ""
        if tostring(sn):lower():find("bathroom") then ok = true return end
        local r = o:getSquare() and o:getSquare():getRoom()
        local rn = r and r:getName() or ""
        rn = tostring(rn):lower()
        if rn:find("bath") or rn:find("toilet") or rn:find("shower") or rn:find("restroom") then ok = true end
    end)
    return ok
end
local function isShower(o)
    local n = (prop(o, "CustomName") or ""):lower()
    if not (n:find("shower") ~= nil or n:find("bath") ~= nil or n:find("tub") ~= nil) then return false end
    return inBathroom(o)
end
local function isToilet(o)
    local n = (prop(o, "CustomName") or ""):lower()
    return n:find("toilet") ~= nil
end
local function isSink(o)
    local n = (prop(o, "CustomName") or ""):lower()
    return n:find("sink") ~= nil
end
-- a seat she can use: not a toilet, and never in a bathroom
local function isSeat(o)
    if not (BridgeTask and BridgeTask.seatIsSeat and BridgeTask.seatIsSeat(o)) then return false end
    if isToilet(o) then return false end
    if isBed(o) then return false end   -- a bed is for lying in, not perching on the end of
    local rn = ""
    local sq = o.getSquare and o:getSquare()
    local room = sq and sq:getRoom()
    if room and room.getName then rn = (room:getName() or ""):lower() end
    if rn:find("bath") or rn:find("toilet") or rn:find("shower") or rn:find("restroom") then return false end
    return true
end

local function fastForward()
    local ff = false
    pcall(function() ff = BridgeFastForward and BridgeFastForward.active() end)
    return ff
end
local function sitOn(seat)
    local sq = seat:getSquare()
    if not sq then return false end
    -- sitting down while time is sped up makes her fall and die: stand instead
    if fastForward() then return false end
    -- an old sit job still hanging about (she's stood up but it never ended) would block this one
    pcall(function()
        if BridgeTask.active and BridgeTask.kind == "sit" and not C.sitting then BridgeTask.cancel("new seat") end
    end)
    -- a seat that just failed (they ended up standing in front of it) is skipped for 10 minutes
    C.badSeats = C.badSeats or {}
    local bad = C.badSeats[seat]
    if bad and now() - bad < secs(600) then return false end
    local res = BridgeTask.start("sit", { { obj = seat, x = sq:getX(), y = sq:getY(), z = sq:getZ() } })
    if res == "started" then C.lastSeat = seat end
    return res == "started"
end

C.isSeat, C.sitOn = isSeat, sitOn
local function pick(list) if #list > 0 then return list[1 + ZombRand(#list)] end end

-- a bed or a bath on this square (the game calls them "free" - you can stand on them, but nobody should)
local function standOnFurniture(s2)
    local yes = false
    pcall(function()
        local objs = s2:getObjects()
        for i = 0, objs:size() - 1 do
            local o2 = objs:get(i)
            if isBed(o2) then yes = true return end
            local n = (prop(o2, "CustomName") or ""):lower()
            if n:find("bath") or n:find("tub") then yes = true return end
        end
    end)
    return yes
end
C.standOnFurniture = standOnFurniture
local function besideSpot(o)
    local b = body() if not b then return nil end
    local sq = o:getSquare() if not sq then return nil end
    -- first choice: a free square touching it, in the same room, with no wall between (never through a wall),
    -- and never on a bed / in a tub (the other half of a bed, the bed next to it)
    local cell, room = getCell(), sq:getRoom()
    local best, bd = nil, 1e9
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local s2 = cell:getGridSquare(sq:getX() + d[1], sq:getY() + d[2], sq:getZ())
        if s2 and s2:isFree(false) and not sq:isBlockedTo(s2) and (room == nil or s2:getRoom() == room) and not standOnFurniture(s2) then
            local dd = dist2(s2:getX(), s2:getY(), b:getX(), b:getY())
            if dd < bd then best, bd = s2, dd end
        end
    end
    if best then return best end
    local f = nil
    pcall(function() f = AdjacentFreeTileFinder.Find(sq, b) end)
    if f and (sq:isBlockedTo(f) or (room ~= nil and f:getRoom() ~= room) or standOnFurniture(f)) then f = nil end
    -- don't step outside to use something (e.g. the outside side of a window)
    if f and not inRoom(f) and baseIndoors() then
        f = nil
        local cell = getCell()
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local s2 = cell:getGridSquare(sq:getX() + d[1], sq:getY() + d[2], sq:getZ())
            if s2 and inRoom(s2) and s2:isFree(false) and not sq:isBlockedTo(s2) then f = s2 break end
        end
    end
    return f
end

-- a door (or door frame) on this square
local function hasDoor(sq)
    if not sq then return false end
    local yes = false
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor()) then yes = true return end
            local sp = o:getSprite()
            local p = sp and sp:getProperties()
            local fl = p and (p.has or p.Is)
            if fl and (fl(p, "DoorWallN") or fl(p, "DoorWallW")) then yes = true return end
        end
    end)
    return yes
end
-- not in a doorway or right next to one, and with room around it
local function openSpot(sq)
    if hasDoor(sq) then return false end
    local cell, room, free = getCell(), sq:getRoom(), 0
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local s2 = cell:getGridSquare(sq:getX() + d[1], sq:getY() + d[2], sq:getZ())
        if hasDoor(s2) then return false end
        if s2 and s2:isFree(false) and not sq:isBlockedTo(s2) and (room == nil or s2:getRoom() == room) then free = free + 1 end
    end
    return free >= 3
end
C.openSpot = openSpot

-- which floors the home has (basement -1.., ground 0, upstairs 1..): worked out once per home
function C.homeFloors()
    if C.floorsFor == C.cx .. "," .. C.cy .. "," .. C.cz and C.floorList then return C.floorList end
    local list, area = {}, 0
    pcall(function()
        local cell = getCell()
        local sq0 = cell:getGridSquare(C.cx, C.cy, C.cz)
        local bld = sq0 and sq0:getBuilding()
        if not bld then return end   -- (the chill spot is outside a building: no floors to find)
        local d = bld:getDef()
        area = (d:getX2() - d:getX()) * (d:getY2() - d:getY())
        -- deep bunkers to tall towers
        for z = -10, 40 do
            local found = false
            for x = d:getX(), d:getX2(), 2 do
                for y = d:getY(), d:getY2(), 2 do
                    local sq = cell:getGridSquare(x, y, z)
                    if sq and sq:getRoom() and C.ourBuilding(sq, bld) then found = true break end
                end
                if found then break end
            end
            if found then list[#list + 1] = z end
        end
    end)
    -- only floors she can walk to: stairs between them (a basement with no way down, a loft
    -- with no stairs up, or a rope-only floor doesn't count)
    pcall(function()
        local cell = getCell()
        local sq0 = cell:getGridSquare(C.cx, C.cy, C.cz)
        local bld0 = sq0 and sq0:getBuilding()
        if not bld0 then return end
        local d = bld0:getDef()
        local stairsOn = {}
        local function hasStairs(z)
            if stairsOn[z] ~= nil then return stairsOn[z] end
            local yes = false
            for x = d:getX() - 4, d:getX2() + 4 do
                for y = d:getY() - 4, d:getY2() + 4 do
                    local sq = cell:getGridSquare(x, y, z)
                    if sq and sq:HasStairs() then yes = true break end
                end
                if yes then break end
            end
            stairsOn[z] = yes
            return yes
        end
        local have = {}
        for _, z in ipairs(list) do have[z] = true end
        local keep = { C.cz }
        local z = C.cz + 1
        while have[z] and hasStairs(z - 1) do keep[#keep + 1] = z z = z + 1 end   -- stairs up start on the floor below
        z = C.cz - 1
        while have[z] and hasStairs(z) do keep[#keep + 1] = z z = z - 1 end       -- stairs down end on the floor below
        table.sort(keep)
        list = keep
    end)
    if #list == 0 then list = { C.cz } end
    -- flats / tower blocks / long shared terraces: only your floor counts as home
    C.bigHome = area > 2500 or #list > 6
    if C.bigHome then list = { C.cz } end
    C.floorList, C.floorsFor = list, C.cx .. "," .. C.cy .. "," .. C.cz
    log("home floors: " .. table.concat(list, ",") .. (C.bigHome and " (big building: your floor only)" or ""))
    return list
end
local function randomFloor()
    local cell = getCell()
    local centre = cell:getGridSquare(C.cx, C.cy, C.cz)
    local indoors = inRoom(centre)
    local home = nil pcall(function() home = centre:getBuilding() end)
    local fallback = nil
    -- the whole home: sometimes another floor (basement, upstairs), mostly the floor home is on
    local floors = C.homeFloors()
    local z = C.cz
    if #floors > 1 and ZombRand(10) < 4 then z = floors[1 + ZombRand(#floors)] end
    for _ = 1, 60 do
        local sq = cell:getGridSquare(C.cx + rnd(-C.RADIUS, C.RADIUS), C.cy + rnd(-C.RADIUS, C.RADIUS), z)
        local sameHouse = true
        if home and sq then pcall(function() sameHouse = C.ourBuilding(sq, home) end) end
        local okHouse = sameHouse   -- home only: never wandering into next door
        if sq and sq:isFree(false) and inRoom(sq) and okHouse and not standOnFurniture(sq) then
            if openSpot(sq) then return sq end
            if not fallback and not hasDoor(sq) then fallback = sq end
        end
    end
    return fallback
end

-- ---------------------------------------------------------------- moving her
local function goTo(x, y, z)
    C.faceX, C.faceY = nil, nil
    if Bridge then Bridge.waitRetryAt = nil end   -- an old failed walk mustn't cancel this one
    local st = Bridge.store
    if st then st.waitX, st.waitY, st.waitZ = x, y, z end
    Bridge.pose = nil
    Bridge.target = { x = x, y = y, z = z }
    Bridge.targetSince = now()
end

local function goSquare(sq) goTo(sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ()) end

local function arrived()
    local b = body() if not b or not C.dest then return true end
    local d2 = dist2(b:getX(), b:getY(), C.dest.x, C.dest.y)
    if C.dest.z and math.abs(b:getZ() - C.dest.z) > 0.5 then
        -- at the top of the stairs, right under the spot (still on the last step): that's there too
        return math.abs(b:getZ() - C.dest.z) < 1 and d2 < 0.8
    end
    -- outside for a smoke: right on the spot (a step and a half short = still stood in the doorway)
    if C.dest.exact then return d2 < 0.5 * 0.5 end
    return d2 < 2.25   -- within a step and a half: there (a chair leg or a door in the way of the last half-step)
end

local function face(o)
    local b = body() local sq = o and o:getSquare()
    if b and sq then
        C.faceX, C.faceY = sq:getX() + 0.5, sq:getY() + 0.5
        pcall(function() BridgeMove.turnToward(b, C.faceX, C.faceY, 180) end)
    end
end
local function faceXY(x, y)
    local b = body() if not b then return end
    C.faceX, C.faceY = x, y
    pcall(function() b:faceLocationF(x, y) end)
end
-- keep looking where she's looking now (not at you)
local function holdFacing()
    local b = body() if not b then return end
    pcall(function()
        local v = b:getForwardDirection()
        local fx, fy = v:getX(), v:getY()
        local p = getPlayer()
        if p then
            -- if she's facing you, look somewhere else (a random way, not at you)
            local dx, dy = p:getX() - b:getX(), p:getY() - b:getY()
            local l = math.sqrt(dx * dx + dy * dy)
            if l > 0.01 and (fx * dx + fy * dy) / l > 0.6 then
                local a = math.atan2(dy, dx) + math.pi * (0.6 + ZombRand(80) / 100) * (ZombRand(2) == 0 and 1 or -1)
                fx, fy = math.cos(a), math.sin(a)
            end
        end
        C.faceX, C.faceY = b:getX() + fx * 3, b:getY() + fy * 3
    end)
end

-- ---------------------------------------------------------------- activities
-- each activity: start() returns true if it could begin; steps run by phase
local A = {}
local endActivity  -- defined further down

-- the foot of the stairs (going up) or the top of them (going down) on her floor that she can walk to
local function stairsOnMyFloor(b, up)
    local cell, here = getCell(), b:getCurrentSquare()
    local bx, by, bz = math.floor(b:getX()), math.floor(b:getY()), math.floor(b:getZ())
    local cands = {}
    for x = bx - 20, bx + 20 do
        for y = by - 20, by + 20 do
            local s0 = cell:getGridSquare(x, y, bz)
            local ok = false
            if up then
                ok = s0 ~= nil and s0:HasStairs()
                if ok then cands[#cands + 1] = { sq = s0, d = (x - bx) ^ 2 + (y - by) ^ 2 } end
            else
                -- over the stairs is a hole: stand on the landing next to it (a real floor), then her mod walks down
                local below = cell:getGridSquare(x, y, bz - 1)
                if below ~= nil and below:HasStairs() then
                    for _, dd in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                        local n = cell:getGridSquare(x + dd[1], y + dd[2], bz)
                        local nb = cell:getGridSquare(x + dd[1], y + dd[2], bz - 1)
                        -- (and no railing / wall between the landing and the stairs: the open end only)
                        local walled = false
                        if s0 and n then pcall(function() walled = n:isBlockedTo(s0) or s0:isBlockedTo(n) end) end
                        if n and n:getFloor() ~= nil and n:isFree(false) and not (nb and nb:HasStairs()) and not walled then
                            cands[#cands + 1] = { sq = n, d = (n:getX() - bx) ^ 2 + (n:getY() - by) ^ 2 }
                        end
                    end
                end
            end
        end
    end
    table.sort(cands, function(a, c) return a.d < c.d end)
    for i = 1, math.min(#cands, 4) do
        local c = cands[i]
        if c.sq == here then return c.sq end
        local ok, r = pcall(C.planRoute, here, c.sq)
        if ok and r then return c.sq end
    end
    return nil
end

local function walkThen(sq, after, anyWay)
    anyWay = anyWay or C.forceAnyWay
    local exact = C.exactNext C.exactNext = nil
    local b = body()
    -- never a spot over the stairs (the top step / the hole): she'd stand on the stairs under it forever
    if not anyWay then
        local overStairs = false
        pcall(function()
            local below = getCell():getGridSquare(sq:getX(), sq:getY(), sq:getZ() - 1)
            overStairs = (below ~= nil and below:HasStairs()) or sq:getFloor() == nil
        end)
        if overStairs then return false end
    end
    local far = b and math.abs(b:getZ() - sq:getZ()) > 0.5
    -- another floor: her own route to the stairs first (through the doors), then up / down them,
    -- then her own route again on that floor (see the walk tick: C.stairsTo)
    if b and far and not anyWay and C.planRoute then
        local st = stairsOnMyFloor(b, sq:getZ() > b:getZ())
        if not st then return false end   -- no stairs she can get to from here
        local target = sq
        return walkThen(st, function()
            C.stairsTo = { sq = target }
            C.dest = { x = target:getX() + 0.5, y = target:getY() + 0.5, z = target:getZ() }
            goSquare(target)
            C.route = nil
            C.phase, C.after, C.walkUntil = "walk", after, now() + secs(90)
            C.walkRetries = 0
        end, true)
    end
    -- same floor: she works out her own way there first, room to room, door by door (like you would).
    -- No way there = she doesn't even set off (no walking off, getting stuck and standing about).
    local plan = nil
    if b and not far and C.planRoute then
        local here = b:getCurrentSquare()
        local close = dist2(b:getX(), b:getY(), sq:getX() + 0.5, sq:getY() + 0.5) < 1.6 * 1.6
        if here and not close then
            local ok, r = pcall(C.planRoute, here, sq)
            if ok and r then plan = r
            elseif not anyWay then return false end   -- (anyWay: go anyway, her mod finds its own way)
        end
    end
    C.dest = { x = sq:getX() + 0.5, y = sq:getY() + 0.5, z = sq:getZ(), exact = exact }
    goSquare(sq)
    C.route = nil
    if plan and #plan.wps > 0 then
        C.route = plan
        local w = plan.wps[1]
        goTo(w.x, w.y, w.z)
    end
    C.phase, C.after, C.walkUntil = "walk", after, now() + secs(far and 180 or 90)
    C.walkRetries = 0
    return true
end
-- go and sit on a seat: on the same floor she walks there on her own route first (round the
-- furniture, through doors), then sits. Their sit job only has to do the last step.
function C.approachSeat(seat, onSat)
    local b, sq = body(), seat and seat:getSquare()
    if not (b and sq) then return false end
    local spot = besideSpot(seat)
    local sameFloor = math.abs(b:getZ() - sq:getZ()) < 0.5
    if spot and sameFloor and dist2(b:getX(), b:getY(), sq:getX() + 0.5, sq:getY() + 0.5) > 2.5 * 2.5 then
        return walkThen(spot, function()
            if sitOn(seat) then onSat() else endActivity() end
        end)
    end
    if sitOn(seat) then onSat() return true end
    return false
end
-- for the add-on files (StayWithMeExtras.lua): her activity list and a few helpers
C.A, C.walkThen, C.face, C.faceXY = A, walkThen, face, faceXY
C.walkThenAny = function(sq, after) return walkThen(sq, after, true) end   -- no route check (to you, back inside)

-- Lifestyle's own sounds (only played if Lifestyle is installed; safe if not)
local function sfx(name)
    if C.quiet then return nil end   -- "Keep it down": no noise from them at all
    local driving = false
    pcall(function() local v = getPlayer():getVehicle() driving = v ~= nil end)
    if driving then return nil end   -- you're in the car: no job sounds from her
    local b = body() if not b then return nil end
    local id = nil
    pcall(function() id = b:getEmitter():playSound(name) end)
    -- every sound gets a cap so nothing ever plays on and on (drinking: a couple of sips,
    -- sleep breathing: one breath, anything else: 25 s). Loops are stopped by their own job.
    if id then
        local n = tostring(name)
        local cap = 25000
        if n:find("Drinking", 1, true) then cap = 2500
        elseif n:find("Sleep", 1, true) then cap = 4000
        elseif n:find("Loop", 1, true) then cap = nil end
        if cap then
            C.cutSounds = C.cutSounds or {}
            table.insert(C.cutSounds, { id = id, at = getTimestampMs() + cap })
            if #C.cutSounds > 40 then table.remove(C.cutSounds, 1) end
        end
    end
    return id
end
Events.OnTick.Add(function()
    local list = C.cutSounds
    if not list or #list == 0 then return end
    local t = getTimestampMs()
    for i = #list, 1, -1 do
        if t >= list[i].at then
            local b = body()
            if b then pcall(function() b:getEmitter():stopSound(list[i].id) end) end
            table.remove(list, i)
        end
    end
end)
local function stopSfx(id)
    local b = body()
    if id and b then pcall(function() b:getEmitter():stopSound(id) end) end
end
local function isMan()
    local g = "female" pcall(function() g = BridgeData.genderOf(Bridge.store) end)
    return g == "male"
end
local function voice(kind)   -- e.g. "SingHum" -> WomanSingHum0X
    -- { woman, man } how many of each Lifestyle voice clip there are
    local counts = { SingHum = { 6, 6 }, Woohoo = { 3, 3 }, Tired = { 1, 1 }, Bored = { 2, 2 }, Embarrassed = { 1, 1 },
        DanceHappy = { 5, 4 }, Booing = { 3, 3 }, Depressed = { 4, 4 }, Frustrated = { 3, 3 }, Shooer = { 4, 3 },
        SingGood = { 2, 2 }, SingBad = { 3, 3 }, Cheer = { 4, 4 }, CheereeSigh = { 2, 2 }, LikeHMM = { 3, 3 },
        CuriousOH = { 4, 4 }, AgreeableUHU = { 3, 3 }, NegativeOOOU = { 4, 4 } }
    -- male voice for a man, female voice for a woman, nothing for anyone else
    if C.quiet then return end   -- "Keep it down": she still does everything, you just can't hear her
    local g = nil pcall(function() g = BridgeData.genderOf(Bridge.store) end)
    if g ~= "male" and g ~= "female" then return end
    local c = counts[kind] or { 1, 1 }
    local n = isMan() and c[2] or c[1]
    local pre = (kind == "Cheer" or kind == "CheereeSigh" or kind == "CheereeCry") and "SWM3D_" or ""
    sfx(pre .. (isMan() and "Man" or "Woman") .. kind .. string.format("%02d", 1 + ZombRand(n)))
end
C.voice = voice
-- a mood noise that isn't always the same one (cheer, laugh, hmm, sigh...)
function C.voiceAny(list) voice(list[1 + ZombRand(#list)]) end
local function bladderVoice() sfx(isMan() and "FullBladder01_M" or "FullBladder01_W") end
local function washSound() sfx("Tub_BodyClean" .. (1 + ZombRand(4))) end

-- ambient sound that repeats while an activity runs (mop strokes, splashes...)
local function ambient(list, every)
    C.amb = { list = list, every = secs(every), nextAt = now() }
end

-- undress for the shower/bath only, and dress again straight after (her clothes stay in her inventory)
local KEEP = { "MakeUp", "Bandage", "Wound", "Tattoo", "Hair", "Beard", "Body", "ZedDmg", "Skin" }
local function keepLoc(loc)
    loc = tostring(loc or "")
    for _, k in ipairs(KEEP) do if loc:find(k, 1, true) then return true end end
    return false
end
local function quietly(fn)
    local sp = BridgeSocial and BridgeSocial.speak
    local drop = BridgeInventory and BridgeInventory.dropIfNoRoom
    if sp then BridgeSocial.speak = function() end end
    if drop then BridgeInventory.dropIfNoRoom = function() end end
    pcall(fn)
    if sp then BridgeSocial.speak = sp end
    if drop then BridgeInventory.dropIfNoRoom = drop end
end
-- sandbox "Streamer mode": ticked (the default) = they stay dressed in the shower and bath.
-- Unticked = they undress to shower. Read live, so changing it takes effect straight away.
function C.decideUndress()
    local streamer = true
    pcall(function()
        local v = SandboxVars.SWMLife and SandboxVars.SWMLife.StreamerMode
        if v ~= nil then streamer = (v == true) end
    end)
    return not streamer
end

function C.undress()
    local clothesToo = C.decideUndress()   -- PG mode: clothes stay on, but the bags still come off
    local b = body() if not b or C.stripped then return end
    local off = {}
    pcall(function()
        local worn = b:getWornItems()
        for i = 0, worn:size() - 1 do
            local w = worn:get(i)
            local item, loc = w:getItem(), w:getLocation()
            local bag = instanceof(item, "InventoryContainer")
            if item and (bag or (clothesToo and instanceof(item, "Clothing"))) and not keepLoc(loc) then table.insert(off, item) end
        end
    end)
    if #off == 0 then return end
    local ids = {}
    quietly(function()
        for _, item in ipairs(off) do
            BridgeInventory.unwear(b, item)
            table.insert(ids, item:getID())
        end
    end)
    C.stripped = ids
    local p = getPlayer() if p then p:getModData().SWMStripped = ids end
end
function C.afterShower()
    voice("Shooer")
end
function C.redress()
    local b = body() if not b or not C.stripped then return end
    local inv = b:getInventory()
    local found = 0
    quietly(function()
        for _, id in ipairs(C.stripped) do
            local item = inv and inv:getItemById(id)
            if item then
                found = found + 1
                if not b:isEquippedClothing(item) then BridgeInventory.wear(b, item, true) end
            end
        end
    end)
    -- the save changed the clothes' ids (or they got moved): put on any clothes she has, one per body spot
    if found == 0 and inv then
        quietly(function()
            local used = {}
            local items = inv:getItems()
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                if instanceof(item, "Clothing") and not b:isEquippedClothing(item) then
                    local loc = tostring(item:getBodyLocation() or "")
                    if loc ~= "" and not used[loc] then
                        local busy = false
                        pcall(function() busy = b:getWornItem(item:getBodyLocation()) ~= nil end)
                        if not busy then used[loc] = true BridgeInventory.wear(b, item, true) end
                    end
                end
            end
        end)
        log("dressed again from her bag")
    end
    C.stripped = nil
    local p = getPlayer() if p then p:getModData().SWMStripped = nil end
end

local function isBath(o)
    local n = (prop(o, "CustomName") or ""):lower()
    return n:find("bath") ~= nil or n:find("tub") ~= nil
end

-- she's there: stop walking (her mod kept stepping toward the exact spot while the move played = twitching)
local function pinHere()
    local b = body() if not b then return end
    pcall(function()
        Bridge.target = nil
        local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = b:getX(), b:getY(), b:getZ() end
        BridgeMove.stopPath(b)
    end)
end
C.pinHere = pinHere
local function poseFor(anim, s) pinHere() Bridge.setPose(anim, s) C.phase, C.untilT = "pose", now() + secs(s) end
C.poseFor, C.sfx = poseFor, sfx
-- Lifestyle installed? Then she can use its bath / teeth animations (like you do)
local function hasLifestyle()
    if C.lsChecked ~= nil then return C.lsChecked end
    local yes = false
    pcall(function()
        local mods = getActivatedMods()
        yes = mods:contains("LifestyleHobbies") or mods:contains("\\LifestyleHobbies")
    end)
    C.lsChecked = yes
    return yes
end
C.hasLifestyle = hasLifestyle
-- a window she can actually look out of: no planks or metal sheet over it (bars are fine), curtains not shut
function C.canSeeOut(w)
    local ok = true
    pcall(function()
        for _, bar in ipairs({ w:getBarricadeOnSameSquare(), w:getBarricadeOnOppositeSquare() }) do
            if bar and not (bar.isMetalBar and bar:isMetalBar()) then ok = false end
        end
    end)
    if ok then
        pcall(function()
            local c = w:HasCurtains()
            if c and not c:IsOpen() then ok = false end
        end)
    end
    return ok
end

-- run a list of steps: walk somewhere (sq), face something, make sounds, hold a pose, next step
local function seq(steps, i)
    i = i or 1
    local st = steps[i]
    if not st then if steps.done then steps.done() end return end
    local function doPose()
        if st.fn then pcall(st.fn) end
        if st.face then face(st.face) elseif st.fx then faceXY(st.fx, st.fy) end
        if st.sound then sfx(st.sound) end
        if st.loop then C.loop = sfx(st.loop) end
        if st.amb then ambient(st.amb, st.every or 4) else C.amb = nil end
        if st.say and ZombRand(st.chance or 2) == 0 then say(st.say[1 + ZombRand(#st.say)]) end
        poseFor(st.pose, st.secs)
        C.after = function()
            C.amb = nil
            if st.loop and C.loop then stopSfx(C.loop) C.loop = nil end
            if st.endSound then sfx(st.endSound) end
            seq(steps, i + 1)
        end
    end
    if st.sq then return walkThen(st.sq, doPose) end
    doPose()
    return true
end

A.wander = function()
    local sq = randomFloor() if not sq then return false end
    return walkThen(sq, function()
        if ZombRand(3) == 0 then
            local emotes = { "ShiftWeight", "WipeBrow", "EmoteShrug", "PullAtCollar" }
            poseFor(emotes[1 + ZombRand(#emotes)], 4)
        else holdFacing() C.phase, C.untilT = "idle", now() + secs(rnd(1, 3)) end
    end)
end

-- potter about the rest of the house: wardrobes, drawers, shelves (upstairs too)
local POTTER = { "Where did I put that...", "Just grabbing something.", "Need a clean top.",
                 "I swear I left it up here.", "Sorting this mess out.", "Hmm, this'll do." }
local function isStorage(o)
    local t = nil
    pcall(function() local c = o:getContainer() if c then t = (c:getType() or ""):lower() end end)
    if not t then return false end
    return t == "wardrobe" or t == "dresser" or t == "sidetable" or t == "shelves" or t == "desk"
        or t == "bookshelf" or t == "filingcabinet" or t == "smallbox" or t == "metal_shelves"
        or t:find("locker") ~= nil or t == "toolcabinet" or t == "garagestorage"
end
-- the gym kit at home (treadmill, bench, weights): a solo session now and then
local function objName(o)
    local n = ""
    pcall(function()
        local sp = o:getSprite() n = (sp and sp:getName() or ""):lower()
        n = n .. " " .. (prop(o, "CustomName") or ""):lower() .. " " .. (prop(o, "GroupName") or ""):lower()
    end)
    return n
end
local function gymKind(o)
    local s0 = objName(o)
    if s0:find("treadmill") or s0:find("exercise bike") or s0:find("exercisebike") then return "run" end
    if s0:find("bench press") or s0:find("weight bench") or s0:find("weightbench") or s0:find("barbell")
        or s0:find("dumbbell") or s0:find("weights") or s0:find("squat rack") then return "lift" end
    return nil
end
local GYM = { "Gotta keep in shape.", "Quick workout.", "These muscles won't build themselves.", "Feel the burn!",
              "One more set...", "Leg day. Ugh." }
A.gym = function()
    local kit = pick(scanHouse(function(o) return gymKind(o) ~= nil end)) if not kit then return false end
    local spot = besideSpot(kit) if not spot then return false end
    local kind = gymKind(kit)
    return walkThen(spot, function()
        face(kit)
        if ZombRand(2) == 0 then say(GYM[1 + ZombRand(#GYM)]) end
        local move = kind == "run" and "SWMFitRun" or (ZombRand(2) == 0 and "SWMFitPress" or "SWMFitCurl")
        poseFor(move, rnd(40, 80))
        C.after = function() voice("Woohoo") poseFor("WipeBrow", 3) end
    end)
end
-- the gear: lockers, gun racks, the armoury - he checks it over and tidies it
local function isGear(o)
    local t = ""
    pcall(function() local c = o:getContainer() if c then t = (c:getType() or ""):lower() end end)
    local n = objName(o)
    return t:find("locker") ~= nil or t:find("gun") ~= nil or n:find("locker") ~= nil or n:find("gun rack") ~= nil
        or n:find("gunrack") ~= nil or n:find("armory") ~= nil or n:find("armoury") ~= nil or n:find("weapon rack") ~= nil
end
local GEAR = { "Checking the guns.", "Ammo count... could be better.", "Everything's where it should be.",
               "Better keep these clean.", "Let's see what we've got.", "Sorting the gear." }
A.gear = function()
    local o = pick(scanHouse(isGear)) if not o then return false end
    local spot = besideSpot(o) if not spot then return false end
    return walkThen(spot, function()
        face(o)
        sfx("DrawerWoodOpen")
        if ZombRand(2) == 0 then say(GEAR[1 + ZombRand(#GEAR)]) end
        poseFor("LootMid", rnd(10, 18))
        C.after = function() sfx("DrawerWoodClose") C.phase, C.untilT = "idle", now() + secs(rnd(2, 4)) end
    end)
end

-- sewing: mending clothes at a table indoors (needle and thread, a quiet job)
local SEW = { "Fixing the holes in this shirt.", "Needle, thread... ow. Found the needle.", "Nearly as good as new.",
              "My nan taught me this. She'd laugh at my stitches.", "One more patch and these jeans are done." }
local function isSewTable(o)
    local nm = "" pcall(function() nm = C.sprName(o):lower() end)
    if nm:find("picnic") then return false end
    return nm:find("table") ~= nil or prop(o, "IsTable") ~= nil or prop(o, "IsTableTop") ~= nil
end
A.sew = function()
    local list = {}
    for _, o in ipairs(scanHouse(isSewTable)) do if inRoom(o:getSquare()) then list[#list + 1] = o end end
    local t = pick(list) if not t then return false end
    local spot = besideSpot(t) if not spot then return false end
    return walkThen(spot, function()
        face(t)
        if ZombRand(2) == 0 then say(SEW[1 + ZombRand(#SEW)]) end
        poseFor("SWMSew", rnd(40, 80))
        C.after = function() C.phase, C.untilT = "idle", now() + secs(rnd(2, 4)) end
    end)
end

A.potter = function()
    local b = body() if not b then return false end
    local all, other = scanHouse(isStorage), {}
    for _, o in ipairs(all) do
        local q = o:getSquare()
        if q and inRoom(q) and math.abs(q:getZ() - b:getZ()) > 0.5 then table.insert(other, o) end
    end
    -- mostly another floor (upstairs / basement), sometimes this one
    local target = (#other > 0 and ZombRand(3) ~= 0) and pick(other) or pick(all)
    if not target then return false end
    local spot = besideSpot(target) if not spot then return false end
    return walkThen(spot, function()
        face(target)
        sfx("DrawerWoodOpen")
        if ZombRand(2) == 0 then say(POTTER[1 + ZombRand(#POTTER)]) end
        poseFor("LootMid", rnd(6, 12))
        C.after = function() sfx("DrawerWoodClose") C.phase, C.untilT = "idle", now() + secs(rnd(3, 8)) end
    end)
end

local function comfy(o)
    local nm = "" pcall(function() nm = C.sprName(o):lower() end)
    local cn = (prop(o, "CustomName") or ""):lower()
    return nm:find("sofa") or nm:find("couch") or nm:find("armchair") or cn:find("sofa") or cn:find("couch") or cn:find("armchair")
end
-- things in the house to have fun with (only if the house has them)
local FUN = {
    { key = "bar", test = function(n, cn) return (cn:find("bar") and not cn:find("barrel") and not cn:find("barb") and not cn:find("barric")) or n:find("barstool") or cn:find("stool") end,
      sit = true, sounds = { "DrinkingFromBottleGlass" },
      lines = { "Barkeep! ...Oh right. It's just me.", "Cheers! To surviving another day.", "Make it a double.",
                "I'm not drunk, I'm relaxed.", "One more and then I'll do the dishes. Maybe." } },
    { key = "computer", test = function(n, cn) return cn:find("computer") or n:find("computer") end,
      sounds = { "FortuneTeller_Typing1", "FortuneTeller_Typing2", "FortuneTeller_Typing3" },
      lines = { "Still no internet. Shocking.", "Solitaire it is, then.", "I was SO close to beating my high score.",
                "Remember emails? Me neither." } },
    { key = "arcade", test = function(n, cn) return n:find("arcade") or cn:find("arcade") or cn:find("pinball") end,
      sounds = { "Pong_HIT1", "Pong_HIT2", "Pong_BOUNCE1", "Pong_BOUNCE3" },
      lines = { "Come on, come on... YES!", "This machine is rigged.", "New high score! Write that down.", "One more go. Just one." } },
    -- (gym kit is only used WITH you, when you work out: see StayWithMeWorkout.lua)
    { key = "water", test = function(n, cn) return cn:find("water cooler") or cn:find("fountain") or cn:find("rain") or cn:find("water dispenser") end,
      sounds = { "Faucet_Common" },
      lines = { "Need to stay hydrated.", "Ahh, that's better.", "Water. The good stuff." } },
}
local function isFun(o)
    local n = "" pcall(function() n = C.sprName(o):lower() end)
    local cn = (prop(o, "CustomName") or ""):lower() .. " " .. (prop(o, "GroupName") or ""):lower()
    for _, f in ipairs(FUN) do if f.test(n, cn) then return true end end
    return false
end
local function funObjects()
    local found = {}
    for _, o in ipairs(scanHouse(isFun)) do
        local n = "" pcall(function() n = C.sprName(o):lower() end)
        local cn = (prop(o, "CustomName") or ""):lower() .. " " .. (prop(o, "GroupName") or ""):lower()
        for _, f in ipairs(FUN) do if f.test(n, cn) then found[#found + 1] = { o = o, f = f } break end end
    end
    return found
end
A.fun = function()
    local pickd = pick(funObjects())
    if not pickd then return false end
    local o, f = pickd.o, pickd.f
    if f.sit and isSeat(o) and sitOn(o) then
        if ZombRand(2) == 0 then line2(f.lines) end
        ambient(f.sounds, 12)
        C.phase, C.untilT, C.sitting = "sit", now() + secs(rnd(30, 60)), true
        C.after = function() C.amb = nil if ZombRand(2) == 0 then line2(f.lines) end end
        return true
    end
    local spot = besideSpot(o) if not spot then return false end
    return walkThen(spot, function()
        face(o)
        if ZombRand(2) == 0 then line2(f.lines) end
        ambient(f.sounds, f.key == "water" and 6 or 3)
        poseFor("LootMid", f.key == "water" and rnd(6, 10) or rnd(25, 45))
        C.after = function() C.amb = nil if ZombRand(3) == 0 then line2(f.lines) end end
    end)
end

A.couch = function()
    if C.couchBlockUntil and now() < C.couchBlockUntil then return false end
    -- the living room with the TV is her base: a sofa / armchair in the TV room first (any floor)
    local tvSeats, sofas = {}, {}
    for _, o in ipairs(scanHouse(isSeat)) do
        local q = o:getSquare()
        if q and inRoom(q) and C.roomHasTV and C.roomHasTV(o) then
            tvSeats[#tvSeats + 1] = o
            if comfy(o) then sofas[#sofas + 1] = o end
        end
    end
    -- skip a seat she just failed to sit on (stood in front of it instead)
    C.badSeats = C.badSeats or {}
    local function okSeat(list)
        local out = {}
        for _, o in ipairs(list) do
            local bad = C.badSeats[o]
            if not (bad and now() - bad < secs(600)) then out[#out + 1] = o end
        end
        return out
    end
    -- last resort: a sofa / armchair anywhere in THIS house (never a dining or kitchen chair, unless
    -- the house has no comfy seat at all)
    local inHouse, anySeat = {}, {}
    for _, o in ipairs(scanHouse(isSeat)) do
        if inRoom(o:getSquare()) then
            anySeat[#anySeat + 1] = o
            if comfy(o) then inHouse[#inHouse + 1] = o end
        end
    end
    if #inHouse == 0 then inHouse = anySeat end
    local seat = pick(okSeat(sofas)) or pick(okSeat(tvSeats)) or pick(okSeat(inHouse))
    if not seat then return false end
    pcall(function()
        local q = seat:getSquare()
        log("couch: " .. #sofas .. " sofas by a TV, picked " .. q:getX() .. "," .. q:getY() .. "," .. q:getZ()
            .. ((C.roomHasTV and C.roomHasTV(seat)) and " (TV room)" or " (no TV in that room)"))
    end)
    local tv = C.roomHasTV and C.roomHasTV(seat)
    -- you switched the TV off a little while ago: leave it off (they read instead)
    if tv and C.tvOffByYouAt and now() - C.tvOffByYouAt < secs(1200) then tv = false end
    -- TV's off: walk over and switch it on first (not by magic from the sofa), then sit down
    if tv and not C.couchTvDone then
        local on = false pcall(function() on = tv:getDeviceData():getIsTurnedOn() end)
        if not on then
            local spot = besideSpot(tv)
            if spot then
                local tvObj = tv
                return walkThen(spot, function()
                    face(tvObj)
                    poseFor("LootMid", 1.5)
                    C.after = function()
                        pcall(function() C.tvOn(tvObj) end)
                        C.couchTvDone = true
                        local ok, started = pcall(A.couch)
                        C.couchTvDone = nil
                        if not (ok and started) then endActivity() end
                    end
                end)
            end
        end
    end
    local function sitThere(seatX, tvX)
        return function()
            C.couchSeat = seatX
            if ZombRand(2) == 0 then line("rest") end
            if tvX and C.tvOn and not C.tvOn(tvX) then tvX = false end   -- no power: no TV, a book instead
            C.tvSit = tvX and true or false
            C.phase, C.untilT, C.sitting = "sit", now() + secs(tvX and rnd(90, 180) or rnd(45, 90)), true
            C.after = function() if C.situational then C.situational("getUp") end end
            -- with Lean & Lie installed she may lean back or lie down on it, like you can
            -- (no leaning back / lying across seats: he sits properly)
        end
    end
    if C.approachSeat(seat, sitThere(seat, tv)) then return true end
    -- can't get to that one: try the other seats (TV room first) before giving up
    local tries, triedSeat = 0, { [seat] = true }
    for _, list in ipairs({ okSeat(sofas), okSeat(tvSeats), okSeat(inHouse) }) do
        for _, o in ipairs(list) do
            if not triedSeat[o] and tries < 5 then
                triedSeat[o], tries = true, tries + 1
                local t2 = C.roomHasTV and C.roomHasTV(o)
                if t2 and C.tvOffByYouAt and now() - C.tvOffByYouAt < secs(1200) then t2 = false end
                if C.approachSeat(o, sitThere(o, t2)) then return true end
            end
        end
    end
    return false
end

-- lie IN the bed like you do (the game's own in-bed clips). Puts her across both halves
-- of the bed, facing along it. C.BED_FLIP = true turns her round if she lies the wrong way.
C.BED_FLIP = false
function C.bedLie(bed, anim, seconds, viaPoseFor)
    local b, sq = body(), bed and bed:getSquare()
    if not b or not sq then return false end
    local cell, x, y, z = getCell(), sq:getX(), sq:getY(), sq:getZ()
    local ox, oy = nil, nil
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local s2 = cell:getGridSquare(x + d[1], y + d[2], z)
        if s2 then
            local objs = s2:getObjects()
            for i = 0, objs:size() - 1 do
                if isBed(objs:get(i)) then ox, oy = x + d[1], y + d[2] break end
            end
        end
        if ox then break end
    end
    local px, py = x + 0.5, y + 0.5
    if ox then px, py = (x + ox) / 2 + 0.5, (y + oy) / 2 + 0.5 end
    -- a double bed (2 x 2 squares): lie in the middle of it, along the way the bed faces
    local dbl = nil
    pcall(function()
        local found = {}
        for dx = -1, 1 do for dy = -1, 1 do
            local s2 = cell:getGridSquare(x + dx, y + dy, z)
            local objs = s2 and s2:getObjects()
            for i = 0, (objs and objs:size() or 0) - 1 do
                if isBed(objs:get(i)) then found[#found + 1] = { x + dx, y + dy } break end
            end
        end end
        if #found < 4 then return end
        -- the 2 x 2 block that holds this square
        for _, c in ipairs({ { 0, 0 }, { -1, 0 }, { 0, -1 }, { -1, -1 } }) do
            local x0, y0 = x + c[1], y + c[2]
            local n = 0
            for _, f in ipairs(found) do if f[1] >= x0 and f[1] <= x0 + 1 and f[2] >= y0 and f[2] <= y0 + 1 then n = n + 1 end end
            if n == 4 then dbl = { x0 + 1, y0 + 1 } break end
        end
    end)
    local fdir = ({ N = { 0, -1 }, S = { 0, 1 }, E = { 1, 0 }, W = { -1, 0 } })[tostring(prop(bed, "Facing") or "")]
    if dbl then px, py = dbl[1], dbl[2] end
    -- where she gets out again afterwards: the free spot she walked up to (never stuck stood on the mattress)
    pcall(function()
        local ex, ey = b:getX(), b:getY()
        local sp = besideSpot(bed)
        if sp then ex, ey = sp:getX() + 0.5, sp:getY() + 0.5 end
        C.bedExit = { x = ex, y = ey, z = z }
    end)
    pcall(function() b:setX(px) b:setY(py) b:setZ(z) b:setLastX(px) b:setLastY(py) end)
    -- she stays in the bed: no walking back to the spot beside it (that slid her off, still lying down)
    pcall(function()
        Bridge.target = nil
        local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = px, py, z end
        BridgeMove.stopPath(b)
    end)
    C.inBedUntil = now() + secs((seconds or 30) + 2)
    local tchDir = nil
    pcall(function() if TchAL and TchAL.getLieDownDirection then tchDir = TchAL.getLieDownDirection(bed) end end)
    if tchDir and not (dbl and fdir) then
        pcall(function() b:faceDirection(tchDir) end)
        pcall(function() local v = b:getForwardDirection() C.faceX, C.faceY = px + v:getX() * 3, py + v:getY() * 3 end)
    elseif dbl and fdir then
        -- feet towards the way the bed faces, head at the headboard
        local tx, ty = px + fdir[1] * 3, py + fdir[2] * 3
        if C.BED_FLIP then tx, ty = px - fdir[1] * 3, py - fdir[2] * 3 end
        pcall(function() BridgeMove.turnToward(b, tx, ty, 180) end)
        pcall(function() b:faceLocationF(tx, ty) end)
        C.faceX, C.faceY = tx, ty   -- (the don't-stare-at-you code keeps her facing this way, not the old spot)
        log("double bed: facing " .. tostring(prop(bed, "Facing")))
    elseif ox then
        local tx, ty = ox + 0.5, oy + 0.5
        if C.BED_FLIP then tx, ty = x + 0.5 - (ox - x), y + 0.5 - (oy - y) end
        pcall(function() BridgeMove.turnToward(b, tx, ty, 180) end)
        C.faceX, C.faceY = tx, ty
    end
    if viaPoseFor then poseFor(anim, seconds) else Bridge.setPose(anim, seconds) end
    return true
end

-- relationship: "together" (they share your bed) or "friends" (their own bed / room).
-- The sandbox can force "Just friends only" (PvP servers). Default: friends.
function C.relationship()
    local mode = 1
    pcall(function() mode = SandboxVars.SWMLife.Relationship or 1 end)
    if mode == 2 then return "friends", false end
    local p = getPlayer()
    local together = p and p:getModData().SWMTogether == true
    return together and "together" or "friends", true
end
local function bedAt(rec)
    if not rec then return nil end
    local sq = getCell():getGridSquare(rec[1], rec[2], rec[3])
    if not sq then return nil end
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do if isBed(objs:get(i)) then return objs:get(i) end end
    return nil
end
C.bedAt = bedAt
A.sleep = function()
    local beds = scanHouse(isBed)
    local p, b = getPlayer(), body()
    local rel = C.relationship()
    local md = p and p:getModData() or {}
    local bed = bedAt(md.SWMHerBed)   -- "This is your bed": always that one
    -- no bed given to her (and not sharing yours): she dozes off on the sofa or a chair instead
    if not bed and not md.SWMTheirBed and not (rel == "together" and C.youBed) then
        local seats = {}
        for _, o in ipairs(scanHouse(isSeat)) do if comfy(o) and inRoom(o:getSquare()) then seats[#seats + 1] = o end end
        if #seats == 0 then for _, o in ipairs(scanHouse(isSeat)) do if inRoom(o:getSquare()) then seats[#seats + 1] = o end end end
        local seat = pick(seats)
        if seat and sitOn(seat) then
            line("sleep")
            voice("Tired")
            local g = nil pcall(function() g = BridgeData.genderOf(Bridge.store) end)
            if g == "male" or g == "female" then ambient({ g == "male" and "VoiceMaleSleep" or "VoiceFemaleSleep" }, 12) end
            C.phase, C.untilT, C.sitting = "sit", now() + secs(rnd(90, 200)), true
            C.after = function() C.amb = nil if ZombRand(2) == 0 then say(({ "Ow, my neck.", "Fell asleep in the chair again...", "Who needs a bed anyway." })[1 + ZombRand(3)]) end end
            return true
        end
    end
    if bed then
        -- (her own bed, set by you)
    elseif rel == "together" then
        -- your bed (where you last slept)
        bed = bedAt(C.youBed)
    else
        -- their own room: the bed you showed them ("This is your room"), else a bed away from yours
        bed = bedAt(p and p:getModData().SWMTheirBed)
        if not bed then
            local yourRoom = nil
            pcall(function() yourRoom = getCell():getGridSquare(C.youBed[1], C.youBed[2], C.youBed[3]):getRoom() end)
            local far, fd = nil, -1
            for _, o in ipairs(beds) do
                local q = o:getSquare()
                if q and (yourRoom == nil or q:getRoom() ~= yourRoom) then
                    local d = C.youBed and (dist2(q:getX(), q:getY(), C.youBed[1], C.youBed[2]) + math.abs(q:getZ() - C.youBed[3]) * 400) or ZombRand(100)
                    if d > fd then far, fd = o, d end
                end
            end
            bed = far
        end
    end
    if not bed then
        -- near your bed (not in it), else near you, else near her
        local ref = C.youBed or (p and { p:getX(), p:getY(), p:getZ() }) or (b and { b:getX(), b:getY(), b:getZ() })
        local bd = 1e9
        for _, o in ipairs(beds) do
            local q = o:getSquare()
            if q and ref then
                local same = C.youBed and q:getX() == math.floor(ref[1]) and q:getY() == math.floor(ref[2]) and q:getZ() == math.floor(ref[3])
                local d = dist2(q:getX(), q:getY(), ref[1], ref[2]) + math.abs(q:getZ() - ref[3]) * 400
                if not same and d < bd then bed, bd = o, d end
            end
        end
    end
    bed = bed or pick(beds)
    if not bed then return false end
    local spot = besideSpot(bed) if not spot then return false end
    line("sleep")
    voice("Tired")
    return walkThen(spot, function()
        local d = rnd(90, 240)
        C.bedLie(bed, "SWMBedAsleep", d, true)
        -- soft sleeping sounds now and then (the game's own sleep breathing, his or hers)
        local g = nil pcall(function() g = BridgeData.genderOf(Bridge.store) end)
        if g == "male" or g == "female" then
            ambient({ g == "male" and "VoiceMaleSleep" or "VoiceFemaleSleep" }, 12)
        end
        -- lies awake for a bit before getting up
        C.after = function() C.amb = nil C.bedLie(bed, "SWMBedAwake", rnd(6, 15), true) end
    end)
end

A.shower = function()
    local b = body() if not b then return false end
    local dirty = 0 pcall(function() dirty = BridgeWash.dirtyParts(b) end)
    local hasShower = #scanHouse(isShower) > 0
    if dirty > 0 and BridgeWash and BridgeWash.start and not hasShower then
        line("shower")
        local res = "" pcall(function() res = tostring(BridgeWash.start("chill")) end)
        if not res:find("no ") and not res:find("clean") then
            C.phase, C.untilT = "wash", now() + secs(120)
            C.needs.hygiene = 0
            save()
            return true
        end
    end
    local spot_o = pick(scanHouse(isShower)) or pick(scanHouse(isSink)) if not spot_o then return false end
    -- tight bathrooms: if there's no free square beside it, use the shower / bath square itself
    local spot = besideSpot(spot_o) or (isShower(spot_o) and spot_o:getSquare()) if not spot then return false end
    local inShower = isShower(spot_o)
    line("shower")
    return walkThen(spot, function()
        local outX, outY = nil, nil   -- where she stood before getting in: she steps back out there after
        if inShower then
            C.undress()
            local b, sq = body(), spot_o:getSquare()
            if b and sq then
                pcall(function()
                    -- step back out onto the free square she walked to (its middle), never into a wall
                    outX, outY = spot:getX() + 0.5, spot:getY() + 0.5
                    if spot == sq then outX, outY = b:getX(), b:getY() end
                    local tx, ty = sq:getX() + 0.5, sq:getY() + 0.5
                    b:setX(tx) b:setY(ty) b:setLastX(tx) b:setLastY(ty)
                end)
                -- a bath is two squares long: sit facing along it (not sideways into the wall)
                if isBath(spot_o) then
                    pcall(function()
                        local x, y, z = sq:getX(), sq:getY(), sq:getZ()
                        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                            local s2 = getCell():getGridSquare(x + d[1], y + d[2], z)
                            local objs = s2 and s2:getObjects()
                            local found = false
                            for i = 0, (objs and objs:size() or 0) - 1 do if isBath(objs:get(i)) then found = true end end
                            if found then
                                -- facing along the tub, towards its other half (tested: the other way was back to front)
                                faceXY(x + 0.5 + d[1] * 3, y + 0.5 + d[2] * 3)
                                pcall(function() BridgeMove.turnToward(b, x + 0.5 + d[1] * 3, y + 0.5 + d[2] * 3, 180) end)
                                break
                            end
                        end
                    end)
                end
            end
        else face(spot_o) end
        local function stepOut()
            local b = body()
            if b and outX then
                pcall(function() if Bridge.pose then Bridge.setPose(nil) end end)
                pcall(function() b:setX(outX) b:setY(outY) b:setLastX(outX) b:setLastY(outY) end)
                pcall(function() Bridge.target = nil local st = Bridge.store if st then st.waitX, st.waitY = outX, outY end end)
                C.faceX, C.faceY = nil, nil
            end
        end
        if inShower and isBath(spot_o) and hasLifestyle() then
            -- a proper bath, with Lifestyle's own in-the-tub animations: soak, wash arms, wash face
            line("bath")
            sfx("Tub_Common_Fill")
            ambient({ "Tub_Splash1", "Tub_Splash2", "Tub_Splash3", "Tub_Splash4", "Tub_BodyClean1", "Tub_BodyClean2" }, 9)
            poseFor("SWMTubRest", rnd(30, 50))
            C.after = function()
                poseFor("SWMTubWash", rnd(15, 25))
                C.after = function()
                    poseFor("SWMTubFace", rnd(10, 15))
                    C.after = function()
                        C.amb = nil
                        sfx("Tub_End")
                        C.redress()
                        stepOut()
                        if ZombRand(2) == 0 then voice("Woohoo") else C.afterShower() end
                        poseFor("ShiftWeight", 3)
                    end
                end
            end
        elseif inShower and isBath(spot_o) then   -- a bath tub is always a bubble bath, never a stand-up shower
            line("bath")                                  -- bubble bath
            sfx("Tub_Common_Fill")
            ambient({ "Tub_Splash1", "Tub_Splash2", "Tub_Splash3", "Tub_Splash4", "Tub_BodyClean1", "Tub_BodyClean2" }, 9)
            poseFor("Sit", rnd(60, 120))
            C.after = function()
                C.amb = nil
                sfx("Tub_End")
                C.redress()
                stepOut()
                if ZombRand(2) == 0 then voice("Woohoo") else C.afterShower() end
                poseFor("ShiftWeight", 3)
            end
        elseif inShower then                              -- quick shower
            sfx("Shower_Start")
            C.loop = sfx("Shower_Common_Loop")
            if ZombRand(2) == 0 then voice("SingHum") end
            ambient({ "Tub_BodyClean1", "Tub_BodyClean2", "Tub_BodyClean3", "Tub_BodyClean4" }, 12)
            -- a proper shower: soap up, rinse the face and hair, scrub again (not just a face wash)
            poseFor("SWMShowerScrub", rnd(12, 18))
            C.after = function()
              poseFor("WashFace", rnd(8, 12))
              C.after = function()
               poseFor("SWMShowerScrub", rnd(10, 15))
               C.after = function()
                C.amb = nil
                stopSfx(C.loop) C.loop = nil
                sfx("Shower_End")
                C.redress()
                stepOut()
                if ZombRand(3) == 0 then voice("Woohoo") else C.afterShower() end
                poseFor("ShiftWeight", 3)
               end
              end
            end
        else                                              -- just a sink wash
            washSound()
            poseFor("WashFace", rnd(15, 25))
        end
        C.needs.hygiene = 0
        save()
    end)
end

local MEAL = { { "Eating", "Eating", "Swallowing" }, { "EatingSoup", "EatingSoup", "Swallowing" },
               { "EatingCrispy", "EatingCrispy", "Swallowing" }, { "EatingMushy", "EatingFruit", "Swallowing" } }
-- the bites: each one cut short (about 1.5s), a few seconds apart
local eatTick = 0
Events.OnTick.Add(function()
    eatTick = eatTick + 1
    if (eatTick + 59) % 15 ~= 0 then return end
    local E = C.eating if not E then return end
    local t = now()
    if E.stopAt and t >= E.stopAt then stopSfx(E.id) E.id, E.stopAt = nil, nil end
    if not C.on or (C.act ~= "cook" and C.act ~= "snack") then
        if E.id then stopSfx(E.id) end
        C.eating = nil
        return
    end
    if t >= E.nextAt and not E.id then
        if E.left <= 0 then C.eating = nil return end
        E.left = E.left - 1
        E.id = sfx(E.bite)
        E.stopAt = t + secs(1.5)
        E.nextAt = t + secs(rnd(4, 7))
        if E.mmm and E.left <= 1 then E.mmm = false voice("LikeHMM") end
    end
end)

local function sitToEat()
    -- the closest seat to where she cooked (kitchen / dining room), not a random one in the house
    local b, seat, bd = body(), nil, 12 * 12
    if b then
        for _, o in ipairs(scan(isSeat)) do
            local q = o:getSquare()
            if q and math.abs(q:getZ() - b:getZ()) < 0.5 then
                local d = dist2(q:getX(), q:getY(), b:getX(), b:getY())
                if d < bd then seat, bd = o, d end
            end
        end
    end
    -- the cooking's done: its sounds stop (no frying noises while she walks to the table)
    C.amb = nil
    if C.loop then stopSfx(C.loop) C.loop = nil end
    line("eat")
    local function startEating()
        -- a few short bites from her (not one long loop), and an "mmm"
        C.eating = { bite = ZombRand(3) == 0 and "SWM_EatSoup" or "SWM_Eat", nextAt = now() + secs(2), left = rnd(3, 5), mmm = true }
    end
    -- walk to the chair (her own route round the table), sit, then eat
    if seat and C.approachSeat(seat, function()
        startEating()
        C.phase, C.untilT, C.sitting = "sit", now() + secs(rnd(18, 30)), true
    end) then
        C.ateAt = worldHours()
        return
    end
    startEating()
    do
        poseFor("LootMid", rnd(8, 12))   -- no chair: eats standing at the counter (never on the floor)
    end
    C.ateAt = worldHours()
end

local function nearestTo(list, o, maxD)
    local sq = o and o:getSquare() if not sq then return nil end
    local best, bd = nil, (maxD or 99) ^ 2
    for _, x in ipairs(list) do
        local xs = x:getSquare()
        if xs and x ~= o then
            local d = dist2(xs:getX(), xs:getY(), sq:getX(), sq:getY())
            if d < bd then best, bd = x, d end
        end
    end
    return best
end
local COOK = {
    fridge = { "What have we got...", "Ooh, there's still some of this left.", "Hmm, use this before it goes off." },
    prep   = { "Chop chop.", "Where's the good knife?", "Don't watch me cook, it's embarrassing." },
    stove  = { "Smells good, right?", "Bit more salt...", "Don't let me burn this.", "Dinner in five!",
               "Mmm, nearly there.", "Who needs restaurants anyway." },
}
A.cook = function()
    local stove = pick(scan(isStove)) if not stove then return false end
    local sSpot = besideSpot(stove) if not sSpot then return false end
    line("cook")
    local steps = {}
    local fridge = nearestTo(scan(isFridge), stove, 10)
    local fSpot = fridge and besideSpot(fridge)
    if fSpot then
        table.insert(steps, { sq = fSpot, face = fridge, sound = "OpenFridge", endSound = "CloseFridge",
            pose = "LootMid", secs = rnd(4, 6), say = COOK.fridge, chance = 3 })
    end
    local sink = nearestTo(scan(isSink), stove, 6)
    local kSpot = sink and besideSpot(sink)
    if kSpot then
        table.insert(steps, { sq = kSpot, face = sink, sound = "DrawerWoodOpen", endSound = "DrawerWoodClose",
            amb = { "SliceFood", "Chop", "SliceFood" }, every = 3.5, pose = "LootMid", secs = rnd(6, 10), say = COOK.prep, chance = 3 })
    end
    table.insert(steps, { sq = sSpot, face = stove, sound = "ToggleStove", endSound = "ToggleStove",
        loop = ZombRand(2) == 0 and "FryingFood" or "BoilingFood",
        amb = { "KnobSwitch", "AddFoodSmall", "StoveDoorOpen", "AddFoodMedium" }, every = 7,
        pose = "LootMid", secs = rnd(25, 40), say = COOK.stove, chance = 2 })
    steps.done = sitToEat   -- then sit down and eat
    return seq(steps)
end

A.snack = function()
    local fridge = pick(scan(isFridge)) if not fridge then return false end
    local spot = besideSpot(fridge) if not spot then return false end
    line("snack")
    return walkThen(spot, function()
        face(fridge)
        poseFor("LootMid", 5)
        C.after = sitToEat
    end)
end

A.loo = function()
    local toilet = pick(scanHouse(isToilet)) if not toilet then return false end
    local spot = besideSpot(toilet) if not spot then return false end
    line("loo")
    bladderVoice()
    return walkThen(spot, function()
        local b, sq = body(), toilet:getSquare()
        if b and sq then pcall(function() local tx, ty = sq:getX() + 0.5, sq:getY() + 0.5 b:setX(tx) b:setY(ty) b:setLastX(tx) b:setLastY(ty) end) end
        -- sit the way the toilet faces (its sprite says N/S/E/W), back to the cistern
        local fx, fy = nil, nil
        pcall(function()
            local f = prop(toilet, "Facing")
            local dirs = { N = { 0, -1 }, S = { 0, 1 }, E = { 1, 0 }, W = { -1, 0 } }
            local d = f and dirs[f]
            if d then fx, fy = sq:getX() + 0.5 + d[1] * 3, sq:getY() + 0.5 + d[2] * 3 end
            -- no Facing on the sprite: the cistern is on the wall side, so face the open side
            if not d then
                local best = nil
                for _, k in ipairs({ "N", "S", "E", "W" }) do
                    local v = dirs[k]
                    local fwd = getCell():getGridSquare(sq:getX() + v[1], sq:getY() + v[2], sq:getZ())
                    local back = getCell():getGridSquare(sq:getX() - v[1], sq:getY() - v[2], sq:getZ())
                    local open = fwd and not sq:isBlockedTo(fwd)
                    local wall = (not back) or sq:isBlockedTo(back)
                    if open and wall then best = v break end
                    if open and not best then best = v end
                end
                if best then fx, fy = sq:getX() + 0.5 + best[1] * 3, sq:getY() + 0.5 + best[2] * 3 end
            end
            log("toilet facing: " .. tostring(f) .. " -> " .. tostring(fx) .. "," .. tostring(fy))
        end)
        if not fx and spot then fx, fy = spot:getX() + 0.5, spot:getY() + 0.5 end
        if b and fx then faceXY(fx, fy) pcall(function() BridgeMove.turnToward(b, fx, fy, 180) end) end
        poseFor("SitChair", rnd(15, 30))
        C.needs.bladder = 0
        save()
        -- a sigh of relief like you do (her own voice)
        pcall(function() sfx(b:isFemale() and "VoiceFemaleSighReliefed" or "VoiceMaleSighReliefed") end)
        C.after = function()
            -- the flush plays from the toilet itself (a short one-off), so it never gets stuck on her
            local fl = ({ "Toilet_Flush_Cheap", "Toilet_Flush_Fancy", "Toilet_Flush_Wooden" })[1 + ZombRand(3)]
            if not C.quiet then
                local ok = pcall(function() getWorld():getFreeEmitter(sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ()):playSound(fl) end)
                if not ok then sfx(fl) end
            end
            local sink = nil
            for _, k in ipairs(scanHouse(isSink)) do if k:getSquare() and toilet:getSquare() and k:getSquare():getZ() == toilet:getSquare():getZ() and (not sink or math.abs(k:getX() - toilet:getX()) + math.abs(k:getY() - toilet:getY()) < math.abs(sink:getX() - toilet:getX()) + math.abs(sink:getY() - toilet:getY())) then sink = k end end
            local s2 = sink and besideSpot(sink)
            if s2 then walkThen(s2, function() face(sink) poseFor("WashFace", 6) end) else endActivity() end
        end
    end)
end

A.laundry = function()
    local b = body() if not b then return false end
    local dirty = 0 pcall(function() dirty = BridgeWash.dirtyGear(b) end)
    if type(dirty) == "table" then dirty = #dirty end
    if (dirty or 0) > 0 then
        local res = "" pcall(function() res = tostring(BridgeWash.start("laundry")) end)
        if not res:find("no ") and not res:find("clean") then
            line("laundry")
            C.phase, C.untilT = "wash", now() + secs(120)
            return true
        end
    end
    local function is(cls) return function(o) local y = false pcall(function() y = instanceof(o, cls) end) return y end end
    local combo = pick(scan(is("IsoCombinationWasherDryer")))
    local washer = pick(scan(is("IsoClothingWasher")))
    local dryer = pick(scan(is("IsoClothingDryer")))
    local LAUN = { "Washer's stuck again...", "Why is there always one sock missing?", "These need a proper wash.",
                   "Fold, fold, fold..." }
    if combo or washer then
        local steps = {}
        local m = combo or washer
        local s1 = besideSpot(m)
        if s1 then
            table.insert(steps, { sq = s1, face = m, loop = "ClothingWasherRunning", pose = "LootLow", secs = rnd(8, 12), say = LAUN, chance = 2 })
            if combo then
                table.insert(steps, { face = m, loop = "ClothingDryerRunning", pose = "LootMid", secs = rnd(6, 10) })
            elseif dryer and besideSpot(dryer) then
                table.insert(steps, { sq = besideSpot(dryer), face = dryer, loop = "ClothingDryerRunning", pose = "LootMid", secs = rnd(6, 10) })
            end
            line("laundry")
            return seq(steps)
        end
    end
    local sink = pick(scan(isSink)) if not sink then return false end
    local spot = besideSpot(sink) if not spot then return false end
    line("laundry")
    return walkThen(spot, function()
        face(sink)
        ambient({ "Clean_Sponge1", "Clean_Sponge2", "Clean_Sponge3", "Clean_Sponge4" }, 3)
        poseFor("NA_ScrubWallSponge", rnd(15, 30))
    end)
end

-- she "smokes": the game's own smoking animation (added by this patch)
local function smokePose(seconds)
    line("lightUp")
    poseFor("SWMSmoke", seconds)
end

-- smoke spot just outside a real outside door, so she walks out the door (not a window)
local function doorOutsideSpot()
    local cell = getCell()
    local best, bestD = nil, 1e9
    local R = C.RADIUS + 6
    -- the outside doors are usually on the ground floor: from a basement or upstairs, look there too
    local zs = { C.cz }
    if C.cz ~= 0 then zs[2] = 0 end
    for _, z in ipairs(zs) do
    -- from a basement / bunker the way out can be a long way off across the ground floor: look wider there
    local Rz = (z ~= C.cz) and math.max(R, 45) or R
    for x = C.cx - Rz, C.cx + Rz do
        for y = C.cy - Rz, C.cy + Rz do
            local sq = cell:getGridSquare(x, y, z)
            if sq then
                local objs = sq:getObjects()
                for i = 0, objs:size() - 1 do
                    local o = objs:get(i)
                    if o and (instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor())) then
                        local a, b2 = nil, nil
                        pcall(function() a, b2 = o:getSquare(), o:getOppositeSquare() end)
                        local out = (a and not inRoom(a) and a) or (b2 and not inRoom(b2) and b2) or nil
                        local inn = (a and inRoom(a) and a) or (b2 and inRoom(b2) and b2) or nil
                        -- a locked door is fine from the inside (she lives here and unlocks it); boarded up is not
                        local locked = false pcall(function() locked = C.boarded(o) end)
                        -- not garage doors
                        pcall(function() if IsoDoor.getGarageDoorIndex(o) > 0 then locked = true end end)
                        if out and inn and not locked then
                            -- step one more tile away from the door if we can
                            local dx, dy = out:getX() - inn:getX(), out:getY() - inn:getY()
                            local far = cell:getGridSquare(out:getX() + dx, out:getY() + dy, z)
                            -- a porch (roofed, not a room) is a fine smoking spot too.
                            -- Two steps out (clear of the open door), not off down the garden; one step if that's all there is
                            local farOk = far and not inRoom(far) and far:isFree(false) and not out:isBlockedTo(far)
                            local spot = farOk and far or out
                            local me = body()
                            local d = (me and dist2(x, y, me:getX(), me:getY()) or dist2(x, y, C.cx, C.cy)) + math.abs(z - C.cz) * 100
                            if spot:isFree(false) and d < bestD then best, bestD = spot, d C.smokeInside = inn end
                        end
                    end
                end
            end
        end
    end
    end
    return best
end

-- only ever out through a real, usable door (never a window or a rope), and only if it's safe out there
local function outsideSpot()
    local viaDoor = doorOutsideSpot()
    if viaDoor and safeAt(viaDoor:getX(), viaDoor:getY(), 25) then return viaDoor end
    return nil
end
C.hasWayOut = function() return doorOutsideSpot() ~= nil end

local INSIDE_SMOKE = { "Can't get out, I'll just have one in here.", "Sorry, smoking indoors. Just this once.",
                       "Not going out there. I'll open... no, I won't.", "Don't tell anyone I smoked inside." }
local function smokeIndoors()
    -- by the nearest window that isn't boarded up (and that she can stand by), else right where she is
    local me = body()
    local w, spot, bd = nil, nil, 1e18
    for _, o in ipairs(scan(function(o) return instanceof(o, "IsoWindow") end)) do
        local boarded = not C.canSeeOut(o)
        local sp = (not boarded) and besideSpot(o) or nil
        if sp and me then
            local d = dist2(me:getX(), me:getY(), sp:getX(), sp:getY()) + math.abs(sp:getZ() - me:getZ()) * 400
            if d < bd then w, spot, bd = o, sp, d end
        end
    end
    say(INSIDE_SMOKE[1 + ZombRand(#INSIDE_SMOKE)])
    if spot then return walkThen(spot, function() face(w) smokePose(rnd(40, 70)) end) end
    smokePose(rnd(40, 70))
    return true
end

-- no door out she can get to (locked in, boarded, blocked, the route can't find one): a window she can climb.
-- Only a clean window (no planks / bars / sheet), not locked, on her floor, with the outside safe.
local function windowOut()
    local me = body() if not me then return nil end
    local here = me:getCurrentSquare()
    local cell = getCell()
    local best, bd = nil, 1e18
    for _, o in ipairs(scan(function(o) return instanceof(o, "IsoWindow") end)) do
        pcall(function()
            if C.boarded(o) then return end
            if o.isLocked and o:isLocked() and not o:IsOpen() then return end
            if o.isPermaLocked and o:isPermaLocked() then return end
            local a, b2 = o:getSquare(), o:getOppositeSquare()
            if not (a and b2) or math.abs(a:getZ() - me:getZ()) > 0.5 then return end
            local inn = (inRoom(a) and a) or (inRoom(b2) and b2) or nil
            local out = (not inRoom(a) and a) or (not inRoom(b2) and b2) or nil
            if not (inn and out) then return end
            -- one more step away from the wall outside, so she's properly out
            local dx, dy = out:getX() - inn:getX(), out:getY() - inn:getY()
            local far = cell:getGridSquare(out:getX() + dx, out:getY() + dy, out:getZ())
            local spot = (far and not inRoom(far) and far:isFree(false)) and far or out
            if not spot:isFree(false) then return end
            if not safeAt(spot:getX(), spot:getY(), 25) then return end
            local keep = C.routeFailAt
            local can = here == inn or not C.planRoute or C.planRoute(here, inn)
            C.routeFailAt = keep
            if not can then return end
            local d = dist2(me:getX(), me:getY(), inn:getX(), inn:getY())
            if d < bd then best, bd = { w = o, inn = inn, out = spot }, d end
        end)
    end
    return best
end
local WINDOW_SMOKE = { "Back in a sec, just nipping out the window.", "Window it is. Don't lock me out.",
                       "Can't get out the door... window then.", "Out the window for a smoke. Classy." }
-- climb out, smoke, climb back in, shut the window behind her (if it was shut)
local function smokeViaWindow()
    local W = windowOut() if not W then return false end
    local w, inn, out = W.w, W.inn, W.out
    say(WINDOW_SMOKE[1 + ZombRand(#WINDOW_SMOKE)])
    log("smoke: no door out she can use, climbing out a window")
    return walkThen(inn, function()
        face(w)
        local wasShut = true pcall(function() wasShut = not w:IsOpen() end)
        if wasShut then pcall(function() w:ToggleWindow(getPlayer()) end) end
        C.windowTrip = { w = w, shut = wasShut, inn = inn }
        C.windowOkUntil = now() + secs(90)
        local tries = 0
        local function outThere()
            local b = body()
            if b and inRoom(b:getCurrentSquare()) then
                tries = tries + 1
                if tries > 3 then log("smoke: couldn't climb out") C.windowTrip = nil C.windowOkUntil = 0 endActivity() return end
                walkThen(out, outThere, true) return
            end
            smokePose(rnd(40, 70))
            C.after = function()
                C.windowOkUntil = now() + secs(90)
                walkThen(inn, function()
                    C.windowOkUntil = 0
                    local T = C.windowTrip C.windowTrip = nil
                    if T and T.shut then pcall(function() if w:IsOpen() then w:ToggleWindow(getPlayer()) end end) end
                    face(w)
                    log("smoke: back in, window shut")
                    poseFor("ShiftWeight", 2)
                end, true)
            end
        end
        walkThen(out, outThere, true)
    end)
end
C.smokeViaWindow = smokeViaWindow

A.smoke = function()
    C.smokeInside = nil
    -- already outside (garden, porch)? just light up here
    local me = body()
    local here = me and me:getSquare()
    if here and not inRoom(here) then
        line("smoke")
        smokePose(rnd(40, 70))
        return true
    end
    if C.homeFloors then C.homeFloors() end
    if C.bigHome and C.cz > 1 then return smokeIndoors() end   -- flat high up: a smoke by the window
    local sq = outsideSpot()
    -- a door out, but she can't actually get to it from here (locked in, blocked): the window then
    if sq and me and math.abs(sq:getZ() - me:getZ()) < 0.5 and C.planRoute and not C.planRoute(here, sq) then
        if smokeViaWindow() then return true end
        sq = nil
    end
    if not sq then
        -- there IS a door out but it's not safe right now: no smoke for now (not inside either)
        if doorOutsideSpot() and outsideSpot() == nil then return false end
        if smokeViaWindow() then return true end   -- no usable door: out the window if it's safe
        return smokeIndoors()                       -- no safe way out at all: smokes inside by a window
    end
    local back = C.smokeInside
    line("smoke")
    -- right out on the spot past the door, never lighting up in the doorway / still inside
    local tries = 0
    local function lightUp()
        local b2 = body()
        local cur = b2 and b2:getCurrentSquare()
        if cur and inRoom(cur) and tries < 2 then
            tries = tries + 1
            C.exactNext = true
            if walkThen(sq, lightUp, true) then return end
        end
        if cur and inRoom(cur) then log("smoke: couldn't get out the door, not smoking inside") C.phase, C.untilT = "idle", now() + secs(1) return end
        smokePose(rnd(40, 70))
        -- afterwards walk back in through the same door (not a window)
        if back then C.after = function() walkThen(back, function() C.phase, C.untilT = "idle", now() + secs(2) end, true) end end
    end
    C.exactNext = true
    return walkThen(sq, lightUp)
end

-- brush teeth / wash face at a sink
A.teeth = function()
    local sink = pick(scanHouse(isSink)) if not sink then return false end
    local spot = besideSpot(sink) if not spot then return false end
    return walkThen(spot, function()
        face(sink)
        if ZombRand(3) == 0 then say(({ "Minty fresh.", "Gotta look after these teeth, no dentists anymore.", "Hm, need more toothpaste." })[1 + ZombRand(3)]) end
        if hasLifestyle() then
            ambient({ "Brush_Teeth1", "Brush_Teeth2", "Brush_Teeth3", "Brush_Teeth4" }, 3)
            poseFor("SWMBrushTeeth", rnd(10, 16))
            C.after = function() C.amb = nil poseFor("WashFace", 4) end
        else
            poseFor("WashFace", rnd(8, 14))
        end
    end)
end

-- do the dishes / wipe down by a sink, then put things away in a cupboard
A.dishes = function()
    local sink = pick(scan(isSink)) if not sink then return false end
    local spot = besideSpot(sink) if not spot then return false end
    return walkThen(spot, function()
        face(sink)
        if ZombRand(3) == 0 then say(({ "Who left all these dishes?", "Washing up again...", "These pans are disgusting." })[1 + ZombRand(3)]) end
        ambient({ "Clean_Sponge1", "Clean_Sponge2", "Clean_Sponge3", "Clean_Sponge4" }, 3)
        poseFor("LootMid", rnd(15, 25))
        C.after = function() C.amb = nil poseFor("LootHigh", 4) end
    end)
end

A.rest = function()
    -- just friends with a room of their own: often a lie-down in there, TV on if that room has one
    local pp = getPlayer()
    local own = pp and (bedAt(pp:getModData().SWMHerBed) or (C.relationship() == "friends" and bedAt(pp:getModData().SWMTheirBed)))
    -- daytime he's about the house (sofa, TV); a lie-down in his own room is mostly for evenings / late
    local hRest = 12 pcall(function() hRest = getGameTime():getHour() end)
    local ownChance = (hRest >= 21 or hRest < 7) and 6 or 1
    if own and ZombRand(10) < ownChance then
        local spot = besideSpot(own)
        if spot then
            line("rest")
            return walkThen(spot, function()
                local tv = C.roomHasTV and C.roomHasTV(own)
                if tv and C.tvOn then pcall(C.tvOn, tv) end
                C.bedLie(own, "SWMBedAwake", rnd(40, 90), true)
                C.after = function() if tv and C.tvOff then pcall(C.tvOff) end end
            end)
        end
    end
    -- a rest = the sofa in the TV room (TV on, or a book), same as the couch; no sofa he can get to:
    -- a lie-down on a bed. Never a dining chair, never the floor.
    if A.couch and A.couch() then return true end
    local bed = pick(scanHouse(isBed)) if not bed then return false end
    local spot = besideSpot(bed) if not spot then return false end
    line("rest")
    return walkThen(spot, function() C.bedLie(bed, "SWMBedAwake", rnd(20, 40), true) end)
end

local TIDY = { "This place is a mess.", "Who keeps tracking mud in?", "There. Spotless. Well, nearly.",
               "Missed a bit...", "Why is there blood on the wall? Don't answer that." }
-- a mop, broom or sponge in the house (in a cupboard or lying on the floor): she fetches it, cleans with it, puts it back
local TOOLS = { "Base.Mop", "Base.Broom", "Base.Sponge", "Mop", "Broom", "Sponge" }
local function toolKind(it)
    local t = "" pcall(function() t = tostring(it:getType()):lower() end)
    if t:find("sponge") then return "sponge" end
    if t:find("mop") or t:find("broom") then return "mop" end
    return nil
end
local function toolIn(c)
    local it = nil
    pcall(function()
        for _, t in ipairs(TOOLS) do
            it = c:FindAndReturn(t)
            if it then return end
        end
    end)
    return it
end
local function floorTool(o)
    local it = nil
    pcall(function() if instanceof(o, "IsoWorldInventoryObject") then it = o:getItem() end end)
    if it and toolKind(it) then return it end
    return nil
end
local function hasMop(o)
    if floorTool(o) then return true end
    local yes = false
    pcall(function()
        local n = o:getContainerCount()
        for j = 0, n - 1 do if toolIn(o:getContainerByIndex(j)) then yes = true return end end
    end)
    return yes
end
function C.returnTool()
    local T = C.mopTool if not T then return end
    C.mopTool = nil
    local b = body()
    pcall(function()
        if b and b:getPrimaryHandItem() == T.item then b:setPrimaryHandItem(nil) end
        if b then b:getInventory():Remove(T.item) end
        if T.cont then T.cont:AddItem(T.item)
        elseif T.sq then T.sq:AddWorldInventoryItem(T.item, 0.5, 0.5, 0) end
    end)
end
local function takeTool(o)
    local b = body() if not b or C.mopTool then return end
    pcall(function()
        local it = floorTool(o)
        if it then
            local sq = o:getSquare()
            sq:transmitRemoveItemFromSquare(o)
            pcall(function() sq:removeWorldObject(o) end)
            b:getInventory():AddItem(it)
            b:setPrimaryHandItem(it)
            C.mopTool = { item = it, sq = sq, kind = toolKind(it) }
            return
        end
        local n = o:getContainerCount()
        for j = 0, n - 1 do
            local c = o:getContainerByIndex(j)
            it = toolIn(c)
            if it then
                c:Remove(it)
                b:getInventory():AddItem(it)
                b:setPrimaryHandItem(it)
                C.mopTool = { item = it, cont = c, kind = toolKind(it) }
                return
            end
        end
    end)
end
A.tidy = function()
    local steps = {}
    local store = pick(scanHouse(hasMop))
    local storeSpot = store and besideSpot(store)
    local storeKind = "mop"
    if store then pcall(function()
        local it = floorTool(store)
        if not it then
            for j = 0, store:getContainerCount() - 1 do it = it or toolIn(store:getContainerByIndex(j)) end
        end
        storeKind = (it and toolKind(it)) or "mop"
    end) end
    if storeSpot then
        table.insert(steps, { sq = storeSpot, face = store, pose = "LootMid", secs = 2, fn = function() takeTool(store) end })
    end
    for _ = 1, rnd(2, 3) do
        local sq = randomFloor()
        if sq then
            local jobs = { "NA_ScrubFloorBroom", "NA_ScrubFloorBrush", "NA_ScrubFloorSponge" }   -- down on the floor: sweep / scrub
            if storeSpot then jobs = { storeKind == "sponge" and "NA_ScrubFloorSponge" or "NA_ScrubFloorBroom" } end   -- tool in hand: use it on the floor
            local job = jobs[1 + ZombRand(#jobs)]
            local amb = job:find("Sponge") and { "Clean_Sponge1", "Clean_Sponge2", "Clean_Sponge3", "Clean_Sponge4", "Clean_Sponge5", "Clean_Sponge6" }
                or { "Mop_Clean1", "Mop_Clean2", "Mop_Clean3", "Mop_Clean4", "Mop_Clean5", "Mop_Clean6" }
            table.insert(steps, { sq = sq, amb = amb, every = 2, pose = job, secs = rnd(8, 14), say = TIDY, chance = 3 })
        end
    end
    if #steps == 0 or (storeSpot and #steps == 1) then return false end
    if storeSpot then
        table.insert(steps, { sq = storeSpot, face = store, pose = "LootMid", secs = 2, fn = function() C.returnTool() end })
    end
    steps.done = function() C.returnTool() C.dustUntil = now() + secs(180) end
    return seq(steps)
end

-- lit fires: fireplace, wood stove, BBQ, campfire, open fire
local function isLitFire(o)
    if not o then return false end
    if instanceof(o, "IsoFire") then return true end
    local lit = false
    pcall(function()
        if (instanceof(o, "IsoFireplace") or instanceof(o, "IsoBarbecue")) and o:isLit() then lit = true end
    end)
    if not lit then
        pcall(function()
            local sq = o:getSquare()
            local lo = CCampfireSystem and CCampfireSystem.instance and CCampfireSystem.instance:getLuaObjectOnSquare(sq)
            if lo and lo.isLit then lit = true end
        end)
    end
    return lit
end
C.isLitFire = isLitFire

local function chillyOut()
    local t = 20 pcall(function() t = getClimateManager():getTemperature() end)
    return t < 10
end

-- cold day + a lit fire at base: she sits on the floor by it and warms her hands
A.fire = function()
    if not chillyOut() then return false end
    local fires = {}
    for _, o in ipairs(scan(isLitFire)) do if isLitFire(o) then table.insert(fires, o) end end
    local fire = pick(fires) if not fire then return false end
    local spot = besideSpot(fire) if not spot then return false end
    return walkThen(spot, function()
        face(fire)
        if ZombRand(2) == 0 then say(({ "Ahh, that's better.", "Nothing beats a fire.", "Finally warming up." })[1 + ZombRand(3)]) end
        poseFor("ShiftWeight", rnd(40, 90))   -- stands warming up (never sits on the floor)
    end)
end

-- a car parked at base: she tinkers with it (engine or a wheel)
-- your car = one you've driven (remembered) or you carry its key
local function myCars()
    local p = getPlayer() if not p then return {} end
    local md = p:getModData()
    md.SWMCars = md.SWMCars or {}
    return md.SWMCars
end
local function carId(v)
    local id = nil
    pcall(function() id = v:getSqlId() end)
    if (id == nil or id == -1) then pcall(function() id = v:getKeyId() end) end
    return id and tostring(id) or nil
end
local function isMyCar(v)
    if not v then return false end
    local id = carId(v)
    if id and myCars()[id] then return true end
    local mine = false
    pcall(function()
        local p = getPlayer()
        local key = v:getKeyId()
        local inv = p:getInventory()
        if key and key ~= -1 and inv.haveThisKeyId and inv:haveThisKeyId(key) then mine = true end
    end)
    return mine
end
C.isMyCar = isMyCar
Events.OnEnterVehicle.Add(function(chr)
    if chr ~= getPlayer() then return end
    pcall(function()
        local v = chr:getVehicle()
        local id = v and carId(v)
        if id then myCars()[id] = true chr:getModData().SWMLastCar = id end
    end)
end)

local carCache = { at = -1e9 }
local function baseCar()
    if now() - carCache.at < secs(30) and carCache.cx == C.cx then
        local v = carCache.v
        if v and v.getX then return v end
        return nil
    end
    if C.forceCar then local v = C.forceCar C.forceCar = nil return v end
    local mine = {}
    local cell, R = getCell(), C.RADIUS   -- only a car at home (the drive, the garage), never one down the road
    for x = C.cx - R, C.cx + R, 2 do
        for y = C.cy - R, C.cy + R, 2 do
            local sq = cell:getGridSquare(x, y, 0)   -- cars are on the ground floor
            local v = sq and sq.getVehicleContainer and sq:getVehicleContainer() or nil
            if v and isMyCar(v) then
                local dup = false
                for _, m in ipairs(mine) do if m == v then dup = true end end
                if not dup then table.insert(mine, v) end
            end
        end
    end
    -- the one you drove last, else one in the garage, else any of yours
    local best = nil
    local last = nil pcall(function() last = getPlayer():getModData().SWMLastCar end)
    for _, m in ipairs(mine) do if last and carId(m) == last then best = m end end
    if not best then
        for _, m in ipairs(mine) do
            local inGarage = false pcall(function() inGarage = m:getSquare():getRoom() ~= nil end)
            if inGarage then best = m break end
        end
    end
    best = best or mine[1 + ZombRand(math.max(1, #mine))]
    carCache.at, carCache.cx, carCache.v = now(), C.cx, best
    return best
end
local CAR = {
    start = { "Gonna have a look at the car.", "That engine sounded rough...", "Just going to tinker with the car.",
              "Let's see what's wrong with this thing." },
    done  = { "Should run better now. Probably.", "Fixed it. I think.", "That's all I can do without parts.",
              "Don't tell anyone I just hit it with a wrench." },
}
-- only work on a car that's safe: in a garage, or no zombies anywhere near it
local function carSafe(v)
    local inGarage = false
    pcall(function() local sq = v:getSquare() inGarage = sq ~= nil and sq:getRoom() ~= nil end)
    if inGarage then return true end
    local ok = true
    pcall(function() ok = safeAt(v:getX(), v:getY(), 20) end)
    return ok
end
C.carSafe = carSafe
A.mechanic = function()
    local v = baseCar() if not v then return false end
    local vsq = v:getSquare()
    if not inRoom(vsq) then
        if not C.hasWayOut() then return false end                    -- only a rope/window out: no
        if not carSafe(v) then return false end                         -- zombies anywhere about: no
    end
    local vz = math.floor(v:getZ())
    local function at(area)
        local ax, ay = nil, nil
        pcall(function() local c = v:getAreaCenter(area) if c then ax, ay = c:getX(), c:getY() end end)
        if not ax then return nil end
        local sq = getCell():getGridSquare(math.floor(ax), math.floor(ay), vz)
        -- your car at base: in the garage or parked outside on the ground floor.
        -- In the garage: only spots inside the garage (never round the outside past the garage door)
        if sq and sq:isFree(false) and sq:getZ() == 0 and (not inRoom(vsq) or inRoom(sq)) then return sq end
    end
    local vx, vy = v:getX(), v:getY()
    local WRENCH = { "RepairWithWrench" }
    local MECH = { "Come on, you piece of junk...", "Where's the ten mil socket?", "Ugh, oil everywhere.",
                   "That's not supposed to be loose.", "Okay... that should hold." }
    local steps = {}
    local eng = at("Engine")
    if eng then
        table.insert(steps, { sq = eng, fx = vx, fy = vy, pose = "SWMCarExamine", secs = rnd(5, 8) })
        table.insert(steps, { fx = vx, fy = vy, amb = WRENCH, every = 4, pose = "SWMCarMid", secs = rnd(15, 25), say = MECH, chance = 2 })
    end
    local tires = { "TireFrontLeft", "TireFrontRight", "TireRearLeft", "TireRearRight" }
    local tire = at(tires[1 + ZombRand(#tires)])
    if tire then table.insert(steps, { sq = tire, fx = vx, fy = vy, amb = WRENCH, every = 5, pose = "SWMCarTire", secs = rnd(12, 20), say = MECH, chance = 3 }) end
    local back = at("TruckBed") or at("TruckBedOpen")
    if back then table.insert(steps, { sq = back, fx = vx, fy = vy, pose = "LootMid", secs = rnd(5, 8) }) end
    -- check a few of the doors, not just one
    local seats = { "SeatFrontLeft", "SeatFrontRight", "SeatRearLeft", "SeatRearRight" }
    for _ = 1, rnd(2, 3) do
        local name = table.remove(seats, 1 + ZombRand(#seats))
        local door = name and at(name)
        if door then table.insert(steps, { sq = door, fx = vx, fy = vy, pose = "LootMid", secs = rnd(4, 7) }) end
        if #seats == 0 then break end
    end
    if #steps == 0 then return false end
    say(CAR.start[1 + ZombRand(#CAR.start)])
    steps.done = function() if ZombRand(2) == 0 then say(CAR.done[1 + ZombRand(#CAR.done)]) end end
    return seq(steps)
end

-- hours (in-game) before she'll do the same thing again
local GAP = { cook = 4, snack = 2, shower = 10, laundry = 8, dishes = 3, teeth = 6, mechanic = 6,
              smoke = 3, sleep = 6, sew = 2, fire = 2, couch = 0, rest = 1, tidy = 1.5, wander = 0, loo = 2, potter = 1, fun = 1 }
local CHORES = { tidy = true, laundry = true, dishes = true }
C.lastDone = C.lastDone or {}
local function weights()
    local h = 12 pcall(function() h = getGameTime():getHour() end)
    local night = h >= 22 or h < 6
    local meal = (h >= 7 and h <= 9) or (h >= 12 and h <= 14) or (h >= 18 and h <= 20)
    local list = C.rawWeights(h, night, meal)
    local now_h = worldHours()
    for _, w in ipairs(list) do
        local name = w[1]
        -- not the same thing again too soon (no cook, sit, cook, sit)
        local last = C.lastDone[name]
        local gap = GAP[name] or 0
        if last and gap > 0 and now_h - last < gap and not (name == "shower" and C.needs.hygiene >= 70)
            and not (name == "loo" and C.needs.bladder >= 90) then w[2] = 0 end
        -- a chore session: once she starts cleaning she keeps at it for a while (about an hour)
        if C.choreUntil and now_h < C.choreUntil then
            if CHORES[name] then w[2] = math.floor(w[2] * 1.5) elseif name ~= "loo" then w[2] = math.floor(w[2] * 0.8) end
        end
        -- just eaten: the dishes come next
        if name == "dishes" and C.ateAt and now_h - C.ateAt < 1 then w[2] = w[2] + 60 end
        -- mornings: teeth and a shower; evenings: the sofa / TV
        if h >= 6 and h <= 9 and (name == "teeth" or name == "shower") then w[2] = w[2] * 3 end
        if h >= 19 and h <= 22 and name == "couch" then w[2] = w[2] * 3 end
    end
    return list
end
function C.rawWeights(h, night, meal)
    return {
        { "wander", 1 }, { "couch", 45 }, { "rest", 8 }, { "gym", 8 }, { "gear", 6 }, { "tidy", 6 }, { "laundry", 8 }, { "smoke", 7 },
        { "potter", 8 }, { "fun", 14 }, { "sew", 6 },
        { "teeth", 8 }, { "dishes", 12 },
        { "shower", 12 }, { "snack", meal and 10 or 4 }, { "cook", meal and 18 or 4 },
        { "sleep", night and 60 or 6 },
        { "fire", chillyOut() and 40 or 0 },
        { "mechanic", baseCar() and 12 or 0 },
        { "loo", C.needs.bladder >= 70 and 300 or (C.needs.bladder >= 40 and 8 or 0) },
        { "shower", C.needs.hygiene >= 70 and 200 or 0 },
    }
end

-- doors she left open: go back and shut them before the next thing
C.leftOpen = {}
local function hookCloseBehind()
    if not (BridgeMove and BridgeMove.closeBehind and BridgeMove.opened) then return false end
    if BridgeMove.SWMCloseHooked then return true end
    BridgeMove.SWMCloseHooked = true
    local base = BridgeMove.closeBehind
    BridgeMove.closeBehind = function(b, ...)
        local before = {}
        for _, r in ipairs(BridgeMove.opened or {}) do before[#before + 1] = r end
        base(b, ...)
        if not C.on then return end
        for _, r in ipairs(before) do
            local still = false
            for _, r2 in ipairs(BridgeMove.opened or {}) do if r2 == r then still = true break end end
            local open = false
            pcall(function() open = r.door:getObjectIndex() ~= -1 and r.door:IsOpen() end)
            if not still and open then table.insert(C.leftOpen, { door = r.door, kind = r.kind }) end
        end
    end
    return true
end
if not hookCloseBehind() then Events.OnGameStart.Add(hookCloseBehind) end

A.shutdoor = function()
    local b, p = body(), getPlayer()
    if not b then return false end
    while #C.leftOpen > 0 do
        local rec = table.remove(C.leftOpen, 1)
        local d = rec.door
        local open, sq = false, nil
        pcall(function() open = d:getObjectIndex() ~= -1 and d:IsOpen() sq = d:getSquare() end)
        if open and sq and math.abs(sq:getZ() - b:getZ()) < 0.5 then
            -- you're using it: leave it
            local youNear = p and math.abs(p:getZ() - sq:getZ()) < 1 and dist2(p:getX(), p:getY(), sq:getX(), sq:getY()) < 4 * 4
            if not youNear then
                -- stand on the inside next to it
                local cell, spot, bd = getCell(), nil, 1e9
                for _, dd in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                    local s2 = cell:getGridSquare(sq:getX() + dd[1], sq:getY() + dd[2], sq:getZ())
                    if s2 and s2:isFree(false) and inRoom(s2) then
                        local k = dist2(s2:getX(), s2:getY(), b:getX(), b:getY())
                        if k < bd then spot, bd = s2, k end
                    end
                end
                spot = spot or sq
                return walkThen(spot, function()
                    face(d)
                    local ok = false
                    pcall(function() if d:IsOpen() then ok = BridgeMove.toggleDoor(b, d) ~= false end end)
                    if ok and ZombRand(2) == 0 then say(({ "Nearly forgot that.", "Can't leave that open.", "There." })[1 + ZombRand(3)]) end
                    poseFor("Stand", 1)
                end)
            end
        end
    end
    return false
end

-- watch TV sat on the floor in front of it (when there's no sofa he can get to)
function C.tvFloor()
    local me = body() if not me then return false end
    local tv = pick(scanHouse(function(o) return instanceof(o, "IsoTelevision") end))
    if not tv then return false end
    local spot = besideSpot(tv) if not spot then return false end
    return walkThen(spot, function()
        local on = false
        if C.tvOn then local ok, r = pcall(C.tvOn, tv) on = ok and r end
        if not on then endActivity() return end   -- no power: do something else
        C.tvSit = true
        face(tv)
        poseFor("Sit", rnd(60, 120))
        C.after = function() C.tvSit = false if C.tvOff then pcall(C.tvOff) end end
    end)
end

-- a job she couldn't get to (stuck, no way there): leave it 10 minutes, don't try it again and again
C.failAt = C.failAt or {}
function C.markFail(act)
    if act then C.failAt[act] = now() log("won't try " .. tostring(act) .. " again for a while") end
end
local function failedLately(name)
    local t = C.failAt[name]
    return t ~= nil and now() - t < secs(600)
end
-- try one job: its lines only come out if it really starts; if it can't start, leave it a couple of minutes
local function tryJob(name, fn)
    C.holdLines = {}
    local ok, started = pcall(fn)
    local held = C.holdLines
    C.holdLines = nil
    if ok and started then
        for _, t in ipairs(held) do say(t) end
        return true
    end
    if name then C.failAt[name] = now() - secs(480) end   -- 2 minutes off (failedLately is 10)
    C.triedNames = C.triedNames or {}
    C.triedNames[#C.triedNames + 1] = tostring(name) .. (ok and "" or "(error: " .. tostring(started) .. ")")
    return false
end
C.tryJob = tryJob
local function chooseNext()
    C.triedNames = {}
    if #C.leftOpen > 0 then
        if tryJob(nil, A.shutdoor) then C.act = "shutdoor" log("doing: shut a door she left open") return end
    end
    local list = weights()
    for _ = 1, 12 do
        local total = 0 for _, w in ipairs(list) do total = total + w[2] end
        if total <= 0 then break end
        local r, name = ZombRand(total), nil
        for _, w in ipairs(list) do r = r - w[2] if r < 0 then name = w[1] break end end
        local cand = name
        local hNight = 12 pcall(function() hNight = getGameTime():getHour() end)
        local nightNow = hNight >= 22 or hNight < 6
        if name and C.ff and (name == "cook" or name == "snack" or name == "couch" or name == "rest" or (name == "sleep" and not nightNow)) then
            name = nil  -- sped up: no eating, no sitting down (bed at night is fine: you're asleep, so is he)
        end
        if name and failedLately(name) then name = nil end   -- couldn't get there just now
        if name and A[name] and name == C.lastAct and name ~= "loo" and name ~= "shower" and not CHORES[name] and #list > 1 then
            name = nil  -- did that last time, pick again
        end
        if name and A[name] then
            if tryJob(name, A[name]) then
                C.act, C.lastAct = name, name
                local hNow = worldHours()
                C.lastDone[name] = hNow
                if CHORES[name] and not (C.choreUntil and hNow < C.choreUntil) then
                    C.choreUntil = hNow + (45 + ZombRand(45)) / 60
                end
                log("doing: " .. name)
                C.nothingCount = 0
                return
            end
        end
        if cand then
            for i, w in ipairs(list) do if w[1] == cand then table.remove(list, i) break end end
        end
    end
    -- late at night and nothing else on: bed
    local hr = 12 pcall(function() hr = getGameTime():getHour() end)
    if (hr >= 22 or hr < 6) and A.sleep and not failedLately("sleep") then
        if tryJob("sleep", A.sleep) then C.act, C.lastAct = "sleep", "sleep" log("doing: sleep (it's late)") return end
    end
    -- nothing else worked: the living room is her base, sit and watch TV
    if A.couch and not failedLately("couch") then
        if tryJob("couch", A.couch) then C.act, C.lastAct = "couch", "couch" log("doing: couch (her base)") return end
    end
    -- (never sat on the floor at home: only on film night with no seat left)
    -- still nothing: never just stood there - clean up first, then potter about, wander, or a little something
    for _, name in ipairs({ "tidy", "sew", "dishes", "gear", "potter", "fun" }) do   -- (jobs, not wandering about)
        if A[name] and not failedLately(name) then
            if tryJob(name, A[name]) then C.act, C.lastAct = name, name log("doing: " .. name .. " (nothing else on)") return end
        end
    end
    local fidget = { "ShiftWeight", "WipeHead", "PullAtCollar", "ShiftWeight" }
    local here = "?" pcall(function() local b0 = body() here = math.floor(b0:getX()) .. "," .. math.floor(b0:getY()) .. "," .. math.floor(b0:getZ()) end)
    log("nothing could start from " .. here .. " (tried: " .. table.concat(C.triedNames or {}, ", ") .. ")")
    -- stuck where he is (on furniture, boxed in): get off it and just walk somewhere in the house
    C.nothingCount = (C.nothingCount or 0) + 1
    if C.nothingCount >= 2 then
        C.nothingCount = 0
        pcall(C.forceStand, true)   -- gentle: no stand-up animation when they're already standing
        C.failAt = {}   -- try everything again from the new spot
        C.forceAnyWay = true
        local ok, started = pcall(A.wander)
        C.forceAnyWay = nil
        if ok and started then C.act, C.lastAct = "wander", "wander" log("doing: wander (off the spot he was stuck on)") return end
    end
    C.act = "idle"
    poseFor(fidget[1 + ZombRand(#fidget)], rnd(4, 7))
    C.after = nil
end
C.chooseNext = chooseNext

function C.forceStand(gentle)
    -- gentle: they're only standing somewhere they shouldn't (on a bed square, in a tub) - just step them off,
    -- no "stand up" animation (that played as jumping up and falling over, again and again)
    if C.outOfBed then C.outOfBed() end
    local b = body()
    if gentle and b and C.sittingNow and C.sittingNow(b) then gentle = false end
    -- never a stand-up loop: more than 3 real stand-ups in a minute and the rest are gentle
    if not gentle then
        local ms = getTimestampMs()
        C.standTimes = C.standTimes or {}
        local keep = {}
        for _, v in ipairs(C.standTimes) do if ms - v < 60000 then keep[#keep + 1] = v end end
        C.standTimes = keep
        if #keep >= 3 then gentle = true log("stand-up loop: stepping off quietly instead")
        else keep[#keep + 1] = ms end
    end
    pcall(function() if BridgeTask.active then BridgeTask.cancel("unstick") end end)
    if not gentle then pcall(function() BridgeTask.sitStandUp() end) end
    Bridge.pose = nil
    if b and not gentle then
        pcall(function() BridgeMove.stopPath(b) end)
        pcall(function() b:setBumpType("Stand") end)
        -- last resort: put her legs back and reload her look (shotgun accidents, a model gone missing)
        pcall(function() b:setCrawler(false) end)
        pcall(function() b:setCanWalk(true) end)
        pcall(function() b:setOnFloor(false) end)
        pcall(function() BridgeInventory.redress(b, true) end)
    elseif b then
        pcall(function() BridgeMove.stopPath(b) end)
    end
    C.sitting = false
    C.stuckSince = nil
    if C.stripped then pcall(C.redress) end
    -- stood up inside a chair / table? step out onto the nearest free square
    if b then pcall(function()
        local sq = b:getSquare()
        local function hasBed(s)
            local objs = s and s:getObjects()
            if not objs then return false end
            for i = 0, objs:size() - 1 do
                local o = objs:get(i)
                if isBed(o) then return true end
                local n = (prop(o, "CustomName") or ""):lower()
                if n:find("bath") or n:find("tub") or n:find("shower") or n:find("toilet") then return true end   -- in the tub / the loo
            end
            return false
        end
        local blocked = sq == nil or not sq:isFree(false) or hasBed(sq)
        if not blocked then return end
        local cell, best, bd = getCell(), nil, 1e9
        for dx = -2, 2 do for dy = -2, 2 do
            local s2 = cell:getGridSquare(sq:getX() + dx, sq:getY() + dy, sq:getZ())
            if s2 and s2:isFree(false) and not hasBed(s2) and (sq:getRoom() == nil or s2:getRoom() == sq:getRoom()) then
                local k = dx * dx + dy * dy
                -- not right next to the tub / bed again (the other half of a bath has no name on it)
                for _, n in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                    local s3 = cell:getGridSquare(s2:getX() + n[1], s2:getY() + n[2], s2:getZ())
                    if s3 and s3 ~= sq and hasBed(s3) then k = k + 3 end
                    if s3 and not s3:isFree(false) then k = k + 1 end
                end
                if k < bd then best, bd = s2, k end
            end
        end end
        if best then
            local x, y = best:getX() + 0.5, best:getY() + 0.5
            b:setX(x) b:setY(y) b:setLastX(x) b:setLastY(y)
            local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = x, y, best:getZ() end
            Bridge.target = nil
            log("stepped out of the furniture")
            C.lastStepOut = { x = math.floor(x), y = math.floor(y), z = best:getZ() }
        end
    end) end
    log(gentle and "stepped her off it (no stand-up)" or "forced her to stand up")
end

local function sittingNow(b)
    local bump = "" pcall(function() bump = tostring(b:getBumpType()) end)
    -- any sitting / lounging pose: Sit, SitChair(Down/Up), SitB, lying back on the sofa, asleep
    return bump:find("Sit") ~= nil or bump:find("Sleep") ~= nil or bump:find("Bed") ~= nil or bump:find("Lie") ~= nil
end
C.sittingNow = sittingNow

-- out of bed: step her back onto the floor beside it (lying down put her on top of the bed)
function C.outOfBed()
    local e = C.bedExit
    if not e then return end
    C.bedExit = nil
    local b = body() if not b then return end
    pcall(function()
        if math.abs(b:getZ() - e.z) < 0.5 and dist2(b:getX(), b:getY(), e.x, e.y) > 0.3 then
            b:setX(e.x) b:setY(e.y) b:setLastX(e.x) b:setLastY(e.y)
            local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = e.x, e.y, e.z end
        end
    end)
end
endActivity = function()
    C.outOfBed()
    C.stairsTo = nil
    if C.windowTrip then C.windowTrip = nil C.windowOkUntil = 0 end
    if C.tvOff then pcall(C.tvOff) end
    C.tvSit = false
    C.amb = nil
    C.faceX, C.faceY = nil, nil
    if C.loop then stopSfx(C.loop) C.loop = nil end
    if C.stripped then C.redress() end
    if C.sitting then pcall(function() BridgeTask.sitStandUp() end) C.sitting = false end
    pcall(function() if Bridge.pose then Bridge.setPose(nil) end end)
    C.act, C.phase, C.after, C.dest = nil, nil, nil, nil
    if C.route and C.forgetRoute then C.forgetRoute(C.route) end
    C.route = nil
end
C.endActivity = function() endActivity() end
-- interrupted (house sweep, danger): stop the job AND any sound still playing from it
C.hush = function()
    endActivity()
    pcall(function() local b = body() if b then b:getEmitter():stopAll() end end)
end

-- ---------------------------------------------------------------- tick
local tickN = 0
local function tick()
    if not C.on then return end
    if C.tvRun or C.react or C.alarm or C.patrol then return end   -- busy fetching you for the TV / reacting / zombie alarm / sweeping the house
    tickN = tickN + 1
    if (tickN + 72) % 15 ~= 0 then return end   -- (twice a second: she gets on with the next thing quickly)
    local b = body()
    if not b then return end
    if C.redressOnLoad then C.redressOnLoad = nil C.redress() end
    if Bridge.mode == "follow" then
        -- something other than you switched her to follow: she stays at base and keeps chilling
        pcall(function() Bridge.setMode("wait") end)
        local st = Bridge.store
        if st then st.waitX, st.waitY, st.waitZ = C.cx + 0.5, C.cy + 0.5, C.cz end
        return
    end
    if BridgeCar and BridgeCar.inCarForMenu and BridgeCar.inCarForMenu() then return end

    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if BridgeMove then BridgeMove.forcedWalk = (not danger) and "Walk" or nil end
    if danger then
        if C.act or C.stripped then C.hush() end
        C.calmAt = now() + secs(10)
        return
    end
    -- you're working out: she drops everything and joins you (StayWithMeWorkout.lua)
    if C.workoutStep then
        local ok, busy = pcall(C.workoutStep, b)
        if ok and busy then return end
    end
    -- working on a car outside and zombies turn up (even far off): stop and get back in
    if C.act == "mechanic" and not inRoom(b:getSquare()) and not safeAt(b:getX(), b:getY(), 30) then
        C.hush()
        say(({ "Zombies! I'm coming in.", "Nope. Car can wait.", "They're coming, I'm going inside." })[1 + ZombRand(3)])
        C.calmAt = now() + secs(5)
        return
    end
    if C.calmAt and now() < C.calmAt then return end

    local t = now()
    if C.amb and t >= C.amb.nextAt then
        -- one job sound at a time: the last one stops before the next starts (no doubled chopping / spanners)
        if C.ambId then stopSfx(C.ambId) C.ambId = nil end
        C.ambId = sfx(C.amb.list[1 + ZombRand(#C.amb.list)])
        C.amb.nextAt = t + math.max(C.amb.every, secs(3))
    end
    local wantsSit = (C.phase == "sit" or C.phase == "pose") and t <= (C.untilT or 0)
    if sittingNow(b) and not wantsSit then
        C.stuckSince = C.stuckSince or t
        if t - C.stuckSince > secs(20) then C.forceStand() return end
    else
        C.stuckSince = nil
    end
    if not C.act then
        -- if she's still sat (you told her to sit, or her last action), stand her up first
        if sittingNow(b) or Bridge.mode == "rest" then
            -- (after a night's sleep their mod can leave them in "rest": just switch that off - only play the
            -- get-up animation when they're really sitting or lying, or they jump up and fall over again and again)
            if Bridge.mode == "rest" then pcall(function() Bridge.setMode("wait") end) end
            C.forceStand(not sittingNow(b))
            C.calmAt = t + secs(3)   -- give the get-up animation time
            return
        end
        -- she knows what's next: straight on to it (now and then a little "right, what now" beat)
        if not C.beatDone and ZombRand(8) == 0 then
            C.beatDone = true
            line("next")
            local e = { "ShiftWeight", "WipeBrow" }
            pcall(function() Bridge.setPose(e[1 + ZombRand(#e)], 2) end)
            C.calmAt = t + secs(1)
            return
        end
        C.beatDone = false
        chooseNext()
        return
    end
    if C.phase == "walk" then
        -- up / down the stairs and on the right floor now: her own route the rest of the way
        if C.stairsTo and math.abs(b:getZ() - C.stairsTo.sq:getZ()) < 0.5 and not C.route then
            local T = C.stairsTo C.stairsTo = nil
            local ok, r = pcall(C.planRoute, b:getCurrentSquare(), T.sq)
            if ok and r and #r.wps > 0 then
                C.route = r
                local w = r.wps[1]
                goTo(w.x, w.y, w.z)
            end
        end
        if arrived() then
            local f = C.after C.after = nil
            holdFacing()
            if f then pcall(f) else C.phase, C.untilT = "idle", t + secs(0.5) end
        elseif t > C.walkUntil then endActivity()
        elseif C.route then
            -- her own route: the route driver walks her (see "her own way round the house")
        elseif Bridge.target == nil and C.dest and not ((Bridge.waitRetryAt or 0) > Bridge.time) then
            -- her mod dropped the walk on the way (a door, a corner): she keeps going, she has a reason
            C.walkRetries = (C.walkRetries or 0) + 1
            local close = math.abs(b:getZ() - (C.dest.z or b:getZ())) < 0.5 and dist2(b:getX(), b:getY(), C.dest.x, C.dest.y) < 2.5 * 2.5
            if close then
                -- near enough (her mod stops a step short): get on with it
                local f = C.after C.after = nil
                holdFacing()
                if f then pcall(f) else C.phase, C.untilT = "idle", t + secs(0.5) end
            elseif C.walkRetries <= 4 then
                goTo(C.dest.x, C.dest.y, C.dest.z)
            else
                log("couldn't get to " .. tostring(C.act) .. ", picking something else")
                C.markFail(C.act)
                endActivity()
            end
        elseif Bridge.target == nil and (Bridge.waitRetryAt or 0) > Bridge.time and C.dest
            and dist2(b:getX(), b:getY(), C.dest.x, C.dest.y) > 2.5 * 2.5 then
            -- her mod couldn't reach that spot: forget it and do something else now
            Bridge.waitRetryAt = nil
            log("couldn't reach " .. tostring(C.act) .. ", picking something else")
            C.markFail(C.act)
            endActivity()
        end
    elseif C.phase == "pose" or C.phase == "idle" or C.phase == "sit" then
        if t > (C.untilT or 0) then
            local f = C.after
            if C.sitting then pcall(function() BridgeTask.sitStandUp() end) C.sitting = false end
            if f then C.after = nil pcall(f) else endActivity() end
        end
    elseif C.phase == "wash" then
        if (BridgeWash.state == "idle" and t > (C.untilT or 0) - secs(110)) or t > (C.untilT or 0) then endActivity() end
    else endActivity() end
end
Events.OnTick.Add(tick)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- start / stop
-- if she's told to chill on a porch/garden, her "home" is the nearest inside spot
local function insideNear(x, y, z)
    local cell = getCell()
    for r = 0, 12 do
        for dx = -r, r do
            for dy = -r, r do
                if math.abs(dx) == r or math.abs(dy) == r then
                    local sq = cell:getGridSquare(x + dx, y + dy, z)
                    if sq and not sq:isOutside() and sq:getRoom() ~= nil and sq:isFree(false) then return sq end
                end
            end
        end
    end
end

-- coming back home: she gets fonder of the place the more you come back (and now and then says how long it's been)
C.FOND = { "Missed this place.", "Home. Best feeling ever.", "I love this house. Is that weird?",
           "Back where we belong.", "Our place. I like saying that." }
function C.homeBack()
    local p = getPlayer() if not p then return end
    local md = p:getModData()
    local hrs = 0 pcall(function() hrs = getGameTime():getWorldAgeHours() end)
    md.SWMHomeSince = md.SWMHomeSince or hrs
    -- only a real coming-back counts (you were out together); "go chill" while already home doesn't
    if C.awayCheck and not md.SWMAway then
        say(({ "Okay, chilling.", "Feet up then.", "Don't have to tell me twice.", "Fine by me." })[1 + ZombRand(4)])
        return
    end
    md.SWMAway = nil
    md.SWMHomeVisits = (md.SWMHomeVisits or 0) + 1
    local days = math.floor((hrs - md.SWMHomeSince) / 24)
    if days >= 2 and ZombRand(6) == 0 then
        say(({ "Did you know we've been in this house " .. days .. " days now?",
               days .. " days in this place. Feels like home now.",
               "Can you believe it's been " .. days .. " days here?" })[1 + ZombRand(3)])
    elseif md.SWMHomeVisits > 8 and ZombRand(2) == 0 then
        say(C.FOND[1 + ZombRand(#C.FOND)])
    else
        line("start")
    end
end
function C.start(silent)
    local b = body() if not b then return end
    C.cx, C.cy, C.cz = math.floor(b:getX()), math.floor(b:getY()), math.floor(b:getZ())
    local here = b:getSquare()
    if here and not inRoom(here) then
        local inn = insideNear(C.cx, C.cy, C.cz)
        if inn then C.cx, C.cy = inn:getX(), inn:getY() end
    end
    -- the chill spot is never on a bed, in a tub or inside furniture (they kept walking back onto it)
    pcall(function()
        local cell = getCell()
        local sq = cell:getGridSquare(C.cx, C.cy, C.cz)
        local onFurn = C.standOnFurniture or function() return false end
        if sq and sq:isFree(false) and not onFurn(sq) then return end
        for r = 1, 3 do
            for dx = -r, r do for dy = -r, r do
                local s2 = cell:getGridSquare(C.cx + dx, C.cy + dy, C.cz)
                if s2 and s2:isFree(false) and not onFurn(s2) and (not sq or not sq:isBlockedTo(s2)) then
                    C.cx, C.cy = s2:getX(), s2:getY()
                    return
                end
            end end
        end
    end)
    pcall(function() Bridge.setMode("wait") end)
    C.forceStand()
    C.on, C.act, C.calmAt = true, nil, nil
    save()
    if not silent then C.homeBack() end
    log("chill on at " .. C.cx .. "," .. C.cy .. "," .. C.cz)
end

function C.stop(quiet)
    if not C.on then return end
    endActivity()
    if BridgeMove then BridgeMove.forcedWalk = nil end
    C.on = false
    save()
    if not quiet then line("stop") end
    pcall(function() Bridge.setMode("follow") end)
    C.walkToYouUntil = getTimestampMs() + 45000   -- she walks to you (no popping over)
    log("chill off")
end

Events.OnGameStart.Add(function()
    local p = getPlayer() if not p then return end
    C.youBed = p:getModData().SWMYouBed
    C.quiet = p:getModData().SWMQuiet == true
    if p:getModData().SWMNeeds then C.needs = p:getModData().SWMNeeds end
    if p:getModData().SWMStripped then C.stripped = p:getModData().SWMStripped C.redressOnLoad = true end
    local s = p:getModData().SWMChill
    if s and s.x then
        C.cx, C.cy, C.cz, C.on = s.x, s.y, s.z, true
        C.justLoaded = true   -- the moment her body appears, she's already busy with something
        log("chill resumed at " .. s.x .. "," .. s.y)
    end
end)
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- smoke buddy
C.buddy = false

local function isSmokable(item)
    local yes = false
    pcall(function()
        local t = (item:getType() or ""):lower()
        yes = (item:getEatType() == "Cigarettes") or t:find("cigarette") ~= nil or t:find("cigar") ~= nil
    end)
    return yes
end

local function playerSmoking(p)
    local yes = false
    pcall(function()
        local q = ISTimedActionQueue.getTimedActionQueue(p)
        local a = q and q.queue and q.queue[1]
        if not a then return end
        local ty = tostring(a.Type or ""):lower()
        if ty:find("smok") then yes = true return end
        -- only really lighting up (eating / smoking it), not picking cigarettes up or moving them about
        if ty:find("eat") and a.item and isSmokable(a.item) then yes = true end
    end)
    return yes
end

local function herSeated()
    local S = BridgeMove and BridgeMove.seat
    return S ~= nil and (S.phase == "down" or S.phase == "sit" or S.phase == "floor")
end

local function herSmokeNow()
    local b = body() if not b then return end
    if C.on and C.act then endActivity() end
    C.buddySmoking = true
    if C.smokeOpener then C.smokeOpener() else line("lightUp") end
    -- the smoking animation only works standing: if she's sat, she gets up first,
    -- smokes next to you, then goes back to following (and sits again if you're still sat)
    if herSeated() then
        C.smokeResumeFollow = (Bridge.mode == "follow")
        pcall(function() Bridge.setMode("wait") end)
        C.forceStand()
        C.pendingSmokeAt = now() + secs(2)
        return
    end
    local dur = rnd(45, 70)
    Bridge.setPose("SWMSmoke", dur)
    C.smokeEndAt = now() + secs(dur)
end

function C.comeSmoke()
    if C.on then C.stop(true) end
    pcall(function() Bridge.setMode("follow") end)
    C.forceStand()
    C.buddy = true
    line("smokeOk")
end

function C.smokeTogether()
    local p = getPlayer() if not p then return end
    C.buddy = true
    -- light one for you too, if you've got one (the game checks for a lighter)
    local cig = nil
    pcall(function()
        local items = p:getInventory():getItems()
        for i = 0, items:size() - 1 do
            if isSmokable(items:get(i)) then cig = items:get(i) break end
        end
    end)
    if cig then
        pcall(function() ISInventoryPaneContextMenu.eatItem(cig, 1, p:getPlayerNum()) end)
    else
        say("You got a smoke? Never mind, I've got mine.")
    end
    herSmokeNow()
end

-- if you light up near her while she's your smoke buddy, she lights up too
local smokeTick = 0
Events.OnTick.Add(function()
    smokeTick = smokeTick + 1
    if (smokeTick + 85) % 30 ~= 0 or not C.buddy then return end
    local p, b = getPlayer(), body()
    if not p or not b then return end
    local t = now()
    if C.pendingSmokeAt and t >= C.pendingSmokeAt then
        C.pendingSmokeAt = nil
        local dur = rnd(45, 70)
        Bridge.setPose("SWMSmoke", dur)
        C.smokeEndAt = t + secs(dur)
        return
    end
    if C.smokeResumeFollow and C.smokeEndAt and t > C.smokeEndAt then
        C.smokeResumeFollow = nil
        pcall(function() Bridge.setMode("follow") end)
    end
    local smoking = playerSmoking(p)
    if smoking then C.youSmokedAt = t end
    -- you've finished (or walked off): she stubs hers out, says something, comes with you
    local herPose = Bridge.pose and Bridge.pose.anim == "SWMSmoke"
    if herPose and not C.pendingSmokeAt then
        local walkedOff = dist2(p:getX(), p:getY(), b:getX(), b:getY()) > 5 * 5
        local youDone = C.youSmokedAt and not smoking and t - C.youSmokedAt > secs(3)
        if walkedOff or youDone then
            pcall(function() Bridge.setPose(nil) end)
            C.smokeEndAt, C.youSmokedAt, C.buddySmoking = t, nil, false
            local l = walkedOff and { "Oi, wait up!", "Hang on, I'm coming!", "Right behind you.",
                    "Rude, I wasn't finished!", "Don't leave me, I'm still smoking!", "Coming, coming...",
                    "Wow, didn't even wait for me.", "Hold up, let me stub this out!", "Okay okay, I'm done." }
                or { "Right, back to work.", "Could go for another one, honestly.", "Ah, that hit the spot.",
                    "Ugh, these'll kill me.", "If the zombies don't get us, these will.", "Needed that.",
                    "Same time tomorrow?", "Best part of the day, that.", "Right, where were we?",
                    "One more? ...No. No. Okay maybe later.", "Ahh, much better.", "Feel human again.",
                    "We should really quit... someday.", "Back to surviving then.", "That's my nerves sorted.",
                    "Cheers for that.", "Okay, I'm good. Let's go." }
            say(l[1 + ZombRand(#l)])
            if C.buddyNotice then C.buddy, C.buddyNotice = false, nil end   -- just that one smoke
            if C.smokeResumeFollow ~= false then
                C.smokeResumeFollow = nil
                pcall(function() Bridge.setMode("follow") end)
            end
            return
        end
    end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if smoking and danger and not C.buddySmoking and not C.on then
        if now() > (C.smokeNoAt or 0) then
            C.smokeNoAt = now() + secs(60)
            say(({ "Not now, they're right there!", "Smoke later, zombies first!", "Seriously? Now?" })[1 + ZombRand(3)])
        end
    elseif smoking and not C.buddySmoking and dist2(p:getX(), p:getY(), b:getX(), b:getY()) <= 36 then
        herSmokeNow()
    elseif not smoking and C.buddySmoking and not (Bridge.pose and Bridge.pose.anim == "SWMSmoke")
        and not C.pendingSmokeAt and now() > (C.smokeEndAt or 0) then
        C.buddySmoking = false
    end
end)

-- out and about and you light up without her: she notices, has a go at you, and lights up too
local NOTASK = { "Not even gonna ask me?", "Oi! Light one for me then.", "Wow. Smoking without me?",
                 "Rude. Pass me one.", "Oh, we're having one? Wait for me." }
local noticeTick, noticedAt = 0, -1e9
Events.OnTick.Add(function()
    noticeTick = noticeTick + 1
    if (noticeTick + 41) % 45 ~= 0 then return end
    -- the one smoke she joined you for is long over: she's not your smoke buddy any more (back to normal)
    if C.buddyNotice and now() - noticedAt > secs(150) and not (Bridge.pose and Bridge.pose.anim == "SWMSmoke") then
        C.buddy, C.buddyNotice = false, nil
        pcall(function() if not C.on and Bridge.mode ~= "follow" then Bridge.setMode("follow") end end)
    end
    if C.on or C.buddy then return end
    local p, b = getPlayer(), body()
    if not p or not b or now() - noticedAt < secs(120) then return end
    if SWMLife and SWMLife.met and not SWMLife.met() then return end
    if math.abs(p:getZ() - b:getZ()) > 0.5 or dist2(p:getX(), p:getY(), b:getX(), b:getY()) > 8 * 8 then return end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger or not playerSmoking(p) then return end
    noticedAt = now()
    say(NOTASK[1 + ZombRand(#NOTASK)])
    C.buddy, C.buddyNotice = true, true   -- the smoke-buddy tick lights hers up and brings her back when you're done
end)

-- smoke buddy while you're stopped: sit next to you if you sit, otherwise mill about and chat
local BUDDY_CHAT = { "Nice out, isn't it.", "Quiet today.", "Think it'll rain?", "I could sleep for a week.",
    "Remember pizza? I miss pizza.", "You ever think about what's left out there?",
    "Hey, thanks for... you know. Everything.", "Bet the shops still have chocolate somewhere.",
    "Hmm.", "What's the plan for tomorrow?", "It's weirdly peaceful sometimes." }
local function seatNear(p)
    local cell, best, bd = getCell(), nil, 1e9
    local mine = nil pcall(function() mine = p:getSitOnFurnitureObject() end)
    local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    for dx = -3, 3 do for dy = -3, 3 do
        local sq = cell:getGridSquare(px + dx, py + dy, pz)
        if sq and not (dx == 0 and dy == 0) then
            local objs = sq:getObjects()
            for i = 0, objs:size() - 1 do
                local o = objs:get(i)
                local ok = o ~= mine and isSeat(o)
                if not ok and o ~= mine then
                    local nm = "" pcall(function() nm = C.sprName(o):lower() end)
                    ok = (nm:find("bench") or nm:find("seating")) and not nm:find("table")
                end
                if ok then
                    local d = dx * dx + dy * dy
                    if d < bd then best, bd = o, d end
                end
            end
        end
    end end
    return best
end
local function youSitting(p)
    local s = false
    pcall(function() s = p:isSittingOnFurniture() == true end)
    return s
end
local buddyTick = 0
Events.OnTick.Add(function()
    buddyTick = buddyTick + 1
    if (buddyTick + 98) % 30 ~= 0 then return end
    if SWMLife and SWMLife.leaving then return end   -- they're walking away after "Leave me alone"
    -- out travelling with you (following): they sit next to you when you sit. Never at home / on their own.
    local following = C.buddy or Bridge.mode == "follow" or (Bridge.mode == "wait" and C.buddyOwnWait)   -- your own "Wait here" is never this
    -- busy with an order (clearing a floor, filling the trunk): leave them to it
    if SWMBatch and (SWMBatch.job or SWMBatch.trunkAfterSpawn) then C.buddyAt, C.buddyStill, C.buddySat = nil, nil, false return end
    if not following or C.on or C.alarm then return end
    local p, b, t = getPlayer(), body(), now()
    if not p or not b then return end
    -- fighting or zombies about: none of this, she stays on you
    local fighting = BridgeFight and BridgeFight.target ~= nil
    if fighting or not safeAt(p:getX(), p:getY(), 20) then
        if Bridge.mode == "wait" and C.buddyOwnWait and not C.buddySat then pcall(function() Bridge.setMode("follow") end) end
        C.buddyAt, C.buddyStill, C.buddyOwnWait = nil, nil, nil
        return
    end
    local inCar = false pcall(function() inCar = p:getVehicle() ~= nil end)
    if inCar then return end
    if C.pendingSmokeAt or (Bridge.pose and Bridge.pose.anim == "SWMSmoke") then return end
    local sitting = youSitting(p)
    -- you sat down: she takes the seat next to you (she gets up again when you light up)
    if sitting and not herSeated() and not C.buddySat and t >= (C.buddySitTry or 0) then
        C.buddySitTry = t + secs(5)     -- try again soon if the first go didn't work
        local seat = seatNear(p)
        if seat and sitOn(seat) then
            C.buddySat = true
            if ZombRand(2) == 0 then say(({ "Budge up.", "Ahh, that's better.", "Mind if I sit?" })[1 + ZombRand(3)]) end
        end
    elseif not sitting and C.buddySat then
        C.buddySat = false
        pcall(function() BridgeTask.sitStandUp() end)
        pcall(function() Bridge.setMode("follow") end)
    end
    -- you're stood still: she wanders a few steps round you instead of staring
    local px, py = p:getX(), p:getY()
    if C.buddyAt and dist2(px, py, C.buddyAt[1], C.buddyAt[2]) > 2 * 2 then
        if Bridge.mode == "wait" and C.buddyOwnWait and not C.buddySat then pcall(function() Bridge.setMode("follow") end) end
        C.buddyAt, C.buddyStill, C.buddyOwnWait = nil, nil, nil
    end
    C.buddyAt = C.buddyAt or { px, py }
    C.buddyStill = C.buddyStill or t
    if not sitting and not herSeated() and t - C.buddyStill > secs(8) and t >= (C.buddyMoveAt or 0) then
        C.buddyMoveAt = t + secs(rnd(12, 22))
        local cell, here = getCell(), p:getSquare()
        for _ = 1, 10 do
            local sq = cell:getGridSquare(math.floor(px) + rnd(-3, 3), math.floor(py) + rnd(-3, 3), math.floor(p:getZ()))
            if sq and sq:isFree(false) and here and inRoom(sq) == inRoom(here) and dist2(sq:getX(), sq:getY(), px, py) >= 2 * 2 then
                pcall(function() Bridge.setMode("wait") end) C.buddyOwnWait = true
                goSquare(sq)
                break
            end
        end
    end
    -- a bit of chat now and then
    if t >= (C.buddyChatAt or 0) then
        local still = C.buddyStill and t - C.buddyStill > secs(10)
        if C.buddyChatAt and (C.buddy or still or sitting) then say(BUDDY_CHAT[1 + ZombRand(#BUDDY_CHAT)]) end
        C.buddyChatAt = t + (C.buddy and secs(rnd(25, 45)) or secs(rnd(50, 100)))
    end
end)

-- her own "Come with me" / "Call" orders end chill (that's you telling her to come)
local function hookCome()
    if not BridgeMenu or BridgeMenu.SWMComeHooked then return end
    BridgeMenu.SWMComeHooked = true
    for _, name in ipairs({ "onFollow", "onCall" }) do
        local base = BridgeMenu[name]
        if base then
            BridgeMenu[name] = function(...)
                if C.on then C.stop(true) end
                return base(...)
            end
        end
    end
end
hookCome()
Events.OnGameStart.Add(hookCome)

-- called away from home: she WALKS to you (Stay With Me pops them over when 20+ tiles away or slow)
-- only when you're really far (80+ tiles) or 45 s have gone by does she get pulled over
local function hookNoPop()
    if not (Bridge and Bridge.teleportToRed) or Bridge.SWMNoPop then return end
    Bridge.SWMNoPop = true
    local base = Bridge.teleportToRed
    Bridge.teleportToRed = function(...)
        if C.walkToYouUntil and getTimestampMs() < C.walkToYouUntil then
            local far = true
            pcall(function()
                local b, p = Bridge.body, getPlayer()
                local dx, dy = b:getX() - p:getX(), b:getY() - p:getY()
                far = dx * dx + dy * dy > 80 * 80
            end)
            if not far then
                Bridge.stuckCount = 0
                if not C.noPopSaid then C.noPopSaid = true log("walking to you (no teleport)") end
                return "walking"
            end
        end
        C.noPopSaid = nil
        return base(...)
    end
end
hookNoPop()
Events.OnGameStart.Add(hookNoPop)
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- menu buttons
-- home: "This is home" remembers the place; "We're home, go chill" only works there;
-- "Come on, we're moving home" forgets it so you can pick a new one.
local function saveHome()
    local p = getPlayer() if not p then return end
    p:getModData().SWMHome = C.home and { C.home[1], C.home[2], C.home[3] } or nil
end
local function atHome()
    if not C.home then return false end
    local b, p = body(), getPlayer()
    local hsq = getCell():getGridSquare(C.home[1], C.home[2], C.home[3])
    local hb = hsq and hsq:getBuilding() or nil
    local function near(o)
        if not o then return false end
        local osq = o.getSquare and o:getSquare() or nil
        local ob = osq and osq:getBuilding() or nil
        if hb and ob == hb then return true end
        local dx, dy = o:getX() - C.home[1], o:getY() - C.home[2]
        return dx * dx + dy * dy < (C.RADIUS + 6) ^ 2
    end
    return near(b) or near(p)
end
C.atHome = atHome
Events.OnGameStart.Add(function()
    local p = getPlayer() if not p then return end
    local md = p:getModData()
    if md.SWMHome then C.home = { md.SWMHome[1], md.SWMHome[2], md.SWMHome[3] }
    elseif md.SWMChill and md.SWMChill.x then C.home = { md.SWMChill.x, md.SWMChill.y, md.SWMChill.z } end   -- older saves
end)
-- Every house remembers its beds. Move away (another town, the RV, "moving home") and come back:
-- "This is home" in the same house gives them their old bed / room back, no setting it again.
local function houseKey(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    local bld = sq and sq:getBuilding()
    local def = bld and bld:getDef()
    if not def then return nil end
    return def:getX() .. "," .. def:getY()
end
local bedTick = 0
Events.OnTick.Add(function()
    bedTick = bedTick + 1
    if bedTick % 300 ~= 0 or not C.home then return end
    pcall(function()
        local md = getPlayer():getModData()
        local key = houseKey(C.home[1], C.home[2], C.home[3])
        if not key then return end
        md.SWMBedMemory = md.SWMBedMemory or {}
        local mem = md.SWMBedMemory[key]
        -- a bed that's gone (picked up, broken): forget it, so you can set a new one
        for _, k in ipairs({ "SWMHerBed", "SWMTheirBed" }) do
            local rec = md[k]
            if rec and getCell():getGridSquare(rec[1], rec[2], rec[3]) and not bedAt(rec) then
                md[k] = nil
                if mem then mem[k == "SWMHerBed" and "her" or "their"] = nil end
                log("beds: the bed at " .. rec[1] .. "," .. rec[2] .. " is gone, forgot it")
            end
        end
        if md.SWMHerBed or md.SWMTheirBed then
            -- remember them: in this house, or close to home (a room you built on has no house of its own)
            local function inHouse(rec)
                if not rec then return false end
                if houseKey(rec[1], rec[2], rec[3]) == key then return true end
                return C.home and math.abs(rec[1] - C.home[1]) + math.abs(rec[2] - C.home[2]) <= (C.RADIUS or 12) + 8 and rec[3] == C.home[3] or false
            end
            local her = inHouse(md.SWMHerBed) and md.SWMHerBed or nil
            local their = inHouse(md.SWMTheirBed) and md.SWMTheirBed or nil
            if her or their then md.SWMBedMemory[key] = { her = her, their = their } end
        elseif mem and (bedAt(mem.her) or bedAt(mem.their)) then
            md.SWMHerBed = bedAt(mem.her) and { mem.her[1], mem.her[2], mem.her[3] } or nil
            md.SWMTheirBed = bedAt(mem.their) and { mem.their[1], mem.their[2], mem.their[3] } or nil
            log("beds: remembered the bed for this house")
        end
    end)
end)
local HOME_NEW  = { "So this is home now? I like it.", "Home. I could get used to this.", "Right, I live here now." }
local HOME_MOVE = { "Packing up. Where to next?", "Moving house in the apocalypse. Fun.", "Okay. New place, new start." }
local function sayHome(l) say(l[1 + ZombRand(#l)]) end

local function addButtons(context)
    if not body() then return end
    if SWMLife and SWMLife.met and not SWMLife.met() then return end   -- nothing until they've joined you
    context:addOption(C.quiet and "Keep it down (off)" or "Keep it down (on)", nil, function()
        C.quiet = not C.quiet
        pcall(function() getPlayer():getModData().SWMQuiet = C.quiet or nil end)
        if C.quiet and C.loop then stopSfx(C.loop) C.loop = nil end
        if C.quiet then
            C.amb = nil
            -- hush right now: stop every sound coming from them
            pcall(function() body():getEmitter():stopAll() end)
        end
        say(C.quiet and "Okay, okay. I'll keep it down." or "Oh, I can talk again? Great.")
    end)
    if SWMBatch then
        context:addOption("Fill trunk", nil, function() if SWMBatch.trunk then SWMBatch.trunk() end end)
        context:addOption("Unload trunk", nil, function() if SWMBatch.unloadTrunk then SWMBatch.unloadTrunk() end end)
    end
    context:addOption("How to (guide)", nil, function() if SWMGuide and SWMGuide.open then SWMGuide.open() end end)
    context:addOption("How many kills?", nil, function() if C.sayKills then C.sayKills() end end)
    context:addOption(C.where and "Where are u (on)" or "Where are u (off)", nil, function() C.setWhere(not C.where) end)
    if not (SWMLife and SWMLife.canDismiss and not SWMLife.canDismiss()) then
        context:addOption("Leave me alone", nil, function() if SWMLife and SWMLife.dismiss then SWMLife.dismiss() end end)
    end
    -- together / just friends is picked once, in the pop-up after man or woman
    local rel = C.relationship()
    -- "This is your room": once per home, only while you're at that home (just friends).
    -- Gone once they've got a room; a new "This is home" asks again.
    local pmdR = getPlayer() and getPlayer():getModData() or {}
    -- once a bed is picked it's remembered (until "we're moving home"), so the option goes away
    -- a bed right next to you that isn't theirs yet: you can (re)set it any time
    local nearBed = nil
    pcall(function()
        local p = getPlayer()
        local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
        for dx = -2, 2 do for dy = -2, 2 do
            local sq = getCell():getGridSquare(px + dx, py + dy, pz)
            local objs = sq and sq:getObjects()
            for i = 0, (objs and objs:size() or 0) - 1 do if isBed(objs:get(i)) then nearBed = sq end end
        end end
    end)
    local setBed = pmdR.SWMHerBed
    local otherBed = nearBed and setBed and math.abs(nearBed:getX() - setBed[1]) + math.abs(nearBed:getY() - setBed[2]) > 2
    if setBed and not bedAt(setBed) and getCell():getGridSquare(setBed[1], setBed[2], setBed[3]) then
        pmdR.SWMHerBed, setBed = nil, nil   -- that bed's gone
    end
    if C.home and atHome() and (not setBed or otherBed) then
        local ours = rel == "together"
        context:addOption(ours and "This is our bed" or "This is your bed", nil, function()
            -- the bed right next to you becomes theirs (no bed set: they nap on the sofa)
            local p = getPlayer()
            SWMPlayerSay(p, ours and "This is our bed." or "This is your bed.")
            local cell, best, bd = getCell(), nil, 1e9
            local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
            for dx = -2, 2 do for dy = -2, 2 do
                local sq = cell:getGridSquare(px + dx, py + dy, pz)
                local objs = sq and sq:getObjects()
                for i = 0, (objs and objs:size() or 0) - 1 do
                    if isBed(objs:get(i)) and dx * dx + dy * dy < bd then best, bd = sq, dx * dx + dy * dy end
                end
            end end
            if best then
                p:getModData().SWMHerBed = { best:getX(), best:getY(), best:getZ() }
                pcall(function()
                    local key = C.home and houseKey(C.home[1], C.home[2], C.home[3])
                    local md = p:getModData()
                    if key then md.SWMBedMemory = md.SWMBedMemory or {} md.SWMBedMemory[key] = md.SWMBedMemory[key] or {} md.SWMBedMemory[key].her = md.SWMHerBed end
                end)
                if ours then
                    say(({ "Our bed. I like the sound of that.", "Our bed? Come here, you.", "Finally, no more sofa. And I get you." })[1 + ZombRand(3)])
                else
                    say(({ "My bed? Finally, no more sofa!", "Ooh, comfy. Thanks!", "Dibs. This one's mine." })[1 + ZombRand(3)])
                end
            else
                SWMHalo(p, "Stand next to a bed")
            end
        end)
    end
    if rel == "friends" and C.home and not pmdR.SWMTheirBed and atHome() then
        context:addOption("This is your room", nil, function()
            -- they just pick a bed in the room you're standing in (nearest one), no choosing
            local p = getPlayer()
            SWMPlayerSay(p, "This is your room.")
            local cell, best, bd = getCell(), nil, 1e9
            local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
            local myRoom = nil pcall(function() myRoom = p:getSquare():getRoom() end)
            for dx = -12, 12 do for dy = -12, 12 do
                local sq = cell:getGridSquare(px + dx, py + dy, pz)
                if sq then
                    local same = false
                    pcall(function() same = myRoom ~= nil and sq:getRoom() == myRoom end)
                    if same or dx * dx + dy * dy <= 9 then   -- in this room, or right next to you
                        local objs = sq:getObjects()
                        for i = 0, objs:size() - 1 do
                            if isBed(objs:get(i)) and dx * dx + dy * dy < bd then best, bd = sq, dx * dx + dy * dy end
                        end
                    end
                end
            end end
            if best then
                p:getModData().SWMTheirBed = { best:getX(), best:getY(), best:getZ() }
                say(({ "My own room? Thanks!", "Ooh, I'll take it.", "This'll do nicely." })[1 + ZombRand(3)])
            else
                SWMHalo(p, "No bed in this room")
            end
        end)
    end
    if C.home then
        context:addOption("Come on, we're moving home", nil, function()
            if C.on then C.stop(true) end
            C.home = nil
            pcall(function() getPlayer():getModData().SWMTheirBed = nil getPlayer():getModData().SWMHerBed = nil end)
            saveHome()
            sayHome(HOME_MOVE)
        end)
    end
    context:addOption("Stand up (unstick)", nil, function() C.standTimes = nil C.forceStand() end)   -- last in the menu
    -- at home: "Come smoke with me" (she follows you out for one). Out and about: "Smoke together" right here.
    if C.on or atHome() then
        if not C.buddy then context:addOptionOnTop("Come smoke with me", nil, function() C.comeSmoke() end) end
    else
        context:addOptionOnTop("Smoke together", nil, function() C.smokeTogether() end)
    end
    if C.on then
        -- ("Come with me" goes at the very top, below)
    elseif not C.home then
        context:addOptionOnTop(C.inRV and "This is our RV" or "This is home", nil, function()
            C.buddy = false
            C.start(true)
            C.home = { C.cx, C.cy, C.cz }
            pcall(function() getPlayer():getModData().SWMTheirBed = nil getPlayer():getModData().SWMHerBed = nil end)
            saveHome()
            pcall(function() local md = getPlayer():getModData() md.SWMHomeSince, md.SWMHomeVisits = nil, 0 end)
            if C.inRV and C.RV_NEW then sayHome(C.RV_NEW) else sayHome(HOME_NEW) end
            if C.relationship() == "friends" then say("So... which room's mine?") end
        end)
    elseif atHome() then
        context:addOptionOnTop(C.inRV and "Go chill" or "We're home, go chill", nil, function()
            C.buddy = false
            C.start(false)
            C.cx, C.cy, C.cz = C.home[1], C.home[2], C.home[3]
            save()
        end)
    else
        local o = context:addOptionOnTop("We're home, go chill (not at home)", nil, nil)
        o.notAvailable = true
    end
    -- "Come with me" always at the very top: ends home mode, a floor clear, waiting... they follow you
    context:addOptionOnTop("Come with me", nil, function()
        if SWMWaitHold then SWMWaitHold.on = false end
        if C.on then C.stop(false) return end
        pcall(function() if BridgeMenu and BridgeMenu.onFollow then BridgeMenu.onFollow() else Bridge.setMode("follow") end end)
        pcall(function() if Bridge.mode ~= "follow" then Bridge.setMode("follow") end end)
    end)
end

-- the same options as a plain list { text, fn } (her radial menu builds its wheels from this)
function C.collectMenu()
    local list = {}
    local function add(_, text, target, fn, ...)
        local args = { ... }
        local o = { notAvailable = false }
        list[#list + 1] = { text = text, fn = fn, target = target, args = args, opt = o }
        return o
    end
    local fake = { addOption = add, addOptionOnTop = add }
    pcall(addButtons, fake)
    local out = {}
    for _, e in ipairs(list) do if e.fn and not e.opt.notAvailable then out[#out + 1] = e end end
    return out
end
local function hookMenu()
    if not (BridgeMenu and BridgeMenu.fill) or BridgeMenu.SWMChillHooked then return BridgeMenu ~= nil end
    BridgeMenu.SWMChillHooked = true
    local base = BridgeMenu.fill
    BridgeMenu.fill = function(context, playerNum, fromIcon)
        base(context, playerNum, fromIcon)
        local ok, err = pcall(addButtons, context)
        if not ok then log("menu buttons failed: " .. tostring(err)) end
    end
    log("ready: 'Go chill here' added to her menu")
    return true
end
if not hookMenu() then Events.OnGameStart.Add(hookMenu) end
end) -- (section scope)

-- ---------------------------------------------------------------- bedtime
-- Her mod hides her while you sleep (the game won't let you sleep near a "zombie").
-- Goodnight when you go to bed; a random morning when you wake. Works in any hideout:
-- it looks for whatever beds / windows / stoves / seats are near you (this floor, above and below).
-- Sounds here are just audio for you - they are NOT game noise, so zombies don't hear them.
local BED = {
    night   = { "Night.", "Goodnight.", "Sleep well.", "Night night.", "*yawwwn* ...night.",
                "Wake me if they get in.", "Lights out." },
    sleepy  = { "*yawwwn* ...oh. Hey. Morning.", "Ugh. Morning.", "Five more minutes...",
                "Mmh... is it morning already?", "*yawn* I could sleep for a week.", "Who let the sun in..." },
    cheery  = { "Morning!", "Morning, sleepyhead.", "Rise and shine!", "Hey you. Sleep okay?",
                "Good morning! Still alive, look at us." },
    grumpy  = { "Rough night... I'll be okay once I'm moving.", "Ugh, I need a coffee.", "My back's killing me. This floor...",
                "Bad dreams again. Glad you're here though.", "I'm not a morning person, sorry." },
    rain    = { "Ugh, it's raining again.", "Listen to that rain...", "Good day to stay in, it's chucking it down." },
    snow    = { "Look, it snowed!", "Brr. It's freezing.", "Snow... great. My feet are going to be soaked." },
    fog     = { "Can't see a thing out there, it's so foggy.", "Creepy fog this morning." },
    cold    = { "Brr, it's cold.", "Freezing. Where's my jumper?" },
    hot     = { "It's boiling already.", "Too hot to move." },
    sunny   = { "Nice day out there.", "Sun's out. Almost feels normal." },
    window  = { "Morning. Just checking outside.", "Morning. Looks quiet out there.", "Hey. Nothing moving out there... yet." },
    cooking = { "Morning! Breakfast's on.", "You're up! Food's nearly ready.", "Morning! Made coffee... well, something like coffee." },
    couch   = { "Morning. Couldn't sleep, so I got up.", "Hey, you're up. I've been up a while." },
    watch   = { "Hear them out there? I'll keep watch.", "Too many of them around. I'll watch the windows.",
                "You sleep, I've got first watch." },
    watched = { "Quiet night. They wandered off.", "Morning. Couple came sniffing round, but they left.",
                "*yawn* Long night... but we're safe." },
}
local function bedLine(k) local l = BED[k] say(l[1 + ZombRand(#l)]) end

local function weatherKey()
    local key = nil
    pcall(function()
        local c = getClimateManager()
        if c:getSnowIntensity() > 0.1 then key = "snow"
        elseif c:getRainIntensity() > 0.1 then key = "rain"
        elseif c:getFogIntensity() > 0.4 then key = "fog"
        elseif c:getTemperature() < 5 then key = "cold"
        elseif c:getTemperature() > 27 then key = "hot"
        elseif c:getCloudIntensity() < 0.3 then key = "sunny" end
    end)
    return key
end

local function nearPlayer(p, b, tiles)
    return b and p and math.abs(b:getZ() - p:getZ()) < 1
        and dist2(b:getX(), b:getY(), p:getX(), p:getY()) <= tiles * tiles
end

-- real zombies close to you (not her)
local function zombiesNear(p, range)
    local n = 0
    pcall(function()
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z and z ~= Bridge.body and z:isAlive() and not z:getVariableBoolean("NotAloneBody")
                and not (BridgeData and BridgeData.harmless and BridgeData.harmless(z))
                and dist2(z:getX(), z:getY(), p:getX(), p:getY()) <= range * range then
                n = n + 1
            end
        end
    end)
    return n
end

-- find objects near you on this floor and the floors above/below
local function findNear(p, range, test, notOwnSquare)
    local cell, px, py, pz = getCell(), math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local found = {}
    for z = pz - 1, pz + 1 do
        for x = px - range, px + range do
            for y = py - range, py + range do
                local sq = cell:getGridSquare(x, y, z)
                if sq and not (notOwnSquare and x == px and y == py and z == pz) then
                    local objs = sq:getObjects()
                    for i = 0, objs:size() - 1 do
                        local o = objs:get(i)
                        if o and test(o) then table.insert(found, { o = o, d = dist2(x, y, px, py) + math.abs(z - pz) * 50 }) end
                    end
                end
            end
        end
    end
    table.sort(found, function(a, c) return a.d < c.d end)
    return found
end

local function putBeside(o)
    local b = body() if not b or not o then return false end
    local spot = besideSpot(o)
    if not spot then return false end
    pcall(function() b:setX(spot:getX() + 0.5) b:setY(spot:getY() + 0.5) b:setZ(spot:getZ()) end)
    face(o)
    return true
end

local function isWindow(o) return instanceof(o, "IsoWindow") and C.canSeeOut(o) end

local function goodnight()
    local p = getPlayer()
    C.keepWatch = nil
    -- keep watch ONLY when zombies are actually close, and not every time
    if p and zombiesNear(p, 25) > 0 and ZombRand(100) < 60 then
        local w = findNear(p, 8, isWindow)[1]
        if w then
            C.keepWatch = w.o
            bedLine("watch")
            local spot = besideSpot(w.o)
            if spot then pcall(function() goSquare(spot) end) end
            return
        end
    end
    if ZombRand(3) == 0 then voice("Tired") end
    bedLine("night")
end

local function morningMood()
    local w = weatherKey()
    local r = ZombRand(100)
    if w and r < 30 then bedLine(w)
    elseif r < 60 then voice("Tired") bedLine("sleepy") pcall(function() Bridge.setPose("WipeHead", 3) end)
    elseif r < 88 then bedLine("cheery") pcall(function() Bridge.setPose(ZombRand(2) == 0 and "EmoteWaveHi" or "ShiftWeight", 3) end)
    else bedLine("grumpy") pcall(function() Bridge.setPose("PullAtCollar", 3) end) end
end

-- pick where she is when you wake up
local function placeForMorning(p, scene)
    local r = ZombRand(100)
    if r < 25 then                                              -- already cooking (any floor)
        local st = findNear(p, 15, isStove)[1]
        if st and putBeside(st.o) then
            scene.kind = "cooking"
            sfx("ToggleStove")
            scene.loop = sfx("FryingFood")
            sfx("MakeCoffee")
            Bridge.setPose("LootMid", 20)
            scene.doneAt = now() + secs(20)
            return
        end
    end
    if r < 45 then                                              -- at the window, checking the weather
        local w = findNear(p, 10, isWindow)[1]
        if w and putBeside(w.o) then scene.kind = "window" return end
    end
    if r < 60 then                                              -- up already, on the couch
        local seat = findNear(p, 10, isSeat, true)[1]
        if seat and putBeside(seat.o) and sitOn(seat.o) then scene.kind = "couch" return end
    end
    -- default: lying next to you (other side of the bed, a bed close by, or the floor beside you)
    local b = findNear(p, 3, isBed, true)[1]
    local sq = b and b.o:getSquare()
    local inBed = sq ~= nil
    if not sq then
        local cell, px, py, pz = getCell(), math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
        for _, o in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, -1 } }) do
            local s2 = cell:getGridSquare(px + o[1], py + o[2], pz)
            if s2 and s2:isFree(false) then sq = s2 break end
        end
    end
    local bod = body()
    if sq and bod then
        if inBed then
            C.bedLie(b.o, "SWMBedAsleep", 8, false)
            scene.inBed = true
        else
            -- no bed close by: she's up already, standing beside you (never asleep on the floor)
            pcall(function() bod:setX(sq:getX() + 0.5) bod:setY(sq:getY() + 0.5) bod:setZ(sq:getZ()) end)
            pcall(function() bod:faceLocationF(p:getX(), p:getY()) end)
        end
    end
    scene.kind = "bed"
end

-- goodnight when you choose to sleep
local function hookSleepMenu()
    local W = ISWorldObjectContextMenu
    if not W or not W.onSleep or W.SWMSleepHooked then return end
    W.SWMSleepHooked = true
    local base = W.onSleep
    W.onSleep = function(...)
        local p, b = getPlayer(), body()
        local atBase = C.on and p and dist2(p:getX(), p:getY(), C.cx, C.cy) < (C.RADIUS + 10) ^ 2
        if nearPlayer(p, b, 15) or atBase then
            if C.on and C.act then endActivity() end
            goodnight() C.sleptTogether = true
        else C.sleptTogether = false end
        return base(...)
    end
end
Events.OnGameStart.Add(hookSleepMenu)

local wasAsleep, wakeScene = false, nil
local bedTick = 0
Events.OnTick.Add(function()
    bedTick = bedTick + 1
    if (bedTick + 111) % 15 ~= 0 then return end
    local p = getPlayer() if not p then return end
    local asleep = false pcall(function() asleep = p:isAsleep() end)
    if asleep and not wasAsleep then
        wasAsleep = true
        -- remember your bed, so she sleeps in the one next to it
        C.youBed = { p:getX(), p:getY(), p:getZ() }
        pcall(function() p:getModData().SWMYouBed = C.youBed end)
        if C.sleptTogether == nil then C.sleptTogether = nearPlayer(p, body(), 15) end
    elseif not asleep and wasAsleep then
        wasAsleep = false
        C.calmWakeUntil = now() + secs(8)   -- she's no reason to panic
        if C.sleptTogether then wakeScene = { since = now(), stage = "wait" } end
        C.sleptTogether = nil
    end
    if not wakeScene then return end
    local b, t = body(), now()
    if wakeScene.stage == "wait" then
        if b then
            if C.keepWatch then
                putBeside(C.keepWatch)
                C.keepWatch = nil
                wakeScene.kind, wakeScene.stage, wakeScene.talkAt = "watched", "talk", t + secs(1.5)
            else
                placeForMorning(p, wakeScene)
                if wakeScene.kind == "bed" then
                    wakeScene.stage, wakeScene.upAt = "lying", t + secs(6)
                else
                    wakeScene.stage, wakeScene.talkAt = "talk", t + secs(1.5)
                end
            end
        elseif t - wakeScene.since > secs(30) then
            wakeScene = nil
        end
    elseif wakeScene.stage == "lying" and t >= wakeScene.upAt and wakeScene.inBed then
        -- awake in bed for a moment, then up
        wakeScene.inBed = nil
        pcall(function() Bridge.setPose("SWMBedAwake", 6) end)
        wakeScene.upAt = t + secs(4)
    elseif wakeScene.stage == "lying" and t >= wakeScene.upAt then
        pcall(function() Bridge.setPose(nil) end)
        C.forceStand()
        wakeScene.stage, wakeScene.talkAt = "talk", t + secs(1.5)
    elseif wakeScene.stage == "talk" and t >= wakeScene.talkAt then
        local k = wakeScene.kind
        if k == "bed" then morningMood()
        elseif k == "window" then bedLine(weatherKey() or "window")
        else bedLine(k) end
        if wakeScene.loop then
            wakeScene.stage = "cooking"
        else
            wakeScene = nil
        end
    elseif wakeScene.stage == "cooking" and t >= (wakeScene.doneAt or 0) then
        stopSfx(wakeScene.loop)
        sfx("ToggleStove")
        wakeScene = nil
    end
end)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- no sitting on tables
-- Her mod sometimes picks a picnic table / table as a "seat" and ends up standing on top
-- of it and falling. Tell it tables (and picnic benches) aren't seats.
local function isTableLike(o)
    if not o then return false end
    local name = ""
    if o.getSprite then
        local sp = o:getSprite()
        if sp and sp.getName then name = (sp:getName() or ""):lower() end
    end
    if name:find("picnic", 1, true) or name:find("table", 1, true) then return true end
    -- canteen / mess-hall tables (bench built in): their sprite names don't say "table", their names do
    local cn = ((prop(o, "CustomName") or "") .. " " .. (prop(o, "GroupName") or "")):lower()
    if cn:find("picnic", 1, true) or cn:find("table", 1, true) then return true end
    return prop(o, "IsTable") ~= nil or prop(o, "IsTableTop") ~= nil
end

local function hookSeats()
    if not (BridgeTask and BridgeTask.seatIsSeat) or BridgeTask.SWMNoTables then return end
    BridgeTask.SWMNoTables = true
    local base = BridgeTask.seatIsSeat
    BridgeTask.seatIsSeat = function(obj)
        if isTableLike(obj) then return false end
        return base(obj)
    end
    -- her "sit near you" finder too: skip any table-like seat it picks
    if BridgeMove and BridgeMove.findChair and not BridgeMove.SWMNoTables then
        BridgeMove.SWMNoTables = true
        local baseFind = BridgeMove.findChair
        BridgeMove.findChair = function(red, zones, body, bad)
            bad = bad or {}
            for _ = 1, 6 do
                local best, seats = baseFind(red, zones, body, bad)
                if not best or not isTableLike(best.obj) then return best, seats end
                bad[best.x .. "," .. best.y] = true
            end
            return nil, 0
        end
    end
    log("tables/picnic benches won't be used as seats")
end
hookSeats()
Events.OnGameStart.Add(hookSeats)
end) -- (section scope)


SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- minimap: her dot green
-- The minimap colours every zombie dot red; she's a zombie under the hood. Redraw so she's green.
local function hookMinimap()
    local M = aparosa_pz3dMinimap
    if not (M and M.Panel and M.Panel.drawZombies) or M.SWMGreenHooked then return end
    M.SWMGreenHooked = true
    -- The minimap now has zombie dots OFF by default, and then never draws any dots (so not hers either).
    -- While they're off we tell it "visible" so it still asks us for dots, and we draw only her. (Wrapping its
    -- render didn't work: the game keeps the panel's first render function.) Its own buttons still see the real
    -- setting, so the zombie button's picture stays right.
    local realMode = M.zombieMode
    local inControls = false
    M.zombieMode = function()
        local m = realMode()
        if m == "off" and not inControls and Bridge and Bridge.body then return "visible" end
        return m
    end
    if M.Panel.drawControlsTex then
        local baseControls = M.Panel.drawControlsTex
        M.Panel.drawControlsTex = function(self, ...)
            inControls = true
            local ok, res = pcall(baseControls, self, ...)
            inControls = false
            if not ok then error(res) end
            return res
        end
    end
    M.Panel.drawZombies = function(self, player, px, py, pz, r, ax, ay, kc, ks, kcY, ksY, k)
        local list = getCell():getZombieList()
        if not list then return 0 end
        local jo = self.javaObject
        local mode = realMode()
        local herOnly = (mode == "off")
        local onlyVisible = mode == "visible"
        local zc = M.config.zombieColor
        local r2 = r * r
        local dot = math.max(2, math.min(6, k * 0.9))
        local her = Bridge and Bridge.body
        local n = 0
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z and not z:isDead() and math.floor(z:getZ()) == pz then
                local dx, dy = z:getX() - px, z:getY() - py
                if dx * dx + dy * dy <= r2 then
                    local mine = (z == her)
                    if not mine then pcall(function() mine = z:getVariableBoolean("NotAloneBody") end) end
                    local sq = z:getCurrentSquare()
                    if mine or (not herOnly and (not onlyVisible or (sq and sq:isCanSee(player:getPlayerNum())))) then
                        local x = ax + dx * kc - dy * ks
                        local y = ay + dx * ksY + dy * kcY
                        if mine then
                            local d = dot + 1
                            jo:DrawTexture(nil, x - d, y - d, x + d, y - d, x + d, y + d, x - d, y + d, 0.15, 0.9, 0.25, 1)
                        else
                            jo:DrawTexture(nil, x - dot, y - dot, x + dot, y - dot, x + dot, y + dot, x - dot, y + dot,
                                zc.r, zc.g, zc.b, 1)
                            n = n + 1
                        end
                    end
                end
            end
        end
        return n
    end
    log("minimap: her dot is green now")
end
hookMinimap()
Events.OnGameStart.Add(hookMinimap)

-- world map / vanilla minimap: their name tag in their own colour (blue for a man), not always pink
local function hookMapColour()
    if not (BridgeMap and BridgeMap.draw) or BridgeMap.SWMColourHooked then return end
    BridgeMap.SWMColourHooked = true
    local baseDraw = BridgeMap.draw
    BridgeMap.draw = function(ui)
        local r, g, b = SWMLineColor()
        BridgeMap.COLOR = { r, g, b }
        return baseDraw(ui)
    end
end
hookMapColour()
Events.OnGameStart.Add(hookMapColour)
end) -- (section scope)


SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- coming home
-- When you're away the game freezes her area. When you come back (she's been out of
-- reach for a while), she's caught mid-something random - you never know what.
local awaySince, homeTick = nil, 0
Events.OnTick.Add(function()
    homeTick = homeTick + 1
    if (homeTick + 124) % 60 ~= 0 or not C.on then return end
    local p, b = getPlayer(), body()
    if not p then return end
    local far = (not b) or dist2(p:getX(), p:getY(), C.cx, C.cy) > 60 * 60
    if far then
        awaySince = awaySince or getTimestampMs()
        return
    end
    -- back home after at least ~2 real minutes away, or she's just appeared after loading the save
    if b and (C.justLoaded or (awaySince and getTimestampMs() - awaySince > 120000)) then
        local fresh = C.justLoaded
        awaySince, C.justLoaded = nil, nil
        endActivity()
        local pool = { "cook", "shower", "couch", "sleep", "tidy", "laundry", "rest", "snack", "wander", "teeth", "dishes" }
        for _ = 1, 8 do
            local name = pool[1 + ZombRand(#pool)]
            if A[name] then
                local ok, started = pcall(A[name])
                if ok and started then
                    C.act, C.lastAct = name, name
                    -- just loaded the save: she's already there doing it (you never see a jump)
                    if fresh and C.phase == "walk" and C.dest then
                        pcall(function() b:setX(C.dest.x) b:setY(C.dest.y) end)
                    end
                    log("you came home: she's busy with " .. name)
                    return
                end
            end
        end
    elseif not far then
        awaySince = nil
    end
end)
end) -- (section scope)

-- ---------------------------------------------------------------- sat reactions
-- Real reasons only: lit fire next to her (floor) -> warms her hands; cold / wet from
-- rain -> shivers, rubs her arms, sneezes; dust after tidying -> sneezes; long walk or
-- running from zombies -> rubs / holds her sore leg; you've got a cold -> she catches it.
-- Uses the game's own seated clips. Works any time she's sat, chilling or not.
local R = { clip = nil, base = nil, endAt = 0, nextAt = 0, walked = 0, legs = 0, wetUntil = 0, caught = false }
local CL = {
    shiver  = { chair = "SWMShiverChair", floor = "SWMShiverFloor" },
    sneeze1 = { chair = "SWMSneezeChair1", floor = "SWMSneezeFloor1" },
    sneeze2 = { chair = "SWMSneezeChair2", floor = "SWMSneezeFloor2" },
    armL    = { chair = "SWMArmLChair", floor = "SWMArmLFloor" },
    armR    = { chair = "SWMArmRChair", floor = "SWMArmRFloor" },
    legL    = { chair = "SWMLegLChair", floor = "SWMLegLFloor" },
    legR    = { chair = "SWMLegRChair", floor = "SWMLegRFloor" },
    sore    = { chair = "SWMSoreChair", floor = "SWMSoreFloor" },
    warm    = { floor = "SWMWarmHands" },
}
local SAT = {
    warm   = { "Ahh, that's better.", "Nothing beats a fire.", "Finally warming up.", "Mmm, toasty." },
    cold   = { "Brr, it's freezing.", "Can't feel my fingers.", "Is it cold or is it just me?" },
    wet    = { "I'm soaked through.", "Stupid rain..." },
    sneeze = { "Ugh, sorry.", "*sniff*", "Bless me, then." },
    dust   = { "All that dust...", "Should've opened a window." },
    legs   = { "My legs are killing me.", "Too much running today.", "Ow... my knee." },
    caught = { "I think you gave me your cold.", "Great, now I'm sniffling too.", "Thanks for sharing your cold..." },
}
local function satLine(k, chance)
    if ZombRand(chance or 3) == 0 then local l = SAT[k] say(l[1 + ZombRand(#l)]) end
end

local function alts()
    BridgeFastForward = BridgeFastForward or {}
    BridgeFastForward.POSE_ALT = BridgeFastForward.POSE_ALT or {}
    return BridgeFastForward.POSE_ALT
end

local function seatedKind(b)
    local pose = Bridge.pose if not pose then return nil end
    local bump = "" pcall(function() bump = tostring(b:getBumpType()) end)
    if bump ~= pose.anim and bump ~= alts()[pose.anim] then return nil end
    if pose.anim == "SitChair" then
        if BridgeTask and BridgeTask.sitUp then return nil end
        return "chair"
    elseif pose.anim == "Sit" or pose.anim == "SitRubHands" then
        return "floor"
    end
end

local function fireNear(b, r)
    local cell, x, y, z = getCell(), math.floor(b:getX()), math.floor(b:getY()), math.floor(b:getZ())
    for dx = -r, r do
        for dy = -r, r do
            local sq = cell:getGridSquare(x + dx, y + dy, z)
            if sq then
                local objs = sq:getObjects()
                for i = 0, objs:size() - 1 do if C.isLitFire(objs:get(i)) then return true end end
            end
        end
    end
    return false
end

local function coldFor(b)
    local t = 20 pcall(function() t = getClimateManager():getTemperature() end)
    local out = false pcall(function() out = b:getSquare():isOutside() end)
    return t < 3 or (out and t < 10)
end

local function youHaveCold(p)
    local yes = false
    pcall(function() yes = p:getBodyDamage():isHasACold() == true end)
    return yes
end

local function stopClip(b)
    if not R.clip then return end
    alts()[R.base] = R.prevAlt
    if b and (R.offX or R.offY) then
        pcall(function() b:setX(b:getX() - (R.offX or 0)) b:setY(b:getY() - (R.offY or 0)) end)
    end
    R.offX, R.offY = nil, nil
    if b and Bridge.pose and Bridge.pose.anim == R.base then
        pcall(function() b:setBumpType(R.base) end)
    end
    R.clip, R.base = nil, nil
end

local function playClip(b, base, clip, seconds)
    R.clip, R.base, R.endAt = clip, base, now() + secs(seconds)
    R.prevAlt = alts()[base]
    alts()[base] = clip
    pcall(function() b:setVariable("BumpAnimFinished", false) end)
    pcall(function() b:setBumpType(clip) end)
end

-- while a sat clip plays, her sit task mustn't snap her back to the plain sit pose
local function hookSitTask()
    local k = BridgeTask and BridgeTask.kinds and BridgeTask.kinds.sit
    if not k or k.SWMHooked then return k ~= nil end
    k.SWMHooked = true
    local base = k.update
    k.update = function(b, ...)
        if R.clip and BridgeTask.phase == "sit" and not BridgeTask.sitUp then return true end
        return base(b, ...)
    end
    return true
end
if not hookSitTask() then Events.OnGameStart.Add(hookSitTask) end

local satTick, lastX, lastY = 0, nil, nil
Events.OnTick.Add(function()
    satTick = satTick + 1
    if (satTick + 137) % 30 ~= 0 then return end
    local b, p = body(), getPlayer()
    if not b or not p then stopClip(nil) return end
    local t = now()
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)

    -- remember what's happened to her
    local x, y = b:getX(), b:getY()
    if lastX then
        local step = math.sqrt(dist2(x, y, lastX, lastY))
        if step < 5 then R.walked = R.walked + step * (danger and 4 or 1) end
    end
    lastX, lastY = x, y
    if R.walked > 250 then R.legs, R.walked = 2, 0 end
    pcall(function()
        if b:getSquare():isOutside() and getClimateManager():getRainIntensity() > 0.2 then
            R.wetUntil = t + secs(300)
        end
    end)
    local pCold = youHaveCold(p)
    if not pCold then R.caught = false end

    -- you're fast-forwarding (reading, sleeping...): her mod freezes her body, so no sat clips
    local ff = false pcall(function() ff = BridgeFastForward and BridgeFastForward.active() end)
    if ff then stopClip(b) R.nextAt = math.max(R.nextAt, t + secs(10)) return end

    -- a clip is playing: let it finish, or stop it if she's getting up
    if R.clip then
        local kind = seatedKind(b)
        local still = Bridge.pose and Bridge.pose.anim == R.base
        if not still or t >= R.endAt or danger or (BridgeTask and BridgeTask.sitUp) then stopClip(b) end
        return
    end

    local kind = seatedKind(b)
    if not kind then R.nextAt = math.max(R.nextAt, t + secs(8)) return end

    -- lean back / lie down on the couch (Lean & Lie's poses)
    if C.loungeSeat and kind == "chair" and C.act == "couch" and t >= (C.loungeAt or 0) and not danger then
        local seat = C.loungeSeat
        C.loungeSeat = nil
        local h = 12 pcall(function() h = getGameTime():getHour() end)
        local late = h >= 22 or h < 6
        local r = ZombRand(100)
        local pose = nil
        if r < (late and 60 or 20) then pose = "Asleep" elseif r < (late and 85 or 65) then pose = "Awake" end
        local left = ((C.untilT or t) - t) / 60 - 2
        if pose and left > 8 then
            local dir, ox, oy = nil, 0, 0
            pcall(function()
                dir = TchAL.getLieDownDirection(seat)
                local facing, ge, gs = TchAL.getBedConfig(seat)
                ox, oy = TchAL.getPoseOffset(seat, pose, dir, ge, gs, b)
            end)
            if dir then pcall(function() b:faceDirection(dir) end) end
            playClip(b, Bridge.pose.anim, pose == "Asleep" and "SWMBedAsleep" or "SWMBedAwake", left)
            if (ox or 0) ~= 0 or (oy or 0) ~= 0 then
                pcall(function() b:setX(b:getX() + ox) b:setY(b:getY() + oy) end)
                R.offX, R.offY = ox, oy
            end
            if pose == "Asleep" then voice("Tired") end
            return
        end
    end
    if danger or t < R.nextAt then return end
    R.nextAt = t + secs(rnd(25, 60))

    local base = Bridge.pose.anim
    local function go(name, seconds) local c = CL[name][kind] if c then playClip(b, base, c, seconds) return true end end
    local warmFire = fireNear(b, 3)
    local wet = t < R.wetUntil
    local cold = (not warmFire) and coldFor(b)

    if warmFire and kind == "floor" then
        go("warm", rnd(20, 40)) satLine("warm") return
    end
    if R.legs > 0 and ZombRand(2) == 0 then
        R.legs = R.legs - 1
        local pickL = ({ "sore", "legL", "legR" })[1 + ZombRand(3)]
        go(pickL, 5) satLine("legs") return
    end
    if pCold and ZombRand(2) == 0 then
        go(ZombRand(2) == 0 and "sneeze1" or "sneeze2", 3)
        if not R.caught then R.caught = true satLine("caught", 1) end
        return
    end
    if cold or wet then
        local r = ZombRand(3)
        if r == 0 then go("shiver", 5) satLine(wet and "wet" or "cold")
        elseif r == 1 then go(ZombRand(2) == 0 and "armL" or "armR", 5) satLine("cold", 5)
        else go(ZombRand(2) == 0 and "sneeze1" or "sneeze2", 3) satLine("sneeze", 4) end
        return
    end
    if C.dustUntil and t < C.dustUntil then
        go(ZombRand(2) == 0 and "sneeze1" or "sneeze2", 3) satLine("dust", 2)
        C.dustUntil = nil
    end
end)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- she never scares you
-- Waking up next to her made you panic (the game sees a zombie). If she's the only one
-- around, your panic is cleared.
local calmTick = 0
Events.OnTick.Add(function()
    calmTick = calmTick + 1
    if (calmTick + 150) % 20 ~= 0 then return end
    local p, b = getPlayer(), body()
    if not p or not b then return end
    local woke = C.calmWakeUntil and now() < C.calmWakeUntil
    local close = math.abs(p:getZ() - b:getZ()) < 1 and dist2(p:getX(), p:getY(), b:getX(), b:getY()) < 12 * 12
    if not (woke or close) then return end
    if not safeAt(p:getX(), p:getY(), 25) then return end      -- real zombies about: panic is fair
    pcall(function()
        local st = p:getStats()
        if CharacterStat and CharacterStat.PANIC and st.set then
            if st:get(CharacterStat.PANIC) > 0 then st:set(CharacterStat.PANIC, 0) end
        elseif st.setPanic then st:setPanic(0) end
    end)
end)
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- never just stood about
-- At home, if she's been standing in one spot for a while (not doing a job, not sitting),
-- she goes and sits in the TV room (or anywhere comfy).
local standTick, standPos, standSince = 0, nil, nil
Events.OnTick.Add(function()
    standTick = standTick + 1
    if (standTick + 163) % 60 ~= 0 then return end
    local b = body()
    if not b or not C.on or C.tvRun or C.react or C.alarm or C.patrol or fastForward() then standSince = nil return end
    if SWMWorkout and SWMWorkout.on then standSince = nil return end   -- working out with you
    if C.phase == "wash" or Bridge.pose then standSince = nil return end
    if C.standRestUntil and now() < C.standRestUntil then standSince = nil return end   -- nothing to sit on: leave her be for a bit
    -- "sitting" only counts if she really is sat (after a speed-up she can be stood but still think she's sat)
    if (C.sitting or C.phase == "sit") and sittingNow(b) then standSince = nil return end
    if C.phase == "pose" and not C.sitting then standSince = nil return end
    -- a short pause between jobs is normal: let her pick her next thing (cook, smoke...) herself
    if C.phase == "idle" and C.untilT and now() < C.untilT + secs(2) then standSince = nil return end
    local x, y = b:getX(), b:getY()
    if standPos and dist2(x, y, standPos[1], standPos[2]) < 0.3 then
        standSince = standSince or now()
        -- stuck walking at a closed door: open it and carry on (no giving up, no teleport)
        if (C.phase == "walk" or C.phase == "sit") and now() - standSince > secs(1) and not (C.doorNudgeAt and now() - C.doorNudgeAt < secs(10)) then
            local opened = false
            pcall(function()
                local cx, cy, cz = math.floor(x), math.floor(y), math.floor(b:getZ())
                for dx = -1, 1 do for dy = -1, 1 do
                    local q = getCell():getGridSquare(cx + dx, cy + dy, cz)
                    local objs = q and q:getObjects()
                    for i = 0, (objs and objs:size() or 0) - 1 do
                        local o = objs:get(i)
                        local door = instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor())
                        if not opened and door and not o:IsOpen() and not C.boarded(o) and BridgeMove.doorOpenable(b, o) then
                            opened = BridgeMove.openDoor(b, o) ~= false
                        end
                    end
                end end
            end)
            if opened then C.doorNudgeAt = now() standSince = now() log("stuck at a door: opened it") return end
        end
        if not C.route and now() - standSince > secs(C.phase == "walk" and 15 or 8) then   -- (on her own route: the route handles it)
            standSince = nil
            C.sitting = false
            if C.lastSeat then C.badSeats = C.badSeats or {} C.badSeats[C.lastSeat] = now() C.lastSeat = nil end
            endActivity()
            pcall(function() if BridgeTask.active then BridgeTask.cancel("stood about") end end)
            -- straight on to the next thing (the normal choice: TV, a book, chores, bed if it's late)
            if C.chooseNext then pcall(C.chooseNext) end
            log("stood about too long: on to the next thing (" .. tostring(C.act) .. ")")
            -- can't get to the sofa over and over: forget the sofa for 10 minutes (no teleporting about)
            C.standFails = C.standFails or {}
            table.insert(C.standFails, now())
            while #C.standFails > 0 and now() - C.standFails[1] > secs(60) do table.remove(C.standFails, 1) end
            if #C.standFails >= 3 then
                C.standFails = {}
                C.couchBlockUntil = now() + secs(600)
                log("can't reach the sofa: trying other things for a while")
            end
            -- nowhere to sit at all (tiny places like an RV): stop checking for a minute, she'll do other things
            if C.act == nil then
                C.standRestUntil = now() + secs(60)
            end
        end
    else
        standPos, standSince = { x, y }, nil
    end
end)

-- ---------------------------------------------------------------- fast-forward safety
-- Sitting down (or being mid-sit) when you speed time up made her fall and die.
-- The moment fast-forward starts, she gets up and stays standing until normal speed.
local ffWas, ffTick = false, 0
Events.OnTick.Add(function()
    ffTick = ffTick + 1
    if (ffTick + 176) % 10 ~= 0 then return end
    local ff = fastForward()
    C.ff = ff
    -- time sped up: they keep living (chores, pottering, staying sat if they're sat), just no eating
    -- and no NEW sitting down (sitting down mid-speed-up made them fall)
    if ff and not ffWas and body() and C.on then
        if C.act == "cook" or C.act == "snack" then pcall(endActivity) end
        log("fast-forward: carrying on (no eating, no new sitting)")
    end
    -- a smoke / a job takes real seconds; sped up that's an hour stood there in one pose. Sped up, he
    -- finishes what he's doing quickly and gets on (sleep, the sofa and the TV just carry on)
    if ff and C.on and C.phase == "pose" and C.untilT and C.untilT > now() + secs(4)
        and C.act ~= "sleep" and C.act ~= "rest" and C.act ~= "couch" and C.act ~= "tv" then
        C.untilT = now() + secs(4)
    end
    ffWas = ff
end)
-- their mod only lets you speed up while they're within 8 tiles on your floor. At home they live
-- all over the house, so we give them the whole house (any floor, 60 tiles) while chilling.
local function hookFF()
    if not (BridgeFastForward and BridgeFastForward.unsafe) or BridgeFastForward.SWMHouse then return BridgeFastForward ~= nil end
    BridgeFastForward.SWMHouse = true
    local base = BridgeFastForward.unsafe
    BridgeFastForward.unsafe = function(b, near, anyFloor)
        if C.on then
            local why = base(b, math.max(near or 0, 60), true)
            -- just standing about at home (idle): fine to speed up (their mod keeps them stood while it runs).
            -- Without this the game sees "a zombie" near you and won't let you speed up at all.
            if why == "state idle" then
                C.ffIdleSaid = C.ffIdleSaid or (log("fast-forward: standing at home counts as safe") or true)
                return nil
            end
            return why
        end
        return base(b, near, anyFloor)
    end
    return true
end
if not hookFF() then Events.OnGameStart.Add(hookFF) end
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- what counts as a threat at home
-- Calm by default. She only fetches you when:
--  * a zombie is breaking in (thumping a door/window of her house), or
--  * zombies are coming towards the house, she can see them, you can't yet,
--    and home has been quiet for a good while (half a day) before that.
C.zLast = {}
function C.homeThreat(b, p)
    local hours = 0 pcall(function() hours = getGameTime():getWorldAgeHours() end)
    local breaking, coming = false, false
    local seen = {}
    pcall(function()
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            local gap = math.abs(math.floor(z:getZ()) - (C.cz or 0))
            if z ~= b and not z:isDead() and gap < 2 then   -- two or more floors away: not a threat to her base
                local zx, zy = z:getX(), z:getY()
                local d2 = dist2(zx, zy, C.cx, C.cy)
                if d2 < 20 * 20 then
                    local st = "" pcall(function() st = tostring(z:getActionStateName()) end)
                    if st == "thump" and d2 < (C.RADIUS + 4) ^ 2 then breaking = true end
                    local herSees = false pcall(function() herSees = b:CanSee(z) end)
                    local youSee = false pcall(function() youSee = p:CanSee(z) end)
                    local last = C.zLast[z]
                    local closer = last and d2 < last - 0.5
                    seen[z] = d2
                    if herSees and not youSee and closer and d2 < 15 * 15 and gap == 0 then coming = true end
                end
            end
        end
    end)
    C.zLast = seen
    local quietLong = C.quietWas ~= nil and (hours - C.quietWas) >= 12
    if breaking then C.quietWas = nil return "breaking" end
    if coming and quietLong then C.quietWas = nil return "coming" end
    return nil
end
-- track how long home has been clear of zombies
local quietTick = 0
Events.OnTick.Add(function()
    quietTick = quietTick + 1
    if (quietTick + 189) % 300 ~= 0 or not C.on then return end
    local hours = 0 pcall(function() hours = getGameTime():getWorldAgeHours() end)
    if safeAt(C.cx or 0, C.cy or 0, 25, C.cz) then
        C.quietWas = C.quietWas or hours
    else
        -- zombies about at home: the quiet clock only restarts once they're gone
        if C.quietWas and hours - C.quietWas < 12 then C.quietWas = nil end
    end
end)

-- ---------------------------------------------------------------- zombies at the base
-- She spots zombies within 20 tiles: drops what she's doing, jogs to find you, warns you,
-- then fights beside you (Back me up). When it's been clear for a minute she goes back to
-- chilling at base. If you're not at base, she just goes back inside through the door.
local ALARM = {
    spot  = { "Zombies! I'm getting you!", "We've got company!", "They're here! Where are you?!" },
    found = { "Zombies outside! Come on, with me!", "They're coming, let's go!", "Grab something, they're here!" },
    clear = { "Okay... I think that's all of them.", "Clear. Back to it.", "Phew. Done." },
    goin  = { "Nope. Going in.", "Zombies. Inside, now.", "Not today. In we go." },
}
local function alarmLine(k) local l = ALARM[k] say(l[1 + ZombRand(#l)]) end
C.alarmCool = 0
local alarmTick = 0
Events.OnTick.Add(function()
    alarmTick = alarmTick + 1
    if (alarmTick + 202) % 30 ~= 0 then return end
    local b, p, t = body(), getPlayer(), now()
    if not b or not p then return end
    local A0 = C.alarm
    if not A0 then
        if not C.on or C.tvRun or t < C.alarmCool then return end
        -- outside (smoking, at the car) and zombies about: she just heads back in, no fuss
        local sqHere = b:getSquare()
        if sqHere and not inRoom(sqHere) and (C.act == "smoke" or C.act == "mechanic")
            and not safeAt(b:getX(), b:getY(), 20) and C.smokeInside then
            local back = C.smokeInside
            endActivity()
            alarmLine("goin")
            C.act = "goin"
            walkThen(back, function() C.phase, C.untilT = "idle", now() + secs(3) end, true)
            C.alarmCool = t + secs(30)
            return
        end
        -- calm at home: only raise the alarm for a real threat she spots before you do
        local threat = C.homeThreat and C.homeThreat(b, p)
        if not threat then return end
        local back = C.smokeInside
        local outside = b:getSquare() and not inRoom(b:getSquare())
        local youHome = math.abs(p:getZ() - b:getZ()) < 3 and dist2(p:getX(), p:getY(), C.cx, C.cy) < (C.RADIUS + 30) ^ 2
        endActivity()
        if not youHome then
            -- you're away: she just gets herself back inside
            if outside and back then alarmLine("goin") C.act = "goin" walkThen(back, function() C.phase, C.untilT = "idle", now() + secs(3) end, true) end
            C.alarmCool = t + secs(60)
            return
        end
        C.alarm = { stage = "find", since = t, base = { C.cx, C.cy, C.cz } }
        pcall(function() Bridge.setMode("wait") end)
        alarmLine("spot")
        log("zombies near base: going to get you")
        return
    end
    if A0.stage == "find" then
        if BridgeMove then BridgeMove.forcedWalk = "Run" end
        local px, py, pz = p:getX(), p:getY(), p:getZ()
        Bridge.target = { x = px, y = py, z = pz }
        Bridge.targetSince = t
        local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = px, py, pz end
        local close = math.abs(b:getZ() - pz) < 1 and dist2(b:getX(), b:getY(), px, py) < 3 * 3
        if close or t - A0.since > secs(60) then
            if close then alarmLine("found") end
            -- fight beside you
            C.on = false
            if BridgeMove then BridgeMove.forcedWalk = nil end
            pcall(function() Bridge.setMode("follow") end)
            pcall(function() BridgeMenu.onCombat("backup") end)
            A0.stage, A0.clearSince = "fight", nil
        end
    elseif A0.stage == "fight" then
        -- you told her something else (wait / go chill)? then the alarm is over
        if C.on or Bridge.mode ~= "follow" then C.alarm = nil C.alarmCool = t + secs(60) return end
        if safeAt(p:getX(), p:getY(), 25, p:getZ()) and safeAt(b:getX(), b:getY(), 25, b:getZ()) then
            A0.clearSince = A0.clearSince or t
            if t - A0.clearSince > secs(60) then
                -- clear for a minute: back to chilling at base
                alarmLine("clear")
                C.cx, C.cy, C.cz = A0.base[1], A0.base[2], A0.base[3]
                C.on, C.act, C.calmAt = true, nil, nil
                pcall(function() Bridge.setMode("wait") end)
                local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = C.cx + 0.5, C.cy + 0.5, C.cz end
                pcall(save)
                C.alarm = nil
                C.alarmCool = t + secs(90)
                log("all clear: back to chilling")
            end
        else
            A0.clearSince = nil
        end
    end
end)
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- doors over windows
-- When her path would climb through a window, look along that wall for a door or
-- gap (up to 12 tiles each way). If there is one, she walks round and uses it.
-- Not when zombies are on her: then the quickest way out wins.
C.DOOR_SEARCH = 12
-- any door between these squares (or on them) with planks / metal sheet on it
local function boardedDoor(a, c)
    local yes = false
    pcall(function()
        for _, sq in ipairs({ a, c }) do
            local objs = sq and sq:getObjects()
            for i = 0, (objs and objs:size() or 0) - 1 do
                local o = objs:get(i)
                if (instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor())) and C.boarded(o) then
                    yes = true
                end
            end
        end
    end)
    return yes
end
C.boardedDoor = boardedDoor
-- the nearest door she can really walk through (not boarded, not blocked, open or unlocked),
-- anywhere in the house, not just along this wall. Gives the square on her side, then the other side.
local function usableDoorAt(o)
    local ok = false
    pcall(function()
        if not (instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor())) then return end
        if C.boarded(o) then return end
        if o.isObstructed and o:isObstructed() then return end
        local garage = false
        pcall(function() garage = IsoDoor.getGarageDoorIndex(o) > 0 end)
        if garage then return end
        if o:IsOpen() then ok = true return end
        local locked = false
        pcall(function() locked = o:isLocked() or o:isLockedByKey() end)
        ok = not locked
    end)
    return ok
end
local doorCache = nil
local function nearestDoor(b, from)
    local key = from:getX() .. "," .. from:getY() .. "," .. from:getZ()
    local ms = getTimestampMs()
    -- heavy search: once every few seconds is plenty (it caused lag when called every step)
    if doorCache and ms - doorCache.at < 5000 and (doorCache.key == key or ms - doorCache.at < 1500) then return doorCache.a, doorCache.b end
    local bestD, side, other = 1e9, nil, nil
    pcall(function()
        local cell, z = getCell(), from:getZ()
        local bx, by = math.floor(b:getX()), math.floor(b:getY())
        local fromIn = from:getRoom() ~= nil
        for x = bx - 16, bx + 16 do
            for y = by - 16, by + 16 do
                local sq = cell:getGridSquare(x, y, z)
                local objs = sq and sq:getObjects()
                for i = 0, (objs and objs:size() or 0) - 1 do
                    local o = objs:get(i)
                    if usableDoorAt(o) then pcall(function()
                        local s1, s2 = o:getSquare(), o:getOppositeSquare()
                        if s1 and s2 and ((s1:getRoom() ~= nil) ~= (s2:getRoom() ~= nil)) then
                            local d = dist2(x, y, bx, by)
                            if d < bestD then
                                bestD = d
                                if (s1:getRoom() ~= nil) == fromIn then side, other = s1, s2 else side, other = s2, s1 end
                            end
                        end
                    end) end
                end
            end
        end
    end)
    doorCache = { key = key, at = ms, a = side, b = other }
    return side, other
end
C.nearestDoor = nearestDoor
local function hookDoors()
    if not (BridgeMove and BridgeMove.shouldCross and BridgeMove.passNear) then return false end
    if BridgeMove.SWMDoorHooked then return true end
    BridgeMove.SWMDoorHooked = true
    local base = BridgeMove.shouldCross
    BridgeMove.shouldCross = function(b, kind, from, to, ...)
        local go, why, pa, pb = base(b, kind, from, to, ...)
        if not go or (kind ~= "window" and kind ~= "frame") then return go, why, pa, pb end
        -- never through a boarded-up window (planks / metal sheet), anywhere
        local boarded = false
        pcall(function()
            for _, sq in ipairs({ from, to }) do
                local objs = sq and sq:getObjects()
                for i = 0, (objs and objs:size() or 0) - 1 do
                    local o = objs:get(i)
                    if instanceof(o, "IsoWindow") or instanceof(o, "IsoWindowFrame") then
                        local bars = { o.getBarricadeOnSameSquare and o:getBarricadeOnSameSquare(), o.getBarricadeOnOppositeSquare and o:getBarricadeOnOppositeSquare() }
                        for _, bar in pairs(bars) do if bar and not (bar.isMetalBar and bar:isMetalBar()) then boarded = true end end
                    end
                end
            end
        end)
        if boarded then
            local da, db = nearestDoor(b, from)
            if da and db then return false, "boarded up: using the door", da, db end
            return false, "boarded up"
        end
        if Bridge.time < (BridgeMove.noGapUntil or 0) then return go, why, pa, pb end
        if C.windowTrip and now() < (C.windowOkUntil or 0) then return go, why, pa, pb end   -- out the window for a smoke
        local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
        if danger then return go, why, pa, pb end
        -- you just climbed through a window: they follow you the same way (no going round to a locked door)
        if C.youWindowAt and getTimestampMs() - C.youWindowAt < 30000 and not C.on then return go, why, pa, pb end
        -- fail-safe for any house: her own route found no door way just now -> the window is fine (no zombies near)
        if C.on and C.routeFailAt and now() - C.routeFailAt < secs(30) then
            if not C.winFallbackSaid then C.winFallbackSaid = true log("no door way: using a window this time") end
            return go, why, pa, pb
        end
        C.winFallbackSaid = nil
        local a, c = nil, nil
        pcall(function() a, c = BridgeMove.passNear(b, from, to, C.DOOR_SEARCH) end)
        -- (not if that door is boarded up: then the window it is)
        if a and c and not boardedDoor(a, c) then return false, "door preferred over window", a, c end
        -- at home: never climb a window, wait for the door route (unstick lifts this for a bit)
        if C.on and now() >= (C.windowOkUntil or 0) then
            local atBase = dist2(b:getX(), b:getY(), C.cx or 0, C.cy or 0) < (C.RADIUS + 8) ^ 2
            if atBase then
                local da, db = nearestDoor(b, from)
                if da and db then return false, "at home: using the door", da, db end
                return false, "at home: doors only"
            end
        end
        return go, why, pa, pb
    end
    return true
end
if not hookDoors() then Events.OnGameStart.Add(hookDoors) end
end) -- (section scope)


-- ---------------------------------------------------------------- "your show's on!"
-- Leave a TV on at base. When it starts teaching a skill (or a recipe) and you're not
-- watching, she runs to find you, tells you, then runs back and sits down to watch.
-- (The game has no schedule she can read, so it's the moment the show starts.)
local SKILL = { SPR=1, LFT=1, NIM=1, SNE=1, BAA=1, BUA=1, CRP=1, COO=1, FRM=1, DOC=1, ELC=1, MTL=1,
    FKN=1, CRV=1, AIM=1, REL=1, FIS=1, TRA=1, FOR=1, TAI=1, MEC=1, CMB=1, SPE=1, SBU=1, LBA=1, SBA=1,
    MAS=1, POT=1, BLA=1, GLA=1, HUS=1, BUT=1, TRK=1, RCP=1 }
local TV = {
    alert = { "Quick! The TV! You're gonna miss your show!", "Your show's on! Come on!", "TV! Now! Hurry up!" },
    found = { "Come on, come on, it's started!", "Run! It's on!", "Don't just stand there, it's on!" },
    there = { "Just in time.", "Shh, it's starting.", "Sit down, sit down." },
    done  = { "That was good.", "Learn anything?", "Right, back to it." },
}
local function tvLine(k) local l = TV[k] say(l[1 + ZombRand(#l)]) end

local function teaches(codes)
    if not codes or codes == "" then return false end
    for c in string.gmatch(codes, "([^,]+)") do
        if c:len() > 4 and SKILL[c:sub(1, 3)] then return true end
    end
    return false
end

local function tvAt(x, y, z)
    local sq = getCell():getGridSquare(x, y, z) if not sq then return nil end
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        if o and instanceof(o, "IsoTelevision") then return o end
    end
    return nil
end

C.tvCooldownUntil = 0
Events.OnDeviceText.Add(function(guid, codes, x, y, z, text)
    if not C.on or x == -1 then return end
    local p, b = getPlayer(), body()
    if not p or not b then return end
    local T = C.tvRun
    if T then
        local tsq = T.tv and T.tv:getSquare()
        if tsq and dist2(x, y, tsq:getX(), tsq:getY()) < 4 then T.lastLine = now() end
        return
    end
    if now() < C.tvCooldownUntil or not teaches(codes) then return end
    if dist2(x, y, C.cx, C.cy) > (C.RADIUS + 30) ^ 2 then return end          -- not a TV at her base
    -- a skill show on a TV at home: say in the log why he isn't coming, if he isn't (once a minute)
    local function skip(why)
        if now() >= (C.tvSkipLogAt or 0) then C.tvSkipLogAt = now() + secs(60) log("TV show on, not fetching you: " .. why) end
    end
    local asleep = false pcall(function() asleep = p:isAsleep() end)
    if asleep then return skip("you're asleep") end
    if math.floor(p:getZ()) == math.floor(z) and math.abs(p:getX() - x) <= 5 and math.abs(p:getY() - y) <= 5 then
        return skip("you're already by the TV")
    end
    if dist2(p:getX(), p:getY(), x, y) > 80 * 80 then return skip("you're too far away") end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then return skip("zombies near") end
    local tv = tvAt(x, y, z) if not tv then return skip("no TV found at the sound") end
    -- only the TV in her home (the building where you said "Make this home")
    local home, tb = nil, nil
    pcall(function() home = getCell():getGridSquare(C.cx, C.cy, C.cz):getBuilding() tb = tv:getSquare():getBuilding() end)
    if home and tb ~= home then return skip("not the TV in our house") end
    if not home and dist2(x, y, C.cx, C.cy) > (C.RADIUS + 2) ^ 2 then return skip("TV too far from home") end
    C.tvPrevAct = C.act
    endActivity()
    C.tvRun = { stage = "find", tv = tv, since = now(), lastLine = now() }
    pcall(function() Bridge.setMode("wait") end)
    if BridgeMove then BridgeMove.forcedWalk = "Run" end                        -- she hurries (jog, not sprint)
    -- a shout first, like you calling out (Q): loud enough to hear wherever you are in the house
    pcall(function() if C.voiceAny then C.voiceAny({ "Cheer", "Woohoo", "CuriousOH" }) end end)
    say(({ "HEY! Your show's on!", "HEY! TV! Come on!", "HEY! It's starting!" })[1 + ZombRand(3)])
    tvLine("alert")
    log("TV show started, going to get you")
end)

local tvTick = 0
-- her own route to a square (same floor), used to hurry to you and back to the TV
local function routeTo(b, sq)
    if not (sq and C.planRoute) or math.abs(b:getZ() - sq:getZ()) > 0.5 then return false end
    local ok, r = pcall(C.planRoute, b:getCurrentSquare(), sq)
    if not (ok and r and #r.wps > 0) then return false end
    C.route = r
    C.dest = { x = sq:getX() + 0.5, y = sq:getY() + 0.5, z = sq:getZ() }
    C.phase = "walk"
    local w = r.wps[1]
    Bridge.target = { x = w.x, y = w.y, z = w.z }
    Bridge.targetSince = now()
    local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = w.x, w.y, w.z end
    return true
end
-- the best seat for watching that TV: sofa / armchair in the same room, closest to the screen
-- every seat in the TV room, best first (sofa / armchair, close to the screen)
local function tvSeats(tv)
    local tsq = tv:getSquare()
    local troom = tsq and tsq:getRoom()
    local list = {}
    for _, o in ipairs(scanHouse(isSeat)) do
        local osq = o:getSquare()
        if osq and math.abs(osq:getZ() - tsq:getZ()) < 0.5 and (troom == nil or osq:getRoom() == troom) then
            local d = dist2(osq:getX(), osq:getY(), tsq:getX(), tsq:getY())
            local nm = ""
            pcall(function() nm = C.sprName(o):lower() end)
            if nm:find("sofa") or nm:find("couch") or nm:find("armchair") then d = d - 50 end
            if d <= 150 then list[#list + 1] = { o = o, d = d } end
        end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    local out = {}
    for _, e in ipairs(list) do out[#out + 1] = e.o end
    return out
end
local function tvSeat(tv) return tvSeats(tv)[1] end
Events.OnTick.Add(function()
    local T = C.tvRun if not T then return end
    tvTick = tvTick + 1
    if (tvTick + 215) % 10 ~= 0 then return end   -- (quick: she hurries)
    local p, b, t = getPlayer(), body(), now()
    if not p or not b or not C.on then C.tvRun = nil return end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    local function finish(k)
        if k then tvLine(k) end
        if C.sitting then pcall(function() BridgeTask.sitStandUp() end) C.sitting = false end
        pcall(function() Bridge.setPose(nil) end)
        C.tvRun = nil
        C.route, C.dest = nil, nil
        C.tvCooldownUntil = t + secs(240)
        C.act, C.phase = nil, nil
        if BridgeMove then BridgeMove.forcedWalk = nil end
        -- back to whatever she was doing before the TV, else straight on to something new
        local prev = C.tvPrevAct C.tvPrevAct = nil
        if prev and prev ~= "idle" and A[prev] then
            local ok, started = pcall(A[prev])
            if ok and started then C.act, C.lastAct = prev, prev return end
        end
        C.calmAt = nil
    end
    if danger then finish(nil) return end
    if BridgeMove then BridgeMove.forcedWalk = (T.stage == "find" or T.stage == "back") and "Run" or "Walk" end
    if Bridge.mode == "follow" then pcall(function() Bridge.setMode("wait") end) end

    if T.stage == "find" then
        local px, py, pz = p:getX(), p:getY(), p:getZ()
        local close = math.abs(b:getZ() - pz) < 1 and dist2(b:getX(), b:getY(), px, py) < 3 * 3
        if close then
            tvLine("found")
            C.route, C.phase = nil, nil
            -- straight to the seat she'll watch from (her own route), else beside the TV
            local seat = tvSeat(T.tv)
            T.seat = seat
            local target = seat and besideSpot(seat) or besideSpot(T.tv)
            if not target then finish(nil) return end
            T.stage, T.spot, T.since = "back", target, t
            if not routeTo(b, target) then goSquare(target) end
            return
        end
        -- run to you: her own route on the same floor (re-planned if you move), else her mod's walking
        local moved = not T.lastP or dist2(px, py, T.lastP[1], T.lastP[2]) > 3 * 3
        if moved or not C.route then
            T.lastP = { px, py }
            local mine = p:getCurrentSquare()
            local spot = nil
            pcall(function()
                local cell = getCell()
                for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                    local q = cell:getGridSquare(mine:getX() + d[1], mine:getY() + d[2], mine:getZ())
                    if q and q:isFree(false) and not mine:isBlockedTo(q) then spot = q break end
                end
            end)
            if not (spot and now() >= (T.planAt or 0) and routeTo(b, spot)) then
                Bridge.target = { x = px, y = py, z = pz }
                Bridge.targetSince = t
                local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = px, py, pz end
            end
            T.planAt = now() + secs(2)
        end
        if t - T.since > secs(90) then finish(nil) end   -- couldn't find you
    elseif T.stage == "back" then
        local s = T.spot
        if dist2(b:getX(), b:getY(), s:getX() + 0.5, s:getY() + 0.5) < 1.6 * 1.6 then
            C.route, C.phase, C.dest = nil, nil, nil
            -- that seat, else any other seat in the room (a seat that failed earlier gets another go)
            local sat = false
            pcall(function() if BridgeTask.active then BridgeTask.cancel("tv time") end end)   -- an old job would block sitting
            local seats = tvSeats(T.tv)
            if T.seat then table.insert(seats, 1, T.seat) end
            for _, o in ipairs(seats) do
                if C.badSeats then C.badSeats[o] = nil end
                if sitOn(o) then sat = true break end
            end
            if sat then C.sitting = true
            else
                -- no seat: sit on the floor facing the TV (not stood staring at you)
                face(T.tv)
                if C.pinHere then C.pinHere() end
                pcall(function() Bridge.setPose("Sit", nil) end)
            end
            tvLine("there")
            T.stage, T.lastLine = "watch", t
        elseif t - T.since > secs(60) then
            finish(nil)
        elseif not C.route and Bridge.target == nil then
            goSquare(s)
        end
    elseif T.stage == "watch" then
        -- watching: eyes on the TV (her mod otherwise turns her to look at you)
        if not C.sitting then
            local tsq = T.tv:getSquare()
            if tsq then pcall(function() b:faceLocationF(tsq:getX() + 0.5, tsq:getY() + 0.5) end) end
            if Bridge.pose == nil then pcall(function() Bridge.setPose("Sit", nil) end) end
        end
        -- show over (no lines for 2 minutes) -> back to her own thing
        if t - T.lastLine > secs(120) then finish(ZombRand(2) == 0 and "done" or nil) end
    end
end)


SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- doors first, shut windows
-- Her mod already prefers doors, but only if the door is within 8 tiles of the nearest
-- window. Make that 30 so she walks round to a door. (Locked doors still can't be used.)
-- And her mod only shuts windows she opened while on a job: shut them always.
local function hookWindows()
    if not (BridgeDoors and BridgeMove and BridgeMove.noteWindowOpened) then return false end
    if BridgeMove.SWMWinHooked then return true end
    BridgeMove.SWMWinHooked = true
    BridgeDoors.DETOUR_CAP = 30
    local base = BridgeMove.noteWindowOpened
    BridgeMove.noteWindowOpened = function(b, object)
        base(b, object)
        if object == nil or (BridgeTask and BridgeTask.active) then return end
        local x, y, z, fx, fy = nil, nil, nil, nil, nil
        pcall(function()
            local a, o2 = object:getSquare(), object:getOppositeSquare()
            if a then x, y, z = a:getX() + 0.5, a:getY() + 0.5, a:getZ() end
            if o2 then fx, fy = o2:getX() + 0.5, o2:getY() + 0.5 end
        end)
        if not x then return end
        BridgeMove.openWindows = BridgeMove.openWindows or {}
        for _, rec in ipairs(BridgeMove.openWindows) do if rec.obj == object then rec.tick = Bridge.time return end end
        table.insert(BridgeMove.openWindows, { obj = object, x = x, y = y, z = z, farX = fx, farY = fy, tick = Bridge.time })
    end
    return true
end
if not hookWindows() then Events.OnGameStart.Add(hookWindows) end

local winTick = 0
Events.OnTick.Add(function()
    winTick = winTick + 1
    if (winTick + 228) % 20 ~= 0 then return end
    if not (BridgeMove and BridgeMove.openWindows and #BridgeMove.openWindows > 0) then return end
    if BridgeTask and BridgeTask.active then return end   -- her mod does it itself then
    local b = body() if not b then return end
    pcall(function() BridgeMove.closeWindows(b) end)
end)
end) -- (section scope)


SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- don't stare at you
-- While she's busy at base, her mod turns her to face you every half second. Keep her
-- looking at what she's doing instead.
local faceTick = 0
Events.OnTick.Add(function()
    faceTick = faceTick + 1   -- every frame, so her mod's "turn to the player" never shows
    if not C.on or C.tvRun or C.react then return end
    if C.phase == "walk" or C.phase == "wash" or C.sitting then return end
    local b = body() if not b then return end
    if BridgeTask and BridgeTask.active then return end
    if BridgeMove and (BridgeMove.pathing or BridgeMove.moving) then return end
    -- the zombie check is heavy: every quarter second is plenty (this runs every frame)
    if faceTick % 15 == 0 or C.faceDanger == nil then
        local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
        C.faceDanger = danger
    end
    if C.faceDanger then return end
    if not C.faceX then holdFacing() end
    if not C.faceX then return end
    pcall(function() b:faceLocationF(C.faceX, C.faceY) end)
end)
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- shut doors & windows
-- At base, if she notices a door or window open near her (and you're not using it),
-- she shuts it. Not while she's walking through, so she never fights her own route.
local SHUT = { "Who left this open?", "Shut the door, were you born in a barn?", "Keeping the cold out.",
               "Don't want anything wandering in.", "There." }
local function isOpenDoor(o)
    local yes = false
    pcall(function() yes = (instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor())) and o:IsOpen() end)
    return yes
end
local function isOpenWindow(o)
    local yes = false
    pcall(function() yes = instanceof(o, "IsoWindow") and o:IsOpen() and not o:isSmashed() end)
    return yes
end
local shutTick = 0
Events.OnTick.Add(function()
    shutTick = shutTick + 1
    if (shutTick + 241) % 60 ~= 0 then return end
    if not C.on or C.tvRun or C.react or C.phase == "walk" then return end
    local b, p = body(), getPlayer()
    if not b or not p then return end
    if BridgeMove and (BridgeMove.holdDoors or BridgeMove.pathing or BridgeMove.moving or BridgeMove.openingWay) then return end
    if Bridge.target ~= nil then return end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then return end
    if C.shutAt and now() < C.shutAt then return end
    local cell = getCell()
    local bx, by, bz = math.floor(b:getX()), math.floor(b:getY()), math.floor(b:getZ())
    local seenNow = {}
    for dx = -3, 3 do
        for dy = -3, 3 do
            local sq = cell:getGridSquare(bx + dx, by + dy, bz)
            if sq then
                local objs = sq:getObjects()
                for i = 0, objs:size() - 1 do
                    local o = objs:get(i)
                    local door, win = isOpenDoor(o), (not isOpenDoor(o)) and isOpenWindow(o)
                    if door then
                        -- single doors only (double / garage doors are left alone)
                        if instanceof(o, "IsoDoor") then pcall(function() if IsoDoor.getDoubleDoorIndex(o) > 0 or IsoDoor.getGarageDoorIndex(o) > 0 then door = false end end) end
                    end
                    if door or win then
                        local ox, oy = sq:getX() + 0.5, sq:getY() + 0.5
                        local youNear = math.abs(p:getZ() - bz) < 1 and dist2(p:getX(), p:getY(), ox, oy) < 3 * 3
                        local inWay = dist2(b:getX(), b:getY(), ox, oy) < 0.9
                        -- only once it's been sat open for a while (not one someone just used)
                        local k = sq:getX() .. "," .. sq:getY() .. "," .. bz .. ":" .. i
                        seenNow[k] = (C.openSeen or {})[k] or now()
                        local longOpen = now() - seenNow[k] > secs(12)
                        if not youNear and not inWay and longOpen then
                            seenNow[k] = nil
                            C.openSeen = seenNow
                            pcall(function() b:faceLocationF(ox, oy) end)
                            if door then
                                -- single doors only (double / garage doors are left alone)
                                pcall(function() BridgeMove.toggleDoor(b, o, "single") end)
                            else
                                pcall(function() o:ToggleWindow(b) end)
                                pcall(function() b:playSound("CloseWindow") end)
                            end
                            if ZombRand(3) == 0 then say(SHUT[1 + ZombRand(#SHUT)]) end
                            C.shutAt = now() + secs(4)
                            return
                        end
                    end
                end
            end
        end
    end
    C.openSeen = seenNow
end)
end) -- (section scope)


SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- "Where are u"
-- A little marker at the top of your screen: which way she is from where you're facing,
-- and how far. Turned on/off from her menu.
C.where = false
function C.setWhere(on)
    C.where, C.whereAuto = on, false   -- "always on": stays on even when you're right by her
    local p = getPlayer() if p then p:getModData().SWMWhere = on and true or nil end
    say(on and "Here! Follow the marker." or "Okay, no more marker.")
    if C.whereUI then C.whereUI:setVisible(on) end
end
Events.OnGameStart.Add(function()
    local p = getPlayer()
    if p and p:getModData().SWMWhere then C.where = true end
end)

-- show the arrow only (from the ` key when she's far away); it switches itself off once you find her
function C.seek()
    C.where, C.whereAuto = true, true
    if C.whereUI then C.whereUI:setVisible(true) end
end
local function herXYZ()
    local b = body()
    if b then
        C.lastSeen = { b:getX(), b:getY(), b:getZ() }
        if C.whereAuto then
            local p = getPlayer()
            if p and math.abs(p:getZ() - b:getZ()) < 1 and dist2(p:getX(), p:getY(), b:getX(), b:getY()) < 9 then
                C.where, C.whereAuto = false, false
                if C.whereUI then C.whereUI:setVisible(false) end
            end
        end
        return b:getX(), b:getY(), b:getZ(), true
    end
    if C.lastSeen then return C.lastSeen[1], C.lastSeen[2], C.lastSeen[3], false end
    local st = Bridge and Bridge.store
    if st and st.waitX then return st.waitX, st.waitY, st.waitZ or 0, false end
    if C.on then return C.cx + 0.5, C.cy + 0.5, C.cz, false end
end

-- white arrow at the top of the screen pointing to her, with name + distance under it
local WhereUI = ISUIElement:derive("SWMWhereUI")
function WhereUI:new()
    local o = ISUIElement.new(self, getCore():getScreenWidth() / 2 - 120, 8, 240, 110)
    o:setAnchorLeft(true) o:setAnchorTop(true)
    return o
end
function WhereUI:prerender() end
-- never eat your mouse clicks
function WhereUI:onMouseDown() return false end
function WhereUI:onMouseUp() return false end
function WhereUI:onRightMouseDown() return false end
function WhereUI:onRightMouseUp() return false end
function WhereUI:onMouseMove() return false end
function WhereUI:onMouseWheel() return false end
function WhereUI:isMouseOver() return false end
function WhereUI:render()
    self:setX(getCore():getScreenWidth() / 2 - self.width / 2)
    if not C.where then return end
    local p = getPlayer() if not p or p:isDead() then return end
    local hx, hy, hz, loaded = herXYZ()
    if not hx then return end
    local dx, dy = hx - p:getX(), hy - p:getY()
    local dist = math.sqrt(dx * dx + dy * dy)
    local face = 0
    pcall(function() local v = p:getForwardDirection() face = math.atan2(v:getY(), v:getX()) end)
    local rel = math.atan2(dy, dx) - face           -- 0 = straight ahead, + = to your right
    local cx, cy, len = self.width / 2, 36, 26
    local sx, sy = math.sin(rel), -math.cos(rel)    -- screen direction (up = ahead)
    local tipX, tipY = cx + sx * len, cy + sy * len
    local tailX, tailY = cx - sx * len, cy - sy * len
    -- soft dark outline so it shows on bright ground, then the white arrow
    -- arrow colour: picked in sandbox options (white by default)
    local COLS = { { 1, 1, 1 }, { 1, 0.45, 0.75 }, { 1, 0.2, 0.2 }, { 1, 0.6, 0.15 }, { 1, 0.9, 0.2 },
                   { 0.35, 1, 0.4 }, { 0.35, 0.65, 1 }, { 0.7, 0.45, 1 } }
    local ci = 1 pcall(function() ci = SandboxVars.SWMLife.ArrowColor or 1 end)
    local AC = COLS[ci] or COLS[1]
    for pass = 1, 2 do
        local sz, a = pass == 1 and 7 or 4, pass == 1 and 0.35 or 0.95
        local cr, cg, cb = 0, 0, 0
        if pass == 2 then cr, cg, cb = AC[1], AC[2], AC[3] end
        local function st(x1, y1, x2, y2)
            local n = math.max(1, math.floor(math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / (sz * 0.6)))
            for i = 0, n do
                local x, y = x1 + (x2 - x1) * i / n, y1 + (y2 - y1) * i / n
                self:drawRect(x - sz / 2, y - sz / 2, sz, sz, a, cr, cg, cb)
            end
        end
        st(tailX, tailY, tipX, tipY)
        local back = 12
        local lx, ly = tipX - sx * back + (-sy) * 9, tipY - sy * back + sx * 9
        local rx, ry = tipX - sx * back - (-sy) * 9, tipY - sy * back - sx * 9
        st(tipX, tipY, lx, ly)
        st(tipX, tipY, rx, ry)
    end
    local name = "Red" pcall(function() name = Bridge.companionName() or name end)
    local txt = name .. "  " .. math.floor(dist + 0.5) .. "m"
    local fz = math.floor(hz + 0.5) - math.floor(p:getZ() + 0.5)
    if fz > 0 then txt = txt .. " (upstairs)" elseif fz < 0 then txt = txt .. " (downstairs)" end
    if not loaded then txt = txt .. " (last seen)" end
    if dist < 1.5 then txt = name .. " (right here)" end
    self:drawTextCentre(txt, cx + 1, 75, 0, 0, 0, 0.6, UIFont.Medium)
    self:drawTextCentre(txt, cx, 74, AC[1], AC[2], AC[3], 0.95, UIFont.Medium)
end
Events.OnGameStart.Add(function()
    pcall(function()
        local ui = WhereUI:new()
        ui:initialise()
        ui:addToUIManager()
        ui:setVisible(C.where)
        C.whereUI = ui
    end)
end)
end) -- (section scope)


SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- calmer, more human at home
-- Her mod's own short lines ("Up.", "I can't reach it." ...) don't fit while she's living
-- at home: mute them while chilling (not when zombies are about).
local function hookSpeak()
    if not Bridge or not Bridge.speak or Bridge.SWMSpeakHooked then return Bridge ~= nil end
    Bridge.SWMSpeakHooked = true
    local base = Bridge.speak
    Bridge.speak = function(key, ...)
        if C.on and not C.tvRun then
            local b = body()
            local danger = false
            if b then pcall(function() danger = BridgeTask.dangerNear(b) end) end
            if not danger then return "muted (chilling)" end
        end
        return base(key, ...)
    end
    return true
end
if not hookSpeak() then Events.OnGameStart.Add(hookSpeak) end

-- don't copy your weapon-out while she's chilling (unless zombies are close)
local function hookWeapon()
    if not BridgeWeapon or not BridgeWeapon.wantNow or BridgeWeapon.SWMHooked then return BridgeWeapon ~= nil end
    BridgeWeapon.SWMHooked = true
    local base = BridgeWeapon.wantNow
    BridgeWeapon.wantNow = function(b, red, ...)
        local want = base(b, red, ...)
        if want and C.on then
            local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
            local fighting = false pcall(function() fighting = (Bridge.time - BridgeWeapon.lastFight) < 600 end)
            if not danger and not fighting then return false end
        end
        return want
    end
    return true
end
if not hookWeapon() then Events.OnGameStart.Add(hookWeapon) end

-- situational lines instead of "done / what's next"
local SIT = {
    getUp = { "That was nice. Right, back to it.", "Ugh, my back.", "Can't sit around all day.",
              "Should probably do something useful.", "Okay, legs are working again." },
    hungry = { "Getting low on food...", "We need to find more tins.", "Stomach's rumbling." },
    night = { "Getting late...", "Is it bedtime yet?" },
}
function C.situational(kind)
    if ZombRand(3) ~= 0 then return end
    local h = 12 pcall(function() h = getGameTime():getHour() end)
    local list = SIT[kind] or SIT.getUp
    if kind == "getUp" and (h >= 22 or h < 5) and ZombRand(2) == 0 then list = SIT.night end
    say(list[1 + ZombRand(#list)])
end

-- is there a TV in the same room as this object?
function C.roomHasTV(o)
    local sq = o and o:getSquare()
    local room = sq and sq:getRoom()
    if not room then return false end
    local yes = false
    pcall(function()
        local sqs = room:getSquares()
        for i = 0, sqs:size() - 1 do
            local objs = sqs:get(i):getObjects()
            for j = 0, objs:size() - 1 do
                if instanceof(objs:get(j), "IsoTelevision") then yes = objs:get(j) return end
            end
            if yes then return end
        end
    end)
    return yes
end
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- her own way round the house
-- On the same floor she plans her own route, square by square, like a person who knows the house:
-- walls are walls, a boarded-up door is a wall, a normal door gets opened, walked through and shut.
-- Then she walks it in short hops (her mod only ever has to go a few steps in a straight-ish line).
local MAXN = 3500
-- he learns the house: a step he physically couldn't take (an open door, a gap the game says is free but
-- isn't) is remembered for half an hour and every route goes round it
C.badSteps = C.badSteps or {}
local function stepKey(a, b) return a:getX() .. "," .. a:getY() .. "," .. a:getZ() .. ">" .. b:getX() .. "," .. b:getY() end
function C.learnBadStep(body0, tx, ty)
    pcall(function()
        local here = body0:getCurrentSquare()
        local dx, dy = tx - (here:getX() + 0.5), ty - (here:getY() + 0.5)
        local sx, sy = 0, 0
        if math.abs(dx) >= math.abs(dy) then sx = dx > 0 and 1 or -1 else sy = dy > 0 and 1 or -1 end
        local nxt = getCell():getGridSquare(here:getX() + sx, here:getY() + sy, here:getZ())
        if not nxt then return end
        -- never "learn" a doorway shut (that's how he walled himself into a room): doors have their own handling
        if hasDoor(here) or hasDoor(nxt) then return end
        -- a person in the way (you, stood by the washer) isn't the house: you move, the step is fine again.
        -- Never remember a step that a person was blocking (that walled him off from the kitchen).
        local person = false
        pcall(function()
            local p = getPlayer()
            if p and math.abs(p:getZ() - here:getZ()) < 0.5 then
                for _, s in ipairs({ here, nxt }) do
                    if (p:getX() - (s:getX() + 0.5)) ^ 2 + (p:getY() - (s:getY() + 0.5)) ^ 2 < 2.2 * 2.2 then person = true end
                end
            end
            if nxt:getMovingObjects():size() > 0 then person = true end
        end)
        if person then log("blocked by someone at " .. stepKey(here, nxt) .. " (not remembering it)") return end
        local untilT = now() + secs(300)
        C.badSteps[stepKey(here, nxt)] = untilT
        C.badSteps[stepKey(nxt, here)] = untilT
        log("learned: can't step " .. stepKey(here, nxt) .. " (going round it from now on)")
    end)
end
local function key(x, y) return x * 100000 + y end
-- (no pcall per square: the whole search runs inside one pcall, so it stays quick)
-- an open door's leaf sticks out across the square it hangs on: walking along it (not through the doorway)
-- means walking into the door. (You saw him stood pushing against the open glass door.)
local function openLeafInWay(sq, dx, dy)
    local hit = false
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if (instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor())) and o:IsOpen() then
                local north = o:getNorth()
                if (north and dx ~= 0) or (not north and dy ~= 0) then hit = true return end
            end
        end
    end)
    return hit
end
local function passable(a, b, goal, body0)
    if not C.routeIgnoreLearned then
        local bad = C.badSteps[stepKey(a, b)]
        if bad and now() < bad then return false end
    end
    if C.routeLeaves then
        local dx, dy = b:getX() - a:getX(), b:getY() - a:getY()
        if openLeafInWay(a, dx, dy) or openLeafInWay(b, dx, dy) then return false end
    end
    if a:isBlockedTo(b) then
        -- blocked: only OK if it's a normal door (shut is fine, she opens it), never a boarded one
        local d = a:getDoorTo(b) or b:getDoorTo(a)
        if not d or C.boarded(d) then return false end
        -- a shut garage door stays shut: never her way in or out (it opens the whole house to the street)
        local garage = false pcall(function() garage = IsoDoor.getGarageDoorIndex(d) > 0 end)
        if garage and not d:IsOpen() and not C.routeFromOutside then return false end   -- (outside: his way in)
        if not d:IsOpen() and not BridgeMove.doorOpenable(body0, d) then return false end
        return true, d
    end
    -- open windows / low fences: not a way through (doors only)
    if a:isWindowTo(b) or b:isWindowTo(a) then return false end
    if a.isHoppableTo and (a:isHoppableTo(b) or b:isHoppableTo(a)) then return false end
    local d = a:getDoorTo(b) or b:getDoorTo(a)
    if d and C.boarded(d) then return false end
    if b == goal then return true, d end
    if C.routeIndoors and not inRoom(b) then return false end   -- room to room: stay indoors
    return b:isFree(false), d
end
C.passStep = function(a, b) return passable(a, b, nil, Bridge.body) end
local function search(from, to)
    local cell, z = getCell(), from:getZ()
    local fx, fy, tx, ty = from:getX(), from:getY(), to:getX(), to:getY()
    local x1, x2 = math.min(fx, tx) - 12, math.max(fx, tx) + 12
    local y1, y2 = math.min(fy, ty) - 12, math.max(fy, ty) + 12
    local prev, viaDoor = {}, {}
    local q, head = { from }, 1
    prev[key(fx, fy)] = false
    local n, body0 = 0, Bridge.body
    local you = nil
    if C.routeAvoidYou then pcall(function() you = getPlayer():getCurrentSquare() end) end
    local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    C.lastSearch = { n = 0, why = "" }
    while head <= #q do
        local a = q[head] head = head + 1
        n = n + 1 C.lastSearch.n = n
        if n > MAXN then C.lastSearch.why = "too big" return nil end
        if a == to then return prev, viaDoor end
        local ax, ay = a:getX(), a:getY()
        for di = 1, 4 do
            local bx, by = ax + dirs[di][1], ay + dirs[di][2]
            if bx >= x1 and bx <= x2 and by >= y1 and by <= y2 then
                local k = key(bx, by)
                if prev[k] == nil then
                    local b = cell:getGridSquare(bx, by, z)
                    if b then
                        local ok, door = false, nil
                        if b ~= you or b == to then ok, door = passable(a, b, to, body0) end
                        if ok then
                            prev[k] = a
                            if door then viaDoor[k] = door end
                            q[#q + 1] = b
                        else
                            prev[k] = nil
                        end
                    end
                end
            end
        end
    end
    return nil
end
-- can he walk straight from square a to square b? Three lines (his middle and each shoulder) are followed square
-- by square: every step must be one he could take (no wall, no shut door, nothing in the way), diagonals need both
-- corners clear. A door on the way breaks the line (doors get their own stop).
function C.clearLine(a, b)
    local cell, z = getCell(), a:getZ()
    local ax, ay, bx, by = a:getX() + 0.5, a:getY() + 0.5, b:getX() + 0.5, b:getY() + 0.5
    local dx, dy = bx - ax, by - ay
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.01 then return true end
    local nx, ny = -dy / len * 0.3, dx / len * 0.3
    local steps = math.ceil(len / 0.2)
    local ok = true
    pcall(function()
        for _, off in ipairs({ 0, 1, -1 }) do
            local cur = nil
            for i = 0, steps do
                local t = i / steps
                local px, py = ax + dx * t + nx * off, ay + dy * t + ny * off
                local sq = cell:getGridSquare(math.floor(px), math.floor(py), z)
                if not sq then ok = false return end
                if cur and sq ~= cur then
                    local cx, cy = sq:getX() - cur:getX(), sq:getY() - cur:getY()
                    local function step(p1, p2)
                        local good, door = C.passStep(p1, p2)
                        return good and not door
                    end
                    if cx ~= 0 and cy ~= 0 then
                        local s1 = cell:getGridSquare(cur:getX() + cx, cur:getY(), z)
                        local s2 = cell:getGridSquare(cur:getX(), cur:getY() + cy, z)
                        if not (s1 and s2 and step(cur, s1) and step(s1, sq) and step(cur, s2) and step(s2, sq)) then ok = false return end
                    elseif not step(cur, sq) then ok = false return end
                end
                cur = sq
            end
        end
    end)
    return ok
end
function C.planRoute(from, to)
    if not (from and to) or from:getZ() ~= to:getZ() then return nil end
    if from == to then return { wps = {} } end
    local z = from:getZ()
    local t0 = getTimestampMs()
    C.routeIndoors = inRoom(from) and inRoom(to)
    C.routeFromOutside = not inRoom(from) and inRoom(to)
    C.routeAvoidYou, C.routeLeaves = true, true
    local ok, prev, viaDoor = pcall(search, from, to)
    C.routeAvoidYou = nil
    if ok and not prev then ok, prev, viaDoor = pcall(search, from, to) end   -- only way is past you: fine
    C.routeLeaves = nil
    if ok and not prev then ok, prev, viaDoor = pcall(search, from, to) end   -- only way is past an open door: try
    local anyLearned = false
    for _ in pairs(C.badSteps) do anyLearned = true break end   -- (the game's Lua has no next())
    if ok and not prev and anyLearned then
        -- boxed in by what he "learned"? forget it and try again (better than being stuck in a room)
        C.routeIgnoreLearned = true
        ok, prev, viaDoor = pcall(search, from, to)
        C.routeIgnoreLearned = nil
        if ok and prev then C.badSteps = {} log("route: forgot what he'd learned (it boxed him in)") end
    end
    C.routeIndoors, C.routeFromOutside = nil, nil
    local ms = getTimestampMs() - t0
    if ms > 40 then log("route: took " .. ms .. " ms to work out") end
    if not ok then log("route: error " .. tostring(prev)) return nil end
    if not prev and (C.lastSearch and C.lastSearch.n or 0) <= 1 then
        -- not one step out of the square she's on (a new room you built, a door the planner doesn't know,
        -- stood on furniture): the game's own path-finding takes her there instead
        C.boxedLogAt = C.boxedLogAt or 0
        if now() - C.boxedLogAt > secs(60) then
            C.boxedLogAt = now()
            log(string.format("route: boxed in at %d,%d - letting the game find the way to %d,%d", from:getX(), from:getY(), to:getX(), to:getY()))
        end
        return { wps = { { sq = to, x = to:getX() + 0.5, y = to:getY() + 0.5, z = z } }, i = 1, at = now(), best = 1e9, bestAt = now(), replans = 0, direct = true }
    end
    if not prev then
        C.routeFailAt = now()
        local ls = C.lastSearch or {}
        log(string.format("route: no way found on this floor (%d,%d -> %d,%d z%d, %d squares looked at %s)",
            from:getX(), from:getY(), to:getX(), to:getY(), z, ls.n or 0, ls.why or ""))
        return nil
    end
    -- walk back from the goal
    local path = {}
    local s = to
    while s do
        table.insert(path, 1, s)
        s = prev[key(s:getX(), s:getY())]
    end
    -- waypoints: as few as possible. From each point he walks in a straight line to the FURTHEST square he can
    -- reach without brushing a wall, a corner or furniture (checked with his body's width), and always stops
    -- either side of a door (opened as he gets there, shut behind him). Works the same in a shed or a mansion.
    local function at(sq) return { sq = sq, x = sq:getX() + 0.5, y = sq:getY() + 0.5, z = z } end
    local function doorAt(i) return viaDoor[key(path[i]:getX(), path[i]:getY())] end
    local wps, anchor = {}, 1
    local guard = 0
    C.routeLeaves = true   -- (straight lines never brush past an open door either)
    while anchor < #path and guard < 400 do
        guard = guard + 1
        -- the next door on the way (its square), if any
        local doorI = nil
        for k = anchor + 1, #path do if doorAt(k) then doorI = k break end end
        local limit = doorI and (doorI - 1) or #path
        local j = anchor + 1
        if limit > anchor then
            j = anchor + 1
            for k = anchor + 2, limit do
                if C.clearLine(path[anchor], path[k]) then j = k else break end
            end
            if j > limit then j = limit end
            wps[#wps + 1] = at(path[j])
            anchor = j
        end
        if doorI and anchor == doorI - 1 then
            local w = at(path[doorI])
            w.door = doorAt(doorI)
            wps[#wps + 1] = w
            anchor = doorI
        elseif not doorI and anchor >= #path then
            break
        elseif limit <= anchor and not doorI then
            break
        end
    end
    C.routeLeaves = nil
    return { wps = wps, i = 1, at = now(), best = 1e9, bestAt = now(), replans = 0 }
end

local function setHop(w)
    Bridge.target = { x = w.x, y = w.y, z = w.z }
    Bridge.targetSince = now()
    Bridge.pose = nil
    local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = w.x, w.y, w.z end
end
local function shutBehind(b, R)
    local d = R.shut
    if not d then return end
    local p = getPlayer()
    local youNear = false
    pcall(function() local sq = d:getSquare() youNear = p and dist2(p:getX(), p:getY(), sq:getX(), sq:getY()) < 3 * 3 end)
    if not youNear then pcall(function() if d:IsOpen() then BridgeMove.toggleDoor(b, d) end end) end
    R.shut = nil
end

local routeTick = 0
-- dropping a route with a door she opened still open: remember it, she goes back and shuts it
local function forget(R)
    if R and R.shut then
        local open = false pcall(function() open = R.shut:IsOpen() end)
        if open then table.insert(C.leftOpen, { door = R.shut }) end
        R.shut = nil
    end
    C.route = nil
end
C.forgetRoute = forget
Events.OnTick.Add(function()
    routeTick = routeTick + 1
    if (routeTick + 3) % 5 ~= 0 then return end   -- (often, so she doesn't pause at every point)
    local R = C.route
    if not R then return end
    if not C.on or C.phase ~= "walk" then forget(R) return end
    local b = body() if not b then return end
    local w = R.wps[R.i]
    if not w then forget(R) return end
    local bx, by = b:getX(), b:getY()
    local d = dist2(bx, by, w.x, w.y)
    -- the door she just came through: shut it once she's a step past it
    if R.shut and R.shutAfter and R.i > R.shutAfter then
        local ds = nil pcall(function() ds = R.shut:getSquare() end)
        if ds and dist2(bx, by, ds:getX() + 0.5, ds:getY() + 0.5) > 1.6 * 1.6 then shutBehind(b, R) end
    end
    -- a door coming up (this hop or the next): open it as she gets there, don't stop for it
    local dw = w.door and w or (R.wps[R.i + 1] and R.wps[R.i + 1].door and R.wps[R.i + 1]) or nil
    if dw and not dw.opened then
        local ds = nil pcall(function() ds = dw.door:getSquare() end)
        local near = ds and dist2(bx, by, ds:getX() + 0.5, ds:getY() + 0.5) < 3.2 * 3.2   -- opened a step ahead: he never meets it shut
        if near then
            local open = false pcall(function() open = dw.door:IsOpen() end)
            if not open then
                local ok = false pcall(function() ok = BridgeMove.openDoor(b, dw.door) ~= false end)
                if not ok then
                    log("route: a door wouldn't open, finding another way")
                    C.badDoorUntil[dw.door] = now() + secs(600)   -- a wall to her for 10 minutes
                    R.replans = R.replans + 1
                    forget(R)
                    return
                end
                R.shut, R.shutAfter = dw.door, (dw == w) and R.i or R.i + 1
            end
            dw.opened = true
        end
    end
    -- look ahead: if he can already walk straight to a later point (not past a door), go for that one now -
    -- he cuts the corner like a person instead of walking to each point, stopping, then turning
    if not w.door and R.wps[R.i + 1] and routeTick % 15 == 3 then
        local here = b:getCurrentSquare()
        local best = nil
        if here then
            for k = R.i + 1, math.min(#R.wps, R.i + 6) do
                local wk = R.wps[k]
                if wk.door then break end
                local sq = getCell():getGridSquare(math.floor(wk.x), math.floor(wk.y), math.floor(wk.z or b:getZ()))
                if sq and C.clearLine and C.clearLine(here, sq) then best = k end
            end
        end
        if best then
            R.i = best
            R.best, R.bestAt = 1e9, now()
            w = R.wps[R.i]
            d = dist2(bx, by, w.x, w.y)
            setHop(w)
        end
    end
    -- how close counts as "there": the point before a door is passed quickly (no standing in front of it).
    -- A plain corner point counts from a step and a half away, so he flows on to the next one without slowing down
    local nextIsDoor = R.wps[R.i + 1] and R.wps[R.i + 1].door
    local r = R.wps[R.i + 1] and 1.5 or 0.8
    if nextIsDoor and (not R.wps[R.i + 1].door.IsOpen or R.wps[R.i + 1].opened) then r = 1.3 end
    if w.door then r = 1.0 end
    if d < r * r then
        R.i = R.i + 1
        R.best, R.bestAt = 1e9, now()
        local nw = R.wps[R.i]
        if not nw then
            pcall(function() local f = C.dest if f then Bridge.target = { x = f.x, y = f.y, z = f.z } end end)
            if R.shut then shutBehind(b, R) end
            C.route = nil   -- there: the normal "arrived" check takes it from here
            return
        end
        setHop(nw)
        return
    end
    -- keep her mod on the current hop
    if Bridge.target == nil or math.abs((Bridge.target.x or 0) - w.x) > 0.01 or math.abs((Bridge.target.y or 0) - w.y) > 0.01 then setHop(w) end
    -- progress check: no closer for 5 seconds = something's in the way
    if d < R.best - 0.05 then R.best, R.bestAt = d, now() end
    -- you're the thing in the way: "excuse me" and round you, no standing there waiting
    local pp = getPlayer()
    if pp and now() - R.bestAt > secs(1.5) and math.abs(pp:getZ() - b:getZ()) < 0.5
        and dist2(pp:getX(), pp:getY(), bx, by) < 1.6 * 1.6 then
        if now() >= (C.excuseAt or 0) then
            C.excuseAt = now() + secs(45)
            say(({ "Excuse me.", "Scuse me.", "Sorry, just squeezing past.", "Coming through." })[1 + ZombRand(4)])
        end
        local here = b:getCurrentSquare()
        local goal = C.dest and getCell():getGridSquare(math.floor(C.dest.x), math.floor(C.dest.y), math.floor(C.dest.z or b:getZ()))
        if here and goal then
            local ok2, nr = pcall(C.planRoute, here, goal)
            if ok2 and nr and #nr.wps > 0 then
                nr.replans = R.replans
                nr.shut, nr.shutAfter = R.shut, 0
                C.route = nr
                setHop(nr.wps[1])
                return
            end
        end
        R.bestAt = now()
    end
    if now() - R.bestAt > secs(5) then
        if d >= 0.5 and not w.door then C.learnBadStep(b, w.x, w.y) end
        if w.door == nil and d < 1.8 * 1.8 then
            -- close enough to this point (furniture on it): skip to the next one
            R.i = R.i + 1
            R.best, R.bestAt = 1e9, now()
            local nw = R.wps[R.i]
            if nw then setHop(nw) else forget(R) end
            return
        end
        R.replans = R.replans + 1
        local here = b:getCurrentSquare()
        local goal = C.dest and getCell():getGridSquare(math.floor(C.dest.x), math.floor(C.dest.y), math.floor(C.dest.z or b:getZ()))
        if R.replans <= 2 and here and goal then
            local ok, nr = pcall(C.planRoute, here, goal)
            if ok and nr and #nr.wps > 0 then
                nr.replans = R.replans
                nr.shut, nr.shutAfter = R.shut, 0   -- still shuts the door she came through
                C.route = nr
                setHop(nr.wps[1])
                local info = ""
                pcall(function()
                    info = string.format(" (at %.1f,%.1f z%d, was heading for %.1f,%.1f%s, act=%s, state=%s)", bx, by,
                        math.floor(b:getZ()), w.x, w.y, w.door and " - a door" or "", tostring(C.act), tostring(b:getActionStateName()))
                end)
                log("route: stuck, worked out a new way" .. info)
                return
            end
        end
        log("route: can't get there, doing something else")
        C.markFail(C.act)
        forget(R)
        Bridge.target = nil
        endActivity()
    end
end)
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- doors, like a person
-- Walking somewhere and there's a door in the way: open it, walk through, shut it behind her
-- (if it was shut), then carry on with the job. Never a boarded-up door.
local doorTick = 0
local function isDoorObj(o) return instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor()) end
Events.OnTick.Add(function()
    doorTick = doorTick + 1
    if (doorTick + 7) % 15 ~= 0 then return end
    local b = body() if not b then C.doorHelp = nil return end
    local H = C.doorHelp
    if H then
        local bx, by = b:getX(), b:getY()
        if dist2(bx, by, H.fx, H.fy) < 0.9 then H.passed = true end
        if H.passed and dist2(bx, by, H.dx, H.dy) > 1.6 * 1.6 then
            -- through and clear of it: shut it behind her (if it was shut), unless you're right there using it
            if H.wasShut then
                local p = getPlayer()
                local youNear = p and dist2(p:getX(), p:getY(), H.dx, H.dy) < 3 * 3
                if not youNear then pcall(function() if H.door:IsOpen() then BridgeMove.toggleDoor(b, H.door) end end) end
            end
            C.doorHelp = nil
            return
        end
        if now() - H.at > secs(10) then C.doorHelp = nil end   -- gave up on this one, her mod takes over
        return
    end
    if not C.on or C.phase ~= "walk" or not C.dest or C.route then return end
    local here = b:getCurrentSquare() if not here then return end
    local gx, gy = C.dest.x, C.dest.y
    if C.dest.z and math.abs(C.dest.z - here:getZ()) > 0.5 then return end   -- other floor: stairs first, her mod does that
    local bx, by = b:getX(), b:getY()
    local myD = dist2(bx, by, gx, gy)
    if myD < 2 * 2 then return end
    local cell = getCell()
    -- is she stood still? (then any door that gets her closer will do)
    local still = C.doorLastPos and dist2(bx, by, C.doorLastPos[1], C.doorLastPos[2]) < 0.04
    C.doorLastPos = { bx, by }
    local goalRoom = nil
    pcall(function() local gq = cell:getGridSquare(math.floor(gx), math.floor(gy), here:getZ()) goalRoom = gq and gq:getRoom() end)
    local best, boardedAhead = nil, nil
    for _, d in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local q = cell:getGridSquare(here:getX() + d[1], here:getY() + d[2], here:getZ())
        local objs = q and q:getObjects()
        for i = 0, (objs and objs:size() or 0) - 1 do
            local o = objs:get(i)
            if isDoorObj(o) then pcall(function()
                local s1, s2 = o:getSquare(), o:getOppositeSquare()
                if not (s1 and s2) then return end
                local d1 = dist2(bx, by, s1:getX() + 0.5, s1:getY() + 0.5)
                local d2 = dist2(bx, by, s2:getX() + 0.5, s2:getY() + 0.5)
                local near, far = s1, s2
                if d2 < d1 then near, far = s2, s1 end
                if math.min(d1, d2) > 1.6 * 1.6 then return end
                -- only a door that gets her closer to where she's going
                local farD = dist2(far:getX() + 0.5, far:getY() + 0.5, gx, gy)
                local nearD = dist2(near:getX() + 0.5, near:getY() + 0.5, gx, gy)
                if farD + 0.5 >= nearD then return end
                -- boarded up (planks or metal): that's a wall. Remember it, go round by an open door
                if C.boarded(o) then boardedAhead = o return end
                -- walking along fine: only the door into the room she's going to (not a cupboard on the way)
                if not still and far:getRoom() ~= goalRoom then return end
                if not o:IsOpen() and not BridgeMove.doorOpenable(b, o) then return end
                if not best or farD < best.farD then best = { door = o, near = near, far = far, farD = farD } end
            end) end
        end
    end
    if not best and boardedAhead and C.nearestDoor then
        local da, db = C.nearestDoor(b, here)
        if da and db then
            pcall(function() BridgeMove.setGapWay(da, db) end)
            C.doorHelpAt = now()
            if C.lastBoardedLog ~= boardedAhead then
                C.lastBoardedLog = boardedAhead
                log("boarded-up door in the way: going round by the open one at " .. da:getX() .. "," .. da:getY())
            end
        else
            -- no open door to this part of the house: give up on this job
            log("boarded-up door and no other way: doing something else")
            Bridge.target = nil
            endActivity()
        end
        return
    end
    if not best then return end
    local wasShut = not best.door:IsOpen()
    if wasShut then
        local ok = false pcall(function() ok = BridgeMove.openDoor(b, best.door) ~= false end)
        if not ok then return end
    end
    pcall(function() BridgeMove.setGapWay(best.near, best.far) end)
    local dsq = best.door:getSquare()
    C.doorHelp = { door = best.door, wasShut = wasShut, at = now(),
        fx = best.far:getX() + 0.5, fy = best.far:getY() + 0.5, dx = dsq:getX() + 0.5, dy = dsq:getY() + 0.5 }
    C.doorHelpAt = now()
    log("door: " .. (wasShut and "opened it, " or "") .. "walking through")
end)
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- unstick + fail-safe
-- Stuck in a doorway / not moving while she should be walking: nudge her into the house.
-- Fell through the floor / out of the world: put her back at her chill spot.
local stuckTick, lastPos, stillSince, lastJob = 0, nil, nil, nil
Events.OnTick.Add(function()
    stuckTick = stuckTick + 1
    if (stuckTick + 254) % 30 ~= 0 then return end
    local b = body() if not b then return end
    if not C.on then lastPos, stillSince = nil, nil return end
    local t = now()
    local sq = nil pcall(function() sq = b:getCurrentSquare() end)
    -- fail-safe: no floor under her for a few seconds (basements are below 0, so that's fine)
    -- also counts: a square with no floor under her (fell through the map), unless it's stairs
    local holeUnder = false
    pcall(function() holeUnder = sq ~= nil and sq:getFloor() == nil and not sq:HasStairs() end)
    if sq == nil or holeUnder then C.noFloor = (C.noFloor or 0) + 1 else C.noFloor = 0 end
    if C.noFloor >= 4 and C.on then
        C.noFloor = 0
        local home = getCell():getGridSquare(C.cx, C.cy, C.cz)
        if home then
            pcall(function() b:setX(C.cx + 0.5) b:setY(C.cy + 0.5) b:setZ(C.cz) b:setLastX(C.cx + 0.5) b:setLastY(C.cy + 0.5) end)
            pcall(function() b:setCurrent(home) end)
            C.forceStand()
            log("fail-safe: she was out of the world, put back home")
        end
        return
    end
    local x, y = b:getX(), b:getY()
    -- a new job (e.g. off to the shower) starts the stood-still clock again
    local job = tostring(C.act) .. "|" .. tostring(C.phase) .. "|" .. tostring(C.dest and C.dest.x) .. "," .. tostring(C.dest and C.dest.y)
    if job ~= lastJob then lastJob, stillSince = job, nil end
    if lastPos and dist2(x, y, lastPos[1], lastPos[2]) < 0.05 then
        stillSince = stillSince or t
    else
        stillSince = nil
    end
    lastPos = { x, y }
    if not stillSince then return end
    -- stuck in or next to a doorway (a door, open or shut, or an empty door frame): sort it fast.
    -- Stood still mid-walk elsewhere: 6s.
    local inDoorway = false
    pcall(function()
        local cell0 = getCell()
        for _, d in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local q = cell0:getGridSquare(sq:getX() + d[1], sq:getY() + d[2], sq:getZ())
            if q then
                if q.has and IsoFlagType and IsoFlagType.DoorWallN and (q:has(IsoFlagType.DoorWallN) or q:has(IsoFlagType.DoorWallW)) then inDoorway = true end
                local objs = q:getObjects()
                for i = 0, objs:size() - 1 do
                    local o = objs:get(i)
                    if instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor()) then inDoorway = true end
                end
            end
            if inDoorway then break end
        end
    end)
    local meantToWalk = C.phase == "walk"
    if t - stillSince < secs((inDoorway and meantToWalk) and 1.5 or 3.5) then return end
    if not (inDoorway or meantToWalk) then return end
    if Bridge.pose ~= nil or C.sitting or C.tvRun or C.react then return end
    if C.phase == "pose" or C.phase == "sit" or C.phase == "wash" or now() < (C.inBedUntil or 0) then return end
    if C.doorHelp or (C.doorHelpAt and now() - C.doorHelpAt < secs(4)) then return end   -- going through a door right now
    if C.route then return end   -- on her own route: that handles getting stuck itself
    if BridgeTask and BridgeTask.active then return end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then return end
    -- step through: the free square that gets her closest to where she's going (else the nearest room square)
    local cell, bx, by, bz = getCell(), math.floor(x), math.floor(y), math.floor(b:getZ())
    local goal = C.dest or Bridge.target
    -- remember the step he was trying to take (towards where her mod was walking him)
    do local tg = Bridge.target or C.dest if tg and C.learnBadStep and not inDoorway then C.learnBadStep(b, tg.x, tg.y) end end
    -- going outside (a smoke, the car)? then the square past the door is fine too
    local goalOut = false
    pcall(function()
        local gq = goal and cell:getGridSquare(math.floor(goal.x), math.floor(goal.y), math.floor(goal.z or bz))
        goalOut = gq ~= nil and not inRoom(gq)
    end)
    local best, bd = nil, 1e12
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local s2 = cell:getGridSquare(bx + d[1], by + d[2], bz)
        -- never through a shut door or wall (a locked door stays locked for her too)
        local shut = true pcall(function() shut = sq:isBlockedTo(s2) end)
        if s2 and not shut and (inRoom(s2) or goalOut) and s2:isFree(false) then
            local k = goal and dist2(s2:getX() + 0.5, s2:getY() + 0.5, goal.x, goal.y) or 1
            if k < bd then best, bd = s2, k end
        end
    end
    -- (no more teleporting her a step: you saw her jump back and walk at the same thing again)
    -- instead: plan her own route from here if it's the same floor, else drop the job
    -- the same spot again and again (something there she can't get past): give up on it, do something else
    local dkey = C.dest and (math.floor(C.dest.x) .. "," .. math.floor(C.dest.y) .. "," .. tostring(C.dest.z)) or ""
    if dkey == C.unstuckKey then C.unstuckCount = (C.unstuckCount or 0) + 1 else C.unstuckKey, C.unstuckCount = dkey, 1 end
    if C.unstuckCount > 2 and C.on then
        C.unstuckCount = 0
        log("unstuck: can't get to that spot, doing something else")
        if C.markFail then C.markFail(C.act) end
        endActivity()
        stillSince = nil
        return
    end
    if goal and C.planRoute and C.dest and math.abs((C.dest.z or bz) - bz) < 0.5 and not C.route then
        local gq = cell:getGridSquare(math.floor(C.dest.x), math.floor(C.dest.y), math.floor(C.dest.z or bz))
        local ok, r = pcall(C.planRoute, sq, gq)
        if ok and r and #r.wps > 0 then
            C.route = r
            local w = r.wps[1]
            Bridge.target = { x = w.x, y = w.y, z = w.z }
            Bridge.targetSince = now()
            stillSince = nil
            local info = ""
            pcall(function()
                info = string.format(" at %.1f,%.1f -> %s,%s z%s (%d points, first %.1f,%.1f) act=%s",
                    x, y, tostring(math.floor(C.dest.x)), tostring(math.floor(C.dest.y)), tostring(C.dest.z), #r.wps,
                    r.wps[1].x, r.wps[1].y, tostring(C.act))
            end)
            log("unstuck: worked out her own way from here" .. info)
            return
        end
    end
    -- the same doorway again and again: that way isn't working, give up on this job
    C.doorNudges = C.doorNudges or {}
    if inDoorway then table.insert(C.doorNudges, t) end
    while #C.doorNudges > 0 and t - C.doorNudges[1] > secs(25) do table.remove(C.doorNudges, 1) end
    if inDoorway and #C.doorNudges >= 4 then
        C.doorNudges = {}
        stillSince = nil
        Bridge.target = nil
        pcall(function() local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = b:getX(), b:getY(), b:getZ() end end)
        if C.on then endActivity() end
        C.calmAt = now() + secs(4)
        log("doorway loop: can't get through there, doing something else")
        return
    end
    if inDoorway and goal and C.phase == "walk" then
        -- keep going where she was going (don't drop the job for a door)
        stillSince = nil
        log("unstuck: through the doorway")
        return
    end
    Bridge.target = nil
    pcall(function() local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = b:getX(), b:getY(), b:getZ() end end)
    if C.on then C.markFail(C.act) endActivity() end
    -- stuck 3 times in 3 minutes = truly trapped: a window is allowed for a moment
    C.stuckLog = C.stuckLog or {}
    table.insert(C.stuckLog, now())
    while #C.stuckLog > 0 and now() - C.stuckLog[1] > secs(180) do table.remove(C.stuckLog, 1) end
    if #C.stuckLog >= 3 then C.windowOkUntil = now() + secs(20) C.stuckLog = {} end
    stillSince = nil
    local why = ""
    pcall(function()
        why = string.format(" at %d,%d,%d obstacle=%s path=%s state=%s weight=%s",
            math.floor(b:getX()), math.floor(b:getY()), math.floor(b:getZ()), tostring(BridgeMove.obstacle),
            tostring(BridgeMove.pathResult), tostring(b:getActionStateName()),
            tostring(BridgeInventory and BridgeInventory.weightText and BridgeInventory.weightText(b) or (b:getInventory() and string.format("%.1f", b:getInventory():getCapacityWeight()))))
    end)
    log("unstuck: she'd been standing still " .. (inDoorway and "in a doorway" or "mid-walk") .. why)
end)
end) -- (section scope)

-- ---------------------------------------------------------------- Batch 2: she notices YOU
-- While she's chilling at base she keeps an eye on what you're doing and reacts like a person:
-- you come in hurt -> she patches you up; you come in out of breath -> scared, checks the window;
-- you're reading -> keeps you company; crafting in the garden -> comes to look (and nags if it's
-- raining); playing music -> comes over and claps. Each has a cooldown so it doesn't nag.
local function stat(p, name)
    local v = nil
    local st = p:getStats()
    if not st then return nil end
    if CharacterStat and CharacterStat[name] and st.get then
        pcall(function() v = st:get(CharacterStat[name]) end)
    elseif name == "ENDURANCE" and st.getEndurance then
        pcall(function() v = st:getEndurance() end)
    end
    return v
end
local function hurt(p)
    local yes = false
    pcall(function()
        local bd = p:getBodyDamage()
        if bd.getNumPartsBleeding and (bd:getNumPartsBleeding() or 0) > 0 then yes = true end
        if bd.getHealth and (bd:getHealth() or 100) < 65 then yes = true end
    end)
    return yes
end
local function actionType(p)
    local t = ""
    pcall(function()
        local q = ISTimedActionQueue.getTimedActionQueue(p)
        local a = q and q.queue and q.queue[1]
        if a then t = tostring(a.Type or "") end
    end)
    return t
end
local function raining()
    local r = 0 pcall(function() r = getClimateManager():getRainIntensity() end)
    return r > 0.15
end
local function isNight()
    local h = 12 pcall(function() h = getGameTime():getHour() end)
    return h >= 21 or h < 6
end
local function sayL(list) if SWMChatty and not SWMChatty() then return end say(list[1 + ZombRand(#list)]) end

local RX = {
    hurt     = { "Oh my god, you're hurt! Sit down, let me look.", "You're bleeding! Come here, let me fix that.",
                 "What happened out there?! Let me see." },
    chased   = { "Were you chased?!", "What's wrong? Is something out there?", "Why are you out of breath? What happened?" },
    clear    = { "I don't see anything... I think you lost them.", "Looks clear. You okay?", "Nothing out there. Catch your breath." },
    notClear = { "They're out there! Stay away from the windows.", "I can see them... keep quiet.", "Oh no. They followed you." },
    read     = { "Need a drink while you read?", "What are you reading?", "I'll keep you company.", "Don't mind me, I'll be quiet." },
    craft    = { "Whatcha making?", "Ooh, that's actually pretty good.", "Careful with that knife.", "You're good with your hands, huh?" },
    craftCold= { "It's freezing, come inside soon.", "Don't stay out too long, it's dark." },
    rain     = { "You're getting soaked! Come inside!", "It's pouring, get in here!", "Seriously, come in, you'll catch a cold!" },
    music    = { "Again! Play it again!", "That was beautiful.", "I didn't know you could play!", "Encore!" },
}

C.rxCool = C.rxCool or {}
local function ready(kind, cool) return now() >= (C.rxCool[kind] or 0) end
local function cool(kind, s) C.rxCool[kind] = now() + secs(s) end

local function startReact(kind, data)
    if C.act then endActivity() end
    C.react = data or {}
    C.react.kind, C.react.since = kind, now()
    log("reacting to you: " .. tostring(kind))
    pcall(function() Bridge.setMode("wait") end)
end
local function endReact()
    C.react = nil
    C.route, C.dest = nil, nil
    pcall(function() Bridge.setPose(nil) end)
    if C.sitting then pcall(function() BridgeTask.sitStandUp() end) C.sitting = false end
    C.act, C.phase = nil, nil
end
local function goNear(p, d)
    local px, py, pz = p:getX(), p:getY(), p:getZ()
    local b = body()
    -- on her way already (her own route round the furniture): let her get on with it
    if C.route and C.phase == "walk" then return end
    -- work out a free spot near you and her own route to it (round sofas and tables, through doors)
    if C.planRoute and math.abs(b:getZ() - pz) < 0.5 and now() >= (C.reactPlanAt or 0) then
        C.reactPlanAt = now() + secs(3)
        local cell, mine = getCell(), p:getCurrentSquare()
        local room = mine and mine:getRoom()
        local best, bd = nil, 1e9
        for x = math.floor(px) - 3, math.floor(px) + 3 do for y = math.floor(py) - 3, math.floor(py) + 3 do
            local q = cell:getGridSquare(x, y, math.floor(pz))
            local dd = (x + 0.5 - px) ^ 2 + (y + 0.5 - py) ^ 2
            if q and q ~= mine and dd >= 1 and dd <= (d + 1) ^ 2 and q:isFree(false) then
                local k = dist2(x + 0.5, y + 0.5, b:getX(), b:getY()) + (q:getRoom() == room and 0 or 50)
                if k < bd then best, bd = q, k end
            end
        end end
        if best then
            local ok, r = pcall(C.planRoute, b:getCurrentSquare(), best)
            if ok and r and #r.wps > 0 then
                C.route = r
                C.dest = { x = best:getX() + 0.5, y = best:getY() + 0.5, z = best:getZ() }
                C.phase = "walk"
                local w = r.wps[1]
                Bridge.target = { x = w.x, y = w.y, z = w.z }
                Bridge.targetSince = now()
                local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = w.x, w.y, w.z end
                return
            end
        end
    end
    local dx, dy = b:getX() - px, b:getY() - py
    local l = math.sqrt(dx * dx + dy * dy)
    if l < 0.1 then return end
    local tx, ty = px + dx / l * d, py + dy / l * d
    local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = tx, ty, pz end
    Bridge.target = { x = tx, y = ty, z = pz }
    Bridge.targetSince = now()
end
local function atBase(p)
    return C.on and dist2(p:getX(), p:getY(), C.cx, C.cy) < (C.RADIUS + 12) ^ 2 and math.abs(p:getZ() - C.cz) < 2
end

local wasOutsideAt, rxTick = 0, 0
Events.OnTick.Add(function()
    rxTick = rxTick + 1
    if (rxTick + 267) % 30 ~= 0 then return end
    local p, b = getPlayer(), body()
    if not p or not b or not C.on or C.tvRun then return end
    local t = now()
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if p:getSquare() and not inRoom(p:getSquare()) then wasOutsideAt = t end

    -- a reaction is running
    local R = C.react
    if R then
        if danger and R.kind ~= "heal" then endReact() return end
        if t - R.since > secs(R.max or 90) then endReact() return end
        local close = math.abs(p:getZ() - b:getZ()) < 1 and dist2(p:getX(), p:getY(), b:getX(), b:getY()) < 2.5 * 2.5
        if R.kind == "heal" then
            if R.started and not (BridgeHeal and BridgeHeal.active) and t - R.since > secs(4) then endReact() end
            if not R.started then
                local ok = pcall(function() BridgeHeal.request() end)
                R.started = true
                if not ok then endReact() end
            end
        elseif R.kind == "chased" then
            if R.stage == "go" then
                if R.spot and dist2(b:getX(), b:getY(), R.spot:getX() + 0.5, R.spot:getY() + 0.5) < 1.6 then
                    pcall(function() b:faceThisObject(R.win) end)
                    R.stage, R.lookUntil = "look", t + secs(rnd(5, 8))
                elseif t - R.since > secs(25) then R.stage, R.lookUntil = "look", t end
            elseif R.stage == "look" and t >= R.lookUntil then
                sayL(zombiesNear(p, 25) > 0 and RX.notClear or RX.clear)
                endReact()
            end
        elseif R.kind == "company" or R.kind == "watch" or R.kind == "music" then
            -- go to you, then stay near (sat if there's a seat for reading), facing you
            if not R.arrived then
                goNear(p, R.kind == "company" and 2.0 or 2.5)
                if close or dist2(p:getX(), p:getY(), b:getX(), b:getY()) < 3 * 3 then
                    R.arrived, R.arrivedAt = true, t
                    C.route, C.phase, C.dest = nil, nil, nil
                    Bridge.target = nil
                    pcall(function() b:faceLocationF(p:getX(), p:getY()) end)
                    if R.kind == "company" then
                        sayL(RX.read)
                        local seat = findNear(p, 4, isSeat, true)[1]
                        if seat and ZombRand(2) == 0 and sitOn(seat.o) then C.sitting = true end
                    elseif R.kind == "music" then
                        pcall(function() Bridge.setPose("EmoteClap", 4) end)
                        sayL(RX.music)
                    else
                        if raining() then sayL(RX.rain) R.nag = 1
                        elseif isNight() then sayL(RX.craftCold)
                        else sayL(RX.craft) end
                    end
                end
            else
                -- you've moved off (still playing / reading somewhere else): go after you again
                if not C.sitting and (math.abs(p:getZ() - b:getZ()) >= 1 or dist2(p:getX(), p:getY(), b:getX(), b:getY()) > 4.5 * 4.5) then
                    R.arrived = false
                    C.reactPlanAt = 0
                end
                if not C.sitting then pcall(function() b:faceLocationF(p:getX(), p:getY()) end) end
                -- the thing you were doing has stopped -> she leaves you to it
                local still = R.check and R.check(p)
                -- you're still playing: she enjoys it - dances, claps, cheers (a new move every few seconds)
                if R.kind == "music" and still and t >= (R.nextMove or 0) then
                    R.nextMove = t + secs(rnd(5, 9))
                    local moves = { "EmoteClap", "SWMClap" }
                    if C.hasLifestyle and C.hasLifestyle() then
                        moves = { "SWMDance1", "SWMDance2", "SWMDance3", "SWMClap", "EmoteClap", "SWMDance4" }
                    end
                    pcall(function() Bridge.setPose(moves[1 + ZombRand(#moves)], 8) end)
                    if ZombRand(3) == 0 then C.voiceAny({ "Cheer", "Woohoo", "DanceHappy" }) end
                end
                if not still or t - R.arrivedAt > secs(R.stay or 60) then
                    if R.kind == "music" and not still then pcall(function() Bridge.setPose("EmoteClap", 3) end) end
                    endReact()
                elseif R.kind == "watch" and R.nag and raining() and t - R.arrivedAt > secs(12 * R.nag) and R.nag < 3 then
                    R.nag = R.nag + 1
                    sayL(RX.rain)
                end
            end
        end
        return
    end

    if not atBase(p) or danger then return end
    local asleep = false pcall(function() asleep = p:isAsleep() end)
    if asleep then return end

    -- 1. you come in hurt
    if hurt(p) and ready("hurt") and inRoom(p:getSquare()) then
        cool("hurt", 300)
        sayL(RX.hurt)
        startReact("heal", { max = 120 })
        if BridgeMove then BridgeMove.forcedWalk = "Run" end   -- hurries over (jog), no jumping to you
        return
    end
    -- 2. you run in out of breath (were outside a moment ago)
    local endu = stat(p, "ENDURANCE")
    if endu and endu < 0.5 and ready("chased") and inRoom(p:getSquare()) and t - wasOutsideAt < secs(20) then
        cool("chased", 300)
        sayL(RX.chased)
        local w = findNear(p, 8, function(o) return instanceof(o, "IsoWindow") and C.canSeeOut(o) end)[1]
        local spot = w and besideSpot(w.o)
        if spot then
            startReact("chased", { stage = "go", win = w.o, spot = spot, max = 40 })
            local st = Bridge.store if st then st.waitX, st.waitY, st.waitZ = spot:getX() + 0.5, spot:getY() + 0.5, spot:getZ() end
            Bridge.target = { x = spot:getX() + 0.5, y = spot:getY() + 0.5, z = spot:getZ() }
            Bridge.targetSince = t
            if BridgeMove then BridgeMove.forcedWalk = "Run" end   -- she hurries (jog, not sprint)
        end
        return
    end
    local a = actionType(p):lower()
    -- 3. you're reading
    if a:find("read") and ready("read") and inRoom(p:getSquare()) then
        cool("read", 480)
        startReact("company", { max = 120, stay = rnd(45, 90), check = function(pp) return actionType(pp):lower():find("read") ~= nil end })
        return
    end
    -- 4. music
    local function isMusic(x)
        for _, w in ipairs({ "music", "instrument", "guitar", "piano", "violin", "drum", "sax", "trumpet", "flute",
                             "harmonica", "banjo", "keyboard", "sing", "bass", "ukulele", "playinstr" }) do
            if x:find(w, 1, true) then return true end
        end
        return false
    end
    if isMusic(a) and ready("music") then
        cool("music", 120)
        -- stays as long as you keep playing (up to 5 minutes), dancing and clapping along
        startReact("music", { max = 300, stay = 300, check = function(pp) return isMusic(actionType(pp):lower()) end })
        return
    end
    -- 4b. you're working on one of your cars -> she comes and helps on the same car
    if (a:find("vehicle") or a:find("mechanic") or a:find("repair") or a:find("install") or a:find("engine")) and ready("mech") then
        local v = nil
        pcall(function() v = p:getNearVehicle() end)
        if not v then pcall(function() v = p:getUseableVehicle() end) end
        if v and C.isMyCar(v) and not (C.act == "mechanic") then
            cool("mech", 240)
            if C.act then endActivity() end
            C.forceCar = v
            local ok, started = pcall(A.mechanic)
            if ok and started then
                C.act, C.lastAct = "mechanic", "mechanic"
                sayL({ "Need a hand?", "Two heads are better than one.", "Move over, let me help.", "I'll take the other side." })
            end
            return
        end
    end
    -- 5. crafting / carving out in the garden
    if (a:find("craft") or a:find("carv") or a:find("sharpen") or a:find("making")) and ready("craft")
        and p:getSquare() and not inRoom(p:getSquare()) then
        cool("craft", 360)
        startReact("watch", { max = 90, stay = rnd(20, 35), check = function(pp) local x = actionType(pp):lower() return x ~= "" end })
        return
    end
end)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- smoke chat
-- While she's smoking with you she talks about where you are: zombies about, a big view,
-- rain, night. If you cough, she stubs hers out.
local SMK = {
    zeds  = { "Are you sure this is a good place to smoke?", "I don't like this... I can hear them.", "Let's make this a quick one." },
    view  = { "Wow. What a view.", "You forget how pretty it is out here.", "It's so quiet out here." },
    rain  = { "Rain's putting my cig out...", "Great, a soggy smoke.", "Should've done this under the porch." },
    night = { "Look at the stars.", "It's creepy out here at night.", "Can barely see you, just the glow." },
    idle  = { "So... how are you holding up?", "Remember when the worst thing was traffic?", "I miss pizza.", "This is nice." },
    cough = { "You okay? Maybe lay off those.", "That cough sounds bad. I'm putting mine out.", "Okay, that's enough for both of us." },
}
local function openView(p)
    local sq = p:getSquare()
    if not sq or not sq:isOutside() then return false end
    local cell, x, y, z = getCell(), math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    for _, d in ipairs({ { 12, 0 }, { -12, 0 }, { 0, 12 }, { 0, -12 }, { 8, 8 }, { -8, -8 } }) do
        local s2 = cell:getGridSquare(x + d[1], y + d[2], z)
        if s2 and s2:getBuilding() then return false end
    end
    return true
end
local function youCoughing(p)
    local yes = false
    pcall(function()
        local bd = p:getBodyDamage()
        if bd.IsSneezingCoughing then yes = (bd:IsSneezingCoughing() or 0) > 1 end
    end)
    return yes
end
-- what she says the moment she lights up, depending on the place
function C.smokeOpener()
    local p = getPlayer()
    if not p then return end
    C.smkNext = now() + secs(rnd(10, 16))
    if zombiesNear(p, 30) > 0 then sayL(SMK.zeds)
    elseif raining() then sayL(SMK.rain)
    elseif openView(p) then sayL(SMK.view)
    elseif isNight() then sayL(SMK.night)
    else line("lightUp") end
end
local smkTick = 0
Events.OnTick.Add(function()
    smkTick = smkTick + 1
    if (smkTick + 280) % 30 ~= 0 then return end
    local p, b = getPlayer(), body()
    if not p or not b then return end
    local t = now()
    -- "Come smoke with me": once she's next to you, light yours too and hers
    if C.lightYouWhenNear and math.abs(p:getZ() - b:getZ()) < 1 and dist2(p:getX(), p:getY(), b:getX(), b:getY()) < 3 * 3 then
        C.lightYouWhenNear = nil
        pcall(function() C.smokeTogether() end)
        return
    end
    if not (Bridge.pose and Bridge.pose.anim == "SWMSmoke") then C.smkNext = nil return end
    if dist2(p:getX(), p:getY(), b:getX(), b:getY()) > 6 * 6 then return end
    if youCoughing(p) then
        pcall(function() Bridge.setPose(nil) end)
        C.buddySmoking = false
        sayL(SMK.cough)
        return
    end
    C.smkNext = C.smkNext or (t + secs(rnd(6, 10)))
    if t < C.smkNext then return end
    C.smkNext = t + secs(rnd(12, 20))
    if zombiesNear(p, 30) > 0 then
        sayL(SMK.zeds)
        -- nervous: glance around
        pcall(function() b:faceLocationF(b:getX() + rnd(-5, 5), b:getY() + rnd(-5, 5)) end)
    elseif raining() then sayL(SMK.rain)
    elseif isNight() and ZombRand(2) == 0 then sayL(SMK.night)
    elseif openView(p) and ZombRand(2) == 0 then sayL(SMK.view)
    elseif ZombRand(2) == 0 then sayL(SMK.idle) end
end)
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- she chats while busy
local CHAT = {
    cook = { "Hungry?", "Hope you like it a bit burnt.", "Recipe's from my mum. Sort of." },
    tidy = { "Honestly, it's like living with a raccoon.", "You could help, you know.", "Almost done." },
    laundry = { "Everything smells like smoke.", "Your socks are a crime.", "Smells better already." },
    teeth = { "Mm-hm.", "Mmhmm mm." },
    dishes = { "I'm not doing these again tomorrow.", "Who uses this many plates?" },
    mechanic = { "Pass me that... oh, never mind.", "Hear that? That's a happy engine. Probably." },
    shower = { "Hot water, finally.", "Don't use all the soap next time." },
}
local chatTick = 0
Events.OnTick.Add(function()
    chatTick = chatTick + 1
    if (chatTick + 293) % 60 ~= 0 then return end
    if not C.on or C.react or C.tvRun or not C.act or C.phase == "walk" then return end
    local list = CHAT[C.act] if not list then return end
    local p, b = getPlayer(), body()
    if not p or not b or dist2(p:getX(), p:getY(), b:getX(), b:getY()) > 12 * 12 then return end
    C.chatNext = C.chatNext or (now() + secs(rnd(20, 40)))
    if now() < C.chatNext then return end
    C.chatNext = now() + secs(rnd(30, 60))
    if ZombRand(2) == 0 then say(list[1 + ZombRand(#list)]) end
end)
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- no long boring sits
-- Sat for more than ~45 seconds in a room with no TV (and you didn't ask her to keep you
-- company)? She gets up and does something.
local seatTick, seatedSince = 0, nil
Events.OnTick.Add(function()
    seatTick = seatTick + 1
    if (seatTick + 306) % 60 ~= 0 then return end
    local b = body()
    if not b or not C.on or C.tvRun or (C.react and C.react.kind == "company") then seatedSince = nil return end
    local seated = false pcall(function() seated = BridgeTask.isSeated(b) end)
    if not seated then seatedSince = nil return end
    seatedSince = seatedSince or now()
    if now() - seatedSince < secs(45) then return end
    local sq = b:getSquare()
    local tv = false
    pcall(function()
        local t = C.roomHasTV({ getSquare = function() return sq end })
        tv = t and t.getDeviceData and t:getDeviceData():getIsTurnedOn()
    end)
    if tv then return end   -- the TV is on: watching is fine
    seatedSince = nil
    pcall(function() BridgeTask.sitStandUp() end)
    C.sitting = false
    if C.act then endActivity() end
    log("got up: sat too long in a room with no TV")
end)
end) -- (section scope)


SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- watching TV like a Sim
-- While she's watching (sat in a TV room, or after fetching you for a show) she reacts:
-- laughs, cheers, boos, "aww"s, sings along. Uses Lifestyle's voices when you have it.
local TVR = {
    { "Cheer", { "Hahaha!", "Oh my god, haha!", "Stop it, I can't breathe!", "Hah! Classic." } },
    { "Cheer", { "Hehe.", "Haha, idiot.", "Okay, that was funny." } },
    { "DanceHappy", { "Yes!", "Love this bit!" } },
    { "Embarrassed", { "Oof. Cringe.", "I can't watch this...", "Why would they do that?!" } },
    { "Woohoo", { "Yes! Get in!", "Woo!", "Called it!" } },
    { "Booing", { "Boooo!", "Oh, come on!", "Rubbish." } },
    { "CheereeSigh", { "Aww...", "That's so sad.", "Don't cry, don't cry..." } },
    { "Frustrated", { "No no no no!", "Ugh, seriously?!", "Who wrote this?" } },
    { "SingGood", { "I love this song!", "La la la~" } },
}
-- what's "on" this time: she reacts to the kind of show (you never change your channel)
local SHOWS = {
    comedy  = { { "Cheer", { "Hahaha!", "Oh my god, haha!", "Stop it, I can't breathe!", "Haha, idiot." } },
                { "Cheer", { "Hehe.", "Okay, that was funny." } } },
    horror  = { { "Embarrassed", { "Don't go in there!", "Nope. Nope nope nope.", "Why would you open that door?!" } },
                { "NegativeOOOU", { "Ahh! Oh god.", "I'm not watching this part.", "I hate this bit." } } },
    sad     = { { "CheereeSigh", { "Aww...", "That's so sad.", "Don't cry, don't cry..." } },
                { "Depressed", { "I'm not crying, you're crying.", "Why do they always kill the dog?" } } },
    action  = { { "Woohoo", { "Yes! Get him!", "Woo! Did you see that?!", "Called it!" } },
                { "Frustrated", { "No no no no!", "Oh, come on!" } } },
    romance = { { "LikeHMM", { "Aww, they're cute.", "Just kiss already!", "Ugh, I love this." } },
                { "Booing", { "Boo, he's a cheater!", "Rubbish, she deserves better." } } },
}
-- what the "show" sounds like (quiet, only you hear it)
local SHOWSFX = {   -- genre moments, all coming out of the TV (3D: quieter from other rooms)
    comedy  = { "SWMTV_ManCheer01", "SWMTV_WomanCheer02", "SWMTV_ManCheer03", "SWMTV_WomanCheer04",
                "SWMTV_Toy_Squeak1", "SWMTV_Toy_Squeak3", "SWMTV_UI_BOUNCE", "Pong_BOUNCE2", "SWMTV_ToyChickenHit",
                "SWMTV_UI_sting_confusion", "Squeak_METAL1", "Chair_Move" },
    horror  = { "SWMTV_UI_sting_mistery", "SWMTV_UI_sting_mystical_bad1", "Shock_SHORT", "GFClock_TickTock",
                "Steam_Burst", "SWMTV_UI_sting_fail2" },
    sad     = { "SWMTV_UI_sting_somber1", "SWMTV_UI_sting_somber2", "SWMTV_UI_sting_fail1", "SWMTV_UI_sting_fail3",
                "WriteSongSting01", "WriteSongSting03" },
    action  = { "Gun_Blast", "VehicleCrash", "VehicleCrash1", "Explosion_Small", "VehicleTireExplode" },
    romance = { "SWMTV_IsItlove1", "SWMTV_UI_sting_mystical_good1", "WriteSongSting01", "WriteSongSting02",
                "SWMTV_WomanCheereeSigh02", "SWMTV_ManCheereeSigh02" },
}
-- the people on the show talking (Simlish), from the TV
local function tvTalk()
    if isMan() then return string.format("SWMTV_ManExpo%02d", 1 + ZombRand(50)) end
    return string.format("SWMTV_%sExpo%02d", ZombRand(2) == 0 and "Man" or "Woman", 1 + ZombRand(50))
end
local function tvSfx(sq, name)
    if not sq or C.quiet then return end   -- "Keep it down": the pretend show is silent too
    pcall(function()
        local e = getWorld():getFreeEmitter(sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ())
        local id = e:playSound(name)
        C.tvSounds = C.tvSounds or {}
        C.tvSounds[#C.tvSounds + 1] = { e = e, id = id }
        if #C.tvSounds > 8 then table.remove(C.tvSounds, 1) end
    end)
end
-- TV off / power cut: the show stops at once (no sounds carrying on)
function C.stopTvSfx()
    for _, s in ipairs(C.tvSounds or {}) do
        pcall(function() if s.id then s.e:stopSound(s.id) else s.e:stopAll() end end)
    end
    C.tvSounds = nil
end
local function tvPowered(dd)
    local ok = true
    pcall(function() ok = (dd:getIsBatteryPowered() and dd:getPower() > 0) or dd:canBePoweredHere() end)
    return ok
end
local SHOWNAMES = { "comedy", "horror", "sad", "action", "romance" }
local tvCache, tvCacheAt = nil, -1e9
local function tvObj()
    local tv = C.tvMine or (C.tvRun and C.tvRun.tv)
    if not tv then
        -- looking round the whole room for a TV is heavy: only every 2 seconds, not every frame
        if getTimestampMs() - tvCacheAt < 2000 then return tvCache end
        tvCacheAt = getTimestampMs()
        local b = body()
        pcall(function() tv = C.roomHasTV({ getSquare = function() return b:getSquare() end }) end)
        tvCache = tv or nil
    end
    return tv
end
local function tvSquare()
    local tv = tvObj()
    return tv and tv.getSquare and tv:getSquare()
end
-- the screen flickers while it's on (a soft changing light at the TV)
local function flicker(sq)
    if C.tvLight then pcall(function() getCell():removeLamppost(C.tvLight) end) C.tvLight = nil end
    if not sq then return end
    local cols = { { 0.5, 0.6, 1.0 }, { 0.9, 0.9, 1.0 }, { 0.4, 0.5, 0.9 }, { 1.0, 0.8, 0.6 }, { 0.6, 1.0, 0.7 } }
    local c = cols[1 + ZombRand(#cols)]
    pcall(function()
        local l = IsoLightSource.new(sq:getX(), sq:getY(), sq:getZ(), c[1], c[2], c[3], 3)
        getCell():addLamppost(l)
        C.tvLight = l
    end)
end
local tvTick2, flickTick = 0, 0
Events.OnTick.Add(function()
    tvTick2 = tvTick2 + 1
    local b = body()
    -- (your skill shows are real: no pretend show sounds or genre reactions over them)
    local watching = b and C.on and not C.tvRun and (C.act == "couch" and C.tvSit and C.sitting)
    -- and she really is there: not walking, same floor and within 8 tiles of the TV
    local tsq = watching and tvSquare()
    if watching then
        local moving = C.phase == "walk" or (BridgeMove and (BridgeMove.pathing or BridgeMove.moving))
        if moving or not tsq or math.abs(tsq:getZ() - b:getZ()) > 0.5 or dist2(tsq:getX(), tsq:getY(), b:getX(), b:getY()) > 8 * 8 then
            watching = false
        end
        -- the TV has to actually be on (you switched it off = no show)
        local on = false
        local tvo = watching and tvObj()
        if tvo and tvo.getDeviceData then
            local cut = false
            pcall(function()
                local dd = tvo:getDeviceData()
                on = dd and dd:getIsTurnedOn() or false
                if on and not tvPowered(dd) then on, cut = false, true end
            end)
            if cut then
                C.tvCutAt = now()
                say(({ "Power's gone. Great.", "Oh come on, right at the good bit!", "And the power's out. Typical." })[1 + ZombRand(3)])
            end
        end
        if not on then
            watching = false
            -- you switched it off: they stay on the sofa and read instead (no getting up)
            if tvo and C.act == "couch" and C.sitting then C.tvSit = false C.tvMine = nil C.tvOffByYouAt = now() end
        end
    end
    -- a real video is playing on it (Working TVs): no pretend show sounds or reactions from us
    if watching and C.wtvBusy and C.wtvBusy() then watching = false end
    if not watching then
        if C.tvSounds then C.stopTvSfx() end
        if C.tvLight then flicker(nil) end
        C.tvNext, C.show, C.showNext = nil, nil, nil
        return
    end
    -- flicker every ~0.7s
    flickTick = flickTick + 1
    if flickTick % 40 == 0 then flicker(tsq) end
    if tvTick2 % 60 ~= 0 then return end
    C.show = C.show or SHOWNAMES[1 + ZombRand(#SHOWNAMES)]
    C.showNext = C.showNext or (now() + secs(rnd(3, 6)))
    if now() >= C.showNext then
        C.showNext = now() + secs(rnd(3, 6))
        if ZombRand(12) == 0 then
            tvSfx(tsq, "TelevisionZap")
        elseif ZombRand(2) == 0 then
            local list = SHOWSFX[C.show]
            local snd = list[1 + ZombRand(#list)]
            -- a man with you: the show's voices are men's too
            if isMan() then snd = snd:gsub("SWMTV_Woman", "SWMTV_Man") end
            tvSfx(tsq, snd)
        else
            tvSfx(tsq, tvTalk())
        end
    end
    C.tvNext = C.tvNext or (now() + secs(rnd(8, 15)))
    if now() < C.tvNext then return end
    C.tvNext = now() + secs(rnd(10, 22))
    local set = SHOWS[C.show]
    local r = set[1 + ZombRand(#set)]
    voice(r[1])
    if ZombRand(2) == 0 then line2(r[2]) end
end)
end) -- (section scope)

SWMScope(function() -- (section scope: keeps the file under Lua's 200 locals limit)
-- ---------------------------------------------------------------- she notices you eating / drinking
local EAT = { "Nice, what is it?", "Any for me?", "Save me some!", "That smells amazing.", "Didn't even offer me any...",
              "Chew with your mouth closed!", "Is that the last tin?", "Hungry, huh?", "Don't mind me, I'll just watch you eat.",
              "You're getting crumbs everywhere.", "Ooh, share?", "Is it good? It looks good.", "Mmm. Jealous.",
              "When did you last eat a vegetable?", "You eat like a raccoon, you know that?" }
local DRINK = { "Cheers!", "Pour me one?", "Stay hydrated.", "Is that clean water? Please say it's clean.", "Thirsty, huh?" }
local eatTick, eatSeen = 0, nil
Events.OnTick.Add(function()
    eatTick = eatTick + 1
    if (eatTick + 319) % 45 ~= 0 then return end
    local p, b = getPlayer(), body()
    if not p or not b then return end
    local a = ""
    pcall(function()
        local q = ISTimedActionQueue.getTimedActionQueue(p)
        local act = q and q.queue and q.queue[1]
        if act then a = tostring(act.Type or ""):lower() end
    end)
    local kind = (a:find("eat") and "eat") or (a:find("drink") and "drink") or nil
    if not kind then eatSeen = nil return end
    if eatSeen == a then return end                 -- one comment per meal
    if math.abs(p:getZ() - b:getZ()) >= 1 or dist2(p:getX(), p:getY(), b:getX(), b:getY()) > 10 * 10 then return end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then return end
    eatSeen = a
    if ZombRand(4) == 0 then return end              -- not every single time
    local l = kind == "eat" and EAT or DRINK
    line2(l)
end)
end) -- (section scope)


-- ---------------------------------------------------------------- she really watches it
-- Sat in the TV room: she turns the TV on (only if it has power), on a channel, so you can
-- hear what she's watching. When she's done she turns it off again, unless you're watching too.
function C.tvOn(tv)
    local dd = nil pcall(function() dd = tv:getDeviceData() end)
    if not dd then return false end
    local on = false pcall(function() on = dd:getIsTurnedOn() end)
    if on then return true end
    local ok = false
    pcall(function() ok = (dd:getIsBatteryPowered() and dd:getPower() > 0) or dd:canBePoweredHere() end)
    if not ok then return false end
    pcall(function() dd:playSoundSend("TelevisionOn", false) end)
    pcall(function() dd:setIsTurnedOn(true) end)
    pcall(function() if dd:getDeviceVolume() <= 0 then dd:setDeviceVolume(0.5) end end)
    pcall(function() on = dd:getIsTurnedOn() end)
    if on then C.tvMine = tv end
    return on
end
function C.tvOff()
    local tv = C.tvMine
    if not tv then return end
    C.tvMine = nil
    if C.wtvBusy and C.wtvBusy(tv) then return end   -- a Working TVs video is on: never switch it off
    local p = getPlayer()
    local sq = tv:getSquare()
    if p and sq and math.abs(p:getZ() - sq:getZ()) < 1 and dist2(p:getX(), p:getY(), sq:getX(), sq:getY()) < 8 * 8 then return end   -- you're watching: leave it on
    pcall(function()
        local dd = tv:getDeviceData()
        if dd:getIsTurnedOn() then dd:playSoundSend("TelevisionOff", false) dd:setIsTurnedOn(false) end
    end)
end

SWMScope(function() -- (section scope)
-- ---------------------------------------------------------------- tripped over at home: get back up
-- At home (no zombies about) they sometimes trip on furniture and stay on the floor. After 2 seconds down, up they get.
local downSince, upTick = nil, 0
Events.OnTick.Add(function()
    upTick = upTick + 1
    if (upTick + 332) % 30 ~= 0 then return end
    local b = Bridge and Bridge.alive and Bridge.alive() and Bridge.body or nil
    if not b or not C.on then downSince = nil return end
    local asn = "" pcall(function() asn = tostring(b:getActionStateName()) end)
    local down = asn:sub(1, 8) == "falldown" or asn:sub(1, 8) == "onground" or asn:sub(1, 11) == "knockeddown"
    if not down then downSince = nil return end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then downSince = nil return end
    downSince = downSince or getTimestampMs()
    if getTimestampMs() - downSince < 2000 then return end
    downSince = nil
    pcall(function() b:setKnockedDown(false) end)
    pcall(function() b:setOnFloor(false) end)
    pcall(function() b:changeState(ZombieIdleState.instance()) end)
    print("[SWMChill] they tripped at home: back on their feet")
end)
end) -- (section scope)

SWMScope(function() -- (section scope)
-- ---------------------------------------------------------------- no window open/close loop at home
-- At home they use doors only. Her mod would still walk to a window, open it, get told "doors only",
-- shut it behind her and try again: an open/close loop. At home (no zombies, not unsticking) skip windows.
local function homeNoWindows(b)
    if not (C.on and b) then return false end
    if now and now() < (C.windowOkUntil or 0) then return false end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then return false end
    local dx, dy = b:getX() - (C.cx or 0), b:getY() - (C.cy or 0)
    return dx * dx + dy * dy < ((C.RADIUS or 12) + 8) ^ 2
end
local function hookNoWindowLoop()
    if not (BridgeMove and BridgeMove.routeViaOpening and BridgeMove.handleObstacle) then return false end
    if BridgeMove.SWMNoWinLoop then return true end
    BridgeMove.SWMNoWinLoop = true
    local baseRoute = BridgeMove.routeViaOpening
    BridgeMove.routeViaOpening = function(b, ...)
        local x, y, z = baseRoute(b, ...)
        local way = BridgeMove.openingWay
        if way and way.kind == "window" and homeNoWindows(b) then
            BridgeMove.openingWay = nil
            return nil
        end
        return x, y, z
    end
    local baseObs = BridgeMove.handleObstacle
    BridgeMove.handleObstacle = function(b, ...)
        if BridgeMove.window and homeNoWindows(b) then
            BridgeMove.window = nil
            pcall(function() b:setBumpType("Stand") end)
            return false
        end
        return baseObs(b, ...)
    end
    return true
end
if not hookNoWindowLoop() then Events.OnGameStart.Add(hookNoWindowLoop) end
end) -- (section scope)

SWMScope(function() -- (section scope)
-- ---------------------------------------------------------------- mop safety
-- while she's holding the mop her mod mustn't swap her weapon in; if cleaning stops early, the mop goes back
local function hookMopHands()
    if not (BridgeWeapon and BridgeWeapon.update) or BridgeWeapon.SWMMopHooked then return BridgeWeapon ~= nil end
    BridgeWeapon.SWMMopHooked = true
    local base = BridgeWeapon.update
    BridgeWeapon.update = function(b, ...)
        if C.mopTool then return end
        return base(b, ...)
    end
    return true
end
if not hookMopHands() then Events.OnGameStart.Add(hookMopHands) end
local mopTick = 0
Events.OnTick.Add(function()
    mopTick = mopTick + 1
    if (mopTick + 3) % 30 ~= 0 or not C.mopTool then return end
    local danger = false
    pcall(function() local b = body() danger = b and BridgeTask.dangerNear(b) end)
    if not C.on or C.act ~= "tidy" or danger then C.returnTool() end
end)
end) -- (section scope)

SWMScope(function() -- (section scope)
-- ---------------------------------------------------------------- caught falling
-- Upstairs she could slip through the floor and fall (and get hurt). If she starts falling and she's
-- not on stairs, put her straight back on the last solid floor she stood on.
local fallTick, lastGood, falls = 0, nil, 0
Events.OnTick.Add(function()
    fallTick = fallTick + 1
    if (fallTick + 9) % 15 ~= 0 then return end
    local b = Bridge and Bridge.alive and Bridge.alive() and Bridge.body or nil
    if not b then lastGood, falls = nil, 0 return end
    local inCar = false pcall(function() inCar = BridgeCar and BridgeCar.isInside and BridgeCar.isInside() end)
    if inCar then return end
    local z = b:getZ()
    local sq = nil pcall(function() sq = b:getCurrentSquare() end)
    local stairs = false
    pcall(function()
        stairs = sq ~= nil and sq:HasStairs()
        if not stairs and sq ~= nil then
            local below = getCell():getGridSquare(sq:getX(), sq:getY(), math.floor(z))
            stairs = below ~= nil and below:HasStairs()
        end
    end)
    local falling = false
    pcall(function() falling = b:isFalling() == true end)
    if not falling and not stairs and math.abs(z - math.floor(z + 0.5)) > 0.15 then falling = true end
    if not falling then
        falls = 0
        local solid = false pcall(function() solid = sq ~= nil and sq:getFloor() ~= nil end)
        if solid then lastGood = { x = b:getX(), y = b:getY(), z = math.floor(z + 0.5) } end
        return
    end
    if stairs then return end
    falls = falls + 1
    if falls < 2 or not lastGood then return end
    falls = 0
    pcall(function()
        b:setX(lastGood.x) b:setY(lastGood.y) b:setZ(lastGood.z) b:setLastX(lastGood.x) b:setLastY(lastGood.y)
        local g = getCell():getGridSquare(math.floor(lastGood.x), math.floor(lastGood.y), lastGood.z)
        if g then b:setCurrent(g) end
    end)
    pcall(function() b:setFallTime(0) end)
    pcall(function() b:setbFalling(false) end)
    print("[SWMChill] caught her falling: back on solid floor")
end)
end) -- (section scope)

SWMScope(function() -- (section scope)
-- ---------------------------------------------------------------- you went in through a window
local winTick = 0
Events.OnTick.Add(function()
    winTick = winTick + 1
    if (winTick + 4) % 10 ~= 0 then return end
    local p = getPlayer() if not p then return end
    local st = "" pcall(function() st = tostring(p:getCurrentState()) end)
    if st:find("ClimbThroughWindow", 1, true) then C.youWindowAt = getTimestampMs() end
end)
end) -- (section scope)


-- safety: she always gets dressed again herself once the shower / bath is over (chilling or not, after loading too)
local dressTick = 0
Events.OnTick.Add(function()
    dressTick = dressTick + 1
    if dressTick % 30 ~= 0 then return end
    if not C.stripped then
        local p = getPlayer()
        local saved = p and p:getModData().SWMStripped
        if not saved then return end
        C.stripped = saved
    end
    if C.on and C.act == "shower" then return end
    if not body() then return end
    log("dressed again (wash was over)")
    pcall(C.redress)
    if C.stripped then   -- never try forever
        C.stripped = nil
        local p = getPlayer() if p then p:getModData().SWMStripped = nil end
    end
end)

-- stood (or stuck) on a bed when he's not in bed: step off it by himself (single beds caught him a lot)
local bedTick = 0
Events.OnTick.Add(function()
    bedTick = bedTick + 1
    if bedTick % 90 ~= 0 then return end
    if not C.on then
        -- not living at home: only when she's just stood there (not in the car, not lying down on purpose)
        local inCar = false pcall(function() inCar = BridgeCar and BridgeCar.busy() end)
        if inCar or Bridge.pose then return end
    end
    if now() < (C.inBedUntil or 0) or C.sitting or C.phase == "pose" or C.phase == "sit" then return end
    if C.act == "rest" or C.act == "sleep" or C.act == "shower" or C.act == "couch" then return end   -- on their way to it / using it
    local b = body() if not b then return end
    if C.sittingNow and C.sittingNow(b) then return end   -- sat / lying / asleep on it on purpose
    local onBed = false
    pcall(function()
        local objs = b:getCurrentSquare():getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            local props = o:getProperties()
            if props and props:has("BedType") then onBed = true end
            -- stood in a bath / shower tray when he's not washing (a wash cut short left him in the tub)
            if C.act ~= "shower" and props and props:has("CustomName") then
                local n = tostring(props:get("CustomName") or ""):lower()
                if n:find("bath") or n:find("tub") or n:find("shower") then onBed = true end
                -- stood in the toilet when she's not using it
                if C.act ~= "loo" and n:find("toilet") then onBed = true end
            end
        end
    end)
    if not onBed then C.onBedSince = nil return end
    local sq = b:getCurrentSquare()
    local key = sq and (sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()) or "?"
    -- a square that kept catching them: leave it be for 10 minutes (no stepping-off loop)
    C.bedIgnore = C.bedIgnore or {}
    if (C.bedIgnore[key] or 0) > getTimestampMs() then return end
    C.onBedSince = C.onBedSince or now()
    if now() - C.onBedSince < secs(3) then return end
    C.onBedSince = nil
    -- the same square again within a minute: count it
    local L = C.bedLoop
    if L and L.key == key and getTimestampMs() - L.t < 60000 then L.n, L.t = L.n + 1, getTimestampMs()
    else C.bedLoop = { key = key, n = 1, t = getTimestampMs() } L = C.bedLoop end
    if L.n >= 3 then
        C.bedIgnore[key] = getTimestampMs() + 600000
        C.bedLoop = nil
        log("bed / tub square " .. key .. " keeps catching them: leaving it alone for 10 min")
        return
    end
    log("stood on a bed / in the bath: stepping out")
    if C.markFail and C.act and C.act ~= "rest" then C.markFail(C.act) end
    if C.markFail then C.markFail("shower") end   -- not straight back into the tub
    pcall(C.endActivity)
    pcall(C.forceStand, true)
    -- the chill spot was on (or right by) that square: move it to where they stepped out to
    if L.n >= 2 and C.lastStepOut and sq and math.abs((C.cx or 0) - sq:getX()) <= 1 and math.abs((C.cy or 0) - sq:getY()) <= 1 then
        C.cx, C.cy = C.lastStepOut.x, C.lastStepOut.y
        pcall(function() local p = getPlayer() local m = p:getModData().SWMChill if m then m.x, m.y = C.cx, C.cy end end)
        log("chill spot moved off the bed / tub")
    end
end)

-- what's holding him up: every 10 s while chilling with no job, one line saying why (for the log)
local whyTick = 0
Events.OnTick.Add(function()
    whyTick = whyTick + 1
    if whyTick % 600 ~= 0 or not C.on or not C.debugStatus then return end   -- (testing only: C.debugStatus = true)
    local b = body() if not b then return end
    local why = {}
    if C.tvRun then why[#why + 1] = "TV run " .. tostring(C.tvRun.stage) end
    if C.react then why[#why + 1] = "reacting " .. tostring(C.react.kind) end
    if C.alarm then why[#why + 1] = "alarm " .. tostring(C.alarm.stage) end
    if C.patrol then why[#why + 1] = "house sweep" end
    if C.calmAt and now() < C.calmAt then why[#why + 1] = "calming down" end
    local danger = false pcall(function() danger = BridgeTask.dangerNear(b) end)
    if danger then
        local fs = "?" pcall(function() fs = tostring(BridgeFight.state) .. "/" .. tostring(BridgeFight.target ~= nil) end)
        why[#why + 1] = "danger (fight " .. fs .. ")"
    end
    if C.workoutStep and C.workout then why[#why + 1] = "workout" end
    local task = "" pcall(function() if BridgeTask.active then task = tostring(BridgeTask.kind) end end)
    if task ~= "" then why[#why + 1] = "their task " .. task end
    log(string.format("status: act=%s phase=%s mode=%s pose=%s %s", tostring(C.act), tostring(C.phase),
        tostring(Bridge.mode), tostring(Bridge.pose and Bridge.pose.anim), #why > 0 and ("held by: " .. table.concat(why, ", ")) or ""))
end)
