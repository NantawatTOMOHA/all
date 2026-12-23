LLMAwareness = LLMAwareness or {}

LLMAwareness.HEADER =
    "[AWARENESS]\n" ..
    "Facts you know right now. This supersedes all earlier awareness. Use them; never recite numbers, coordinates, or lists. " ..
    "A tile is about one metre. Directions are compass points."

LLMAwareness.LEGEND = "(c) = container. (L) = locked. (U) = unlocked. (B) = barricaded. (O) = open. (C) = closed. (D) = destroyed. (X) = obstructed. (H) = hoppable. (S) = smashed. (F) = fixed/unopenable. Do not mention anything not listed here."
LLMAwareness.VEHICLE_LEGEND = "Vehicles: (GC) = good condition, (WR) = worn, (DM) = damaged, (BR) = barely running, (EW) = engine not working, (NF) = no fuel, (LF) = low fuel, (Y) = yours."

local ROOM_LABEL = {
    aesthetic = "salon",
    grocerystorage = "grocery storage",
    fossoil = "storefront",
    gasstore = "storefront",
    conveniencestore = "convenience store",
    cornerstore = "corner store",
    departmentstore = "department store",
    grocery = "grocery store",
    kitchen = "kitchen",
    kitchenette = "kitchen",
    bedroom = "bedroom",
    livingroom = "living room",
    bathroom = "bathroom",
    hall = "hallway",
    hallway = "hallway",
    storage = "storage",
    storageroom = "storage room",
    office = "office",
    closet = "closet",
    laundry = "laundry room",
    garage = "garage",
    shed = "shed",
    warehouse = "warehouse",
    factory = "factory",
    bar = "bar",
    restaurant = "restaurant",
    cafe = "cafe",
    pharmacy = "pharmacy",
    clinic = "clinic",
    bank = "bank",
    church = "church",
    school = "school",
    library = "library",
    gym = "gym",
    post = "post office",
    police = "police station",
    firedept = "fire station",
    hospital = "hospital",
    motelroom = "motel room",
    hotelroom = "hotel room",
    storageunit = "storage unit",
    restaurantkitchen = "restaurant kitchen",
    barkitchen = "bar kitchen",
    cafekitchen = "cafe kitchen",
    pizzakitchen = "pizzeria kitchen",
    seafoodkitchen = "seafood kitchen",
    westernkitchen = "western kitchen",
    mexicankitchen = "Mexican kitchen",
    chinese = "Chinese restaurant",
    italian = "Italian restaurant",
    sushi = "sushi restaurant",
}

local function roomLabel(name)
    if type(name) ~= "string" or name == "" then return name end
    local key = string.lower(name)
    return ROOM_LABEL[key] or name
end

local function titleCase(text)
    if type(text) ~= "string" or text == "" then return text end
    return (string.gsub(text, "(%a)([%w']*)", function(a, b)
        return string.upper(a) .. (b or "")
    end))
end

local function inferRoomLabel(d)
    if d == nil or d.objects == nil then return nil end
    for i = 1, #d.objects do
        local n = string.lower(tostring(d.objects[i].name or ""))
        if string.find(n, "stove", 1, true) or string.find(n, "oven", 1, true)
            or string.find(n, "fridge", 1, true) or string.find(n, "microwave", 1, true) then
            return "kitchen"
        end
        if string.find(n, "bed", 1, true) then return "bedroom" end
        if string.find(n, "toilet", 1, true) or string.find(n, "sink", 1, true)
            or string.find(n, "shower", 1, true) or string.find(n, "bathtub", 1, true) then
            return "bathroom"
        end
        if string.find(n, "shelf", 1, true) or string.find(n, "crate", 1, true)
            or string.find(n, "locker", 1, true) then
            return "storeroom"
        end
    end
    return nil
end

LLMAwareness.lastBlock = nil
LLMAwareness.lastAt = 0

local MAX_ITEMS = 48

local function listGet(list, i) return list:get(i) end
local function itemType(it) return it:getType() end
local function itemName(it) return it:getName() end
local function itemDisplayName(it) return it:getDisplayName() end
local function itemFullType(it) return it:getFullType() end
local function itemDisplayCategory(it) return it:getDisplayCategory() end
local function itemIsHidden(it) return it:isHidden() end
local function wornItemByIndex(worn, i) return worn:getItemByIndex(i) end
local function getHandItems(body) return body:getPrimaryHandItem(), body:getSecondaryHandItem() end
local function getPlayerNow() return getPlayer() end
local function getSpecificPlayerNow() return getSpecificPlayer(0) end
local function bridgeBodyNow() return Bridge.body end
local function bridgeAliveNow() return Bridge.alive() end
local function displayNameOf(red) return red:getDisplayName() end
local function coordDiff(a, b) return a:getX() - b:getX(), a:getY() - b:getY() end

local function nowMs()
    local f = getTimestampMs
    if type(f) ~= "function" then return 0 end
    local t = f()
    if type(t) == "number" then return t end
    return 0
end

local function playerBody()
    local red, body = nil, nil
    local okPlayer, playerValue = pcall(getPlayerNow)
    if okPlayer then red = playerValue end
    if red == nil then
        local okSpecific, specificValue = pcall(getSpecificPlayerNow)
        if okSpecific then red = specificValue end
    end
    local okBody, bodyValue = pcall(bridgeBodyNow)
    if okBody then body = bodyValue end
    if body ~= nil then
        local alive = false
        local okAlive, aliveValue = pcall(bridgeAliveNow)
        if okAlive then alive = aliveValue == true end
        if not alive then body = nil end
    end
    return red, body
end

local function playerName(red)
    local n = nil
    local okName, nameValue = pcall(displayNameOf, red)
    if okName then n = nameValue end
    if type(n) ~= "string" or n == "" then n = "the player" end
    return n
end

local function dist(a, b)
    if a == nil or b == nil then return nil end
    local dx, dy = 0, 0
    local okDiff, diffX, diffY = pcall(coordDiff, a, b)
    if okDiff then dx, dy = diffX, diffY end
    return math.sqrt(dx * dx + dy * dy)
end

local function band(d)
    if type(d) ~= "number" then return nil end
    if d < 2 then return "right beside you" end
    if d < 5 then return "a few steps away" end
    if d < 15 then return "across the yard" end
    if d < 100 then return "down the road" end
    return "far off"
end

local function fmtDist(d)
    if type(d) ~= "number" then return "some distance" end
    local b = band(d)
    if b ~= nil then return string.format("%.0f m (%s)", d, b) end
    return string.format("%.0f m", d)
end

local function fmtShort(d)
    if type(d) ~= "number" then return "nearby" end
    if d < 1 then return "underfoot" end
    return string.format("%.0fm", d)
end

