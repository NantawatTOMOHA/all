-- The parts are built from the vanilla build menu. In 3D its cursor is driven by Viewpoint Placement Fix or Isometric
-- No More, which aim at the floor, so the player has to look at the floor under the panel's place. While the cursor
-- is our roof, aim at where the ray meets the level above the player instead; Viewpoint UI's build tab gets the same.
-- The ray is Viewpoint UI's when it is installed, else Viewpoint's own (its INMNative bridge).
-- Without these mods this does nothing.

require "GlassGreenhouse"

local MAX_REACH = 8 -- tiles from the player; beyond that the panel stays where it was
local MIN_UP = 0.02 -- nearly level rays meet the plane too far away to aim with

local function inReach(player, x, y)
    local dx, dy = x - player:getX(), y - player:getY()
    return dx * dx + dy * dy <= MAX_REACH * MAX_REACH
end

local function finite(n) return type(n) == "number" and n == n and math.abs(n) < 10000000 end

local logged = 0
local function diag(fmt, ...)
    if logged >= 40 then return end
    logged = logged + 1
    print("[GlassGreenhouse] aim: " .. string.format(fmt, ...))
end

-- Viewpoint's own aim, through the bridge it gives Isometric No More (INMNative): the view ray's hit on whatever the
-- crosshair (or free cursor) points at, and its direction. Viewpoint UI is no longer needed for this.
local function nativeHit()
    local n = INMNative
    if not (n and n.active and n.active() == true and n.hitX and n.directionZ) then return nil end
    local pad = INMInput and INMInput.padActive and INMInput.padActive() or false
    local ok
    if pad and n.captureAim then ok = n.captureAim() else ok = n.capture and n.capture() end
    if ok ~= true then return nil end
    local hx, hy, hz = n.hitX(), n.hitY(), n.hitZ and n.hitZ() or nil
    local dx, dy, dz = n.directionX(), n.directionY(), n.directionZ()
    if not (finite(hx) and finite(hy) and finite(hz) and finite(dx) and finite(dy) and finite(dz)) then return nil end
    return hx, hy, hz, dx, dy, dz
end

-- Viewpoint 0.1.7+: its public Lua mirror, Viewpoint.Addons.viewState() (docs.projectviewpoint.org/api/lua-mirror).
-- World coordinates: x east, y south in squares, z up in storeys (one storey = sqrt(6) squares); yaw 0 east, 90 south,
-- pitch up, in degrees. The hit is crosshairHit while Viewpoint holds the cursor, cursorHit under a free cursor. The
-- direction comes from the eye's yaw/pitch, z converted to storeys like the hit (with a free cursor: eye -> hit).
-- No hit (the sky): the eye itself, so a level plane can still be met.
local STOREY = math.sqrt(6)
local function viewHit()
    local addons = Viewpoint and Viewpoint.Addons
    if not (addons and addons.viewState) then return nil end
    local ok, v = pcall(addons.viewState)
    if not ok or type(v) ~= "table" or v.on ~= true or v.freeCamera == true or type(v.eye) ~= "table" then return nil end
    local eye = v.eye
    local hit = v.cursorCaptured and v.crosshairHit or v.cursorHit
    local dx, dy, du
    if not v.cursorCaptured and type(hit) == "table" then
        dx, dy, du = hit.x - eye.x, hit.y - eye.y, hit.z - eye.z
    else
        local yaw, pitch = math.rad(eye.yaw or 0), math.rad(eye.pitch or 0)
        dx, dy, du = math.cos(yaw) * math.cos(pitch), math.sin(yaw) * math.cos(pitch), math.sin(pitch) / STOREY
    end
    local hx, hy, hz
    if type(hit) == "table" then hx, hy, hz = hit.x, hit.y, hit.z else hx, hy, hz = eye.x, eye.y, eye.z end
    if not (finite(hx) and finite(hy) and finite(hz) and finite(dx) and finite(dy) and finite(du)) then return nil end
    return hx, hy, hz, dx, dy, du
end

-- The aim ray: Viewpoint's own (0.1.7+), else Viewpoint UI's, else the Isometric No More bridge (0.1.6).
local function aimHit()
    local hx, hy, hz, dx, dy, du = viewHit()
    if hx then return hx, hy, hz, dx, dy, du end
    local building = ViewpointUI and ViewpointUI.Building
    local aim = building and building.Preview and building.Preview.Aim
    if aim and aim.hit then
        hx, hy, hz, dx, dy, du = aim.hit()
        if hx then return hx, hy, hz, dx, dy, du end
    end
    return nativeHit()
