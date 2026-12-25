--[[
    Stay With Me - Viewpoint Patch (personal patch, not a copy)
    Viewpoint's look-at menu keeps only options that point at the object you
    look at, so the companion's orders (built by Stay With Me's own
    BridgeMenu.fill) get thrown away. This puts them back by calling
    Stay With Me's own menu builder and handing its options to Viewpoint.
]]

local TAG = "[SWMViewpoint] "
local NEAR2 = 2.25 -- 1.5 tiles, same reach Stay With Me uses
local lastLog = 0

local function log(msg)
    local now = getTimestampMs and getTimestampMs() or 0
    if now - lastLog > 2000 then lastLog = now; print(TAG .. tostring(msg)) end
end

local function herBody()
    if not (Bridge and Bridge.alive and BridgeMenu and BridgeMenu.fill) then return nil end
    local ok, alive = pcall(Bridge.alive)
    if not ok or not alive then return nil end
    return Bridge.body
end

local function near(body, object)
    if object == body then return true end
    local sq = nil
    pcall(function() sq = object:getSquare() end)
    if not sq then return false end
    if math.abs(body:getZ() - sq:getZ()) >= 1 then return false end
    local dx = body:getX() - (sq:getX() + 0.5)
    local dy = body:getY() - (sq:getY() + 0.5)
    return dx * dx + dy * dy <= NEAR2
end

local function gather(menu, prefix, out)
    for i = 1, (menu.numOptions or 1) - 1 do
        local o = menu.options[i]
        if o and not o.isDefaultOption then
            local name = prefix and (prefix .. ": " .. tostring(o.name)) or tostring(o.name)
            if o.subOption then
                local sub = menu:getSubMenu(o.subOption)
                if sub then gather(sub, name, out) end
            elseif o.onSelect then
                local args = { o.target, o.param1, o.param2, o.param3, o.param4, o.param5, o.param6, o.param7,
                               o.param8, o.param9, o.param10, n = 11 }
                table.insert(out, { name = name, fn = o.onSelect, args = args, n = 11,
                                    enabled = not o.notAvailable and not o.isDisabled, menu = true })
            end
        end
    end
end

local function herActions(playerNum)
    local ctx = ISContextMenu.get(playerNum, getCore():getScreenWidth() / 2, getCore():getScreenHeight() / 2)
    local out = {}
    local ok, err = pcall(function()
        BridgeMenu.fill(ctx, playerNum)
        gather(ctx, nil, out)
    end)
    pcall(function() ctx:hideAndChildren() end)
    if not ok then log("could not read her menu: " .. tostring(err)) end
    return out
end

