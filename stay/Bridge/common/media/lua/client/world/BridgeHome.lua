require "ISUI/ISPanel"
require "ISUI/ISPanelJoypad"
require "ISUI/ISButton"
require "ISUI/ISTickBox"
require "ISUI/ISModalDialog"
require "ISUI/ISWorldObjectContextMenu"

BridgeHome = BridgeHome or {}

local PAD = 10

local FONT_BODY, FONT_HEAD, FONT_S, FONT_M = UIFont.Small, UIFont.Medium, 0, 0

local function uiFonts()
    FONT_BODY, FONT_HEAD = UIFont.Small, UIFont.Medium
    FONT_S = getTextManager():getFontHeight(FONT_BODY)
    FONT_M = getTextManager():getFontHeight(FONT_HEAD)
    if BridgeWindow ~= nil and type(BridgeWindow.uiFonts) == "function" then
        local body, head, smallH, mediumH = BridgeWindow.uiFonts()
        FONT_BODY = body or FONT_BODY
        FONT_HEAD = head or FONT_HEAD
        FONT_S = smallH or FONT_S
        FONT_M = mediumH or FONT_M
    end
    return FONT_BODY, FONT_HEAD, FONT_S, FONT_M
end

local HOME_R, HOME_G, HOME_B, HOME_A = 0.20, 0.50, 1.00, 0.30
local SEL_R, SEL_G, SEL_B, SEL_A = 0.20, 0.50, 1.00, 0.35
local BAD_R, BAD_G, BAD_B = 1.00, 0.10, 0.10

local function floorColor(offset)
    if offset == 0 then return HOME_R, HOME_G, HOME_B, HOME_A end
    if offset > 0 then
        local t = math.min(offset, 3)
        return 1.00, 0.75 - 0.15 * (t - 1), 0.15, 0.30 - 0.02 * (t - 1)
    end
    local t = math.min(-offset, 3)
    return 0.20, 0.85 - 0.10 * (t - 1), 0.45 + 0.15 * (t - 1), 0.30 - 0.02 * (t - 1)
end

local function log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeHome] " .. tostring(text)) end end

local function tr(key, a)
    if BridgeData ~= nil and type(BridgeData.text) == "function" then return BridgeData.text(key, a) end
    local text = key
    pcall(function()
        if a ~= nil then text = getText("IGUI_NotAlone_" .. key, a) else text = getText("IGUI_NotAlone_" .. key) end
    end)
    return text
end


BridgeHome.HANDLE_TYPE = "BridgeHome"
BridgeHome.handles = {}
BridgeHome.handleKey = nil
BridgeHome.PILE_HANDLE_TYPE = "BridgeCorpsePile"
BridgeHome.pileHandles = {}
BridgeHome.pileHandleKey = nil
BridgeHome.pendingAllFloors = false

local floorCache = {}
local includedCache = {}
local anchorCache = {}


local function zoneAvailable()
    return type(DesignationZone) == "table" and type(DesignationZone.new) == "function"
end


function BridgeHome.allFloorsOn()
    if BridgeData == nil or Bridge == nil then return false end
    return BridgeData.optionOf(Bridge.store, "homeAllFloors") == true
end


function BridgeHome.hasRange(h)
    if type(h) ~= "table" then return false end
    return type(h.z1) == "number" and type(h.z2) == "number"
end


function BridgeHome.allFloorsPending(h)
    if h == nil or not BridgeHome.allFloorsOn() then return false end
    if BridgeHome.pendingAllFloors == true then return true end
    return not BridgeHome.hasRange(h)
end


function BridgeHome.homeKey(h)
    if type(h) ~= "table" then return nil end
    return string.format("%d:%d:%d:%d:%d:%s:%s:%s", h.x, h.y, h.z, h.w, h.h,
        tostring(h.z1 or h.z), tostring(h.z2 or h.z), tostring(h.bld or ""))
end


function BridgeHome.invalidate()
    floorCache = {}
    includedCache = {}
    anchorCache = {}
end


local function destroyHandles()
    local list = BridgeHome.handles or {}
    BridgeHome.handles = {}
    BridgeHome.handleKey = nil
    for _, handle in pairs(list) do
        if handle ~= nil then pcall(function() DesignationZone.removeZone(handle, true) end) end
    end
end


local function zoneId(zone)
    local id = nil
    pcall(function() id = zone:getId() end)
    if id == nil then return nil end
    return tostring(id)
end


local function purgeStrayZones(zoneType, handles)
    if BridgeHome.purging then return 0 end
    if type(DesignationZone) ~= "table" then return 0 end
    if type(DesignationZone.getAllZonesByType) ~= "function" then return 0 end
    if type(DesignationZone.removeZone) ~= "function" then return 0 end
    zoneType = zoneType or BridgeHome.HANDLE_TYPE
    handles = handles or BridgeHome.handles
    local keep = {}
    for _, handle in pairs(handles or {}) do
        local id = zoneId(handle)
        if id ~= nil then keep[id] = true end
    end
    local zones = nil
    local ok = pcall(function() zones = DesignationZone.getAllZonesByType(zoneType) end)
    if not ok or zones == nil then return 0 end
    local removed, kept = 0, 0
    BridgeHome.purging = true
    pcall(function()
        local size = 0
        pcall(function() size = zones:size() end)
        for i = 0, size - 1 do
            local zone = nil
            pcall(function() zone = zones:get(i) end)
            if zone ~= nil then
                local id = zoneId(zone)
                if id ~= nil and keep[id] then
                    kept = kept + 1
                else
                    local gone = pcall(function() DesignationZone.removeZone(zone, true) end)
                    if gone then removed = removed + 1 end
                end
            end
        end
    end)
    BridgeHome.purging = false
    log(string.format("purge removed=%d kept=%d", removed, kept))
    return removed
end


local function destroyPileHandles()
    local list = BridgeHome.pileHandles or {}
    BridgeHome.pileHandles = {}
    BridgeHome.pileHandleKey = nil
    for _, handle in pairs(list) do
        if handle ~= nil then pcall(function() DesignationZone.removeZone(handle, true) end) end
    end
end


function BridgeHome.syncPileHandle()
    local st = Bridge ~= nil and Bridge.store or nil
    local raw = BridgeData ~= nil and BridgeData.corpseSpotOf(st) or nil
    local p = BridgeData ~= nil and BridgeData.cleanCorpseSpot(raw) or nil
    local key = nil
    if p ~= nil then
        key = string.format("%d:%d:%d:%d:%d", p.x, p.y, p.z, p.w, p.h)
    end
    if key == BridgeHome.pileHandleKey then return end
    destroyPileHandles()
    if p == nil then
        log("pile zone cleared: no pile")
        return
    end
    BridgeHome.pileHandleKey = key
    if not zoneAvailable() then
        log("pile zone skipped: DesignationZone unavailable")
        return
    end
    local ok, err = pcall(function()
        local handle = DesignationZone.new(BridgeHome.PILE_HANDLE_TYPE, tr("HomeSetCorpsePile"),
            p.x, p.y, p.z, p.x + p.w - 1, p.y + p.h - 1, false)
        BridgeHome.pileHandles[p.z] = handle
    end)
    if not ok then log("pile handle failed z" .. tostring(p.z) .. ": " .. tostring(err)) end
    log(string.format("pile zone z%d %dx%d", p.z, p.w, p.h))
    purgeStrayZones(BridgeHome.PILE_HANDLE_TYPE, BridgeHome.pileHandles)