end

-- The aim ray on the plane of the given level. Nil if there is no hit or it is out of reach.
local function rayOnLevel(player, level)
    local hx, hy, hz, dx, dy, du = aimHit()
    if not hx then return nil end
    local x, y = hx, hy
    if du > MIN_UP then
        local t = (level - hz) / du
        x, y = hx + dx * t, hy + dy * t
    end
    if not inReach(player, x, y) then return nil end
    return x, y, dx, dy, du
end

GlassGreenhouse.rayOnLevel = rayOnLevel
GlassGreenhouse.aimHit = aimHit  -- 0.7.3: the wall paint menu picks the wall at the crosshair

-- The same ray at its hit, a little before the surface so a wall face resolves to the tile in front of it.
local function rayOnSurface(player)
    local hx, hy, _, dx, dy = aimHit()
    if not hx then return nil end
    local x, y = hx - dx * 0.05, hy - dy * 0.05
    if not inReach(player, x, y) then return nil end
    return x, y
end

-- Viewpoint UI's build tab places through its build mode, which takes the tile from Preview.Aim.buildPoint: the floor
-- or wall the crosshair hits. Walls, doors and bed borders need just that. A roof needs what the other cursors get
-- here: x, y where the ray meets the level above, on the player's floor (the roof cursor builds one level up). While
-- that build mode runs with our roof cursor, buildPoint answers so; everything else gets Viewpoint UI's own point.
local function installViewpointUIBuild()
    local building = ViewpointUI and ViewpointUI.Building
    local aim = building and building.Preview and building.Preview.Aim
    local mode = building and building.BuildMode
    if not (aim and aim.buildPoint and mode and mode.isActive) or aim.glassGreenhouseWrapped then return end
    aim.glassGreenhouseWrapped = true

    local vanillaBuildPoint = aim.buildPoint
    local last = nil
    function aim.buildPoint(...)
        local player = getPlayer()
        local drag = player and mode.isActive() and getCell():getDrag(player:getPlayerNum())
        if type(drag) == "table" and GlassGreenhouse.isRoofCursor(drag) then
            local z = math.floor(player:getZ())
            local x, y = rayOnLevel(player, z + 1)
            if x then last = { x = x, y = y, z = z } end
            -- no ray: the roof stays where it was instead of dropping to the floor
            if last and last.z == z then return last.x, last.y, last.z, 0, 0, 0 end
            return nil
        end
        last = nil
        return vanillaBuildPoint(...)
    end
end

local function groundSquare(x, y, z)
    local gx, gy = math.floor(x), math.floor(y)
    local square = getCell():getGridSquare(gx, gy, z)
    if square == nil and getWorld():isValidSquare(gx, gy, z) then
        square = getCell():createNewGridSquare(gx, gy, z, true)
    end
    return square
end

-- Isometric No More: its services.snapshot gives the cursor its target, on the player's floor for construction.
local function roofSnapshot(original)
    local last = nil
    return function(player, ...)
        local native = INMNative
        local z = math.floor(player:getZ())
        local x, y, name
        local pad = INMInput and INMInput.padActive and INMInput.padActive() or false
        if native and native.captureConstruction and native.captureConstruction(z + 1, pad) == true then
            x, y, name = native.hitX(), native.hitY(), "Isometric No More, plane above"
            if x ~= x or y ~= y or not inReach(player, x, y) then x, y = nil, nil end
        elseif native and native.pendingHit and native.pendingHit() then
            return nil, true
        else
            x, y = rayOnLevel(player, z + 1)
            name = "Isometric No More, Viewpoint ray"
        end
        diag("%s -> %s, %s (z %d)", tostring(name), tostring(x), tostring(y), z)
        if x then
            local square = groundSquare(x, y, z)
            if square then
                last = { player = player, square = square, x = x, y = y, z = z }
            end
        end
        if last then return last end
        return original(player, ...)
    end
end

-- The game's ground cursors (plough, farming, shovel, scythe, dung, remove plant, walk to): inside the greenhouse
-- the view ray hits the glass first, the cursor lands on the wall or up on the roof and the bed can't be picked.
-- When their target is one of our parts, aim at the player's floor instead, through the glass.
local GROUND = {
    farmingPlot = true, ISFarmingCursorMouse = true, ISShovelGroundCursor = true, ISRemovePlantCursor = true,
    ISPickDungCursor = true, ISScytheGrassCursor = true, ISWalkToCursor = true,
}

local function isPart(object)
    local sprite = object and object.getSpriteName and object:getSpriteName()
    return sprite ~= nil and GlassGreenhouse.refundOf(sprite) ~= nil
