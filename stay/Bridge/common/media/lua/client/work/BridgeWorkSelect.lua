require "ISUI/ISPanelJoypad"
require "ISUI/ISWorldObjectContextMenu"

BridgeWorkSelect = BridgeWorkSelect or {}

local function log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeWorkSelect] " .. tostring(text)) end end

local UI = ISPanelJoypad:derive("BridgeWorkSelectUI")
BridgeWorkSelect.UI = UI

BridgeWorkSelect.active = nil
BridgeWorkSelect.lockCount = 0
BridgeWorkSelect.lockPrev = nil
BridgeWorkSelect.MAX_SIDE = 40
BridgeWorkSelect.MAX_TREES = 80
BridgeWorkSelect.MAX_STAINS = 80
BridgeWorkSelect.MAX_PLANTS = 80
BridgeWorkSelect.MAX_LOOT_ITEMS = 80
BridgeWorkSelect.MAX_CORPSES = 40
BridgeWorkSelect.MAX_DOORS = 25
BridgeWorkSelect.MAX_WINDOWS = 25
BridgeWorkSelect.MAX_CURTAINS = 25
BridgeWorkSelect.MAX_LIGHTS = 25

local SCAN_TTL_MS = 120000

local function scanRect(b, pad)
    pad = pad or 0
    return { x1 = b.x1 - pad, y1 = b.y1 - pad, x2 = b.x2 + pad, y2 = b.y2 + pad, z = b.z }
end

local function scanSquares(b, pad)
    if b == nil then return {} end
    local out = nil
    pcall(function() out = BridgeWorkSelect.objectChunk(scanRect(b, pad), SCAN_TTL_MS) end)
    return out or {}
end

local function scanSquaresLive(b, pad)
    if b == nil then return {} end
    local out = nil
    pcall(function() out = BridgeWorkSelect.objectChunk(scanRect(b, pad), 0) end)
    return out or {}
end

BridgeWorkSelect.scanRect = scanRect
BridgeWorkSelect.scanSquares = scanSquares

local function acquireLock()
    if BridgeWorkSelect.lockCount == 0 then
        BridgeWorkSelect.lockPrev = ISWorldObjectContextMenu.disableWorldMenu
        ISWorldObjectContextMenu.disableWorldMenu = true
    end
    BridgeWorkSelect.lockCount = BridgeWorkSelect.lockCount + 1
end

local function releaseLock()
    if BridgeWorkSelect.lockCount <= 0 then return end
    BridgeWorkSelect.lockCount = BridgeWorkSelect.lockCount - 1
    if BridgeWorkSelect.lockCount == 0 then
        ISWorldObjectContextMenu.disableWorldMenu = BridgeWorkSelect.lockPrev
        BridgeWorkSelect.lockPrev = nil
    end
end

function UI:pickSquare()
    local mx, my = getMouseX(), getMouseY()
    local x = math.floor(screenToIsoX(self.playerNum, mx, my, self.level))
    local y = math.floor(screenToIsoY(self.playerNum, mx, my, self.level))
    return getCell():getGridSquare(x, y, self.level), x, y
end

function UI:bounds()
    if self.startX == nil or self.endX == nil then return nil end
    return { x1 = math.min(self.startX, self.endX), y1 = math.min(self.startY, self.endY),
             x2 = math.max(self.startX, self.endX), y2 = math.max(self.startY, self.endY), z = self.level }
end



function UI:countTargets(b)
    local key = b.x1 .. ":" .. b.y1 .. ":" .. b.x2 .. ":" .. b.y2 .. ":" .. b.z
    if self.countKey == key then return self.count or 0 end
    local def = BridgeWorkSelect.kinds[self.kind] or BridgeWorkSelect.kinds.chopTree
    local list = nil
    pcall(function() list = def.collect(b) end)
    self.countKey = key
    self.count = list ~= nil and #list or 0
    self.countList = list
    self.countListKey = key
    return self.count
end

function UI:valid(b)
    if b == nil then return false end
    local w = b.x2 - b.x1 + 1
    local h = b.y2 - b.y1 + 1
    local def = BridgeWorkSelect.kinds[self.kind] or BridgeWorkSelect.kinds.chopTree
    local side = def.maxSide or BridgeWorkSelect.MAX_SIDE
    if w > side or h > side then return false end


    if def.min ~= nil then
        local n = self:countTargets(b)
        return n >= def.min and n <= def.max
    end

    if w * h <= def.max then return true end


    return self:countTargets(b) <= def.max
end

function UI:quickValid(b)
    if b == nil then return false, true end
    local w = b.x2 - b.x1 + 1
    local h = b.y2 - b.y1 + 1
    local def = BridgeWorkSelect.kinds[self.kind] or BridgeWorkSelect.kinds.chopTree
    local side = def.maxSide or BridgeWorkSelect.MAX_SIDE
    if w > side or h > side then return false, true end
    if def.min == nil and w * h <= (def.max or math.huge) then return true, true end
    return true, false
end

function UI:close()
    if self.closed then return end
    self.closed = true
    self:releaseControllerFocus()
    self:setVisible(false)
    self:removeFromUIManager()
    if BridgeWorkSelect.active == self then BridgeWorkSelect.active = nil end
    releaseLock()
end