local POOL_LABEL = {
    Place_GasStation = "a gas station",
    Place_Supermarket = "a grocery store",
    Place_Store = "a store",
    Place_Commercial = "a shop",
    Place_Pharmacy = "a pharmacy",
    Place_Bar = "a bar",
    Place_Restaurant = "a restaurant",
    Place_FastFood = "a fast food place",
    Place_Cafe = "a cafe",
    Place_Bank = "a bank",
    Place_Police = "a police station",
    Place_FireDept = "a fire station",
    Place_School = "a school",
    Place_Hospital = "a hospital",
    Place_Chapel = "a church",
    Place_Hotel = "a hotel",
    Place_Factory = "a factory",
    Place_Office = "an office",
    Place_Storage = "a storage unit",
    Place_GunStore = "a gun store",
    Place_Military = "a military site",
    Place_Prison = "a prison",
    Place_Mall = "a mall",
    Place_Farm = "a farm",
    Place_Leisure = "a leisure spot",
    Place_Construction = "a construction site",
    Place_CarRepair = "a car repair shop",
    Place_CarLot = "a car lot",
    Place_Butcher = "a butcher",
    Place_FarmingStore = "a farming store",
    Place_Bowling = "a bowling alley",
    Place_Theatre = "a theatre",
    Place_Spa = "a spa",
    Place_Studio = "a studio",
    Place_Shelter = "a shelter",
    Place_Beach = "a beach",
    Place_Nightclub = "a nightclub",
    Place_Stripclub = "a strip club",
    Place_NursingHome = "a nursing home",
    Place_University = "a university",
    Place_Spiffo = "a Spiffo's",
}

local function poolNoun(pool)
    local label = POOL_LABEL[pool]
    if type(label) ~= "string" then return nil end
    label = string.gsub(label, "^a ", "")
    label = string.gsub(label, "^an ", "")
    label = string.gsub(label, "^the ", "")
    return titleCase(label)
end

local function poolLabel(name)
    if type(name) ~= "string" or name == "" then return nil end
    if BridgeCallout == nil then return nil end
    if type(BridgeCallout.PLACE_SKIP) == "table" and BridgeCallout.PLACE_SKIP[name] then
        return nil
    end
    local pool = "Place_Commercial"
    if type(BridgeCallout.PLACE_POOL) == "table" and BridgeCallout.PLACE_POOL[name] ~= nil then
        pool = BridgeCallout.PLACE_POOL[name]
    end
    return POOL_LABEL[pool] or "a business"
end

local function kindLabel(kind, count)
    local singular = "building"
    local plural = "buildings"
    if kind == "house" then singular, plural = "house", "houses"
    elseif kind == "store" then singular, plural = "store", "stores" end
    if count ~= nil and count > 1 then
        return tostring(count) .. " " .. plural
    end
    return "a " .. singular
end

local function fmtBuildingDist(d)
    if type(d) ~= "number" then return "nearby" end
    if d < 1 then return "next to" end
    return fmtShort(d)
end

local function article(label)
    if type(label) ~= "string" or label == "" then return label end
    local first = label:sub(1, 1):lower()
    if first == "a" or first == "e" or first == "i" or first == "o" or first == "u" then
        return "an " .. label
    end
    return "a " .. label
end

local function pluralize(label)
    if type(label) ~= "string" or label == "" then return label end
    local last = label:sub(-1)
    local last2 = label:sub(-2)
    if last == "y" and last2 ~= "ay" and last2 ~= "ey" and last2 ~= "oy" then
        return label:sub(1, -2) .. "ies"
    end
    if last == "s" or last == "x" or last2 == "ch" or last2 == "sh" then
        return label .. "es"
    end
    return label .. "s"
end

local SURROUNDINGS_LEGEND = "Codes: 2F = floors, BS = basement, R = rooms, V = visited, A = alarmed, W = water, T = toxic."