end

local function partsOn(square)
    if not square then return false end
    local objs = square:getObjects()
    for i = 0, objs:size() - 1 do
        if isPart(objs:get(i)) then return true end
    end
    return false
end

local function throughGlass(original)
    return function(player, ...)
        local t, pending = original(player, ...)
        if not t or not t.square then return t, pending end
        local z = math.floor(player:getZ())
        local onGlass = isPart(t.object) or (t.square:getZ() > z and partsOn(t.square))
        if not onGlass then return t, pending end
        local native = INMNative
        local pad = INMInput and INMInput.padActive and INMInput.padActive() or false
        if not (native and native.captureConstruction and native.captureConstruction(z, pad) == true) then return t, pending end
        local x, y = native.hitX(), native.hitY()
        if not (finite(x) and finite(y)) or not inReach(player, x, y) then return t, pending end
        local square = groundSquare(x, y, z)
        if not square then return t, pending end
        diag("ground cursor through the glass -> %d, %d", square:getX(), square:getY())
        return { player = player, square = square, x = x, y = y, z = z }
    end
end

local function installIsometricNoMore()
    local controller = INMController
    if not (controller and controller.start) or controller.glassGreenhouseWrapped then return end
    controller.glassGreenhouseWrapped = true

    local vanillaStart = controller.start
    function controller.start(cursor, request, services, ...)
        if type(cursor) == "table" and type(services) == "table" and services.snapshot
                and GlassGreenhouse.isRoofCursor(cursor) then
            local ours = {}
            for key, value in pairs(services) do ours[key] = value end
            ours.snapshot = roofSnapshot(services.snapshot)
            services = ours
            diag("Isometric No More cursor started for the roof")
        elseif type(cursor) == "table" and type(services) == "table" and services.snapshot and GROUND[cursor.Type] then
            local ours = {}
            for key, value in pairs(services) do ours[key] = value end
            ours.snapshot = throughGlass(services.snapshot)
            services = ours
        end
        return vanillaStart(cursor, request, services, ...)
    end
end

-- Viewpoint Placement Fix: reads ViewpointPlacementFix.Target on every tick, and its x, y become the picked tile.
local function installPlacementFix()
    local api = ViewpointPlacementFix
    local target = type(api) == "table" and api.Target
    if not target or api.glassGreenhouseWrapped then return end
    api.glassGreenhouseWrapped = true

    local x, y = nil, nil
    local ours = {}
    function ours.available() return target.available() end
    function ours.refresh()
        local player = getPlayer()
        local drag = player and getCell():getDrag(player:getPlayerNum())
        if type(drag) == "table" and GlassGreenhouse.isOurCursor(drag) then
            -- the mouse hit this replaces only exists with a free cursor; the ray follows the view
            local rayX, rayY
            if GlassGreenhouse.isRoofCursor(drag) then
                rayX, rayY = rayOnLevel(player, math.floor(player:getZ()) + 1)
            else
                rayX, rayY = rayOnSurface(player)
            end
            if rayX then
                x, y = rayX, rayY
                return true
            end
            -- no ray: the cursor stays where it was instead of falling back to the floor
            return x ~= nil
        end
        x, y = nil, nil
        return target.refresh()
    end
    function ours.x() if x then return x end return target.x() end
    function ours.y() if y then return y end return target.y() end
    function ours.z() return target.z and target.z() or nil end
    api.Target = ours
end

-- The aim ray on the player's own floor, looking down through the glass. Nil if it does not look down or is out of reach.
local function rayOnFloor(player, level)
    local hx, hy, hz, dx, dy, du = aimHit()
    if not hx or du > -MIN_UP then return nil end
    local t = (level - hz) / du
    local x, y = hx + dx * t, hy + dy * t
    if not inReach(player, x, y) then return nil end
    return x, y
end

local function partNear(x, y, z)
    for _, d in ipairs({ { 0, 0 }, { -1, 0 }, { 0, -1 }, { 1, 0 }, { 0, 1 } }) do
        if partsOn(getCell():getGridSquare(math.floor(x) + d[1], math.floor(y) + d[2], z)) then return true end
    end
    return false
end

