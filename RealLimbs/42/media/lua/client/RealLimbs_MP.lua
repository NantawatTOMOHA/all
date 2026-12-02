if not isClient() then return end

local function placeCorpse(args)
    local body, x, y, z = args.c, args.x, args.y, args.zz
    if not body or not instanceof(body, "IsoDeadBody") or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return end
    local to = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z))
    local from = body:getSquare()
    if not to then return end
    if from and from ~= to then
        from:removeCorpse(body, true)
        body:setX(x)
        body:setY(y)
        body:setZ(z)
        body:setSquare(to)
        body:setCurrent(to)
        to:addCorpse(body, true)
    else
        body:setX(x)
        body:setY(y)
    end
    if type(args.a) == "number" then body:setForwardDirectionAngle(args.a) end
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "RealLimbsMP" then return end
    if RealLimbs_mp then
        RealLimbs_mp(command, args)
    elseif command == "c" and type(args) == "table" then
        pcall(placeCorpse, args)
    end
end)

