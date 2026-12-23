-- TDDUP B42.21 streamlined household command runtime.
-- Replaces the former autonomous Relax system with explicit one-shot spouse tasks.
-- Stable ownership rule: this module owns spouse locomotion only while a household
-- task is active. It never changes Follow/Stay/Guard order and never teleports.

TDDUPHousehold = TDDUPHousehold or {}
TDDUPRelaxation = TDDUPRelaxation or {} -- compatibility namespace; no Relax AI remains.

local H = TDDUPHousehold
H.VERSION = "1.1.13-HF85-curtain-interior-verified"
H.state = H.state or {
    active = false,
    command = nil,
    npc = nil,
    playerNum = 0,
    stage = "idle",
    targets = nil,
    index = 0,
    target = nil,
    pathIssuedTick = -9999,
    startedTick = -9999,
    timedStartedTick = -9999,
    laundryFinishTick = -9999,
    laundryItems = nil,
    laundryWasher = nil,
    lastReason = nil,
    curtainChanged = 0,
    curtainFailures = 0,
    curtainSkipped = 0,
    curtainPass = 0,
    curtainBuilding = nil,
}

-- Media watchers are intentionally independent from household locomotion ownership.
-- After Watch TV / Listen to Radio finds a live broadcast, the spouse can return to
-- the prior Follow/Stay/Guard order while this lightweight watcher only observes the
-- tuned device and powers it off once the program actually ends.
H.mediaWatchers = H.mediaWatchers or {}
H._nextMediaWatchTick = H._nextMediaWatchTick or 0

pcall(require, "TimedActions/ISTimedActionQueue")
pcall(require, "TimedActions/ISBaseTimedAction")
pcall(require, "TimedActions/ISWashYourself")
pcall(require, "TimedActions/ISWashClothing")

local function safe(label, fn, fallback)
    local ok, value = pcall(fn)
    if ok then return value end
    print("[TDDUP Household] guarded error " .. tostring(label) .. ": " .. tostring(value))
    return fallback
end

local function num(value, fallback)
    local n = tonumber(value)
    if n == nil then return fallback or 0 end
    return n
end

local function listSize(list)
    if not list then return 0 end
    if type(list) == "table" then return #list end
    if list.size then return num(safe("list.size", function() return list:size() end, 0), 0) end
    return 0
end

local function listGet(list, index)
    if not list then return nil end
    if type(list) == "table" then return list[index + 1] end
    if list.get then return safe("list.get", function() return list:get(index) end, nil) end
    return nil
end

local function tick()
    if TDDUPCompanionCore and TDDUPCompanionCore.state then
        return num(TDDUPCompanionCore.state.tick, 0)
    end
    H._fallbackTick = num(H._fallbackTick, 0) + 1
    return H._fallbackTick
end

local function coreState()
    return TDDUPCompanionCore and TDDUPCompanionCore.state or nil
end

local function corePrivate()
    return TDDUPCompanionCore and TDDUPCompanionCore.Private or nil
end

local function getNPC()
    local S = coreState()
    return S and S.npc or H.state.npc
end

local function getBrain()
    local S = coreState()
    return S and S.brain or nil
end

local function mdOf(character)
    if not character or not character.getModData then return nil end
    return safe("getModData", function() return character:getModData() end, nil)
end

local function floatingModeSelected()
    if WolfBond and WolfBond.DialogueOptions and type(WolfBond.DialogueOptions.getDisplayMode) == "function" then
        local mode = safe("DialogueOptions.getDisplayMode", function()
            return WolfBond.DialogueOptions.getDisplayMode()
        end, nil)
        if mode ~= nil then
            mode = string.lower(tostring(mode))
            return mode == "floating" or mode == "float" or mode == "overhead" or mode == "say"
        end
    end

    local sv = SandboxVars
    if type(sv) == "table" then
        local ids = { "TDDUP", "MarriageCompanion", "TDDUPMarriageCompanion", "WolfBond" }
        for i = 1, #ids do
            local t = sv[ids[i]]
            if type(t) == "table" and t.DialogueDisplayMode ~= nil then
                local value = t.DialogueDisplayMode
                if tonumber(value) == 1 then return true end
                local text = string.lower(tostring(value))
                if text == "floating" or text == "float" or text == "overhead" or text == "say" then
                    return true
                end
                return false
            end
        end
    end
    return false
end

local function floatingSayFallback(character, text, reason)
    if not floatingModeSelected() or not character then
        return false
    end

    local active = nil
    if getPlayer then
        active = safe("getPlayer.active", function() return getPlayer() end, nil)
    end

    -- v1.1.14: never native-Say an inactive spouse. B42 visually re-homes that
    -- bubble to player 0. If the router exists, ask its anchored overhead helper
    -- to preserve the real speaker body instead.
    if active and character ~= active then
        local PD = WolfBond and WolfBond.PairedDialogue or nil
        if PD and type(PD.addFloatingText) == "function" then
            local role = nil
            if type(PD.resolveRoleForCharacter) == "function" then
                role = safe("PairedDialogue.resolveRoleForCharacter.fallback", function()
                    return PD.resolveRoleForCharacter(character, nil)
                end, nil)
            end
            local anchored = safe("PairedDialogue.addFloatingText.fallback", function()
                local ok, why = PD.addFloatingText(character, tostring(text), role, { forceFloating = true })
                return { ok = ok, why = why }
            end, nil)
            if anchored and anchored.ok ~= false then
                print("[TDDUP FloatSurface v1.1.14] fallbackAnchored source=household.command reason="
                    .. tostring(reason) .. " role=" .. tostring(role))
                return true
            end
        end
        print("[TDDUP FloatSurface v1.1.14] inactiveSayBlocked source=household.command reason="
            .. tostring(reason))
        return false
    end

    if not character.Say then return false end
    return safe("Say.floating-active-only-fallback", function()
        character:Say(tostring(text))
        print("[TDDUP FloatSurface v1.1.14] fallbackActiveSay source=household.command reason="
            .. tostring(reason))
        return true
    end, false) == true
end

local function ensureDialogueRouter(reason)
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    if PD and type(PD.say) == "function" then return PD, "already_loaded" end

    if type(_G.WolfBondEnsureDialogueRouter) == "function" then
        safe("dialogue bootstrap", function()
            _G.WolfBondEnsureDialogueRouter(reason or "household")
        end, nil)
    else
        safe("require DialogueOptions", function() require "WolfBond/WolfBond_DialogueOptions" end, nil)
        safe("require PairedDialogue", function() require "WolfBond/WolfBond_PairedDialogue" end, nil)
    end

    PD = WolfBond and WolfBond.PairedDialogue or nil
    if PD and type(PD.say) == "function" then return PD, "loaded" end
    return nil, "unavailable"
end

local function say(character, line)
    if not character or not line or tostring(line) == "" then return false end
    local PD, routerWhy = ensureDialogueRouter("household.command")
    if PD and type(PD.say) == "function" then
        local role = nil
        if type(PD.resolveRoleForCharacter) == "function" then
            role = safe("PairedDialogue.resolveRoleForCharacter", function()
                return PD.resolveRoleForCharacter(character, nil)
            end, nil)
        end
        local routed = safe("PairedDialogue.say", function()
            local ok, why = PD.say(character, tostring(line), role, {
                immediate = true,
                source = "household.command",
                priority = 90,
            })
            return { ok = ok, why = why }
        end, nil)
        if routed then
            return routed.ok ~= false
        end
        -- Portrait/subtitle remain fail-closed.  Native Say is restored only
        -- when Floating is the user's selected surface.
        if floatingSayFallback(character, line, "router_rejected") then return true end
        return false
    end

    print("[TDDUP Household " .. tostring(H.VERSION) .. "] dialogue router unavailable reason=" .. tostring(routerWhy))
    -- Native Say is allowed only when Floating is intentionally selected.
    return floatingSayFallback(character, line, "router_unavailable")
end

local function squareOf(object)
    if not object then return nil end
    if object.getCurrentSquare then
        local sq = safe("getCurrentSquare", function() return object:getCurrentSquare() end, nil)
        if sq then return sq end
    end
    if object.getSquare then
        return safe("getSquare", function() return object:getSquare() end, nil)
    end
    return nil
end

local function squareXYZ(square)
    if not square then return nil, nil, nil end
    local x = square.getX and safe("square.getX", function() return square:getX() end, nil) or nil
    local y = square.getY and safe("square.getY", function() return square:getY() end, nil) or nil
    local z = square.getZ and safe("square.getZ", function() return square:getZ() end, nil) or nil
    return num(x, 0), num(y, 0), num(z, 0)
end

local function buildingOfSquare(square)
    if not square then return nil end
    if square.getBuilding then return safe("square.getBuilding", function() return square:getBuilding() end, nil) end
    if square.getRoom then
        local room = safe("square.getRoom", function() return square:getRoom() end, nil)
        if room and room.getBuilding then
            return safe("room.getBuilding", function() return room:getBuilding() end, nil)
        end
    end
    return nil
end