end


function BridgeHome.syncHandle()
    BridgeHome.syncPileHandle()
    local st = Bridge ~= nil and Bridge.store or nil
    local home = BridgeData ~= nil and BridgeData.homeOf(st) or nil
    local h = BridgeData ~= nil and BridgeData.cleanHome(home) or nil
    local all = BridgeHome.allFloorsOn()
    local key = nil
    if h ~= nil then key = BridgeHome.homeKey(h) .. (all and ":1" or ":0") end
    if key == BridgeHome.handleKey then
        if Bridge.mp == true then
            local now = Bridge.time or 0
            if now >= (BridgeHome.purgeAt or 0) then
                BridgeHome.purgeAt = now + 2 * 60
                purgeStrayZones(BridgeHome.HANDLE_TYPE, BridgeHome.handles)
            end
        end
        return
    end
    destroyHandles()
    if h == nil then
        log("zones cleared: no home")
        return
    end
    BridgeHome.handleKey = key
    if not zoneAvailable() then
        log("zones skipped: DesignationZone unavailable")
        return
    end
    local floors = BridgeHome.includedFloors(h, all)
    local name = tr("Home")
    local made = {}
    for index = 1, #floors do
        local z = floors[index]
        local ok, err = pcall(function()
            local handle = DesignationZone.new(BridgeHome.HANDLE_TYPE, name,
                h.x, h.y, z, h.x + h.w - 1, h.y + h.h - 1, false)
            BridgeHome.handles[z] = handle
            made[#made + 1] = z
        end)
        if not ok then log("handle failed z" .. tostring(z) .. ": " .. tostring(err)) end
    end
    local z1, z2 = BridgeData.homeRange(h, all)
    log(string.format("zones home z%s..z%s all=%s floors=%s", tostring(z1), tostring(z2),
        all and "on" or "off", table.concat(made, ",")))
    purgeStrayZones(BridgeHome.HANDLE_TYPE, BridgeHome.handles)
end


function BridgeHome.get()
    if BridgeData == nil or Bridge == nil then return nil end
    return BridgeData.homeOf(Bridge.store)
end


function BridgeHome.hasFloor(h, z)
    if type(h) ~= "table" or z == nil then return false end
    local key = string.format("%d:%d:%d:%d:%d:%d", h.x, h.y, h.z, h.w, h.h, math.floor(z))
    local hit = floorCache[key]
    if hit ~= nil then return hit end
    local cell = nil
    pcall(function() cell = getCell() end)
    if cell == nil then return false end
    local yes = false
    pcall(function()
        for x = h.x, h.x + h.w - 1 do
            if yes then return end
            for y = h.y, h.y + h.h - 1 do
                local sq = cell:getGridSquare(x, y, math.floor(z))
                if sq ~= nil and sq:getFloor() then yes = true return end
            end
        end
    end)
    floorCache[key] = yes
    return yes
end


function BridgeHome.includedFloors(h, allFloors)
    if type(h) ~= "table" then return {} end
    local key = BridgeHome.homeKey(h) .. (allFloors and ":1" or ":0")
    local hit = includedCache[key]
    if hit ~= nil then return hit end
    local z1, z2 = BridgeData.homeRange(h, allFloors)
    local out = {}
    if z1 ~= nil then
        for z = z1, z2 do
            if z == h.z or BridgeHome.hasFloor(h, z) then out[#out + 1] = z end
        end
    end
    includedCache[key] = out
    return out
end


function BridgeHome.windowFor(minZ, maxZ, selectedZ, cap)
    minZ = math.floor(tonumber(minZ) or 0)
    maxZ = math.floor(tonumber(maxZ) or minZ)
    selectedZ = math.floor(tonumber(selectedZ) or minZ)
    cap = math.floor(tonumber(cap) or BridgeData.HOME_MAX_FLOORS)
    if cap < 1 then cap = 1 end
    if maxZ < minZ then return selectedZ, selectedZ end
    local span = maxZ - minZ + 1
    if span <= cap then return minZ, maxZ end
    local low = selectedZ - math.floor((cap - 1) / 2)
    local high = low + cap - 1
    if low < minZ then
        low = minZ
        high = minZ + cap - 1
    end
    if high > maxZ then
        high = maxZ
        low = maxZ - cap + 1
    end
    return low, high
end


function BridgeHome.computeRange(h)
    if type(h) ~= "table" then return nil end
    local cell = nil
    pcall(function() cell = getCell() end)
    if cell == nil then
        log(string.format("range: cell not loaded for %d,%d z%d, deferring", h.x, h.y, h.z))
        return nil
    end

    local counts, order = {}, {}
    for x = h.x, h.x + h.w - 1 do
        for y = h.y, h.y + h.h - 1 do
            local sq = nil
            pcall(function() sq = cell:getGridSquare(x, y, h.z) end)
            if sq ~= nil then
                local b = nil
                local doors = rawget(_G, "BridgeDoors")
                if type(doors) == "table" and type(doors.buildingOf) == "function" then
                    local ok, found = pcall(doors.buildingOf, sq)
                    if ok then b = found end
                end
                if b == nil then pcall(function() b = sq:getBuilding() end) end
                if b ~= nil then
                    if counts[b] == nil then
                        counts[b] = 0
                        order[#order + 1] = b
                    end
                    counts[b] = counts[b] + 1
                end
            end
        end
    end

    local best, bestCount = nil, 0
    for index = 1, #order do
        local b = order[index]
        if (counts[b] or 0) > bestCount then
            best, bestCount = b, counts[b]
        end
    end

    local ownerBld = nil
    pcall(function()
        local red = BridgeData.owner()
        local sq = red ~= nil and red:getCurrentSquare() or nil
        if sq ~= nil and sq:getZ() == h.z
                and sq:getX() >= h.x and sq:getX() <= h.x + h.w - 1
                and sq:getY() >= h.y and sq:getY() <= h.y + h.h - 1 then
            ownerBld = sq:getBuilding()
        end
    end)
    if ownerBld ~= nil and counts[ownerBld] ~= nil then best = ownerBld end

    local z1, z2, rangeBld = h.z, h.z, nil
    local fromBuilding = false
    if best ~= nil then
        local def = nil
        pcall(function() def = best:getDef() end)
        if def ~= nil then
            local minZ, maxZ = nil, nil
            pcall(function() minZ, maxZ = def:getMinLevel(), def:getMaxLevel() end)
            if minZ ~= nil and maxZ ~= nil and h.z >= minZ and h.z <= maxZ then
                z1, z2 = BridgeHome.windowFor(minZ, maxZ, h.z, BridgeData.HOME_MAX_FLOORS)
                local id = nil
                pcall(function() id = tostring(def:getIDString()) end)
                if id == nil or id == "" or id == "0" or id == "nil" then
                    id = nil
                    pcall(function() id = tostring(best:getID()) end)
                    if id == "0" or id == "nil" then id = nil end
                end
                rangeBld = id
                fromBuilding = true
                log(string.format("range: building %s levels %s..%s -> z%d..z%d at z%d",
                    tostring(id), tostring(minZ), tostring(maxZ), z1, z2, h.z))
            else
                log(string.format("range: building levels %s..%s do not cover z%d, using floor scan",
                    tostring(minZ), tostring(maxZ), h.z))
            end
        else
            log("range: building without a definition, using floor scan")
        end
    else
        log("range: no building under the footprint, using floor scan")
    end

    local up, down = true, true
    while (z2 - z1 + 1) < BridgeData.HOME_MAX_FLOORS and (up or down) do
        if up then
            if BridgeHome.hasFloor(h, z2 + 1) then z2 = z2 + 1 else up = false end
        end
        if (z2 - z1 + 1) < BridgeData.HOME_MAX_FLOORS and down then
            if BridgeHome.hasFloor(h, z1 - 1) then z1 = z1 - 1 else down = false end
        end
    end
    if fromBuilding then
        log(string.format("range: building scan -> z%d..z%d (base z%d)", z1, z2, h.z))
    else
        log(string.format("range: floor scan -> z%d..z%d (base z%d)", z1, z2, h.z))
    end
    return z1, z2, rangeBld
end


function BridgeHome.inArea(x, y, z, margin)
    local h = BridgeHome.get()
    if h == nil or x == nil or y == nil or z == nil then return false end
    return BridgeData.homeHas(h, x, y, z, margin, BridgeHome.allFloorsOn()) == true
end


function BridgeHome.contains(x, y, z, margin)
    if not BridgeHome.inArea(x, y, z, margin) then return false end
    local h = BridgeHome.get()
    local sq = nil
    pcall(function()
        local cell = getCell()
        if cell ~= nil then sq = cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z)) end
    end)
    return BridgeData.homeBuildingOk(h, sq)
end


function BridgeHome.center()
    local h = BridgeHome.get()
    if h == nil then return nil end
    return h.x + h.w / 2, h.y + h.h / 2, h.z
end


function BridgeHome.anchor(preferZ)
    local raw = BridgeHome.get()
    if type(raw) ~= "table" then return nil end
    local h = BridgeData.cleanHome(raw)
    if h == nil then return nil end
    local cell = nil
    pcall(function() cell = getCell() end)
    if cell == nil then return nil end

    local wantZ = nil
    if preferZ ~= nil then wantZ = math.floor(tonumber(preferZ) or h.z) end
    if wantZ == nil or not BridgeHome.hasFloor(h, wantZ) then wantZ = h.z end
    if wantZ == nil then return nil end

    local key = BridgeHome.homeKey(h) .. ":" .. tostring(wantZ)
    local cached = anchorCache[key]
    if cached ~= nil then
        local sq = nil
        pcall(function() sq = cell:getGridSquare(cached.x, cached.y, cached.z) end)
        if sq ~= nil then
            local ok = sq:canStand() == true
            if ok and not BridgeHome.contains(cached.x, cached.y, cached.z, 0) then ok = false end
            if ok and Bridge ~= nil and Bridge.standSquareOk ~= nil then
                pcall(function() ok = Bridge.standSquareOk(sq) == true end)
            end
            if ok then return cached.x, cached.y, cached.z end
        end
        anchorCache[key] = nil
    end

    local function usable(x, y, z)
        local sq = nil
        pcall(function() sq = cell:getGridSquare(x, y, z) end)
        if sq == nil then return nil end
        local ok = false
        pcall(function() ok = sq:canStand() == true and sq:isFree(false) == true end)
        if not ok then return nil end
        if not BridgeHome.contains(x, y, z, 0) then return nil end
        if Bridge ~= nil and Bridge.standSquareOk ~= nil then
            local walk = false
            pcall(function() walk = Bridge.standSquareOk(sq) == true end)
            if not walk then return nil end
        end
        return { x = x, y = y, z = z }
    end

    local cx, cy = h.x + h.w / 2 - 0.5, h.y + h.h / 2 - 0.5
    local maxR = math.floor(math.max(h.w, h.h) / 2) + 2
    for r = 0, maxR do
        local best, bestD = nil, nil
        for dx = -r, r do
            for dy = -r, r do
                if math.abs(dx) == r or math.abs(dy) == r then
                    local got = usable(math.floor(cx + dx), math.floor(cy + dy), wantZ)
                    if got ~= nil then
                        local d = dx * dx + dy * dy
                        if bestD == nil or d < bestD then best, bestD = got, d end
                    end
                end
            end
        end
        if best ~= nil then
            anchorCache[key] = best
            return best.x, best.y, best.z
        end
    end

    local floors = BridgeHome.includedFloors(h, BridgeHome.allFloorsOn())
    for i = 1, #floors do
        local z = floors[i]
        if z ~= wantZ then
            for y = h.y, h.y + h.h - 1 do
                for x = h.x, h.x + h.w - 1 do
                    local got = usable(x, y, z)
                    if got ~= nil then
                        anchorCache[key] = got
                        return got.x, got.y, got.z
                    end
                end
            end
        end
    end
    return nil
end


function BridgeHome.statusText()
    local h = BridgeHome.get()
    if h == nil then return tr("HomeNone") end
    local all = BridgeHome.allFloorsOn()
    local z1, z2 = BridgeData.homeRange(h, all)
    if BridgeHome.allFloorsPending(h) then
        local out = nil
        pcall(function() out = getText("IGUI_NotAlone_HomeAllFloorsPending") end)
        if out == nil or out == "" or out == "IGUI_NotAlone_HomeAllFloorsPending" then
            out = "All floors pending: reset the home to include every floor"
        end
        return out .. "  " .. string.format("%d, %d  z%d  %dx%d", h.x, h.y, h.z, h.w, h.h)
    end
    if all and z2 ~= nil and z2 > z1 then
        local out = nil
        pcall(function() out = getText("IGUI_NotAlone_HomeStatusRange", h.x, h.y, z1, z2, h.w, h.h) end)
        if out == nil or out == "" or out == "IGUI_NotAlone_HomeStatusRange" then
            out = string.format("Home: %d, %d  z%d..z%d  %dx%d", h.x, h.y, z1, z2, h.w, h.h)
        end
        return out
    end
    local out = nil
    pcall(function() out = getText("IGUI_NotAlone_HomeStatus", h.x, h.y, h.z, h.w, h.h) end)
    if out == nil or out == "" or out == "IGUI_NotAlone_HomeStatus" then
        out = string.format("Home: %d, %d  z%d  %dx%d", h.x, h.y, h.z, h.w, h.h)
    end
    return out
end



BridgeHome.lockCount = 0
BridgeHome.lockPrev = nil

local function acquireLock()
    if BridgeHome.lockCount == 0 then
        BridgeHome.lockPrev = ISWorldObjectContextMenu.disableWorldMenu
        ISWorldObjectContextMenu.disableWorldMenu = true
    end
    BridgeHome.lockCount = BridgeHome.lockCount + 1
end

local function releaseLock()
    if BridgeHome.lockCount <= 0 then return end
    BridgeHome.lockCount = BridgeHome.lockCount - 1
    if BridgeHome.lockCount == 0 then
        ISWorldObjectContextMenu.disableWorldMenu = BridgeHome.lockPrev
        BridgeHome.lockPrev = nil
    end
end



local SelectUI = ISPanelJoypad:derive("BridgeHomeSelect")
BridgeHome.SelectUI = SelectUI

BridgeHome.select = nil

function SelectUI:pickSquare()
    local mx, my = getMouseX(), getMouseY()
    local x = math.floor(screenToIsoX(self.playerNum, mx, my, self.level))
    local y = math.floor(screenToIsoY(self.playerNum, mx, my, self.level))
    return getCell():getGridSquare(x, y, self.level), x, y
end

function SelectUI:bounds()
    if self.startX == nil or self.endX == nil then return nil end
    return { x1 = math.min(self.startX, self.endX), y1 = math.min(self.startY, self.endY),
             x2 = math.max(self.startX, self.endX), y2 = math.max(self.startY, self.endY), z = self.level }
end


function SelectUI:reason(b)
    if b == nil then return "HomeTooSmall" end
    local w = b.x2 - b.x1 + 1
    local h = b.y2 - b.y1 + 1
    local minSide, maxSide = BridgeData.homeLimits()
    if self.mode == "pile" then
        if w < 1 or h < 1 then return "HomeTooSmall" end
        if w > BridgeData.CORPSE_MAX or h > BridgeData.CORPSE_MAX then return "HomeTooBig" end
        return nil
    end
    if w < minSide or h < minSide then return "HomeTooSmall" end
    if w > maxSide or h > maxSide then return "HomeTooBig" end
    return nil
end

function SelectUI:valid(b)
    return self:reason(b) == nil
end

function SelectUI:releaseControllerFocus()
    if self.playerNum ~= nil and getJoypadFocus(self.playerNum) == self then
        local joypad = getJoypadData(self.playerNum)
        if joypad ~= nil then
            while joypad.prevfocus == self do
                joypad.prevfocus = joypad.prevprevfocus
                joypad.prevprevfocus = nil
            end
        end
        setPrevFocusForPlayer(self.playerNum)
        if joypad ~= nil then updateJoypadFocus(joypad) end
    end
    self.joypadFocus = nil
    self.controller = false
end


function SelectUI:close()
    if self.closed then return end
    self.closed = true
    self:releaseControllerFocus()
    self:setVisible(false)
    self:removeFromUIManager()
    if BridgeHome.select == self then BridgeHome.select = nil end
    releaseLock()
    pcall(function() self.playerObj:setSeeDesignationZone(self.prevSee) end)
end


function SelectUI:showReason(key)
    local text = nil
    if key == "HomeTooSmall" or key == "HomeTooBig" then
        local minSide, maxSide = BridgeData.homeLimits()
        if self.mode == "pile" then minSide, maxSide = 1, BridgeData.CORPSE_MAX end
        text = tr(key, key == "HomeTooSmall" and minSide or maxSide)
    else
        text = tr(key)
    end
    local modal = ISModalDialog:new(0, 0, 340, 120, text, false, nil, nil)
    if modal == nil then return end
    modal:initialise()
    modal:addToUIManager()
    modal.moveWithMouse = true
    if self.controller and getJoypadData(self.playerNum) ~= nil then
        modal:centerOnScreen(self.playerNum)
        modal.prevFocus = self
        setJoypadFocus(self.playerNum, modal)
        updateJoypadFocus(getJoypadData(self.playerNum))
    end
end


function SelectUI:apply(rect)
    if self.mode == "pile" then
        Bridge.saveCorpseSpot(rect)
    else
        Bridge.setHome(rect)
    end
    BridgeHome.syncHandle()
    self:close()
    pcall(function()
        if BridgeMenu ~= nil and BridgeMenu.isPresent() and BridgeMenu.inTalkRange() then
            Bridge.speakAck(self.mode == "pile" and "CorpsePileSet" or "HomeSet")
        end
        Bridge.noteEvent("home_set", self.mode == "pile" and "pile" or "home")
    end)
end


function SelectUI:confirmReplace(rect)
    self.pending = rect
    local key = self.mode == "pile" and "CorpsePileReplaceConfirm" or "HomeReplaceConfirm"
    local modal = ISModalDialog:new(0, 0, 340, 140, tr(key), true, self, SelectUI.onReplaceDone)
    if modal == nil then return end
    modal:initialise()
    modal:addToUIManager()
    modal.moveWithMouse = true
    if self.controller and getJoypadData(self.playerNum) ~= nil then
        modal:centerOnScreen(self.playerNum)
        modal.prevFocus = self
        setJoypadFocus(self.playerNum, modal)
        updateJoypadFocus(getJoypadData(self.playerNum))
    end
end

function SelectUI:onReplaceDone(button)
    if button == nil or button.internal ~= "YES" then
        self.pending = nil
        return
    end
    local rect = self.pending
    self.pending = nil
    if rect ~= nil then self:apply(rect) end
end


local function consumesMouse(ui)
    local consumes = true
    pcall(function() consumes = ui:isConsumeMouseEvents() ~= false end)
    return consumes
end

local function overOtherUI(self)
    local mx, my = getMouseX(), getMouseY()
    local tip = nil
    pcall(function() tip = UIManager.getToolTip() end)
    local yes = false
    pcall(function()
        local uis = UIManager.getUI()
        for i = uis:size() - 1, 0, -1 do
            local ui = uis:get(i)
            if ui ~= nil and ui ~= self and ui ~= tip and consumesMouse(ui)
                    and ui:isVisible() and ui:isPointOver(mx, my) then
                yes = true
                return
            end
        end
    end)
    return yes
end

function SelectUI:anchorAt(wx, wy)
    local sq = getCell():getGridSquare(wx, wy, self.level)
    if sq == nil or not sq:getFloor() then return end
    self.startX, self.startY = wx, wy
    self.endX, self.endY = wx, wy
    self.dragging = true
end

function SelectUI:confirmSelection()
    if not self.dragging then return true end
    self.dragging = false
    local b = self:bounds()
    self.startX, self.startY, self.endX, self.endY = nil, nil, nil, nil
    if b == nil then return true end
    local reason = self:reason(b)
    if reason ~= nil then
        self:showReason(reason)
        return true
    end
    local rect = { x = b.x1, y = b.y1, z = b.z, w = b.x2 - b.x1 + 1, h = b.y2 - b.y1 + 1 }
    local exists = false
    if self.mode == "pile" then
        exists = BridgeData.corpseSpotOf(Bridge.store) ~= nil
    else
        exists = BridgeHome.get() ~= nil
    end
    if exists then
        self:confirmReplace(rect)
        return true
    end
    self:apply(rect)
    return true
end

function SelectUI:cancelSelection()
    self:close()
end

function SelectUI:onMouseDownOutside(x, y)
    if overOtherUI(self) then return true end
    if self.controller then self:releaseControllerFocus() end
    local sq, wx, wy = self:pickSquare()
    if sq == nil or not sq:getFloor() then return true end
    self:anchorAt(wx, wy)
    return true
end

function SelectUI:onMouseMoveOutside(dx, dy)
    local sq, wx, wy = self:pickSquare()
    if self.dragging and sq ~= nil then
        self.endX, self.endY = wx, wy
    end
    return true
end

function SelectUI:onMouseUpOutside(x, y)
    if not self.dragging then return true end
    if overOtherUI(self) then
        self.dragging = false
        self.startX, self.startY, self.endX, self.endY = nil, nil, nil, nil
        return true
    end
    return self:confirmSelection()
end

function SelectUI:onRightMouseDownOutside(x, y)
    self:cancelSelection()
    return true
end

function SelectUI:joypadSquareAt(x, y)
    return getCell():getGridSquare(x, y, self.level)
end

function SelectUI:joypadStep(dx, dy)
    local fromX = self.joypadWorldX
    local fromY = self.joypadWorldY
    if self.startX ~= nil and self.endX ~= nil and self.endY ~= nil then
        fromX = self.endX
        fromY = self.endY
    end
    local x = fromX + dx
    local y = fromY + dy
    local sq = self:joypadSquareAt(x, y)
    if sq == nil then return end
    if not sq:getFloor() then return end
    if self.startX == nil then
        self.joypadWorldX, self.joypadWorldY = x, y
    else
        self.endX, self.endY = x, y
    end
end

function SelectUI:padPress()
    if self.startX == nil then
        self:anchorAt(self.joypadWorldX, self.joypadWorldY)
        self.holdA = self.dragging == true
    else
        self.holdA = false
        self:confirmSelection()
    end
end

function SelectUI:padRelease()
    if not self.holdA then return end
    self.holdA = false
    if self.startX ~= nil and (self.endX ~= self.startX or self.endY ~= self.startY) then
        self:confirmSelection()
    end
end

function SelectUI:onGainJoypadFocus(joypadData)
    ISPanelJoypad.onGainJoypadFocus(self, joypadData)
    self.joypadFocus = joypadData
end

function SelectUI:onLoseJoypadFocus(joypadData)
    if self.joypadFocus ~= nil then self.joypadFocus = nil end
    ISPanelJoypad.onLoseJoypadFocus(self, joypadData)
end

function SelectUI:onJoypadDirUp(joypadData)
    self:joypadStep(0, -1)
end

function SelectUI:onJoypadDirDown(joypadData)
    self:joypadStep(0, 1)
end

function SelectUI:onJoypadDirLeft(joypadData)
    self:joypadStep(-1, 0)
end

function SelectUI:onJoypadDirRight(joypadData)
    self:joypadStep(1, 0)
end

function SelectUI:onJoypadDown(button, joypadData)
    if button == Joypad.AButton then
        self:padPress()
        return
    end
    if button == Joypad.BButton then
        self:cancelSelection()
    end
end

function SelectUI:onJoypadButtonReleased(button, joypadData)
    if button == Joypad.AButton then
        self:padRelease()
    end
end

function SelectUI:prerender()
    if self.closed then return end
    local sq, wx, wy = nil, nil, nil
    if self.joypadFocus ~= nil then
        wx, wy = self.joypadWorldX, self.joypadWorldY
        sq = getCell():getGridSquare(wx, wy, self.level)
    else
        sq, wx, wy = self:pickSquare()
    end
    local b = self:bounds()
    if b ~= nil then
        local ok = self:valid(b)
        addAreaHighlightForPlayer(self.playerNum, b.x1, b.y1, b.x2 + 1, b.y2 + 1, b.z,
            ok and SEL_R or BAD_R, ok and SEL_G or BAD_G, ok and SEL_B or BAD_B, SEL_A)
    elseif sq ~= nil then
        addAreaHighlightForPlayer(self.playerNum, wx, wy, wx + 1, wy + 1, self.level, SEL_R, SEL_G, SEL_B, 0.55)
    end
end


function SelectUI:new(playerObj, mode)
    local o = ISPanelJoypad.new(self, -1000, -1000, 1, 1)
    o.playerObj = playerObj
    o.mode = mode or "home"
    o.playerNum = playerObj:getPlayerNum()
    local sq = nil
    pcall(function() sq = playerObj:getCurrentSquare() end)
    o.level = sq ~= nil and sq:getZ() or playerObj:getZ()
    o.dragging = false
    o.closed = false
    o.background = false
    o.border = false
    o.joypadWorldX = sq ~= nil and sq:getX() or math.floor(playerObj:getX())
    o.joypadWorldY = sq ~= nil and sq:getY() or math.floor(playerObj:getY())
    o.joypadFocus = nil
    o.controller = false
    o.holdA = false
    o.prevSee = nil
    pcall(function()
        o.prevSee = playerObj:isSeeDesignationZone()
        playerObj:setSeeDesignationZone(true)
    end)
    return o
end


function BridgeHome.beginSelect(playerObj, mode)
    if playerObj == nil then playerObj = BridgeData.owner() end
    if playerObj == nil then return nil end
    if BridgeHome.select ~= nil then BridgeHome.select:close() end
    local ui = SelectUI:new(playerObj, mode)
    BridgeHome.select = ui
    acquireLock()
    ui:initialise()
    ui:addToUIManager()
    local joypad = getJoypadData(ui.playerNum)
    local mouseRecent = true
    pcall(function() mouseRecent = wasMouseActiveMoreRecentlyThanJoypad() == true end)
    if joypad ~= nil and not mouseRecent then
        ui.controller = true
        setJoypadFocus(ui.playerNum, ui)
        ui.joypadFocus = joypad
        updateJoypadFocus(joypad)
    end
    log("selection begun mode=" .. tostring(ui.mode))
    return ui
end


function BridgeHome.requestSet(playerObj, mode)
    if playerObj == nil then playerObj = BridgeData.owner() end
    return BridgeHome.beginSelect(playerObj, mode)
end


function BridgeHome.onAllFloorsChanged(selected)
    BridgeHome.invalidate()
    BridgeHome.pendingAllFloors = false
    log("all floors " .. (selected == true and "on" or "off"))
    if selected ~= true then
        BridgeHome.syncHandle()
        return true
    end
    local h = BridgeHome.get()
    if h == nil then
        BridgeHome.syncHandle()
        return true
    end
    local stored = BridgeData.cleanHome(h) or h
    local z1, z2, bld = BridgeHome.computeRange(stored)
    local clean = nil
    if z1 ~= nil then
        clean = BridgeData.cleanHome({ x = stored.x, y = stored.y, z = stored.z,
            w = stored.w, h = stored.h, z1 = z1, z2 = z2, bld = bld })
    end
    if clean ~= nil and Bridge ~= nil and type(Bridge.saveHome) == "function" then
        log(string.format("all floors: range z%s..z%s bld=%s", tostring(z1), tostring(z2), tostring(bld)))
        Bridge.saveHome(clean)
    else
        log("all floors: no usable range, pending")
        BridgeHome.pendingAllFloors = true
    end
    BridgeHome.syncHandle()
    return true
end


function BridgeHome.selftest()
    local fails, ran = {}, 0
    local function check(name, condition)
        ran = ran + 1
        if not condition then fails[#fails + 1] = name end
    end

    local z1, z2 = BridgeHome.windowFor(-1, 2, 0, 6)
    check("basement window start", z1 == -1)
    check("basement window end", z2 == 2)

    z1, z2 = BridgeHome.windowFor(0, 5, 0, 6)
    check("six floor window", z1 == 0 and z2 == 5)

    z1, z2 = BridgeHome.windowFor(0, 9, 0, 6)
    check("bottom edge clipped", z1 == 0 and z2 == 5)
    z1, z2 = BridgeHome.windowFor(0, 9, 9, 6)
    check("top edge clipped", z1 == 4 and z2 == 9)
    z1, z2 = BridgeHome.windowFor(0, 9, 4, 6)
    check("selected inside window", z1 <= 4 and z2 >= 4 and (z2 - z1 + 1) == 6)

    local old = BridgeData.cleanHome({ x = 1, y = 2, z = 3, w = 12, h = 12 })
    check("old five field home", old ~= nil and old.z1 == nil and old.z2 == nil)
    check("has range false", BridgeHome.hasRange({ x = 1, y = 2, z = 3, w = 12, h = 12 }) == false)
    check("has range true", BridgeHome.hasRange({ x = 1, y = 2, z = 0, w = 12, h = 12, z1 = 0, z2 = 1 }) == true)

    local range = BridgeData.cleanHome({ x = 1, y = 2, z = 0, w = 12, h = 12, z1 = -1, z2 = 2 })
    check("range accepted", range ~= nil and range.z1 == -1 and range.z2 == 2)
    check("base outside range rejected",
        BridgeData.cleanHome({ x = 1, y = 2, z = 5, w = 12, h = 12, z1 = 0, z2 = 2 }) == nil)
    check("span over six rejected",
        BridgeData.cleanHome({ x = 1, y = 2, z = 0, w = 12, h = 12, z1 = -3, z2 = 3 }) == nil)
    check("one range field rejected",
        BridgeData.cleanHome({ x = 1, y = 2, z = 0, w = 12, h = 12, z1 = 0 }) == nil)

    local home = { x = 10, y = 10, z = 0, w = 4, h = 4, z1 = -1, z2 = 2 }
    check("off base floor", BridgeData.homeHas(home, 10, 10, 0, 0, false) == true)
    check("off other floor", BridgeData.homeHas(home, 10, 10, 1, 0, false) == false)
    check("on other floor", BridgeData.homeHas(home, 10, 10, 1, 0, true) == true)
    check("on outside range", BridgeData.homeHas(home, 10, 10, 3, 0, true) == false)
    check("margin edge", BridgeData.homeHas(home, 14, 10, 0, 1, false) == true)
    check("margin outside", BridgeData.homeHas(home, 15, 10, 0, 1, false) == false)

    local point = BridgeData.cleanCorpseSpot({ x = 1, y = 2, z = 0 })
    check("corpse point 1x1", point ~= nil and point.w == 1 and point.h == 1)
    local pile = BridgeData.cleanCorpseSpot({ x = 1, y = 2, z = 0, w = 3, h = 2 })
    check("corpse rect kept", pile ~= nil and pile.w == 3 and pile.h == 2)
    check("corpse inside", BridgeData.corpseHas(pile, 3, 3, 0, 0) == true)
    check("corpse outside", BridgeData.corpseHas(pile, 4, 3, 0, 0) == false)
    check("corpse wrong floor", BridgeData.corpseHas(pile, 2, 2, 1, 0) == false)

    if #fails == 0 then return string.format("homeselftest PASS (%d checks)", ran) end
    return string.format("homeselftest FAIL (%d of %d): %s", #fails, ran, table.concat(fails, "; "))
end


local function clearDone(target, button)
    if button == nil or button.internal ~= "YES" then return end
    Bridge.clearHome()
    BridgeHome.syncHandle()
end


function BridgeHome.confirmClear(playerObj)
    local modal = ISModalDialog:new(0, 0, 340, 140, tr("HomeClearConfirm"), true, nil, clearDone)
    if modal == nil then return end
    modal:initialise()
    modal:addToUIManager()
    modal.moveWithMouse = true
end

local function clearMarksDone(target, button)
    if button == nil or button.internal ~= "YES" then return end
    if BridgeDeposit ~= nil and type(BridgeDeposit.clearMarks) == "function" then BridgeDeposit.clearMarks() end
end

function BridgeHome.confirmClearMarks()
    local modal = ISModalDialog:new(0, 0, 340, 140, tr("ClearMarksConfirm"), true, nil, clearMarksDone)
    if modal == nil then return end
    modal:initialise()
    modal:addToUIManager()
    modal.moveWithMouse = true
end



BridgeHomeTab = ISPanel:derive("BridgeHomeTab")

function BridgeHomeTab.heightFor(width)
    uiFonts()
    local fontS = FONT_S
    local btnH = fontS + 6
    local HEADER_H = fontS + 6
    local CARD_PAD = PAD
    local CARD_GAP = PAD
    local ROW_STEP = btnH + 2
    local zoneH = HEADER_H + CARD_PAD + fontS + CARD_PAD + ROW_STEP + btnH + CARD_PAD
    local storageH = HEADER_H + CARD_PAD + btnH + CARD_PAD
    local behaviorH = HEADER_H + CARD_PAD + ROW_STEP * 2 + btnH + CARD_PAD
    return PAD + zoneH + CARD_GAP + storageH + CARD_GAP + behaviorH
end

function BridgeHomeTab:createChildren()
    ISPanel.createChildren(self)
    uiFonts()
    local fontS = FONT_S
    local btnH = fontS + 6
    local HEADER_H = fontS + 6
    local CARD_PAD = PAD
    local CARD_GAP = PAD
    local BTN_GAP = 4
    local ROW_STEP = btnH + 2
    self.btnH = btnH
    self.headerH = HEADER_H
    local cardX = PAD
    local cardW = self.width - PAD * 2
    local innerX = cardX + CARD_PAD
    local innerW = cardW - CARD_PAD * 2
    local right = innerX + innerW

    local function btnW(key)
        local w = 0
        pcall(function() w = getTextManager():MeasureStringX(FONT_BODY, tr(key)) end)
        return w + PAD * 2
    end

    local function styleButton(btn, kind)
        if kind == "set" then
            btn.backgroundColor = { r = 0.20, g = 0.32, b = 0.45, a = 0.85 }
            btn.borderColor = { r = 0.35, g = 0.50, b = 0.65, a = 0.9 }
        elseif kind == "clear" then
            btn.backgroundColor = { r = 0.42, g = 0.12, b = 0.12, a = 0.85 }
            btn.borderColor = { r = 0.65, g = 0.25, b = 0.25, a = 0.9 }
        elseif kind == "mark" then
            btn.backgroundColor = { r = 0.18, g = 0.34, b = 0.30, a = 0.85 }
            btn.borderColor = { r = 0.35, g = 0.58, b = 0.50, a = 0.9 }
        end
        btn.textColor = { r = 1, g = 1, b = 1, a = 1 }
    end

    local function placePair(y, key1, cb1, kind1, key2, cb2, kind2)
        local w1, w2 = btnW(key1), btnW(key2)
        local x1 = innerX
        local x2 = right - w2
        if x1 + w1 + BTN_GAP > x2 then x1 = math.max(innerX, x2 - BTN_GAP - w1) end
        local b1 = ISButton:new(x1, y, w1, btnH, tr(key1), self, cb1)
        b1:initialise()
        b1:instantiate()
        styleButton(b1, kind1)
        self:addChild(b1)
        local b2 = ISButton:new(x2, y, w2, btnH, tr(key2), self, cb2)
        b2:initialise()
        b2:instantiate()
        styleButton(b2, kind2)
        self:addChild(b2)
        return b1, b2
    end

    local function placeEqualPair(y, key1, cb1, kind1, key2, cb2, kind2)
        local gap = PAD
        local w = math.floor((innerW - gap) / 2)
        local x1 = innerX
        local x2 = innerX + w + gap
        local b1 = ISButton:new(x1, y, w, btnH, tr(key1), self, cb1)
        b1:initialise()
        b1:instantiate()
        styleButton(b1, kind1)
        self:addChild(b1)
        local b2 = ISButton:new(x2, y, w, btnH, tr(key2), self, cb2)
        b2:initialise()
        b2:instantiate()
        styleButton(b2, kind2)
        self:addChild(b2)
        return b1, b2
    end

    local y = PAD
    self.zoneCardY = y
    local zoneTop = y
    y = y + HEADER_H + CARD_PAD
    self.statusY = y
    y = y + fontS + CARD_PAD
    self.zoneRow1Y = y
    self.setBtn, self.clearBtn = placeEqualPair(y, "HomeSetHome", BridgeHomeTab.onSet, "set", "HomeClear", BridgeHomeTab.onClear, "clear")
    y = y + ROW_STEP
    self.zoneRow2Y = y
    self.pileBtn, self.clearPileBtn = placeEqualPair(y, "HomeSetCorpsePile", BridgeHomeTab.onSetPile, "set", "HomeClearCorpsePile", BridgeHomeTab.onClearPile, "clear")
    y = y + btnH + CARD_PAD
    self.zoneCardH = y - zoneTop
    y = y + CARD_GAP

    self.storageCardY = y
    local storageTop = y
    y = y + HEADER_H + CARD_PAD
    self.storageRowY = y
    self.markAllBtn, self.clearMarksBtn = placePair(y, "MarkAllHome", BridgeHomeTab.onMarkAll, "mark", "ClearMarks", BridgeHomeTab.onClearMarks, "clear")
    self.markAllBtn.tooltip = tr("MarkAllHomeTip")
    self.clearMarksBtn.tooltip = tr("ClearMarksTip")
    y = y + btnH + CARD_PAD
    self.storageCardH = y - storageTop
    y = y + CARD_GAP

    self.behaviorCardY = y
    local behaviorTop = y
    y = y + HEADER_H + CARD_PAD
    self.behaviorRowY = {}

    local function tick(key, cb, tip, row)
        local t = ISTickBox:new(right - btnH, row, btnH, btnH, "", self, cb, key)
        t:initialise()
        t:instantiate()
        t:addOption("")
        t.tooltip = tr(tip)
        self:addChild(t)
        return t
    end

    self.behaviorRowY[1] = y
    self.resTick = tick("homeResources", BridgeHomeTab.onResourceTick, "OptHomeResourcesTip", y)
    y = y + ROW_STEP
    self.behaviorRowY[2] = y
    self.ammoTick = tick("homeAmmo", BridgeHomeTab.onAmmoTick, "OptHomeAmmoTip", y)
    y = y + ROW_STEP
    self.behaviorRowY[3] = y
    self.allTick = tick("homeAllFloors", BridgeHomeTab.onAllTick, "OptHomeAllFloorsTip", y)
    y = y + btnH + CARD_PAD
    self.behaviorCardH = y - behaviorTop
end

function BridgeHomeTab:onResourceTick(index, selected, key)
    if Bridge ~= nil and type(Bridge.setOption) == "function" then Bridge.setOption(key, selected == true) end
end

function BridgeHomeTab:onAmmoTick(index, selected, key)
    if Bridge ~= nil and type(Bridge.setOption) == "function" then Bridge.setOption(key, selected == true) end
end

function BridgeHomeTab:onAllTick(index, selected, key)
    if Bridge ~= nil and type(Bridge.setOption) == "function" then Bridge.setOption(key, selected == true) end
    pcall(BridgeHome.onAllFloorsChanged, selected == true)
end

function BridgeHomeTab:onSet()
    BridgeHome.requestSet(BridgeData.owner())
end

function BridgeHomeTab:onClear()
    BridgeHome.confirmClear(BridgeData.owner())
end

function BridgeHomeTab:onSetPile()
    BridgeHome.requestSet(BridgeData.owner(), "pile")
end

function BridgeHomeTab:onClearPile()
    Bridge.clearCorpseSpot()
    BridgeHome.syncHandle()
end

function BridgeHomeTab:onMarkAll()
    if BridgeDeposit ~= nil and type(BridgeDeposit.seedMarks) == "function" then BridgeDeposit.seedMarks() end
end

function BridgeHomeTab:onClearMarks()
    BridgeHome.confirmClearMarks()
end

function BridgeHomeTab:prerender()
    ISPanel.prerender(self)
    if Bridge == nil or Bridge.store == nil then return end
    local h = BridgeHome.get()
    local has = h ~= nil
    if self.clearBtn ~= nil and self.clearBtn.enable ~= has then self.clearBtn:setEnable(has) end
    if self.clearPileBtn ~= nil then
        local canClearPile = BridgeData.corpseSpotOf(Bridge.store) ~= nil
        if self.clearPileBtn.enable ~= canClearPile then self.clearPileBtn:setEnable(canClearPile) end
    end
    local marked = 0
    if BridgeDeposit ~= nil and type(BridgeDeposit.markedCount) == "function" then marked = BridgeDeposit.markedCount() end
    if self.markAllBtn ~= nil then
        local canMark = has
        if BridgeDeposit ~= nil and type(BridgeDeposit.homeMarkHere) == "function" then canMark = has and BridgeDeposit.homeMarkHere() end
        if self.markAllBtn.enable ~= canMark then self.markAllBtn:setEnable(canMark) end
    end
    if self.clearMarksBtn ~= nil then
        local canClear = marked > 0
        if self.clearMarksBtn.enable ~= canClear then self.clearMarksBtn:setEnable(canClear) end
    end
    if self.resTick ~= nil then
        local want = BridgeData.optionOf(Bridge.store, "homeResources")
        if self.resTick:isSelected(1) ~= want then self.resTick:setSelected(1, want) end
    end
    if self.ammoTick ~= nil then
        local want = BridgeData.optionOf(Bridge.store, "homeAmmo")
        if self.ammoTick:isSelected(1) ~= want then self.ammoTick:setSelected(1, want) end
    end
    if self.allTick ~= nil then
        local want = BridgeData.optionOf(Bridge.store, "homeAllFloors")
        if self.allTick:isSelected(1) ~= want then self.allTick:setSelected(1, want) end
    end
    local pn, see, pz = 0, false, nil
    pcall(function()
        local p = BridgeData.owner()
        if p ~= nil then
            pn = p:getPlayerNum()
            see = p:isSeeDesignationZone() == true
            pz = math.floor(p:getZ())
        end
    end)
    if not see then
        if h ~= nil then
            local floors = BridgeHome.includedFloors(h, BridgeHome.allFloorsOn())
            for index = 1, #floors do
                local z = floors[index]
                local r, g, b, a = HOME_R, HOME_G, HOME_B, HOME_A
                if pz ~= nil and z ~= pz then
                    r, g, b, a = floorColor(z - pz)
                end
                addAreaHighlightForPlayer(pn, h.x, h.y, h.x + h.w, h.y + h.h, z, r, g, b, a)
            end
        end
        local pile = BridgeData.corpseSpotOf(Bridge.store)
        local p = BridgeData.cleanCorpseSpot(pile)
        if p ~= nil and (pz == nil or p.z == pz) then
            addAreaHighlightForPlayer(pn, p.x, p.y, p.x + p.w, p.y + p.h, p.z,
                BAD_R, 0.55, 0.10, 0.35)
        end
    end
end

function BridgeHomeTab:render()
    if Bridge == nil or Bridge.store == nil then return end
    uiFonts()
    local fontS = FONT_S
    local HEADER_H = self.headerH or (fontS + 6)
    local CARD_PAD = PAD
    local cardX = PAD
    local cardW = self.width - PAD * 2
    local innerX = cardX + CARD_PAD

    local function card(y, h, title)
        self:drawRect(cardX, y, cardW, h, 0.4, 0.10, 0.13, 0.17)
        self:drawRectBorder(cardX, y, cardW, h, 0.55, 0.25, 0.30, 0.36)
        self:drawRect(cardX, y, cardW, HEADER_H, 1, 0.16, 0.20, 0.25)
        self:drawRectBorder(cardX, y, cardW, HEADER_H, 1, 0.25, 0.30, 0.36)
        self:drawText(title, cardX + CARD_PAD, y + math.floor((HEADER_H - fontS) / 2), 1, 1, 1, 1, FONT_BODY)
    end

    card(self.zoneCardY, self.zoneCardH, tr("HomeZoneSection"))
    self:drawText(BridgeHome.statusText(), innerX, self.statusY, 1, 1, 1, 1, FONT_BODY)

    local marked = 0
    if BridgeDeposit ~= nil and type(BridgeDeposit.markedCount) == "function" then marked = BridgeDeposit.markedCount() end
    card(self.storageCardY, self.storageCardH, tr("HomeStorageSection") .. " · " .. tr("MarkedCount", marked))
    card(self.behaviorCardY, self.behaviorCardH, tr("HomeBehaviorSection"))

    local labels = { "OptHomeResources", "OptHomeAmmo", "OptHomeAllFloors" }
    for i = 1, 3 do
        self:drawText(tr(labels[i]), innerX, self.behaviorRowY[i] + math.floor((self.btnH - fontS) / 2), 0.75, 0.75, 0.75, 1, FONT_BODY)
    end
end

function BridgeHomeTab:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o:noBackground()
    return o
end



if not BridgeHome._eventsHooked then
    BridgeHome._eventsHooked = true

    Events.OnKeyStartPressed.Add(function(key)
        if BridgeHome.select == nil then return end
        local esc = key == Keyboard.KEY_ESCAPE
        pcall(function() if getCore():isKey("Main Menu", key) then esc = true end end)
        if not esc then return end
        if BridgeHome.select ~= nil then BridgeHome.select:close() end
        GameKeyboard.eatKeyPress(key)
    end)

    Events.OnTick.Add(function()
        local ui = BridgeHome.select
        if ui == nil then return end
        local sq = nil
        pcall(function() sq = ui.playerObj ~= nil and ui.playerObj:getCurrentSquare() or nil end)
        if sq == nil or sq:getZ() ~= ui.level then
            pcall(function() ui:close() end)
        end
    end)

    Events.OnGameStart.Add(function()
        pcall(BridgeHome.syncHandle)
    end)

    if Events.OnDesignationZoneUpdatedNetwork ~= nil then
        Events.OnDesignationZoneUpdatedNetwork.Add(function()
            if BridgeHome.purging then return end
            pcall(BridgeHome.syncHandle)
        end)
    end
end

if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeHome] loaded") end