local function append(res, player, object)
    if type(res) ~= "table" or not object then return end
    local body = herBody()
    if not body or not near(body, object) then return end
    if not res.labels then
        local why = tostring(res.why or "")
        if why:find("right%-click") or why:find("placement") then return end
        ViewpointInteract.actions = {}
        res.labels, res.enabled, res.seen, res.why = {}, {}, 0, nil
    end
    local name = Bridge.companionName and Bridge.companionName() or "Companion"
    local had = #res.labels > 0 and object ~= body
    if not res.title or object == body then res.title = name end
    local taken = {}
    for _, l in ipairs(res.labels) do taken[l] = true end
    local added = 0
    for _, a in ipairs(herActions(player:getPlayerNum())) do
        if had then a.name = name .. ": " .. a.name end
        if not taken[a.name] then
            taken[a.name] = true
            table.insert(ViewpointInteract.actions, a)
            table.insert(res.labels, a.name)
            table.insert(res.enabled, a.enabled)
            added = added + 1
        end
    end
    res.seen = (res.seen or 0) + added
    res.why = nil
    log("added " .. added .. " orders for " .. tostring(name) .. " (now " .. #res.labels .. " in the box)")
end

local INSTALLED = false
local function install()
    if INSTALLED then return true end
    if not (ViewpointInteract and ViewpointInteract.harvest) then return false end
    INSTALLED = true
    local base = ViewpointInteract.harvest
    ViewpointInteract.harvest = function(player, object)
        local res = base(player, object)
        local ok, err = pcall(append, res, player, object)
        if not ok then log("error: " .. tostring(err)) end
        return res
    end
    print(TAG .. "ready: her orders now show in Viewpoint's look-at menu")
    return true
end

if not install() then Events.OnGameStart.Add(function() install() end) end

-- ------------------------------------------------------------------
-- Her own "hitbox": Viewpoint can't target characters, so press the
-- ` key (top-left, under Esc) while looking at her (within 4 tiles)
-- to open her menu.
-- ------------------------------------------------------------------
SWMViewpoint = SWMViewpoint or {}
SWMViewpoint.KEY = 41        -- ` key
SWMViewpoint.RANGE = 4.0
SWMViewpoint.CONE = 0.70     -- how close to straight ahead (cos of ~45 degrees)

local function lookingAtHer(player, b)
    local dx, dy = b:getX() - player:getX(), b:getY() - player:getY()
    local d = math.sqrt(dx * dx + dy * dy)
    if d > SWMViewpoint.RANGE or math.abs(b:getZ() - player:getZ()) >= 1 then return false end
    if d < 1.0 then return true end
    local fx, fy = 0, 0
    pcall(function()
        local v = player:getForwardDirection()
        fx, fy = v:getX(), v:getY()
    end)
    local fl = math.sqrt(fx * fx + fy * fy)
    if fl < 0.001 then return true end
    return (dx * fx + dy * fy) / (d * fl) >= SWMViewpoint.CONE
end

Events.OnKeyPressed.Add(function(key)
    local want = SWMViewpoint.KEY
    if SWMKeys and SWMKeys.talkKey then pcall(function() want = SWMKeys.talkKey() end) end
    if key ~= want or want == 0 then return end
    local player = getPlayer()
    if not player then return end
    local b = herBody() or (Bridge and Bridge.body)
    local close = false
    if b then
        local dx, dy = b:getX() - player:getX(), b:getY() - player:getY()
        close = (dx * dx + dy * dy <= SWMViewpoint.RANGE * SWMViewpoint.RANGE
            and math.abs(b:getZ() - player:getZ()) < 1) or lookingAtHer(player, b)
    end
    -- not joined you yet (story / box / bottle): no arrow from afar
    if SWMLife and SWMLife.met and not SWMLife.met() and not close then return end
    -- they're sat in the car with you: a small menu right here (no body to look at while they ride)
    local riding = false
    pcall(function()
        -- you're in a car and they're riding with you (no body out in the world, or their mod says they're inside)
        riding = player:getVehicle() ~= nil and ((BridgeCar and BridgeCar.inCarForMenu and BridgeCar.inCarForMenu()) or not (Bridge.alive and Bridge.alive()))
    end)
    if riding then
        -- their wheel with just Fill trunk and Talk (no "Come with me": they're already with you)
        if SWMRadial and SWMRadial.openCar and SWMRadial.enabledForKey and SWMRadial.enabledForKey() and SWMRadial.openCar() then
            log("menu key: car wheel")
            return
        end
        local ok = pcall(function()
            local ctx = ISContextMenu.get(player:getPlayerNum(), getMouseX(), getMouseY())
            ctx:addOption("Fill trunk", nil, function() if SWMBatch and SWMBatch.trunk then SWMBatch.trunk() end end)
        end)
        log("menu key: they're in the car with you" .. (ok and "" or " (menu failed)"))
        return
    end
    if not close then
        -- far away: no orders, just the arrow to her last known place (turns itself off when you find her)
        if SWMChill and SWMChill.seek then SWMChill.seek() end
        log("menu key: she's far away, showing the arrow")
        return
    end
    -- her wheel of orders (radial menu) instead of the long list, unless turned off in Options > Mods
    if SWMRadial and SWMRadial.open and SWMRadial.enabledForKey and SWMRadial.enabledForKey() then
        SWMRadial.open()
        log("menu key: radial menu")
        return
    end
    local x, y = getCore():getScreenWidth() / 2, getCore():getScreenHeight() / 2
    local ok, err = pcall(function()
        local ctx = ISContextMenu.get(player:getPlayerNum(), x, y)
        local title = ctx:addOption(Bridge.companionName and Bridge.companionName() or "Companion")
        title.notAvailable = true
        BridgeMenu.fill(ctx, player:getPlayerNum())
        ctx:setVisible(true)
    end)
    if not ok then log("menu key error: " .. tostring(err)) end
end)