local function distanceToSquare(character, square)
    if not character or not square then return 99999 end
    local x, y, z = squareXYZ(square)
    local dx = num(character:getX(), 0) - x
    local dy = num(character:getY(), 0) - y
    local dz = (num(character:getZ(), 0) - z) * 6
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function descriptor(object)
    if not object then return "" end
    local parts = {}
    for _, method in ipairs({ "getName", "getObjectName", "getType" }) do
        if object[method] then
            local v = safe("descriptor." .. method, function() return object[method](object) end, nil)
            if v then parts[#parts + 1] = tostring(v) end
        end
    end
    if object.getSprite then
        local sprite = safe("object.getSprite", function() return object:getSprite() end, nil)
        if sprite then
            if sprite.getName then
                local name = safe("sprite.getName", function() return sprite:getName() end, nil)
                if name then parts[#parts + 1] = tostring(name) end
            end
            if sprite.getProperties then
                local props = safe("sprite.getProperties", function() return sprite:getProperties() end, nil)
                if props and props.Val then
                    for _, key in ipairs({ "CustomName", "GroupName" }) do
                        local v = safe("props.Val." .. key, function() return props:Val(key) end, nil)
                        if v then parts[#parts + 1] = tostring(v) end
                    end
                end
            end
        end
    end
    return string.lower(table.concat(parts, " "))
end

local function contains(text, tokens)
    text = string.lower(tostring(text or ""))
    for _, token in ipairs(tokens or {}) do
        if string.find(text, string.lower(tostring(token)), 1, true) then return true end
    end
    return false
end

local function isInstance(object, className)
    if not object or not instanceof then return false end
    return safe("instanceof." .. tostring(className), function()
        return instanceof(object, className)
    end, false) == true
end

local function getCellSquare(x, y, z)
    if not getCell then return nil end
    local cell = getCell()
    if not cell or not cell.getGridSquare then return nil end
    return safe("cell.getGridSquare", function()
        return cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z))
    end, nil)
end

-- Restored from the last known-good Relax FullAPI scanner.
-- Boundary objects (doors/windows/curtains) may live on the outside square,
-- so a square counts as part of the home if it belongs to the building OR
-- touches a cardinal neighbor that belongs to it.
local function squareTouchesBuilding(square, building)
    if not square or not building then return false end
    if buildingOfSquare(square) == building then return true end
    local x, y, z = squareXYZ(square)
    for _, d in ipairs({ {0,-1}, {1,0}, {0,1}, {-1,0} }) do
        local other = getCellSquare(x + d[1], y + d[2], z)
        if other and buildingOfSquare(other) == building then return true end
    end
    return false
end

local function buildingSquares(building)
    local out, seen = {}, {}
    if not building then return out end
    local rooms = building.rooms
    if not rooms and building.getRooms then
        rooms = safe("building.getRooms", function() return building:getRooms() end, nil)
    end
    for r = 0, listSize(rooms) - 1 do
        local room = listGet(rooms, r)
        local squares = room and room.getSquares
            and safe("room.getSquares", function() return room:getSquares() end, nil)
            or (room and room.squares or nil)
        for i = 0, listSize(squares) - 1 do
            local sq = listGet(squares, i)
            if sq and not seen[sq] then
                seen[sq] = true
                out[#out + 1] = sq
            end
        end
    end
    return out
end

local function objectListsOnSquare(square)
    local lists = {}
    if not square then return lists end
    if square.getObjects then lists[#lists + 1] = safe("square.getObjects", function() return square:getObjects() end, nil) end
    if square.getSpecialObjects then lists[#lists + 1] = safe("square.getSpecialObjects", function() return square:getSpecialObjects() end, nil) end
    if square.getWorldObjects then lists[#lists + 1] = safe("square.getWorldObjects", function() return square:getWorldObjects() end, nil) end
    return lists
end

local function buildingObjects(building)
    -- v1.1.4: use the proven Relax-era radius scan rather than IsoBuilding.rooms.
    -- In B42.21 the room-square lists can be incomplete/empty for loaded buildings,
    -- which is exactly why v1.1.2 reported windows=0 and doors=0 in a real house.
    local out, seen = {}, {}
    local npc = getNPC()
    local baseSquare = squareOf(npc)
    if not building or not baseSquare then return out end

    local bx, by, bz = squareXYZ(baseSquare)
    local radius = 18
    local scannedSquares = 0

    local function addObject(object)
        if not object or seen[object] then return end
        seen[object] = true
        out[#out + 1] = object

        -- Keep the window->curtain bridge as a redundant source, but do not rely on it.
        if object.HasCurtains then
            local curtain = safe("relaxscan.window.HasCurtains", function()
                return object:HasCurtains()
            end, nil)
            if curtain and curtain ~= true and curtain ~= false and not seen[curtain] then
                addObject(curtain)
            end
        end
    end

    local function inspectList(list)
        for i = 0, listSize(list) - 1 do
            addObject(listGet(list, i))
        end
    end

    -- This is the same core enumeration strategy used by the working Relax FullAPI:
    -- scan loaded squares around the spouse and keep squares belonging to, or touching,
    -- the current building.  getObjects/getSpecialObjects/getWorldObjects are authoritative.
    for dx = -radius, radius do
        for dy = -radius, radius do
            local square = getCellSquare(bx + dx, by + dy, bz)
            if square and squareTouchesBuilding(square, building) then
                scannedSquares = scannedSquares + 1
                if square.getObjects then
                    inspectList(safe("relaxscan.square.getObjects", function()
                        return square:getObjects()
                    end, nil))
                end
                if square.getSpecialObjects then
                    inspectList(safe("relaxscan.square.getSpecialObjects", function()
                        return square:getSpecialObjects()
                    end, nil))
                end
                if square.getWorldObjects then
                    inspectList(safe("relaxscan.square.getWorldObjects", function()
                        return square:getWorldObjects()
                    end, nil))
                end

                -- Relax's B42.21 path retained only the stable no-argument accessor.
                -- Do not call getWindow(true/false); those overloads are obsolete in Lua.
                if square.getWindow then
                    addObject(safe("relaxscan.square.getWindow", function()
                        return square:getWindow()
                    end, nil))
                end
            end
        end
    end

    print("[TDDUP Household " .. tostring(H.VERSION) .. "] relax-scan squares="
        .. tostring(scannedSquares) .. " objects=" .. tostring(#out))
    return out
end

local function approachSquare(npc, object, building)
    local osq = squareOf(object)
    if not osq then return nil end
    local x, y, z = squareXYZ(osq)
    local candidates = {}
    if object.getIndoorSquare then
        candidates[#candidates + 1] = safe("object.getIndoorSquare", function() return object:getIndoorSquare() end, nil)
    end
    if object.getInsideSquare then
        candidates[#candidates + 1] = safe("object.getInsideSquare", function() return object:getInsideSquare() end, nil)
    end
    candidates[#candidates + 1] = osq
    for _, d in ipairs({
        {0,-1},{1,0},{0,1},{-1,0},{1,-1},{1,1},{-1,1},{-1,-1}
    }) do
        candidates[#candidates + 1] = getCellSquare(x + d[1], y + d[2], z)
    end
    local best, bestD = nil, 99999
    for _, sq in ipairs(candidates) do
        if sq then
            local b = buildingOfSquare(sq)
            local sameBuilding = (not building) or b == building
            local free = true
            if sq.isFree then
                local v = safe("square.isFree", function() return sq:isFree(false) end, nil)
                if v == false and sq.isNotBlocked then
                    v = safe("square.isNotBlocked", function() return sq:isNotBlocked(false) end, false)
                end
                if v == false then free = false end
            end
            if sameBuilding and free then
                local d = distanceToSquare(npc, sq)
                if d < bestD then best, bestD = sq, d end
            end
        end
    end
    return best or osq
end

-- HF85: a window object can be registered on the *outside* tile.  Curtain
-- commands must never fall back to that square or use an arbitrary diagonal
-- beside the window.  Only enter real room squares belonging to this building.
local function indoorCurtainSquare(npc, object, curtain, window, building)
    if not building then return nil end
    local origins = { window, curtain, object }
    local candidates, seen = {}, {}
    local function push(sq, source)
        if sq and not seen[sq] then
            seen[sq] = true
            candidates[#candidates + 1] = { square = sq, source = source }
        end
    end
    for i = 1, 3 do
        local origin = origins[i]
        if origin then
            if origin.getIndoorSquare then
                push(safe("curtain.getIndoorSquare", function() return origin:getIndoorSquare() end, nil), "inside")
            end
            if origin.getInsideSquare then
                push(safe("curtain.getInsideSquare", function() return origin:getInsideSquare() end, nil), "inside")
            end
            if origin.getOppositeSquare then
                push(safe("curtain.getOppositeSquare", function() return origin:getOppositeSquare() end, nil), "opposite")
            end
            local osq = squareOf(origin)
            push(osq, "object")
            if osq then
                local x, y, z = squareXYZ(osq)
                for _, d in ipairs({{0,-1},{1,0},{0,1},{-1,0}}) do
                    push(getCellSquare(x + d[1], y + d[2], z), "cardinal")
                end
            end
        end
    end
    local best, bestCost = nil, math.huge
    for _, candidate in ipairs(candidates) do
        local sq = candidate.square
        local room = sq.getRoom and safe("curtain.square.getRoom", function() return sq:getRoom() end, nil)
        local outdoor = sq.isOutside and safe("curtain.square.isOutside", function() return sq:isOutside() end, nil)
        if room ~= nil and outdoor ~= true and buildingOfSquare(sq) == building then
            local free = true
            if sq.isFree then
                local value = safe("curtain.square.isFree", function() return sq:isFree(false) end, nil)
                if value == false and sq.isNotBlocked then
                    value = safe("curtain.square.isNotBlocked", function() return sq:isNotBlocked(false) end, nil)
                end
                if value == false then free = false end
            end
            if free then
                local cost = distanceToSquare(npc, sq)
                if candidate.source == "inside" then cost = cost - 0.15 end
                if cost < bestCost then best, bestCost = sq, cost end
            end
        end
    end
    return best
end

local function syncObject(object)
    if not object then return end
    if object.transmitModData then safe("object.transmitModData", function() object:transmitModData() end, nil) end
    if object.transmitUpdatedSpriteToServer then
        safe("object.transmitUpdatedSpriteToServer", function() object:transmitUpdatedSpriteToServer() end, nil)
    end
end

local function isDoor(object)
    -- Use the proven Relax-era classifier.  In B42.21 many curtain/window-like
    -- special objects also expose door-ish methods, so a broad isDoor()/ToggleDoor
    -- test can select the wrong barrier and make the Close Doors command look erratic.
    if not object or object.ToggleDoor == nil then return false end
    local desc = descriptor(object)
    if contains(desc, { "curtain", "window" }) then return false end
    if isInstance(object, "IsoDoor") then return true end
    return contains(desc, { "isodoor", "door", "garage" })
end

local function isWindow(object)
    if not object then return false end
    if isInstance(object, "IsoWindow") then return true end
    if object.isWindow and safe("object.isWindow", function() return object:isWindow() end, false) == true then return true end
    return object.ToggleWindow ~= nil and contains(descriptor(object), { "window" })
end

local function objectOpen(object)
    if not object then return nil end
    for _, method in ipairs({ "IsOpen", "isOpen", "getOpen" }) do
        if object[method] then
            local v = safe("object." .. method, function() return object[method](object) end, nil)
            if v ~= nil then return v == true end
        end
    end
    return nil
end

local function resolveCurtainObject(object)
    if not object then return nil end
    if isInstance(object, "IsoCurtain") then return object end

    -- IsoWindow:HasCurtains() returns IsoCurtain in B42.20/42.21.
    if object.HasCurtains then
        local curtain = safe("window.HasCurtains", function() return object:HasCurtains() end, nil)
        if curtain and curtain ~= true and curtain ~= false then return curtain end
    end

    -- Compatibility fallbacks copied from the proven Relax classifier.
    -- In the old runtime IsoCurtain was reliably found as a ToggleDoor object whose
    -- descriptor contains curtain/drape, even when HasCurtains() was unavailable.
    if object.isCurtainOpen and object.ToggleDoor then return object end
    if object.ToggleDoor and contains(descriptor(object), { "isocurtain", "curtain", "drape" }) then
        return object
    end
    return nil
end

local function resolveCurtainWindow(object)
    if not object then return nil end
    if isInstance(object, "IsoWindow") or object.HasCurtains then
        local curtain = resolveCurtainObject(object)
        if curtain then return object end
    end

    local curtain = resolveCurtainObject(object)
    if curtain and curtain.getObjectAttachedTo then
        local attached = safe("curtain.getObjectAttachedTo", function() return curtain:getObjectAttachedTo() end, nil)
        if attached and (isInstance(attached, "IsoWindow") or attached.HasCurtains) then return attached end
    end
    return nil
end

local function curtainState(object)
    local curtain = resolveCurtainObject(object)
    if not curtain then return nil end
    if curtain.isCurtainOpen then
        local v = safe("curtain.isCurtainOpen", function() return curtain:isCurtainOpen() end, nil)
        if v ~= nil then return v == true end
    end
    if curtain.IsOpen then
        local v = safe("curtain.IsOpen", function() return curtain:IsOpen() end, nil)
        if v ~= nil then return v == true end
    end
    return nil
end

local function setCurtain(object, npc, desiredOpen)
    local curtain = resolveCurtainObject(object)
    if not curtain then return false end
    local before = curtainState(curtain)
    if before == nil or before == desiredOpen then return before ~= nil end

    local changed = false
    local window = resolveCurtainWindow(object)

    -- Prefer the vanilla IsoWindow curtain interaction.  It owns the attached
    -- IsoCurtain relationship and is safer than pretending the curtain is a door.
    if window and window.openCloseCurtain then
        changed = safe("window.openCloseCurtain", function()
            window:openCloseCurtain(npc)
            return true
        end, false) == true
    end
    -- B42.22.2 can accept the window call without actually toggling the
    -- attached curtain.  Retry on the curtain itself *only* if state is still
    -- wrong; otherwise we would accidentally toggle it straight back open.
    if curtainState(curtain) ~= desiredOpen and curtain.ToggleDoor then
        changed = safe("curtain.ToggleDoor", function() curtain:ToggleDoor(npc); return true end, false) == true or changed
    end

    if changed then
        syncObject(curtain)
        if window then syncObject(window) end
    end
    return curtainState(curtain) == desiredOpen
end

local function closeDoor(object, npc)
    if not isDoor(object) or objectOpen(object) ~= true then return false end
    if object.ToggleDoor then
        local ok = safe("door.ToggleDoor", function() object:ToggleDoor(npc); return true end, false) == true
        if ok then syncObject(object) end
        return ok and objectOpen(object) ~= true
    end
    return false
end

-- Relax-era door interaction cadence: approach, face the exact door, perform a
-- short domestic action, then toggle once.  This keeps door closure visually tied
-- to the spouse instead of snapping doors shut the instant an approach square is hit.
TDDUPHouseholdDoorAction = TDDUPHouseholdDoorAction
    or (ISBaseTimedAction and ISBaseTimedAction:derive("TDDUPHouseholdDoorAction") or nil)

if TDDUPHouseholdDoorAction then
    function TDDUPHouseholdDoorAction:isValid()
        if not self.character or not self.door then return false end
        -- If another actor/pathing system already closed it, treat the action as
        -- harmlessly obsolete rather than toggling it back open.
        return isDoor(self.door) and objectOpen(self.door) == true
    end

    function TDDUPHouseholdDoorAction:waitToStart()
        if self.character.faceThisObject then
            safe("doorAction.face.wait", function() self.character:faceThisObject(self.door) end, nil)
        end
        if self.character.shouldBeTurning then
            return safe("doorAction.shouldBeTurning", function()
                return self.character:shouldBeTurning()
            end, false) == true
        end
        return false
    end

    function TDDUPHouseholdDoorAction:start()
        if self.setActionAnim then
            safe("doorAction.setActionAnim", function() self:setActionAnim("Loot") end, nil)
        end
        if self.character.faceThisObject then
            safe("doorAction.face.start", function() self.character:faceThisObject(self.door) end, nil)
        end
    end

    function TDDUPHouseholdDoorAction:update()
        if self.character.faceThisObject then
            safe("doorAction.face.update", function() self.character:faceThisObject(self.door) end, nil)
        end
    end

    function TDDUPHouseholdDoorAction:perform()
        local before = objectOpen(self.door)
        local closed = before ~= true or closeDoor(self.door, self.character)
        H.state.lastDoorInteractionOK = closed == true
        print("[TDDUP Household " .. tostring(H.VERSION) .. "] door interaction"
            .. " before=" .. tostring(before)
            .. " after=" .. tostring(objectOpen(self.door))
            .. " ok=" .. tostring(closed == true)
            .. " descriptor=" .. tostring(descriptor(self.door)))
        ISBaseTimedAction.perform(self)
    end

    function TDDUPHouseholdDoorAction:stop()
        H.state.lastDoorInteractionOK = false
        ISBaseTimedAction.stop(self)
    end

    function TDDUPHouseholdDoorAction:new(character, door)
        local o = ISBaseTimedAction.new(self, character)
        o.character = character
        o.door = door
        o.maxTime = 45
        o.stopOnWalk = true
        o.stopOnRun = true
        o.stopOnAim = false
        o.forceProgressBar = true
        return o
    end
end

local function queueDoorClose(entry, npc)
    if not entry or not entry.object or not npc then return false end
    if objectOpen(entry.object) ~= true then
        H.state.lastDoorInteractionOK = true
        return true
    end

    if TDDUPHouseholdDoorAction and ISTimedActionQueue and ISTimedActionQueue.add then
        local action = TDDUPHouseholdDoorAction:new(npc, entry.object)
        if action then
            H.state.lastDoorInteractionOK = nil
            safe("doorAction.queue", function() ISTimedActionQueue.add(action) end, nil)
            H.state.stage = "timed_door"
            H.state.timedStartedTick = tick()
            print("[TDDUP Household " .. tostring(H.VERSION) .. "] queued door"
                .. " descriptor=" .. tostring(descriptor(entry.object))
                .. " target=" .. tostring(entry.x) .. "," .. tostring(entry.y) .. "," .. tostring(entry.z))
            return true
        end
    end

    H.state.lastDoorInteractionOK = closeDoor(entry.object, npc)
    return H.state.lastDoorInteractionOK == true
end

local function closeWindow(object, npc)
    if not isWindow(object) or objectOpen(object) ~= true then return false end
    if object.ToggleWindow then
        local ok = safe("window.ToggleWindow", function() object:ToggleWindow(npc); return true end, false) == true
        if ok then syncObject(object) end
        return ok and objectOpen(object) ~= true
    end
    return false
end

local function deviceData(object)
    if not object or not object.getDeviceData then return nil end
    return safe("device.getDeviceData", function() return object:getDeviceData() end, nil)
end

local function deviceIsTV(object)
    local data = deviceData(object)
    if not data then return false end
    if data.getIsTelevision then
        local v = safe("device.getIsTelevision", function() return data:getIsTelevision() end, nil)
        if v ~= nil then return v == true end
    end
    return contains(descriptor(object), { "television", " tv ", "tv_" })
end

local function devicePower(object)
    local data = deviceData(object)
    if not data or not data.getIsTurnedOn then return nil end
    local v = safe("device.getIsTurnedOn", function() return data:getIsTurnedOn() end, nil)
    if v == nil then return nil end
    return v == true
end

local function setDevicePower(object, desired)
    local data = deviceData(object)
    if not data then return false, "device_data_missing" end
    if desired == true and data.canBePoweredHere then
        local powered = safe("device.canBePoweredHere", function() return data:canBePoweredHere() end, nil)
        if powered == false then return false, "device_unpowered" end
    end
    if data.setIsTurnedOn then
        safe("device.setIsTurnedOn", function() data:setIsTurnedOn(desired == true) end, nil)
    end
    local after = devicePower(object)
    if after ~= desired and data.setTurnedOnRaw then
        safe("device.setTurnedOnRaw", function() data:setTurnedOnRaw(desired == true) end, nil)
        after = devicePower(object)
    end
    if data.TriggerPlayerListening then
        safe("device.TriggerPlayerListening", function() data:TriggerPlayerListening(desired == true) end, nil)
    end
    if data.updateSimple then safe("device.updateSimple", function() data:updateSimple() end, nil) end
    syncObject(object)
    return after == desired, after == desired and "ok" or "power_verify_failed"
end

local function isLightSwitch(object)
    if not object then return false end
    if isInstance(object, "IsoLightSwitch") then return true end
    local desc = descriptor(object)
    return object.switchLight ~= nil
        and object.isActivated ~= nil
        and contains(desc, { "isolightswitch", "light switch", "lightswitch" })
end

local function lightState(object)
    if not isLightSwitch(object) then return nil end
    if object.isActivated then
        local value = safe("light.isActivated", function() return object:isActivated() end, nil)
        if value ~= nil then return value == true end
    end
    local value = safe("light.activated", function() return object.activated end, nil)
    if value ~= nil then return value == true end
    return nil
end

local function setLightState(object, desired)
    if not isLightSwitch(object) then return false end
    desired = desired == true
    local before = lightState(object)
    if before == desired then return true end

    local changed = false
    if object.switchLight then
        changed = safe("light.switchLight", function()
            object:switchLight(desired)
            return true
        end, false) == true
    elseif object.setActive then
        changed = safe("light.setActive", function()
            object:setActive(desired)
            return true
        end, false) == true
    elseif object.setActivated then
        changed = safe("light.setActivated", function()
            object:setActivated(desired)
            return true
        end, false) == true
    end

    syncObject(object)
    local after = lightState(object)
    print("[TDDUP Household " .. tostring(H.VERSION) .. "] light interaction"
        .. " before=" .. tostring(before)
        .. " after=" .. tostring(after)
        .. " desired=" .. tostring(desired)
        .. " ok=" .. tostring(changed and after == desired)
        .. " descriptor=" .. tostring(descriptor(object)))
    return changed and after == desired
end

local function radioChannels(data, wantTV)
    local out = {}
    local radio = getZomboidRadio and safe("getZomboidRadio", function() return getZomboidRadio() end, nil) or nil
    local manager = radio and radio.getScriptManager
        and safe("radio.getScriptManager", function() return radio:getScriptManager() end, nil) or nil
    local channels = manager and manager.getChannelsList
        and safe("radio.getChannelsList", function() return manager:getChannelsList() end, nil) or nil
    if not channels then return out end
    local minF = data and data.getMinChannelRange
        and num(safe("device.getMinChannelRange", function() return data:getMinChannelRange() end, -2147483648), -2147483648)
        or -2147483648
    local maxF = data and data.getMaxChannelRange
        and num(safe("device.getMaxChannelRange", function() return data:getMaxChannelRange() end, 2147483647), 2147483647)
        or 2147483647
    local current = data and data.getChannel
        and num(safe("device.getChannel", function() return data:getChannel() end, -1), -1) or -1
    local seen = {}
    for i = 0, listSize(channels) - 1 do
        local ch = listGet(channels, i)
        local isTV = ch and ch.IsTv and safe("channel.IsTv", function() return ch:IsTv() end, false) == true
        local f = ch and ch.GetFrequency
            and math.floor(num(safe("channel.GetFrequency", function() return ch:GetFrequency() end, -1), -1)) or -1
        if isTV == (wantTV == true) and f >= minF and f <= maxF and not seen[f] then
            seen[f] = true
            local name = ch.GetName and safe("channel.GetName", function() return ch:GetName() end, nil) or nil
            local broadcast = ch.getAiringBroadcast
                and safe("channel.getAiringBroadcast", function() return ch:getAiringBroadcast() end, nil) or nil
            out[#out + 1] = {
                channel = ch,
                frequency = f,
                name = tostring(name or ((wantTV and "TV " or "Radio ") .. tostring(f))),
                current = f == current,
                broadcast = broadcast,
            }
        end
    end
    table.sort(out, function(a, b)
        if a.current ~= b.current then return a.current == true end
        local ad = math.abs(a.frequency - current)
        local bd = math.abs(b.frequency - current)
        if ad ~= bd then return ad < bd end
        return a.frequency < b.frequency
    end)
    return out
end

local function tune(object, entry)
    local data = deviceData(object)
    if not data or not data.setChannel or not entry then return false end
    local ok = safe("device.setChannel", function()
        data:setChannel(math.floor(num(entry.frequency, 0)), true)
        return true
    end, false) == true
    if data.updateSimple then safe("device.updateSimple.afterTune", function() data:updateSimple() end, nil) end
    syncObject(object)
    if not ok then return false end
    if data.getChannel then
        local actual = num(safe("device.getChannel.verify", function() return data:getChannel() end, -1), -1)
        return actual == math.floor(num(entry.frequency, -2))
    end
    return true
end

local function parseRadioMemory(md)
    local map = {}
    local raw = md and md.TDDUPRelaxationActiveRadioFrequencies or nil
    if type(raw) == "table" then
        for k, v in pairs(raw) do map[tonumber(k) or k] = tostring(v or "") end
    elseif type(raw) == "string" then
        for token in string.gmatch(raw, "[^|]+") do
            local f, name = string.match(token, "^(%-?%d+)%=(.*)$")
            if f then map[tonumber(f)] = tostring(name or "") end
        end
    end
    return map
end

local function parseTestedRadio(md)
    local tested = {}
    local raw = md and md.TDDUPRelaxationTestedRadioFrequencies or nil
    if type(raw) == "table" then
        for k, v in pairs(raw) do
            if v == true then tested[tonumber(k) or k] = true
            elseif tonumber(v) then tested[tonumber(v)] = true end
        end
    elseif type(raw) == "string" then
        for f in string.gmatch(raw, "[^|]+") do
            local n = tonumber(f)
            if n then tested[n] = true end
        end
    end
    return tested
end

local function serializeRadioMap(map)
    local keys = {}
    for f, _ in pairs(map or {}) do if tonumber(f) then keys[#keys + 1] = tonumber(f) end end
    table.sort(keys)
    local out = {}
    for _, f in ipairs(keys) do out[#out + 1] = tostring(f) .. "=" .. tostring(map[f] or "") end
    return table.concat(out, "|")
end

local function serializeTested(map)
    local keys = {}
    for f, v in pairs(map or {}) do if v == true and tonumber(f) then keys[#keys + 1] = tonumber(f) end end
    table.sort(keys)
    local out = {}
    for _, f in ipairs(keys) do out[#out + 1] = tostring(f) end
    return table.concat(out, "|")
end

local function rememberRadio(npc, entry, live)
    local md = mdOf(npc)
    if not md or not entry then return end
    local known = parseRadioMemory(md)
    local tested = parseTestedRadio(md)
    tested[entry.frequency] = true
    if live == true then
        known[entry.frequency] = entry.name
        md.TDDUPRelaxationLastRadioFrequency = entry.frequency
        md.TDDUPRelaxationLastRadioName = entry.name
    end
    md.TDDUPRelaxationActiveRadioFrequencies = serializeRadioMap(known)
    md.TDDUPRelaxationTestedRadioFrequencies = serializeTested(tested)
end

local function addRadioPreset(data, entry)
    if not data or not data.getDevicePresets or not entry then return end
    local presets = safe("device.getDevicePresets", function() return data:getDevicePresets() end, nil)
    if not presets or not presets.addPreset then return end
    local exists = false
    if presets.getPresets then
        local list = safe("presets.getPresets", function() return presets:getPresets() end, nil)
        for i = 0, listSize(list) - 1 do
            local p = listGet(list, i)
            local freq = nil
            if presets.getPresetFreq then
                freq = safe("presets.getPresetFreq", function() return presets:getPresetFreq(i) end, nil)
            elseif p and p.getFrequency then
                freq = safe("preset.getFrequency", function() return p:getFrequency() end, nil)
            end
            if num(freq, -1) == entry.frequency then exists = true break end
        end
    end
    if exists then return end
    local max = presets.getMaxPresets and num(safe("presets.getMaxPresets", function() return presets:getMaxPresets() end, 0), 0) or 0
    local currentCount = presets.getPresets and listSize(safe("presets.getPresets.count", function() return presets:getPresets() end, nil)) or 0
    if max <= 0 or currentCount < max then
        safe("presets.addPreset", function() presets:addPreset(entry.name, entry.frequency) end, nil)
    end
end

local function radioEntryLive(object, entry)
    local data = deviceData(object)
    if not data or not entry then return false end
    if entry.channel and entry.channel.getAiringBroadcast then
        local broadcast = safe("radio.getAiringBroadcast", function() return entry.channel:getAiringBroadcast() end, nil)
        if broadcast ~= nil then return true end
    end
    if data.updateSimple then safe("radio.updateSimple", function() data:updateSimple() end, nil) end
    if data.isReceivingSignal then
        return safe("radio.isReceivingSignal", function() return data:isReceivingSignal() end, false) == true
    end
    return false
end


local function clearMediaWatcher(object)
    if not object then return end
    for i = #H.mediaWatchers, 1, -1 do
        local watcher = H.mediaWatchers[i]
        if watcher and watcher.object == object then
            table.remove(H.mediaWatchers, i)
        end
    end
end

local function registerMediaWatcher(object, entry, kind)
    if not object or not entry then return false end
    clearMediaWatcher(object)
    H.mediaWatchers[#H.mediaWatchers + 1] = {
        object = object,
        channel = entry.channel,
        frequency = math.floor(num(entry.frequency, -1)),
        name = tostring(entry.name or kind or "media"),
        kind = tostring(kind or "media"),
        missingSinceTick = nil,
        startedTick = tick(),
        -- Avoid a station that happens to be at the final seconds of a broadcast
        -- looking like an immediate false-positive.  After this grace, require the
        -- normal 180-tick inactive confirmation before powering down.
        earliestAutoOffTick = tick() + 300,
    }
    print("[TDDUP Household " .. tostring(H.VERSION) .. "] media watcher armed kind="
        .. tostring(kind)
        .. " channel=" .. tostring(entry.name)
        .. " frequency=" .. tostring(entry.frequency))
    return true
end

local function mediaWatcherLive(watcher)
    if not watcher or not watcher.object then return false, "missing_object" end
    if devicePower(watcher.object) ~= true then return false, "already_off" end

    local data = deviceData(watcher.object)
    if not data then return false, "device_data_missing" end

    -- If the player manually retunes the device after the spouse starts listening,
    -- relinquish ownership instead of later shutting down the player's new station.
    if data.getChannel and num(watcher.frequency, -1) >= 0 then
        local current = num(safe("mediawatch.getChannel", function() return data:getChannel() end, -9999), -9999)
        if current ~= num(watcher.frequency, -1) then
            return false, "retuned"
        end
    end

    if watcher.channel and watcher.channel.getAiringBroadcast then
        local broadcast = safe("mediawatch.getAiringBroadcast", function()
            return watcher.channel:getAiringBroadcast()
        end, nil)
        if broadcast ~= nil then return true, "broadcast" end
        return false, "broadcast_ended"
    end

    if data.isReceivingSignal then
        local receiving = safe("mediawatch.isReceivingSignal", function()
            return data:isReceivingSignal()
        end, false) == true
        if receiving then return true, "signal" end
    end
    return false, "no_signal"
end

local function updateMediaWatchers()
    if tick() < num(H._nextMediaWatchTick, 0) then return end
    H._nextMediaWatchTick = tick() + 60

    for i = #H.mediaWatchers, 1, -1 do
        local watcher = H.mediaWatchers[i]
        local live, why = mediaWatcherLive(watcher)
        if live == true then
            watcher.missingSinceTick = nil
        elseif why == "already_off" or why == "retuned" or why == "device_data_missing" or why == "missing_object" then
            print("[TDDUP Household " .. tostring(H.VERSION) .. "] media watcher released kind="
                .. tostring(watcher.kind) .. " reason=" .. tostring(why))
            table.remove(H.mediaWatchers, i)
        else
            if tick() < num(watcher.earliestAutoOffTick, 0) then
                watcher.missingSinceTick = nil
            elseif watcher.missingSinceTick == nil then
                watcher.missingSinceTick = tick()
            elseif tick() - num(watcher.missingSinceTick, tick()) >= 180 then
                setDevicePower(watcher.object, false)
                print("[TDDUP Household " .. tostring(H.VERSION) .. "] media watcher powered off kind="
                    .. tostring(watcher.kind)
                    .. " channel=" .. tostring(watcher.name)
                    .. " reason=" .. tostring(why))
                table.remove(H.mediaWatchers, i)
            end
        end
    end
end

local function activateTV(object, npc)
    local data = deviceData(object)
    if not data then return false, "no_tv_device_data" end
    local on, reason = setDevicePower(object, true)
    if not on then return false, reason end
    local channels = radioChannels(data, true)
    local live = nil
    for _, entry in ipairs(channels) do
        if entry.broadcast ~= nil then live = entry break end
    end
    if not live then
        setDevicePower(object, false)
        return false, "no_live_tv_broadcast"
    end
    if tune(object, live) ~= true then
        setDevicePower(object, false)
        return false, "tv_tune_failed"
    end
    registerMediaWatcher(object, live, "tv")
    return true, live.name
end

local function activateRadio(object, npc)
    local data = deviceData(object)
    if not data then return false, "no_radio_device_data" end
    local on, reason = setDevicePower(object, true)
    if not on then return false, reason end

    local channels = radioChannels(data, false)
    local md = mdOf(npc) or {}
    local known = parseRadioMemory(md)
    local tested = parseTestedRadio(md)
    local ordered = {}
    local seen = {}
    -- Known discoveries are attempted first.
    for _, entry in ipairs(channels) do
        if known[entry.frequency] ~= nil then
            ordered[#ordered + 1] = entry
            seen[entry.frequency] = true
        end
    end
    -- Then scan channels that this save has not tested yet.
    for _, entry in ipairs(channels) do
        if not seen[entry.frequency] and tested[entry.frequency] ~= true then
            ordered[#ordered + 1] = entry
            seen[entry.frequency] = true
        end
    end
    -- Finally recheck previously tested stations; schedules change over time.
    for _, entry in ipairs(channels) do
        if not seen[entry.frequency] then
            ordered[#ordered + 1] = entry
            seen[entry.frequency] = true
        end
    end

    for _, entry in ipairs(ordered) do
        if tune(object, entry) == true then
            local live = radioEntryLive(object, entry)
            rememberRadio(npc, entry, live)
            if live == true then
                addRadioPreset(data, entry)
                registerMediaWatcher(object, entry, "radio")
                return true, entry.name
            end
        end
    end
    setDevicePower(object, false)
    return false, "no_live_radio_channel"
end

local function looksLikeWaterFixture(object)
    if not object then return false end
    local d = descriptor(object)
    if contains(d, { "toilet", "urinal", "outhouse", "porta", "fuel", "gasoline", "petrol", "bleach" }) then return false end
    if not contains(d, {
        "sink", "basin", "faucet", "shower", "bathtub", "bath tub", "tub",
        "fountain", "water cooler", "water dispenser"
    }) then return false end
    if object.getWaterAmount then
        local amount = num(safe("water.getWaterAmount", function() return object:getWaterAmount() end, 0), 0)
        return amount > 0
    end
    if object.getFluidAmount then
        local amount = num(safe("water.getFluidAmount", function() return object:getFluidAmount() end, 0), 0)
        return amount > 0
    end
    if object.hasWater then
        local has = safe("water.hasWater", function() return object:hasWater() end, nil)
        if has ~= nil then return has == true end
    end
    return true
end

local function naturalWaterObject(square)
    if not square then return nil end
    local isWater = false
    if square.isWaterSquare then
        isWater = safe("square.isWaterSquare", function() return square:isWaterSquare() end, false) == true
    end
    if not isWater and square.hasWater then
        isWater = safe("square.hasWater", function() return square:hasWater() end, false) == true
    end
    if not isWater then return nil end
    if square.getWaterObject then
        return safe("square.getWaterObject", function() return square:getWaterObject() end, nil)
    end
    return nil
end

local function itemBloodDirt(item)
    if not item then return 0, 0 end
    local blood, dirt = 0, 0
    if item.getBloodLevel then blood = math.max(blood, num(safe("item.getBloodLevel", function() return item:getBloodLevel() end, 0), 0)) end
    if item.getBloodlevel then blood = math.max(blood, num(safe("item.getBloodlevel", function() return item:getBloodlevel() end, 0), 0)) end
    if item.getDirtyness then dirt = math.max(dirt, num(safe("item.getDirtyness", function() return item:getDirtyness() end, 0), 0)) end
    if item.getDirtiness then dirt = math.max(dirt, num(safe("item.getDirtiness", function() return item:getDirtiness() end, 0), 0)) end
    -- Clothing can store per-body-part blood/dirt even when aggregate accessors are zero.
    if isInstance(item, "Clothing") and item.getBloodClothingType and BloodClothingType and BloodClothingType.getCoveredParts then
        local parts = safe("BloodClothingType.getCoveredParts", function()
            return BloodClothingType.getCoveredParts(item:getBloodClothingType())
        end, nil)
        for i = 0, listSize(parts) - 1 do
            local part = listGet(parts, i)
            if part then
                if item.getBlood then blood = blood + num(safe("clothing.getBlood", function() return item:getBlood(part) end, 0), 0) end
                if item.getDirt then dirt = dirt + num(safe("clothing.getDirt", function() return item:getDirt(part) end, 0), 0) end
            end
        end
    end
    return blood, dirt
end

local function itemKind(item)
    if not item then return nil end
    if isInstance(item, "Clothing") then return "clothing" end
    if isInstance(item, "HandWeapon") then return "weapon" end
    if isInstance(item, "InventoryContainer") then return "container" end
    local category = item.getCategory and string.lower(tostring(safe("item.getCategory", function() return item:getCategory() end, ""))) or ""
    if contains(category, { "clothing" }) then return "clothing" end
    if contains(category, { "weapon" }) then return "weapon" end
    if contains(category, { "container", "bag" }) then return "container" end
    return nil
end

local function cleanItemDirect(item)
    if not item then return false end
    local changed = false
    if item.setDirtyness then changed = safe("item.setDirtyness", function() item:setDirtyness(0); return true end, false) == true or changed end
    if item.setDirtiness then changed = safe("item.setDirtiness", function() item:setDirtiness(0); return true end, false) == true or changed end
    if item.setBloodLevel then changed = safe("item.setBloodLevel", function() item:setBloodLevel(0); return true end, false) == true or changed end
    if item.setBloodlevel then changed = safe("item.setBloodlevel", function() item:setBloodlevel(0); return true end, false) == true or changed end
    if isInstance(item, "Clothing") and item.getBloodClothingType and BloodClothingType and BloodClothingType.getCoveredParts then
        local parts = safe("BloodClothingType.getCoveredParts.clean", function()
            return BloodClothingType.getCoveredParts(item:getBloodClothingType())
        end, nil)
        for i = 0, listSize(parts) - 1 do
            local part = listGet(parts, i)
            if part then
                if item.setBlood then safe("clothing.setBlood", function() item:setBlood(part, 0) end, nil); changed = true end
                if item.setDirt then safe("clothing.setDirt", function() item:setDirt(part, 0) end, nil); changed = true end
            end
        end
    end
    return changed
end

local function collectItems(container, out, seen, depth)
    out = out or {}
    seen = seen or {}
    depth = depth or 0
    if not container or depth > 4 then return out end
    local items = container.getItems and safe("container.getItems", function() return container:getItems() end, nil) or nil
    for i = 0, listSize(items) - 1 do
        local item = listGet(items, i)
        if item and not seen[item] then
            seen[item] = true
            out[#out + 1] = item
            if item.getInventory then
                local nested = safe("item.getInventory", function() return item:getInventory() end, nil)
                if nested then collectItems(nested, out, seen, depth + 1) end
            end
        end
    end
    return out
end

local function dirtyInventoryWashItems(npc)
    local out = {}
    if not npc or not npc.getInventory then return out end
    local inv = safe("npc.getInventory", function() return npc:getInventory() end, nil)
    for _, item in ipairs(collectItems(inv, {}, {}, 0)) do
        local kind = itemKind(item)
        if kind == "clothing" or kind == "weapon" or kind == "container" then
            local blood, dirt = itemBloodDirt(item)
            if blood + dirt > 0 then
                out[#out + 1] = { item = item, kind = kind, blood = blood, dirt = dirt, score = blood * 1000 + dirt }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return tostring(a.item) < tostring(b.item)
    end)
    return out
end

local function isSkinDirty(npc)
    if not npc then return false end
    if ISWashYourself and ISWashYourself.GetRequiredWater then
        local required = num(safe("ISWashYourself.GetRequiredWater", function()
            return ISWashYourself.GetRequiredWater(npc)
        end, 0), 0)
        if required > 0 then return true end
    end
    return false
end

function H.bodyNeedsWash(character)
    return isSkinDirty(character)
end

function H.dirtyClothingList(character, maxItems)
    local out = {}
    local limit = math.max(1, math.floor(num(maxItems, 8)))
    for _, entry in ipairs(dirtyInventoryWashItems(character)) do
        if entry.kind == "clothing" then
            out[#out + 1] = {
                item = entry.item,
                bloodAmount = entry.blood,
                dirtAmount = entry.dirt,
            }
            if #out >= limit then break end
        end
    end
    return out
end

local function queueSize(character)
    if not ISTimedActionQueue or not ISTimedActionQueue.getTimedActionQueue then return 0 end
    local q = safe("ISTimedActionQueue.getTimedActionQueue", function()
        return ISTimedActionQueue.getTimedActionQueue(character)
    end, nil)
    if not q or type(q.queue) ~= "table" then return 0 end
    return #q.queue
end

local function queueWashActions(npc, source)
    if not npc or not source then return false, "missing_wash_actor_or_source" end
    if not ISTimedActionQueue or not ISTimedActionQueue.add then return false, "timed_action_queue_unavailable" end
    local queued = 0
    if isSkinDirty(npc) and ISWashYourself then
        local action = safe("ISWashYourself.new", function() return ISWashYourself:new(npc, source) end, nil)
        if action then ISTimedActionQueue.add(action); queued = queued + 1 end
    end
    local directItems = 0
    for _, entry in ipairs(dirtyInventoryWashItems(npc)) do
        if entry.kind == "container" or entry.kind == "weapon" then
            -- Vanilla ISWashClothing is clothing-oriented. Direct-clean weapons
            -- and containers at the water source rather than forcing an invalid
            -- timed action onto the inactive IsoPlayer spouse shell.
            if cleanItemDirect(entry.item) then
                directItems = directItems + 1
                if source.useWater then safe("wash.item.useWater", function() source:useWater(1) end, nil) end
            end
        elseif entry.kind == "clothing" and ISWashClothing then
            local noSoap = true
            if npc.getInventory and ISWashClothing.GetSoapRemaining and ISWashClothing.GetRequiredSoap then
                local inv = safe("wash.getInventory", function() return npc:getInventory() end, nil)
                local soaps = inv and inv.getSoapList and safe("wash.getSoapList", function() return inv:getSoapList(nil, true) end, nil) or nil
                local remaining = num(safe("wash.GetSoapRemaining", function() return ISWashClothing.GetSoapRemaining(soaps) end, 0), 0)
                local required = num(safe("wash.GetRequiredSoap", function() return ISWashClothing.GetRequiredSoap(entry.item) end, 0), 0)
                noSoap = not (remaining > 0 and remaining >= required)
            end
            local action = safe("ISWashClothing.new", function()
                return ISWashClothing:new(npc, source, entry.item, entry.blood, entry.dirt, noSoap)
            end, nil)
            if action then ISTimedActionQueue.add(action); queued = queued + 1 end
        end
    end
    if queued <= 0 and directItems <= 0 then return false, "nothing_dirty_to_wash" end
    return true, queued > 0 and "timed_wash" or "item_wash_complete"
end

local function isWasher(object)
    if not object then return false end
    if isInstance(object, "IsoClothingWasher") then return true end
    return (object.setActivated ~= nil or object.setActive ~= nil)
        and contains(descriptor(object), { "clothing washer", "washingmachine", "washing machine", "washer", "laundry" })
end

local function setWasher(object, active)
    if not object then return false end
    if object.setActivated then
        local ok = safe("washer.setActivated", function() object:setActivated(active == true); return true end, false) == true
        if ok then syncObject(object) end
        return ok
    end
    if object.setActive then
        local ok = safe("washer.setActive", function() object:setActive(active == true); return true end, false) == true
        if ok then syncObject(object) end
        return ok
    end
    return false
end

local function buildingDirtyLaundry(npc, building)
    local out, seenItems = {}, {}
    local function consider(item)
        if not item or seenItems[item] then return end
        seenItems[item] = true
        local blood, dirt = itemBloodDirt(item)
        if blood + dirt > 0 then out[#out + 1] = item end
    end
    if npc and npc.getInventory then
        local inv = safe("laundry.npcInventory", function() return npc:getInventory() end, nil)
        for _, item in ipairs(collectItems(inv, {}, {}, 0)) do consider(item) end
    end
    for _, object in ipairs(buildingObjects(building)) do
        if object.getItem then
            consider(safe("worldObject.getItem", function() return object:getItem() end, nil))
        end
        if object.getContainer then
            local container = safe("object.getContainer", function() return object:getContainer() end, nil)
            for _, item in ipairs(collectItems(container, {}, {}, 0)) do consider(item) end
        end
        -- Do not call object:getContainers() generically in B42.21: several
        -- world-object overloads require arguments and throw "expected 3 arguments".
        -- getContainer() above covers ordinary searchable storage used by laundry.
    end
    return out
end

local function targetEntry(npc, object, kind, building)
    local sq
    if kind == "curtain" then
        local curtain = resolveCurtainObject(object)
        sq = indoorCurtainSquare(npc, object, curtain, resolveCurtainWindow(object), building)
    else
        sq = approachSquare(npc, object, building)
    end
    if not sq then return nil end
    local x, y, z = squareXYZ(sq)
    return {
        object = object,
        kind = kind,
        square = sq,
        targetSquare = sq,
        objectSquare = squareOf(object),
        x = x + 0.5,
        y = y + 0.5,
        z = z,
        distance = distanceToSquare(npc, sq),
    }
end

local function sortedTargets(npc, building, predicate, kind)
    local out = {}
    local objects = buildingObjects(building)
    for _, object in ipairs(objects) do
        if safe("target.predicate." .. tostring(kind), function() return predicate(object) end, false) == true then
            local entry = targetEntry(npc, object, kind, building)
            if entry then out[#out + 1] = entry end
        end
    end
    table.sort(out, function(a, b) return num(a.distance, 99999) < num(b.distance, 99999) end)
    print("[TDDUP Household " .. tostring(H.VERSION) .. "] target-scan kind="
        .. tostring(kind) .. " objects=" .. tostring(#objects) .. " targets=" .. tostring(#out))
    return out
end

local function sortedCurtainTargets(npc, building, wantOpen)
    H._lastCurtainScanUnreachable = 0
    local out, seenCurtains = {}, {}
    local objects = buildingObjects(building)
    local windowCount, curtainCount = 0, 0

    for _, object in ipairs(objects) do
        if isInstance(object, "IsoWindow") then windowCount = windowCount + 1 end

        local curtain = resolveCurtainObject(object)
        if curtain and not seenCurtains[curtain] then
            seenCurtains[curtain] = true
            curtainCount = curtainCount + 1

            local state = curtainState(curtain)
            if state ~= nil and state ~= (wantOpen == true) then
                -- Prefer the attached window as the interaction object because its
                -- openCloseCurtain() method is the vanilla B42 owner of the toggle.
                local interact = resolveCurtainWindow(object)
                    or resolveCurtainWindow(curtain)
                    or curtain
                local entry = targetEntry(npc, interact, "curtain", building)
                if not entry then
                    print("[TDDUP Curtains HF85] SKIP no_indoor_access curtain="
                        .. tostring(curtain) .. " window=" .. tostring(interact))
                    H._lastCurtainScanUnreachable = (H._lastCurtainScanUnreachable or 0) + 1
                end
                if entry then
                    entry.curtain = curtain
                    entry.window = resolveCurtainWindow(interact)
                    out[#out + 1] = entry
                end
            end
        end
    end

    table.sort(out, function(a, b) return num(a.distance, 99999) < num(b.distance, 99999) end)
    print("[TDDUP Household " .. tostring(H.VERSION) .. "] curtain scan windows=" .. tostring(windowCount)
        .. " curtains=" .. tostring(curtainCount)
        .. " targets=" .. tostring(#out)
        .. " unreachableInside=" .. tostring(H._lastCurtainScanUnreachable)
        .. " wantOpen=" .. tostring(wantOpen == true))
    return out
end

local function nearbyTargets(npc, radius, predicate, kind)
    local out, seenObjects = {}, {}
    local start = squareOf(npc)
    if not start then return out end
    local sx, sy, sz = squareXYZ(start)
    local r = math.max(1, math.floor(num(radius, 16)))
    for x = sx - r, sx + r do
        for y = sy - r, sy + r do
            local square = getCellSquare(x, y, sz)
            if square then
                for _, list in ipairs(objectListsOnSquare(square)) do
                    for i = 0, listSize(list) - 1 do
                        local object = listGet(list, i)
                        if object and not seenObjects[object] then
                            seenObjects[object] = true
                            if safe("nearby.predicate." .. tostring(kind), function() return predicate(object) end, false) == true then
                                local entry = targetEntry(npc, object, kind, nil)
                                if entry and entry.distance <= r + 1.5 then out[#out + 1] = entry end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b) return num(a.distance, 99999) < num(b.distance, 99999) end)
    return out
end

function H.findWaterTarget(character, radius)
    character = character or getNPC()
    if not character then return nil end
    local fixtures = nearbyTargets(character, radius or 16, looksLikeWaterFixture, "water")
    if fixtures[1] then return fixtures[1] end

    -- Natural-water fallback. Only return a tile when Build 42 exposes a real
    -- water object; the vanilla wash timed actions need an object as their source.
    local start = squareOf(character)
    if not start then return nil end
    local sx, sy, sz = squareXYZ(start)
    local r = math.max(1, math.floor(num(radius, 16)))
    local natural = {}
    for x = sx - r, sx + r do
        for y = sy - r, sy + r do
            local square = getCellSquare(x, y, sz)
            local object = naturalWaterObject(square)
            if object then
                local entry = targetEntry(character, object, "natural_water", nil)
                if entry and entry.distance <= r + 1.5 then natural[#natural + 1] = entry end
            end
        end
    end
    table.sort(natural, function(a, b) return num(a.distance, 99999) < num(b.distance, 99999) end)
    return natural[1]
end

function H.findDeviceTarget(character, kind, radius)
    character = character or getNPC()
    if not character then return nil end
    local wantTV = string.lower(tostring(kind or "")) == "tv"
    local targets = nearbyTargets(character, radius or 12, function(object)
        local data = deviceData(object)
        if not data then return false end
        return deviceIsTV(object) == wantTV
    end, wantTV and "tv" or "radio")
    return targets[1]
end

local function taskBuilding(npc)
    return buildingOfSquare(squareOf(npc))
end

local function clearLegacyRelax(npc, forceStay)
    local md = mdOf(npc)
    if not md then return false end
    local wasRelax = md.wolfCompanionRelaxActive == true or tostring(md.wolfCompanionCommand or "") == "relax"
    md.wolfCompanionRelaxActive = false
    md.wolfCompanionRelax = nil
    md.wolfCompanionRelaxHeldStay = nil
    md.wolfCompanionRelaxAnchorBuilding = nil
    md.wolfCompanionRelaxDefenseTicks = nil
    md.wolfCompanionRelaxThreat = nil
    md.wolfCompanionRelaxNeed = nil
    md.wolfCompanionRelaxPhase = nil
    md.TDDUP_RelaxExternalHold = false
    md.TDDUP_RelaxExternalHoldTick = nil
    md.TDDUPRelaxBridgeSuppressTick = nil
    md.TDDUPRelaxNeutralSelfCareTick = nil
    if wasRelax and forceStay == true then
        md.wolfCompanionCommand = nil
        md.roamFollow = nil
        md.wolfCompanionStayMode = true
        md.wolfCompanionStayHoldTicks = 240
        local brain = getBrain()
        if brain and brain.order == "relax" then brain.order = "stay" end
        if npc.setBlockMovement then safe("legacyRelax.setBlockMovement", function() npc:setBlockMovement(true) end, nil) end
    end
    return wasRelax
end

function H.migrateLegacyRelax(npc)
    npc = npc or getNPC()
    if not npc then return false end
    local migrated = clearLegacyRelax(npc, true)
    if migrated then
        print("[TDDUP Household] migrated legacy Relax save state to Stay.")
    end
    return migrated
end

local function setCoreTaskFlag(npc, active)
    local S = coreState()
    if S then
        S.householdTaskActive = active == true
        S.householdTaskNpc = active == true and npc or nil
        S.householdTaskName = active == true and H.state.command or nil
    end
    local md = mdOf(npc)
    if md then
        md.TDDUPHouseholdTaskActive = active == true
        md.TDDUPHouseholdTaskName = active == true and H.state.command or nil
    end
end

local function clearMovement(npc, clearQueue)
    local P = corePrivate()
    if clearQueue == true and ISTimedActionQueue and ISTimedActionQueue.clear then
        safe("ISTimedActionQueue.clear", function() ISTimedActionQueue.clear(npc) end, nil)
    end
    if P and P.clearAIControls then safe("P.clearAIControls", function() P.clearAIControls(npc) end, nil) end
    if npc and npc.setAutoWalk then safe("npc.setAutoWalk.false", function() npc:setAutoWalk(false) end, nil) end
    if npc and npc.setRunning then safe("npc.setRunning.false", function() npc:setRunning(false) end, nil) end
    if npc and npc.setSprinting then safe("npc.setSprinting.false", function() npc:setSprinting(false) end, nil) end
end

local function restoreOrderLock(npc)
    local md = mdOf(npc)
    local brain = getBrain()
    local hold = md and (md.wolfCompanionStayMode == true or md.wolfCompanionGuardPositionActive == true)
        or (brain and (brain.order == "stay" or brain.order == "guard"))
    if npc and npc.setBlockMovement then
        safe("restoreOrderLock", function() npc:setBlockMovement(hold == true) end, nil)
    end
end

local function finish(reason, spoken)
    local npc = H.state.npc or getNPC()
    if H.state.laundryWasher then setWasher(H.state.laundryWasher, false) end
    setCoreTaskFlag(npc, false)
    clearMovement(npc, false)
    restoreOrderLock(npc)
    H.state.active = false
    H.state.stage = "idle"
    H.state.lastReason = tostring(reason or "complete")
    H.state.target = nil
    H.state.targets = nil
    H.state.laundryItems = nil
    H.state.laundryWasher = nil
    if spoken then say(npc, spoken) end
    print("[TDDUP Household] finished command=" .. tostring(H.state.command) .. " reason=" .. tostring(H.state.lastReason))
    H.state.command = nil
    return true
end

function H.cancel(npc, reason, quiet)
    if H.state.active ~= true then return false end
    npc = npc or H.state.npc or getNPC()
    if H.state.laundryWasher then setWasher(H.state.laundryWasher, false) end
    clearMovement(npc, true)
    setCoreTaskFlag(npc, false)
    restoreOrderLock(npc)
    local old = H.state.command
    H.state.active = false
    H.state.stage = "idle"
    H.state.command = nil
    H.state.target = nil
    H.state.targets = nil
    H.state.laundryItems = nil
    H.state.laundryWasher = nil
    H.state.lastReason = tostring(reason or "cancelled")
    if quiet ~= true then say(npc, "I'll stop.") end
    print("[TDDUP Household] cancelled command=" .. tostring(old) .. " reason=" .. tostring(reason or "cancelled"))
    return true
end

local function nearbyThreat(npc)
    local P = corePrivate()
    if P and P.findNearestZombie then
        local ok, zombie, distance = pcall(P.findNearestZombie, npc, 5.0)
        if ok and zombie and (distance == nil or num(distance, 999) <= 5.0) then return true end
    end
    return false
end

local function pathTo(entry)
    local npc = H.state.npc
    if not npc or not entry or not entry.square then return false end
    local x, y, z = squareXYZ(entry.square)
    if npc.setBlockMovement then safe("household.unlockMovement", function() npc:setBlockMovement(false) end, nil) end
    local P = corePrivate()
    local ok = false
    if P and P.tryPathToLocation then
        ok = safe("P.tryPathToLocation", function()
            return P.tryPathToLocation(npc, x, y, z, false, false)
        end, false) == true
    elseif npc.pathToLocationF then
        ok = safe("npc.pathToLocationF", function() npc:pathToLocationF(x, y, z); return true end, false) == true
    end
    H.state.pathIssuedTick = tick()
    return ok
end

local function selectNextTarget()
    H.state.index = num(H.state.index, 0) + 1
    local entry = H.state.targets and H.state.targets[H.state.index] or nil
    if not entry then return false end
    H.state.target = entry
    H.state.stage = "path"
    if distanceToSquare(H.state.npc, entry.square) <= 1.35 then
        H.state.stage = "interact"
        return true
    end
    if pathTo(entry) ~= true then
        H.state.stage = "path_failed"
    end
    return true
end

local function performSimpleInteraction(entry)
    local npc = H.state.npc
    local command = H.state.command
    if not entry or not entry.object then return false end
    if command == "close_doors" then return closeDoor(entry.object, npc)
    elseif command == "close_windows" then return closeWindow(entry.object, npc)
    elseif command == "draw_curtains" then return setCurtain(entry.object, npc, false)
    elseif command == "open_curtains" then return setCurtain(entry.object, npc, true)
    elseif command == "lights_on" then return setLightState(entry.object, true)
    elseif command == "lights_off" then return setLightState(entry.object, false)
    elseif command == "electronics_off" then
        clearMediaWatcher(entry.object)
        local ok = setDevicePower(entry.object, false)
        return ok == true
    end
    return false
end

local function findNearestWater(npc)
    return H.findWaterTarget(npc, 16)
end

local function findNearestDevice(npc, building, wantTV)
    local targets = sortedTargets(npc, building, function(object)
        local data = deviceData(object)
        if not data then return false end
        return deviceIsTV(object) == (wantTV == true)
    end, wantTV and "tv" or "radio")
    return targets[1]
end

local function findWasher(npc, building)
    local targets = sortedTargets(npc, building, isWasher, "washer")
    return targets[1]
end

local function startSingleTarget(npc, entry)
    if not entry then return false end
    H.state.targets = { entry }
    H.state.index = 0
    return selectNextTarget()
end

function H.issue(npc, command, playerNum)
    command = tostring(command or "")
    if string.sub(command, 1, 10) == "household_" then command = string.sub(command, 11) end
    local valid = {
        close_doors = true,
        close_windows = true,
        draw_curtains = true,
        open_curtains = true,
        wash = true,
        watch_tv = true,
        listen_radio = true,
        lights_on = true,
        lights_off = true,
        electronics_off = true,
        laundry = true,
    }
    if not valid[command] then return false, "unknown_household_command" end
    local S = coreState()
    if not npc then npc = getNPC() end
    if not npc or (S and S.npc and npc ~= S.npc) then return false, "spouse_unavailable" end
    if RR and RR.Household and RR.Household.isHeld(npc) then return false, "rail_hold" end
    if S and S.directControlActive == true then return false, "direct_control_active" end

    if H.state.active == true then H.cancel(npc, "replaced_by_new_household_command", true) end
    clearLegacyRelax(npc, false)

    local building = taskBuilding(npc)
    if command ~= "wash" and not building then
        say(npc, "I need to be inside a building for that.")
        return false, "spouse_not_inside_building"
    end

    H.state.active = true
    H.state.command = command
    H.state.npc = npc
    H.state.playerNum = tonumber(playerNum) or 0
    H.state.stage = "prepare"
    H.state.targets = {}
    H.state.index = 0
    H.state.target = nil
    H.state.startedTick = tick()
    H.state.lastReason = nil
    H.state.curtainChanged = 0
    H.state.curtainFailures = 0
    H.state.curtainSkipped = 0
    H.state.curtainPass = 1
    H.state.curtainBuilding = building
    setCoreTaskFlag(npc, true)
    if npc.setBlockMovement then safe("household.setBlockMovement.false", function() npc:setBlockMovement(false) end, nil) end

    if command == "close_doors" then
        H.state.targets = sortedTargets(npc, building, function(o) return isDoor(o) and objectOpen(o) == true end, "door")
        if #H.state.targets == 0 then return finish("no_open_doors", "The doors are already closed.") end
        selectNextTarget()
    elseif command == "close_windows" then
        H.state.targets = sortedTargets(npc, building, function(o) return isWindow(o) and objectOpen(o) == true end, "window")
        if #H.state.targets == 0 then return finish("no_open_windows", "The windows are already closed.") end
        selectNextTarget()
    elseif command == "draw_curtains" then
        H.state.targets = sortedCurtainTargets(npc, building, false)
        if #H.state.targets == 0 then
            if H._lastCurtainScanUnreachable > 0 then
                return finish("curtains_unreachable_inside", "I found open curtains, but can't reach them safely from inside.")
            end
            return finish("no_open_curtains", "The curtains are already drawn.")
        end
        selectNextTarget()
    elseif command == "open_curtains" then
        H.state.targets = sortedCurtainTargets(npc, building, true)
        if #H.state.targets == 0 then
            if H._lastCurtainScanUnreachable > 0 then
                return finish("curtains_unreachable_inside", "I found curtains I can't reach safely from inside.")
            end
            return finish("no_drawn_curtains", "The curtains are already open.")
        end
        selectNextTarget()
    elseif command == "wash" then
        local dirty = isSkinDirty(npc) or #dirtyInventoryWashItems(npc) > 0
        if not dirty then return finish("nothing_dirty_to_wash", "I'm already clean.") end
        local water = findNearestWater(npc)
        if not water then return finish("no_water_source", "I can't find a usable water source nearby.") end
        startSingleTarget(npc, water)
    elseif command == "watch_tv" then
        local target = findNearestDevice(npc, building, true)
        if not target then return finish("no_tv", "I can't find a television in here.") end
        startSingleTarget(npc, target)
    elseif command == "listen_radio" then
        local target = findNearestDevice(npc, building, false)
        if not target then return finish("no_radio", "I can't find a radio in here.") end
        startSingleTarget(npc, target)
    elseif command == "lights_on" then
        H.state.targets = sortedTargets(npc, building, function(o)
            return isLightSwitch(o) and lightState(o) ~= true
        end, "light")
        if #H.state.targets == 0 then return finish("no_lights_off", "The lights are already on.") end
        selectNextTarget()
    elseif command == "lights_off" then
        H.state.targets = sortedTargets(npc, building, function(o)
            return isLightSwitch(o) and lightState(o) == true
        end, "light")
        if #H.state.targets == 0 then return finish("no_lights_on", "The lights are already off.") end
        selectNextTarget()
    elseif command == "electronics_off" then
        H.state.targets = sortedTargets(npc, building, function(o)
            return deviceData(o) ~= nil and devicePower(o) == true
        end, "electronics")
        if #H.state.targets == 0 then return finish("no_electronics_on", "The radios and TVs are already off.") end
        selectNextTarget()
    elseif command == "laundry" then
        local items = buildingDirtyLaundry(npc, building)
        if #items == 0 then return finish("no_dirty_laundry", "There isn't any dirty laundry to wash.") end
        local washer = findWasher(npc, building)
        if not washer then return finish("no_washer", "I can't find a washing machine in here.") end
        H.state.laundryItems = items
        H.state.laundryWasher = washer.object
        startSingleTarget(npc, washer)
    end

    print("[TDDUP Household] started command=" .. command .. " targets=" .. tostring(#(H.state.targets or {})))
    return true, "started"
end

-- HF85: finish based on VERIFIED curtain state rather than simply running out
-- of targets.  One bounded rescan catches changes missed during the first pass;
-- the second pass always terminates, even when a curtain refuses to toggle.
local function finishCurtainSweep()
    local command = H.state.command
    local wantOpen = command == "open_curtains"
    local npc = H.state.npc
    local building = H.state.curtainBuilding
    local remaining = sortedCurtainTargets(npc, building, wantOpen)
    local inaccessible = H._lastCurtainScanUnreachable or 0
    local totalRemaining = #remaining + inaccessible
    if #remaining > 0 and H.state.curtainPass == 1 and H.state.curtainChanged > 0 then
        H.state.curtainPass = 2
        H.state.targets = remaining
        H.state.index = 0
        H.state.target = nil
        print("[TDDUP Curtains HF85] RESCAN retry=" .. tostring(#remaining)
            .. " noIndoor=" .. tostring(inaccessible)
            .. " changed=" .. tostring(H.state.curtainChanged))
        selectNextTarget()
        return
    end
    local changed = H.state.curtainChanged or 0
    local failed = H.state.curtainFailures or 0
    local skipped = H.state.curtainSkipped or 0
    local completed = totalRemaining == 0
    print("[TDDUP Curtains HF85] FINISH result=" .. (completed and "complete" or "partial")
        .. " changed=" .. tostring(changed) .. " remaining=" .. tostring(totalRemaining)
        .. " failed=" .. tostring(failed) .. " skipped=" .. tostring(skipped)
        .. " pass=" .. tostring(H.state.curtainPass))
    if completed then
        finish("curtains_verified_complete", wantOpen and "All reachable curtains are open." or "All reachable curtains are drawn.")
    else
        local action = wantOpen and "open" or "draw"
        local line = "I couldn't " .. action .. " " .. tostring(totalRemaining)
            .. " curtain" .. (totalRemaining == 1 and "" or "s") .. " from inside."
        finish("curtains_partial:" .. tostring(totalRemaining), line)
    end
end

local function curtainAdvance(reason)
    if reason and H.state.target then
        H.state.curtainSkipped = (H.state.curtainSkipped or 0) + 1
        print("[TDDUP Curtains HF85] SKIP reason=" .. tostring(reason)
            .. " target=" .. tostring(H.state.target.x) .. ","
            .. tostring(H.state.target.y) .. "," .. tostring(H.state.target.z))
    end
    if selectNextTarget() ~= true then finishCurtainSweep() end
end

local function updatePath()
    local entry = H.state.target
    local npc = H.state.npc
    if not entry or not npc then return finish("target_lost") end
    local isCurtain = H.state.command == "draw_curtains" or H.state.command == "open_curtains"
    if isCurtain then
        local sq = squareOf(npc)
        local room = sq and sq.getRoom and safe("path.npcRoom", function() return sq:getRoom() end, nil)
        if not sq or room == nil or buildingOfSquare(sq) ~= H.state.curtainBuilding then
            -- Never continue the curtain sweep by exiting the house.
            clearMovement(npc, false)
            return finish("curtains_left_interior", "I couldn't reach those curtains without leaving the house.")
        end
    end
    if distanceToSquare(npc, entry.square) <= 1.45 then
        clearMovement(npc, false)
        H.state.stage = "interact"
        return
    end
    if H.state.stage == "path_failed" or tick() - num(H.state.pathIssuedTick, -9999) > 420 then
        if isCurtain then return curtainAdvance(H.state.stage == "path_failed" and "path_failed" or "path_timeout") end
        -- Skip an unreachable object instead of letting a whole building command hang.
        if #H.state.targets > 1 and selectNextTarget() then return end
        return finish("path_timeout", "I can't reach it.")
    end
end

local function updateInteract()
    local command = H.state.command
    local entry = H.state.target
    local npc = H.state.npc

    if command == "draw_curtains" or command == "open_curtains" then
        local sq = squareOf(npc)
        local room = sq and sq.getRoom and safe("interact.npcRoom", function() return sq:getRoom() end, nil)
        if not sq or room == nil or buildingOfSquare(sq) ~= H.state.curtainBuilding then
            return finish("curtains_outside_interaction_blocked", "I can't reach those curtains from inside.")
        end
    end

    if command == "close_doors" then
        -- Door closure uses the Relax-era visible interaction cadence.  Do not
        -- advance to the next target until the timed door action has completed.
        if queueDoorClose(entry, npc) ~= true then
            print("[TDDUP Household " .. tostring(H.VERSION) .. "] door queue failed; skipping target")
            if selectNextTarget() ~= true then finish("complete", "The doors are closed.") end
        elseif H.state.stage ~= "timed_door" then
            if selectNextTarget() ~= true then finish("complete", "The doors are closed.") end
        end
        return
    end

    if command == "close_windows"
        or command == "draw_curtains"
        or command == "open_curtains"
        or command == "lights_on"
        or command == "lights_off"
        or command == "electronics_off" then
        local isCurtain = command == "draw_curtains" or command == "open_curtains"
        if isCurtain then
            -- A stale target may already have been changed by another actor.
            local desired = command == "open_curtains"
            local before = curtainState(entry.curtain or entry.object)
            local ok = (before == desired) or performSimpleInteraction(entry)
            local after = curtainState(entry.curtain or entry.object)
            if ok == true and after == desired then
                if before ~= desired then H.state.curtainChanged = H.state.curtainChanged + 1 end
                print("[TDDUP Curtains HF85] ACTION success=" .. tostring(before ~= desired)
                    .. " target=" .. tostring(entry.x) .. "," .. tostring(entry.y) .. "," .. tostring(entry.z))
            else
                H.state.curtainFailures = H.state.curtainFailures + 1
                print("[TDDUP Curtains HF85] ACTION failed before=" .. tostring(before)
                    .. " after=" .. tostring(after) .. " target=" .. tostring(entry.x)
                    .. "," .. tostring(entry.y) .. "," .. tostring(entry.z))
            end
            curtainAdvance()
        else
            performSimpleInteraction(entry)
            if selectNextTarget() ~= true then
                local line = command == "close_windows" and "The windows are closed."
                    or command == "lights_on" and "The lights are on."
                    or command == "lights_off" and "The lights are off."
                    or "The radios and TVs are off."
                finish("complete", line)
            end
        end
        return
    end

    if command == "watch_tv" then
        local ok, why = activateTV(entry.object, npc)
        if ok then finish("watching:" .. tostring(why), "I found something on TV.")
        else finish(tostring(why), "Nothing's playing. I turned the TV off.") end
        return
    end

    if command == "listen_radio" then
        local ok, why = activateRadio(entry.object, npc)
        if ok then finish("listening:" .. tostring(why), "I found a station.")
        else finish(tostring(why), "Nothing's broadcasting. I turned the radio off.") end
        return
    end

    if command == "wash" then
        local ok, why = queueWashActions(npc, entry.object)
        if not ok then return finish(why, "I couldn't wash anything here.") end
        if queueSize(npc) > 0 then
            H.state.stage = "timed_wash"
            H.state.timedStartedTick = tick()
        else
            finish("wash_complete", "All clean.")
        end
        return
    end

    if command == "laundry" then
        if setWasher(entry.object, true) ~= true then
            return finish("washer_start_failed", "The washing machine won't start.")
        end
        H.state.stage = "laundry_wait"
        H.state.laundryFinishTick = tick() + 240
        return
    end
end

local function updateTimedDoor()
    local npc = H.state.npc
    if not npc then return finish("door_actor_missing") end

    if queueSize(npc) > 0 then
        if tick() - num(H.state.timedStartedTick, tick()) > 360 then
            clearMovement(npc, true)
            print("[TDDUP Household " .. tostring(H.VERSION) .. "] door action timeout; skipping target")
        else
            return
        end
    end

    -- The action either completed, became obsolete because the door was already
    -- closed, or timed out.  Continue the one-shot building sweep without ever
    -- toggling a closed door back open.
    if selectNextTarget() ~= true then
        return finish("complete", "The doors are closed.")
    end
end

local function updateTimedWash()
    local npc = H.state.npc
    if queueSize(npc) <= 0 then
        return finish("wash_complete", "All clean.")
    end
    if tick() - num(H.state.timedStartedTick, tick()) > 3600 then
        clearMovement(npc, true)
        return finish("wash_timeout", "I couldn't finish washing.")
    end
end

local function updateLaundry()
    if tick() < num(H.state.laundryFinishTick, 0) then return end
    local cleaned = 0
    for _, item in ipairs(H.state.laundryItems or {}) do
        if cleanItemDirect(item) then cleaned = cleaned + 1 end
    end
    if H.state.laundryWasher then setWasher(H.state.laundryWasher, false) end
    finish("laundry_complete:" .. tostring(cleaned), cleaned > 0 and "The laundry is clean." or "There wasn't anything left to wash.")
end

function H.onTick()
    -- Media shutdown monitoring is passive and never owns spouse movement.
    updateMediaWatchers()

    -- One-time save migration is intentionally lazy so the spouse may finish loading first.
    if H._legacyMigrationDone ~= true then
        local npc = getNPC()
        if npc then
            H.migrateLegacyRelax(npc)
            H._legacyMigrationDone = true
        end
    end

    if H.state.active ~= true then return end
    local npc = H.state.npc
    local S = coreState()
    if not npc or (S and S.npc and npc ~= S.npc) then return H.cancel(npc, "spouse_changed", true) end
    if S and S.directControlActive == true then return H.cancel(npc, "direct_control_started", true) end
    if nearbyThreat(npc) then
        return H.cancel(npc, "nearby_zombie", true)
    end

    -- Household logic only needs a modest cadence; pathfinding continues engine-side.
    if tick() % 5 ~= 0 then return end
    if H.state.stage == "path" or H.state.stage == "path_failed" then updatePath()
    elseif H.state.stage == "interact" then updateInteract()
    elseif H.state.stage == "timed_door" then updateTimedDoor()
    elseif H.state.stage == "timed_wash" then updateTimedWash()
    elseif H.state.stage == "laundry_wait" then updateLaundry()
    end
end

function H.status()
    local out = {
        version = H.VERSION,
        active = H.state.active == true,
        command = H.state.command,
        stage = H.state.stage,
        targetIndex = H.state.index,
        targetCount = H.state.targets and #H.state.targets or 0,
        mediaWatchers = #H.mediaWatchers,
        reason = H.state.lastReason,
        curtainChanged = H.state.curtainChanged,
        curtainFailed = H.state.curtainFailures,
        curtainSkipped = H.state.curtainSkipped,
    }
    print("[TDDUP Household] status version=" .. tostring(out.version)
        .. " active=" .. tostring(out.active)
        .. " command=" .. tostring(out.command)
        .. " stage=" .. tostring(out.stage)
        .. " target=" .. tostring(out.targetIndex) .. "/" .. tostring(out.targetCount)
        .. " mediaWatchers=" .. tostring(out.mediaWatchers)
        .. " reason=" .. tostring(out.reason))
    return out
end

-- Compatibility namespace: old callers are redirected to explicit APIs, never to
-- autonomous Relax. Keeping the mod ID avoids save/workshop dependency churn.
TDDUPRelaxation.issueHouseholdCommand = function(npc, command, playerNum)
    return H.issue(npc, command, playerNum)
end
TDDUPHousehold_Status = H.status

if Events and Events.OnTick then Events.OnTick.Add(H.onTick) end
if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function()
        H._legacyMigrationDone = false
        print("[TDDUP Household] loaded " .. H.VERSION
            .. " explicitCommands=true autonomousRelax=false")
    end)
end