function UI:start(b)
    local def = BridgeWorkSelect.kinds[self.kind] or BridgeWorkSelect.kinds.chopTree
    local key = b.x1 .. ":" .. b.y1 .. ":" .. b.x2 .. ":" .. b.y2 .. ":" .. b.z
    local targets = nil
    if self.countListKey == key then targets = self.countList end
    self.countList, self.countListKey = nil, nil
    if targets == nil then targets = def.collect(b) end
    self:close()
    if #targets == 0 then
        if BridgeLog ~= nil and BridgeLog.on() then
            print("[BridgeWorkSelect] none " .. tostring(kind) .. " " .. tostring(def.noneSay))
        end
        if Bridge ~= nil then Bridge.speak(def.noneSay) end
        return
    end
    if #targets > def.max then
        if Bridge ~= nil then Bridge.speak("JobTooBig") end
        return
    end
    local doorMode = self.kind == "openDoors" and "open" or (self.kind == "closeDoors" and "close" or nil)
    if doorMode ~= nil then
        local pre = nil
        pcall(function() pre = BridgeTask.doorPreflight(targets, doorMode) end)
        if pre ~= nil and pre ~= "ok" then
            if Bridge ~= nil then
                if pre == "locked" then Bridge.speak("JobDoorLocked")
                elseif pre == "barricade" then Bridge.speak("JobDoorBarricaded")
                else Bridge.speak(def.noneSay) end
            end
            return
        end
    end
    BridgeWorkSelect.sortTargets(targets)
    local res = nil
    local doorKind = self.kind == "openDoors" or self.kind == "closeDoors"
    if doorKind and BridgeCar ~= nil and BridgeCar.isInside()
            and type(BridgeCar.startDoorTask) == "function" then
        res = BridgeCar.startDoorTask(self.kind, targets)
    elseif type(def.start) == "function" then
        res = def.start(targets)
    else
        res = BridgeTask.start(self.kind, targets)
    end
    log("area job " .. tostring(res) .. " kind=" .. tostring(self.kind) .. " targets=" .. tostring(#targets))
end

function UI:startMove(sq)
    local targets = self.pendingTargets or {}
    self:close()
    if #targets == 0 then
        if Bridge ~= nil then Bridge.speak("JobNoCorpses") end
        return
    end
    local dest = { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
    local res = BridgeTask.start("moveCorpses", targets, dest)
    log("corpse job " .. tostring(res) .. " targets=" .. tostring(#targets))
end

function UI:anchorAt(wx, wy)
    local sq = getCell():getGridSquare(wx, wy, self.level)
    if sq == nil or not sq:getFloor() then return end
    self.startX, self.startY = wx, wy
    self.endX, self.endY = wx, wy
    self.dragging = true
end

function UI:confirmSelection()
    if self.awaitDest then return true end
    if not self.dragging then return true end
    self.dragging = false
    local b = self:bounds()
    self.startX, self.startY, self.endX, self.endY = nil, nil, nil, nil
    local def = BridgeWorkSelect.kinds[self.kind] or BridgeWorkSelect.kinds.chopTree
    if not self:valid(b) then
        if Bridge ~= nil then
            local w = b.x2 - b.x1 + 1
            local h = b.y2 - b.y1 + 1
            local side = def.maxSide or BridgeWorkSelect.MAX_SIDE
            local tooBig = (w > side or h > side)
            if not tooBig then tooBig = self:countTargets(b) > def.max end
            if tooBig then Bridge.speak("JobTooBig") else Bridge.speak(def.noneSay) end
        end
        self:close()
        return true
    end
    if def.destination == true then
        local targets = def.collect(b)
        if #targets == 0 then
            if Bridge ~= nil then Bridge.speak(def.noneSay) end
            self:close()
            return true
        end
        if #targets > def.max then
            if Bridge ~= nil then Bridge.speak("JobTooBig") end
            self:close()
            return true
        end
        BridgeWorkSelect.sortTargets(targets)
        self.pendingTargets = targets
        self.awaitDest = true
        if Bridge ~= nil then Bridge.speak("JobPickSpot") end
        return true
    end
    self:start(b)
    return true
end

function UI:cancelSelection()
    self:close()
end

function UI:releaseControllerFocus()
    if self.playerNum ~= nil and getJoypadFocus(self.playerNum) == self then
        setPrevFocusForPlayer(self.playerNum)
    end
    self.joypadFocus = nil
    self.controller = false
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

function UI:onMouseDownOutside(x, y)
    if overOtherUI(self) then return true end
    if self.controller then self:releaseControllerFocus() end
    if self.awaitDest then
        local sq = self:pickSquare()
        if sq == nil then return true end
        if not BridgeWorkSelect.isDestinationValid(sq) then
            if Bridge ~= nil then Bridge.speak("JobBadSpot") end
            return true
        end
        self:startMove(sq)
        return true
    end
    local sq, wx, wy = self:pickSquare()
    if sq == nil then return true end
    self:anchorAt(wx, wy)
    return true
end

function UI:onMouseMoveOutside(dx, dy)
    local sq, wx, wy = self:pickSquare()
    if self.dragging and sq ~= nil then
        self.endX, self.endY = wx, wy
    end
    return true
end

function UI:onMouseUpOutside(x, y)
    if overOtherUI(self) then
        self.dragging = false
        self.startX, self.startY, self.endX, self.endY = nil, nil, nil, nil
        return true
    end
    return self:confirmSelection()
end

function UI:onRightMouseDownOutside(x, y)
    self:cancelSelection()
    return true
end

function UI:prerender()
    if self.closed then return end
    local sq, wx, wy = nil, nil, nil
    if self.joypadFocus ~= nil then
        wx, wy = self.joypadWorldX, self.joypadWorldY
        sq = getCell():getGridSquare(wx, wy, self.level)
    else
        sq, wx, wy = self:pickSquare()
    end
    if self.awaitDest then
        local ok = BridgeWorkSelect.isDestinationValid(sq)
        if ok then
            addAreaHighlightForPlayer(self.playerNum, wx, wy, wx + 1, wy + 1, self.level, 0.1, 1.0, 0.1, 0.55)
        else
            addAreaHighlightForPlayer(self.playerNum, wx, wy, wx + 1, wy + 1, self.level, 1.0, 0.1, 0.1, 0.55)
        end
        return
    end
    local b = self:bounds()
    if b ~= nil then
        local ok, known = self:quickValid(b)
        local vr, vg, vb = 0.1, 1.0, 0.1
        local ir, ig, ib = 1.0, 0.1, 0.1
        if self.kind == "depositArea" then
            vr, vg, vb = 0.2, 0.5, 1.0
            ir, ig, ib = 1.0, 0.6, 0.1
        end
        local r, g, bl = 1.0, 1.0, 1.0
        if known then
            if ok then r, g, bl = vr, vg, vb else r, g, bl = ir, ig, ib end
        end
        addAreaHighlightForPlayer(self.playerNum, b.x1, b.y1, b.x2 + 1, b.y2 + 1, b.z,
            r, g, bl, 0.35)
    elseif sq ~= nil then
        addAreaHighlightForPlayer(self.playerNum, wx, wy, wx + 1, wy + 1, self.level, 0.1, 1.0, 0.1, 0.55)
    end
end

function UI:new(playerObj, kind)
    local o = ISPanelJoypad.new(self, -1000, -1000, 1, 1)
    o.playerObj = playerObj
    o.kind = kind or "chopTree"
    o.playerNum = playerObj:getPlayerNum()
    o.level = playerObj:getCurrentSquare():getZ()
    o.dragging = false
    o.closed = false
    o.background = false
    o.border = false
    o.awaitDest = false
    o.pendingTargets = nil
    o.joypadWorldX = playerObj:getCurrentSquare():getX()
    o.joypadWorldY = playerObj:getCurrentSquare():getY()
    o.joypadFocus = nil
    o.controller = false
    o.holdA = false
    return o
end

function UI:joypadSquareAt(x, y)
    return getCell():getGridSquare(x, y, self.level)
end

function UI:joypadStep(dx, dy)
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
    if self.awaitDest then
        if not BridgeWorkSelect.isDestinationValid(sq) then return end
        self.joypadWorldX, self.joypadWorldY = x, y
        return
    end
    if not sq:getFloor() then return end
    if self.startX == nil then
        self.joypadWorldX, self.joypadWorldY = x, y
    else
        self.endX, self.endY = x, y
    end
end

function UI:padPress()
    if self.awaitDest then
        local sq = self:joypadSquareAt(self.joypadWorldX, self.joypadWorldY)
        if not BridgeWorkSelect.isDestinationValid(sq) then
            if Bridge ~= nil then Bridge.speak("JobBadSpot") end
            return
        end
        self:startMove(sq)
        return
    end
    if self.startX == nil then
        self:anchorAt(self.joypadWorldX, self.joypadWorldY)
        self.holdA = self.dragging == true
    else
        self.holdA = false
        self:confirmSelection()
    end
end

function UI:padRelease()
    if not self.holdA then return end
    self.holdA = false
    if self.startX ~= nil and (self.endX ~= self.startX or self.endY ~= self.startY) then
        self:confirmSelection()
    end
end

function UI:onGainJoypadFocus(joypadData)
    ISPanelJoypad.onGainJoypadFocus(self, joypadData)
    self.joypadFocus = joypadData
end

function UI:onLoseJoypadFocus(joypadData)
    if self.joypadFocus ~= nil then self.joypadFocus = nil end
    ISPanelJoypad.onLoseJoypadFocus(self, joypadData)
end

function UI:onJoypadDirUp(joypadData)
    self:joypadStep(0, -1)
end

function UI:onJoypadDirDown(joypadData)
    self:joypadStep(0, 1)
end

function UI:onJoypadDirLeft(joypadData)
    self:joypadStep(-1, 0)
end

function UI:onJoypadDirRight(joypadData)
    self:joypadStep(1, 0)
end

function UI:onJoypadDown(button, joypadData)
    if button == Joypad.AButton then
        self:padPress()
        return
    end
    if button == Joypad.BButton then
        self:cancelSelection()
    end
end

function UI:onJoypadButtonReleased(button, joypadData)
    if button == Joypad.AButton then
        self:padRelease()
    end
end

function BridgeWorkSelect.treesIn(b)
    local list = {}
    if b == nil then return list end
    local squares = scanSquares(b, 0)
    for i = 1, #squares do
        local rec = squares[i]
        local t = rec.tree
        if t ~= nil then
            local idx = -1
            pcall(function() idx = t:getObjectIndex() end)
            if idx >= 0 then
                list[#list + 1] = { x = rec.x, y = rec.y, z = rec.z }
            end
        end
    end
    return list
end

function BridgeWorkSelect.plantsIn(b)
    local list = {}
    if b == nil or BridgePlants == nil then return list end
    local squares = scanSquares(b, 0)
    for i = 1, #squares do
        local rec = squares[i]
        local sq = rec.sq
        if sq ~= nil then
            local have = false
            pcall(function()
                have = BridgePlants.squareGrass(sq) or BridgePlants.squareBush(sq)
            end)
            if have then list[#list + 1] = { x = rec.x, y = rec.y, z = rec.z } end
        end
    end
    return list
end

function BridgeWorkSelect.stainsIn(b)
    local list = {}
    if b == nil then return list end
    local squares = scanSquares(b, 0)
    for i = 1, #squares do
        local rec = squares[i]
        local sq = rec.sq
        if sq ~= nil then
            local have = false
            if BridgeClean ~= nil and BridgeClean.squareCleanKind ~= nil then
                pcall(function() have = BridgeClean.squareCleanKind(sq) ~= nil end)
            elseif BridgeTask ~= nil and BridgeTask.squareCleanKind ~= nil then
                pcall(function() have = BridgeTask.squareCleanKind(sq) ~= nil end)
            end
            if have then list[#list + 1] = { x = rec.x, y = rec.y, z = rec.z } end
        end
    end
    return list
end


function BridgeWorkSelect.isBlockedStorageTarget(o)
    if o == nil then return false end
    if BridgeWash ~= nil and type(BridgeWash.isFeedingTrough) == "function" then
        local trough = false
        pcall(function() trough = BridgeWash.isFeedingTrough(o) == true end)
        if trough then return true end
    end
    local stove, fireplace, barbecue = false, false, false
    pcall(function() stove = instanceof(o, "IsoStove") == true end)
    pcall(function() fireplace = instanceof(o, "IsoFireplace") == true end)
    pcall(function() barbecue = instanceof(o, "IsoBarbecue") == true end)
    return stove or fireplace or barbecue
end

local function lootAllowedContainer(c, o)
    local ok = true
    pcall(function()
        if o ~= nil and instanceof(o, "IsoThumpable") and o:isLockedToCharacter(BridgeData.owner()) then ok = false end
    end)
    if ok and o ~= nil and BridgeWorkSelect.isBlockedStorageTarget(o) then ok = false end
    if ok and BridgeInventory ~= nil then
        pcall(function() if BridgeInventory.inBody(c) or BridgeInventory.isHers(c) then ok = false end end)
    end
    return ok
end

local function addLootTarget(list, seen, x, y, z, kind, c, ref)
    if c == nil or seen[c] then return end
    seen[c] = true
    local n = 0
    pcall(function() n = c:getItems():size() end)
    if n <= 0 then return end
    list[#list + 1] = { x = x, y = y, z = z, kind = kind, cont = c, ref = ref, items = n }
end

local function lootRef(c)
    if BridgeInventory ~= nil and BridgeInventory.destRef ~= nil then return BridgeInventory.destRef(c) end
    return nil
end

function BridgeWorkSelect.lootTargets(b, cap)
    local list = {}
    if b == nil then return list end
    cap = tonumber(cap) or BridgeWorkSelect.MAX_LOOT_ITEMS
    local seen, seenVeh = {}, {}
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    local wantCorpse, wantVeh = true, true
    pcall(function()
        if BridgeData ~= nil and type(BridgeData.lootOption) == "function" then
            wantCorpse = BridgeData.lootOption(Bridge.store, "lootCorpses") == true
            wantVeh = BridgeData.lootOption(Bridge.store, "lootVehicles") == true
        end
    end)
    local squares = scanSquares(b, 0)
    for i = 1, #squares do
        if #list >= cap then return list end
        local rec = squares[i]
        local sq = rec.sq
        if sq ~= nil then
            local function scan(objs)
                if type(objs) ~= "table" then return end
                for j = 1, #objs do
                    if #list >= cap then return end
                    local o = objs[j]
                    if o ~= nil then
                        local n = 0
                        pcall(function() n = o:getContainerCount() end)
                        for k = 0, n - 1 do
                            if #list >= cap then return end
                            local c = nil
                            pcall(function() c = o:getContainerByIndex(k) end)
                            if c ~= nil and lootAllowedContainer(c, o) then
                                addLootTarget(list, seen, rec.x, rec.y, rec.z, "obj", c, lootRef(c))
                            end
                        end
                    end
                end
            end
            scan(rec.objects)
            scan(rec.special)
            if wantCorpse then
                local mv = rec.staticMoving or {}
                for j = 1, #mv do
                    if #list >= cap then break end
                    local so = mv[j]
                    if so ~= nil then
                        local c = nil
                        pcall(function() c = so:getContainer() end)
                        if c ~= nil then
                            local animal = false
                            pcall(function() animal = instanceof(so, "IsoDeadBody") and so:isAnimal() end)
                            if not animal and lootAllowedContainer(c, so) then
                                addLootTarget(list, seen, rec.x, rec.y, rec.z, "body", c, lootRef(c))
                            end
                        end
                    end
                end
            end
            if wantVeh then
                local veh = nil
                pcall(function() veh = sq:getVehicleContainer() end)
                if veh ~= nil and not seenVeh[veh] then
                    seenVeh[veh] = true
                    local pc = 0
                    pcall(function() pc = veh:getPartCount() end)
                    for pi = 0, pc - 1 do
                        if #list >= cap then break end
                        local part = nil
                        pcall(function() part = veh:getPartByIndex(pi) end)
                        if part ~= nil then
                            local c = nil
                            pcall(function() c = part:getItemContainer() end)
                            local id = ""
                            pcall(function() id = tostring(part:getId()) end)
                            id = string.lower(id)
                            local trunk = string.find(id, "trunk", 1, true) ~= nil
                                or string.find(id, "truckbed", 1, true) ~= nil
                            local access = true
                            pcall(function() access = red == nil or veh:canAccessContainer(pi, red) ~= false end)
                            if c ~= nil and trunk and access then
                                addLootTarget(list, seen, rec.x, rec.y, rec.z, "veh", c, lootRef(c))
                            end
                        end
                    end
                end
            end
            local wobs = rec.world or {}
            local have, wc = false, nil
            for j = 1, #wobs do
                local wo = wobs[j]
                local item = wo ~= nil and wo:getItem() or nil
                if item ~= nil then
                    if wc == nil then pcall(function() wc = item:getContainer() end) end
                    have = true
                end
            end
            if have and wc ~= nil then
                addLootTarget(list, seen, rec.x, rec.y, rec.z, "floor", wc, nil)
            end
        end
    end
    return list
end

function BridgeWorkSelect.lootTargetFor(c, o, kind)
    if c == nil then return nil end
    if not lootAllowedContainer(c, o) then return nil end
    local n = 0
    pcall(function() n = c:getItems():size() end)
    if n <= 0 then return nil end
    local x, y, z = 0, 0, 0
    pcall(function()
        local p = c:getParent()
        local sq = nil
        if p ~= nil then pcall(function() sq = p:getSquare() end) end
        if sq == nil then pcall(function() sq = c:getSourceGrid() end) end
        if sq ~= nil then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
    end)
    return { x = x, y = y, z = z, kind = kind or "obj", cont = c, ref = lootRef(c), items = n }
end

function BridgeWorkSelect.outerWorldContainer(c)
    if c == nil then return nil end
    local outer = nil
    pcall(function() outer = c:getOutermostContainer() end)
    return outer or c
end

function BridgeWorkSelect.lootTargetForContainer(c, only)
    if c == nil then return nil end
    if not lootAllowedContainer(c, nil) then return nil end
    local outer = BridgeWorkSelect.outerWorldContainer(c)
    local ref = nil
    pcall(function() ref = lootRef(outer) end)
    if ref == nil then pcall(function() ref = lootRef(c) end) end
    local x, y, z, kind = nil, nil, nil, "obj"
    if type(ref) == "table" then
        kind = ref.kind or "obj"
        x, y, z = ref.x, ref.y, ref.z
    end
    if x == nil then
        pcall(function()
            local p = c:getParent()
            local sq = nil
            if p ~= nil then pcall(function() sq = p:getSquare() end) end
            if sq == nil then pcall(function() sq = c:getSourceGrid() end) end
            if sq == nil and outer ~= c then
                local po = outer:getParent()
                if po ~= nil then pcall(function() sq = po:getSquare() end) end
            end
            if sq ~= nil then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
        end)
    end
    if x == nil then return nil end
    if type(only) == "table" and #only > 0 then
        return { x = x, y = y, z = z, kind = kind, cont = c, ref = ref, items = #only, only = only }
    end
    local n = 0
    pcall(function() n = c:getItems():size() end)
    if n <= 0 then return nil end
    return { x = x, y = y, z = z, kind = kind, cont = c, ref = ref, items = n }
end

function BridgeWorkSelect.lootTargetsForObject(o)
    local list = {}
    if o == nil then return list end
    local dead = false
    pcall(function() dead = instanceof(o, "IsoDeadBody") end)
    if dead then
        local c = nil
        pcall(function() c = o:getContainer() end)
        local t = BridgeWorkSelect.lootTargetFor(c, o, "body")
        if t ~= nil then list[#list + 1] = t end
        return list
    end
    local veh = false
    pcall(function() veh = instanceof(o, "BaseVehicle") end)
    if veh then
        local pc = 0
        pcall(function() pc = o:getPartCount() end)
        for pi = 0, pc - 1 do
            local part = nil
            pcall(function() part = o:getPartByIndex(pi) end)
            if part ~= nil then
                local id = ""
                pcall(function() id = tostring(part:getId()) end)
                id = string.lower(id)
                if string.find(id, "trunk", 1, true) ~= nil or string.find(id, "truckbed", 1, true) ~= nil then
                    local c = nil
                    pcall(function() c = part:getItemContainer() end)
                    local t = BridgeWorkSelect.lootTargetFor(c, nil, "veh")
                    if t ~= nil then list[#list + 1] = t end
                end
            end
        end
        return list
    end
    local n = 0
    pcall(function() n = o:getContainerCount() end)
    for j = 0, n - 1 do
        local c = nil
        pcall(function() c = o:getContainerByIndex(j) end)
        local t = BridgeWorkSelect.lootTargetFor(c, o, "obj")
        if t ~= nil then list[#list + 1] = t end
    end
    return list
end

function BridgeWorkSelect.corpsesIn(b)
    local list = {}
    if b == nil then return list end
    local seen = {}
    local scanned, raw, dup, animal, burnSq = 0, 0, 0, 0, 0
    local squares = scanSquaresLive(b, 0)
    for i = 1, #squares do
        local rec = squares[i]
        local sq = rec.sq
        if sq ~= nil then
            scanned = scanned + 1
            local burn = false
            pcall(function() burn = sq:has(IsoFlagType.burning) == true end)
            if burn then
                burnSq = burnSq + 1
            else
                local mv = rec.staticMoving or {}
                local n = #mv
                local sqRaw, sqKept = 0, 0
                for j = 1, n do
                    local c = mv[j]
                    if c ~= nil and instanceof(c, "IsoDeadBody") then
                        sqRaw = sqRaw + 1
                        raw = raw + 1
                        if c:isAnimal() then
                            animal = animal + 1
                        elseif seen[c] then
                            dup = dup + 1
                        else
                            seen[c] = true
                            list[#list + 1] = { x = rec.x, y = rec.y, z = rec.z }
                            sqKept = sqKept + 1
                        end
                    end
                end
                if sqRaw > 0 and BridgeLog ~= nil and BridgeLog.on() then
                    log(string.format("corpsesIn sq=%d,%d mv=%d dead=%d kept=%d", rec.x, rec.y, n, sqRaw, sqKept))
                end
            end
        end
    end
    if BridgeLog ~= nil and BridgeLog.on() then
        log(string.format("corpsesIn rect=%d,%d..%d,%d z%d squares=%d dead=%d kept=%d dup=%d animal=%d burnSq=%d",
            b.x1, b.y1, b.x2, b.y2, b.z, scanned, raw, #list, dup, animal, burnSq))
    end
    return list
end

local function doorPartObjects(door)
    local parts = { door }
    pcall(function()
        if IsoDoor == nil then return end
        if IsoDoor.getDoubleDoorIndex ~= nil and IsoDoor.getDoubleDoorIndex(door) ~= -1
                and IsoDoor.getDoubleDoorObject ~= nil then
            for i = 1, 4 do
                local p = IsoDoor.getDoubleDoorObject(door, i)
                if p ~= nil and p ~= door then parts[#parts + 1] = p end
            end
        end
        if IsoDoor.getGarageDoorIndex ~= nil and IsoDoor.getGarageDoorIndex(door) ~= -1 then
            local p = IsoDoor.getGarageDoorPrev ~= nil and IsoDoor.getGarageDoorPrev(door) or nil
            while p ~= nil and #parts < 12 do parts[#parts + 1] = p; p = IsoDoor.getGarageDoorPrev(p) end
            p = IsoDoor.getGarageDoorNext ~= nil and IsoDoor.getGarageDoorNext(door) or nil
            while p ~= nil and #parts < 24 do parts[#parts + 1] = p; p = IsoDoor.getGarageDoorNext(p) end
        end
    end)
    return parts
end

function BridgeWorkSelect.doorsIn(b, mode)
    local list = {}
    if b == nil then return list end
    local inside = function(x, y)
        return x >= b.x1 and x <= b.x2 and y >= b.y1 and y <= b.y2
    end
    local seen = {}
    local scanned = 0
    local found, openCount = 0, 0
    local function add(door, sq)
        if door == nil or seen[door] then return end
        local parts = doorPartObjects(door)
        local dsq, osq = nil, nil
        pcall(function() dsq = door:getSquare() end)
        pcall(function() osq = door:getOppositeSquare() end)
        local inBox = false
        if dsq ~= nil then
            pcall(function() inBox = inside(dsq:getX(), dsq:getY()) end)
        end
        if not inBox and osq ~= nil then
            pcall(function() inBox = inside(osq:getX(), osq:getY()) end)
        end
        if not inBox then return end
        found = found + 1
        local open = false
        local dkey = nil
        pcall(function() dkey = BridgeDoors ~= nil and BridgeDoors.key(door) or nil end)
        local rec = dkey ~= nil and BridgeMove ~= nil and BridgeMove.doorState
            and BridgeMove.doorState[dkey] or nil
        if rec ~= nil and (Bridge.time or 0) - (rec.at or 0) < 600 then
            open = rec.open == true
        else
            pcall(function() open = door:IsOpen() == true end)
            if not open then
                for i = 1, #parts do
                    local p = parts[i]
                    if p ~= nil and p ~= door then
                        local po = false
                        pcall(function() po = p:IsOpen() == true end)
                        if po then
                            open = true
                            log(string.format("doorOpen alt part open @%d,%d",
                                dsq and dsq:getX() or -1, dsq and dsq:getY() or -1))
                            break
                        end
                    end
                end
            end
        end
        if open then openCount = openCount + 1 end
        local idx = -1
        pcall(function() idx = door:getObjectIndex() end)
        if dsq ~= nil and BridgeLog ~= nil and BridgeLog.on() then
            log(string.format("doorFound @%d,%d open=%s idx=%d mode=%s", dsq:getX(), dsq:getY(),
                tostring(open), idx, tostring(mode)))
        end
        if mode == "open" and open then return end
        if mode ~= "open" and not open then return end
        if #list >= BridgeWorkSelect.MAX_DOORS then return end
        local anchor = dsq or sq
        if anchor == nil then return end
        for i = 1, #parts do seen[parts[i]] = true end
        local north = false
        pcall(function() north = door:getNorth() == true end)
        list[#list + 1] = { x = anchor:getX(), y = anchor:getY(), z = anchor:getZ(), north = north }
    end
    local squares = scanSquares(b, 1)
    for i = 1, #squares do
        local rec = squares[i]
        local sq = rec.sq
        if sq ~= nil then
            scanned = scanned + 1
            local function scanList(objs)
                if type(objs) ~= "table" then return end
                for j = 1, #objs do
                    local o = objs[j]
                    if o ~= nil and BridgeDoors ~= nil and BridgeDoors.isDoor(o) then add(o, sq) end
                end
            end
            scanList(rec.objects)
            scanList(rec.special)
            scanList(rec.world)
        end
    end
    if BridgeLog ~= nil and BridgeLog.on() then
        log(string.format("doorsIn rect=%d,%d..%d,%d z%d squares=%d mode=%s found=%d open=%d kept=%d",
            b.x1, b.y1, b.x2, b.y2, b.z, scanned, tostring(mode), found, openCount, #list))
    end
    return list
end

local function addWindow(list, seen, obj, sq, north, inside, wantOpen)
    if obj == nil or seen[obj] then return end
    seen[obj] = true
    local keep = false
    pcall(function()
        keep = obj:IsOpen() == wantOpen and obj:isDestroyed() ~= true and obj:isSmashed() ~= true
            and obj:isBarricaded() ~= true and obj:getObjectIndex() >= 0
    end)
    if not keep then return end
    local anchor, opp = sq, nil
    pcall(function()
        anchor = obj:getSquare() or sq
        opp = obj:getOppositeSquare()
    end)
    if anchor == nil then return end
    local inBox = inside(anchor:getX(), anchor:getY())
    if not inBox and opp ~= nil then pcall(function() inBox = inside(opp:getX(), opp:getY()) end) end
    if not inBox then return end
    local isNorth = north == true
    pcall(function() isNorth = obj:getNorth() == true end)
    if #list >= BridgeWorkSelect.MAX_WINDOWS then return end
    list[#list + 1] = { x = anchor:getX(), y = anchor:getY(), z = anchor:getZ(), north = isNorth, obj = obj }
end


local objectChunkCache = {}
local objectChunkCount = 0
local OBJECT_CHUNK_CACHE_MAX = 256

BridgeWorkSelect.chunkStats = { rebuild = 0, hit = 0, squares = 0 }

function BridgeWorkSelect.takeChunkStats()
    local s = BridgeWorkSelect.chunkStats
    BridgeWorkSelect.chunkStats = { rebuild = 0, hit = 0, squares = 0 }
    return s
end

local function objectChunkNowMs()
    local v = 0
    pcall(function() v = getTimestampMs() end)
    v = tonumber(v) or 0
    if v <= 0 and Bridge ~= nil then v = math.floor((Bridge.time or 0) * 1000 / 60) end
    return v
end

local function objectChunkKey(rect)
    return tostring(rect.x1) .. ":" .. tostring(rect.y1) .. ":" .. tostring(rect.x2)
        .. ":" .. tostring(rect.y2) .. ":" .. tostring(rect.z)
end

function BridgeWorkSelect.clearChunks()
    objectChunkCache = {}
    objectChunkCount = 0
end

local function chunkCellNow() return getCell() end
local function chunkListSize(list) return list:size() end
local function chunkListGet(list, i) return list:get(i) end
local function chunkGridSquare(cell, x, y, z) return cell:getGridSquare(x, y, z) end
local function chunkGetTree(sq) return sq:getTree() end
local function chunkGetHutch(sq) return sq:getHutch() end
local function chunkGetTrough(sys, sq) return sys:getLuaObjectOnSquare(sq) end
local function chunkWindowOnEdge(sq, north) return BridgeDoors.windowOnEdge(sq, north) end

local function chunkCopyList(list, out)
    if list == nil then return end
    local n = 0
    local okSize, sz = pcall(chunkListSize, list)
    if okSize and sz ~= nil then n = sz end
    for i = 0, n - 1 do
        local okGet, o = pcall(chunkListGet, list, i)
        if okGet and o ~= nil then out[#out + 1] = o end
    end
end

local function chunkCopyObjects(sq, out) return chunkCopyList(sq:getObjects(), out) end
local function chunkCopySpecial(sq, out) return chunkCopyList(sq:getSpecialObjects(), out) end
local function chunkCopyWorld(sq, out) return chunkCopyList(sq:getWorldObjects(), out) end
local function chunkCopyStaticMoving(sq, out) return chunkCopyList(sq:getStaticMovingObjects(), out) end

function BridgeWorkSelect.objectChunk(rect, ttl)
    if rect == nil then return {} end
    local key = objectChunkKey(rect)
    local now = objectChunkNowMs()
    local st = BridgeWorkSelect.chunkStats
    local hit = objectChunkCache[key]
    if hit ~= nil and ttl ~= nil and ttl > 0 and (now - hit.at) < ttl then
        st.hit = st.hit + 1
        return hit.squares
    end
    local squares = {}
    local okCell, cell = pcall(chunkCellNow)
    if not okCell or cell == nil then return squares end
    for x = rect.x1, rect.x2 do
        for y = rect.y1, rect.y2 do
            local okSq, sq = pcall(chunkGridSquare, cell, x, y, rect.z)
            if okSq and sq ~= nil then
                local rec = { x = x, y = y, z = rect.z, sq = sq, objects = {}, special = {}, world = {},
                    winNorth = nil, winSouth = nil, tree = nil, hutch = nil, staticMoving = {}, trough = nil }
                pcall(chunkCopyObjects, sq, rec.objects)
                pcall(chunkCopySpecial, sq, rec.special)
                pcall(chunkCopyWorld, sq, rec.world)
                pcall(chunkCopyStaticMoving, sq, rec.staticMoving)
                local okTree, tree = pcall(chunkGetTree, sq)
                if okTree then rec.tree = tree end
                local okHutch, hutch = pcall(chunkGetHutch, sq)
                if okHutch then rec.hutch = hutch end
                if CFeedingTroughSystem ~= nil and CFeedingTroughSystem.instance ~= nil then
                    local okTrough, trough = pcall(chunkGetTrough, CFeedingTroughSystem.instance, sq)
                    if okTrough then rec.trough = trough end
                end
                if BridgeDoors ~= nil and type(BridgeDoors.windowOnEdge) == "function" then
                    local okWN, winNorth = pcall(chunkWindowOnEdge, sq, true)
                    if okWN then rec.winNorth = winNorth end
                    local okWS, winSouth = pcall(chunkWindowOnEdge, sq, false)
                    if okWS then rec.winSouth = winSouth end
                end
                squares[#squares + 1] = rec
            end
        end
    end
    if objectChunkCache[key] == nil then
        objectChunkCount = objectChunkCount + 1
        if objectChunkCount > OBJECT_CHUNK_CACHE_MAX then
            objectChunkCache = {}
            objectChunkCount = 1
        end
    end
    objectChunkCache[key] = { at = now, squares = squares }
    st.rebuild = st.rebuild + 1
    st.squares = st.squares + #squares
    return squares
end


function BridgeWorkSelect.windowsIn(b, mode)
    local list = {}
    if b == nil then return list end
    local wantOpen = mode ~= "open"
    local inside = function(x, y)
        return x >= b.x1 and x <= b.x2 and y >= b.y1 and y <= b.y2
    end
    local seen = {}
    local squares = scanSquares(b, 1)
    local function scanObjects(objs, sq)
        if type(objs) ~= "table" then return end
        for j = 1, #objs do
            local o = objs[j]
            if o ~= nil then
                local isWin = false
                pcall(function() isWin = instanceof(o, "IsoWindow") end)
                if isWin then
                    local north = false
                    pcall(function() north = o:getNorth() == true end)
                    addWindow(list, seen, o, sq, north, inside, wantOpen)
                end
            end
        end
    end
    for i = 1, #squares do
        if #list >= BridgeWorkSelect.MAX_WINDOWS then return list end
        local rec = squares[i]
        if rec.winNorth ~= nil then addWindow(list, seen, rec.winNorth, rec.sq, true, inside, wantOpen) end
        if rec.winSouth ~= nil then addWindow(list, seen, rec.winSouth, rec.sq, false, inside, wantOpen) end
        scanObjects(rec.objects, rec.sq)
        scanObjects(rec.special, rec.sq)
        scanObjects(rec.world, rec.sq)
    end
    return list
end


local function addCurtain(list, seen, obj, sq, mode, inside)
    if obj == nil or seen[obj] then return end
    seen[obj] = true
    if BridgeDoors == nil or type(BridgeDoors.curtainBlocked) ~= "function" then return end
    if BridgeDoors.curtainBlocked(obj) ~= nil then return end
    local open = BridgeDoors.curtainOpen(obj)
    if open == nil then return end
    local wantOpen = mode ~= "open"
    if open ~= wantOpen then return end
    local anchor, opp = sq, nil
    pcall(function()
        anchor = obj:getSquare() or sq
        opp = obj:getOppositeSquare()
    end)
    if anchor == nil then return end
    local inBox = inside(anchor:getX(), anchor:getY())
    if not inBox and opp ~= nil then pcall(function() inBox = inside(opp:getX(), opp:getY()) end) end
    if not inBox then return end
    if #list >= BridgeWorkSelect.MAX_CURTAINS then return end
    list[#list + 1] = { x = anchor:getX(), y = anchor:getY(), z = anchor:getZ(), north = false, obj = obj }
end


function BridgeWorkSelect.curtainsIn(b, mode)
    local list = {}
    if b == nil then return list end
    local inside = function(x, y)
        return x >= b.x1 and x <= b.x2 and y >= b.y1 and y <= b.y2
    end
    local seen = {}
    local squares = scanSquares(b, 1)
    local function scanCurtains(objs, sq)
        if type(objs) ~= "table" then return end
        for j = 1, #objs do
            local o = objs[j]
            if o ~= nil then
                local isCur = false
                pcall(function() isCur = instanceof(o, "IsoCurtain") end)
                if isCur then addCurtain(list, seen, o, sq, mode, inside) end
            end
        end
    end
    local function scanParent(objs, sq)
        if type(objs) ~= "table" then return end
        for j = 1, #objs do
            local o = objs[j]
            if o ~= nil then
                local isParent = false
                pcall(function() isParent = instanceof(o, "IsoWindow") or instanceof(o, "IsoDoor") end)
                if isParent then
                    local c = nil
                    pcall(function() c = o:HasCurtains() end)
                    if c ~= nil then addCurtain(list, seen, c, sq, mode, inside) end
                end
            end
        end
    end
    for i = 1, #squares do
        if #list >= BridgeWorkSelect.MAX_CURTAINS then return list end
        local rec = squares[i]
        scanCurtains(rec.objects, rec.sq)
        scanCurtains(rec.special, rec.sq)
        scanCurtains(rec.world, rec.sq)
        scanParent(rec.objects, rec.sq)
        scanParent(rec.special, rec.sq)
        scanParent(rec.world, rec.sq)
    end
    return list
end


function BridgeWorkSelect.lightsIn(b, mode)
    local list = {}
    if b == nil then return list end
    local wantOn = mode == "open"
    local seen = {}
    local inside = function(x, y)
        return x >= b.x1 and x <= b.x2 and y >= b.y1 and y <= b.y2
    end
    local scanned, kept = 0, 0
    local squares = scanSquares(b, 1)
    for i = 1, #squares do
        local rec = squares[i]
        local sq = rec.sq
        if sq ~= nil and #list < BridgeWorkSelect.MAX_LIGHTS then
            scanned = scanned + 1
            local function scan(listObj)
                if type(listObj) ~= "table" then return end
                for j = 1, #listObj do
                    local o = listObj[j]
                    if o ~= nil and instanceof(o, "IsoLightSwitch") and not seen[o] then
                        seen[o] = true
                        local can, on, idx = false, false, -1
                        pcall(function() can = o:canSwitchLight() == true end)
                        pcall(function() on = o:isActivated() == true end)
                        pcall(function() idx = o:getObjectIndex() end)
                        if can and idx >= 0 and on ~= wantOn and inside(sq:getX(), sq:getY()) then
                            kept = kept + 1
                            list[#list + 1] = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), obj = o }
                        end
                    end
                end
            end
            scan(rec.objects)
            scan(rec.special)
            scan(rec.world)
        end
    end
    if BridgeLog ~= nil and BridgeLog.on() then
        log(string.format("lightsIn rect=%d,%d..%d,%d z%d squares=%d mode=%s kept=%d",
            b.x1, b.y1, b.x2, b.y2, b.z, scanned, tostring(mode), kept))
    end
    return list
end


function BridgeWorkSelect.troughsIn(b)
    local out = {}
    if type(b) ~= "table" then return out end
    if CFeedingTroughSystem == nil or CFeedingTroughSystem.instance == nil then return out end
    local seen = {}
    local z = math.floor(tonumber(b.z) or 0)
    local max = 10
    local squares = scanSquares(b, 0)
    for i = 1, #squares do
        if #out >= max then return out end
        local rec = squares[i]
        local lua = rec.trough
        if lua ~= nil then
            local master = nil
            pcall(function()
                local lx, ly = tonumber(lua.linkedX), tonumber(lua.linkedY)
                if lx ~= nil and ly ~= nil and lx > 0 and ly > 0 then
                    local msq = getCell():getGridSquare(lx, ly, z)
                    if msq ~= nil then
                        master = CFeedingTroughSystem.instance:getLuaObjectOnSquare(msq)
                    end
                end
            end)
            local use = master or lua
            if seen[use] ~= true then
                seen[use] = true
                local iso = nil
                pcall(function() iso = use:getIsoObject() end)
                if iso ~= nil then
                    local tx = tonumber(use.x) or rec.x
                    local ty = tonumber(use.y) or rec.y
                    local tz = tonumber(use.z) or z
                    local lowWater, lowFeed = false, false
                    if BridgeTask ~= nil and type(BridgeTask.troughNeedInfo) == "function" then
                        lowWater, lowFeed = BridgeTask.troughNeedInfo({ x = tx, y = ty, z = tz, trough = iso })
                    else
                        local water, maxWater = nil, nil
                        pcall(function() water = tonumber(iso:getWater()) end)
                        pcall(function() maxWater = tonumber(iso:getMaxWater()) end)
                        if water == nil and use.water ~= nil then water = tonumber(use.water) end
                        if maxWater == nil and use.maxWater ~= nil then maxWater = tonumber(use.maxWater) end
                        local feed, maxFeed = 0, 0
                        pcall(function() feed = iso:getCurrentFeedAmount() or 0 end)
                        pcall(function() maxFeed = iso:getMaxFeed() or 0 end)
                        lowWater = maxWater ~= nil and maxWater > 0
                            and water ~= nil and water < maxWater * 0.5
                        lowFeed = maxFeed ~= nil and maxFeed > 0 and feed < maxFeed * 0.5
                    end
                    if lowWater or lowFeed then
                        out[#out + 1] = {
                            x = tx,
                            y = ty,
                            z = tz,
                            trough = iso,
                            lua = use,
                        }
                    end
                end
            end
        end
    end
    return out
end

BridgeWorkSelect.MAX_HUTCHES = 10

function BridgeWorkSelect.hutchMaster(h)
    if h == nil then return nil end
    local m = h
    pcall(function()
        local up = h:getHutch()
        if up ~= nil then m = up end
    end)
    return m
end

function BridgeWorkSelect.hutchInfo(h)
    local m = BridgeWorkSelect.hutchMaster(h)
    if m == nil then return nil end
    local info = { hutch = m, eggs = 0, fert = 0, take = 0, eggTypes = {}, floorDirt = 0, nestDirt = 0 }
    pcall(function() info.floorDirt = tonumber(m:getHutchDirt()) or 0 end)
    pcall(function() info.nestDirt = tonumber(m:getNestBoxDirt()) or 0 end)
    local maxNest = nil
    pcall(function() maxNest = tonumber(m:getMaxNestBox()) end)
    local entries = {}
    if maxNest ~= nil and maxNest >= 0 then
        for i = 0, maxNest do
            local animal = nil
            pcall(function() animal = m:getAnimalInNestBox(i) end)
            if animal == nil then
                local nest = nil
                pcall(function() nest = m:getNestBox(i) end)
                if nest ~= nil then
                    local n = 0
                    pcall(function() n = tonumber(nest:getEggsNb()) or 0 end)
                    for j = n - 1, 0, -1 do
                        local egg = nil
                        local read = pcall(function() egg = nest:getEgg(j) end)
                        if read and egg ~= nil then
                            local fert = nil
                            pcall(function() fert = egg:isFertilized() == true end)
                            local full = nil
                            pcall(function() full = egg:getFullType() end)
                            entries[#entries + 1] = { fert = fert == true, nest = nest, index = j, type = full }
                            if fert == true then
                                info.fert = info.fert + 1
                            else
                                info.eggs = info.eggs + 1
                            end
                        end
                    end
                end
            end
        end
    end
    local cap = 5
    if BridgeData ~= nil and type(BridgeData.hutchFertCap) == "function" then
        cap = BridgeData.hutchFertCap(Bridge.store)
    end
    local plan = {}
    if BridgeData ~= nil and type(BridgeData.hutchEggPlan) == "function" then
        plan = BridgeData.hutchEggPlan(entries, cap)
    end
    info.take = #plan
    for i = 1, #plan do
        local full = plan[i].type
        if full ~= nil then info.eggTypes[full] = true end
    end
    info.needsEggs = info.take > 0
    local threshold = (BridgeTask ~= nil and BridgeTask.HUTCH_DIRT) or 10
    info.needsNest = info.nestDirt >= threshold
    info.needsFloor = info.floorDirt >= threshold
    info.needsWork = info.needsEggs or info.needsNest or info.needsFloor
    return info
end

function BridgeWorkSelect.hutchTarget(h)
    local m = BridgeWorkSelect.hutchMaster(h)
    if m == nil then return nil end
    local x, y, z = nil, nil, nil
    pcall(function() x, y, z = m:getX(), m:getY(), m:getZ() end)
    if x == nil or y == nil or z == nil then return nil end
    local t = { x = x, y = y, z = z, hutch = m }
    local entry = nil
    pcall(function() entry = m:getEntrySq() end)
    if entry ~= nil then
        t.entryX, t.entryY, t.entryZ = entry:getX(), entry:getY(), entry:getZ()
    end
    return t
end

function BridgeWorkSelect.hutchNeedsWork(h)
    local info = BridgeWorkSelect.hutchInfo(h)
    return info ~= nil and info.needsWork == true
end

function BridgeWorkSelect.hutchNeedsFloor(h)
    local info = BridgeWorkSelect.hutchInfo(h)
    return info ~= nil and info.needsFloor == true
end

function BridgeWorkSelect.hutchesIn(b)
    local out = {}
    if type(b) ~= "table" then return out end
    local seen = {}
    local z = math.floor(tonumber(b.z) or 0)
    local found, needWork, needEggs, capHit = 0, 0, 0, false
    local squares = scanSquares(b, 0)
    for i = 1, #squares do
        if #out >= BridgeWorkSelect.MAX_HUTCHES then capHit = true break end
        local rec = squares[i]
        local sq = rec.sq
        if sq ~= nil then
            local h = rec.hutch
            if h == nil then
                pcall(function()
                    local objs = rec.objects or {}
                    for j = 1, #objs do
                        local o = objs[j]
                        if o ~= nil and instanceof(o, "IsoHutch") then h = o break end
                    end
                end)
            end
            local m = BridgeWorkSelect.hutchMaster(h)
            if m ~= nil then
                local mx, my, mz = nil, nil, nil
                pcall(function() mx, my, mz = m:getX(), m:getY(), m:getZ() end)
                local key = tostring(mx) .. "," .. tostring(my) .. "," .. tostring(mz)
                if seen[key] ~= true then
                    seen[key] = true
                    found = found + 1
                    local info = BridgeWorkSelect.hutchInfo(m)
                    if info ~= nil and info.needsWork then
                        needWork = needWork + 1
                        if info.needsEggs == true then needEggs = needEggs + 1 end
                        local t = BridgeWorkSelect.hutchTarget(m)
                        if t ~= nil then out[#out + 1] = t end
                    end
                end
            end
        end
    end
    log(string.format("hutchesIn found=%d needWork=%d needEggs=%d out=%d capHit=%s box=%s,%s,%s,%s,z%s",
        found, needWork, needEggs, #out, tostring(capHit),
        tostring(b.x1), tostring(b.y1), tostring(b.x2), tostring(b.y2), tostring(b.z)))
    return out
end

function BridgeWorkSelect.isDestinationValid(sq)
    if sq == nil then return false end
    local floor = nil
    pcall(function() floor = sq:getFloor() end)
    if floor == nil then return false end
    local burn = false
    pcall(function() burn = sq:has(IsoFlagType.burning) == true end)
    if burn then return false end
    return true
end

BridgeWorkSelect.kinds = {
    chopTree = {
        collect = function(b) return BridgeWorkSelect.treesIn(b) end,
        max = BridgeWorkSelect.MAX_TREES,
        noneSay = "JobNoTree",
    },
    cleanUp = {
        collect = function(b) return BridgeWorkSelect.stainsIn(b) end,
        max = BridgeWorkSelect.MAX_STAINS,
        noneSay = "JobNoStains",
    },
    clearPlants = {
        collect = function(b) return BridgeWorkSelect.plantsIn(b) end,
        max = BridgeWorkSelect.MAX_PLANTS,
        noneSay = "JobNoPlants",
    },
    lootArea = {
        collect = function(b) return BridgeWorkSelect.lootTargets(b) end,
        max = BridgeWorkSelect.MAX_LOOT_ITEMS,
        maxSide = 8,
        min = 1,
        noneSay = "JobNoLoot",
    },
    moveCorpses = {
        collect = function(b) return BridgeWorkSelect.corpsesIn(b) end,
        max = BridgeWorkSelect.MAX_CORPSES,
        maxSide = 10,
        destination = true,
        noneSay = "JobNoCorpses",
    },
    depositArea = {
        collect = function(b)
            if BridgeDeposit == nil or type(BridgeDeposit.targetsIn) ~= "function" then return {} end
            return BridgeDeposit.targetsIn(b, BridgeWorkSelect.MAX_LOOT_ITEMS)
        end,
        start = function(targets)
            if BridgeDeposit == nil or type(BridgeDeposit.start) ~= "function" then return "unavailable" end
            return BridgeDeposit.start(targets)
        end,
        max = BridgeWorkSelect.MAX_LOOT_ITEMS,
        maxSide = 8,
        min = 1,
        noneSay = "JobNoStorage",
    },
    openDoors = {
        collect = function(b) return BridgeWorkSelect.doorsIn(b, "open") end,
        max = BridgeWorkSelect.MAX_DOORS,
        maxSide = 12,
        min = 1,
        noneSay = "JobNoDoorsOpen",
    },
    closeDoors = {
        collect = function(b) return BridgeWorkSelect.doorsIn(b, "close") end,
        max = BridgeWorkSelect.MAX_DOORS,
        maxSide = 12,
        min = 1,
        noneSay = "JobNoDoorsClose",
    },
    closeWindows = {
        collect = function(b) return BridgeWorkSelect.windowsIn(b, "close") end,
        max = BridgeWorkSelect.MAX_WINDOWS,
        maxSide = 12,
        min = 1,
        noneSay = "JobNoWindowsOpen",
    },
    openWindows = {
        collect = function(b) return BridgeWorkSelect.windowsIn(b, "open") end,
        max = BridgeWorkSelect.MAX_WINDOWS,
        maxSide = 12,
        min = 1,
        noneSay = "JobNoWindowsClose",
    },
    openCurtains = {
        collect = function(b) return BridgeWorkSelect.curtainsIn(b, "open") end,
        max = BridgeWorkSelect.MAX_CURTAINS,
        maxSide = 12,
        min = 1,
        noneSay = "JobNoCurtainsClose",
    },
    closeCurtains = {
        collect = function(b) return BridgeWorkSelect.curtainsIn(b, "close") end,
        max = BridgeWorkSelect.MAX_CURTAINS,
        maxSide = 12,
        min = 1,
        noneSay = "JobNoCurtainsOpen",
    },
    lightsOn = {
        collect = function(b) return BridgeWorkSelect.lightsIn(b, "open") end,
        max = BridgeWorkSelect.MAX_LIGHTS,
        maxSide = 12,
        min = 1,
        noneSay = "JobNoLights",
    },
    lightsOff = {
        collect = function(b) return BridgeWorkSelect.lightsIn(b, "close") end,
        max = BridgeWorkSelect.MAX_LIGHTS,
        maxSide = 12,
        min = 1,
        noneSay = "JobNoLights",
    },
    digFurrows = {
        collect = function(b) return BridgeGardening.furrowSpots(b) end,
        max = BridgeGardening.MAX_FURROWS,
        maxSide = 8,
        min = 1,
        noneSay = "JobNoDigSpots",
    },
    sowSeeds = {
        collect = function(b) return BridgeGardening.sowSpots(b) end,
        max = BridgeGardening.MAX_SOWS,
        maxSide = 8,
        min = 1,
        noneSay = "JobNoSowSpots",
    },
    fillTroughs = {
        collect = function(b) return BridgeWorkSelect.troughsIn(b) end,
        max = 10,
        maxSide = 40,
        min = 1,
        noneSay = "JobNoTroughs",
    },
    animalCare = {
        collect = function(b) return BridgeWorkSelect.hutchesIn(b) end,
        max = BridgeWorkSelect.MAX_HUTCHES,
        maxSide = 40,
        min = 1,
        noneSay = "JobNoHutches",
    },
    tendAnimals = {
        collect = function(b)
            local out = {}
            local hutchN, animalN = 0, 0
            if BridgeTask ~= nil and BridgeTask.HUTCHCARE_ENABLED == 1 then
                local list = BridgeWorkSelect.hutchesIn(b)
                hutchN = #list
                for i = 1, #list do out[#out + 1] = list[i] end
            end
            if BridgeTask ~= nil and BridgeTask.PET_ANIMALS_ENABLED == 1
                    and BridgeAnimalCare ~= nil and type(BridgeAnimalCare.targetsIn) == "function" then
                local list = BridgeAnimalCare.targetsIn(b)
                animalN = #list
                for i = 1, #list do out[#out + 1] = list[i] end
            end
            log(string.format("tend collect hutches=%d animals=%d total=%d box=%s,%s,%s,%s,z%s",
                hutchN, animalN, #out, tostring(b.x1), tostring(b.y1), tostring(b.x2), tostring(b.y2), tostring(b.z)))
            return out
        end,
        max = (BridgeWorkSelect.MAX_HUTCHES or 10) + 10,
        maxSide = 40,
        min = 1,
        noneSay = "JobNoAnimals",
    },
}

function BridgeWorkSelect.sortTargets(targets)
    local ox, oy = 0, 0
    local bodyKey = nil
    pcall(function()
        local b = Bridge ~= nil and Bridge.body or nil
        if b ~= nil then
            ox, oy = b:getX(), b:getY()
            if BridgeDoors ~= nil and BridgeDoors.enclosureKey ~= nil then
                bodyKey = BridgeDoors.enclosureKey(b:getCurrentSquare())
            end
        else
            local red = BridgeData.owner()
            if red ~= nil then ox, oy = red:getX(), red:getY() end
            if BridgeDoors ~= nil and BridgeDoors.enclosureKey ~= nil and red ~= nil then
                bodyKey = BridgeDoors.enclosureKey(red:getCurrentSquare())
            end
        end
    end)
    local keys = nil
    if bodyKey ~= nil then
        keys = {}
        local cell = getCell()
        for _, t in ipairs(targets) do
            local k = nil
            if type(t) == "table" and tonumber(t.x) ~= nil and tonumber(t.y) ~= nil and tonumber(t.z) ~= nil then
                pcall(function() k = BridgeDoors.enclosureKey(cell:getGridSquare(t.x, t.y, t.z)) end)
            end
            keys[t] = k
        end
    end
    table.sort(targets, function(a, c)
        if keys ~= nil then
            local sa = keys[a] == bodyKey
            local sc = keys[c] == bodyKey
            if sa ~= sc then return sa end
        end
        local ax, ay = tonumber(a.x), tonumber(a.y)
        local cx, cy = tonumber(c.x), tonumber(c.y)
        if ax == nil or ay == nil then return cx ~= nil and cy ~= nil end
        if cx == nil or cy == nil then return false end
        return (ax - ox) ^ 2 + (ay - oy) ^ 2 < (cx - ox) ^ 2 + (cy - oy) ^ 2
    end)
end

function BridgeWorkSelect.begin(playerObj, kind)
    if playerObj == nil then return nil end
    kind = kind or "chopTree"
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return nil end
    if kind == "chopTree" and BridgeTask.TREECUTTING_ENABLED ~= 1 then return nil end
    if kind == "cleanUp" and BridgeTask.CLEANING_ENABLED ~= 1 then return nil end
    if kind == "clearPlants" and BridgeTask.CLEARING_ENABLED ~= 1 then return nil end
    if kind == "lootArea" and BridgeTask.LOOTING_ENABLED ~= 1 then return nil end
    if kind == "depositArea" and (BridgeTask.DEPOSIT_ENABLED ~= 1 or BridgeDeposit == nil) then return nil end
    if kind == "moveCorpses" and BridgeTask.MOVE_CORPSES_ENABLED ~= 1 then return nil end
    if kind == "harvestCrops" and BridgeTask.HARVESTING_ENABLED ~= 1 then return nil end
    if kind == "digFurrows" and BridgeTask.FURROWS_ENABLED ~= 1 then return nil end
    if kind == "sowSeeds" and (BridgeTask.SOWING_ENABLED ~= 1 or BridgeGardening == nil) then return nil end
    if kind == "fertilizePlants" and BridgeTask.FEED_PLANTS_ENABLED ~= 1 then return nil end
    if kind == "tendCrops" and BridgeTask.TEND_ENABLED ~= 1 then return nil end
    if kind == "fillTroughs" and BridgeTask.TROUGHS_ENABLED ~= 1 then return nil end
    if kind == "animalCare" and BridgeTask.HUTCHCARE_ENABLED ~= 1 then return nil end
    if kind == "tendAnimals" and BridgeTask.HUTCHCARE_ENABLED ~= 1
            and BridgeTask.PET_ANIMALS_ENABLED ~= 1 then return nil end
    if (kind == "openDoors" or kind == "closeDoors") and BridgeTask.DOORS_ENABLED ~= 1 then return nil end
    if (kind == "openCurtains" or kind == "closeCurtains") and BridgeTask.CURTAINS_ENABLED ~= 1 then return nil end
    if (kind == "closeWindows" or kind == "openWindows") and BridgeTask.WINDOWS_ENABLED ~= 1 then return nil end
    if BridgeWorkSelect.active ~= nil then BridgeWorkSelect.active:close() end
    local ui = UI:new(playerObj, kind)
    BridgeWorkSelect.active = ui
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
    log("selection begun")
    return ui
end

Events.OnKeyStartPressed.Add(function(key)
    if BridgeWorkSelect.lockCount == 0 then return end
    local esc = key == Keyboard.KEY_ESCAPE
    pcall(function() if getCore():isKey("Main Menu", key) then esc = true end end)
    if not esc then return end
    if BridgeWorkSelect.active ~= nil then BridgeWorkSelect.active:close() end
    GameKeyboard.eatKeyPress(key)
end)

Events.OnTick.Add(function()
    local ui = BridgeWorkSelect.active
    if ui == nil then return end
    local sq = nil
    pcall(function() sq = ui.playerObj ~= nil and ui.playerObj:getCurrentSquare() or nil end)
    local inCar = BridgeCar ~= nil and BridgeCar.isInside()
    if sq == nil or sq:getZ() ~= ui.level or (not Bridge.alive() and not inCar) then
        ui:close()
    end
end)

if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeWorkSelect] loaded") end