local function buildingCodes(rec)
    local codes = {}
    if type(rec.floors) == "number" and rec.floors > 0 then codes[#codes + 1] = tostring(rec.floors) .. "F" end
    if rec.basement then codes[#codes + 1] = "BS" end
    if type(rec.rooms) == "number" and rec.rooms > 0 then codes[#codes + 1] = tostring(rec.rooms) .. "R" end
    if type(rec.bedrooms) == "number" and rec.bedrooms > 0 then codes[#codes + 1] = tostring(rec.bedrooms) .. " bed" end
    if type(rec.kitchens) == "number" and rec.kitchens > 0 then codes[#codes + 1] = tostring(rec.kitchens) .. " kit" end
    if rec.visited then codes[#codes + 1] = "V" end
    if rec.alarmed then codes[#codes + 1] = "A" end
    if rec.water then codes[#codes + 1] = "W" end
    if rec.toxic then codes[#codes + 1] = "T" end
    return table.concat(codes, ", ")
end

local function timeLine()
    local gt = nil
    pcall(function() gt = getGameTime() end)
    if gt == nil then return nil end

    local day, hour, min = 0, 0, 0
    pcall(function() day = gt:getDay() end)
    pcall(function() hour = gt:getHour() end)
    pcall(function() min = gt:getMinutes() end)

    local phase = "day"
    pcall(function()
        if gt:isNight() then phase = "night" end
    end)
    if phase ~= "night" then
        pcall(function()
            local tod = gt:getTimeOfDay()
            local s = getClimateManager():getSeason()
            local dawn, dusk = s:getDawn(), s:getDusk()
            if tod < dawn + 1 then phase = "dawn"
            elseif tod > dusk - 1 then phase = "dusk" end
        end)
    end

    local season = "summer"
    pcall(function()
        local m = gt:getMonth()
        if m <= 1 or m == 11 then season = "winter"
        elseif m <= 4 then season = "spring"
        elseif m <= 7 then season = "summer"
        else season = "autumn" end
    end)

    local temp, weather = nil, nil
    pcall(function()
        local c = getClimateManager()
        if c ~= nil then
            local t = c:getTemperature()
            if type(t) == "number" then temp = string.format("%.0f°C", t) end

            local rain = tonumber(c:getRainIntensity()) or 0
            local wind = tonumber(c:getWindIntensity()) or 0
            local fog = tonumber(c:getFogIntensity()) or 0

            local wparts = {}
            if c:isRaining() and rain > 0 then
                if rain > 0.6 then wparts[#wparts + 1] = "heavy rain"
                elseif rain > 0.25 then wparts[#wparts + 1] = "rain"
                else wparts[#wparts + 1] = "light rain" end
            end
            if c:isSnowing() then wparts[#wparts + 1] = "snow" end
            if fog > 0.5 then wparts[#wparts + 1] = "thick fog"
            elseif fog > 0.25 then wparts[#wparts + 1] = "fog" end
            if wind > 0.6 then wparts[#wparts + 1] = "strong wind" end
            if #wparts > 0 then weather = table.concat(wparts, ", ") end
        end
    end)

    local out = string.format("Day %s, %02d:%02d (%s), %s", tostring(day), hour, min, phase, season)
    if temp then out = out .. ", " .. temp end
    if weather then out = out .. ", " .. weather end
    return "[TIME]\nDay, time, weather.\n- " .. out .. "."
end

local function townText(sq)
    if sq == nil or BridgeCallout == nil then return nil end
    local x, y = nil, nil
    pcall(function() x, y = sq:getX(), sq:getY() end)
    if x == nil or y == nil then return nil end
    if type(BridgeCallout.cityAt) == "function" then
        local box = nil
        pcall(function() box = BridgeCallout.cityAt(x, y) end)
        if box ~= nil and box.label ~= nil then return tostring(box.label) end
    end
    if type(BridgeCallout.nearestCity) == "function" then
        local box, d = nil, nil
        pcall(function() box, d = BridgeCallout.nearestCity(x, y) end)
        if box ~= nil then
            local td = tonumber(d) or 0
            local label = tostring(box.label or "a town")
            if td < 400 then return string.format("%s is %s", label, fmtShort(td)) end
            return "far from " .. label
        end
    end
    return nil
end

local function hasWord(text, word)
    local t = string.gsub(text, "_", " ")
    local padded = " " .. t .. " "
    if string.find(padded, " " .. word .. " ", 1, true) ~= nil then return true end
    if string.find(padded, " " .. word .. "s ", 1, true) ~= nil then return true end
    if string.find(padded, " " .. word .. "es ", 1, true) ~= nil then return true end
    return false
end

local function objectCategory(name, wallBody, wallDecor, water, fullType, category)
    if type(category) == "string" and category ~= "" then return category end
    local n = string.lower(tostring(name or ""))
    local ft = string.lower(tostring(fullType or ""))
    if ft ~= "" then
        if string.find(ft, "sofa", 1, true) or string.find(ft, "chair", 1, true)
                or string.find(ft, "table", 1, true) or string.find(ft, "bed", 1, true)
                or string.find(ft, "shelf", 1, true) or string.find(ft, "cabinet", 1, true)
                or string.find(ft, "dresser", 1, true) or string.find(ft, "stool", 1, true)
                or string.find(ft, "bench", 1, true) or string.find(ft, "wardrobe", 1, true)
                or string.find(ft, "drawer", 1, true) then
            return "Furniture"
        end
        if string.find(ft, "fridge", 1, true) or string.find(ft, "stove", 1, true)
                or string.find(ft, "oven", 1, true) or string.find(ft, "microwave", 1, true)
                or string.find(ft, "washer", 1, true) or string.find(ft, "dryer", 1, true) then
            return "Appliances"
        end
        if string.find(ft, "mirror", 1, true) or string.find(ft, "painting", 1, true)
                or string.find(ft, "poster", 1, true) or string.find(ft, "clock", 1, true) then
            return "Decorations"
        end
        if string.find(ft, "plant", 1, true) or string.find(ft, "pansies", 1, true)
                or string.find(ft, "flower", 1, true) then
            return "Plants"
        end
    end
    if hasWord(n, "door") then return "Doors" end
    if hasWord(n, "window") then return "Windows" end
    if hasWord(n, "lamp") or hasWord(n, "light") or hasWord(n, "streetlight") then
        return "Lights"
    end
    if hasWord(n, "fence") or hasWord(n, "gate") or hasWord(n, "barricade") then
        return "Barriers"
    end
    if hasWord(n, "hedge") or hasWord(n, "bush") then
        return "Hedges"
    end
    if hasWord(n, "bin") or hasWord(n, "box") or hasWord(n, "mail")
            or hasWord(n, "dumpster") or hasWord(n, "crate") or hasWord(n, "barrel")
            or string.find(n, "(c)", 1, true) then
        return "Containers"
    end
    if water or string.find(n, "sink", 1, true) or string.find(n, "toilet", 1, true)
            or string.find(n, "bath", 1, true) or string.find(n, "tap", 1, true)
            or string.find(n, "well", 1, true) or string.find(n, "faucet", 1, true)
            or string.find(n, "shower", 1, true) then
        return "Water"
    end
    if hasWord(n, "chair") or hasWord(n, "sofa") or hasWord(n, "couch")
            or hasWord(n, "table") or hasWord(n, "desk") or hasWord(n, "bed")
            or hasWord(n, "shelf") or hasWord(n, "cabinet") or hasWord(n, "dresser")
            or hasWord(n, "stool") or hasWord(n, "bench") or hasWord(n, "wardrobe")
            or hasWord(n, "drawer") or hasWord(n, "counter") or hasWord(n, "display") then
        return "Furniture"
    end
    if hasWord(n, "rug") or hasWord(n, "carpet") or hasWord(n, "mat") then
        return "Rugs"
    end
    if hasWord(n, "fridge") or hasWord(n, "refrigerator") or hasWord(n, "stove")
            or hasWord(n, "oven") or hasWord(n, "microwave") or hasWord(n, "washer")
            or hasWord(n, "dryer") or hasWord(n, "dishwasher") or hasWord(n, "freezer")
            or hasWord(n, "conditioner") then
        return "Appliances"
    end
    if wallBody then return "Walls" end
    if wallDecor or hasWord(n, "notice") then return "WallDecor" end
    if hasWord(n, "painting") or hasWord(n, "poster") or hasWord(n, "clock")
            or hasWord(n, "mirror") or hasWord(n, "vase") or hasWord(n, "statue")
            or hasWord(n, "ornament") or hasWord(n, "sign") then
        return "Decorations"
    end
    if hasWord(n, "tree") or hasWord(n, "holly") then
        return "Trees"
    end
    if hasWord(n, "plant") or hasWord(n, "flower") or hasWord(n, "grass") or hasWord(n, "pansies") then
        return "Plants"
    end
    if hasWord(n, "generator") then
        return "Power"
    end
    if hasWord(n, "pump") or hasWord(n, "fuel") then
        return "Fuel"
    end
    return "Other"
end

local CODE_TEXT = {
    c = "container",
    L = "locked",
    U = "unlocked",
    B = "barricaded",
    O = "open",
    C = "closed",
    D = "destroyed",
    X = "obstructed",
    H = "hoppable",
    S = "smashed",
    F = "fixed/unopenable",
}
local CODE_ORDER = { "c", "L", "U", "B", "O", "C", "D", "X", "H", "S", "F" }

local function legendFor(d)
    local used = {}
    local function scanName(name)
        if type(name) ~= "string" then return end
        for code in string.gmatch(name, "%((%a)%)") do
            if CODE_TEXT[code] ~= nil then used[code] = true end
        end
    end
    if d ~= nil then
        if d.objects ~= nil then
            for i = 1, #d.objects do scanName(d.objects[i].name) end
        end
        if d.containers ~= nil then
            for i = 1, #d.containers do
                scanName(d.containers[i].name)
                used.c = true
            end
        end
    end
    local parts = {}
    for i = 1, #CODE_ORDER do
        local code = CODE_ORDER[i]
        if used[code] then
            parts[#parts + 1] = "(" .. code .. ") = " .. CODE_TEXT[code] .. "."
        end
    end
    if #parts == 0 then return "Do not mention anything not listed here." end
    return table.concat(parts, " ") .. " Do not mention anything not listed here."
end

local function placeLine(body, red, loot, mode)
    local sq = nil
    pcall(function() sq = body:getCurrentSquare() end)
    if sq == nil then return nil end

    local z = 0
    pcall(function() z = math.floor(body:getZ()) end)

    local veh = nil
    pcall(function() veh = body:getVehicle() end)
    if veh ~= nil then
        local vname = "a vehicle"
        pcall(function() vname = veh:getScript():getName() end)
        local seat = nil
        pcall(function() seat = BridgeCar.seat end)
        local d = dist(body, red)
        return "[PLACE]\nWhere you are, the room, objects, containers.\n- In " .. vname .. (seat and (" seat " .. tostring(seat)) or "")
            .. ", " .. fmtDist(d) .. " from the player."
    end

    local outside = false
    pcall(function() outside = sq:isOutside() == true end)

    local room, building = nil, false
    pcall(function() room = sq:getRoom() end)
    pcall(function() building = sq:getBuilding() ~= nil end)

    local opts = nil
    if mode ~= nil and LLMConfig ~= nil and type(LLMConfig.awarenessLimit) == "function" then
        opts = {
            radius = LLMConfig.awarenessLimit("awarenessRadius", mode.radius),
            maxObjects = LLMConfig.awarenessLimit("awarenessMaxObjects", mode.maxObjects),
            maxContainers = LLMConfig.awarenessLimit("awarenessMaxContainers", mode.maxContainers),
            maxContainerItems = LLMConfig.awarenessLimit("awarenessMaxContainerItems", mode.maxContainerItems),
            skipObjects = mode.sections.objects ~= true,
            skipContainers = mode.sections.containers ~= true,
            los = LLMConfig.get("awarenessLineOfSight") ~= false,
        }
    end
    local d = nil
    if BridgeAreaScan ~= nil and type(BridgeAreaScan.area) == "function" then
        pcall(function() d = BridgeAreaScan.area(body, sq, z, red, opts) end)
    end

    local loc = {}
    if outside then
        loc[#loc + 1] = "outdoors"
        if d ~= nil and d.terrain ~= nil then
            local terrain = tostring(d.terrain)
            if terrain == "street" then terrain = "a street" end
            loc[#loc + 1] = "on " .. terrain
        end
    elseif room ~= nil then
        local rname = d and d.name or nil
        if rname then
            rname = roomLabel(rname)
            loc[#loc + 1] = "in the " .. rname
        else
            local inferred = inferRoomLabel(d)
            loc[#loc + 1] = inferred and ("in a " .. inferred) or "in a room"
        end
        if d ~= nil and d.w ~= nil and d.h ~= nil then
            loc[#loc + 1] = tostring(d.w) .. "x" .. tostring(d.h) .. " tiles"
        end
        if d ~= nil and d.area ~= nil then
            loc[#loc + 1] = "(" .. tostring(d.area) .. " tiles)"
        end
        if building then loc[#loc + 1] = "indoors" end
    else
        loc[#loc + 1] = "under cover"
    end

    pcall(function()
        if BridgeHome ~= nil and type(BridgeHome.contains) == "function"
                and type(BridgeHome.get) == "function" and BridgeHome.get() ~= nil then
            local x, y, bz = body:getX(), body:getY(), body:getZ()
            loc[#loc + 1] = BridgeHome.contains(x, y, bz) and "at home" or "not home"
        end
    end)

    pcall(function()
        if BridgeCallout ~= nil and type(BridgeCallout.resolvePlace) == "function" then
            local poi = BridgeCallout.resolvePlace(sq)
            if poi ~= nil and poi.name ~= nil then
                local label = tostring(poi.name)
                local noun = poolNoun(poi.pool)
                if noun ~= nil and not string.find(string.lower(label), string.lower(noun), 1, true) then
                    label = label .. " " .. noun
                end
                loc[#loc + 1] = "near " .. label
            end
        end
    end)

    local town = townText(sq)

    if outside ~= true then
        pcall(function()
            local hasPower = sq:hasGridPower() == true
            loc[#loc + 1] = hasPower and "electricity here" or "no electricity here"
        end)
    end

    if d ~= nil and d.light ~= nil then
        local lvl = tonumber(d.light.lvl)
        if lvl ~= nil then
            local word = "bright"
            if lvl < 0.20 then word = "dark"
            elseif lvl < 0.45 then word = "dimly lit"
            elseif lvl < 0.75 then word = "lit" end
            if outside == true then
                loc[#loc + 1] = "light: " .. word
            else
                loc[#loc + 1] = "room light: " .. word
            end
        end
    end

    local bullets = {}
    local locLine = table.concat(loc, ", ")
    if town ~= nil then locLine = town .. ", " .. locLine end
    bullets[#bullets + 1] = locLine .. "."
    local pd = dist(body, red)
    if type(pd) == "number" then
        bullets[#bullets + 1] = string.format("%.0fm from the player.", pd)
    end

    pcall(function()
        local f = sq:getFloor()
        if f ~= nil and BridgeAreaScan ~= nil and type(BridgeAreaScan.wordFor) == "function" then
            local fn = BridgeAreaScan.wordFor(f)
            if type(fn) == "string" and fn ~= "" then
                bullets[#bullets + 1] = "Floor: " .. fn .. "."
            end
        end
    end)

    if room ~= nil and not outside and d ~= nil then
        local bits = {}
        if d.tv then bits[#bits + 1] = "TV playing" end
        if d.radio then bits[#bits + 1] = "radio playing" end
        if d.exits ~= nil then bits[#bits + 1] = tostring(d.exits) .. " exits" end
        if #bits > 0 then bullets[#bullets + 1] = "Room: " .. table.concat(bits, "; ") .. "." end
    end

    if d ~= nil then
        local near = {}

        if outside == true and d.water ~= nil and d.water.kind ~= nil then
            near[#near + 1] = string.format("%s %s", d.water.kind, fmtShort(d.water.d))
        end

        if d.vehicles ~= nil then
            for i = 1, #d.vehicles do
                local v = d.vehicles[i]
                local vname = tostring(v.name)
                local translated = nil
                pcall(function() translated = getTextOrNull("IGUI_VehicleName" .. vname) end)
                if type(translated) == "string" and translated ~= "" then vname = translated end
                local codes = {}
                if v.mine then codes[#codes + 1] = "Y" end
                if v.condition ~= nil then
                    if v.condition >= 90 then codes[#codes + 1] = "GC"
                    elseif v.condition >= 60 then codes[#codes + 1] = "WR"
                    elseif v.condition >= 30 then codes[#codes + 1] = "DM"
                    else codes[#codes + 1] = "BR" end
                end
                if v.drivable == false then codes[#codes + 1] = "EW" end
                if v.fuel ~= nil then
                    if v.fuel < 0.05 then codes[#codes + 1] = "NF"
                    elseif v.fuel < 0.25 then codes[#codes + 1] = "LF" end
                end
                local codeText = ""
                if #codes > 0 then codeText = " (" .. table.concat(codes, ", ") .. ")" end
                near[#near + 1] = "Vehicle: " .. vname .. codeText .. " " .. fmtShort(v.d)
            end
        end

        if d.animals ~= nil then
            for i = 1, #d.animals do
                near[#near + 1] = string.format("%s %s", d.animals[i].name, fmtShort(d.animals[i].d))
            end
        end

        if #near > 0 then
            bullets[#bullets + 1] = "Nearby: " .. table.concat(near, "; ") .. "."
        end
    end

    local playerRoom = nil
    if room ~= nil then
        pcall(function() playerRoom = room:getName() end)
    end
    if playerRoom == nil or playerRoom == "" then
        pcall(function() playerRoom = sq:getRoomIDString() end)
    end
    if playerRoom == "-1" or playerRoom == "0" then playerRoom = "Outside" end
    playerRoom = roomLabel(playerRoom)

    local function roomKey(r)
        if r == nil or r == "" or r == "-1" or r == "0" then return playerRoom or "Here" end
        return roomLabel(tostring(r))
    end
    local hereKey = playerRoom or "Here"

    if d ~= nil and d.objects ~= nil and #d.objects > 0 then
        local roomGroups = {}
        local roomOrder = {}
        for i = 1, #d.objects do
            local o = d.objects[i]
            local cat = objectCategory(o.name, o.wallBody, o.wallDecor, o.water, o.fullType, o.category)
            if cat ~= "Containers" then
                local rk = roomKey(o.room)
                local room = roomGroups[rk]
                if room == nil then
                    room = { cats = {} }
                    roomGroups[rk] = room
                    roomOrder[#roomOrder + 1] = rk
                end
                if room.cats[cat] == nil then room.cats[cat] = {} end
                local where = o.d < 1 and "here" or (fmtShort(o.d) .. " " .. tostring(o.dir))
                local label = tostring(o.name)
                if type(o.state) == "string" and o.state ~= "" then label = label .. " (" .. o.state .. ")" end
                room.cats[cat][#room.cats[cat] + 1] = label .. " " .. where
            end
        end
        table.sort(roomOrder, function(a, b)
            local pa = (a == hereKey)
            local pb = (b == hereKey)
            if pa ~= pb then return pa end
            return a < b
        end)
        local catOrder = { "Doors", "Windows", "Barriers", "Walls", "WallDecor", "Water", "Fuel", "Power", "Furniture", "Rugs", "Appliances", "Decorations", "Containers", "Lights", "Trees", "Hedges", "Plants", "Loose objects", "Other" }
        local lines = {}
        for ri = 1, #roomOrder do
            local rk = roomOrder[ri]
            local room = roomGroups[rk]
            lines[#lines + 1] = "  " .. rk .. ":"
            for ci = 1, #catOrder do
                local cat = catOrder[ci]
                local list = room.cats[cat]
                if list ~= nil and #list > 0 then
                    lines[#lines + 1] = "    " .. cat .. ": " .. table.concat(list, "; ") .. "."
                end
            end
        end
        bullets[#bullets + 1] = "Objects:\n" .. table.concat(lines, "\n")
    end

    if d ~= nil and ((d.containers ~= nil and #d.containers > 0) or (d.floor ~= nil and #d.floor > 0)) then
        local roomGroups = {}
        local roomOrder = {}
        local function ensureRoom(rk)
            local room = roomGroups[rk]
            if room == nil then
                room = { containers = {}, floor = {} }
                roomGroups[rk] = room
                roomOrder[#roomOrder + 1] = rk
            end
            return room
        end
        if d.containers ~= nil then
            for i = 1, #d.containers do
                local c = d.containers[i]
                local room = ensureRoom(roomKey(c.room))
                room.containers[#room.containers + 1] = c
            end
        end
        if d.floor ~= nil then
            for i = 1, #d.floor do
                local f = d.floor[i]
                local room = ensureRoom(roomKey(f.room))
                room.floor[#room.floor + 1] = f
            end
        end
        table.sort(roomOrder, function(a, b)
            local pa = (a == hereKey)
            local pb = (b == hereKey)
            if pa ~= pb then return pa end
            return a < b
        end)
        local lines = {}
        for ri = 1, #roomOrder do
            local rk = roomOrder[ri]
            lines[#lines + 1] = "  " .. rk .. ":"
            local room = roomGroups[rk]
            for i = 1, #room.containers do
                local c = room.containers[i]
                local where = c.d < 1 and "here" or (fmtShort(c.d) .. " " .. tostring(c.dir))
                local head = tostring(c.count) .. " " .. tostring(c.name) .. " (c) " .. where
                if type(c.state) == "string" and c.state ~= "" then head = head .. " (" .. c.state .. ")" end
                local items = {}
                for j = 1, #c.items do
                    local it = c.items[j]
                    local line = "      - " .. tostring(it.name)
                    if it.rotten and not string.find(string.lower(it.name), "rotten", 1, true) then
                        line = line .. " (Rotten)"
                    end
                    if it.count > 1 then line = line .. " " .. tostring(it.count) .. "x" end
                    items[#items + 1] = line
                end
                lines[#lines + 1] = "    " .. head .. ":\n" .. table.concat(items, "\n")
            end
            local floorItems, surfaceItems = {}, {}
            for i = 1, #room.floor do
                local f = room.floor[i]
                if f.surface then surfaceItems[#surfaceItems + 1] = f else floorItems[#floorItems + 1] = f end
            end
            if #floorItems > 0 then
                local nearest = floorItems[1]
                local where = nearest.d < 1 and "here" or (fmtShort(nearest.d) .. " " .. tostring(nearest.dir))
                lines[#lines + 1] = "    Floor " .. where .. ":"
                for i = 1, #floorItems do
                    local f = floorItems[i]
                    local line = "      - " .. tostring(f.name)
                    if f.count > 1 then line = line .. " " .. tostring(f.count) .. "x" end
                    lines[#lines + 1] = line
                end
            end
            if #surfaceItems > 0 then
                local nearest = surfaceItems[1]
                local where = nearest.d < 1 and "here" or (fmtShort(nearest.d) .. " " .. tostring(nearest.dir))
                lines[#lines + 1] = "    Surface " .. where .. ":"
                for i = 1, #surfaceItems do
                    local f = surfaceItems[i]
                    local line = "      - " .. tostring(f.name)
                    if f.count > 1 then line = line .. " " .. tostring(f.count) .. "x" end
                    lines[#lines + 1] = line
                end
            end
        end
        bullets[#bullets + 1] = "Containers:\n" .. table.concat(lines, "\n")
    end

    local legend = legendFor(d)
    if d ~= nil and d.vehicles ~= nil and #d.vehicles > 0 then
        legend = legend .. "\n" .. LLMAwareness.VEHICLE_LEGEND
    end
    return "[PLACE]\nWhere you are, the room, objects, containers.\n" .. legend .. "\n- " .. table.concat(bullets, "\n- ")
end

local DIR_ORDER = { "N", "NE", "E", "SE", "S", "SW", "W", "NW", "here" }

local function surroundingsLine(body, mode)
    if body == nil then return nil end
    if BridgeBuildingScan == nil or type(BridgeBuildingScan.near) ~= "function" then
        return nil
    end

    local sq = nil
    pcall(function() sq = body:getCurrentSquare() end)
    if sq == nil then
        local cell = nil
        pcall(function() cell = getCell() end)
        if cell ~= nil then
            pcall(function()
                sq = cell:getGridSquare(math.floor(body:getX()), math.floor(body:getY()),
                    math.floor(body:getZ()))
            end)
        end
    end
    if sq == nil then return nil end

    local x, y, z = nil, nil, nil
    pcall(function() x, y, z = sq:getX(), sq:getY(), math.floor(body:getZ()) end)
    if x == nil or y == nil then return nil end
    z = math.floor(tonumber(z) or 0)

    local skipDef = nil
    local outside = false
    pcall(function() outside = sq:isOutside() == true end)
    if not outside then
        pcall(function()
            local b = sq:getBuilding()
            if b ~= nil then skipDef = b:getDef() end
        end)
    end

    local list = nil
    pcall(function()
        local maxB = 8
        if mode ~= nil and LLMConfig ~= nil and type(LLMConfig.awarenessLimit) == "function" then
            maxB = LLMConfig.awarenessLimit("awarenessMaxBuildings", mode.maxBuildings)
        end
        list = BridgeBuildingScan.near(x, y, z, 30, {
            max = maxB, perDir = 3, skipDef = skipDef,
        })
    end)
    if list == nil then return nil end
    if #list == 0 then return "[NEARBY BUILDINGS]\nBuildings around you.\n- No buildings nearby." end

    local byDir = {}
    for i = 1, #list do
        local rec = list[i]
        local dir = rec.dir or "here"
        byDir[dir] = byDir[dir] or {}
        byDir[dir][#byDir[dir] + 1] = rec
    end

    local lines = {}
    for i = 1, #DIR_ORDER do
        local dir = DIR_ORDER[i]
        local group = byDir[dir]
        if group ~= nil and #group > 0 then
            table.sort(group, function(a, b) return a.d < b.d end)

            local groups = {}
            local order = {}
            for j = 1, #group do
                local rec = group[j]
                local key = nil
                local label = nil
                local labelled = false
                if rec.name ~= nil then
                    local category = poolLabel(rec.name)
                    if category ~= nil then
                        key = "n:" .. rec.name
                        label = rec.name .. ", " .. category
                    else
                        key = "k:" .. tostring(rec.kind)
                        label = kindLabel(rec.kind, 1)
                    end
                elseif rec.label ~= nil then
                    key = "l:" .. rec.label
                    label = rec.label
                    labelled = true
                else
                    key = "k:" .. tostring(rec.kind)
                    label = kindLabel(rec.kind, 1)
                end
                local g = groups[key]
                local codes = buildingCodes(rec)
                if g == nil then
                    g = { label = label, kind = rec.kind, named = rec.name ~= nil, labelled = labelled, codes = codes, codesMixed = false, count = 0, ds = {} }
                    groups[key] = g
                    order[#order + 1] = g
                elseif g.codes ~= codes then
                    g.codesMixed = true
                end
                g.count = g.count + 1
                g.ds[#g.ds + 1] = rec.d
            end

            table.sort(order, function(a, b)
                local ad = a.ds[1] or 0
                local bd = b.ds[1] or 0
                return ad < bd
            end)

            local parts = {}
            for j = 1, #order do
                local g = order[j]
                local label = g.label
                if g.labelled then
                    if g.count > 1 then
                        label = pluralize(g.label)
                    else
                        label = article(g.label)
                    end
                elseif not g.named and g.count > 1 then
                    label = kindLabel(g.kind, g.count)
                end
                local ds = {}
                for k = 1, math.min(3, #g.ds) do
                    ds[#ds + 1] = fmtBuildingDist(g.ds[k])
                end
                local codeText = ""
                if g.codes ~= nil and g.codes ~= "" and not g.codesMixed then
                    codeText = ", " .. g.codes
                end
                parts[#parts + 1] = label .. " (" .. table.concat(ds, ", ") .. codeText .. ")"
            end

            local prefix = dir
            if dir == "here" then prefix = "Around you" end
            lines[#lines + 1] = prefix .. ": " .. table.concat(parts, "; ") .. "."
        end
    end

    if #lines == 0 then return "[NEARBY BUILDINGS]\nBuildings around you.\n- No buildings nearby." end
    return "[NEARBY BUILDINGS]\nBuildings around you.\n" .. SURROUNDINGS_LEGEND .. "\n- " .. table.concat(lines, "\n- ")
end

local function playerLine(red)
    if red == nil then return nil end
    local parts = {}

    local hp = nil
    pcall(function() hp = red:getBodyDamage():getOverallBodyHealth() end)
    if type(hp) == "number" then parts[#parts + 1] = "Health: " .. string.format("%.0f%%", hp) end

    local wounds = nil
    pcall(function()
        if BridgeHeal ~= nil and type(BridgeHeal.scan) == "function" then
            local w = BridgeHeal.scan(red)
            if w ~= nil and #w > 0 then wounds = BridgeHeal.describe(w) end
        end
    end)
    if wounds ~= nil and wounds ~= "clean" then parts[#parts + 1] = wounds end

    local stats = nil
    pcall(function() stats = red:getStats() end)
    if stats ~= nil then
        local function stat(name, label, hi)
            local v = nil
            pcall(function() v = stats:get(CharacterStat[name]) end)
            if type(v) == "number" and v >= hi then
                parts[#parts + 1] = label
                return true
            end
            return false
        end
        stat("PANIC", "panicking", 30)
        stat("PAIN", "in pain", 20)
        stat("STRESS", "stressed", 0.4)
        stat("HUNGER", "hungry", 0.4)
        stat("THIRST", "thirsty", 0.4)
        stat("FATIGUE", "tired", 0.5)
        if not stat("WETNESS", "soaked", 60) then
            stat("WETNESS", "damp", 25)
        end
    end

    local running = false
    pcall(function() running = red:isRunning() == true end)
    if running then parts[#parts + 1] = "running" end

    local inCar = false
    pcall(function() inCar = red:getVehicle() ~= nil end)
    if inCar then parts[#parts + 1] = "driving" end

    local hand = nil
    pcall(function() hand = red:getPrimaryHandItem() end)
    if hand ~= nil then
        local nm = nil
        pcall(function() nm = hand:getName() end)
        if nm then parts[#parts + 1] = "holding " .. tostring(nm) end
    else
        parts[#parts + 1] = "Hands: empty"
    end

    local aiming = false
    pcall(function() aiming = red:isAiming() == true end)
    if aiming then parts[#parts + 1] = "aiming" end

    local attacking, h2h = false, false
    pcall(function() attacking = red:isAttacking() == true end)
    pcall(function() h2h = red:isDoHandToHandAttack() == true end)
    if h2h then
        parts[#parts + 1] = "melee attacking"
    elseif attacking then
        parts[#parts + 1] = "attacking"
    end

    local asn = nil
    pcall(function() asn = red:getActionStateName() end)
    if asn == "reload" or asn == "reloading" then parts[#parts + 1] = "reloading" end

    if #parts == 0 then return nil end
    return "[PLAYER STATUS]\nThe player's health and hands.\n- " .. table.concat(parts, ", ") .. "."
end

local function modeText(mode)
    if mode == "follow" then return "following the player" end
    if mode == "rest" then return "resting" end
    if mode == "wait" then return "waiting" end
    if mode == "home" then return "at home" end
    if type(mode) == "string" and mode ~= "" then return tostring(mode) end
    return nil
end

local function actionText(asn)
    if asn == nil or asn == "" or asn == "idle" or asn == "bumped" then return nil end
    if asn == "walktoward" or asn == "pathfind" then return "walking" end
    if asn == "onground" then return "on the ground" end
    if asn == "sitonground" then return "sitting on the ground" end
    return tostring(asn)
end

local function moodText(info)
    if type(info) ~= "string" or info == "" or info == "none" then return nil end
    local tier, why = string.match(info, "^(%S+)%s+(.*)$")
    if tier == nil then return info end
    local label = tier
    if tier == "Close" then label = "very close"
    elseif tier == "Near" then label = "close"
    elseif tier == "Far" then label = "distant" end
    if why == nil or why == "" then return label end
    if why == "ok" then why = "calm" end
    return why .. ", " .. label
end

local function weaponText(body)
    local hand = nil
    pcall(function() hand = body:getPrimaryHandItem() end)
    if hand == nil then return "none" end
    local nm = nil
    pcall(function() nm = hand:getName() end)
    if type(nm) ~= "string" or nm == "" then return nil end
    local bits = { nm }
    pcall(function()
        if BridgeGunfight ~= nil and BridgeGunfight.assignedId ~= nil then
            if BridgeGunfight.drawn == true then bits[#bits + 1] = "drawn" end
            if BridgeGunfight.reloadStage ~= nil then bits[#bits + 1] = "reloading" end
            if type(BridgeGunfight.rounds) == "number" then bits[#bits + 1] = tostring(BridgeGunfight.rounds) .. " rounds" end
        end
    end)
    return table.concat(bits, ", ")
end

local function selfLine(body)
    if body == nil then return nil end
    local bullets = {}

    local activity = {}
    pcall(function()
        local mode = modeText(Bridge.mode)
        if mode then activity[#activity + 1] = mode end
    end)
    pcall(function()
        if BridgeTask ~= nil and BridgeTask.active then
            local k = BridgeTask.kind or "job"
            local ph = BridgeTask.phase
            activity[#activity + 1] = "working: " .. tostring(k) .. (ph and (" (" .. tostring(ph) .. ")") or "")
        end
    end)
    local moved = false
    pcall(function()
        if BridgeMove ~= nil and (BridgeMove.pathing or BridgeMove.moving) then
            activity[#activity + 1] = "walking"
            moved = true
        end
    end)
    local act = nil
    pcall(function() act = body:getActionStateName() end)
    local action = actionText(act)
    if action ~= nil and not (moved and action == "walking") then
        activity[#activity + 1] = action
    end
    pcall(function()
        if Bridge ~= nil and (tonumber(Bridge.stuckCount) or 0) > 0 then
            activity[#activity + 1] = "stuck"
        end
    end)
    if #activity > 0 then
        local text = table.concat(activity, ", ")
        text = text:sub(1, 1):upper() .. text:sub(2)
        bullets[#bullets + 1] = text .. "."
    end

    pcall(function()
        if body:getVariableBoolean("NotAloneSneak") == true then
            bullets[#bullets + 1] = "Crouching."
        end
    end)

    pcall(function()
        if BridgeExercise ~= nil and type(BridgeExercise.fatigue) == "function" then
            local f = BridgeExercise.fatigue()
            if type(f) == "number" and f >= 0.5 then bullets[#bullets + 1] = "Tired." end
        end
    end)

    local weapon = weaponText(body)
    if weapon ~= nil then bullets[#bullets + 1] = "Weapon: " .. weapon .. "." end

    pcall(function()
        if BridgeTorch ~= nil and type(BridgeTorch.info) == "string" then
            local info = BridgeTorch.info
            if info == "on" then bullets[#bullets + 1] = "Torch: on."
            elseif info == "empty" then bullets[#bullets + 1] = "Torch: dead."
            elseif info == "reloaded" then bullets[#bullets + 1] = "Torch: reloaded." end
        end
    end)

    if #bullets == 0 then return nil end
    return "[COMPANION STATUS]\nYour own state: following, weapon, light.\n- " .. table.concat(bullets, "\n- ")
end

local HIDDEN_GEAR = {
    ["Base.F_Muscle"] = true,
    ["Base.SlopFace_Vivian"] = true,
    ["TransmogDE.Hide_Everything"] = true,
}

local function itemVisible(it)
    if it == nil then return false end
    local okHidden, hiddenValue = pcall(itemIsHidden, it)
    if okHidden and hiddenValue == true then return false end

    if BridgeTransmog ~= nil and type(BridgeTransmog.isDerivedItem) == "function" then
        local okDerived, derivedValue = pcall(BridgeTransmog.isDerivedItem, it)
        if okDerived and derivedValue == true then return false end
    end

    local ft, t = nil, nil
    local okFt, ftv = pcall(itemFullType, it)
    if okFt then ft = ftv end
    local okT, tv = pcall(itemType, it)
    if okT then t = tv end
    if (ft ~= nil and HIDDEN_GEAR[ft]) or (t ~= nil and HIDDEN_GEAR[t]) then return false end

    local okCat, cat = pcall(itemDisplayCategory, it)
    if okCat and (cat == "Appearance" or cat == "Body" or cat == "Memento") then
        return false
    end

    return true
end

local function itemLabel(it)
    local nm = nil
    local okName, nameValue = pcall(itemName, it)
    if okName then nm = nameValue end
    if type(nm) ~= "string" or nm == "" then
        local okDisp, dispValue = pcall(itemDisplayName, it)
        if okDisp then nm = dispValue end
    end
    if type(nm) == "string" and nm ~= "" then return nm end

    local okType, t = pcall(itemType, it)
    if okType and type(t) == "string" and t ~= "" then
        local short = string.match(t, "%.([^%.]+)$") or t
        return string.gsub(short, "_", " ")
    end
    return nil
end

local function inventoryLine(body)
    if body == nil then return nil end
    if BridgeInventoryScan == nil or type(BridgeInventoryScan.items) ~= "function" then return nil end

    local counts, names, order = {}, {}, {}
    local total = 0
    local p, s = nil, nil
    local okHands, pv, sv = pcall(getHandItems, body)
    if okHands then p = pv; s = sv end
    local list = nil
    local okList, lv = pcall(BridgeInventoryScan.items, body, { excludeWorn = true })
    if okList then list = lv end
    if list == nil then return nil end

    for i = 1, #list do
        local it = list[i]
        if it ~= nil and it ~= p and it ~= s and itemVisible(it) then
            local okType, t = pcall(itemType, it)
            if okType and t ~= nil then
                if counts[t] == nil then
                    counts[t] = 0
                    names[t] = itemLabel(it) or t
                    order[#order + 1] = t
                end
                counts[t] = counts[t] + 1
                total = total + 1
            end
        end
    end

    table.sort(order, function(a, b)
        if counts[a] ~= counts[b] then return counts[a] > counts[b] end
        return tostring(names[a]) < tostring(names[b])
    end)

    local bits = {}
    for i = 1, math.min(MAX_ITEMS, #order) do
        local t = order[i]
        bits[#bits + 1] = tostring(counts[t]) .. "x " .. tostring(names[t])
    end

    local weight = nil
    pcall(function() weight = body:getInventory():getContentsWeight() end)

    local pack = "Pack: " .. (bits[1] and table.concat(bits, ", ") or "nothing")
    if #order > MAX_ITEMS then pack = pack .. ", and " .. tostring(#order - MAX_ITEMS) .. " more kinds" end
    local load = "Load: " .. tostring(total) .. " items"
    if type(weight) == "number" then load = load .. ", " .. string.format("%.1f", weight) .. " weight" end
    return pack, load
end

local function equippedLine(body)
    if body == nil then return nil end
    local worn = nil
    pcall(function() worn = body:getWornItems() end)
    if worn == nil then return nil end
    local names, seen = {}, {}
    local n = worn:size()
    for i = 0, n - 1 do
        local okIt, it = pcall(wornItemByIndex, worn, i)
        if okIt then
            if it ~= nil and itemVisible(it) then
                local nm = itemLabel(it)
                if nm and not seen[nm] then seen[nm] = true names[#names + 1] = nm end
            end
        end
    end
    if #names == 0 then return nil end
    return "Worn: " .. table.concat(names, ", ")
end

local function gearSection(body)
    local worn = equippedLine(body)
    local pack, load = inventoryLine(body)
    local bullets = {}
    if worn then bullets[#bullets + 1] = "- " .. worn .. "." end
    if pack then bullets[#bullets + 1] = "- " .. pack .. "." end
    if load then bullets[#bullets + 1] = "- " .. load .. "." end
    if #bullets == 0 then return nil end
    return "[COMPANION GEAR]\nWhat you are wearing and carrying. This is your gear, not the player's.\n" .. table.concat(bullets, "\n")
end

local function nearbyLoot(body)
    if body == nil or BridgeWorkSelect == nil then return nil end
    if type(BridgeWorkSelect.lootTargets) ~= "function" then return nil end
    local sq = nil
    pcall(function() sq = body:getCurrentSquare() end)
    if sq == nil then return nil end
    local x, y, z = nil, nil, nil
    pcall(function() x, y, z = sq:getX(), sq:getY(), sq:getZ() end)
    if x == nil or y == nil then return nil end
    local list = nil
    pcall(function()
        list = BridgeWorkSelect.lootTargets({ x1 = x - 6, y1 = y - 6, x2 = x + 6, y2 = y + 6, z = math.floor(z or 0) }, 20)
    end)
    return list
end

local function identityLine(red, body)
    local pn = playerName(red)
    local gender = nil
    pcall(function()
        if BridgeData ~= nil and type(BridgeData.genderOf) == "function" then
            gender = BridgeData.genderOf(Bridge.store)
        end
    end)
    local gline = ""
    if gender == "male" then gline = "\n- You are male."
    elseif gender == "female" then gline = "\n- You are female." end
    return "[IDENTITY]\nThe player and you.\n- The player is " .. pn .. ".\n- You are the player's companion." .. gline
end

local function combatText()
    local state, target = nil, nil
    pcall(function()
        if BridgeFight ~= nil then
            state = BridgeFight.state
            target = BridgeFight.target
        end
    end)
    local gunState = nil
    pcall(function()
        if BridgeGunfight ~= nil then gunState = BridgeGunfight.state end
    end)
    if gunState ~= nil and gunState ~= "idle" then
        local map = {
            aim = "aiming",
            reload = "reloading",
            open = "working the gun",
            climb = "climbing",
            approach = "closing on a target",
            backstep = "backing off",
            peek = "peeking",
            ["reload-flee"] = "reloading while retreating",
        }
        local mapped = map[gunState]
        if mapped ~= nil then return mapped end
    end
    if state == "gun" then return "gunfight" end
    if state == "swing" then return "melee attack" end
    if state == "step" or state == "approach" then return "closing on a target" end
    if target ~= nil then return "target engaged" end
    return nil
end

local function threatLine(body, red, deadBodies)
    if body == nil or red == nil then return nil end
    local frame = nil
    pcall(function()
        if BridgeScan ~= nil and type(BridgeScan.frame) == "function" then
            frame = BridgeScan.frame(body, red)
        end
    end)
    if frame == nil then return nil end

    local n20, onHim = 0, 0
    pcall(function() n20 = frame:count(20, "player") end)
    pcall(function() onHim = frame:onPlayer() end)

    local extra = {}
    if onHim > 0 then extra[#extra + 1] = tostring(onHim) .. " on the player" end
    if n20 >= 8 then extra[#extra + 1] = "a horde" end
    local fight = combatText()
    if fight ~= nil then extra[#extra + 1] = fight end
    local dead = tonumber(deadBodies) or 0
    if dead > 0 then extra[#extra + 1] = tostring(dead) .. " dead zombies nearby" end

    local bullet = tostring(n20) .. " zombies within 20 m"
    if #extra > 0 then bullet = bullet .. "; " .. table.concat(extra, ", ") end

    local kills = nil
    pcall(function()
        if BridgeKills ~= nil and type(BridgeKills.count) == "function" then
            kills = BridgeKills.count()
        end
    end)

    local line = "[THREAT]\nZombies near you and your kill count.\n- " .. bullet .. "."
    if type(kills) == "number" then line = line .. "\n- Kills: " .. tostring(kills) .. "." end
    local heli = false
    pcall(function()
        if BridgeAmbient ~= nil and type(BridgeAmbient.heliOverhead) == "function" then
            heli = BridgeAmbient.heliOverhead(red) == true
        end
    end)
    if heli then line = line .. "\n- Helicopter overhead." end
    return line
end

local DROP_ORDER = { "self", "gear", "player", "buildings", "place" }

local function joinBlock(entries, keep)
    local kept = {}
    for i = 1, #entries do
        if keep == nil or keep[i] then kept[#kept + 1] = entries[i].text end
    end
    return LLMAwareness.HEADER .. "\n\n" .. table.concat(kept, "\n\n")
end

function LLMAwareness.fit(block, entries)
    return block
end

function LLMAwareness.build()
    local mode = nil
    if LLMConfig ~= nil and type(LLMConfig.awarenessMode) == "function" then
        mode = LLMConfig.awarenessMode()
    end
    if mode == nil or mode.id == "off" then return nil end

    local red, body = playerBody()
    if red == nil or body == nil then return nil end

    local entries = {}
    local function add(key, s)
        if type(s) == "string" and s ~= "" then entries[#entries + 1] = { key = key, text = s } end
    end
    local function on(key) return mode.sections[key] == true end

    local loot = nearbyLoot(body)
    local deadBodies = 0
    if loot ~= nil then
        for i = 1, #loot do
            if loot[i].kind == "body" then deadBodies = deadBodies + 1 end
        end
    end

    if on("identity") then add("identity", identityLine(red, body)) end
    if on("time") then add("time", timeLine()) end
    if on("place") then add("place", placeLine(body, red, loot, mode)) end
    if on("buildings") then add("buildings", surroundingsLine(body, mode)) end
    if on("player") then add("player", playerLine(red)) end
    if on("self") then add("self", selfLine(body)) end
    if on("gear") then add("gear", gearSection(body)) end
    if on("threat") then add("threat", threatLine(body, red, deadBodies)) end

    if #entries == 0 then return nil end

    local block = joinBlock(entries, nil)
    block = LLMAwareness.fit(block, entries)
    LLMAwareness.lastBlock = block
    LLMAwareness.lastAt = nowMs()
    return block
end
