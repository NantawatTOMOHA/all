if not isServer() then return end

local MOD, V = "RealLimbsMP", 2
local CORPSE_RANGE = 150

local function rule(name, default)
    local page = SandboxVars and SandboxVars.RealLimbs
    local v = page and page[name]
    if v == nil then return default end
    return v
end

local function near(p, x, y, range)
    return math.abs(p:getX() - x) < range and math.abs(p:getY() - y) < range
end

local cache, cachedAt = {}, -1000

local function players()
    local now = getTimestampMs()
    if now - cachedAt < 200 then return cache end
    cachedAt = now
    cache = {}
    local list = getOnlinePlayers()
    if list then
        for i = 0, list:size() - 1 do
            local p = list:get(i)
            if p then cache[#cache + 1] = { p = p, id = p:getOnlineID(), x = p:getX(), y = p:getY() } end
        end
    end
    return cache
end

local function sendNear(x0, y0, x1, y1, range, command, args, except)
    for _, c in ipairs(players()) do
        if c.id ~= except then
            local dx = math.max(x0 - c.x, 0, c.x - x1)
            local dy = math.max(y0 - c.y, 0, c.y - y1)
            if dx < range and dy < range then sendServerCommand(c.p, MOD, command, args) end
        end
    end
end

local function word(player, body, z, q)
    return { v = V, p = player:getOnlineID(), c = body, z = z, x = body:getX(), y = body:getY(), zz = body:getZ(), a = body:getAngle(),
        f = body:isFallOnFront(), q = q, i = body:getStaticMovingObjectIndex() }
end

local function placeCorpse(player, args)
    local body = args.c
    if not body or not instanceof(body, "IsoDeadBody") or not body:isZombie() or type(args.z) ~= "number" then return end
    local data = body:getModData()

    if data.RealLimbsPlaced then
        sendServerCommand(player, MOD, "c", word(player, body, args.z, data.RealLimbsPose))
        return
    end
    data.RealLimbsPlaced = true
    local x, y, z = args.x, args.y, args.zz

    if near(player, body:getX(), body:getY(), CORPSE_RANGE) and type(x) == "number" and type(y) == "number" and type(z) == "number" then
        local far = rule("MaxCorpseMove", 12)
        local dx, dy = x - body:getX(), y - body:getY()
        if dx * dx + dy * dy <= far * far and math.abs(z - body:getZ()) <= 3 then
            local to = getSquare(math.floor(x), math.floor(y), math.floor(z))
            local from = body:getSquare()
            if to and from and to ~= from then
                from:removeCorpse(body, true)
                body:setX(x)
                body:setY(y)
                body:setZ(z)
                body:setSquare(to)
                body:setCurrent(to)
                to:addCorpse(body, true)
            elseif to then
                body:setX(x)
                body:setY(y)
            end
        end
    end
    if type(args.a) == "number" then body:setForwardDirectionAngle(args.a) end
    if type(args.f) == "boolean" then body:setFallOnFront(args.f) end
    local q = args.q
    if type(q) ~= "string" or #q > 8000 or #q % 4 ~= 0 then q = nil end
    data.RealLimbsPose = q

    local bx, by = body:getX(), body:getY()
    sendNear(bx, by, bx, by, CORPSE_RANGE, "c", word(player, body, args.z, q), -1)
end

local counts, share, sharedAt = {}, 0, 0

local function count(player, n)
    local now = getTimestampMs()
    counts[player:getOnlineID()] = { n = n, at = now }
    if now - sharedAt < 1000 then return end
    sharedAt = now
    local total, users = 0, 0
    for id, c in pairs(counts) do
        if now - c.at > 5000 then counts[id] = nil
        elseif c.n > 0 then total, users = total + c.n, users + 1 end
    end
    local limit, each = rule("MaxBodies", 1000), rule("MaxBodiesPerPlayer", 12)
    local s = 0
    if limit > 0 and users > 0 and total >= limit * 0.9 then s = math.max(1, math.min(each, math.floor(limit / users))) end
    if s >= each then s = 0 end
    if s == share then return end
    share = s
    for _, c in ipairs(players()) do sendServerCommand(c.p, MOD, "N", { v = V, s = s }) end
end

local sent, greeted = {}, {}

local function flooding(player, command)
    local id, now = player:getOnlineID(), getTimestampMs()
    if command == "h" then
        if greeted[id] and now - greeted[id] < 10000 then return true end
        greeted[id] = now
        return false
    end
    local s = sent[id]
    if not s or now - s.from >= 1000 then
        s = { from = now, n = 0, c = 0 }
        sent[id] = s
    end
    if command == "c" then
        s.c = s.c + 1
        return s.c > 30
    end
    s.n = s.n + 1
    return s.n > math.max(rule("CommandLimit", 40), rule("SendRate", 20) + 5)
end

local settingsText, settingsAt = nil, -60000

local function serverSettings(player)
    if not rule("ServerSettings", false) then return end
    local now = getTimestampMs()
    if now - settingsAt >= 60000 then
        settingsAt = now
        settingsText = nil
        local reader = getFileReader("RealLimbs/server-settings.txt", false)
        if not reader then
            print("[RealLimbs] ServerSettings is on, but " .. tostring(Core.getMyDocumentFolder()) .. "/Lua/RealLimbs/server-settings.txt is missing on the server (the server's own data folder, e.g. /server-data on Linux hosts)")
            return
        end
        local lines = {}
        local line = reader:readLine()
        while line do
            lines[#lines + 1] = line
            line = reader:readLine()
        end
        reader:close()
        settingsText = table.concat(lines, "\n")
        if #settingsText > 30000 then
            print("[RealLimbs] server-settings.txt is too long to send (over 30000 characters): export only the changed settings")
            settingsText = nil
        end
    end
    if settingsText then sendServerCommand(player, MOD, "t", { v = V, t = settingsText }) end
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= MOD or not player or type(args) ~= "table" then return end
    if flooding(player, command) then return end
    local id = player:getOnlineID()
    if command == "h" then
        if share > 0 then sendServerCommand(player, MOD, "N", { v = V, s = share }) end
        pcall(serverSettings, player)
    elseif command == "u" then
        if type(args.n) == "number" and rule("MaxBodies", 1000) > 0 then
            pcall(count, player, math.max(0, math.min(rule("MaxBodiesPerPlayer", 12), args.n)))
        end
        local b, e = args.b, args.e
        if type(b) ~= "string" or #b == 0 or #b > 24000 or #b % 4 ~= 0 then b = nil end
        if type(e) ~= "string" or #e == 0 or #e > 2000 or string.find(e, "[^%d,]") then e = nil end

        if args.a == 1 and type(args.x0) == "number" and type(args.y0) == "number" and type(args.x1) == "number" and type(args.y1) == "number" then
            local range = rule("ShareRange", 70)
            for _, c in ipairs(players()) do
                if c.id ~= id and math.max(args.x0 - c.x, 0, c.x - args.x1) < range and math.max(args.y0 - c.y, 0, c.y - args.y1) < range then
                    sendServerCommand(player, MOD, "w", { v = V })
                    break
                end
            end
        end
        if not b and not e then return end
        local x0, y0, x1, y1 = args.x0, args.y0, args.x1, args.y1
        local px, py = player:getX(), player:getY()
        if not b or type(x0) ~= "number" or type(y0) ~= "number" or type(x1) ~= "number" or type(y1) ~= "number" or x1 < x0 or y1 < y0
                or x1 - x0 > 200 or y1 - y0 > 200 or not near(player, (x0 + x1) / 2, (y0 + y1) / 2, 300) then
            x0, y0, x1, y1 = px, py, px, py
        end

        local q = type(args.q) == "number" and args.q or 0

        local t = type(args.t) == "number" and args.t or nil
        sendNear(x0, y0, x1, y1, rule("ShareRange", 70), "u", { v = args.v, p = id, q = q, t = t, b = b, e = e }, id)
    elseif command == "c" then
        pcall(placeCorpse, player, args)
    end
end)