-- Viewpoint 0.1.7 drives the game's build cursors itself: its Java side hands every cursor the aimed tile and point
-- through ViewpointBuild.place(cursor, x, y, z, px, py). For our roof cursor the point becomes where the aim meets
-- the level above the player (the roof is built one level up); for the ground cursors (plough, farming, ...) whose
-- aim lands on the glass, where it meets the player's floor through the glass.
local function installViewpointBuild()
    local build = ViewpointBuild
    if not (type(build) == "table" and build.place) or build.glassGreenhouseWrapped then return end
    build.glassGreenhouseWrapped = true
    local vanillaPlace = build.place
    local last = nil
    function build.place(cursor, x, y, z, px, py, ...)
        local ok, nx, ny, npx, npy, nz = pcall(function()
            if type(cursor) ~= "table" then return nil end
            local player = getSpecificPlayer(cursor.player or 0)
            if not player then return nil end
            local floor = math.floor(player:getZ())
            if GlassGreenhouse.isRoofCursor(cursor) then
                local rx, ry = rayOnLevel(player, floor + 1)
                if rx then last = { x = rx, y = ry, z = floor } end
                if last and last.z == floor then
                    return math.floor(last.x), math.floor(last.y), last.x, last.y, floor
                end
                return nil
            end
            last = nil
            if GROUND[cursor.Type] then
                local _, _, hz = aimHit()
                if hz and hz > floor + 0.05 and partNear(px or x, py or y, math.floor(hz + 0.001)) then
                    local rx, ry = rayOnFloor(player, floor)
                    if rx then
                        diag("ground cursor through the glass -> %d, %d", math.floor(rx), math.floor(ry))
                        return math.floor(rx), math.floor(ry), rx, ry, floor
                    end
                end
            end
            return nil
        end)
        if ok and nx then x, y, px, py, z = nx, ny, npx, npy, nz or z end
        return vanillaPlace(cursor, x, y, z, px, py, ...)
    end

    -- Door previews: Viewpoint draws no pack model for a preview sprite with doorN/doorW, and our doors' flat tile is
    -- empty in 3D, so a door showed no preview at all. Its preview list (shown.ghosts, { sprite, x, y, z, ... } each)
    -- gets our flagless copy instead (glassgreenhouse_ghost_01, bound to the same models; see build_assets.py).
    local GHOST = {}
    for i = 4, 15 do GHOST["glassgreenhouse_01_" .. i] = "glassgreenhouse_ghost_01_" .. (i - 4) end
    for i = 0, 3 do GHOST["glassgreenhouse_door_01_" .. i] = "glassgreenhouse_ghost_01_" .. (12 + i) end
    local ghostSprites = {}
    local ghostSeen = {}
    local ghostLogged = 0
    local function ghostDiag(fmt, ...)
        local line = string.format(fmt, ...)
        if ghostSeen[line] or ghostLogged >= 40 then return end
        ghostSeen[line] = true
        ghostLogged = ghostLogged + 1
        print("[GlassGreenhouse] preview: " .. line)
    end
    local vanillaDone = build.done
    if vanillaDone then
        function build.done(cursor, ...)
            local shown = vanillaDone(cursor, ...)
            local ok, err = pcall(function()
                if type(shown) ~= "table" or type(shown.ghosts) ~= "table" then
                    ghostDiag("done: no ghosts table (%s)", type(shown))
                    return
                end
                if not (type(cursor) == "table" and GlassGreenhouse.isOurCursor(cursor)) then return end
                for _, g in ipairs(shown.ghosts) do
                    local sprite = type(g) == "table" and g[1]
                    -- the build cursor's sprites have no name (Viewpoint itself falls back to the texture's name)
                    local name = sprite and sprite.getName and sprite:getName()
                    if not name and sprite and sprite.getTextureForCurrentFrame then
                        local tex = sprite:getTextureForCurrentFrame(IsoDirections.N)
                        name = tex and tex:getName()
                    end
                    local ghost = name and GHOST[name]
                    if ghost then
                        if ghostSprites[ghost] == nil then ghostSprites[ghost] = getSprite(ghost) or false end
                        local gs = ghostSprites[ghost]
                        if gs then g[1] = gs end
                    end
                end
            end)
            if not ok then ghostDiag("done error: %s", tostring(err)) end
            return shown
        end
    end
end

Events.OnGameStart.Add(function()
    diag("hooks: Viewpoint build %s, view state %s, Isometric No More %s, Placement Fix %s, Viewpoint UI %s",
        tostring(ViewpointBuild ~= nil), tostring(Viewpoint ~= nil and Viewpoint.Addons ~= nil and Viewpoint.Addons.viewState ~= nil),
        tostring(INMController ~= nil), tostring(ViewpointPlacementFix ~= nil), tostring(ViewpointUI ~= nil))
    installViewpointBuild()
    installPlacementFix()
    installViewpointUIBuild()
    installIsometricNoMore()
end)
